$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$fixture = Join-Path ([IO.Path]::GetTempPath()) ("mcp-tests-" + [guid]::NewGuid())
$inventory = 'registry/mcp-servers.json'
$config = 'plugins/enterprise-lab-tools/.mcp.json'
$validator = Join-Path $fixture 'scripts/validate-registry.ps1'

function Test-Rejection([string] $File, [scriptblock] $Change, [string] $Expected) {
    $path = Join-Path $fixture $File
    $original = Get-Content -Raw -LiteralPath $path
    $data = $original | ConvertFrom-Json
    & $Change $data
    $data | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $path -Encoding UTF8
    try {
        & $validator
    } catch {
        if ($_.Exception.Message -notmatch $Expected) { throw }
        Write-Output "PASS rejected $Change"
        return
    } finally {
        Set-Content -LiteralPath $path -Value $original -Encoding UTF8
    }
    throw "Accepted invalid configuration: $Change"
}

function Assert-FixtureRejected([string] $Expected) {
    try { & $validator } catch {
        if ($_.Exception.Message -notmatch $Expected) { throw }
        Write-Output "PASS rejected $Expected"
        return
    }
    throw "Expected rejection matching $Expected"
}

New-Item -ItemType Directory -Path $fixture | Out-Null
try {
    foreach ($dir in 'plugins','registry','.agents/plugins','scripts') {
        $destination = Join-Path $fixture $dir
        New-Item -ItemType Directory -Path $destination -Force | Out-Null
        Get-ChildItem -LiteralPath (Join-Path $root $dir) -Force |
            Copy-Item -Destination $destination -Force -Recurse
    }
    & $validator
    Test-Rejection $inventory { $args[0].servers += $args[0].servers[0] } 'duplicate'
    Test-Rejection $inventory { $args[0].servers[0].owner = '' } 'owner'
    Test-Rejection $inventory { $args[0].servers[0].version = 'latest' } 'source'
    Test-Rejection $inventory { $args[0].servers[0].productionApproval = 'approved' } 'approval'
    Test-Rejection $inventory { $args[0].servers[0].authentication = 'none' } 'approval'
    Test-Rejection $inventory { $args[0].servers[0].tools += 'write' } 'profile'
    Test-Rejection $inventory { $args[0].servers[0].permissions = @('admin') } 'profile'
    Test-Rejection $config { $args[0].mcpServers.'enterprise-lab'.command = '/tmp/server' } 'command'
    Test-Rejection $config { $args[0].mcpServers.'enterprise-lab'.env.Samples__BaseUrl = 'https://example.invalid' } 'API'
    Test-Rejection $config { $args[0].mcpServers.'enterprise-lab'.env | Add-Member NoteProperty TOKEN '' } 'fields'
    Test-Rejection 'plugins/enterprise-lab-tools/.codex-plugin/plugin.json' {
        $args[0].mcpServers = '../other.json'
    } 'package'
    Test-Rejection '.agents/plugins/marketplace.json' {
        $args[0].plugins = @($args[0].plugins | Where-Object name -ne 'enterprise-lab-tools')
    } 'single local plugin'
    $hidden = Join-Path $fixture 'plugins/enterprise-engineering/.mcp.json'
    '{"mcpServers":{"unlisted-test":{"command":"unlisted-test"}}}' | Set-Content $hidden
    Assert-FixtureRejected 'Unregistered'
    Copy-Item (Join-Path $fixture $config) $hidden -Force
    Assert-FixtureRejected 'conflicting|duplicate'
    Remove-Item -LiteralPath $hidden

    $second = Join-Path $fixture 'plugins/weather-tools'
    New-Item -ItemType Directory -Path (Join-Path $second '.codex-plugin') -Force | Out-Null
    $manifest = Join-Path $second '.codex-plugin/plugin.json'
    '{"name":"weather-tools","description":"Synthetic weather","version":"1.0.0"}' | Set-Content $manifest
    $default = Join-Path $second '.mcp.json'
    '{"mcpServers":{"weather":{"command":"WeatherReader","env":{"WeatherUrl":"http://127.0.0.1:5101"}}}}' | Set-Content $default
    $catalog = Join-Path $fixture '.agents/plugins/marketplace.json'
    $data = Get-Content $catalog -Raw | ConvertFrom-Json
    $data.plugins += @{name='weather-tools'; source=@{source='local';path='./plugins/weather-tools'}}
    $data | ConvertTo-Json -Depth 20 | Set-Content $catalog
    Assert-FixtureRejected 'Unknown or duplicate marketplace'
    $caps = Join-Path $fixture 'registry/capabilities.json'
    $data = Get-Content $caps -Raw | ConvertFrom-Json
    $copy = (Get-Content $caps -Raw | ConvertFrom-Json).capabilities | Where-Object id -eq 'plugin.enterprise-lab-tools'
    $copy.id = 'plugin.weather-tools'
    $copy.source.plugin = 'weather-tools'
    $copy.requiredPermissions = @('Read synthetic weather')
    $data.capabilities += $copy
    $data | ConvertTo-Json -Depth 20 | Set-Content $caps
    Assert-FixtureRejected 'Unregistered'
    $policy = Join-Path $fixture 'registry/mcp-policies.json'
    $rules = Get-Content $policy -Raw | ConvertFrom-Json
    $profile = @{pluginCapabilityId=$copy.id; repository='https://github.com/example/weather'
        command='WeatherReader'; tools=@('get_weather','get_wind'); permissions=@('weather:read')}
    $rules | Add-Member NoteProperty weather ($profile + @{env=@{WeatherUrl='http://127.0.0.1:5101'}})
    $rules | ConvertTo-Json -Depth 20 | Set-Content $policy
    $records = Join-Path $fixture $inventory
    $data = Get-Content $records -Raw | ConvertFrom-Json
    $data.servers += ($profile + @{id='weather'; owner='Example'; version=('a' * 40)
        transport='stdio'; authentication='local-process'; approvalStatus='development-only'
        productionApproval='not-approved'})
    $data | ConvertTo-Json -Depth 20 | Set-Content $records
    & $validator
    $explicit = Join-Path $second 'custom.json'
    Copy-Item $default $explicit
    (Get-Content $manifest -Raw | ConvertFrom-Json) | Add-Member NoteProperty mcpServers './custom.json' -PassThru |
        ConvertTo-Json | Set-Content $manifest
    Assert-FixtureRejected 'Conflicting MCP configuration'
    Remove-Item -LiteralPath $default
    & $validator
    Test-Rejection 'plugins/weather-tools/custom.json' {
        $args[0].mcpServers | Add-Member NoteProperty 'enterprise-lab' @{}
    } 'Duplicate MCP|conflicting'
    $valid = Get-Content $explicit -Raw
    '{"mcpServers":{"weather":{},"weather":{}}}' | Set-Content $explicit
    Assert-FixtureRejected 'Duplicate JSON key'
    $valid | Set-Content $explicit

    New-Item -ItemType File -Path (Join-Path $fixture 'plugins/enterprise-lab-tools/extra.txt') | Out-Null
    try {
        & $validator
        throw 'Accepted extra package file.'
    } catch {
        if ($_.Exception.Message -notmatch 'Unexpected MCP package contents') { throw }
        Write-Output 'PASS rejected extra package file'
    }
} finally {
    Remove-Item -LiteralPath $fixture -Recurse -Force
}
