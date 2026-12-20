$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot

function Assert-TextFields {
    param($Record, [string[]] $Fields, [string] $Context)

    foreach ($field in $Fields) {
        if ($Record.$field -isnot [string] -or [string]::IsNullOrWhiteSpace($Record.$field)) {
            throw "${Context}: '$field' must be a nonempty string."
        }
    }
}

function Resolve-SourcePath {
    param([string] $Base, [string] $RelativePath, [string] $PathType)

    if ($RelativePath -cnotmatch '^(?:\./)?[a-zA-Z0-9_.-]+(?:/[a-zA-Z0-9_.-]+)*/?$') {
        throw "Invalid repository-relative path: '$RelativePath'."
    }
    $path = $Base
    foreach ($segment in ($RelativePath -replace '^\./', '').TrimEnd('/').Split('/')) {
        if ($segment -in '.', '..') {
            throw "Invalid path segment in '$RelativePath'."
        }
        $path = Join-Path $path $segment
        $item = Get-Item -LiteralPath $path -Force
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
            throw "Source path crosses a symbolic link or junction: '$RelativePath'."
        }
    }
    if (!(Test-Path -LiteralPath $path -PathType $PathType)) {
        throw "Expected a $PathType at '$path'."
    }
    $path
}

function Read-RegistryJson([string] $Path) {
    $raw = Get-Content -Raw -Encoding UTF8 -LiteralPath $Path
    $parsed = $raw | ConvertFrom-Json
    # ConvertFrom-Json silently collapses repeated keys. Track keys per object
    # using complete JSON string tokens so braces inside values are ignored.
    $objects = New-Object System.Collections.Stack
    foreach ($token in [regex]::Matches($raw, '"(?:[^"\\]|\\.)*"\s*:?|[{}]')) {
        if ($token.Value -eq '{') { $objects.Push(@{}); continue }
        if ($token.Value -eq '}') { $objects.Pop() | Out-Null; continue }
        if ($token.Value.EndsWith(':')) {
            $key = $token.Value.TrimEnd(':') | ConvertFrom-Json
            $keys = $objects.Peek()
            if ($keys.ContainsKey($key)) { throw "Duplicate JSON key in $Path." }
            $keys[$key] = $true
        }
    }
    if ($parsed -isnot [pscustomobject] -or $raw.TrimStart()[0] -ne '{') { throw "Expected object in $Path." }
    return $parsed
}

$registry = Read-RegistryJson (Resolve-SourcePath $root 'registry/capabilities.json' 'Leaf')
if ($registry.capabilities -isnot [array] -or $registry.capabilities.Count -eq 0) {
    throw 'The registry must contain a nonempty capabilities array.'
}

$ids = @{}
$plugins = @{}
foreach ($capability in $registry.capabilities) {
    Assert-TextFields $capability @('id', 'type', 'owner', 'riskClassification', 'maturity',
        'lifecycleStatus', 'approvalStatus', 'evaluationStatus') 'Capability'
    $id = $capability.id
    if ($ids.ContainsKey($id)) { throw "Duplicate capability ID '$id'." }
    $ids[$id] = $true

    foreach ($field in 'supportedRuntimes', 'requiredPermissions') {
        $values = $capability.$field
        if ($values -isnot [array] -or $values.Count -eq 0) {
            throw "${id}: '$field' must be a nonempty array."
        }
        foreach ($value in $values) {
            if ($value -isnot [string] -or [string]::IsNullOrWhiteSpace($value)) {
                throw "${id}: '$field' entries must be nonempty strings."
            }
        }
    }

    if ($capability.type -cnotin 'plugin', 'skill', 'hook' -or
        $capability.lifecycleStatus -cnotin 'draft', 'tested', 'approved', 'deprecated') {
        throw "${id}: Unsupported capability type or lifecycle status."
    }
    if ($capability.type -ne 'plugin') { continue }

    Assert-TextFields $capability @('distribution') $id
    Assert-TextFields $capability.source @('marketplacePath', 'plugin') $id
    $catalogPath = Resolve-SourcePath $root $capability.source.marketplacePath 'Leaf'
    $catalog = Read-RegistryJson $catalogPath
    Assert-TextFields $catalog @('name') $catalogPath
    $entries = @($catalog.plugins | Where-Object { $_.name -ceq $capability.source.plugin })
    if ($entries.Count -ne 1 -or $entries[0].source.source -cne 'local' -or
        $capability.distribution -cne 'codex-marketplace') {
        throw "${id}: Expected a single local plugin in the Codex marketplace."
    }
    Assert-TextFields $entries[0].source @('path') $id
    $pluginRoot = Resolve-SourcePath $root $entries[0].source.path 'Container'
    $manifestPath = Resolve-SourcePath $pluginRoot '.codex-plugin/plugin.json' 'Leaf'
    $manifest = Read-RegistryJson $manifestPath
    Assert-TextFields $manifest @('name', 'description', 'version') $id
    if ($manifest.name -cne $capability.source.plugin) {
        throw "${id}: Marketplace plugin name does not match its manifest."
    }
    $skills = $null
    if ($manifest.skills -or (!$manifest.mcpServers -and
        !(Test-Path -LiteralPath (Join-Path $pluginRoot '.mcp.json')) -and
        !(Test-Path -LiteralPath (Join-Path $pluginRoot 'mcp.json')))) {
        Assert-TextFields $manifest @('skills') $id
        $skills = Resolve-SourcePath $pluginRoot $manifest.skills 'Container'
    }
    $plugins[$id] = @{
        sourcePath = $entries[0].source.path
        capability = $capability
        root = $pluginRoot
        skills = $skills
        manifest = $manifest
    }
}

foreach ($capability in $registry.capabilities | Where-Object { $_.type -cne 'plugin' }) {
    Assert-TextFields $capability.source @('pluginCapabilityId') $capability.id
    $pluginId = $capability.source.pluginCapabilityId
    if (!$plugins.ContainsKey($pluginId)) {
        throw "$($capability.id): Unknown plugin capability '$pluginId'."
    }
    $package = $plugins[$pluginId]
    if ($capability.type -ceq 'hook') {
        Assert-TextFields $capability @('name', 'description') $capability.id
        Assert-TextFields $capability.source @('event') $capability.id
        Assert-TextFields $package.manifest @('hooks') $pluginId
        $configuration = Resolve-SourcePath $package.root $package.manifest.hooks 'Leaf'
        $hooks = Get-Content -Raw -LiteralPath $configuration | ConvertFrom-Json
        $event = $capability.source.event
        if (!$hooks.hooks.$event) { throw "$($capability.id): Hook event '$event' is missing from the plugin." }
        continue
    }
    Assert-TextFields $capability.source @('skillPath') $capability.id
    if (!$package.skills) { throw "Missing skills directory for '$pluginId'." }
    $skillPath = Resolve-SourcePath $package.skills $capability.source.skillPath 'Leaf'
    $skill = Get-Item -LiteralPath $skillPath
    $frontmatter = [regex]::Match((Get-Content -Raw -LiteralPath $skillPath), '(?s)\A---\r?\n(.*?)\r?\n---(?:\r?\n|$)')
    $name = [regex]::Match($frontmatter.Groups[1].Value, '(?m)^name:[ \t]+([a-z0-9-]+)[ \t]*\r?$')
    if ($skill.Name -cne 'SKILL.md' -or !$name.Success -or $name.Groups[1].Value -cne $skill.Directory.Name -or
        $frontmatter.Groups[1].Value -cnotmatch '(?m)^description:[ \t]+\S[^\r\n]*') {
        throw "$($capability.id): Expected SKILL.md frontmatter with a name matching its directory and a description."
    }
}

function Assert-ExactFields($Object, [string[]] $Fields) {
    if ($Object -isnot [pscustomobject] -or
        @($Object.PSObject.Properties).Count -ne $Fields.Count) {
        throw "Expected an object with fields $Fields."
    }
    foreach ($field in $Fields) {
        if ($field -cnotin $Object.PSObject.Properties.Name) { throw "Missing field '$field'." }
    }
}

$inventory = Read-RegistryJson (Resolve-SourcePath $root 'registry/mcp-servers.json' 'Leaf')
Assert-ExactFields $inventory @('servers')
if ($inventory.servers -isnot [array] -or !$inventory.servers.Count) { throw 'Expected MCP servers.' }
$policies = Read-RegistryJson (Resolve-SourcePath $root 'registry/mcp-policies.json' 'Leaf')
$servers = @{}
foreach ($server in $inventory.servers) {
    $fields = 'id','owner','repository','version','pluginCapabilityId','transport','command',
        'authentication','approvalStatus','productionApproval'
    Assert-ExactFields $server ($fields + @('tools','permissions'))
    Assert-TextFields $server $fields 'MCP server'
    $name = $server.id
    if ($name -cnotmatch '\A[a-z][a-z0-9-]*\z' -or $servers.ContainsKey($name)) {
        throw "Invalid or duplicate MCP ID '$name'."
    }
    $servers[$name] = $server
    if ($server.repository -cnotmatch '\Ahttps://github\.com/[\w-]+/[\w.-]+\z' -or
        $server.version -cnotmatch '\A[0-9a-f]{40}\z' -or
        $server.transport -cne 'stdio' -or $server.authentication -cne 'local-process' -or
        $server.approvalStatus -cne 'development-only' -or $server.productionApproval -cne 'not-approved') {
        throw "Unsupported source, transport or approval for '$name'."
    }
    $policy = $policies.$name
    Assert-ExactFields $policy @('pluginCapabilityId','repository','command','tools','permissions','env')
    Assert-TextFields $policy @('pluginCapabilityId','repository','command') $name
    if ($server.command -cnotmatch '\A[A-Za-z][A-Za-z0-9_-]*\z' -or
        $server.command -cne $policy.command -or $server.repository -cne $policy.repository -or
        $server.pluginCapabilityId -cne $policy.pluginCapabilityId) {
        throw "Unapproved MCP profile for '$name'."
    }
    foreach ($key in 'tools','permissions') {
        $values = $server.$key
        $expected = $policy.$key
        if ($values -isnot [array] -or $expected -isnot [array] -or !$values.Count -or
            $values.Count -ne $expected.Count) { throw "Invalid profile $key for '$name'." }
        $unique = @{}
        foreach ($value in $values) {
            if ($value -isnot [string] -or [string]::IsNullOrWhiteSpace($value) -or
                $unique.ContainsKey($value) -or $value -cnotin $expected) {
                throw "Unapproved profile $key for '$name'."
            }
            $unique[$value] = $true
        }
    }
}
Assert-ExactFields $policies @($servers.Keys)

# Start from the marketplace so packages omitted from capabilities cannot escape inspection.
$catalog = Read-RegistryJson (Resolve-SourcePath $root '.agents/plugins/marketplace.json' 'Leaf')
$registered = @{}
$packages = @{}
foreach ($entry in $catalog.plugins) {
    Assert-TextFields $entry @('name') 'Marketplace'
    $matchesForEntry = @($plugins.Values | Where-Object { $_.manifest.name -ceq $entry.name })
    if ($matchesForEntry.Count -ne 1 -or $packages.ContainsKey($entry.name)) {
        throw "Unknown or duplicate marketplace package '$($entry.name)'."
    }
    $packages[$entry.name] = $true
    $package = $matchesForEntry[0]
    $manifest = $package.manifest
    $cap = $package.capability
    if ($cap.source.marketplacePath -cne '.agents/plugins/marketplace.json' -or
        $package.sourcePath -cne "./plugins/$($entry.name)") { throw 'Conflicting package source.' }

    $files = @()
    foreach ($default in '.mcp.json','mcp.json') {
        if (Test-Path -LiteralPath (Join-Path $package.root $default)) { $files += $default }
    }
    if ('mcpServers' -in $manifest.PSObject.Properties.Name) {
        Assert-TextFields $manifest @('mcpServers') $entry.name
        if ($manifest.mcpServers -cnotmatch '\A(?:\./)?[\w.-]+\.json\z') { throw 'Invalid MCP package path.' }
        $declared = $manifest.mcpServers -replace '^\./',''
        if ($declared -cnotin $files) { $files += $declared }
    }
    if (!$files.Count) { continue }
    if ($files.Count -ne 1) { throw 'Conflicting MCP configuration files.' }
    $path = Resolve-SourcePath $package.root $files[0] 'Leaf'
    $config = Read-RegistryJson $path
    Assert-ExactFields $config @('mcpServers')
    if ($config.mcpServers -isnot [pscustomobject] -or !@($config.mcpServers.PSObject.Properties).Count) {
        throw 'Expected a nonempty MCP server map.'
    }
    foreach ($property in $config.mcpServers.PSObject.Properties) {
        $name = $property.Name
        if ($registered.ContainsKey($name)) { throw "Duplicate MCP registration '$name'." }
        $registered[$name] = $true
        $server = $servers[$name]
        if (!$server -or $server.id -cne $name -or $server.pluginCapabilityId -cne $cap.id) {
            throw "Unregistered or conflicting MCP server '$name'."
        }
        if ($cap.approvalStatus -cne $server.approvalStatus -or $cap.lifecycleStatus -ceq 'approved') {
            throw 'Invalid MCP package approval.'
        }
        $launch = $property.Value
        Assert-ExactFields $launch @('command','env')
        Assert-TextFields $launch @('command') $name
        if ($launch.command -cne $server.command) { throw 'Unexpected MCP command.' }
        $envPolicy = $policies.$name.env
        if ($envPolicy -isnot [pscustomobject]) { throw 'Invalid environment policy.' }
        Assert-ExactFields $launch.env @($envPolicy.PSObject.Properties | ForEach-Object Name)
        foreach ($setting in $envPolicy.PSObject.Properties) {
            Assert-TextFields $launch.env @($setting.Name) $name
            if ($setting.Value -isnot [string] -or $setting.Value -cnotmatch '\Ahttp://127\.0\.0\.1:[0-9]{1,5}\z' -or
                $launch.env.($setting.Name) -cne $setting.Value) { throw 'Unexpected API endpoint.' }
        }
    }
    Assert-ExactFields $manifest @('name','version','description','mcpServers' | Where-Object { $_ -ne 'mcpServers' -or $manifest.mcpServers })
    if ($manifest.version -cnotmatch '\A\d+\.\d+\.\d+\z' -or
        @(Get-ChildItem -LiteralPath $package.root -Force).Count -ne 2 -or
        @(Get-ChildItem -LiteralPath (Join-Path $package.root '.codex-plugin') -Force).Count -ne 1) {
        throw 'Unexpected MCP package contents.'
    }
}
if ($registered.Count -ne $servers.Count) { throw 'Missing MCP registration.' }
Write-Output "Validated $($ids.Count) capability records and $($registered.Count) MCP servers."
