#!/usr/bin/env bash
# rex-lib.sh — the one place these scripts talk to Rex. Source it; do not run it.
#
# Words: a Rex *session* is the workspace, a Rex *window* is a tab in it (one
# worker per tab), a *block* is the terminal inside the tab. Sessions and windows
# are addressed by label here; Rex itself is always called with full IDs, because
# labels may repeat.

rx_need() {
  command -v rex >/dev/null || { echo "rex not found (the Rex terminal's command-line tool)" >&2; return 1; }
  command -v jq >/dev/null || { echo "jq not found" >&2; return 1; }
}

# rx_session_id LABEL -> session ID on stdout.
# Returns 1 if no session has that label, 2 if several do.
rx_session_id() {
  local ids n
  ids="$(rex ls --json | jq -r --arg l "$1" '.sessions[]? | select(.label == $l) | .session_id')"
  n="$(printf '%s' "$ids" | grep -c . || true)"
  if [[ "$n" -eq 0 ]]; then return 1; fi
  if [[ "$n" -gt 1 ]]; then echo "Several Rex sessions are labeled $1; rename one (rex session rename)" >&2; return 2; fi
  printf '%s\n' "$ids"
}

# rx_windows SESSION_ID -> one line per window: label<TAB>window_id<TAB>block_id
rx_windows() {
  rex window ls -s "$1" --json |
    jq -r '.windows[]? | [.label, .window_id, .focused_block_id] | @tsv'
}

# rx_window SESSION_ID LABEL -> window_id<TAB>block_id of the window with that label.
# Returns 1 if there is none, 2 if several.
rx_window() {
  local rows n
  rows="$(rx_windows "$1" | awk -F'\t' -v l="$2" '$1 == l { print $2 "\t" $3 }')"
  n="$(printf '%s' "$rows" | grep -c . || true)"
  if [[ "$n" -eq 0 ]]; then return 1; fi
  if [[ "$n" -gt 1 ]]; then echo "Several windows are labeled $2 in this session" >&2; return 2; fi
  printf '%s\n' "$rows"
}

# rx_screen SESSION_ID BLOCK_ID -> the terminal's text, blank lines dropped.
rx_screen() {
  rex capture -s "$1" -b "$2" --trim 2>/dev/null | grep -v '^[[:space:]]*$' || true
}

# rx_tail SESSION_ID BLOCK_ID N -> last N non-blank lines.
rx_tail() { rx_screen "$1" "$2" | tail -n "$3"; }

# rx_state SESSION_ID BLOCK_ID -> program<TAB>running   or   program<TAB>exited <code>
rx_state() {
  rex block call -s "$1" -b "$2" process 2>/dev/null | jq -r '
    ((.foreground // .child // {}) | (.argv0 // .name // "-")) as $p
    | if .last_exit == null then [$p, "running"]
      else [$p, "exited \(.last_exit.exit_code)"] end | @tsv' 2>/dev/null ||
    printf -- '-\tunknown\n'
}

# rx_self_window -> window ID of the terminal this script runs in, or nothing outside Rex.
rx_self_window() {
  [[ -n "${REX_BLOCK:-}" ]] || return 0
  rex block inspect "$REX_BLOCK" --json 2>/dev/null | jq -r '.block.window_id // empty' || true
}
