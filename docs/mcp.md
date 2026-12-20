# Local MCP distribution

## Scope and acceptance

The platform maintainers inventory reviewed server revisions and package launch settings only.
Designated policy reviewers own approval decisions. This pilot permits synthetic local
development only. Production is unapproved. The operator must trust the executable,
its dependencies and the loopback service. Stdio relies on local process access.

Acceptance requires offline validation of inventory and package agreement, rejection
of unsafe launch settings and approval changes, passing engineering regressions,
and native Codex discovery of the read-only sample lookup. Verify in a clean profile
with the reviewed server build before deployment. HTTP distribution is out of scope.

## Configure the development host

Use Codex CLI 0.177.4 and the .NET 10 SDK. From the platform root, use a fresh
checkout in an unused sibling directory. The [inventory](../registry/mcp-servers.json)
pins server source by Git commit. The plugin has its own release version.

```powershell
.\scripts\validate-registry.ps1
.\tests\mcp-registry.tests.ps1
$lab = (Get-Content -Raw registry/mcp-servers.json | ConvertFrom-Json).servers |
    Where-Object id -eq 'enterprise-lab'
git clone $lab.repository ../enterprise-mcp-server
git -C ../enterprise-mcp-server switch --detach $lab.version
dotnet build ../enterprise-mcp-server -c Release
dotnet test ../enterprise-mcp-server -c Release --no-build
$bin = (Resolve-Path ../enterprise-mcp-server/src/SampleMcp/bin/Release/net10.0).Path
$env:PATH = $bin + [IO.Path]::PathSeparator + $env:PATH
Get-Command SampleMcp -CommandType Application
```

Stop on any error. Verify the resolved executable comes from the trusted build.
Repeat the PATH setup in each new shell before starting Codex. Keep the build
directory private. No executable is installed by the plugin.

Start the synthetic lab API in another terminal using the
[server setup guide](https://github.com/VamsiTokala/enterprise-mcp-server#start-locally).
The plugin supplies `Samples__BaseUrl` as `http://127.0.0.1:5000`. Keep the API
on that loopback address. Stdio requires no bearer token or OAuth login.
The server's separate HTTP transport requires JWT authentication and is outside this pilot.

## Install and discover

Use a clean development profile without a manual `enterprise-lab` registration.
Skip marketplace registration if this checkout is already registered.

```powershell
codex plugin marketplace add .
codex plugin list --marketplace enterprise-ai-platform --json
codex plugin add enterprise-lab-tools@enterprise-ai-platform
codex mcp list
codex
```

Open `/mcp` in a fresh session. Expect `enterprise-lab` with only
`get_sample_status`. Request a lookup with a known synthetic sample ID.
If discovery fails, check PATH in the launching shell and restart Codex.
If lookup fails, check the API separately. Stop using the plugin if unexpected tools appear.

## Upgrade and roll back

Record the working platform commit, plugin version and server commit. Close active
sessions. For a local marketplace, switch its clean checkout to the reviewed
platform release. For a Git marketplace, refresh the configured ref with
`codex plugin marketplace upgrade enterprise-ai-platform`. Validate the matching
platform checkout, build the pinned server in a fresh directory, update PATH,
repeat plugin add and verify discovery. Bump the plugin manifest version for package changes.

To disable or revert, run `codex plugin remove enterprise-lab-tools@enterprise-ai-platform`
and restart Codex. Leave the shared marketplace and engineering plugin installed.
For rollback, restore the previous platform commit in the local source or restore
the reviewed Git ref and refresh the marketplace. Restore the corresponding build
on PATH and reinstall. Coordinate shared marketplace changes with other plugin users.

## Governance boundary

The [development policies](../registry/mcp-policies.json) bind each inventory ID
to a repository, plugin capability, executable, tool set, permissions and loopback
environment. Use a dedicated configuration-only plugin under `plugins/<name>`.
Use one root JSON file per plugin, implicitly named `.mcp.json` or explicitly
referenced by the manifest. Inline and nested declarations fail validation.
Review both files together when updating policy. Run `./tests/mcp-registry.tests.ps1`
to exercise implicit discovery, conflicts and a second synthetic server.

### Release provenance

The Git pin identifies source. PATH resolution selects a local executable and
does not prove which source produced it. For development, build from a clean
detached checkout, compare HEAD to the inventory and inspect the running process
path. Record the revision, build inputs and verification results.

Before production, release owners must publish immutable versioned artifacts
for each supported platform with checksums covering the executable, managed
assemblies and dependencies. Bind the checksums and source revision in signed
release metadata. Use the organization's trusted release tooling to verify the
signature, signer identity, revision and checksums before installation and
rollback. Protect the installation directory and verify runtime resolution
against the verified release. Reject missing or mismatched evidence. These
controls remain future requirements.

The [capability registry](../registry/capabilities.json) links the plugin to the
marketplace. The validator checks the reviewed launch profile against the manifest
and configuration. Adding a different profile requires extending those checks
and tests when the transport or authentication model changes. Review source provenance and any permission changes separately.

### Distribution checks

Every local marketplace package must resolve to one plugin capability. Inspect both
the default root MCP configuration and any declared file. A declaration pointing
to the same default file counts once. Reject conflicting files, duplicate server
names, missing inventory entries and launches outside the reviewed development
policy. Run the registry tests with a second synthetic package and an undeclared
configuration added to the engineering package. Policy changes require designated
reviewers. The policy file cannot authorize its own changes.

Codex does not read these approval fields or verify the binary against the Git pin.
The inventory cannot restrict live tools, revoke installations or authorize requests.
Use configured Codex tool policies, OS process and network permissions, and service
authorization. Treat returned data as untrusted. Production requires a separate
review by designated policy reviewers and independently deployed runtime controls.
