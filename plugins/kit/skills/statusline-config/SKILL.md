---
name: statusline-config
description: Add, remove or toggle items in the kit's statusline (folder, model, effort, bars, percentages, reset times, layout). Use when the user says "/kit:statusline-config", "hide the folder from my statusline", "add reset times back", "turn off the context bar", "use the two-line layout", or otherwise asks to change what the status line shows.
---

# statusline-config

Controls which segments and fields the kit's statusline renders, through
`~/.claude/kit/statusline-config.json` (or `$CLAUDE_CONFIG_DIR/kit/` when that variable is
set). The file belongs to the user: the kit never overwrites it.

## Schema

```json
{
  "folder": false,
  "model": true,
  "effort": true,
  "context": { "bar": true, "tokens": true, "percent": true },
  "session": { "bar": true, "percent": true, "reset": true },
  "week": { "bar": true, "percent": true, "reset": true },
  "layout": "classic"
}
```

- `folder`: current directory name. Default `false`.
- `model`: model display name. Default `true`.
- `effort`: reasoning effort in parentheses after the model, e.g. `Sonnet (low)`. Only shown when `model` is `true`. Default `true`.
- `context` / `session` / `week`: each has its own `bar` (block progress bar) and `percent`, plus:
  - `context.tokens`: token counts like `15k/200k`.
  - `session.reset` / `week.reset`: local reset time (5-hour and 7-day windows).
- `layout`: one of `classic` (default; labelled), `nolabels`, `week12` (12-hour weekly reset), `combo`, `tight`, `tiny` (`ctx`/`5h`/`7d` labels), `nobrackets`, `dot`, `bare`, `twoline` (model on its own line).

A segment with every field turned off still prints its label (e.g. `Context: `). Mention
this if the user turns off everything under a segment, since it's probably not what they want.

## Steps

1. Read the file. If it's missing, start from the defaults above.
2. Work out which field(s) the request is about:
   - "show/hide the folder" → `folder`
   - "hide the effort level" → `effort`
   - "turn off the context bar" → `context.bar`
   - "no percentages" is ambiguous: ask which segments, or apply to all three if they clearly mean everywhere
   - "remove reset times" → `session.reset` and `week.reset`
3. Change only those fields and leave the rest as they are.
4. Write valid JSON back.
5. Say what changed. It takes effect on the next statusline render; no restart.
