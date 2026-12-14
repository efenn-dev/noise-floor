#!/usr/bin/env bash
# Horde brains (an experiment, OFF by default; docs/HORDE_BRAINS.md): teaches the starting horde in the practice
# arena (src/sim/horde_arena.gd) and writes data/horde_start.json. CPU only (~1 s a night); not part of tools/test.sh.
#   tools/horde_train.sh [--nights=N] [--seed=S] [--out=PATH]
# Defaults: 40 nights (field and yard, no decoys), seed 1, out data/horde_start.json. Re-run it after changing
# TinyBrain senses or the arena. On Emmitt's PC: one heavy job at a time.
set -uo pipefail
cd "$(dirname "$0")/.."
bash tools/godot.sh --headless --path . --import >/dev/null 2>&1 || true
log="$(mktemp)"
bash tools/godot.sh --headless --path . --script res://test/stress/horde_train.gd -- "$@" 2>&1 | tee "$log"
status=${PIPESTATUS[0]}
if grep -qE "SCRIPT ERROR|Parse Error|ERROR: horde" "$log"; then
  echo "horde_train.sh: errors above - counting as a failure" >&2
  status=1
fi
rm -f "$log"
exit "$status"
