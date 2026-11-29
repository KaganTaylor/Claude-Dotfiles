---
name: doctor
description: Check the kt plugin's setup on this machine and explain what, if anything, needs doing. Use when the user runs /kt:doctor, asks whether their kt/dotfiles setup is working, or a "kt:" session message asked them to.
---

# doctor

1. Run kt's check (Windows only). It repairs nothing that is the user's own: it only
   refreshes kt's copy of the statusline and fills in settings kt manages that
   are missing.

   ```
   powershell -NoProfile -ExecutionPolicy Bypass -File "$HOME/.claude/kt/doctor.ps1"
   ```

   Use `$CLAUDE_CONFIG_DIR/kt/doctor.ps1` instead when `CLAUDE_CONFIG_DIR` is set. If the file
   doesn't exist, kt's SessionStart hook has never run: tell the user to start a new
   session, and if it still doesn't appear, check `/plugin` shows `kt@claude-dotfiles` as
   enabled. On macOS or Linux, explain that kt's hooks and statusline are Windows-only,
   while its skills, agents and Context7 server still work.

2. Report the result in plain language: first anything under "Needs attention", each with
   the exact command or step that fixes it, then a one-line summary of what is fine.
   `YOURS key = …` means the user's own value is kept in place of kt's. That is fine,
   and is only worth mentioning if they asked about that setting.

3. Offer to run a suggested fix only when it is a command on this machine. Don't run
   `push.ps1` or delete files without the user saying yes.

Updates: kt updates itself from GitHub in the background (auto-update is on for the
`claude-dotfiles` marketplace). To update right now, run
`claude plugin marketplace update claude-dotfiles` and then `claude plugin update kt@claude-dotfiles`,
then `/reload-plugins`.
