[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string] $TargetRepositoryPath,

    [switch] $Check
)

$ErrorActionPreference = 'Stop'
$beginMarker = '<!-- BEGIN ENTERPRISE-MANAGED STANDARDS -->'
$endMarker = '<!-- END ENTERPRISE-MANAGED STANDARDS -->'
$upstreamUrl = 'https://github.com/VamsiTokala/enterprise-ai-platform'
$utf8 = [System.Text.UTF8Encoding]::new($false, $true)

function Invoke-Git {
    param([string] $Directory, [string[]] $Arguments)

    $result = & git -C $Directory @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "Git failed in '$Directory' (exit $LASTEXITCODE): $($Arguments -join ' ')"
    }
    $result
}

try {
    $platform = (Get-Item -LiteralPath (Split-Path -Parent $PSScriptRoot)).FullName
    $target = Get-Item -LiteralPath $TargetRepositoryPath -Force
    if ($target -isnot [System.IO.DirectoryInfo]) {
        throw 'Target must be a directory.'
    }
    $root = Invoke-Git $target.FullName @('rev-parse', '--show-toplevel')
    $root = (Get-Item -LiteralPath $root -Force).FullName
    if ($root -ne $target.FullName -or $root -eq $platform) {
        throw 'Target must be the root of a separate Git working tree.'
    }

    $sources = @('standards/engineering.md', 'standards/security.md', 'standards/testing.md')
    $status = Invoke-Git $platform (@('status', '--porcelain', '--untracked-files=all', '--') + $sources)
    if ($status) {
        throw 'Commit the platform standards before running synchronization.'
    }
    $sha = Invoke-Git $platform @('rev-parse', '--verify', 'HEAD^{commit}')

    $sections = @(
        $beginMarker
        '## Enterprise-managed standards'
        ''
        "Source repository: <$upstreamUrl>"
        "Source Git commit: $sha"
        ''
    )
    foreach ($source in $sources) {
        $sections += "- [${source}]($upstreamUrl/blob/$sha/$source)"
    }
    $sections += ''
    $encoding = [Console]::OutputEncoding
    try {
        [Console]::OutputEncoding = $utf8
        foreach ($source in $sources) {
            $lines = Invoke-Git $platform @('show', "${sha}:$source")
            $name = [System.IO.Path]::GetFileNameWithoutExtension($source)
            $content = ($lines -join "`n").TrimEnd([char] "`n")
            $content = $content.Replace('](security.md)', '](#enterprise-standard-security)')
            $content = $content.Replace('](testing.md)', '](#enterprise-standard-testing)')
            $sections += '<a name="enterprise-standard-{0}"></a>' -f $name
            $sections += ''
            $sections += $content
            $sections += ''
        }
    }
    finally {
        [Console]::OutputEncoding = $encoding
    }
    $sections += $endMarker

    $path = Join-Path $root 'AGENTS.md'
    $entry = Get-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue
    $original = ''
    if ($entry) {
        if ($entry -isnot [System.IO.FileInfo] -or ($entry.Attributes -band [System.IO.FileAttributes]::ReparsePoint)) {
            throw 'Target AGENTS.md must be a regular file.'
        }
        $original = $utf8.GetString([System.IO.File]::ReadAllBytes($path))
    }

    $bom = ''
    $body = $original
    if ($body.StartsWith([string][char] 0xFEFF, [StringComparison]::Ordinal)) {
        $bom = $body.Substring(0, 1)
        $body = $body.Substring(1)
    }
    $newline = "`n"
    if ([regex]::Match($body, '\r?\n').Value -eq "`r`n") {
        $newline = "`r`n"
    }
    $managed = ($sections -join "`n").Replace("`n", $newline)
    $markers = [regex]::Matches($body, '(?im)^[^\r\n]*(?:<!--|\bBEGIN\b|\bEND\b)[^\r\n]*?ENTERPRISE-MANAGED[ \t]+STANDARDS[^\r\n]*')
    if ($markers.Count -eq 0) {
        $separator = ''
        if ($body.Length -gt 0) {
            $separator = $newline
            if (!$body.EndsWith("`n")) {
                $separator += $newline
            }
        }
        $updated = $bom + $body + $separator + $managed + $newline
    }
    else {
        if ($markers.Count -ne 2 -or
            $markers[0].Value -cne $beginMarker -or
            $markers[1].Value -cne $endMarker) {
            throw 'Malformed enterprise-managed standards markers in target AGENTS.md.'
        }
        $start = $markers[0].Index
        $end = $markers[1].Index + $endMarker.Length
        $updated = $bom + $body.Substring(0, $start) + $managed + $body.Substring($end)
    }

    if ($original -ceq $updated) {
        Write-Output 'Enterprise-managed standards are current.'
        exit 0
    }
    if ($Check) {
        throw 'Enterprise-managed standards are missing or outdated.'
    }

    $temporary = Join-Path $root ('.agents-' + [guid]::NewGuid().ToString('N') + '.tmp')
    try {
        [System.IO.File]::WriteAllText($temporary, $updated, $utf8)
        if ($entry) {
            if ($utf8.GetString([System.IO.File]::ReadAllBytes($path)) -cne $original) {
                throw 'Target AGENTS.md changed during synchronization. Run synchronization again.'
            }
            [System.IO.File]::Replace($temporary, $path, [NullString]::Value)
        }
        else {
            [System.IO.File]::Move($temporary, $path)
        }
    }
    finally {
        [System.IO.File]::Delete($temporary)
    }
    Write-Output "Synchronized enterprise-managed standards from $sha."
    exit 0
}
catch {
    [Console]::Error.WriteLine($_.Exception.Message)
    exit 1
}
