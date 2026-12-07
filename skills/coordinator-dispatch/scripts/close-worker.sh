#!/usr/bin/env bash
# close-worker.sh — print the screen tail, ask for confirmation, then close one Rex window.
set -euo pipefail

usage() {
  cat <<'USAGE'
Usage: close-worker.sh <session> <window> [options]

Print the screen tail of window <window> in Rex session <session>, then close that window after
confirmation (only that one window; other windows in the session are not touched).
Refuses to close the window it is running in (so the coordinator cannot close itself).

Options:
  --yes      do not ask, close right away (only use after a human has read the screen tail)
  --tail N   number of screen-tail lines to print (default 15)
  -h, --help show this help
Exit codes: 0 closed · 1 bad arguments / not found · 5 cancelled by user · 6 refused to close the current window
USAGE
}

YES=0; TAIL=15; POS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --yes) YES=1; shift ;;
    --tail) TAIL="$2"; shift 2 ;;
    -*) echo "Unknown option: $1" >&2; usage >&2; exit 1 ;;
    *) POS+=("$1"); shift ;;
  esac
done
[[ ${#POS[@]} -eq 2 ]] || { usage >&2; exit 1; }
SESSION="${POS[0]}"; WINDOW="${POS[1]}"

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=rex-lib.sh
source "$HERE/rex-lib.sh"
rx_need || exit 1

SID="$(rx_session_id "$SESSION")" || { echo "Session does not exist: $SESSION" >&2; exit 1; }
ROW="$(rx_window "$SID" "$WINDOW")" || { echo "Window does not exist: $SESSION:$WINDOW" >&2; exit 1; }
WID="${ROW%%$'\t'*}"; BLOCK="${ROW##*$'\t'}"

if [[ "$(rx_self_window)" == "$WID" ]]; then
  echo "Refusing to close the current window $SESSION:$WINDOW" >&2; exit 6
fi

echo "== $SESSION:$WINDOW screen tail:"
rx_tail "$SID" "$BLOCK" "$TAIL" | sed 's/^/   | /'

if [[ $YES -ne 1 ]]; then
  if [[ ! -t 0 ]]; then echo "Non-interactive: pass --yes to confirm closing" >&2; exit 5; fi
  read -r -p "Close window $SESSION:$WINDOW? [y/N] " ans
  [[ "$ans" == "y" || "$ans" == "Y" ]] || { echo "Cancelled"; exit 5; }
fi
rex window close -s "$SID" "$WID" >/dev/null
echo "Closed $SESSION:$WINDOW"
