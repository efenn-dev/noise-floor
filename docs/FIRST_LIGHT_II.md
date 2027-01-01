# First Light II

## Two rifles in the private preview

Double-click [Try Both Rifles.bat](../Try%20Both%20Rifles.bat) and choose **1** to practice without loading a save. On the range choose **1** for the pistol, **2** for the scoped hunting rifle or **5** for the SKS. Left-click once per shot. Hold the right button to aim. Press **R** to reload, **V** to inspect and **T** to reset the range. The other launcher choices put you on a quiet Main Street with one weapon.

| Primary | Rounds | In play |
| --- | ---: | --- |
| SKS | 10 | Semi-auto, faster follow-up shots, fixed magazine. Use a scope, muzzle part or padded stock. |
| Hunting rifle | 5 | Bolt action, slower and harder hitting. Takes the same parts and can also use an extended magazine. |

Both take standard or subsonic rounds. Find an SKS in police loot, gun lockers, hunting cabins or hunter loot. You can also make one at a workbench with the Gunsmith perk. The damage, timing, crafting cost and drop weights are initial balance choices.

### Working the bolt

On the range, press **2** and fire once. Your right hand leaves the trigger, lifts the handle, pulls the bolt back, pushes it forward and locks it down. The support hand stays under the wood. Hold aim through the shot to see the rifle lower and return to the scope. The full motion takes the original one second between shots. There is no extra key. A dry click leaves the handle alone. Switching guns, reloading or inspecting cancels the cycle and restores the grip.

The [local replay](../.shots/first-light-ii/bolt/index.html) follows the same motion from three angles. Space pauses. The arrow keys step one frame. The stills below the replay include all five ranged weapons and the pistol’s new two-handed grip. For a live view without a scope, start the private launcher and choose **3** for Main Street.

Old hunting rifles and Old Pete’s Deer Rifle keep their saved identities, ammo and parts. Co-op requires two copies of this trial. The previous family preview cannot read a character carrying an SKS, so this trial has its own network compatibility tag. Keep saves made here in the trial profile.

## Take a walk

Double-click **Play First Light II.bat** in this private checkout. Keep the small console open until you quit the game. If another game or test owns the PC, try again when it finishes.

| Key | Start | Look for |
| --- | --- | --- |
| 1 or wait | Main Street at sunrise | Look past the festival pennants to the real twin stacks. At the first pair of houses, find the bicycle and the quilt. |
| 2 | Market Street | Walk east from the striped grocery awning. Turn around at the pharmacy to see the police station. Continue east for hardware and the pumps. |
| 3 | Industrial park | Look up at the steam lines. Compare the bay numbers with the openings beneath them. |
| 4 | Main Street at night | Press F to compare the flashlight with the pools of light under the posts. |
| 5 | Winter morning | Compare bare branches and snow on the pitched roofs with the summer street. |
| 6 | Five residents | You start with a hunting rifle. Use V to see the webbing under the stock. The residents can attack. |
| 7 | Workbench | Start at an open bench with a worn rifle, axe, spare parts and materials. Try making a kit and repairing the rifle. |

Each choice starts a fresh game. The first keeps the normal enemies. Routes 2–5 and 7 skip initial zombie spawns. Time and game rules still run. Use WASD to walk, the mouse to look and Esc for the menu. The launcher keeps settings, autosaves and logs for each route in its own ignored `.shots/first-light-ii/profile-<number>` folder. Use this launcher for private play. The ordinary play.bat and the family install keep their own settings and saves.

## Repair and craft

In a normal game, open Build with **B**. Building a door unlocks the workbench. It costs six planks and ten nails. Stand by the bench and press **E**. In the demo, the bench is already open. Closing that demo panel leaves you on the street. Restart option 7 to try again.

1. Under **Repair**, make a kit for three scrap metal and six nails. A powered Press still makes kits more efficiently with one metal plate and four nails. Both recipes make one kit.
2. Click **Repair (1 kit)** beneath a damaged piece. It restores full condition, even from zero. Your name, perks, magazine and fitted parts stay with the weapon. Remove a damaged part to service it separately. Repairs use kits in your pockets.
3. In the field, select a carried or equipped item in **Tab**. A kit in your pockets enables the same action. With no kit, the details show where to make one.
4. **Fit parts** works on your selected firearm. The **Craft** column offers a pipe, bat, knife, axe, machete, pistol, crossbow, hunting rifle, SKS and shotgun. Both rifles and the shotgun need Gunsmith. Newly made weapons go into your pockets in ordinary civilian quality at full condition. Firearms arrive unloaded. **Supplies** keeps the existing parts and ammo recipes.

Crafting takes from pockets first and then nearby crates. These costs and perk choices are provisional. A useful balance check is whether crafting a basic pistol is worth spending the metal you need for a Press.

## Residents and weapons

The five bodies have individual faces and remnants of their working clothes. Look for the apron, radio, glasses, messenger strap and clinic ID. Portraits follow the head within 12 metres. Work clothes follow the chest within 26 metres. Both use cached surfaces without physics. The animated skin and clothes keep their original rig, eye glow and named enemy tints.

The amber SKS takes visual cues from Emmitt’s photo. The hunting rifle has darker walnut, a raised cheek and a longer bolt handle. The wood grain runs from the curved grip onto a straighter buttstock. A narrower upper handguard leaves a dark line of barrel visible above the wood. One rounded guard surrounds the curved trigger. The tan sling has a patterned shoulder pad and dark buckles. It follows the held pose and lies flat on a dropped rifle. Both poses use a fixed curve without cloth simulation. The original sights, attachment points and weapon stats remain intact.

The pistol keeps the dark slide, grip texture and sights from the build before the workshop. The trigger and its guard now join the frame. The grip slopes back toward the player. The base and side texture follow its angle, and all six ridges on each side sit on the slide. The shotgun keeps its decorative shell carrier and the crossbow keeps its laminated limbs. The shell carrier does not report the ammo count.

The two Blender export commands are at the top of `tools/art/hunting_rifle.py`. Append `-- sks` to export the SKS. After exporting both, run `python tools/art/weather_models.py` with NumPy. It paints the five residents and four long weapons, folds the underside of the hard hat above the eyes and bakes the stock and soft end pad using `tools/art/rifle_stock.py`. It skips the pistol. Repeating the bake on the same inputs produces identical bytes. The Godot post-import hook enables the paint before texture overrides are applied. Both rifle stocks use the new grain coordinates and fade when aiming. The near details use the First Light II geometry helper, so apply the street commit first.

## Graphics notes

The mill once paid for a street festival. Its two chimneys repeat on faded flags along the road. Some houses have a TV aerial or a sunburst porch, others a missing shutter or a note left for June. Only the first pair has a fixed bicycle and quilt assignment. Other fronts use the lot name and wall key, so details reappear in the same place after a load.

Market Street still has five businesses in their original locations. The grocer lost part of its awning, the pharmacy has a projecting cross, the station has a radio mast, the hardware store a sawtooth roof and the fuel canopy a winged sign. The four warehouse lintels follow the seeded two-cell doorways. The truss spans the first pair of roofs, leaving the tower visible beyond.

The new art uses existing game materials and meshes generated at scene setup. There are no new colliders, loot targets, lights, gameplay flags or per-frame scenery scripts. Treat foliage and signs as decoration. Walls and the original trunks remain the cover. The original First Light sky, road, fog and day length are unchanged.

- **High** keeps fine details out to 46 m and gives the taller crowns shadows.
- **Medium** shortens that range to 24 m and drops the new leaf shadows.
- **Low** hides the small props, trellises, flower beds and paint wear. Rooflines, shop identities, dock numbers and the mill pennants remain.
- **Winter** removes upper leaves, flowers and garden growth. The dry grass remains, and the original tree models keep the game's seasonal tint. The extra branches inherit the model's fall and regrowth.

These ranges are draw settings. They do not measure frame time. Low still builds the meshes at startup so the player can switch presets without a scene reload.

## What was checked

The [two-rifle gallery](../.shots/first-light-ii/rifles/index.html) has 27 in-game views from this private checkout. In the [side-by-side view](../.shots/first-light-ii/rifles/pair.png), the SKS is above the hunting rifle. Open the [pistol profile](../.shots/first-light-ii/rifles/pistol-profile.png) to see how the heel now angles back. Press **B** in the gallery to switch between matched views.

The [rifle split run](../.shots/first-light-ii/rifles/check.log) passed 2,853 checks across 17 files. A held firing input spent one SKS round, a second press spent the next and switching rifles preserved both counts. The save test restored the fitted SKS alongside Old Pete’s rifle. Separate host and guest processes passed a local SKS reload session and a hunting rifle reconnect session. Play across two PCs and the final weapon balance remain untested.

The [bolt and hand run](../.shots/first-light-ii/bolt/check.log) passed 5,853 checks in 18 files. The range test samples the one-second cycle at 60 steps, including contact with the moving knob, the fixed support hand, the return to scope and changing weapons. The hand tests measure the posed glove vertices. The [capture](../.shots/first-light-ii/bolt/engine.log) recorded 96 frames and 30 stills at 1280 × 720. This animation is for first-person shots. The separate reload sequence and other players’ third-person models are unchanged.

### Earlier art checks in the original First Light II checkout

The focused test loads the real game scene. It checks the side of the street each facade faces, sign and lintel clearance, preset changes, the window vault gap, seasonal changes, and the loss and restoration of decorations when a wall is destroyed and rebuilt. Run `python tools/first_light_ii.py check` on this PC for the guarded headless check.

The [local gallery](../.shots/first-light-ii/index.html) lives in this checkout only. All 15 views came from Godot 4.7 Forward+ at 1600 × 900 on the RTX 5070 Ti. Time was paused for the photos. The starting view shows the HUD. The other views hide it for inspection. The camera tour uses a 30 FPS cap and the walking preview uses a 60 FPS cap. A new capture requires its own PC approval.

The separate [workshop gallery](../.shots/first-light-ii/workshop.html) includes the five residents in daylight and by flashlight, the four weapons, iron sights and scope, and the workbench at 1600 × 900 and 1280 × 720. Its 23 game frames predate the [first amber stock and padded sling](../.shots/first-light-ii/amber-425a36a/index.html). Use option 6 and press V for the current model in play.

The original workshop pass completed 3,824 headless checks across 20 files, with six layout warnings in the existing skills screen. The shotgun keeps its painted wear when an unpainted machined suppressor loads first. That material fix was tested headlessly after the last gallery capture.

For the first amber stock, the isolated held and dropped weapon test passed 75 checks and exited cleanly. All 268 checks in the workshop file passed, but Godot reported 33 resources still in use at shutdown. The workbench repair test alone reproduced that report without loading the model.

The [earlier walnut pass](../.shots/first-light-ii/walnut/index.html) has 19 in-game views. Its close view shows the old pistol’s offset grip base and small gaps around its trigger guard. The rifle’s original near-camera fade remains visible in aim. A recessed wood surface hides the interior under the sights. The morning and afternoon aiming views show the correction.

The walnut pass completed 1,343 checks in seven files, including glove contact and 12 sight-view samples. Both GPU sessions completed their screenshots, then each logged 352 leaked objects and 33 retained resources at shutdown in this private checkout.

The [previous rifle and sidearm gallery](../.shots/first-light-ii/heritage/index.html) includes 22 in-game views. Press **B** on any of the 19 matching views to compare it with the walnut pass. The three extra close-ups show the rifle’s trigger guard, the upper handguard and the underside of the pistol.

The single-rifle run passed [1,369 checks across seven files](../.shots/first-light-ii/heritage/check.log). The added checks sample the width of both guards, clearance below each trigger, the pistol’s frame connections and the height of the rifle’s upper wood. The first export clipped the right index finger. The final export passes the original glove checks. The single GPU session saved all 22 frames and then reported the same [shutdown issue](../.shots/first-light-ii/heritage/console.txt) as the walnut pass. The dithered edge of the stock is still visible when aiming.

`python tools/first_light_ii.py check-models` runs the targeted headless tests under the PC lock. `python tools/first_light_ii.py model-rehearsal` runs the camera script headlessly and checks the item transactions and panel bounds. Neither produces new screenshots.

The most useful next check is a walk from the starter crate to the foundry on the second PC, watching for sudden detail changes, foliage shimmer and enemies blending into the verge. These earlier art checks did not cover the full suite, paired co-op or sustained frame times.
