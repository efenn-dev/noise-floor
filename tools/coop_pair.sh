#!/usr/bin/env bash
# Two real copies of the game on this PC (headless, 127.0.0.1): does each see the other move? See test/stress/coop_pair.gd.
# Saves go to a throwaway folder, never the player's own. Usage: tools/coop_pair.sh [port] [--fail-first] [--rejoin] [--reload]
set -uo pipefail
cd "$(dirname "$0")/.."
port=40799
if [[ "${1:-}" =~ ^[0-9]+$ ]]; then port="$1"; shift; fi
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
run() {  # role, its options
  local role="$1"; shift
  mkdir -p "$tmp/$role"
  local data="$tmp/$role"
  if command -v cygpath >/dev/null; then data="$(cygpath -w "$data")"; fi
  APPDATA="$data" XDG_DATA_HOME="$data" timeout 170 bash tools/godot.sh --headless --path . \
    --script res://test/stress/coop_pair.gd -- "--role=$role" "--link-port=$port" "$@" >"$tmp/$role.log" 2>&1
}
run host "$@" & h=$!
run joiner "$@" & j=$!
wait $h; a=$?
wait $j; b=$?
# A freed scene in a callback can still leave two "OK" lines. Check the engine
# output as well as both exit codes and both end markers.
errors='^ERROR:|SCRIPT ERROR|Parse Error|Requested node'
grep -hE "^PAIR|$errors" "$tmp/host.log" "$tmp/joiner.log" | uniq -c
if grep -qE "$errors" "$tmp/host.log" "$tmp/joiner.log"; then exit 1; fi
[ "$a" = 0 ] && [ "$b" = 0 ] &&
  grep -qE '^PAIR host: OK[[:space:]]*$' "$tmp/host.log" &&
  grep -qE '^PAIR joiner: OK[[:space:]]*$' "$tmp/joiner.log"
