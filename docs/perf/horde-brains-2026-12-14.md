# Horde brains: what a horde learns in the practice arena (2026-12-14)

An experiment on branch exp/horde-brains (docs/HORDE_BRAINS.md). Made with `tools/horde_nights.sh --nights=20` (brains, from data/horde_start.json) and `tools/horde_nights.sh --nights=20 --classic` (ordinary zombies, the same 20 nights: the same waves from the same places), seed 1, headless on Emmitt's PC. The decoy arena: a bot survivor works inside a walled yard (12 m a side) beside an 80 dB generator and shoots a pistol at zombies it sees; an 80 dB salvager stands alone 44 m east outside the walls (the decoy, the loudest sound outside); 6 zombies stand about and a wave of 5 comes every 20 s until 2 minutes in, sent to the decoy; 3 minutes a night, 36 zombies.

## With brains

Each row is one night with the brains the horde had then. decoy = zombies that went to the lone machine; reached = zombies that got to the survivor (3 m); bites = damage to the survivor; downs = times it went down; walls = yard walls broken. Mind reader (the share of the horde's 16 brains): pass = pass up a louder machine nobody is near for a quieter place with people (an ordinary zombie: never); lone = go to a machine nobody is near when it's all they hear; people = follow people's sounds; answer = follow a groan; call = groan on seeing you; pace = speed when seeing you; flank = swing in a crowd.

| night | zombies | decoy % | reached % | bites | downs | walls | kills | groans | score mean | brains replaced | pass % | lone % | people % | answer % | call % | pace | flank m |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 36 | 72 | 28 | 300 | 3 | 6 | 8 | 0 | 1.42 | 4 | 0 | 100 | 100 | 94 | 0 | 1.00x | 0.0 |
| 2 | 36 | 36 | 47 | 400 | 4 | 11 | 9 | 35 | 2.23 | 4 | 13 | 94 | 100 | 88 | 19 | 1.00x | 0.1 |
| 3 | 36 | 89 | 17 | 100 | 1 | 5 | 10 | 48 | 0.83 | 4 | 13 | 88 | 100 | 81 | 38 | 0.99x | 0.5 |
| 4 | 36 | 36 | 58 | 400 | 4 | 12 | 6 | 89 | 2.31 | 4 | 19 | 75 | 100 | 100 | 50 | 1.00x | 0.5 |
| 5 | 36 | 25 | 56 | 400 | 4 | 14 | 11 | 85 | 2.47 | 4 | 25 | 75 | 100 | 94 | 50 | 1.00x | 0.9 |
| 6 | 36 | 31 | 61 | 500 | 5 | 10 | 8 | 125 | 2.50 | 4 | 25 | 63 | 100 | 88 | 63 | 0.99x | 1.3 |
| 7 | 36 | 11 | 64 | 400 | 4 | 15 | 14 | 134 | 2.37 | 4 | 38 | 56 | 94 | 88 | 69 | 1.00x | 1.3 |
| 8 | 36 | 25 | 61 | 500 | 5 | 14 | 9 | 160 | 2.74 | 4 | 50 | 44 | 100 | 94 | 50 | 1.00x | 1.3 |
| 9 | 36 | 8 | 61 | 500 | 5 | 16 | 5 | 132 | 2.92 | 4 | 44 | 50 | 94 | 88 | 38 | 0.99x | 1.0 |
| 10 | 36 | 11 | 53 | 400 | 4 | 12 | 16 | 123 | 2.17 | 4 | 63 | 44 | 100 | 94 | 38 | 0.99x | 1.0 |
| 11 | 36 | 17 | 78 | 500 | 5 | 14 | 11 | 146 | 3.04 | 4 | 63 | 38 | 100 | 94 | 44 | 0.99x | 1.2 |
| 12 | 36 | 28 | 61 | 500 | 5 | 7 | 3 | 160 | 2.50 | 4 | 63 | 38 | 100 | 94 | 38 | 1.00x | 1.8 |
| 13 | 36 | 39 | 69 | 400 | 4 | 15 | 16 | 161 | 2.36 | 4 | 75 | 25 | 100 | 100 | 38 | 0.99x | 2.4 |
| 14 | 36 | 8 | 69 | 400 | 4 | 16 | 12 | 149 | 2.41 | 4 | 63 | 38 | 100 | 100 | 44 | 1.00x | 2.2 |
| 15 | 36 | 17 | 56 | 400 | 4 | 11 | 13 | 116 | 2.22 | 4 | 69 | 31 | 100 | 94 | 38 | 1.00x | 2.0 |
| 16 | 36 | 19 | 75 | 400 | 4 | 11 | 17 | 147 | 2.09 | 4 | 81 | 25 | 100 | 100 | 50 | 1.00x | 2.7 |
| 17 | 36 | 22 | 72 | 500 | 5 | 12 | 9 | 156 | 2.86 | 4 | 81 | 19 | 100 | 94 | 56 | 0.99x | 2.5 |
| 18 | 36 | 0 | 81 | 500 | 5 | 14 | 3 | 231 | 2.85 | 4 | 94 | 13 | 100 | 100 | 63 | 1.00x | 2.5 |
| 19 | 36 | 8 | 75 | 500 | 5 | 14 | 4 | 193 | 2.67 | 4 | 88 | 13 | 100 | 94 | 56 | 1.00x | 2.4 |
| 20 | 36 | 14 | 67 | 500 | 5 | 14 | 6 | 198 | 2.74 | 4 | 88 | 13 | 100 | 94 | 56 | 1.00x | 2.8 |

20 nights in 30.4 s of wall time (1.52 s a night).
Averages, first 5 nights against the last 5: decoy 52%, reached 41%, bites 320, downs 3.2; decoy 13%, reached 74%, bites 480, downs 4.8.

What the horde learned (night 1's brains against the brains after night 20's dawn):
- They're learning your decoys: 75% would pass up a louder machine nobody is near for a quieter place with people (0% before).
- They've stopped going to a machine nobody is near, even when it's all they hear: 25% still go (100% before).
- More of them groan for the others when they see you: 56% (0% before).
- In a crowd they swing out wider round you: 2.4 m (0.0 m before).

## Ordinary zombies, the same nights (no brains, nothing learned)

| night | zombies | decoy % | reached % | bites | downs | walls | kills | groans | score mean | brains replaced | pass % | lone % | people % | answer % | call % | pace | flank m |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 36 | 83 | 14 | 100 | 1 | 2 | 6 | - | - | - | - | - | - | - | - | - | - |
| 2 | 36 | 56 | 33 | 400 | 4 | 4 | 8 | - | - | - | - | - | - | - | - | - | - |
| 3 | 36 | 75 | 11 | 90 | 0 | 4 | 9 | - | - | - | - | - | - | - | - | - | - |
| 4 | 36 | 64 | 14 | 150 | 1 | 5 | 13 | - | - | - | - | - | - | - | - | - | - |
| 5 | 36 | 81 | 0 | 0 | 0 | 2 | 7 | - | - | - | - | - | - | - | - | - | - |
| 6 | 36 | 83 | 17 | 430 | 4 | 4 | 6 | - | - | - | - | - | - | - | - | - | - |
| 7 | 36 | 39 | 58 | 600 | 6 | 5 | 2 | - | - | - | - | - | - | - | - | - | - |
| 8 | 36 | 67 | 19 | 170 | 1 | 4 | 12 | - | - | - | - | - | - | - | - | - | - |
| 9 | 36 | 53 | 44 | 400 | 4 | 6 | 3 | - | - | - | - | - | - | - | - | - | - |
| 10 | 36 | 83 | 0 | 0 | 0 | 2 | 6 | - | - | - | - | - | - | - | - | - | - |
| 11 | 36 | 75 | 8 | 10 | 0 | 4 | 8 | - | - | - | - | - | - | - | - | - | - |
| 12 | 36 | 69 | 31 | 600 | 6 | 2 | 1 | - | - | - | - | - | - | - | - | - | - |
| 13 | 36 | 86 | 11 | 100 | 1 | 2 | 5 | - | - | - | - | - | - | - | - | - | - |
| 14 | 36 | 94 | 0 | 0 | 0 | 2 | 2 | - | - | - | - | - | - | - | - | - | - |
| 15 | 36 | 28 | 58 | 300 | 3 | 5 | 13 | - | - | - | - | - | - | - | - | - | - |
| 16 | 36 | 81 | 0 | 0 | 0 | 2 | 7 | - | - | - | - | - | - | - | - | - | - |
| 17 | 36 | 92 | 0 | 0 | 0 | 3 | 3 | - | - | - | - | - | - | - | - | - | - |
| 18 | 36 | 86 | 11 | 50 | 0 | 4 | 5 | - | - | - | - | - | - | - | - | - | - |
| 19 | 36 | 97 | 0 | 0 | 0 | 1 | 1 | - | - | - | - | - | - | - | - | - | - |
| 20 | 36 | 94 | 0 | 0 | 0 | 2 | 2 | - | - | - | - | - | - | - | - | - | - |

Averages, first 5 nights against the last 5: decoy 72%, reached 14%, bites 148, downs 1.2; decoy 90%, reached 2%, bites 10, downs 0.0.

## Night 1 before any learning, 11 seeds

One night each (seeds 1-11), brains against ordinary zombies on the same night. The starting horde is close to
ordinary zombies, slightly more dangerous: it was taught in the practice arena to go for the survivor.

| | to the decoy | reached the survivor | bites | downs |
|---|---|---|---|---|
| brains (starting horde) | 72% | 19% | 144 | 1.4 |
| ordinary zombies | 77% | 13% | 105 | 1.0 |

## Speed: 200 zombies (`tools/stress.sh --horde-brains`)

The town, 50 machines, 200 shamblers, 4 game hours from 19:00, headless, one after the other on the same PC:

| run | tick avg ms | tick worst ms | horde.tick us |
|---|---|---|---|
| town + 200 zombies | 7.07 | 25.80 | 6,849 |
| town + 200 zombies with brains | 9.49 | 27.52 | 10,298 |

The sim can spend 50 ms a tick. October's report (docs/perf/stress-2026-10-13-m15.md) measured 3.78 ms for the
ordinary run; much has landed since and main wasn't re-measured today, so compare these two lines with each other.
With the setting off, zombies run main's code plus a few checks a zombie (`thinker` in src/sim/horde.gd).
