# Platform architecture overview

The Enterprise AI Development Platform provides shared engineering capabilities to independently owned application repositories. The [centralized standards](../../README.md#centralized-standards) are published and can be distributed using a local PowerShell script. The [enterprise engineering plugin](../../README.md#enterprise-engineering-plugin) packages the code-review skill for installation through a native Codex marketplace. The [file-based AI Registry](../../README.md#ai-registry) records governance metadata for both capabilities. The remaining components and workflows described here are proposed.

## Component responsibilities

| Capability | Responsibility and boundary |
| --- | --- |
| Centralized AI engineering standards | Publish versioned guidance, specifications, and control requirements. Application teams adopt compatible versions. Enforcement belongs to CI, repository rules, and service authorization. |
| Agent skills and plugins | Package reusable instructions and integrations for existing harnesses. The enterprise engineering plugin includes an advisory review skill and an experimental local force-push hook. Codex handles hook trust and tool execution. Repository rulesets enforce restrictions at the remote. |
| AI Registry | Track capability ownership, version, risk, and governance status. The current registry is a versioned file validated against the native marketplace and plugin sources. Runtime enforcement remains with configured controls. |
| AI Catalog and dependency discovery | Provide a searchable view of repositories, AI assets, and their declared or discovered dependencies. Track provenance and freshness. Use the Registry for approval status. |
| MCP integrations | Expose approved external tools and context through existing MCP clients and servers. Scope identities and permissions to the task. The destination service authorizes each operation. |
| Context engineering | Assemble task-relevant instructions, specifications, and source material from permitted sources. Retain provenance and filter sensitive content before it reaches a model. |
| Security guardrails | Enforce least privilege and data access at trust boundaries. Apply deterministic controls such as secret scanning, tool allowlists, and repository protections where applicable. |
| Specification-driven development | Capture intent, constraints, and acceptance criteria in versioned specifications. Link proposals, validation results, and review decisions to the specification. |
| AI Evals | Measure agent and workflow behavior against versioned scenarios and datasets. Use results to guide adoption and changes alongside deterministic security and quality checks. |
| Software Factory | Coordinate the path from an approved specification to a reviewable change and its validation evidence. Reuse repository workflows, CI, and existing deployment systems. |
| Engineering agents | Perform bounded tasks such as drafting changes or reviewing code through an approved harness. Operate within delegated tool and repository permissions. |
| Risk-based PR governance | Apply rules based on factors such as affected paths, sensitive dependencies, and change scope. Require the checks and reviewers set by policy, and enforce merge decisions through the repository host. |
| Multi-repository execution | Coordinate related changes across repositories with independent permissions, validation, and review. Record partial progress and track dependencies between changes. |
| Observability and FinOps | Capture workflow outcomes, latency, usage, and attributable costs. Use existing telemetry and billing systems where feasible, with collection and retention controls for sensitive data. |

## Boundaries and execution flow

1. **Platform and application.** The platform publishes shared standards and tooling. Each application repository owns its code, specifications, tests, and release workflow. It can adopt the shared assets incrementally.
2. **Harness and tools.** An approved harness loads versioned instructions and task context, then uses delegated credentials to access approved tools. Repository content, retrieved data, and tool responses remain untrusted inputs. MCP servers and downstream services enforce access independently of model instructions.
3. **Proposal and validation.** An agent produces a candidate change tied to the specification. The application repository's CI runs deterministic checks and records the results. AI Evals supply additional evidence about agent behavior where relevant.
4. **Validation and authorization.** The repository host applies required checks, reviewer rules, and merge permissions under risk-based policy. Model output carries no authorization to merge, deploy, or expand permissions. Each repository applies its own gates in a coordinated change.
5. **Execution and telemetry.** Workflow components emit outcome, usage, and cost metadata to approved collection points. Apply redaction and retention policy before storing telemetry.

Begin with versioned files, one pilot repository, and existing harness and CI features. Add shared storage or orchestration when Registry ownership, Catalog discovery, or cross-repository coordination has a demonstrated need.
