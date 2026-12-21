# Memora Guidelines

- Design features around the full user flow. Fix defects at the boundary that owns the behavior, and review related entry points before changing shared logic. Avoid stacking local patches.
- Keep agent-facing docs and code comments brief. Record project-specific constraints and non-obvious decisions.
- Add tests only for meaningful gaps in existing coverage.
- When a feature needs visual or interaction review, use Computer Use or screenshots with sample data.
- Keep the bundle ID and Developer ID team stable across test and release builds. Test permissions with `/Applications/Memora.app`. Use ad hoc builds only for development checks.

See the [development notes](docs/development.en.md) for build and test commands.
