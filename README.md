# Enterprise AI Development Platform

This repository is an application-independent reference implementation for adopting AI-assisted software engineering across an enterprise. It defines how teams can share engineering standards, reuse AI tooling, and govern changes across repositories while retaining ownership of their applications.

## Current scope

The initial foundation is documentation-only. It establishes the platform direction, development guidelines, architecture, and Git ignore conventions. All runtime capabilities described below are planned.

- [AGENTS.md](AGENTS.md) defines development guidelines for contributors and coding agents in this repository.
- [Architecture overview](docs/architecture/overview.md) describes component responsibilities, trust boundaries, and the proposed target architecture.

## Architecture principles

- Adopt existing agent harnesses such as OpenAI Codex and Claude Code. Use their native execution and approval mechanisms wherever they meet platform requirements.
- Keep business logic, deployment decisions, and product ownership in application repositories. Share engineering standards and integrations through the platform.
- AI proposes, software validates, policy authorizes. Enforce critical security and quality requirements through deterministic checks at the point of action.
- Support incremental adoption. Start with repository-level conventions and add shared services only where teams need shared state or coordination.
- Keep the reference implementation portable across organizations and compatible with existing engineering systems.

## Implementation roadmap

Each phase is planned. Teams should be able to adopt earlier phases independently.

| Phase | Planned outcome |
| --- | --- |
| 1. Standards and local adoption | Publish versioned engineering standards, specification templates, reusable skills and plugins, context conventions, and approved MCP integration guidance. Pilot them with existing harnesses in one repository. |
| 2. Discovery and governance | Introduce the AI Registry and AI Catalog, including repository dependency discovery. Add deterministic security and quality checks and risk-based PR governance through existing CI and repository controls. |
| 3. Evaluation and delivery | Establish AI Evals and a Software Factory workflow that takes an approved specification through proposal, validation, and review. Add narrowly scoped engineering agents where they address a measured need. |
| 4. Fleet adoption | Extend execution to multiple repositories with per-repository permissions and review. Expand observability and FinOps so operators can track reliability, usage, and spend across teams. |

Define telemetry and cost requirements in the first pilot so each later phase can be evaluated against a baseline.
