# Enterprise AI Development Platform

This repository is an application-independent reference implementation for adopting AI-assisted software engineering across an enterprise. It defines how teams can share engineering standards, reuse AI tooling, and govern changes across repositories while retaining ownership of their applications.

## Current scope

The platform publishes centralized standards, provides a local PowerShell script to distribute them, and includes a reusable code-review skill. The AI Registry and MCP integrations are planned.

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

## Code-review skill

Open the target repository in Codex with the [code-review skill](.agents/skills/code-review/SKILL.md) available under `.agents/skills/code-review/`. To reuse it in another repository, place the skill in that repository's `.agents/skills/code-review/` directory through its normal review process. [Codex skill locations](https://developers.openai.com/api/reference/cli)

Invoke it in a review request like this.

```text
Use $code-review to review my branch against main and run the authorized project checks.
```

You can also specify a pull request, commit range, or working-tree changes. The skill uses the target repository's instructions and adopted enterprise standards, discovers its verification commands, and reports findings, actual check results, and an approval recommendation. Formal approval and merge remain with the repository's designated reviewers.

## Architecture principles

- Adopt existing agent harnesses such as OpenAI Codex and Claude Code. Use their native execution and approval mechanisms wherever they meet platform requirements.
- Keep business logic, deployment decisions, and product ownership in application repositories. Share engineering standards and integrations through the platform.
- AI proposes, software validates, policy authorizes. Enforce critical security and quality requirements through deterministic checks at the point of action.
- Support incremental adoption. Start with repository-level conventions and add shared services only where teams need shared state or coordination.
- Keep the reference implementation portable across organizations and compatible with existing engineering systems.

## Implementation roadmap

Phase 1 has begun with publication of the standards and the code-review skill. Teams should be able to adopt earlier phases independently.

| Phase | Planned outcome |
| --- | --- |
| 1. Standards and local adoption | Publish specification templates, additional reusable skills and plugins, context conventions, and approved MCP integration guidance. Pilot these materials and the published standards with existing harnesses in one repository. |
| 2. Discovery and governance | Introduce the AI Registry and AI Catalog, including repository dependency discovery. Add deterministic security and quality checks and risk-based PR governance through existing CI and repository controls. |
| 3. Evaluation and delivery | Establish AI Evals and a Software Factory workflow that takes an approved specification through proposal, validation, and review. Add narrowly scoped engineering agents where they address a measured need. |
| 4. Fleet adoption | Extend execution to multiple repositories with per-repository permissions and review. Expand observability and FinOps so operators can track reliability, usage, and spend across teams. |

Define telemetry and cost requirements in the first pilot so each later phase can be evaluated against a baseline.
