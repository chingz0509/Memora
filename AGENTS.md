# Repository Guidelines

- Keep agent-facing docs and code comments brief. Record project-specific constraints, invariants, and surprising decisions. Omit common knowledge and explanations the code already provides.
- Add unit tests for meaningful behavior changes or regressions that existing tests miss. Avoid duplicate and implementation-detail tests.
- Fix root causes at the appropriate module boundary. Check related flows and existing callers before adding a local workaround.
