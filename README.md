# Better Prompt

Turn rough text into polished AI prompts, right from the [Omarchy](https://omarchy.org) bar.

Paste a half-formed idea, a messy prompt, or a voice-note ramble. Better Prompt sends it to the coding agent Omarchy already uses (`omarchy default agent`) and hands back a prompt that a model can run well on the first try. It also shows a before/after score and a short note on what changed.

<p align="center">
  <img src="docs/demo.gif" width="720" alt="Better Prompt turning a vague bug report into a structured brief for a coding agent">
</p>

- **Uses the agent you already have.** Claude Code is tested. Codex, Gemini, OpenCode, Crush, Pi, Cursor, Copilot and Grok work through their headless modes. You don't need extra API keys.
- **Six facets** for different jobs, plus any you write yourself (see below).
- **History.** Your last 50 results are saved on your machine. Press `Ctrl+H` to open one again.
- **Refine loop.** Ask for changes like "shorter", "add examples" or "aim it at Codex" and it revises its last result.
- **Clipboard mode.** Right-click the icon and your clipboard is replaced with the improved version. A notification tells you when it's done.
- **Native look.** Built with the Omarchy shell's own components, so it follows your theme, fonts and keyboard-panel conventions.

## Install

```bash
omarchy plugin add https://github.com/jhenriquevb/better-prompt-omarchy.git --enable
```

The icon appears on the right side of the bar. To move it:

```bash
omarchy bar move better-prompt --section center
```

If you haven't chosen a default agent yet, choose one now:

```bash
omarchy default agent claude
```

## Use it

| Action | What happens |
|---|---|
| Left click | Opens the panel. If the input is empty, it is filled from the clipboard. |
| Right click | Improves the clipboard contents in place and notifies you when done. |
| Middle click | Switches to the next default facet. |

Inside the panel:

| Key | Action |
|---|---|
| `Ctrl+Enter` | Improve the text, or apply the refine request if you typed one. Press again to stop. |
| `Ctrl+Y` | Copy the result and close |
| `Ctrl+1` … `Ctrl+9` | Choose a facet |
| `Ctrl+H` | Open the history (`↑`/`↓` to choose, `Enter` to restore, `Esc` to go back) |
| `Ctrl+E` | Turn "always write in English" on or off |
| `Ctrl+R` | Move the result back into the input for another pass |
| `Esc` | Close. A run in progress keeps going, and the icon lights up when it finishes. |

<p align="center">
  <img src="docs/result.png" width="560" alt="A finished Agent prompt with its before/after score, the note on what changed, and the refine field">
</p>

### Facets

| # | Facet | Best for |
|---|---|---|
| 1 | **Polish** | Everyday tasks. Makes the goal clear, adds missing context, defines the deliverable. |
| 2 | **Agent** | Coding agents such as Claude Code, Codex and Cursor. Produces a brief with Goal, Context, Task, Constraints, Done when and Out of scope. |
| 3 | **Blueprint** | Complex prompts. Produces a fully structured prompt using XML tags. |
| 4 | **Distill** | Prompts that run too long. Produces the shortest prompt that still does the job. |
| 5 | **Amplify** | Creative, design and strategy work. Produces an ambitious, detailed prompt. |
| 6 | **Interrogate** | Vague requests. Lists the questions you should answer first, plus a prompt with blanks for the answers. |

Missing details are never made up. They show up as placeholders like `[TARGET AUDIENCE]` for you to fill in.

### Your own facets

A facet is a Markdown file of instructions. To add your own, put it in `~/.config/better-prompt/facets/<id>.md`. It appears in the panel the next time you open it:

```markdown
---
name: Commit
hint: One conventional commit message
---

## Facet: Commit

Cut the text into a prompt that asks for a single Conventional Commits
message (type, optional scope, imperative subject, no body).
```

The frontmatter is optional. `name` and `hint` set the label and the tooltip, and `glyph` picks a Nerd Font icon (custom facets get a lightbulb by default). A file named like a built-in facet, for example `distill.md`, replaces it. Run `bin/better-prompt --facets` to see the full list.

### History

Each result is saved to `~/.local/state/better-prompt/history.jsonl` together with its input, facet and score. Only the newest 50 are kept, and nothing leaves your machine. You can clear it from the history view or with `bin/better-prompt --clear-history`. To stop saving results, set `BETTER_PROMPT_HISTORY=0`.

<p align="center">
  <img src="docs/history.png" width="560" alt="The history view listing past results, with a custom Commit facet next to the built-in ones">
</p>

### Keybinding

Add this to `~/.config/hypr/bindings.lua`:

```lua
o.bind("SUPER + ALT + P", "Better Prompt", "omarchy-shell better-prompt toggle")
o.bind("SUPER + ALT + SHIFT + P", "Better Prompt: clipboard", "omarchy-shell better-prompt clipboard")
```

IPC methods: `open`, `close`, `toggle`, `clipboard`.

## Settings

The settings are stored in this widget's entry in `~/.config/omarchy/shell.json`:

```bash
omarchy bar set better-prompt facet agent         # default facet
omarchy bar set better-prompt english true --json # always write prompts in English
```

Environment overrides for the engine:

| Variable | Effect |
|---|---|
| `BETTER_PROMPT_AGENT` | Use a specific agent instead of Omarchy's default |
| `BETTER_PROMPT_MODEL` | Pass `--model` to the agent, for example `haiku` to get faster results |
| `BETTER_PROMPT_HISTORY` | Set to `0` to stop saving results |

## Troubleshooting

If something goes wrong, the panel tells you what to do in plain words instead of showing the agent's raw output:

- **"claude is not signed in"**: run `claude` in a terminal once and sign in. For other agents the message names the right command, such as `codex login`.
- **"hit its usage limit"**: your plan's limit was reached. The message includes the agent's own note about when it resets.
- **"could not reach its servers"**: check your connection.

## Command line

The engine also works on its own:

```bash
bin/better-prompt "make me a script that backs up my dotfiles"
bin/better-prompt -f agent < rough-notes.md
bin/better-prompt --clipboard -f distill
bin/better-prompt -f polish --previous "$(wl-paste)" -r "make it shorter" "original rough text"
```

Run `bin/better-prompt --help` to see every option.

## How it works

```
Panel.qml        bar icon + panel (Omarchy shell / Quickshell)
Model.js         facet list, score line and history helpers
bin/better-prompt  engine: picks the agent, builds the prompt, runs it, saves the history
prompts/         the instructions: system.md plus one file per built-in facet
```

For Claude Code, the engine runs `claude -p` with its own system prompt, with no tools, no MCP servers and no saved session. It runs from an empty temporary directory so that no project `CLAUDE.md` gets mixed in. Text comes back as JSON chunks, one per line. The panel collects them while placeholder lines pulse, then shows the finished prompt all at once.

To change how prompts are rewritten, edit the files in `prompts/`. They are plain Markdown.

## Develop

```bash
git clone https://github.com/jhenriquevb/better-prompt-omarchy.git
ln -s "$PWD/better-prompt-omarchy" ~/.config/omarchy/plugins/better-prompt
omarchy plugin enable better-prompt
```

The shell's file watcher does not follow symlinks, so after you edit QML run `omarchy restart shell` to pick up the changes.

## License

MIT
