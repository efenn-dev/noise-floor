#!/usr/bin/env bash
# Horde brains (an experiment, OFF by default; docs/HORDE_BRAINS.md): what a horde learns over N nights in the
# practice arena (src/sim/horde_arena.gd), as a markdown table. Numbers only, CPU only; not part of tools/test.sh.
#   tools/horde_nights.sh [--nights=N] [--scenario=decoy|yard|field] [--seed=S] [--fresh] [--classic] [--out=PATH]
# --classic: ordinary zombies (no brains) in the same nights, the baseline.
# Defaults: 20 nights of "decoy" (the walled yard plus a louder machine alone in the field), seed 1, the pre-trained
# starting brains (data/horde_start.json). On Emmitt's PC: one heavy job at a time.
set -uo pipefail
cd "$(dirname "$0")/.."
bash tools/godot.sh --headless --path . --import >/dev/null 2>&1 || true
log="$(mktemp)"
bash tools/godot.sh --headless --path . --script res://test/stress/horde_nights.gd -- "$@" 2>&1 | tee "$log"
status=${PIPESTATUS[0]}
if grep -qE "SCRIPT ERROR|Parse Error|ERROR: horde" "$log"; then
  echo "horde_nights.sh: errors above - counting as a failure" >&2
  status=1
fi
rm -f "$log"
exit "$status"
