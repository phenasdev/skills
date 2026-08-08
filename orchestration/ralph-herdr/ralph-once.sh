#!/usr/bin/env bash
#
# ralph-once.sh — human-in-the-loop single iteration, run in the current
# directory with no worktree and no Herdr orchestration. Use this to shake out
# a PRD before handing it to afk-ralph.sh.
#
set -euo pipefail

[ -f PRD.md ] || { echo "no PRD.md in $PWD" >&2; exit 1; }
touch progress.md

claude --permission-mode acceptEdits "@PRD.md @progress.md \
1. Read the PRD and the progress log. \
2. Find the highest-priority incomplete task and implement it. \
3. Run the tests and type checks. \
4. Commit your changes. \
5. Append one line to progress.md describing what you did. \
ONLY DO ONE TASK AT A TIME."
