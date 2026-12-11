---
name: code-review
description: Review a pull request, commit range, or working-tree change for defects, missing tests, and readiness for approval.
---

# Code review

## Establish scope and instructions

- Identify the repository and change under review. Record the base and head revisions or the working-tree scope, including staged, unstaged, and relevant new files when requested. Keep findings tied to the reviewed change. Read surrounding code and affected callers as needed to establish impact.
- Read applicable repository instructions, including root and path-specific guidance, and identify the enterprise standards adopted by the target. Look for a managed standards section in the root `AGENTS.md` or an approved reference to the engineering, security, and testing standards. Record any missing guidance or uncertain review scope.
- Use the change description, specification, and acceptance criteria to establish intended behavior. Flag unresolved business requirements as questions and identify which conclusions depend on the answers.

## Review and verify

- Trace changed behavior through its entry points, callers, and state transitions. Review business correctness, security, performance, concurrency, maintainability, and backward compatibility where the change affects them. Use the applicable standards as review criteria.
- Map changed behavior and relevant failure modes to existing tests. Identify missing or inadequate coverage by naming the scenario and the observable outcome a test should assert.
- Discover the project's build and test commands in repository instructions, contributor documentation, CI workflows, and build configuration. Inspect verification entry points and relevant changes to their scripts or configuration before running them. Run applicable authorized checks against the revision or working tree under review. If a command is unsafe, unauthorized, or blocked by prerequisites, record the gap and continue with checks you can run.
- Keep the review advisory. Leave source code unchanged during review and never submit a pull request approval or merge changes.

## Report the review

- List actionable findings highest severity first. For each, give the severity, file and line, triggering conditions, impact, and recommended correction. State the supporting evidence, such as a traced code path or observed check result.
- Separate verified findings from assumptions and open questions. For each unresolved concern, state what evidence would confirm it. If there are no actionable findings, state that and include any coverage gaps.
- Report actual build and test results with commands, the revision or working tree checked, and observed outcomes. Identify failed, skipped, and blocked checks and explain what remains unverified.
- Recommend whether the change is ready for approval, needs changes, or requires more evidence. Tie the recommendation to findings and verification gaps. Formal approval belongs to the designated reviewers.
