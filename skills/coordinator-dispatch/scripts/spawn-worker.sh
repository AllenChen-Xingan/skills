#!/usr/bin/env bash
# spawn-worker.sh — open a Rex window (tab), start Claude Code in it with the
# first-message FILE as its opening prompt, confirm it came up, print the screen tail.
set -euo pipefail

usage() {
  cat <<'USAGE'
Usage: spawn-worker.sh <session> <window> <workdir> <first-message-file> [options]

Open window <window> in Rex session <session> (creating the session if it does not exist)
and start Claude Code in <workdir>, with the contents of <first-message-file> as its opening
prompt. Nothing is typed into the terminal: the message is a start-up argument, read from the
file inside the new window, so quotes, "$" and line breaks arrive unchanged.
The window opens in the background and does not take focus.

The session is named after the window (--name), so the coordinator can message it with
SendMessage and it shows up in ListAgents under that name.

Options:
  --cmd CMD            start command (default $CD_CLAUDE_CMD or "claude --model opus"; see references/model-roles.md)
  --name NAME          session name others message it by (default: <window>); a coordinator always gets $(coordinator-name.sh <dir>)
  --timeout SEC        seconds to wait for Claude Code to come up (default 60)
  --tail N             number of screen-tail lines to print at the end (default 20)
  --no-auto-trust      do not answer the "trust this folder" question; stop with exit code 4 instead
  --started-pattern RE regex that means "Claude Code is up" (grep -E; default matches its header and status line)
  --trust-pattern RE   regex that means "asking whether to trust the folder"
  --base B             base branch of the worker's branch (default origin/<default branch>; only used in git-guard messages)
  --no-git-guard       do not attach the git-guard hook (default: attached automatically when <workdir> is on a non-protected branch; see references/git-workflow.md)
  --dry-run            only print the rex actions that would run; do not run them
  -h, --help           show this help

Exit codes: 0 success · 1 bad arguments · 2 window already exists · 3 did not come up (timed out or exited) · 4 waiting on the trust question (--no-auto-trust)
Example: spawn-worker.sh myws api "/path/with space/proj" "/path/with space/proj/_tmp/b1/msg-api.txt"
USAGE
}

CMD="${CD_CLAUDE_CMD:-claude --model opus}"
STARTED_RE='(Claude Code v[0-9]|\? for shortcuts|auto mode on|bypass permissions|accept edits|plan mode on)'
TRUST_RE='(trust this folder|Do you trust|trust the files|one you trust)'
TIMEOUT=60; TAIL=20; DRY=0; GUARD=1; BASE=""; NAME=""; TRUST=1
POS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --cmd) CMD="$2"; shift 2 ;;
    --name) NAME="$2"; shift 2 ;;
    --started-pattern) STARTED_RE="$2"; shift 2 ;;
    --trust-pattern) TRUST_RE="$2"; shift 2 ;;
    --timeout) TIMEOUT="$2"; shift 2 ;;
    --tail) TAIL="$2"; shift 2 ;;
    --dry-run) DRY=1; shift ;;
    --no-auto-trust) TRUST=0; shift ;;
    --no-git-guard) GUARD=0; shift ;;
    --base) BASE="$2"; shift 2 ;;
    --) shift; POS+=("$@"); break ;;
    -*) echo "Unknown option: $1" >&2; usage >&2; exit 1 ;;
    *) POS+=("$1"); shift ;;
  esac
done
[[ ${#POS[@]} -eq 4 ]] || { echo "Expected 4 positional arguments, got ${#POS[@]}" >&2; usage >&2; exit 1; }
SESSION="${POS[0]}"; WINDOW="${POS[1]}"; WORKDIR="${POS[2]}"; MSG="${POS[3]}"

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=rex-lib.sh
source "$HERE/rex-lib.sh"
rx_need || exit 1
[[ -d "$WORKDIR" ]] || { echo "Working directory does not exist: $WORKDIR" >&2; exit 1; }
[[ -f "$MSG" && -s "$MSG" ]] || { echo "First-message file is missing or empty: $MSG" >&2; exit 1; }
[[ "$WINDOW" =~ ^[A-Za-z0-9_.-]+$ ]] || { echo "Window name may only contain letters, digits, _ . -: $WINDOW" >&2; exit 1; }
[[ -n "$NAME" ]] || NAME="$WINDOW"
[[ "$NAME" =~ ^[A-Za-z0-9_.-]+$ ]] || { echo "Session name may only contain letters, digits, _ . -: $NAME" >&2; exit 1; }
MSG="$(cd "$(dirname "$MSG")" && pwd)/$(basename "$MSG")"   # the new window starts in <workdir>, so the path must be absolute
CMD="$CMD --name $NAME"

# Git guard: a worker on its own branch gets the PreToolUse hook (same policy as the pi extension).
# The branch is pinned through the environment so switching to main does not lift the rules.
ENVARGS=()
PROTECTED_RE="${PI_WORKER_PROTECTED:-main|master|develop|trunk|release/.*|production}"
if [[ $GUARD -eq 1 ]] && BR="$(git -C "$WORKDIR" rev-parse --abbrev-ref HEAD 2>/dev/null)"; then
  if [[ "$BR" =~ ^($PROTECTED_RE)$ ]]; then
    echo "Note: $WORKDIR is on protected branch $BR; a worker should work in its own worktree/branch (scripts/git/worktree.sh new). Not attaching the git guard this time." >&2
  else
    [[ -n "$BASE" ]] || BASE="$("$HERE/git/worktree.sh" base "$WORKDIR" 2>/dev/null || true)"
    GDIR="$HOME/.local/state/coordinator-dispatch"; mkdir -p "$GDIR"
    GSET="$GDIR/git-guard.settings.json"
    jq -n --arg c "node $(printf %q "$HERE/git/claude-hook.ts")" \
      '{hooks:{PreToolUse:[{matcher:"Bash",hooks:[{type:"command",command:$c}]}]}}' >"$GSET"
    ENVARGS+=(--env "CD_WORKER_BRANCH=$BR" --env "CD_WORKER_BASE=$BASE")
    CMD="$CMD --settings $(printf %q "$GSET")"
    echo "git guard: worker branch ${BR} (base branch ${BASE:-unknown})"
  fi
fi

# The program the window runs: the start command, then "--", then the message read from its file.
# $CMD is a shell fragment by design (--cmd); the message never passes through a shell parser.
PROGRAM=(sh -c "exec $CMD -- \"\$(cat \"\$1\")\"" cd-spawn "$MSG")
TARGET="$SESSION:$WINDOW"

SID=""
if SID="$(rx_session_id "$SESSION")"; then
  if rx_window "$SID" "$WINDOW" >/dev/null; then
    echo "Window already exists: ${TARGET} (wrap up the old one first, or pick another name)" >&2; exit 2
  fi
  # --keep-open: if the command exits, the window stays so its last screen can be read
  ACTION=(rex window new -s "$SID" "$WINDOW" -c "$WORKDIR" --keep-open --focus=false --json)
else
  rc=$?; [[ $rc -eq 1 ]] || exit 1
  echo "Session $SESSION does not exist; creating it"
  ACTION=(rex new "$SESSION" -c "$WORKDIR" --window "$WINDOW" --keep-open --json)
fi
ACTION+=(${ENVARGS[@]+"${ENVARGS[@]}"} -- "${PROGRAM[@]}")

if [[ $DRY -eq 1 ]]; then
  printf '[dry-run]'; printf ' %q' "${ACTION[@]}"; echo
  echo "[dry-run] then wait up to ${TIMEOUT}s for Claude Code to come up (/$STARTED_RE/); answer the trust question: $([[ $TRUST -eq 1 ]] && echo yes || echo no)"
  exit 0
fi

OUT="$("${ACTION[@]}")"
[[ -n "$SID" ]] || SID="$(jq -r '.session_id' <<<"$OUT")"
BLOCK="$(jq -r '(.block_ids // .initial_windows[0].block_ids)[0]' <<<"$OUT")"
[[ "$BLOCK" == block:* ]] || { echo "Rex did not report the new window's block: $OUT" >&2; exit 3; }

waited=0; trusted=0
while :; do
  screen="$(rx_screen "$SID" "$BLOCK")"
  if grep -Eq -- "$TRUST_RE" <<<"$screen"; then
    if [[ $TRUST -ne 1 ]]; then
      echo "Waiting on the trust-folder question in ${TARGET}; a human needs to answer it there (the first message is delivered right after):" >&2
      tail -n "$TAIL" <<<"$screen" >&2; exit 4
    fi
    if [[ $trusted -eq 0 ]]; then
      # Screen-reader mode asks "Enter y/n:"; the default dialog has "Yes" preselected and only needs Enter.
      if grep -Eq 'Enter y/n' <<<"$screen"; then rex send -s "$SID" -b "$BLOCK" 'y'; sleep 1; fi
      rex send-key -s "$SID" -b "$BLOCK" enter
      trusted=1; echo "Answered the trust-folder question for $WORKDIR"
    fi
  elif grep -Eq -- "$STARTED_RE" <<<"$screen"; then
    break
  fi
  state="$(rx_state "$SID" "$BLOCK" | cut -f2)"
  if [[ "$state" == exited* ]]; then
    echo "The start command ${state} in ${TARGET} (check --cmd). Screen tail:" >&2
    tail -n "$TAIL" <<<"$screen" >&2; exit 3
  fi
  if [[ $waited -ge $TIMEOUT ]]; then
    echo "Claude Code did not come up within ${TIMEOUT}s in ${TARGET}. Screen tail:" >&2
    tail -n "$TAIL" <<<"$screen" >&2; exit 3
  fi
  sleep 1; waited=$((waited + 1))
done

sleep 2
echo "Started ${TARGET} as session \"${NAME}\" with the first message from ${MSG} (up after ${waited}s). Screen tail:"
rx_tail "$SID" "$BLOCK" "$TAIL"
