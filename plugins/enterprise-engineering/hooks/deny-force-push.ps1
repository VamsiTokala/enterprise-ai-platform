$ErrorActionPreference = 'Stop'

function Test-ExplicitForcePush {
    param([System.Management.Automation.Language.CommandAst] $Command)

    if ($Command.GetCommandName() -notmatch '(?:^|[/\\])git(?:\.exe)?$') { return $false }

    $arguments = @(foreach ($element in $Command.CommandElements | Select-Object -Skip 1) {
        if ($element -is [System.Management.Automation.Language.StringConstantExpressionAst]) {
            $element.Value
        }
        elseif ($element -is [System.Management.Automation.Language.CommandParameterAst]) {
            $element.Extent.Text
        }
        else {
            ''
        }
    })

    $index = 0
    while ($index -lt $arguments.Count -and $arguments[$index] -clike '-*') {
        if ($arguments[$index] -cin '-C', '-c', '--git-dir', '--work-tree', '--namespace', '--super-prefix', '--config-env') {
            $index++
        }
        $index++
    }
    if ($index -ge $arguments.Count -or $arguments[$index] -cne 'push') { return $false }

    $parseOptions = $true
    for ($index++; $index -lt $arguments.Count; $index++) {
        $argument = $arguments[$index]
        if ($parseOptions -and $argument -ceq '--') {
            $parseOptions = $false
            continue
        }
        if ($parseOptions -and $argument -cin '-o', '--push-option', '--receive-pack', '--exec', '--repo') {
            $index++
            continue
        }
        if (($parseOptions -and $argument -cmatch '^(?:--force(?:-with-lease(?:=.*)?)?|-[a-np-zA-Z]*f[a-zA-Z]*)$') -or
            $argument -cmatch '^\+[^\s:]+(?::[^\s]+)?$') {
            return $true
        }
    }
    return $false
}

try {
    $payload = [Console]::In.ReadToEnd() | ConvertFrom-Json
    if ($payload.hook_event_name -cne 'PreToolUse' -or $payload.tool_name -cne 'Bash' -or
        $payload.tool_input.command -isnot [string]) {
        throw 'Unexpected hook input.'
    }
    $tokens = $null
    $errors = $null
    $syntax = [System.Management.Automation.Language.Parser]::ParseInput($payload.tool_input.command, [ref] $tokens, [ref] $errors)
    $commands = $syntax.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] }, $true)
    $decision = 'allow'
    foreach ($command in $commands) {
        if (Test-ExplicitForcePush $command) {
            $decision = 'deny'
            break
        }
    }
}
catch {
    [Console]::Error.WriteLine('Git force-push policy could not inspect the hook input.')
    exit 1
}

if ($env:PLUGIN_DATA) {
    try {
        [IO.Directory]::CreateDirectory($env:PLUGIN_DATA) | Out-Null
        $logPath = Join-Path $env:PLUGIN_DATA 'git-force-push.jsonl'
        $record = @{ timestamp = [DateTime]::UtcNow.ToString('o'); decision = $decision } | ConvertTo-Json -Compress
        [IO.File]::AppendAllText($logPath, $record + [Environment]::NewLine)
    }
    catch {
        [Console]::Error.WriteLine('Git force-push policy could not write its decision log.')
    }
}

if ($decision -eq 'deny') {
    @{ hookSpecificOutput = @{
        hookEventName = 'PreToolUse'
        permissionDecision = 'deny'
        permissionDecisionReason = 'Enterprise policy blocks explicit Git force pushes.'
    } } | ConvertTo-Json -Depth 3 -Compress
}
else {
    '{}'
}
