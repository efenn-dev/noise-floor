# Noise Floor | The town fights back

31 December 2026 · Private development plan

The first playtest asks whether a miss makes sense. The next asks whether the player can use that miss to solve a problem. Later, a change the players make on one trip should give them a new choice on the way home.

## Now playing | Diversion

Run **Try the Diversion.cmd** or open `res://scenes/diversion.tscn` in the private build. Six shamblers have their backs to you. Get through EXIT 02 unseen, with all six alive and out of the painted lane. The drill uses real hearing, line of sight and movement. It starts no campaign, deals no damage to the player and has no save slot.

1. Begin with the crossbow. Shoot the diamond on **STEEL** to the left. Listen for the bolt landing after the launch. Watch where the group turns.
2. When the gate light turns green, walk down the middle. The light counts bodies, so someone looking back can still catch you. Sprinting can also give you away.
3. Press **T** and try **TIMBER** on the right from the same spot. Reset again, press **2** and fire the rifle at the steel. Compare which end of the shot gets their attention.
4. Try the glass on the right or repeat after dark with **N**. Get closer to compare the sparks, splinters, dust and shards. The wood is easier to hear at night.

Idle or searching zombies follow the strongest sound they can hear. A shot cannot turn a chase off. Walls, distance and existing factory noise matter. New marks on fixed surfaces fade after 12 seconds with a limit of 48. Surviving bolts show on the struck bone, up to four per body. The existing corpse loot count is independent of that display limit. The marks and attachments are temporary.

## Foundry Range

Use **Play Ballistics III Range.cmd** for repeatable target practice. **Play Ballistics III.cmd** opens the normal game with the new behavior and a separate profile. Both players need this same trial revision for co-op. **Play Linked Trial.cmd** and **Play Linked Range.cmd** remain on the previous revision.

| Control | Action |
| --- | --- |
| 1, 2, 3, 4 | Pistol, scoped hunting rifle, pump shotgun, crossbow |
| Mouse buttons | Click left to fire, hold right to aim |
| R, V | Reload, inspect |
| H | Show or hide animated hitboxes, including behind cover |
| G | Toggle normal spread and a straight launch. Gravity stays on |
| N, F | Change between morning and night, toggle flashlight |
| T | Return to the line, replace the pane, replenish ammunition and clear the score |
| Esc | Leave the range |

### A five-minute trial

1. Start on the 25 m plate with the rifle. Watch for the light above the target and a mark on the steel. Compare with the crossbow. Switch spread off to separate drop from aim and recoil.
2. Aim farther left. Try the Brute, then turn on the hitboxes and see where the head moves. Follow the runner across the concrete barrier. A low shot should stop at the barrier. Try the crawler low on the right.
3. Try the shambler at the window. Break the glass, fire through the opening and check the sill separately. Reset and compare with the shotgun. One shell counts as one attempt, with separate pellet impacts.
4. With the scope, compare 50 and 80 m. Switch to night and decide whether the impact, distance markings and moving body stay readable. Compare with a normal solo start.

Targets stay up for repeated shots. The number beside each impact is the simulated travel time to that contact. Drop measures fall from the initial launch direction. The counter credits a trigger pull once if it hits steel or a zombie. The glass and the divider are cover. The closest and farthest plates are 10 and 80 m from the starting mark.

## Development sequence

| Milestone | Playable change | Evidence before promotion |
| --- | --- | --- |
| Ballistics I · private | One set of animated head, torso, arm and leg boxes. The nearest obstruction wins. The glass opening, posts and sill are tested separately. | Repeat the Brute, crawler, moving target, bone gap, thin cover and broken pane cases. Include angled shots, doors, car edges, fences and targets either side of 45 m. |
| Ballistics II · private | All four handheld weapons fly. Pellets retain spread and distance falloff. Trigger noise is immediate. Damage, head feedback, limb effects and bolt recovery happen on contact. | Check impact cues at close range, drop at distance, moving targets, reload and weapon swaps. Compare frame time with a crowd before tuning. |
| First Light II · private | [Shopfronts, gardens, seasonal trees, mill fittings and night lighting](FIRST_LIGHT_II.md) give each street its own silhouette. | Walk the same route in daylight and at night on both PCs. Check the low preset, aiming over cover, interaction prompts and unchanged walkable paths. |
| Co-op C · private | The host handles the guest's panel actions and dismantling. Factory counts and fitted parts are shared. | Compare nail and machine counts, attachments and loose contents after taking the last item together, reloading and rejoining. Repeat on both PCs. |
| Weapons and workbench · private | New finishes, a sling, fitted clothing and a bench with repair and crafting controls. | Inspect the sling, aim through the scope and test a repair from each side. Keep the original rifle and scope. Charge for the kit once. |
| Linked shots · private | A guest sends one trigger pull. The host checks the held gun and runs every flight. Only the shooter receives hit confirmation and credit. | Test cover, glass, damage, ammo, XP and pickups after swaps, reloads and rejoining. Compare moving targets and perceived delay on two PCs. |
| Ballistics III · private | Divert a group with an impact. Compare steel, wood, masonry, soft ground and breakable glass. Shots give directional reactions, visible bolts, short-lived marks and a passing sound for a nearby teammate. An arm hit interrupts a swing and a leg hit shows the limp. | Try the solo crossing. In a matching two-PC world, draw zombies away from a friend. Check impact volume, cover, a near miss, marks and the blood setting. |
| Reclamation · proposed | Restore power block by block. Light the diner, open a freight lane with the foundry crane, then run the line quietly or defend the humming substation. | The new route survives saving, loading and joining. The crew can solve the noise problem with belts, mufflers or a diversion. |

### The upstairs firing line

**Try the Two-Story Factory.cmd** starts a private practice world. Walk up the right-hand ramp, turn back toward the yard and try the scoped rifle on the window. Use **V** to inspect the wood and sling. Go down to see the smelter, then follow a plate up the lift to the press.

The same floors, machines, sloped belts and hit detection are in the linked game. Verify shots both ways through a landing and against a slab. Recover a bolt upstairs. Stock two turrets at the same position on different levels and dismantle only the upper one. Place a weapon on a slab and remove the slab. Its model and pickup should move together. Next, try moving targets and a collapsing floor under real network delay.

### Linked playtest

1. Start the same build on two PCs. Host a fresh world and join it. At a workbench, have the guest craft a repair kit with three scrap metal and six nails. Repair a damaged scoped rifle. Check the sight, magazine, condition and material counts.
2. Have the guest shoot a pane once. Both players should see it break. Check the sill separately. Swap who fires, then shoot at a runner behind cover. Listen for a single trigger sound and check which player gets the hit cue.
3. Try the crossbow at 25 m. Switch weapons before the bolt arrives. If the bolt survives a wall strike, collect it and have the other player try too. Compare the counts, reload the host save and reconnect. Old impacts should stay silent.
4. Pass a shot beside your teammate toward a corrugated building or truck. The teammate should hear the passing round once, even for a shell. Put solid cover in the way and repeat. Both players should hear the same impact in the world. Swap roles and compare a quiet bolt against a rifle report while an idle group blocks a route.

- **Town centre.** A barricaded shop has goods behind its counter, a noisy street entrance and a longer route through a back alley or roof. A repaired neon sign becomes a night landmark.
- **Industrial district.** Follow the freight siding to a trapped load. Salvage a spare part, power the crane and choose when its warning bell sounds. A maintenance tunnel provides a second route.
- **Residential streets.** Different floor plans, garages, unfinished barricades and abandoned camps hint at what happened and what can be recovered. Keep every route readable from outside.
- **Countryside.** Ditches, dense woodland, neglected farms, cabins and broken roads trade visibility against concealment. Leave a clear horizon landmark for the way home.
- **Player factory.** Let the building tell its story. Visible cables, active belts behind windows, stack exhaust, task lighting and a fortified perimeter show progress. Connect changes to real upgrades and power state.

## Implementation boundaries

The flight model uses a 20 Hz clock and a swept segment per tick. The shot stores its firing slot, direction, gun data and damage. The world supplies the closest solid contact and tests fitted bone boxes only near that segment, even when their physics areas are asleep. Bolts keep the original speed of 55 game metres per second. The initial tuning uses 220 for pistol, 280 for pellets and 450 for rifle with gravity of 9.8. The 35 m pellet limit and 150 m bullet limit still apply.

The model starts at the camera and tests the full first segment. It has no penetration, ricochets, wind, zeroing, muzzle offset or rewind. World props use their existing collision geometry except for the pane and frame checks. Targets use their current host pose at each tick. The guest predicts the trigger, recoil and magazine. Reliable updates carry numbered impacts and moving bolt positions. In-flight rounds and the impact history are transient. A save preserves the results of a hit. Turrets, melee and thrown items retain their own rules.

Keep the family channel at its approved build until the isolated changes have been played and the combined branch passes. A successful automated run alone cannot decide how the timing feels.
