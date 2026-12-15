---
name: work-notes
description: Work notes vault at ~/Developer/work/work-vault. Use when the user says to save a plan, notes, or analysis (by ClickUp id, link, or context) or asks to analyze/implement/continue a task — read the task folder first, write English markdown back into it.
---

# Work notes vault

Personal work notes, kept out of the Momence monorepo so they can be pushed to a
private repo without touching work code.

## Where

```
~/Developer/work/work-vault
```

Not `~/Developer/work/notes` — older notes used that path, the vault has since
moved to `work-vault`. If a task folder is missing, look for the CU id across
`tasks/` rather than trusting the slug in the request.

## Layout

```
tasks/
  {CU-id}-{short-slug}/     # one folder per ClickUp parent task / epic
    index.md                # parent task dump + links to subtasks
    01-{CU-id}-{slug}.md    # ordered subtasks
    02-...
reference/                  # reusable work notes shared across tasks
inbox/                      # quick captures before filing under tasks/
templates/                  # Obsidian templates
```

## What the request means

| The user says | Do |
| --- | --- |
| "save plan/notes" | Write a `.md` into the task folder (create the folder if needed) |
| "analyze task", "implement task", "continue task" (by CU id, link, or context) | Read `tasks/{task}/**/*.md` first, then work |
| a quick capture with no task | `inbox/` |

## Conventions

- Folder name: `CU-{id}-{kebab-slug}` from the parent ClickUp task. Match by CU
  id when the slug is unknown — the id is the stable part.
- Subtask files: `{nn}-CU-{id}-{kebab-slug}.md`, zero-padded order.
- Write in English.
- Cross-task guidance and reusable workflows belong in `reference/`, not in a
  task folder.
- The vault is a git repo. Leaving new notes uncommitted is fine; the user
  commits.
- **No secrets.** No DB passwords, tokens, or API keys — the repo is private but
  still remote.

## Task folder conventions worth following

A folder accumulates more than the original task dump as work proceeds:

- `index.md` — the parent task dump and links to its subtasks.
- `analysis.md` — a written state analysis of the work in flight.
- `branch-status.md` — where a branch/PR stands against the task.
- `assets/` — screenshots and other referenced files.

Match what the folder already does rather than introducing a parallel naming
scheme; an existing `analysis.md` is where the next analysis goes.
