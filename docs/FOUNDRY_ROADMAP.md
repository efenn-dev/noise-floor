# Noise Floor | The town fights back

31 December 2026 · Private development plan

The first playtest asks whether a miss makes sense. The next asks whether the player can use that miss to solve a problem. Later, a change the players make on one trip should give them a new choice on the way home.

## Now playing | Foundry Range

Launch **Play Shooting Range.cmd** from the private Noise Floor folder. The range has a separate profile. It never starts a campaign, writes a save slot or connects to a host. The same offline flight and cover rules are active in the private solo game. The regular family build stays separate.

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
| Co-op C · private | The host handles the guest's panel actions and dismantling. Factory counts and fitted parts are shared. The original network shooting rules remain active. | Compare nail and machine counts, attachments and loose contents after taking the last item together, reloading and rejoining. Repeat on both PCs. |
| Linked shots · proposed | Send the host a launch, with shooter and weapon recorded at trigger time. Resolve flight in one place. | Compare motion, cover, glass, damage, ammo, XP, sound and pickups after swaps, reloads and late joins. Every contact must happen once on each screen. |
| Ballistics III · proposed | Metal rings, timber splinters, concrete dust and glass shards. Add short-lived marks, visible embedded bolts, incoming sounds and directional reactions. A struck arm interrupts a grab, a hit knee sells the existing limp. | A quiet bolt into a shutter draws a group away from a friend. Verify distinct launch and impact sounds, wall damping, a cap on marks and the blood setting. |
| Reclamation · proposed | Restore power block by block. Light the diner, open a freight lane with the foundry crane, then run the line quietly or defend the humming substation. | The new route survives saving, loading and joining. The crew can solve the noise problem with belts, mufflers or a diversion. |

### Beyond Main Street

Two follow-ups are in progress in separate checkouts. For ramps and upper floors, check a shot past a landing, an intact slab, a bolt recovered upstairs and two stacked turret cells. For the new models, sling and workbench, check aiming, repair costs, reload poses and agreement between visible limbs and hitboxes. Recheck guest permissions, recipe costs and the E prompt whenever either pass touches shared controls.

- **Town centre.** A barricaded shop has goods behind its counter, a noisy street entrance and a longer route through a back alley or roof. A repaired neon sign becomes a night landmark.
- **Industrial district.** Follow the freight siding to a trapped load. Salvage a spare part, power the crane and choose when its warning bell sounds. A maintenance tunnel provides a second route.
- **Residential streets.** Different floor plans, garages, unfinished barricades and abandoned camps hint at what happened and what can be recovered. Keep every route readable from outside.
- **Countryside.** Ditches, dense woodland, neglected farms, cabins and broken roads trade visibility against concealment. Leave a clear horizon landmark for the way home.
- **Player factory.** Let the building tell its story. Visible cables, active belts behind windows, stack exhaust, task lighting and a fortified perimeter show progress. Connect changes to real upgrades and power state.

## Implementation boundaries

The flight model uses a 20 Hz clock and a swept segment per tick. The shot stores its firing slot, direction, gun data and damage. The world supplies the closest solid contact and tests fitted bone boxes only near that segment, even when their physics areas are asleep. Bolts keep the original speed of 55 game metres per second. The initial tuning uses 220 for pistol, 280 for pellets and 450 for rifle with gravity of 9.8. The 35 m pellet limit and 150 m bullet limit still apply.

The model starts at the camera and tests the full first segment. It has no penetration, ricochets, wind, zeroing, muzzle offset or rewind. World props use their existing collision geometry except for the new pane and frame checks. Targets use their current pose at each tick. Projectile events are transient. Turret rules, melee forgiveness, throwables, saves and the co-op protocol stay as they were. The host and guest both retain the existing network shot rules during this trial.

Keep the family channel at its approved build until the isolated changes have been played and the combined branch passes. A successful automated run alone cannot decide how the timing feels.
