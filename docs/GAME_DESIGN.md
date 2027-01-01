# Noise Floor — Game Design

*Working title. First-person survival automation: Project Zomboid's survival meets Satisfactory's factory building.*

## Pitch

The world ended a few weeks ago. You're alone on the edge of a dead factory town. First you scavenge to stay alive (food, water, sleep, wounds), like Project Zomboid. Then you build machines and conveyor belts, like Satisfactory, so the things you need get made automatically: canned food, clean water, power, ammo, wall panels.

**The catch: machines make noise, and noise draws the dead.** A bigger factory is a louder factory. Every upgrade trades more production against staying hidden.

### October 1989

In this county, decades of industrial safety investment put cheap controllers, field locators and service robots in ordinary workplaces. Homeward promised to guide every shift home. Its equipment still functions. Follow a quiet bearing to find scrap, risk an audible range fix or call the dead away over a distant speaker. The evacuation counter is the first reason to doubt what the machines report.

The mast rescue still wins the game. Investigating the cause is optional. [Everyone Walks Home](HOMEWARD.md) covers the private R1 and R2 trial, the later roadmap and the story reveal for the team.

**There's no ending.** The town runs dry, the dead get worse the louder you get, and the goal is to last, gearing up with Diablo 2-style loot and Tarkov-style guns, and leaving automated defenses to hold the base while you're out.

## Pillars

1. **Noise is the price of progress.** Every machine has a loudness. Sound spreads, fades with distance, and gets muffled by walls. Zombies walk toward what they hear. You manage it by running loud machines by day, muffling them (costs materials), building decoy noisemakers far from base, and shutting down at night.
2. **Automation exists to solve survival.** Every production chain answers a real need: hunger, thirst, defense, power. There are no abstract points.
3. **Day is for work, night is for fear.** Long days (16 h) and short, dangerous nights (8 h). Nights are dark, zombies are more numerous, and sound carries further.
4. **Readable, grid-snapped building in first person.** Foundations, walls, machines and belts snap to a grid, and belts connect machine ports.
5. **No ending.** You can't beat the world. It gets harder the more you build, and your skills and gear grow to match. The goal is to last.
6. **Small and finished beats big and broken.** Every milestone leaves a game you can launch and play.

## Core loop

- **Minute to minute:** explore → loot → fight or sneak → carry it home.
- **Hour to hour:** craft by hand → build a first machine (fed by hand) → connect machines with belts → add power → production runs by itself → it's loud → zombies come → build walls, traps and turrets → expand.

## Systems (v1 scope)

### Player and survival
Health, hunger, thirst, fatigue, and stamina (sprinting, swinging). Simple injuries: bleeding, fixed with bandages. Death respawns you at your bed with your skills kept. Everything you carried stays where you died until you go back and loot it, and nothing despawns if you die again first. M4 does this with a bag; later it becomes your body. A permadeath hardcore mode comes later as an option.

### Scavenging
Searchable containers in houses, cars and shops (cabinets, fridges, car trunks), each with a loot table. Searching takes time and makes a little noise. **S4 (2026-10-13):** dead zombies are containers too (E on the body): a small table plus whatever the zombie carried; the body lies there four game-hours, thirty seconds once searched. Later: clothes on each zombie, so they look different and give different things.

**Storage (added in M6):** storage crates hold what you can't carry. Building and hand-feeding machines draw from your pockets first, then from any crate within 30 m, and build refunds go back into the crate. The starting kit begins in a crate next to the spawn point.

### Building
Build menu with a ghost preview, grid snapping (2 m foundations), and rotation. Costs come out of your inventory and deconstructing refunds 100%. Pieces: foundation, wall, doorway, door, barricaded window, stairs. **S3 (2026-10-13, from Playtest #1):** B opens a build menu of every piece in groups (Base, Factory, Power, Defense) with costs greyed when you can't pay; clicking one starts building it, Esc stops. A ten-slot **hotbar** under 1-9 and 0 (Satisfactory-style) holds pieces to build and items to use (food, drink, bandages); a number key in the build menu or on an item in your pockets (Tab) puts it on that key. Saved with the game. Doors swing away from whoever opens them and stay solid while open, so you close them from either side and can't walk through the panel.

### Production (first chains)

| Need | Chain |
|---|---|
| Metal | Scrap → **Smelter** → Metal plate |
| Parts | Metal plate → **Press** → Nails / Wall panel / Ammo casing |
| Wood | Logs or furniture → **Saw** → Planks |
| Water | Rain collector → **Purifier** → Clean water |
| Food | Seeds → **Planter** → Vegetables → **Canner** (+ metal plate) → Canned food |
| Power | Fuel (gas cans, siphoned from cars) → **Generator** → Power |

Machines have input and output buffers, and each recipe takes a set time. Belts carry items between ports at a fixed speed. Splitters and mergers come later.

### Power
A generator burns fuel and feeds a power network through poles. Machines draw watts, and if demand exceeds supply, everything stops. Later: solar, wind, batteries. **Quiet power is a big reward because of noise.**

**As built (M7; lines since 2026-12-31):** you run every power line yourself, from the generator to each machine. A machine takes one, a power pole six over 30 m, a power tower eight and 120 m to the next tower; fences that touch share one. Generators (100 W, loudness 80) burn gas cans siphoned from cars, only in proportion to the load, and are silent when idle. Solar panels (60 W x daylight) are silent and used first. Smelter 40 W, press 30 W, purifier 20 W, canner 30 W; the rain collector and planter need no power.

### Noise (the signature system)
- Every source has a **loudness** L from 0 to 100. Continuous: machines, generators. One-off: gunshots, breaking glass, sprinting footsteps.
- **Heard level** at distance d meters = `L − 20·log10(max(d, 1)) − 10 × (walls in between)`.
- A zombie hears a source if heard level ≥ its threshold (20 by day, 14 at night). Example: an unmuffled generator (L = 80) carries ~1 km in open air; muffled to 60, it carries ~100 m.
- A **Director** builds up "heat" from continuous noise near your base. As heat crosses thresholds it sends wanderers, then groups, then a horde along the roads. Heat cools down when it's quiet.
- **Mufflers** are a machine upgrade: −15 loudness, but they cost materials and slow the machine 10%.

### Zombies
Slow shamblers in the Zomboid style, often in groups. States: idle/wander → investigate a sound → chase (on sight) → attack (you or your walls). They wear down structure HP over time. Later variants: rare runners, crawlers.

### Combat
Melee first (pipe, bat, axe): stamina cost, knockback, bonus for hits to the head. Guns come later, and **they're loud**.

### Time
One real minute = one in-game hour, so a full day is 24 real minutes. The sun is up 05:00–21:00 in summer. `src/sim/game_clock.gd` holds the rules.

**Seasons (M16):** a year is four seasons of 7 days: summer (days 1-7), autumn, winter (days 15-21), spring, then summer again. Sun hours: summer 05:00-21:00, autumn 06:00-19:00, winter 07:30-17:30, spring 06:00-20:00 (solar follows). Planters freeze in winter and grow 25% faster in summer; rain collectors run at half speed in winter and 1.5x in spring. A **warmth** meter drains outdoors (autumn 3/5 a game-hour day/night, winter 12/20, spring 1/2, summer none), refills under a roof (+20) and fast by a lit **stove** (planks, 2 game-hours each, 6 m, loudness 15) or a powered **electric heater** (40 W, 5 m, silent); the jacket cuts the drain by 30%. Below 30 stamina comes back at half speed; below 10 you lose 1 health every 20 s. Asleep in a bed, warmth doesn't fall. On autumn and winter nights every sound is heard 3 / 6 dB louder. Numbers in `data/seasons.json`.

## Long game (after first playable)

*Agreed with Emmitt 2026-10-12. Satisfactory runs out of things to do once you finish it. Noise Floor never ends, like Zomboid: the world gets harder the more you build, and your character and gear keep improving to match.*

### The world gets worse
- **The town runs dry.** Loot doesn't respawn, gas in cars goes stale after about 3 weeks, and food spoils. Scavenging carries you early, but by week 3 you have to automate or starve.
- **Infamy.** Every bit of noise you make adds to a permanent infamy score. As it climbs, new zombies appear:
  - **Runners**
  - **Screamers:** yell when they see you and pull in everything nearby
  - **Brutes:** smash walls
  - **Crawlers:** get in through vents
  - **Listeners:** hear quieter sounds

  A bigger factory brings worse zombies, not just more of them.
- **Seasons.** Winter stops crops, the cold means you need heat, and sound carries farther on cold, still nights.
- **Big projects, no final win.** Restart the water tower, power the substation, fix the radio tower (it calls traders, and the dead). Each one is loud enough to trigger a siege, and finishing it opens a harder area. There is no last one.
- **Areas get harder further out:** start town → suburbs → industrial park → hospital → military base → the city. Harder areas hold better loot: higher base tiers, uniques, sets and blueprints.
- **Stats screen:** days survived, deaths, kills, total noise made.

### Skills and perks (Zomboid × Diablo 2)
- **Skills level by doing** (0–10, Zomboid style): Strength, Fitness, Building, Mechanics, Scavenging, Sneaking, Blunt, Blades, Axe, Maintenance, Firearms, First Aid, Farming. (V10, Emmitt 2026-10-13: Melee split Zomboid-style into a skill per kind of weapon, each giving more damage and quicker swings; Maintenance makes weapons wear slower. Weapons wear at their own rate and break at 0, so you need a new one now and then.)
- **Every 3 skill levels earn 1 perk point** to spend in one of three trees. Each perk has ranks 1–5.
  - **Engineer:** faster building, faster machines, quieter machines, faster belts, cheaper mufflers.
  - **Ghost:** silent footsteps, faster searching, better loot rolls, see noise rings, harder to spot.
  - **Fighter:** melee damage, recoil control, reload speed, **Gunsmith** (needed for advanced gun parts).
- **Synergies** like D2: some perks get stronger from points in another tree. For example, Engineer's *Dampened Gears* also gains from Ghost points.
- **Item bonuses** like "+1 to Ghost perks" add a rank to every Ghost perk you've put at least one point into, and can push a perk past rank 5.
- **Respec** needs a rare crafted item, the *Clean Slate*, which is a late-game factory goal.
- **You keep skills and perks when you die.**

### Carry weight (Zomboid style)
- Every item has a weight in kg, starting in M2.
- **Carry limit = 20 kg + 3 kg per Strength level** (20–50 kg). Bags add capacity: school bag +8, hiking pack +18, military rucksack +25.
- Over the limit you move slower, use more stamina, and your footsteps get louder. Over 150% you can't sprint.
- Strength goes up by carrying heavy loads and swinging melee weapons. It also adds melee damage and knockback.

### Loot (Diablo 2 colors and rolls)

| Color | Rarity | Stats |
|---|---|---|
| White | Common | Base stats only |
| Blue | Magic | 1–2 random stats |
| Yellow | Rare | 3–5 random stats |
| Gold | Unique | Named. A fixed list of stats, each rolling within a range |
| Green | Set | Named pieces. Wearing more pieces of the set unlocks bonuses |
| Orange | Crafted | Made at a top-tier machine from a recipe: some fixed stats, some random |

- **Stats roll in ranges**, for example: +10–25% damage, +1–2 to Fighter perks, +1–3 Strength, −5–15 loudness, +5–15 kg carry, +10–20% reload speed, +10–30% durability, +10–25% search speed.
- **Base tiers**, like D2's normal/exceptional/elite: Civilian → Police → Military. Better bases have higher base stats and room for more rolled stats, and they turn up in harder areas.
- **Example unique, Old Pete's Deer Rifle** (gold): +15–30% damage, +1–2 to Fighter perks, −5–10 loudness, threaded barrel. Old Pete carries it himself; he's a named zombie at the hunting lodge.
- **Example set, Night Shift** (green): hard hat, hi-vis vest, work gloves, headlamp.
  - 2 pieces: +15% search speed.
  - 3 pieces: +10 kg carry.
  - All 4: your noises count as 3 quieter.
- **Condition** (Worn → Mint) is durability. Gear wears out and needs repair kits from the factory, so the factory always has work.

### Guns and gunsmithing (Tarkov style)
- A gun is a base plus parts: barrel, muzzle, stock, grip, sight, magazine and light. You swap parts at a workbench.
- Parts change damage, recoil, accuracy, handling and **loudness**. The suppressor is the most important part in the game.
- **The factory supplies the armory.** Early on you get a crude oil-filter suppressor that wears out fast. Later the factory makes machined suppressors and subsonic ammo.
- **Ammo types:**
  - **Subsonic:** quiet, weaker.
  - **Standard.**
  - **Armor-piercing:** for brutes.
- Rare parts and blueprints only come from harder areas, and advanced parts need the Gunsmith perk. Gun parts can roll rarity and stats too.

### Automated defense (keep the base safe while you're away)
- **The base keeps running when you leave.** Machines, belts, turrets and zombies all live in the sim, so an attack on your base follows the same rules whether you're watching or in another town. Only the visuals are skipped. Ammo drains, walls take damage, turrets break.
- **Turrets** take ammo from a belt or a hopper, and accept gun parts (suppressor, scope):

| Turret | Ammo | Noise | Role |
|---|---|---|---|
| Nail turret | Nails (from the Press) | Quiet (L 35) | Weak, cheap first defense |
| Crossbow turret | Bolts | Near silent (L 20) | Slow, strong single shots |
| Rifle turret | Rifle ammo | Loud (L 85) unless suppressed | Long range |
| Shotgun turret | Shells | Loud (L 90) | Close-range crowds |

- **Traps:**
  - **Spike strips:** slow and hurt zombies, wear out.
  - **Bear traps:** pin one zombie.
  - **Tripwire bells:** sound an alarm.
  - **Electric fence:** needs power, stuns.
- **Sensors and simple rules:** a motion or noise sensor triggers an action you pick from a list. Options: shut down loud machines (quiet mode), turn on floodlights, fire a far-off decoy noisemaker to pull a horde away, lock doors. No programming, just sensor → action.
- **Repair station:** uses wall panels from a belt to fix walls in range.
- **Radio:** carry a handheld radio and you hear alerts like "East wall under attack: 18 zombies." The base log shows everything that happened while you were gone.
- **Outposts:** build a second base in another town, with its own defenses. Same rules.
- **The noise trade-off:** loud turrets save you tonight and bring more zombies tomorrow. Quiet defense costs more.

## Tech shape (see CLAUDE.md for rules)
- `src/sim/` holds the game rules as plain classes on a fixed tick (inventory, recipes, machines, belts, power, noise, director, survival), all with headless tests.
- `src/world/` holds what you see and touch: player controller, build ghost, machine and zombie visuals, HUD.
- `data/` holds content (items, recipes, machines) as JSON, checked by a test.

## Milestones

Each milestone is one cloud session or branch, sized to finish. Check the box when it's merged.

- [ ] **Homeward survival instruments.** [Private playtest](HOMEWARD.md#reading-your-instruments) available. Read health, sprint effort, supplies and energy beside the Wayline 88. Get one action for the most immediate problem, even through a scope. Confirm legibility in a live shift before integration.

- [ ] **First Light and factory controls.** Follow the foundry stacks home, recognize streets by their rooflines and see the weather reflected in the road. Press E to check a machine, turret or supply bin before deciding what to move. Unused ammunition can come back out in the field.

**First playable = M1–M5:** walk a dark town, build a noisy machine line, and defend it from the zombies it attracts.

- [x] **M0 — Skeleton.** Godot 4.7 project, greybox town, day/night sun, headless tests, screenshot tool, cloud bootstrap.
- [x] **M1 — Walk the town.** First-person controller (WASD, mouse look, sprint, jump, crouch), flashlight, collisions with the greybox town, HUD clock, Esc to free the mouse. Game clock runs on a fixed sim tick. A test (or scripted run) proves the player can walk forward and is blocked by a wall. Screenshot flag gains a camera pose so shots can be framed.
- [x] **M2 — Build.** Inventory (sim, tested), build mode with ghost preview, 2 m grid snap, rotate, place and deconstruct foundations and walls; debug kit gives starting materials. Building data in `data/`.
- [x] **M3 — Machines and belts.** Item and recipe data, Smelter + Press, belts between ports, items visibly moving, all simulated headlessly on the fixed tick (tests prove throughput: N scrap in → N plates out in T seconds). Hand-feed and take output with interact.
- [x] **M4 — The dead.** Zombies on a navmesh: wander, see, chase, attack the player and walls. Player health, melee weapon, death and respawn. Zombie brain is sim-side and tested (state transitions).
- [x] **M5 — Noise.** Noise sources, the heard-level formula, walls muffling, zombies investigating sounds, the heat Director sending groups at night, mufflers. Debug overlay shows noise rings. **First playable.**
- [x] **M6 — Survive.** Hunger, thirst, fatigue, bleeding; searchable containers with loot tables; eat and drink; water and canned-food chains.
  - Also in M6 (from the long-game plan): every item gets a weight in kg in `data/`, and the player gets a carry limit of 20 kg plus bags (Strength raises it in M12). Over the limit: slower, more stamina use, louder footsteps. Over 150%: no sprinting.
- [x] **M7 — Power.** Generator + fuel, poles and wires, power draw, brownouts; first quiet power source.
- [x] **M8 — Defend.** Doors, barricades, traps, a turret that uses produced ammo; structure HP and repair.
- [x] **M9 — Keep it.** Save/load, main menu, settings (mouse sensitivity, volume, day length), pause.
- [x] **M10 — Look and sound.** CC0 models (ask Emmitt first), machine hums and zombie moans (sound sells the noise theme), fog and flashlight atmosphere, title screen.
- [x] **M10b — Inventory screen.** **Tab** opens your pockets next to any crate in reach, with item icons, counts, weights and your carry limit. Click an item to use it (eat, drink, bandage), drop it, or move it between pockets and the crate (shift-click moves the whole stack). Item icons are made with Codex (`assets/icons/`). This comes before M11, because loot, bags and carry weight all need a place to see your stuff.
- [x] **M10c — Wheels.** Drivable cars, with better-looking ones:
  - **Look:** a few car types (sedan, pickup, van) with worn, rusty, scratched paint, tinted per car. Their textures are mapped to the car itself, not the world, so they don't slide when it moves.
  - **Driving:** **E** gets in and out, WASD drives, Space is the handbrake, **H** is the horn, and headlights come on at night. Physics is Godot's `VehicleBody3D`, and the car models need their wheels as separate parts.
  - **Noise:** a running engine is loud (about a generator) and draws zombies; the horn is very loud.
  - **Fuel:** a car's tank is the gas you can siphon, so siphoning strands it. Refuel from gas cans.
  - **Wrecks:** some cars can't drive (flat tyres, smashed); the rest start if they have fuel.
  - **Keys (Zomboid style, Emmitt's call):** every car has its own key: in the ignition, in the glovebox (search the car), in the nearest house, or lost. Without it you can sit in the car but it won't start, unless you hotwire it (**R** in the car), which needs **Mechanics 2** and gets quicker with skill. Mechanics levels by doing: repairs, mufflers, car repairs and hotwiring. It's the first M12 skill, brought forward.
  - **Damage and storage:** hitting zombies hurts them and the car. The trunk is storage that shows up in the inventory screen.
  - **Saving:** cars are saved where you parked them.
  - **Rules in the sim:** fuel, damage and position are sim state (tested); the world handles the physics, like zombie bodies and brains. Moving cars need navmesh obstacles so zombies path around them.
- [x] **P0 — Playtest kit.** Session log written on death and quit; first-game hints.
- [x] **P1 — Playtest fixes.** Car prompts explain keys and wrecks; play.bat logs its update and the title screen shows the build.
- [x] **P3 — Playtest readiness.** F1 controls screen, a key hint line that fits the moment, a fuller session log, town pieces salvage instead of refunding.
- [x] **W1a — Into the houses.** Houses are grid pieces: doors, windows, rooms with loot, roofs, and walls that muffle.
- [x] **W1b — Life inside.** A zombie in some houses, the factory floor, hordes down the road.
- [x] **W1c — Furniture.** Counters, tables, couches, shelves, bathtubs and toilets as salvageable pieces, placed by the town plan.
- [x] **A1 — Street dressing.** Lamp posts, mailboxes, fences, searchable trash cans, trees and road markings from the street plan.
- [x] **A2 — Zombie variety.** Five bodies from one rigged script, picked per zombie.

**The long game** (see "Long game" above), in this order:

- [x] **M11 — The world gets worse.** Finite loot, stale gas, food spoilage, the infamy score, the first evolved zombies (runner, screamer), the stats screen.
- [x] **M12 — Skills and carry weight.** (Mechanics and the skill table already exist, since M10c.) Skills that level by doing, the Strength-based carry limit and bags, perk points, the three trees with a few perks each, synergies.
- [x] **M13 — Loot.** Rarity colors, stat rolls in ranges, base tiers, durability and repair kits, the first uniques and one set.
- [x] **M14 — Guns.** Firearms, workbench and parts, loudness per part, the crude suppressor, the subsonic ammo chain, the Gunsmith perk.
- [x] **M15 — Automated defense.** The turret lineup fed by belts, traps, sensors and actions, the repair station, attacks that play out while you're away, radio alerts and the base log.
- [x] **M16 — Seasons.** Winter, heat, crop cycles, sound carrying farther in the cold.
- [x] **M17a — The industrial park and the water tower.** A harder second area, the first big project, the water tap.
- [ ] **M17b — Outposts and the substation.**

**Building like Satisfactory, with the noise twist** (stances and order in `docs/DIRECTION.md`, 2026-10-15):

- [x] **F1 — Resource nodes and extractors.** Scrap heaps, wells, fuel tankers and timber stands that only machines can work.
- [ ] **F2 — The Hub and milestones.** Deliver parts to unlock machines and tiers; the radio tower calls in a rescue.
- [ ] **F3 — Build feel.** Drag-placed belts, splitters and mergers, machines that snap together, clear input and output.
- [x] **F4 — The loop closes.** The factory feeds the defense against the hordes its own noise draws: belt-fed turrets, powered lights and fences, panels to the repair station; waves scale with the base's loudness. Session log shows builds, waves and a belt-fed turret still standing at dawn. *(Built in two parts, 2026-10-15/16: loud bases draw bigger waves, the Press makes every turret's ammo, "Defend your base" goals, belts into the Hub, a powered rescue broadcast, power drawn only when the defense works, the dawn perk pick. The measure waits on the next session log.)*
- [x] **F5 — Loudness as a puzzle.** The build ghost shows the heard-radius; muffler tiers and enclosures; outposts worth using; daytime running and dusk shutdown; decoys with a cost. Three visible ways to quiet any base. *(Part 1, 2026-10-16: heard rings on the build ghost, soundproof walls, the sound box, the dusk timer. Part 2, 2026-10-16: hordes go for the loudest sound outside, supply carts bring outposts' output home, decoys wear out.)*
- [x] **F6 — Compact and deep.** Recipes chain into what survival needs and loot runs out of; content sized for a backyard factory of about twenty machines, not Satisfactory's scale. *(Part 1, 2026-10-16: planters keep their seed, cotton and bandages, the 15% chain bonus, "what your base made" in the base log, the "Live off your base" goals. Part 2: the machine overview, days of food and water, shotgun ammo on the Press, med kits.)*
- [x] **F7 — Upper floors.** Foundations as ceilings in three sizes (2, 4, 8 m), ramps, belt lifts, and zombies, sound and sight that know which floor they're on. *(2026-12-31.)*
- [x] **F8 — Belts up and down, and machines that look used.** A sloped belt between floors, corners that curve, a moving band carrying the real items, new belt, lift, splitter, merger, workbench and hopper models, and worn paint, steel and wood on every machine. *(2026-12-31.)*
- [x] **F9 — The first railway.** Track laid like belts with corners that bend by themselves, a cart that runs between two stations, one loading from the crates beside it and one unloading, stopped by a gap, a wall or somebody on the track. *(2026-12-31. Next in this line, Emmitt's: riding it.)*
- [x] **F10 — The bigger map, with coal and oil.** Nine times the ground round the old map, which stays as it was: coal hills, an oil field, a rail yard, a pine forest and a far farm. A coal drill, a pumpjack, a refinery and a coal generator a belt can feed, and a broken old railway to mend that brings it all home. *(2026-12-31. Flat ground still; hills, a lake and more towns are later ideas.)*
- [ ] **PT — The first loud night.** Emmitt builds a loud base on day 1 and survives the wave it draws. Gate for judging the premise and for any outside release.
- [ ] **R1 — Release readiness (private test).** Export preset and a clean-machine Windows build, CREDITS.md complete, a zip to five to ten friends, a 60-second clip. Friends playtest; the code stays solo.

### Private milestones

- [x] [Foundry Range and Ballistics I–II](FOUNDRY_ROADMAP.md) in the private solo build. Try the four firearms on animated targets, steel plates, a moving runner, cover and a breakable window. Awaiting player feedback.
- [x] First Light II, the workbench and host-resolved handheld flight in the private linked trial.
- [x] Two-story factory walkthrough with a prebuilt ramp, press, lift, scoped rifle and a practice pane.
- [ ] Two-PC feedback on shot timing, moving targets, workbench costs and simultaneous changes to the floor supporting a machine.
- [x] [Ballistics III and Diversion](FOUNDRY_ROADMAP.md) in the private build. Test a quiet shot into steel to clear a path through a group. Player feedback and matching two-PC playtest pending.
- [ ] Reclamation. Tie restored power and machine noise to new routes.

## Open questions (decide when we get there)
- Map: hand-built town vs. procedurally generated blocks? (Hand-built greybox until M6.)
- Hardcore mode (permadeath): an opt-in option, after M17. Normal mode keeps skills on death and leaves your items on your body.
- How hard should nights be? Tune after M5 playtests with Emmitt (and the kid).
