---
name: init
description: Set up a project's CLAUDE.md as a thin router that points to per-area docs, rather than one large file. Use when the user runs /kt:init, or asks to initialise re-organise a project's CLAUDE.md or agent documentation.
---

# init

Create (or restructure) the CLAUDE.md of the current project so it stays short and
**routes** to other documentation depending on which part of the project is being worked on.
Every session loads CLAUDE.md in full, so it holds only what applies everywhere. Detail
lives in area docs that are read on demand.

## 1. Explore first

Before writing anything, read what exists:

- `CLAUDE.md` (root and nested), `AGENTS.md`, `README.md`, `CONTRIBUTING.md`, `docs/`,
  `.cursor/rules`, `.cursorrules`, `.github/copilot-instructions.md`.
- Manifests and build files (`package.json`, `pyproject.toml`, `*.csproj`, `Makefile`, CI
  workflows) for the real build, test and lint commands.
- The top-level directory layout, to find the distinct areas of work.

Do not invent anything. If you can't confirm a command or convention from the repo, leave
it out or ask the user.

## 2. Pick the areas

An area is a part of the project where someone needs different knowledge to work: for
example frontend, backend or API, database, infra and deploy, tests, build and release, a
specific subsystem. A small project may need none: then CLAUDE.md alone is
enough and there is no routing table. Say so rather than inventing structure.

Show the user the proposed areas and the file each would get, and wait for a yes or
changes before creating files. Ask only about things you can't tell from the repo.

## 3. Write the area docs

One file per area, in `docs/agent/<area>.md` (or reuse the folder the repo already uses for
docs). Each holds what someone working only in that area needs and can't get by reading the
code: entry points, how to run and test just that part, conventions, gotchas, and the
reasons behind non-obvious decisions.

- **Link, don't copy.** If a README, CONTRIBUTING or existing doc already covers it, point
  to it. Copies go stale.
- Leave out what is obvious or generic ("write tests", "handle errors") and anything a
  reader finds in one look at the file tree.
- Keep each doc short enough to read in full at the start of a task.

## 4. Write CLAUDE.md

Target under 60 lines. Contents, in this order:

1. One or two lines: what the project is.
2. Repo-wide rules that apply to every task: things that must never happen, secrets and
   privacy rules, required checks before committing, commit or branch conventions.
3. Commands that are used everywhere (install, build, test, lint), only if verified in step 1.
4. A routing table, in plain markdown so it's easy to maintain:

   ```markdown
   ## Where to look

   Read the matching doc before working in that area.

   | Working on | Read |
   | --- | --- |
   | Frontend UI | `docs/agent/frontend.md` |
   | API and database | `docs/agent/backend.md` |
   | Build, CI, releases | `docs/agent/release.md` |
   ```

Use plain relative paths. Use `@path` imports only for a short file that really is needed
in every session, because an import loads it every time and defeats the point.

## 5. Existing CLAUDE.md

Don't blindly overwrite it.

- Read it fully and sort each part into: repo-wide (stays in CLAUDE.md), area-specific
  (moves to an area doc), or stale or generic (drop, and list it for the user).
- Show a short summary of what moves where and what is dropped, and get a yes before
  rewriting.
- If the project is under git, leave the old content recoverable there. Otherwise copy it
  to `CLAUDE.md.bak` first.
- Don't touch a user's `~/.claude/CLAUDE.md` or `CLAUDE.local.md`.

## 6. Finish

Report what was created, changed or dropped, and the routing table. Note that CLAUDE.md
and the area docs should be updated whenever an area changes, and offer to add a line to
CLAUDE.md saying so.
