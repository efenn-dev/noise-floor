# The look overhaul (proposed 2026-12-30, not started)

Emmitt, watching the game on a stream: "I think the whole game needs an overhaul like what we did with the bad batch game."

What that was: the rooms went from flat-coloured boxes to a real place (visible beams and trim, worn materials, warm lamps, clutter with a purpose), the menus stopped looking home-made, and the rules stayed as they were. He judged before-and-after pictures first, then played a test copy, and only then did it go live. Same here.

## What the pictures of today show

| Where | What's wrong | What the trade calls it |
|---|---|---|
| Open country, the park | One flat colour of grass to the horizon, a grey sky, big plain boxes | no ground cover, no landmarks, no depth cues |
| The street | Houses are boxes with flat lids and windows painted on the wall; every house the same height | weak silhouettes, no trim |
| Indoors | Black corners, bare brick, a fridge standing alone | no light sources, no set dressing |
| On screen | "Health 100 Food 100 Water 100" and a line of key names, as words, for a player who can't read yet | a debug HUD |
| In the hands | Fixed one at a time as someone spots them | no animation pass |

## Order

Each step is one branch, and is shown as before-and-after pictures from the same spots before it's merged.

1. **One street, finished.** Sloped roofs, porches, window frames, chimneys; grass, weeds, hedges and trees that move; evening light, a real sky, haze with depth. One house furnished and lit inside. This is the sample that sets the style: if it isn't clearly better, nothing else starts.
2. **The screen.** Pictures and bars in place of words, one font, one set of colours, the key line only for beginners; then title, pause, inventory and build menu.
3. **The rest of the world** in that style: town, downtown, industrial park, farms and highway, each with something to steer by.
4. **Hands and bodies.** Every weapon held, swung, reloaded and blocked, checked from pictures in one go; zombies and survivors carry what they hold.
5. **Machines and base pieces,** with moving parts, lamps and smoke, so that you can see what's loud.

## Holds for every step

- The rules (`src/sim`) don't change, saves keep loading, and the tests stay green.
- It must run on the slower of the two PCs: measure frame time before and after on both, on the medium preset. Grass and trees are drawn in batches (MultiMesh) with a distance limit.
- Free or self-made assets only, as decided on 2026-10-13.
- Shown first, played second, sent to the family copy last.

Phase C of co-op (the joiner can loot, build and fight) touches other files (`src/world/net_*`, the actions) and can go before or beside step 1.
