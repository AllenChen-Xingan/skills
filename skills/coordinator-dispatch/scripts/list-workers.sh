#!/usr/bin/env bash
# list-workers.sh — machine side of the progress board: windows + screen tails
# (+ the "Where I am"/"Status" lines from each worker's handoff page, if a dir is given).
set -euo pipefail

usage() {
  cat <<'USAGE'
Usage: list-workers.sh <session> [options]

List every window in Rex session <session>: window name · current program · running or exited ·
last N lines of the screen (blank lines dropped). With --handoff-dir, also show the "Status" and
"Where I am" lines from <dir>/<window name>.md.

Options:
  --lines N          screen-tail lines to print per window (default 5)
  --handoff-dir DIR  handoff page directory (file name = <window name>.md)
  --window W         only show this one window
  -h, --help         show this help
Example: list-workers.sh myws --lines 8 --handoff-dir "/path/with space/proj/state/handoff"
USAGE
}

LINES=5; HDIR=""; ONLY=""; POS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --lines) LINES="$2"; shift 2 ;;
    --handoff-dir) HDIR="$2"; shift 2 ;;
    --window) ONLY="$2"; shift 2 ;;
    -*) echo "Unknown option: $1" >&2; usage >&2; exit 1 ;;
    *) POS+=("$1"); shift ;;
  esac
done
[[ ${#POS[@]} -eq 1 ]] || { usage >&2; exit 1; }
SESSION="${POS[0]}"

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=rex-lib.sh
source "$HERE/rex-lib.sh"
rx_need || exit 1
SID="$(rx_session_id "$SESSION")" || { echo "Session does not exist: $SESSION" >&2; exit 1; }

rx_windows "$SID" |
while IFS=$'\t' read -r name _wid block; do
  [[ -n "$ONLY" && "$name" != "$ONLY" ]] && continue
  IFS=$'\t' read -r prog state < <(rx_state "$SID" "$block")
  echo "== $name · $prog · $state"
  if [[ -n "$HDIR" && -f "$HDIR/$name.md" ]]; then
    grep -E '^\s*-?\s*\*\*(Status|Where I am)' "$HDIR/$name.md" | head -n 4 | sed 's/^/   handoff page: /' || true
  fi
  rx_tail "$SID" "$block" "$LINES" | sed 's/^/   | /'
done
