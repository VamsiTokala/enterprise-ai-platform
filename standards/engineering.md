# Engineering standards

This standard applies to human-authored and AI-assisted changes across applications and implementation languages.

## Separation of concerns and maintainability

- Give each component a clear responsibility. Keep business rules separate from infrastructure, external integrations, and presentation concerns. Use explicit interfaces where responsibilities meet.
- Reuse existing components and conventions when they meet the requirement. Introduce abstractions where they clarify a boundary or remove meaningful duplication. Keep control flow and failure handling easy to follow.

## API backward compatibility

- Treat supported interfaces as contracts. Consider callers that rely on request and response shapes, defaults, error behavior, and persisted data created by earlier versions.
- Preserve supported behavior unless a breaking change is explicitly approved. Prefer additive changes and consider how older callers handle additions.
- For an approved breaking change, document affected consumers, deprecation and removal timing, migration steps, and rollout and recovery plans. Use the interface's established compatibility and versioning policy.

## Dependency governance

- Add a dependency only when an existing capability cannot reasonably meet the requirement. Evaluate maintenance status, license compatibility, known vulnerabilities, and direct and transitive impact under the project's dependency approval process.
- Record the dependency and version through the project's dependency management mechanism. Use reproducible resolution where supported. Assign ownership for updates and removal.

## Change scope and architecture decisions

- Keep changes within the agreed objective and preserve unrelated work. Raise scope changes with the designated owner before proceeding.
- Before implementing a new capability, record its intended behavior, boundaries, acceptance criteria, and validation plan. Capture security-sensitive assumptions and identify the policy owner responsible for resolving them.
- For changes to shared interfaces, responsibility boundaries, or significant operational tradeoffs, record the decision, alternatives considered, consequences, and owner in the project's established decision record.

Apply the [security standard](security.md) to execution and the [testing standard](testing.md) to verification.
