#!/usr/bin/env bash
#
# afk-ralph.sh — run N parallel Ralph loops over a repo, one git worktree and
# one Herdr workspace per lane.
#
# Each lane repeats: start a fresh Claude agent in its pane, hand it the lane
# prompt, wait for it to settle, then kill it so the next iteration starts with
# empty context. Lanes coordinate through a shared directory outside every
# worktree, claiming tasks with mkdir so two lanes never take the same one.
#
# Usage:
#   ./afk-ralph.sh --repo <path> [--lanes 3] [--iterations 20] [options]
#
# Options:
#   --repo PATH          Git repo to work on (required). Must contain PRD.md.
#   --lanes N            Parallel Ralph lanes (default 3)
#   --iterations N       Max iterations per lane (default 20)
#   --kind KIND          Herdr agent kind (default claude)
#   --branch-prefix P    Branch name prefix (default ralph)
#   --timeout MS         Per-iteration wait, milliseconds (default 1800000)
#   --layout MODE        workspaces (default): each lane gets its own Herdr
#                        workspace, switch between them to watch one at a time.
#                        split: every lane pane is gathered into one tab, tiled,
#                        so all agents are visible on a single screen.
#   --permission-mode M  Agent permission mode. Defaults per kind: claude
#                        bypassPermissions, devin dangerous. Claude accepts
#                        bypassPermissions|auto|acceptEdits|dontAsk|manual|plan;
#                        devin accepts auto|accept-edits|smart|dangerous.
#                        Anything that still prompts stalls a lane for good.
#   --agent-arg ARG      Extra argument passed through to the agent, repeatable.
#   --shared PATH        Shared coordination dir (default ~/.ralph/<repo-name>)
#   --keep               Do not remove worktrees/workspaces on exit
#   --dry-run            Print the plan and exit
#
set -euo pipefail

die() { echo "afk-ralph: $*" >&2; exit 1; }

REPO=""
LANES=3
ITERATIONS=20
KIND=claude
BRANCH_PREFIX=ralph
TIMEOUT_MS=1800000
PERMISSION_MODE=""          # resolved per agent kind below
declare -a EXTRA_AGENT_ARGS=()
LAYOUT=workspaces
SHARED=""
KEEP=0
DRY_RUN=0

while [ $# -gt 0 ]; do
  case "$1" in
    --repo)          REPO="${2:?}"; shift 2 ;;
    --lanes)         LANES="${2:?}"; shift 2 ;;
    --iterations)    ITERATIONS="${2:?}"; shift 2 ;;
    --kind)          KIND="${2:?}"; shift 2 ;;
    --branch-prefix) BRANCH_PREFIX="${2:?}"; shift 2 ;;
    --timeout)       TIMEOUT_MS="${2:?}"; shift 2 ;;
    --permission-mode) PERMISSION_MODE="${2:?}"; shift 2 ;;
    --layout)        LAYOUT="${2:?}"; shift 2 ;;
    --agent-arg)     EXTRA_AGENT_ARGS+=("${2:?}"); shift 2 ;;
    --shared)        SHARED="${2:?}"; shift 2 ;;
    --keep)          KEEP=1; shift ;;
    --dry-run)       DRY_RUN=1; shift ;;
    -h|--help)       sed -n '2,25p' "$0"; exit 0 ;;
    *)               die "unknown option: $1" ;;
  esac
done

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# --- preflight ---------------------------------------------------------------

[ "${HERDR_ENV:-}" = 1 ] || die "not running inside a Herdr pane (HERDR_ENV != 1)"
command -v herdr >/dev/null || die "herdr not on PATH"
command -v jq    >/dev/null || die "jq not on PATH"
[ -n "$REPO" ] || die "--repo is required"

REPO="$(cd "$REPO" 2>/dev/null && pwd)" || die "--repo path does not exist"
git -C "$REPO" rev-parse --git-dir >/dev/null 2>&1 || die "$REPO is not a git repo"
[ -f "$REPO/PRD.md" ] || die "$REPO/PRD.md not found (see templates/PRD.md)"
[ -f "$HERE/PROMPT.md" ] || die "$HERE/PROMPT.md not found"

case "$LANES" in ''|*[!0-9]*) die "--lanes must be a number" ;; esac
[ "$LANES" -ge 1 ] || die "--lanes must be >= 1"

# Every agent kind spells "stop asking me things" differently, and an AFK lane
# that stops to ask is a dead lane. Resolve the flags per kind.
declare -a AGENT_ARGS=()
case "$KIND" in
  claude)
    : "${PERMISSION_MODE:=bypassPermissions}"
    AGENT_ARGS=(--permission-mode "$PERMISSION_MODE")
    ;;
  devin)
    : "${PERMISSION_MODE:=dangerous}"
    # Worktrees are directories devin has never seen, so its workspace-trust
    # prompt would block every lane on the first turn.
    AGENT_ARGS=(--permission-mode "$PERMISSION_MODE" --respect-workspace-trust false)
    ;;
  *)
    [ -n "$PERMISSION_MODE" ] && AGENT_ARGS=(--permission-mode "$PERMISSION_MODE")
    ;;
esac
AGENT_ARGS+=("${EXTRA_AGENT_ARGS[@]}")

case "$LAYOUT" in
  workspaces) ;;
  split) [ -n "${HERDR_WORKSPACE_ID:-}" ] \
           || die "--layout split needs HERDR_WORKSPACE_ID; run it from a Herdr pane" ;;
  *) die "--layout must be workspaces or split" ;;
esac

REPO_NAME="$(basename "$REPO")"
: "${SHARED:=$HOME/.ralph/$REPO_NAME}"
RUN_ID="$(git -C "$REPO" rev-parse --short HEAD)-$$"

mkdir -p "$SHARED/claims" "$SHARED/status" "$SHARED/log"
touch "$SHARED/progress.md"

echo "repo        $REPO"
echo "lanes       $LANES"
echo "iterations  $ITERATIONS (max per lane)"
echo "shared      $SHARED"
echo "agent       $KIND ${AGENT_ARGS[*]}"
echo "layout      $LAYOUT"
echo "branches    $BRANCH_PREFIX/$RUN_ID-{1..$LANES}"
[ "$DRY_RUN" = 1 ] && exit 0

# --- lane setup --------------------------------------------------------------

declare -a LANE_NAME LANE_WS LANE_PANE LANE_PATH LANE_BRANCH

GRID_TAB=""      # in split layout, the tab every lane pane is moved into
PREV_PANE=""     # the lane pane the next split hangs off

for n in $(seq 1 "$LANES"); do
  # Agent names must be unique among live agents, and --keep leaves previous
  # runs' agents alive, so the run id goes in the name as well as the branch.
  name="ralph-$RUN_ID-$n"
  branch="$BRANCH_PREFIX/$RUN_ID-$n"
  json="$(herdr worktree create --cwd "$REPO" --branch "$branch" --no-focus)" \
    || die "worktree create failed for $branch"
  LANE_NAME[n]="$name"
  LANE_BRANCH[n]="$branch"
  LANE_WS[n]="$(jq -r '.result.workspace.workspace_id' <<<"$json")"
  LANE_PANE[n]="$(jq -r '.result.root_pane.pane_id' <<<"$json")"
  LANE_PATH[n]="$(jq -r '.result.worktree.path' <<<"$json")"

  # A worktree always arrives as its own workspace. In split layout, gather the
  # lane panes into one tab so every agent is visible on a single screen.
  if [ "$LAYOUT" = split ]; then
    local_json=""
    if [ -z "$GRID_TAB" ]; then
      local_json="$(herdr pane move "${LANE_PANE[n]}" --new-tab --workspace "$HERDR_WORKSPACE_ID")"
      GRID_TAB="$(jq -r '.result.move_result.pane.tab_id' <<<"$local_json")"
    else
      # Alternate right/down so lanes tile into a grid rather than shrinking
      # into unusably narrow columns.
      if [ $((n % 2)) -eq 0 ]; then direction=down; else direction=right; fi
      local_json="$(herdr pane move "${LANE_PANE[n]}" --tab "$GRID_TAB" \
        --split "$direction" --target-pane "$PREV_PANE")"
    fi
    # A moved pane gets a new workspace-qualified id; the old one stops resolving.
    LANE_PANE[n]="$(jq -r '.result.move_result.pane.pane_id' <<<"$local_json")"
    LANE_WS[n]="$HERDR_WORKSPACE_ID"
    PREV_PANE="${LANE_PANE[n]}"
  fi

  echo "CONTINUE" > "$SHARED/status/$name"
  echo "lane $name  pane=${LANE_PANE[n]}  $branch"
done

[ "$LAYOUT" = split ] && echo "all lanes tiled in tab $GRID_TAB"

cleanup() {
  local rc=$?
  if [ "$KEEP" = 1 ]; then
    echo "--keep set; leaving worktrees in place:"
    for n in $(seq 1 "$LANES"); do
      echo "  ${LANE_BRANCH[n]}  ${LANE_PATH[n]}  (workspace ${LANE_WS[n]})"
    done
  fi
  return $rc
}
trap cleanup EXIT

# --- one lane ----------------------------------------------------------------

# `agent start` can return interactive_ready before the agent's TUI actually
# accepts input; a prompt sent in that window fails with agent_prompt_stalled.
# A reported agent session is the reliable "really up" signal.
wait_session() {
  local name="$1" log="$2" deadline=$((SECONDS + 60))
  while [ "$SECONDS" -lt "$deadline" ]; do
    if [ "$(herdr agent get "$name" 2>/dev/null \
            | jq -r '.result.agent.agent_session.value // "null"')" != null ]; then
      return 0
    fi
    sleep 2
  done
  echo "[$name] no agent session reported after 60s; prompting anyway" >>"$log"
  return 0
}

run_lane() {
  local n="$1"
  local name="${LANE_NAME[n]}" pane="${LANE_PANE[n]}"
  local wtpath="${LANE_PATH[n]}" branch="${LANE_BRANCH[n]}"
  local log="$SHARED/log/$name.log"
  local status_file="$SHARED/status/$name"

  # Stagger lane starts so the first round of task claims does not race.
  sleep $(( (n - 1) * 6 ))

  local prompt
  prompt="$(
    LANE="$name" LANE_COUNT="$LANES" LANE_BRANCH="$branch" \
    LANE_WORKTREE="$wtpath" RALPH_SHARED="$SHARED" \
    envsubst '$LANE $LANE_COUNT $LANE_BRANCH $LANE_WORKTREE $RALPH_SHARED' \
      < "$HERE/PROMPT.md"
  )"

  if ! herdr agent start "$name" --kind "$KIND" --pane "$pane" \
         -- "${AGENT_ARGS[@]}" >>"$log" 2>&1; then
    echo "[$name] agent start failed; see $log" | tee -a "$log"
    return 1
  fi
  wait_session "$name" "$log"

  local i
  for (( i = 1; i <= ITERATIONS; i++ )); do
    echo "[$name] iteration $i/$ITERATIONS" | tee -a "$log"

    # Ralph's defining property is a fresh context every iteration. The agent
    # process stays alive across iterations (restarting it races agent start
    # against the previous agent's shutdown), so wipe its context instead.
    if [ "$i" -gt 1 ]; then
      herdr agent prompt "$name" "/clear" --wait --timeout 30000 >>"$log" 2>&1 || true
      sleep 2
    fi

    if ! herdr agent prompt "$name" "$prompt" --wait --timeout "$TIMEOUT_MS" \
           >>"$log" 2>&1; then
      # One retry: a stall usually means the TUI was not ready for input yet.
      sleep 5
      if ! herdr agent prompt "$name" "$prompt" --wait --timeout "$TIMEOUT_MS" \
             >>"$log" 2>&1; then
        echo "[$name] prompt wait failed or timed out at iteration $i" | tee -a "$log"
        herdr notification show "$name stalled at iteration $i" >/dev/null 2>&1 || true
        return 1
      fi
    fi

    local state
    state="$(herdr agent get "$name" 2>/dev/null | jq -r '.result.agent.agent_status // "unknown"')"
    if [ "$state" = blocked ]; then
      echo "[$name] blocked at iteration $i — leaving agent alive for inspection" | tee -a "$log"
      herdr agent read "$name" --source recent-unwrapped --lines 80 >>"$log" 2>&1 || true
      herdr notification show "$name blocked at iteration $i" >/dev/null 2>&1 || true
      return 1
    fi

    if grep -q COMPLETE "$status_file" 2>/dev/null; then
      echo "[$name] reported COMPLETE after $i iterations" | tee -a "$log"
      return 0
    fi
  done

  echo "[$name] hit iteration limit ($ITERATIONS)" | tee -a "$log"
  return 0
}

# --- fan out -----------------------------------------------------------------

declare -a PIDS
for n in $(seq 1 "$LANES"); do
  run_lane "$n" &
  PIDS[n]=$!
done

FAILED=0
for n in $(seq 1 "$LANES"); do
  wait "${PIDS[n]}" || FAILED=$((FAILED + 1))
done

echo
echo "=== run finished ==="
for n in $(seq 1 "$LANES"); do
  printf '%-10s %-12s %s\n' \
    "${LANE_NAME[n]}" \
    "$(cat "$SHARED/status/${LANE_NAME[n]}" 2>/dev/null || echo '?')" \
    "${LANE_BRANCH[n]}"
done
echo
echo "progress log: $SHARED/progress.md"
echo "lane logs:    $SHARED/log/"
echo
echo "review and merge with:"
for n in $(seq 1 "$LANES"); do
  echo "  git -C $REPO log --oneline ${LANE_BRANCH[n]}"
done

[ "$FAILED" -eq 0 ] || exit 1
