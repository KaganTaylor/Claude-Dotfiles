---
name: statusline-color
description: Change the accent color of the kit's statusline progress bars. Use when the user says "/kit:statusline-color <name>", "change my statusline color to X", or asks to switch the statusline theme.
---

# statusline-color

Changes the accent color the kit's statusline uses for its progress bars and model name.

## Valid colors

`gray`, `orange`, `blue`, `teal`, `green`, `lavender`, `rose`, `gold`, `slate`, `cyan`

## Steps

1. Parse the color name from the request (e.g. `/kit:statusline-color blue` → `blue`).
2. If it isn't one of the valid colors (case-insensitive), list the valid options and stop
   without writing anything.
3. Write the lowercase name as the only contents of `statusline-color.txt` in the kit
   folder: `~/.claude/kit/statusline-color.txt` (or `$CLAUDE_CONFIG_DIR/kit/` when that
   variable is set). Overwrite whatever is there.
4. Confirm which color is active. It takes effect on the next statusline render; no restart.
