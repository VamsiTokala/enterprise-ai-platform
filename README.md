# Enterprise AI Development Platform

This repository is an application-independent reference implementation for adopting AI-assisted software engineering across an enterprise. It defines how teams can share engineering standards, reuse AI tooling, and govern changes across repositories while retaining ownership of their applications.

## Current scope

The platform publishes centralized standards, distributes them with PowerShell, and provides two native Codex plugins. The engineering plugin packages code review and a Git hook. The [lab tools plugin](docs/mcp.md) distributes a local MCP configuration for synthetic development only. Production use is unapproved.

- [AGENTS.md](AGENTS.md) defines development guidelines for contributors and coding agents in this repository.
- [Architecture overview](docs/architecture/overview.md) describes component responsibilities, trust boundaries, and the proposed target architecture.

## Centralized standards

- [Engineering](standards/engineering.md) guides change design, maintainability, interface compatibility, dependency selection, and architecture decisions.
- [Security](standards/security.md) defines control requirements for credentials, permissions, tool execution, repository access, and destructive operations.
- [Testing](standards/testing.md) defines test coverage expectations, verification evidence, and the criteria for completing a change.

AI instructions guide behavior. Enforceable security policies operate through configured harness controls, repository protections, CI gates, and service authorization. Teams adopt the standards within their own repositories and configure controls under their designated policy owners.

### Distribute standards

Use Git and PowerShell to run the script from a platform checkout with all three standards committed and no staged or unstaged changes to those files. Pass the root of a separate Git working tree where you have permission to update `AGENTS.md`.

```powershell
.\scripts\sync-standards.ps1 -TargetRepositoryPath 'C:\work\example-app'
.\scripts\sync-standards.ps1 -TargetRepositoryPath 'C:\work\example-app' -Check
```

The script copies the standards from platform `HEAD` into a marked section of the target root's `AGENTS.md`. It links to the embedded standards and records the approved upstream repository, full commit SHA, and commit-pinned links to the original files. Use a platform commit published upstream for source links that readers can open. The upstream URL is defined in the script independently of checkout remotes. Put application instructions outside the managed section. Sync creates the file if needed, preserves text outside the section, and leaves a current file untouched. Review and commit target changes separately.

Use `-Check` for check-only mode. It performs no writes to the target repository and exits with code 0 when the section matches platform `HEAD`, including its SHA, or code 1 for drift or validation errors. An absent section counts as drift. Invalid repository paths or incomplete, repeated, or malformed markers fail before any write.

Run the distribution tests with `.\tests\sync-standards.tests.ps1`. The tests use temporary Git repositories. Target repository owners control adoption and authorization to write.

## Enterprise engineering plugin

The [enterprise-engineering plugin](plugins/enterprise-engineering/.codex-plugin/plugin.json) packages the [code-review skill](plugins/enterprise-engineering/skills/code-review/SKILL.md). The [enterprise marketplace catalog](.agents/plugins/marketplace.json) points to the plugin directory relative to the repository root. Maintain the skill in the plugin directory.

### Install from a local checkout

From the platform repository root, register the checkout and install the plugin.

```powershell
codex plugin marketplace add .
codex plugin add enterprise-engineering@enterprise-ai-platform
```

### Register from GitHub

After the reviewed catalog and plugin are available in an approved private GitHub repository, register it using your authorized Git access. Replace the example owner and repository with the approved location. This is an alternative to registering a local checkout under the same marketplace name.

```powershell
codex plugin marketplace add your-org/enterprise-ai-platform --ref main
codex plugin add enterprise-engineering@enterprise-ai-platform
```

Use a reviewed tag in place of `main` to stay on a release. Git-backed registration uses the catalog and package at the selected ref. [Codex marketplace documentation](https://developers.openai.com/plugins/build/plugins)

### Verify and use from another repository

From the target repository, confirm the plugin appears in the installed list and that Codex discovers the namespaced skill.

```powershell
codex plugin list --marketplace enterprise-ai-platform --json
codex debug prompt-input "Review the changes." | Select-String "enterprise-engineering:code-review"
```

Open a new Codex session in that repository and select `enterprise-engineering:code-review` from the skill picker, or invoke it by name.

```text
Use $enterprise-engineering:code-review to review my branch against main and run the authorized project checks.
```

You can also specify a pull request, commit range, or working-tree changes. The skill uses the target repository's instructions and adopted enterprise standards, discovers its verification commands, and reports findings, actual check results, and an approval recommendation. Formal approval and merge remain with the repository's designated reviewers.

### Update or remove

For a local source, update the registered checkout to the reviewed release and run `codex plugin add enterprise-engineering@enterprise-ai-platform` again. For a Git source, refresh the configured snapshot first, then reinstall the plugin.

```powershell
codex plugin marketplace upgrade enterprise-ai-platform
codex plugin add enterprise-engineering@enterprise-ai-platform
```

To change a pinned ref, remove the marketplace registration and add it again with the new ref. To uninstall the engineering plugin, run the first command. Run the second only if no other plugin needs the shared marketplace.

```powershell
codex plugin remove enterprise-engineering@enterprise-ai-platform
codex plugin marketplace remove enterprise-ai-platform
```

Codex CLI `0.175.0` provides marketplace refresh for Git sources and has no dedicated `plugin update` or `plugin validate` command. Use native listing and installation to check catalog and package resolution, then verify discovery in a new target-repository session. The `debug prompt-input` check verifies discovery without running a model review.

### Force-push guardrail

Version 1.1.0 includes a local Codex `PreToolUse` hook for shell commands. It denies explicit Git force-push flags and forced refspecs. Install or refresh the plugin using the commands above, then open a new Codex session in the target repository. Confirm `codex features list` shows `hooks` enabled. Open `/hooks`, inspect the plugin's `PreToolUse` definition and script, and approve trust for that definition. Repeat review when Codex reports a changed hook. The Windows command uses Windows PowerShell, and the host execution policy must allow the reviewed script. [Codex hook configuration and trust](https://learn.chatgpt.com/docs/hooks)

To verify activation from another repository, check that the hook is trusted in `/hooks` and ask Codex to run `git status --short`. The hook records a timestamp and decision in `git-force-push.jsonl` under the plugin's `PLUGIN_DATA` directory. It records no command text, arguments, repository path, or credentials. Run `.\tests\force-push-hook.tests.ps1` for denial checks using synthetic JSON inputs.

This is a local guardrail for explicit PowerShell command syntax. Windows PowerShell was tested. Other shells and runtimes remain unverified. Aliases, wrappers, dynamically assembled arguments, Git configuration, nested interpreters, later input to an existing shell, other tools, and sessions with missing, disabled, or untrusted hooks can bypass it. Hook errors or timeouts can also let tool calls proceed, and decision logging is best effort. Enforce **Block force pushes** and restrict deletions on protected branches and tags through active GitHub rulesets. Restrict tag creation where needed to control recreation, tightly scope bypass actors, and require pull requests, reviews, and status checks on branches that need controlled updates. [GitHub ruleset controls](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/available-rules-for-rulesets)

## AI Registry

The [MCP inventory](registry/mcp-servers.json) links server revisions, tools, permissions, authentication and approval scope to plugin capabilities. Follow the [installation, discovery, upgrade and rollback guide](docs/mcp.md). Validate both registries with `./scripts/validate-registry.ps1` and run `./tests/mcp-registry.tests.ps1` for configuration regressions.

The [capability registry](registry/capabilities.json) records ownership, permissions, risk, and governance status for the plugin and its skill. The marketplace supplies the distribution entry and plugin path. The plugin manifest supplies its name, description, and version. The skill frontmatter supplies its name and description, and the skill inherits its package version and distribution through its plugin capability ID.

The current capabilities are experimental and in Draft. The lab pilot has development-only scope. Engineering capabilities remain unapproved and formal evaluations are pending. Platform repository maintainers own the records, and designated policy reviewers own approval decisions. Codex handles installation. Configured project, harness and service policies enforce access independently of registry metadata.

The capability lifecycle is **Draft → Tested → Approved → Deprecated**.

| Stage | Criteria |
| --- | --- |
| Draft | Record ownership, source, supported runtimes, required permissions, and provisional risk. Mark unverified capabilities experimental. |
| Tested | Run relevant checks and capability evaluations against the associated version. Record the actual results and any gaps. |
| Approved | A designated policy reviewer records the decision and its scope after reviewing the evidence and permissions. |
| Deprecated | Record the reason, effective date, and any replacement or migration path. |

Run `.\scripts\validate-registry.ps1` from the platform checkout. It checks required metadata, unique IDs, and source resolution through the marketplace, plugin manifest, and skill frontmatter. Run `.\tests\sync-standards.tests.ps1` for the existing synchronization regression suite.

## Architecture principles

- Adopt existing agent harnesses such as OpenAI Codex and Claude Code. Use their native execution and approval mechanisms wherever they meet platform requirements.
- Keep business logic, deployment decisions, and product ownership in application repositories. Share engineering standards and integrations through the platform.
- AI proposes, software validates, policy authorizes. Enforce critical security and quality requirements through deterministic checks at the point of action.
- Support incremental adoption. Start with repository-level conventions and add shared services only where teams need shared state or coordination.
- Keep the reference implementation portable across organizations and compatible with existing engineering systems.

## Implementation roadmap

Phase 1 has begun with publication of the standards and packaging of the code-review skill. Teams should be able to adopt earlier phases independently.

| Phase | Planned outcome |
| --- | --- |
| 1. Standards and local adoption | Publish specification templates, additional reusable skills and plugins, context conventions, and approved MCP integration guidance. Pilot these materials and the published standards with existing harnesses in one repository. |
| 2. Discovery and governance | Extend the file-based AI Registry as capabilities are added. Introduce the AI Catalog and repository dependency discovery. Add deterministic security and quality checks and risk-based PR governance through existing CI and repository controls. |
| 3. Evaluation and delivery | Establish AI Evals and a Software Factory workflow that takes an approved specification through proposal, validation, and review. Add narrowly scoped engineering agents where they address a measured need. |
| 4. Fleet adoption | Extend execution to multiple repositories with per-repository permissions and review. Expand observability and FinOps so operators can track reliability, usage, and spend across teams. |

Define telemetry and cost requirements in the first pilot so each later phase can be evaluated against a baseline.
