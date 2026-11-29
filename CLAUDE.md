# Working on this repo

This repo is a Claude Code plugin marketplace with one plugin, `kit` (`plugins/kit`). Other
people install it from GitHub and auto-update from `main`, so **every push ships to every
user**. Read README.md for what it does and how it installs.

## Rules

- **Never commit anything personal or secret**: API keys, tokens, machine names, usernames or
  absolute paths (`C:\Users\...`). Paths in skills and scripts are relative to
  `~/.claude` / `$CLAUDE_CONFIG_DIR` or `${CLAUDE_PLUGIN_ROOT}`.
- **Windows PowerShell 5.1 compatible**: hooks run under `powershell.exe`, not `pwsh`. No
  `??`, `?.`, ternaries, `&&`/`||`, or `ConvertFrom-Json -AsHashtable`. Write JSON with
  `ConvertTo-KitJson` (lib/kit.ps1), never `ConvertTo-Json`: it keeps settings.json's
  formatting.
- **Don't overwrite users' files.** Settings go through the layer merge in `lib/kit.ps1`
  (a key is written when missing, or when the layer changed it and the user hadn't). Back up
  before any write (`Backup-KitFile`). Never add a key to `layers/shared.json` that a user
  would reasonably set themselves. Personal preferences go in `layers/personal.json`.
- **Hooks must be fast and never fail loudly.** `session-start.ps1` only prints a
  `systemMessage` when the user has to know or do something, and says exactly what to run.
- No `version` in plugin.json or marketplace.json: users then get every commit. If one is
  added, it has to be bumped on every change or nobody updates.
- A skill renamed or removed changes `/kit:<name>` for everyone: mention it in the commit message.

## Testing

Test against a throwaway config folder, never the real `~/.claude`:

```bash
export CLAUDE_CONFIG_DIR="$(mktemp -d)"     # Git Bash; the kit and claude both honour it
echo '{"source":"startup"}' | powershell -NoProfile -ExecutionPolicy Bypass -File plugins/kit/hooks/session-start.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File install.ps1 -NoTerminal -Source "$(pwd -W)"   # local marketplace
```

To check what a real session sees, without the hook writing settings:
`KIT_MANAGE_SETTINGS=0 claude -p --plugin-dir plugins/kit "list your kit: agents and skills"`.

Before pushing: `claude plugin validate .` and `claude plugin validate plugins/kit` (push.ps1
runs both). The warnings about version, icon and privacy URL are expected.
