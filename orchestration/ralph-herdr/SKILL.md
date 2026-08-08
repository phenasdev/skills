---
name: ralph-herdr
description: Run unattended parallel Ralph loops over a repo, one git worktree and Herdr workspace per lane.
disable-model-invocation: true
---

# ralph-herdr

Run N unattended Ralph loops over a repo. Each **lane** owns a git worktree, a
Herdr workspace, and a branch. A lane repeats: read the PRD, **claim** one task,
implement it, test it, commit, log what it did — every iteration starting from a
fresh context window.

Scripts live beside this file; `$SKILL` below means that directory.

## Preconditions

Establish all of these before touching anything:

- `HERDR_ENV=1`. Lanes are Herdr panes. Outside Herdr, say so and stop.
- `jq` and `envsubst` on `PATH`.
- The user named a target repo. Ask rather than guess.
- That repo is a git repo with a clean working tree — lanes branch from `HEAD`.

## Step 1 — Write the PRD

The PRD decides whether the run produces anything usable; no later step repairs
a weak one. Read enough of the target repo to write real tasks, then write
`<repo>/PRD.md` starting from `$SKILL/templates/PRD.md`.

- **Disjoint files.** Lanes commit on separate branches and you merge afterwards,
  so any two tasks that could run concurrently must touch different files. Two
  lanes rewriting one module yield two conflicting branches, and the conflict
  costs more than the parallelism saved. Split or reorder until the top `--lanes`
  tasks are independent.
- **A slug per task**, short and kebab-case. The claim directory is named after
  it, so lanes agree on task identity through the slug alone.
- **A verification command per task** — the exact test or type-check invocation
  that proves it done.
- **A Conventions section** carrying everything a fresh agent with no memory of
  previous iterations needs: test command, type-check command, house rules the
  code does not state.
- **Priority order is claim order.** Lanes take from the top.

Done when every task has a slug, a verification command, and no file overlap
with any other task a lane could hold at the same time.

Commit `PRD.md` before launching — lanes branch from `HEAD`.

## Step 2 — Choose the layout, then launch

Ask which layout this run wants before launching. Both isolate identically — one
worktree and one branch per lane either way; only where the panes live differs,
and that is the user's call, not a default to assume:

- `--layout workspaces` — each lane gets its own Herdr workspace. Switch between
  them to watch one lane at a time. Best when the run is genuinely AFK.
- `--layout split` — every lane pane is moved into a single tab and tiled, so all
  agents are visible on one screen. Best for showing the run to someone.

```bash
$SKILL/afk-ralph.sh --repo <path> --lanes 3 --iterations 20 --layout <choice>
```

`--dry-run` prints the plan and exits. Also: `--kind` (Herdr agent kind, default
`claude`), `--permission-mode`, `--agent-arg` (repeatable passthrough),
`--branch-prefix`, `--timeout` (per-iteration wait in ms, default 30 min),
`--shared`, `--keep`.

Each kind spells "stop asking me things" differently and the driver resolves it:
`claude` gets `--permission-mode bypassPermissions`, `devin` gets
`--permission-mode dangerous --respect-workspace-trust false` (a lane's worktree
is a directory devin has never seen, so its trust prompt would block turn one).
Any mode that still prompts strands the lane, since AFK means nobody answers.
The launch banner prints the resolved agent line — read it before walking away.

Choose `--lanes` from the number of genuinely independent tasks, not from core
count — three lanes over two disjoint tasks leaves one idling on nothing.

A real run takes hours. Start it in the background, then monitor.

## Step 3 — Monitor

Shared state lives at `~/.ralph/<repo-name>/`, deliberately outside every
worktree so all lanes read the same files:

| Path | Meaning |
| --- | --- |
| `progress.md` | append-only, one line per completed task, every lane |
| `claims/<slug>/` | a held task; created with `mkdir`, which is atomic |
| `status/<lane>` | `CONTINUE` or `COMPLETE` — the only signal the driver reads |
| `log/<lane>.log` | driver-side log for that lane, including raw Herdr JSON |

`tail -f ~/.ralph/<repo>/progress.md` is the live view. Watch a lane directly by
switching to its Herdr workspace.

A lane that reports stalled or blocked leaves its agent alive on purpose. Read
`log/<lane>.log` first, then `herdr agent read <lane-name> --source
recent-unwrapped --lines 80` to see what it is sitting on. Lane names carry the
run id (`ralph-<sha>-<pid>-<n>`) and are printed at launch — kept agents from an
earlier run would otherwise collide with a later run's names.

## Step 4 — Report and merge

Lanes leave their worktrees and branches in place. Report per lane: final
status, branch name, and the tasks it logged in `progress.md`.

Review and merge branches in claim order, oldest claim first. Retire a lane's
worktree with `herdr worktree remove --workspace <id> --force`.

## Reference

- Design rationale and the Herdr failure modes this works around: `$SKILL/README.md`
- The lane prompt itself, an `envsubst` template: `$SKILL/PROMPT.md`
- One human-in-the-loop iteration, no worktrees, for shaking out a PRD before
  going AFK: `$SKILL/ralph-once.sh`
