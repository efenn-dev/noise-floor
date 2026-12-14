# Horde brains (an experiment, off by default)

Branch `exp/horde-brains` (worktree `C:/projects/noise-floor-horde-brains`). Not a milestone, and not merged: the
normal game is unchanged unless you switch it on.

## What it is

Every zombie gets a tiny brain, like the creatures in tiny-minds: 14 senses wired through 6 inner neurons to 4
actions, 108 numbers in all. The brain doesn't walk the zombie (the navmesh still does that). It makes the choices:

- **Which sound to go to.** It hears the two loudest sounds and decides about each: "is this worth walking to?" An
  ordinary zombie always walks to the loudest. A brain can learn to pass up a loud machine nobody is near (a decoy)
  for a quieter place where people have been.
- **How fast** it walks (0.85x to 1.2x normal).
- **How wide it swings round you** when there's a crowd (up to 6 m to one side), so a crowd doesn't come at you in
  one line.
- **Whether to groan for the others** when it sees you. A groan is a real sound the other zombies can hear and
  follow; the groaner stands still for under a second while it calls.

Its senses: how loud the sound is, whether it's steady (a machine) or sudden (a step, a shot), how busy with people
the place round that sound has been in the last half minute, whether it's another zombie's groan, how far away,
whether it sees you and how close, night, walking into a wall, how many zombies are round it, where it's already
going, and how hurt it is.

**Learning between nights.** The horde has 16 brains. Zombies get them in turn as they appear. Through the night
each zombie earns a score: how close it got to you, bites, pieces it broke, bites by zombies it called with a groan,
minus time stuck, groans and hurrying. At dawn every brain is judged by the zombies that carried it, and the **4
worst are replaced** by slightly changed copies of the better half (that "4" is the cap on how fast the horde
learns). Zombies already out keep their brains; the next night's get the new ones. If fewer than 6 brains had
anything to decide (a quiet night), it learns nothing.

**Night 1 is close to ordinary zombies.** The starting horde was taught in a practice arena first (40 short nights
with a bot survivor), so night 1 isn't random twitching. Then the parts it shouldn't know yet were wiped, so on
night 1 it walks to every machine, at normal speed, straight at you, without groaning, like the zombies you know.
(Over 11 practice nights before any learning, 72% went to the decoy against 77% for ordinary zombies, and 19%
reached the survivor against 13%: a little sharper, because it practised going for the survivor.) Telling a decoy
from a place with people, the groans, the flanking: it learns those in your game, a few brains a dawn.

**What you can see:**
- **Eyes that glow.** The more times a zombie's brain has changed since night 1, the brighter its eyes, red-orange
  (full glow at 6 changes). You see it up close at night.
- **Groans.** A deep, slow moan, and the zombie stands still for a moment. Others that hear it may come.
- **"What the horde learned"** on the base log screen (L), under your machines: the mind reader. Every brain is
  asked the same made-up questions (a loud machine nobody is near against a quieter place with people; that
  machine alone; your footsteps; a groan; you in sight) and the screen says what share would do what, against
  night 1. Each dawn the base log says what changed in plain words, e.g. *"They're learning your decoys: 38% would
  pass up a louder machine nobody is near for a quieter place with people (25% before)."*

## How to try it

From the experiment's folder (its `play.bat` skips the update because it's not on main, and plays this branch):

```
C:\projects\noise-floor-horde-brains\play.bat --horde-brains
```

or tick **Settings → "Zombies that learn (experiment)"** in that copy. To see a horde that has already learned for
10 practice nights, with the readout open (the window takes about 15 seconds to appear while it practises):

```
C:\projects\noise-floor-horde-brains\play.bat --horde-learned=10 --horde-mind
```

Co-op: the brains run on the host's PC only. Your son's PC (joining) sees the groans and the glowing eyes. Both PCs
must run this branch to see them.

Saves: the horde's brains go in your save (an extra part the normal game doesn't read). A save played here and then
loaded in the normal game works, but if the normal game saves it again, the horde forgets what it learned and starts
over from night 1's brains next time you play it here.

## What the horde learned: the numbers

A headless run, no graphics, the real zombie rules (`tools/horde_nights.sh`). The practice arena's "decoy" night:
a bot survivor works inside a walled yard (12 m a side) beside a generator, shooting a pistol at zombies it sees
(it can miss); an equally loud salvager stands alone 44 m east, outside the walls (so outside, it's the loudest
thing), with nobody near it: the decoy. Six zombies stand about,
and every 20 s a wave of 5 comes from 45-65 m out, sent to the loudest machine outside (the decoy), like the
game's waves. 36 zombies and 3 minutes a night, 20 nights. "Ordinary zombies" is the same 20 nights, the same
waves from the same places, with no brains.

| seed 1 | ordinary zombies, nights 1-5 | ordinary zombies, nights 16-20 | brains, nights 1-5 | brains, nights 16-20 |
|---|---|---|---|---|
| zombies that went to the decoy | 72% | 90% | 52% | **13%** |
| zombies that reached the survivor | 14% | 2% | 41% | **74%** |
| bites a night (damage) | 148 | 10 | 320 | 480 |
| times the survivor went down a night | 1.2 | 0.0 | 3.2 | 4.8 |

Two more seeds (different nights), brains only, first five nights against the last five: decoy 57% to 23% and 55%
to 35%; reached the survivor 31% to 65% and 42% to 66%.

The mind reader after 20 nights (seed 1), against night 1:

- would pass up a louder machine nobody is near for a quieter place with people: **0% to 75%**
- go to a machine nobody is near even when it's all they hear: **100% to 25%**
- groan for the others when they see you: **0% to 56%**
- swing out round you in a crowd: **0 m to 2.4 m**
- walking speed: unchanged (1.00x); following your footsteps: unchanged (100%)

Seeds 2 and 3 learned the same lesson more slowly (decoys passed up by 44% and 25% of brains after 20 nights).

In plain words: on night 1 the decoy pulled in about three zombies in four, brains or not. Over the last five
nights only 13% of the brain zombies went to it, and three in four reached the survivor instead; more of them groan
for the others when they see you, and a crowd spreads out round you a little. Ordinary zombies never learn: on the
same last five nights the decoy pulled in 90% of them. Every night's numbers: docs/perf/horde-brains-2026-12-14.md.

**Speed.** 200 zombies in the town with 50 machines, four game hours, headless (`tools/stress.sh --horde-brains`,
same PC, same hour): ordinary zombies **7.1 ms** a tick on average (worst 25.8 ms), with brains **9.5 ms** (worst
27.5 ms). About a third more on the average tick, almost nothing on the worst; the sim has 50 ms a tick. (October's
report measured 3.8 ms for the ordinary run; much has landed since and main wasn't re-measured today, so compare
the two lines with each other. With the setting off, zombies run the same code as main, plus a few checks.)

## How it works (for the next session)

- `src/sim/tiny_brain.gd` (`TinyBrain`): the brain (`run`, written out by hand for speed; `run_slow` is the plain
  version the test checks it against), `random`, `mutate`, `to_array`/`from_array`.
- `src/sim/horde_mind.gd` (`HordeMind`, `sim.horde_mind`, `horde.mind`): the 16 brains, `assign`/`give`, `listen`
  (replaces Horde's loudest-sound rule for a zombie with a brain), `note_tick` and `score`, `bank` (a cleared
  corpse's score), `end_night` (the dawn), `probe`/`describe`/`readout` (the mind reader), `to_dict`/`load_dict`.
- `src/sim/noise_field.gd`: `track_life`, `life`, `life_level` (people's one-off sounds remembered 30 s; zombies,
  machines, turrets, decoys, bells and breaking glass don't count), `heard_list` (the N loudest heard).
- `src/sim/zombie_brain.gd`: `pace`, `flank`/`flanked`, `start_groan`/`groaning`, `glow`, the score fields.
- `src/sim/horde_arena.gd` (`HordeArena`): the practice arena ("field", "yard", "decoy"); `learn_nights`.
- `data/horde_brains.json`: every number (pool size, pace range, flank, the groan, the learning cap and change size,
  the score weights, the people-memory). **To slow the learning down, lower `replace_per_night`** (4 of 16 now).
- `data/horde_start.json`: the starting horde, from `tools/horde_train.sh` (re-run it after changing the senses or
  the arena; it's deterministic).
- Saves: `SaveGame` writes "horde_mind" and each zombie's "mind" only when there are brains. No save VERSION
  bump on purpose: this worktree shares the main game's saves, the main game refuses a newer VERSION, and it
  already ignores these two keys. `test/fixtures/save_v27.json` (a save without brains) must keep loading.
- Co-op: `NetSync` adds each brain zombie's groaning and glow to the refresh; the joiner's sim never runs brains.
- Settings: `Settings.horde_brains` ("Zombies that learn (experiment)"); flags `--horde-brains`,
  `--horde-learned=N`, `--horde-mind`.
- Tests: `test/test_horde_brains.gd` (198 checks).

## Known gaps

- Measured in the practice arena only. Real nights in the town are longer, with real waves, walls, turrets and two
  players; whether it's fun there is the question for a play session.
- Walking speed never evolved (it stays 1.00x): hurrying costs a little and didn't pay in the arena.
- The glow is small (the eyes). If it's too hard to notice, the next step is a stronger glow or a slight hunch.
- The named dead (Old Pete and the guardians) never get brains, on purpose.
- `--horde-learned=N` practises before the window draws (about 1.5 s a night).
- A save played and saved in the normal game forgets the horde's learning (see Saves above).
