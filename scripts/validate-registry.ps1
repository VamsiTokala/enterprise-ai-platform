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

$registry = Get-Content -Raw -LiteralPath (Join-Path $root 'registry/capabilities.json') | ConvertFrom-Json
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
    $catalog = Get-Content -Raw -LiteralPath $catalogPath | ConvertFrom-Json
    Assert-TextFields $catalog @('name') $catalogPath
    $entries = @($catalog.plugins | Where-Object { $_.name -ceq $capability.source.plugin })
    if ($entries.Count -ne 1 -or $entries[0].source.source -cne 'local' -or
        $capability.distribution -cne 'codex-marketplace') {
        throw "${id}: Expected a single local plugin in the Codex marketplace."
    }
    Assert-TextFields $entries[0].source @('path') $id
    $pluginRoot = Resolve-SourcePath $root $entries[0].source.path 'Container'
    $manifestPath = Resolve-SourcePath $pluginRoot '.codex-plugin/plugin.json' 'Leaf'
    $manifest = Get-Content -Raw -LiteralPath $manifestPath | ConvertFrom-Json
    Assert-TextFields $manifest @('name', 'description', 'version', 'skills') $id
    if ($manifest.name -cne $capability.source.plugin) {
        throw "${id}: Marketplace plugin name does not match its manifest."
    }
    $plugins[$id] = @{
        root = $pluginRoot
        skills = Resolve-SourcePath $pluginRoot $manifest.skills 'Container'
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
    $skillPath = Resolve-SourcePath $package.skills $capability.source.skillPath 'Leaf'
    $skill = Get-Item -LiteralPath $skillPath
    $frontmatter = [regex]::Match((Get-Content -Raw -LiteralPath $skillPath), '(?s)\A---\r?\n(.*?)\r?\n---(?:\r?\n|$)')
    $name = [regex]::Match($frontmatter.Groups[1].Value, '(?m)^name:[ \t]+([a-z0-9-]+)[ \t]*\r?$')
    if ($skill.Name -cne 'SKILL.md' -or !$name.Success -or $name.Groups[1].Value -cne $skill.Directory.Name -or
        $frontmatter.Groups[1].Value -cnotmatch '(?m)^description:[ \t]+\S[^\r\n]*') {
        throw "$($capability.id): Expected SKILL.md frontmatter with a name matching its directory and a description."
    }
}

Write-Output "Validated $($ids.Count) capability records."
