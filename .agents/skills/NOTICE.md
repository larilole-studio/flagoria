# pstack subset notice

This directory holds a thin, Codex-readable subset of [pstack](https://github.com/cursor/plugins/tree/main/pstack).

- Upstream: https://github.com/cursor/plugins/tree/main/pstack
- Commit: `aa9d1dfec8a1e0a24e6cd71fb4f85d8ce66e75cb`
- Plugin version: 0.15.51
- License: MIT (see `LICENSE` in this directory; copyright 2026 Lauren Tan)

Copied skill folders:

- `poteto-mode` (SKILL.md, worker.md, and the playbooks listed in its "This repository copy" section)
- `principle-subtract-before-you-add`
- `principle-guard-the-context-window`
- `principle-sequence-verifiable-units`
- `principle-prove-it-works`
- `principle-fix-root-causes`
- `principle-encode-lessons-in-structure`
- `principle-minimize-reader-load`
- `principle-laziness-protocol`
- `principle-build-the-lever`

Omitted from the upstream plugin: other principle and workflow skills, poteto-mode playbooks not listed above, `scripts/` (including `watch-pr`), and `references/bugbot-triage.md`.

The only intentional edit to copied skill text is the "This repository copy" section and the playbook inventory in `poteto-mode/SKILL.md`, so steps that name an unvendored or Cursor-only skill or tool are optional. Principle leaves and the vendored playbooks are verbatim.

`.claude/skills/<name>` entries are symlinks to these folders so Claude Code can load them from its documented project path.
