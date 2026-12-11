$ErrorActionPreference = 'Stop'
$repository = Split-Path -Parent $PSScriptRoot
$workspace = Join-Path ([System.IO.Path]::GetTempPath()) ('standards-test-' + [guid]::NewGuid().ToString('N'))
$platform = Join-Path $workspace 'platform'
$target = Join-Path $workspace 'application with spaces'
$agents = Join-Path $target 'AGENTS.md'
$script = Join-Path $platform 'scripts/sync-standards.ps1'
$utf8 = [System.Text.UTF8Encoding]::new($false)

function Run-Git {
    param([string] $Directory, [string[]] $Arguments)

    $result = & git -C $Directory @Arguments
    if ($LASTEXITCODE -ne 0) { throw "Git failed: $($Arguments -join ' ')" }
    $result
}

function Assert-That {
    param([bool] $Condition, [string] $Message)

    if (!$Condition) { throw $Message }
}

function Run-Sync {
    param([int] $Expected, [string] $Path = $target, [switch] $Check)

    & $script -TargetRepositoryPath $Path -Check:$Check | Out-Host
    Assert-That ($LASTEXITCODE -eq $Expected) "Expected sync exit $Expected, got $LASTEXITCODE."
}

try {
    New-Item -ItemType Directory -Path $platform, $target | Out-Null
    Copy-Item -LiteralPath (Join-Path $repository 'standards'), (Join-Path $repository 'scripts') -Destination $platform -Recurse
    Run-Git $platform @('init', '-q')
    Run-Git $target @('init', '-q')
    $upstream = 'https://github.com/VamsiTokala/enterprise-ai-platform'
    Run-Git $platform @('remote', 'add', 'origin', ($upstream.Replace('https://', 'https://fixture-user:fixture-token@') + '.git'))
    Run-Sync 1
    Assert-That (!(Test-Path -LiteralPath $agents)) 'Uncommitted sources created AGENTS.md.'
    Run-Git $platform @('add', '--', 'standards')
    Run-Git $platform @('-c', 'user.name=Fixture', '-c', 'user.email=fixture@example.invalid', '-c', 'commit.gpgsign=false', 'commit', '-qm', 'Commit standards')
    $sha = Run-Git $platform @('rev-parse', 'HEAD')

    Run-Sync 1 -Check
    Assert-That (!(Test-Path -LiteralPath $agents)) 'Check mode created AGENTS.md.'
    Run-Sync 0
    $created = [System.IO.File]::ReadAllText($agents)
    Assert-That ($created.Contains("Source repository: <$upstream>")) 'Approved upstream URL missing.'
    Assert-That ($created.Contains("Source Git commit: $sha")) 'Source SHA missing.'
    Assert-That ($created -notmatch 'fixture-user|fixture-token') 'Remote credentials appeared in the managed section.'
    foreach ($name in 'engineering', 'security', 'testing') {
        $sourcePath = Join-Path $platform "standards/$name.md"
        $source = [System.IO.File]::ReadAllText($sourcePath).Replace("`r`n", "`n").TrimEnd("`n")
        $source = $source.Replace('](security.md)', '](#enterprise-standard-security)')
        $source = $source.Replace('](testing.md)', '](#enterprise-standard-testing)')
        Assert-That ($created.Contains($source)) "Missing content from $name.md."
        Assert-That ($created.Contains("[standards/$name.md]($upstream/blob/$sha/standards/$name.md)")) "Commit-pinned source link missing for $name.md."
    }
    foreach ($name in 'security', 'testing') {
        Assert-That ($created.Contains("](#enterprise-standard-$name)")) "Embedded link missing for $name.md."
        Assert-That ($created.Contains(('<a name="enterprise-standard-{0}"></a>' -f $name))) "Embedded anchor missing for $name.md."
        Assert-That (!$created.Contains("]($name.md)")) "Broken relative link remains for $name.md."
    }
    Write-Output 'PASS synchronization and source provenance'

    $localOnly = '# Existing application instructions'
    [System.IO.File]::WriteAllText($agents, $localOnly, $utf8)
    [System.IO.File]::SetLastWriteTimeUtc($agents, [DateTime]::UtcNow.AddDays(-1))
    $localTimestamp = [System.IO.File]::GetLastWriteTimeUtc($agents)
    Run-Sync 1 -Check
    Assert-That ([System.IO.File]::ReadAllText($agents) -ceq $localOnly) 'Check mode modified an existing file without a managed section.'
    Assert-That ([System.IO.File]::GetLastWriteTimeUtc($agents) -eq $localTimestamp) 'Check mode rewrote an existing file without a managed section.'
    Run-Sync 0
    Assert-That ([System.IO.File]::ReadAllText($agents) -ceq ($localOnly + "`n`n" + $created)) 'Sync did not preserve the unmarked file.'

    $before = "# Local instructions`r`nKeep this $([char] 0x00E9).`r`n`r`n"
    $after = "`r`n`r`n## More local instructions`r`nKeep this too."
    $section = $created.TrimEnd("`n").Replace("`n", "`r`n")
    $oldSection = $section -replace '(?m)^(?:Source repository:|\- \[standards/|<a name="enterprise-standard-)[^\r\n]*\r\n', ''
    $oldSection = $oldSection.Replace('](#enterprise-standard-security)', '](security.md)')
    $oldSection = $oldSection.Replace('](#enterprise-standard-testing)', '](testing.md)')
    $drifted = $before + $oldSection + $after
    [System.IO.File]::WriteAllText($agents, $drifted, $utf8)
    Run-Sync 1 -Check
    Assert-That ([System.IO.File]::ReadAllText($agents) -ceq $drifted) 'Check mode modified a drifted file.'
    Run-Sync 0
    $expected = $before + $section + $after
    Assert-That ([System.IO.File]::ReadAllText($agents) -ceq $expected) 'Sync changed local instructions or newline style.'
    Write-Output 'PASS local instructions and drift detection'

    $timestamp = [DateTime]::UtcNow.AddDays(-1)
    [System.IO.File]::SetLastWriteTimeUtc($agents, $timestamp)
    $timestamp = [System.IO.File]::GetLastWriteTimeUtc($agents)
    Run-Sync 0
    Run-Sync 0 -Check
    Assert-That ([System.IO.File]::ReadAllText($agents) -ceq $expected) 'Repeated sync changed the contents.'
    Assert-That ([System.IO.File]::GetLastWriteTimeUtc($agents) -eq $timestamp) 'Repeated sync rewrote a current file.'
    Write-Output 'PASS idempotence'

    $changedContent = $expected.Replace('# Engineering standards', '# Edited engineering standards')
    [System.IO.File]::WriteAllText($agents, $changedContent, $utf8)
    Run-Sync 1 -Check
    Assert-That ([System.IO.File]::ReadAllText($agents) -ceq $changedContent) 'Check mode rewrote edited managed content.'

    $invalid = $before + '<!-- BEGIN ENTERPRISE-MANAGED STANDARDS -->'
    [System.IO.File]::WriteAllText($agents, $invalid, $utf8)
    Run-Sync 1
    Assert-That ([System.IO.File]::ReadAllText($agents) -ceq $invalid) 'Sync modified malformed markers.'
    $duplicate = $created + $created
    [System.IO.File]::WriteAllText($agents, $duplicate, $utf8)
    Run-Sync 1
    Assert-That ([System.IO.File]::ReadAllText($agents) -ceq $duplicate) 'Sync modified duplicate sections.'
    Run-Sync 1 -Path $workspace
    Add-Content -LiteralPath (Join-Path $platform 'standards/testing.md') -Value 'Uncommitted edit.'
    Run-Sync 1
    Write-Output 'PASS validation failures'
}
finally {
    if (Test-Path -LiteralPath $workspace -PathType Container) {
        $resolved = (Resolve-Path -LiteralPath $workspace).ProviderPath
        if ($resolved -ne $workspace) { throw "Unexpected test directory: $resolved" }
        Remove-Item -LiteralPath $resolved -Recurse -Force
    }
}
