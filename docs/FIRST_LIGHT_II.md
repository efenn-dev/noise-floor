# First Light II

## Take a walk

Double-click **Play First Light II.bat** in this private checkout. Keep the small console open until you quit the game. If another game or test owns the PC, try again when it finishes.

| Key | Start | Look for |
| --- | --- | --- |
| 1 or wait | Main Street at sunrise | Look past the festival pennants to the real twin stacks. At the first pair of houses, find the bicycle and the quilt. |
| 2 | Market Street | Walk east from the striped grocery awning. Turn around at the pharmacy to see the police station. Continue east for hardware and the pumps. |
| 3 | Industrial park | Look up at the steam lines. Compare the bay numbers with the openings beneath them. |
| 4 | Main Street at night | Press F to compare the flashlight with the pools of light under the posts. |
| 5 | Winter morning | Compare bare branches and snow on the pitched roofs with the summer street. |

Each choice starts a fresh game. The first keeps the normal enemies. The other four skip initial zombie spawns. Time and game rules still run. Use WASD to walk, the mouse to look and Esc for the menu. The launcher keeps settings, autosaves and logs for each route in its own ignored `.shots/first-light-ii/profile-<number>` folder. Use this launcher for private play. The ordinary play.bat and the family install keep their own settings and saves.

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

The focused test loads the real game scene. It checks the side of the street each facade faces, sign and lintel clearance, preset changes, the window vault gap, seasonal changes, and the loss and restoration of decorations when a wall is destroyed and rebuilt. Run `python tools/first_light_ii.py check` on this PC for the guarded headless check.

The [local gallery](../.shots/first-light-ii/index.html) lives in this checkout only. All 15 views came from Godot 4.7 Forward+ at 1600 × 900 on the RTX 5070 Ti. Time was paused for the photos. The starting view shows the HUD. The other views hide it for inspection. The camera tour uses a 30 FPS cap and the walking preview uses a 60 FPS cap. A new capture requires its own PC approval.

The most useful next check is a walk from the starter crate to the foundry on the second PC, watching for sudden detail changes, foliage shimmer and enemies blending into the verge. The full suite, paired co-op and sustained frame times are outside this art check.
