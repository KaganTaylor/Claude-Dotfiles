# Claude-Dotfiles

My [Claude Code](https://code.claude.com) skills and plugins, published openly for anyone to
use. They come as one Claude Code plugin, **`kt`** (my initials), which **keeps itself up to
date**: once it's installed, you never need to do anything to get new versions.

**Windows only.** The hooks and statusline are PowerShell. (On macOS/Linux the hooks would
fail at every session start, so don't install it there.)

## What you get

| | What | How to use it |
|---|---|---|
| 🧭 | **Orchestrator mode**: Claude delegates big tasks to right-sized subagents and keeps its own context light | `/kt:orchestrate <task>` |
| 🗂️ | **Thin CLAUDE.md**: sets up a project's CLAUDE.md as a short router that points to per-area docs | `/kt:init` |
| 📊 | **Statusline**: model and effort, context use, and your 5-hour and weekly usage with reset times | automatic; `/kt:statusline-color blue`, `/kt:statusline-config hide the folder` |
| 🔔 | **Windows notifications** when Claude is waiting for you or has finished | automatic |
| 📚 | **Current library docs** through [Context7](https://context7.com), so answers about React, Prisma, etc. use today's docs | automatic |
| 📝 | **Plan reminder**: in plan mode, plans say which subagent does what | automatic |
| 🩺 | **A setup check** at the start of each session that tells you, in one line, if anything needs doing | `/kt:doctor` for the full report |

## Everything in this repo

**Skills** (commands, as `/kt:<name>`)
- `orchestrate`: delegates a big task to right-sized subagents and keeps the main context light
- `init`: sets up a project's CLAUDE.md as a thin router to per-area docs
- `doctor`: checks the kt setup on this machine and explains what needs doing
- `statusline-color`: changes the accent color of the statusline's progress bars
- `statusline-config`: adds, removes or toggles statusline items and layout

**Hooks** (PowerShell, run automatically)
- Session start: applies kt's settings, injects the always-on rules, and prints a one-line message only when something needs doing
- Prompt submit: the plan reminder, so plans say which subagent does what
- Notifications: a Windows notification when Claude is waiting for you or has finished

**Always-on pieces**
- Statusline: model and effort, context use, and 5-hour and weekly usage with reset times
- Context7 MCP server and its rule, so library questions use current docs
- Settings layers: `shared.json` (for everyone) and `personal.json` (the owner's preferences), merged without overwriting your own values

**Scripts**
- `install.ps1`: sets up the plugin from a clone, optionally with the personal profile
- `push.ps1`: the owner's validate, commit, push and update-this-machine command
- `enable-voice.ps1`: turns on speech-to-text (`/voice`) on one machine
- `terminal/`: Windows Terminal and PowerShell profile tweaks (Ctrl+Shift+T opens in the current folder)

**Repo files**
- `.claude-plugin/marketplace.json`: the marketplace that publishes the plugin
- `CLAUDE.md`: working rules for editing this repo
- `LICENSE`: MIT

## Install

### Ask Claude to do it (easiest)

Open Claude Code and paste:

> Install the kt plugin from https://github.com/KaganTaylor/Claude-Dotfiles by following the
> "Setup steps for Claude" section of its README.

### Or do it yourself

In a terminal:

```
claude plugin marketplace add KaganTaylor/Claude-Dotfiles
claude plugin install kt@claude-dotfiles
```

Then restart Claude Code. The first session sets up the statusline and auto-updates, and a
`kt:` message says what it changed. Run `/kt:doctor` any time to check.

## Setup steps for Claude

*Instructions for a Claude Code agent installing this for a user.*

1. Check the machine is Windows. If not, stop and tell the user kt is Windows-only.
2. Check `claude` and `git` are on PATH. If git is missing, ask the user to install Git for Windows.
3. Run `claude plugin marketplace add KaganTaylor/Claude-Dotfiles`, then
   `claude plugin install kt@claude-dotfiles`. Don't clone the repo, and don't copy files
   into `~/.claude` or edit `settings.json` by hand: the plugin does its own setup.
4. Tell the user to restart Claude Code and then run `/kt:doctor`. Mention that:
   - kt updates itself;
   - if they already had their own statusline, it is kept (the doctor says how to switch);
   - `/kt:orchestrate` is the main command to try.

## Staying up to date

Nothing to do. Auto-update is turned on for this marketplace. Claude Code checks a few
minutes into a session and loads the new version next time you start it (or straight
away with `/reload-plugins`). To update immediately:

```
claude plugin marketplace update claude-dotfiles
claude plugin update kt@claude-dotfiles
```

## What it changes on your machine

- **`~/.claude/settings.json`**: only two keys. `statusLine` points at kt's statusline,
  and `extraKnownMarketplaces.claude-dotfiles` turns on auto-update. They're written only when
  missing: **a value you set yourself is never overwritten**. A backup is saved in
  `~/.claude/kt/backups/` before any write. To stop kt writing settings at all, set the
  environment variable `KT_MANAGE_SETTINGS=0`.
- **`~/.claude/kt/`**: a stable copy of the statusline script, your statusline color and
  layout choices, the doctor launcher, and `state.json` (what kt last applied).
- **Context7** gets your library-doc questions (not your code). It needs no account; a free key
  from context7.com raises its rate limit.

### Uninstall

```
claude plugin uninstall kt@claude-dotfiles
claude plugin marketplace remove claude-dotfiles
```

Then delete `~/.claude/kt` and remove `statusLine` from `~/.claude/settings.json`.

## Optional extras (Windows)

These need a clone of this repo:

- `./enable-voice.ps1` turns on Claude Code's speech-to-text (`/voice`, hold Space) on that
  machine only. Audio goes to Anthropic for transcription, and it needs a claude.ai login.
- `./terminal/setup-terminal.ps1` makes Ctrl+Shift+T in Windows Terminal open the new tab in
  the current folder.

## Making your own version

Fork the repo. Then change `KtRepoSlug` in `plugins/kt/lib/kt.ps1`, the `repo` in
`plugins/kt/layers/shared.json`, and the owner in `.claude-plugin/marketplace.json`, and
install from your fork instead. Pushing to this repo is limited to its owner, so a push from
anyone else is simply refused.

## For the owner (my machines)

```powershell
git clone https://github.com/KaganTaylor/Claude-Dotfiles.git
cd Claude-Dotfiles
./install.ps1 -Profile personal     # plugin + personal settings + terminal tweaks; tidies the old copy-based setup
```

- **Change kt** by editing files in this clone, then `./push.ps1`. It validates the plugin,
  commits, pushes, and updates this machine at once. The other machines follow by themselves.
- **Made a skill straight in `~/.claude/skills`?** The session check notices and says
  "Only on this machine". Run `./push.ps1 -Adopt <name>` to move it into kt (it becomes
  `/kt:<name>`). If it should stay local, add its name to `"ignore"` in `~/.claude/kt/state.json`.
- **Personal settings** (model, effort levels, permission mode, attribution…) are in
  `plugins/kt/layers/personal.json`. They're applied only where `install.ps1 -Profile personal`
  was run, with the same rule: a value changed on the machine itself is left alone. The
  session check also reminds you when this clone has changes you haven't pushed.

### Layout

```
.claude-plugin/marketplace.json   the marketplace (one plugin: kt)
plugins/kt/
  .claude-plugin/plugin.json      plugin manifest (no "version": every commit is an update)
  skills/                         orchestrate, init, doctor, statusline-color, statusline-config
  hooks/                          hooks.json, session-start (rules, setup, checks), notify, plan reminder
  rules/                          always-on instructions, injected at session start
  statusline/                     statusline.ps1 and its default color/layout
  layers/                         settings kt manages: shared.json (everyone), personal.json (owner)
  lib/kt.ps1                      shared code (settings merge, checks)
  .mcp.json                       Context7
install.ps1  push.ps1  enable-voice.ps1  terminal/
```

## License

MIT. See [LICENSE](LICENSE).
