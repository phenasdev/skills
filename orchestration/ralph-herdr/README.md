# ralph-herdr

An AFK [Ralph loop](https://www.aihero.dev/getting-started-with-ralph) built on
[Herdr](https://github.com/) instead of a headless `claude -p` in a Docker
sandbox.

Ralph is the pattern where an agent, given a PRD and a progress log, repeatedly
picks the next task, does it, commits, and records what it did — each iteration
starting from a completely fresh context window. `afk-ralph.sh` runs several of
those loops in parallel, one git worktree and one Herdr workspace per lane.

## Why Herdr rather than `claude -p`

| Article's script | This |
| --- | --- |
| `docker sandbox run claude -p` | `herdr agent start` + `herdr agent prompt --wait` |
| completion sentinel scraped from stdout | sentinel written to a status **file** |
| a permission prompt hangs the loop | Herdr reports `blocked`; the lane bails and notifies |
| invisible until it finishes | every lane is a live pane you can attach to and interrupt |
| one Ralph | N Ralphs on N branches |

## Three things that shape the driver

**The completion signal is a file, not stdout.** Claude's TUI runs on the
terminal's alternate screen, so rows that scroll away never reach Herdr's
scrollback and `herdr agent read` cannot recover them. Anything the supervising
loop needs to know is written to `$SHARED/status/<lane>`.

**Fresh context comes from `/clear`, not from restarting the process.** Fresh
context every iteration is the whole point of Ralph, and an interactive agent
accumulates context across prompts. The obvious fix — kill the agent and start it
again each iteration — does not work: `ctrl+c` twice does not exit Claude Code,
so the next `herdr agent start` fails with `agent_name_taken`. Each lane keeps
one agent alive and sends `/clear` between iterations instead.

**`agent start` returns before the agent takes input.** It can report
`interactive_ready: true` while the TUI is still booting — the pane title is
still the shell command and no `agent_session` is reported yet. A prompt sent in
that window dies with `agent_prompt_stalled`. The driver waits for a reported
`agent_session` before the first prompt, and retries a stalled prompt once.

## Layout

```
SKILL.md            the skill entry point (user-invoked)
afk-ralph.sh        the parallel driver
ralph-once.sh       one human-in-the-loop iteration, no worktrees
PROMPT.md           per-iteration lane prompt (envsubst template)
templates/PRD.md    starting point for the target repo's PRD
```

Shared coordination state lives at `~/.ralph/<repo-name>/`, deliberately outside
every worktree so all lanes see the same files:

```
progress.md         append-only, one line per completed task, all lanes
claims/<slug>/      a task claim; created with mkdir, which is atomic
status/<lane>       CONTINUE or COMPLETE — the only signal the driver reads
log/<lane>.log      driver-side log for that lane
```

## Use

Write a `PRD.md` in the target repo (start from `templates/PRD.md`), then:

```bash
./afk-ralph.sh --repo ~/code/myproject --lanes 3 --iterations 20
```

Options: `--kind` (any Herdr-supported agent kind, default `claude`),
`--permission-mode`, `--layout`, `--branch-prefix`, `--timeout` (per-iteration
wait in ms, default 30 min), `--shared`, `--keep`, `--dry-run`.

`--layout` decides where the lane panes live and nothing else — isolation is one
worktree and one branch per lane either way. `workspaces` (default) gives each
lane its own Herdr workspace, so you switch between them to watch one at a time.
`split` moves every lane pane into a single tiled tab, which is what you want
when someone is watching the run rather than you leaving it alone.

Lane names carry the run id (`ralph-<sha>-<pid>-<n>`) because `--keep` leaves an
earlier run's agents alive and Herdr agent names must be unique among live
agents; a plain `ralph-1` collides with the run before it.

Branches are named `ralph/<head-sha>-<pid>-<lane>`. Worktrees are created under
`~/.herdr/worktrees/<repo>/` and left in place for review; remove one with
`herdr worktree remove --workspace <id> --force`.

Watch it run by switching to the per-lane Herdr workspaces, or:

```bash
tail -f ~/.ralph/myproject/progress.md
```

## Task granularity

Lanes commit on separate branches and you merge afterwards, so parallelism only
pays off when tasks touch disjoint files. Write the PRD accordingly. Two lanes
rewriting the same module produce two branches that conflict, and resolving that
costs more than the parallelism saved.

## Permissions

Lanes run with `--permission-mode bypassPermissions` by default; `--permission-mode
auto` is the step-down. Anything stricter stalls a lane on a prompt no one is
there to answer, which is the whole failure mode AFK exists to avoid.

The isolation is the worktree,
not the permission prompt: a lane can only damage its own checkout and its own
branch. It can still reach the network and anything else in your user account,
so do not point this at a repo whose test suite you would not run unattended.
