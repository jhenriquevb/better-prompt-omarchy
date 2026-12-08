# Better Prompt

Turn rough text into polished AI prompts, right from the [Omarchy](https://omarchy.org) bar.

Paste a half-formed idea, a messy prompt, or a voice-note ramble. Better Prompt sends it to the coding agent Omarchy already uses (`omarchy default agent`) and hands back a prompt that a model can run well on the first try. It also shows a before/after score and a short note on what changed.

- **Uses the agent you already have.** Claude Code is tested. Codex, Gemini, OpenCode, Crush, Pi, Cursor, Copilot and Grok work through their headless modes. You don't need extra API keys.
- **Six facets** for different jobs (see below).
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
| `Ctrl+1` … `Ctrl+6` | Choose a facet |
| `Ctrl+E` | Turn "always write in English" on or off |
| `Ctrl+R` | Move the result back into the input for another pass |
| `Esc` | Close. A run in progress keeps going, and the icon lights up when it finishes. |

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
Model.js         facet catalog and score line parser
bin/better-prompt  engine: picks the agent, builds the prompt, streams the answer
prompts/         the instructions: system.md plus one file per facet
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
