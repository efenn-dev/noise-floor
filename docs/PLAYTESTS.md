# Playtests

Newest first. Every session reads the top entry before doing anything else (see `docs/DIRECTION.md`).
Add an entry after playing at least 30 minutes on `main` via `play.bat`. Short answers are fine; "I don't know" is fine.

## Template

```
## YYYY-MM-DD — who, minutes played, commit (git log -1 --format=%h on main)
- First five minutes: what did you do, and did you know what to do?
- Fun: the moment you'd tell someone about.
- Confusing: what you couldn't work out, or expected to work and didn't.
- Death: what killed you, and did it feel fair?
- Wanted: the thing you tried to do and couldn't.
- Fix first: the one change you most want next.
- Session log: paste user://sessions/<date>.txt here if the game wrote one.
```

## 2026-12-31 (after 1 AM) — Emmitt and the kid joining each other's games, build 6966ea6
- Broken: "we couldn't bind the pistol to 3 or 2." Dragging a weapon onto a number key was refused, and a soda had taken key 3 from the pistol. Fixed 2026-12-31.
- Wanted: "He was complaining that he couldn't move his arms or something after joining my game." A joiner could only walk: swinging, looting and building there came with Phase C, 2026-12-31.
- Works: both ways of joining got through (the kid into Emmitt's game at 1:09, Emmitt into the kid's at 1:12).

## 2026-12-31 — Emmitt watching the kid play (day 4 of the kid's own game), build c8fe3dc
- Broken: "Some of the trees he chopped down came back floating several feet above the ground." Street saplings were shrunk about their middle. Fixed 2026-12-31.
- Confusing: "he is going to run out of materials before he builds his factory. There isn't a great way to keep feeding the factory raw materials. We might need to do a rust system where there are nodes to mine or Satisfactory style of finding deposits to setup an autominer."
- From the kid's save: the deposits and auto-miners are already in the game, and both miners were unlocked, but none was built. The Hub was gone (not logged as destroyed, so probably taken down), and the goal asked for another one instead of the Salvager. A heap sat about 20 m from the base. A Salvager cost 12 plates and 10 nails, which take a smelter and a press; in stock were 26 scrap, 8 planks, 5 plates and no nails. No forage pile had been touched and no wreck stripped.
- And too slow: the town heap gave a Salvager 3.8 scrap a minute, half of what E gives by hand, against the 30 a minute a Smelter eats.
- First step 2026-12-31: miners cost planks and scrap only, and dig faster. Still open: a player who can't read has nothing to tell them what a deposit is, and only two poor ones are near the start.

## 2026-10-18 — log review: Emmitt's 14 session logs (10-13 to 10-16) and the kid's 10-15 log
- The kid's newer logs never reached the family drive: his PC never finished the update that installs the log-sending launcher. They're still on his PC (`%APPDATA%/Godot/app_userdata/Noise Floor/sessions`).
- Emmitt's 60-minute sitting on 43be875: 0 deaths, 64 kills, heat at its cap by day 3, 11 waves. Built 50 pieces but 1 belt; turrets fired 74 times, loaded by hand only. The Hub was built 4 times (so it came down 3 times). 4 doors destroyed while away, the first 5 real minutes in. 10 perk points earned, 0 spent; mufflers 0.
- Across every session, both players: perk points 7, 7, 11, 10 and the kid's 14, all unspent; mufflers 0; the kid built nothing. The dawn perk pick needed no zombie within 25 m, once a day: in a busy town it never came.
- The log couldn't say the difficulty, whether the goals were ever seen, whether a perk pick was offered, or how long the build menu was open.
- Fixed in P12: perk picks at any quiet moment (12 m, snoozed by Later), hold right-click to take a piece down, and those lines in the log. Still to do from the review: say what the zombies hear and the fix (mufflers), doors, a payoff for the first factory, spoken lines for the kid.

## 2026-10-16 (late night) — Emmitt 30+ minutes and his son longer, verbal (relayed in the session), build 8069e47 (P9)
- Fun: "I actually had a lot more fun than I expected on the first night. It felt a bit challenging but very manageable for a newbie."
- Confusing: the kid "got a bit frustrated with building for a few reasons but mostly because he can't read very well. it may help to have thumbnails and a sidebar nav with icons for categories so he can see the machines better and the items required to craft it." Fixed in P10 (the picture build menu).
- Confusing: "The problem was resources and lack of guidance in building. I feel like players should be limited on what they can build early so they can get eased into what they can build and how the items work." Fixed in P10 (pieces you learn by building).
- Wanted: "We need a way to chop down trees for lumber and a way to get metal scrap." Next (P11).

## 2026-10-16 (night) — Emmitt, screenshots, build 43be875
- Hands: "much better but the left hand should be palm up and the arm is floating. the axe has a finger that looks off, maybe rethink the grip with 2 hands. pistol looks a bit weird but acceptable for now."
- Scope: "I found a scope but it doesn't zoom in much and has no reticle".
- Fixed in V39.

## 2026-10-16 (late) — Emmitt watching his son's stream (screenshots), son's PC
- Broken: "those hands and arms look cursed. theres a white pole going through them and the fingers still look like before" (fists and the police pump shotgun).
- Cause: his copy ran the new arm models with the OLD hands.gd. The old code always adds a sleeve tube (white, since the new model has no "Arm Sleeve" for it to borrow) and the old loose fist. An update closed halfway: robocopy copies `assets\` before `src\`, and the old Expand-Archive takes 25 s on this PC, longer on his. His logs never arrived either, because the new update.ps1 is only installed at the very end of an update. Fixed in P7 (the updater swaps whole folders).

## 2026-10-16 (night) — Emmitt, verbal (relayed in the session), build dc78b2d (V37 arms)
- Arms: "those models don't really look like the ones we purchased but its much better than before".
- Fix first: "the axe, it looks more like a sledgehammer". Fixed in V38.

## 2026-10-16 (evening) — Emmitt's son with Emmitt, verbal (relayed in the session), build 6bda979 (P5)
- Confusing: "we removed a door and added our own and it disappeared when using it. Then we couldnt add a new door." He got frustrated. The logs were on his PC, which never sent them anywhere.
- Reproduced in the game scene: taking a piece down (right-click in build mode) said nothing, so a door clicked on in build mode just vanished. Then, looking at the empty doorway, the door ghost went past it onto a wall inside the house ("Already built"). Building on the lawn just outside was the only way in. Fixed in P6. The launcher now copies his session logs to R:/Reserve/Noise Floor/logs/.

## 2026-10-16 — Emmitt, verbal (relayed in the session), build 6c486b6 (F6 part 2)
- Confusing: "one of the reasons I didn't like building in the game was because the conveyor belts were hard to tell if they snapped into a machine like in satisfactory. I just built a machine with conveyor belts around all sides and still didn't know how it worked." Machines take input only at the back and give output at the front, and nothing showed which side was which or whether a belt connected. Fixed in P4: IN/OUT arrows on every machine and its ghost, belts that snap, a green tick or red X at every belt end, look-at lines that say what feeds what. Then (after seeing it): "can we make the graphics a bit better where the belt actually connects to the machines so items don't look like they float over the belts?" (P4: chutes and port frames) and "how should we make users gather materials for things like the smelter?" (P5: gather by hand at resource nodes, and the build line says what's missing and where it comes from).

## 2026-10-13 (late) — Emmitt, about 20 minutes, build 2761b62 (everything through #51)
- Broken: walking over dead bodies pushes them around ("make them much more grounded"). Fixed in S5.
- Broken: got into the car and couldn't drive. The log showed the pickup going NaN every tick. Fixed in S5 (grounded bodies, fresh wheels, Jolt Physics).
- Asked: "Is there any physics engine we could use?" Jolt Physics (built into Godot 4.7), adopted in S5.
- Asked: "lets work on making things destructible like windows". That's W2.

## 2026-10-13 (night) — Emmitt, about 1 minute (session log 2026-10-13_1929), build 1c6ffcd (V1 lighting + V3 game feel)
- Liked: "looks good" (the Sprint 4 lighting and feel).
- Broken: "when I got into the car the game bugged out". The log shows a NaN car and 28,000 warnings in a minute. Contained in the car NaN fix (see DEVLOG).

## 2026-10-13 — Emmitt, length not recorded (verbal with a screenshot, relayed by the lead), build 23f1433 (everything through PR #41)
- First five minutes: not recorded. "The game is pretty cool now."
- Fun: not recorded.
- Confusing: **driving does not work.** The screenshot shows him standing beside the red sedan with a car key in his pockets, the car at gas 1.0 and the driving-keys message ("W/S gas and brake · A/D steer ...") stacked eight times down the screen: eight presses of E, each one in and straight back out. Cause found in the code: the Interactor got him in, then the same E press reached main.gd, where E while driving means get out. **Doors:** once a door is open you can't close it (the open door was on no collision layer, so the look ray never found it again) and you walk straight through the open panel.
- Death: not recorded.
- Wanted: **a hotbar for items like Satisfactory, and a build menu**, where anything from the build menu or any usable item can be put on a hotbar key.
- Fix first: driving, then doors, then the hotbar and build menu (all three in S3, the first Sprint 3 pull request).
- Session log: not supplied.
- **Second message, same evening (after S3 was up):** "give the hotbar pictures and work on better textures for the gun and zombies. Zombies look great but I want them to be lootable like in Zomboid and we will eventually add clothes so each one can be unique. There is a lot of work to do and I don't want to get crazy on you. I'd like jumpscare sounds when a zombie surprises you around a corner or a large mob gets aggroed like in Zomboid. I was also not able to figure out the building and machines." → S4: pictures, lootable corpses, the two stings, and a first-factory walkthrough in the hints, the build menu and F1. Textures and clothes: an art pass with Codex, next.

## 2026-10-12 — Emmitt, length not recorded (verbal, relayed by the lead), build 15f2c95 (M10c: play.bat had not picked up PRs #16–#18)
- First five minutes: looked for a way into the houses; there is none. The houses are closed boxes.
- Fun: not recorded.
- Confusing: cars. Pressed E on cars and could not drive them (most need a key from the trunk or a house, and one is a wreck; nothing on screen said so).
- Death: not recorded.
- Wanted: to go inside buildings; to drive a car.
- Fix first: doors and interiors (Sprint 2, W1). Car prompts that explain keys, and a visible build version (P1).
- Session log: none (the build predates P0).
