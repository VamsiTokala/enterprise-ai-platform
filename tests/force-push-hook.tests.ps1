$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$plugin = Join-Path $root 'plugins/enterprise-engineering'
$fixture = Join-Path ([IO.Path]::GetTempPath()) ('force-push-hook-' + [guid]::NewGuid().ToString('N'))
$previousData = $env:PLUGIN_DATA
$previousRoot = $env:PLUGIN_ROOT

$allowed = @(
    'git status --short'
    'git log -f'
    'git show HEAD'
    'git push origin main'
    'git push --force-if-includes origin main'
    'git push -o +fixture:value origin main'
    'git push -- origin --force'
    'git commit -m "git push --force origin main"'
    'Write-Output "git push --force"'
)
$denied = @(
    'git push --force origin main'
    'git push origin -f main'
    'git push -uf origin main'
    'git push --force-with-lease origin main'
    'git push --force-with-lease=refs/heads/main:fixture origin main'
    'git push origin +HEAD:refs/heads/main'
    'git push origin +main'
    'git -C "./space path" -c color.ui=false push --force origin main'
    'git status; git.exe push "--force" origin main'
    'if ($false) { git push --force https://fixture-user:fixture-token@example.invalid/repo main }'
    '& "C:\Program Files\Git\cmd\git.exe" push --force origin main'
)

New-Item -ItemType Directory -Path $fixture | Out-Null
Push-Location -LiteralPath $fixture
try {
    git init -q
    if ($LASTEXITCODE -ne 0) { throw 'Could not initialize the test repository.' }
    $env:PLUGIN_ROOT = $plugin
    $env:PLUGIN_DATA = Join-Path $fixture 'plugin data'
    $manifest = Get-Content -Raw -LiteralPath (Join-Path $plugin '.codex-plugin/plugin.json') | ConvertFrom-Json
    $config = Get-Content -Raw -LiteralPath (Join-Path $plugin $manifest.hooks) | ConvertFrom-Json
    $group = $config.hooks.PreToolUse[0]
    if ('Bash' -cnotmatch $group.matcher) { throw 'Hook does not match the native shell tool.' }
    $hookCommand = $group.hooks[0].commandWindows
    $encodedCommand = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($hookCommand))
    $launcher = [Diagnostics.ProcessStartInfo]::new('powershell.exe')
    $launcher.Arguments = "-NoProfile -NonInteractive -ExecutionPolicy Bypass -EncodedCommand $encodedCommand"
    $launcher.UseShellExecute = $false
    $launcher.RedirectStandardInput = $true
    $launcher.RedirectStandardOutput = $true

    foreach ($command in $allowed + $denied) {
        $inputJson = @{
            hook_event_name = 'PreToolUse'
            tool_name = 'Bash'
            tool_input = @{ command = $command }
        } | ConvertTo-Json -Depth 3 -Compress
        # The synthetic command is stdin data. Only the configured hook command is executed.
        $process = [Diagnostics.Process]::Start($launcher)
        try {
            $readOutput = $process.StandardOutput.ReadToEndAsync()
            $process.StandardInput.Write($inputJson)
            $process.StandardInput.Close()
            if (!$process.WaitForExit(10000)) {
                $process.Kill()
                throw 'The configured hook command timed out.'
            }
            if ($process.ExitCode -ne 0) { throw 'The configured hook command failed.' }
            $output = $readOutput.GetAwaiter().GetResult().Trim()
        }
        finally {
            $process.Dispose()
        }
        $response = $output | ConvertFrom-Json
        if ($command -cin $denied) {
            if ($response.hookSpecificOutput.permissionDecision -cne 'deny' -or
                $response.hookSpecificOutput.hookEventName -cne 'PreToolUse' -or
                !$response.hookSpecificOutput.permissionDecisionReason) {
                throw "Expected a native denial for synthetic case $command"
            }
        }
        elseif ($output -cne '{}') {
            throw "Expected no intervention for synthetic case $command"
        }
    }

    $records = @(Get-Content -LiteralPath (Join-Path $env:PLUGIN_DATA 'git-force-push.jsonl'))
    $decisions = @($records | ForEach-Object {
        $record = $_ | ConvertFrom-Json
        if (@($record.PSObject.Properties).Count -ne 2 -or !$record.timestamp -or !$record.decision) {
            throw 'Unexpected fields in the decision log.'
        }
        $record.decision
    })
    if (($decisions -join ',') -cne ((@('allow') * $allowed.Count + @('deny') * $denied.Count) -join ',') -or
        ($records -join '') -match 'fixture-user|fixture-token|example\.invalid') {
        throw 'Decision log does not match the cases or contains sensitive command data.'
    }
    Write-Output "PASS $($allowed.Count) allowed cases, $($denied.Count) denials, and redacted decision logging."
}
finally {
    $env:PLUGIN_DATA = $previousData
    $env:PLUGIN_ROOT = $previousRoot
    Pop-Location
    $resolved = (Resolve-Path -LiteralPath $fixture).ProviderPath
    if ($resolved -ne $fixture) { throw 'Unexpected fixture path.' }
    Remove-Item -LiteralPath $resolved -Recurse -Force
}
