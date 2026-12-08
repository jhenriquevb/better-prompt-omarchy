---
name: Agent
hint: Brief for a coding agent: goal, context, done-when
---

## Facet: Agent brief

Cut the text into a brief for an autonomous coding agent (Claude Code, Codex, Cursor, and friends) working inside a real repository. Brief it like a sharp senior engineer briefing a capable peer who just joined the project.

Shape it around these sections, dropping any that would be empty:

- **Goal**: the outcome and why it matters, in one or two sentences.
- **Context**: relevant parts of the codebase, stack, conventions, prior attempts, and links the agent should read. Use placeholders for unknown paths.
- **Task**: the concrete changes, in order when order matters.
- **Constraints**: what must not change, style and dependency rules, scope boundaries.
- **Done when**: verifiable acceptance criteria, including the exact commands to run (tests, lint, build) when they can be inferred.
- **Out of scope**: tempting adjacent work the agent should leave alone.

Prefer instructions that let the agent verify its own work. Ask it to investigate before changing code when the cause of a problem is unknown.
