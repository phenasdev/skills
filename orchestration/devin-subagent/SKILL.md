---
name: devin-subagent
description: Launch Devin CLI as a subagent from another agent — Devin account auth, no API key.
disable-model-invocation: true
---

# Devin CLI as a Subagent

Devin CLI is Cognition's terminal coding agent. `devin -p "task"` runs it non-interactively in the
current directory and prints its final response. Auth reuses the user's logged-in Devin account —
never an API key.

Two things govern every run:

- **Tier gate** — Free tier blocks named models, `smart` permission mode, and sandboxed autonomy.
  A capability gate, not a price gate: there is no cheaper option to shop for.
- **Silent truncation** — a rejected tool call still exits 0. The exit code never tells you the
  task stopped half-done, so grep the transcript before believing it.

## When to delegate

Self-contained task with clear success criteria: a fix, a feature, a refactor, a second opinion,
an independent verification pass. Delegate only what you can write fully into the prompt — Devin
sees nothing of your conversation.

## If you are the Devin CLI, do the work directly

This skill delegates **to** Devin **from another agent** (Claude Code, Cursor, etc.). Devin loads
`~/.agents/skills` too, so this file is reachable from inside Devin — reading it is not permission
to run it. Running `devin` from inside Devin spawns a nested copy of yourself: second session in
the same cwd, conflicting edits, doubled cost, possible infinite recursion.

You are inside Devin if `$DEVIN_MODEL` / `$DEVIN_PERMISSION_MODE` is set. Check before launching.

## Preflight

```bash
devin auth status                     # exit 0 + "Logged in" = ready
devin auth status | grep -i '^ *Tier' # Free? the tier gate applies to this run
```

Not logged in → stop and tell the user to run `devin auth login` (one-time browser OAuth).
Leave credentials alone (`~/.local/share/devin/credentials.toml`) — never read, print, or copy them.

`Allowed models: 177 explicitly allowed` in that output is a **team** setting, not your tier.
On Free every one of them still fails at launch.

## Launch

Run Devin in a tmux session so the user can watch it live. Devin has no `--cd` flag, so `cd` first:

```bash
tmux new-session -d -s devin -x 200 -y 50 \
  "cd /path/to/repo && devin \
     --model claude-opus-5-high \
     --permission-mode accept-edits \
     --respect-workspace-trust false \
     -p 'Goal, constraints, files to touch, definition of done. Write files only, run no commands.'
   echo; echo '=== DONE ==='; sleep 600"
```

**Give Devin a real pty and never a pipe.** Writing to the tmux pane, it streams live — verified,
pane filling turn by turn while files land. Through `| tee` or `> file` the output block-buffers
and nothing appears until the run ends, which is what makes `tail -f` useless here. The trailing
`sleep` holds the pane open so the transcript survives for capture.

- **`--model`** — on paid tiers pass it every run, default `claude-opus-5-high`. On Free the tier
  gate blocks all of them (`Error: /upgrade to access this model`); omit the flag and the account
  default works. `devin models list` shows families + reasoning tiers
  (`-low/-medium/-high/-xhigh/-max`) but not which your tier may use. Stay off `-fast` /
  `-priority` (2x price).
- **`--permission-mode accept-edits`** — reads + workspace edits, **no command execution**. The
  only mode that works on every tier, and verified tight: writes land inside the workspace,
  out-of-tree writes are rejected, no command ever runs. Devin writes; you run the tests and read
  the diff. Keep that split — it is the safety property, not a limitation to raise your way out of.
  (`auto` = read-only, for review passes. `smart` = edits + vetted commands, paid tiers only. Keep
  `dangerous` off; it auto-approves arbitrary shell.)
- **`--respect-workspace-trust false`** — required in `-p` mode: non-interactive runs cannot show
  the trust prompt and fail outright in an untrusted directory.
- **Prompt** — carries all context: goal, paths, constraints, definition of done, and *write files
  only, run no commands* so `accept-edits` never truncates it. Long prompt? `--prompt-file /tmp/task.md`.

### Show the user the live terminal

```bash
tmux attach -t devin                                        # this terminal

# WSL pop-out — Windows Terminal tab:
( cd /mnt/c && wt.exe -w devin new-tab --title Devin \
    wsl.exe -d Ubuntu-24.04 -- tmux attach -t devin )

# WSL pop-out — Git Bash window, if Windows Terminal is not the user's shell:
( cd /mnt/c && "/mnt/c/Program Files/Git/usr/bin/mintty.exe" -t Devin -w max \
    -e /c/Windows/System32/wsl.exe -d Ubuntu-24.04 -- tmux attach -t devin & )
```

Git Bash is a **viewer only**. Devin's binary is a Linux ELF under WSL, so it always runs
WSL-side; the Windows shell just attaches to the session.

Runs take minutes with no built-in timeout. Poll `tmux capture-pane -t devin -p` for progress
rather than blocking on it.

## Collect results

```bash
tmux capture-pane -t devin -p -S - > /tmp/devin-out.md      # full scrollback
grep -i "rejected a tool call\|upgrade to access" /tmp/devin-out.md   # silent-truncation check
git -C /path/to/repo status --short
tmux kill-session -t devin
```

Grep for the rejected tool call every run, then verify the definition of done yourself: run the
tests, read the diff. One task per launch — split big jobs into multiple launches.

Follow up in the same session by running from the same cwd (sessions are per-directory):

```bash
( cd /path/to/repo && devin -c -p "follow-up instruction" ) </dev/null
```

`devin ls` lists sessions in the current directory; `devin -r <SESSION_ID>` resumes a specific one.
`</dev/null` is required whenever stdin is not a terminal, or Devin waits on it forever.

## Parallel runs

Parallelize only genuinely independent tasks and assign file ownership upfront. One git worktree
and one tmux session per run:

```bash
git worktree add /tmp/wt-a -b devin/task-a
tmux new-session -d -s devin-a -x 200 -y 50 "cd /tmp/wt-a && devin ... -p 'task A'; sleep 600"
```

## MCP alternative

If the `devin` MCP server is connected, `mcp__devin__devin_task` does the same without shell
plumbing: pass `task` + absolute `cwd`. Context persists per working directory;
`mcp__devin__devin_reset` clears it. No live view — use it for quick sequential tasks, use the
CLI when the user should watch or you need parallel runs and worktrees.

## Failure modes

| symptom | cause → fix |
|---|---|
| No output until the run ends | Devin's stdout was piped or redirected → give it the tmux pty |
| Hangs forever, no output | stdin left open → add `</dev/null` (non-tmux runs) |
| Exits complaining about workspace trust | add `--respect-workspace-trust false` |
| `devin auth status` non-zero | user must run `devin auth login` — no workaround |
| Rate limit / quota hit | report to the user; one attempt, no retry loop |
| `Error: /upgrade to access this model` | tier gate → drop `--model`, rerun |
| Files written, tests never ran, exit 0 | `accept-edits` rejected the command → verify yourself |
| Nothing written + `Smart permission mode is not available` | tier gate downgraded `smart` to normal → use `accept-edits` + edits-only prompt |
| Wrong repo touched | missing `cd` — Devin has no `--cd` |

Need Devin to run its own commands on Free tier? The only route is `devin acp` (Agent Client
Protocol over stdio) with a client that answers `session/request_permission` from an allow-list.
Not covered here — it costs ~80 lines of client code.
