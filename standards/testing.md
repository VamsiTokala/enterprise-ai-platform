# Testing standards

## Unit and integration testing

- Use unit tests to verify observable behavior in isolation with controlled inputs. Keep tests deterministic and independent of execution order.
- Use integration tests to verify interactions across affected components and supported entry points, including data exchange and failure handling. Use representative dependencies or environments where the behavior under test depends on them.

## Boundary, negative, and regression scenarios

- Select cases from the acceptance criteria and changed behavior. Cover relevant input limits, invalid or missing data, and dependency failures. Where applicable, check denied actions, retries, and partial failures for the expected error and resulting state.
- For a defect fix, add or update a regression test that fails for the original defect and passes after the fix where feasible. When automated coverage is impractical, record the reason and the repeatable verification performed.
- For affected supported interfaces, exercise representative existing callers or data alongside the new behavior.

## Verification evidence

- Run applicable checks through the project's normal entry points. Use deterministic checks for build, tests, security, and dependencies as relevant to the change. For documentation, check links, terminology, and consistency with related documents.
- Record the revision or working tree tested, commands or check identifiers, relevant environment details, and observed results. Identify failed, skipped, and blocked checks and state what remains unverified. A proposed test or an AI-generated assessment is not evidence of execution.

## Definition of done

- The change meets its acceptance criteria, and verification covers the affected behavior and relevant failure cases.
- Required checks pass, or the designated owner records an exception where policy permits it. The review includes actual results and any remaining verification gaps.
- Affected documentation is current, and applicable review and release gates have been satisfied for the stage being reported.
