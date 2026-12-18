# Telhi

Multiplayer Roblox game. Humanity has been gone for thousands of years, and the Telhi (bug
civilisations) fight over the ruins. Full design: [docs/](docs/).

## Prototype: one Onslaught match
- Everyone is on the same side, defending the **food stash** in the middle of the ruins.
- **A siege of 10 waves** (`Config.War`). The attackers march from 3 camps (red) at the far edge: they start with 6000 bugs and send 90% of them each wave. Once a wave is whittled down to 22% (or after 5 minutes), they call it back: survivors march home, and the next wave comes resupplied (+2000 each wave) and more elite (each type's `rise` adds weight every wave). At most 800 attackers are on the field at once; the rest march in as they fall. Each camp's attackers march in blocks under their own general (gold flag, behind the line): kill a camp's general and that camp falls back; kill all three and the wave is called back.
- **Blocks and generals** (`Config.Field`, `src/server/Field.luau`, a cut-down port of Rafasconquest's land battles): troops fight in blocks of 20 (10 across, 2 ranks deep). An army's front line is one block per file; the rest queue behind their file, with the shooters in between. A front block that has lost half its bugs is relieved by a fresh block from its queue, and worn blocks merge. Front blocks march straight on while the enemy is ahead, turn toward it once it's beside or behind, and close to contact; bugs only leave their place in the ranks for enemies within 10 studs of it. The general stays behind the middle of its line and steps back while enemies are near. Nothing walks through anything: every bug and hero, either side, has a hitbox (a bug's is its Body size, a hero's its root box) and is pushed out of any other it walks into. Bugs are pushed on the server; your hero by your own client, AI heroes by the server; heroes bump each other through Roblox physics.
- **Defenders:** 2000 creeps in all. Every creep that takes the field comes out of that pool, and it refills at the start of each wave.
- **Objectives:** during a wave a POI (green diamond) lights up gold with a random objective that pays supplies: **hold** (stand a hero on it with no attacker there for 15s) or **food** (walk over the food cache to carry it, bring it to the stash; if the carrier falls, it drops where they fell).
- **Upgrades:** between waves, spend supplies (5 per wave held, plus objectives) on more creep reserves or fortifying the stash. Supplies are shared by the whole team.
- **Carnage** (`Config.Carnage`): Onslaught takes turns between the siege and Carnage (`Config.Onslaught.battles`). Two armies of 100,008 creeps each, the Telhi (by the stash) and the Swarm (at the far edge), each split into 3 armies of 3 wings, with each army's commander (a General) behind it, commanding it as a line of blocks. The wings march on each other until one side retreats: once what it has left drops to 60%, or the Telhi lose the stash, or after 25 minutes the side with less left goes. Kill an army's commander and that army routs: it stops sending troops and falls back. At most 1,200 of a side are on the field at once; the rest march in as they fall.
- Campaign battles still use the old waves from every direction (`Config.Waves`): fleas first, then Hungry Bugs (which go straight for the stash), then armored Flea Shielders, then War Snails.
- Armor works like BH2's: armor piercing cancels armor point for point, and every hit does at least 1 damage. Your hero's strike pierces armor; your creeps' bites don't.
- **Heroes:** an Onslaught match (city servers) always fields 12 heroes. Seats without a player get an AI hero with a random hero, which fights, retreats when hurt, and uses its ability when it pays off.
- **Creeps:** every 1.5 seconds an allied creep wave comes out of the stash: one creep per hero, up to what that hero commands (100 for now, `command` in Heroes.luau), plus max(2, ceil(heroes / 2)) for the stash's **General**. Each is a random flea unit (the `ally = true` ones in Config), flying a blue flag instead of the enemies' red.
- **The General** (gold flag) holds the stash and deploys its creeps once a second, in blocks of 20: it sends them to intercept enemy groups closing on the stash and to rescue heroes losing health fast or getting surrounded, and rings the stash with the rest.
- **Armory** (`src/shared/Armory.luau` lists the items): press **B** or click your Coin (top right) in battle, between waves or within 30 studs of the stash or an outpost (any part tagged `Outpost`). Up/down cycles Hero, Creep and Base; the tabs underneath pick the aisle. Coin pays 1 per second times the wave number, every 5 seconds. Everything bought lasts this match on this server: leave and rejoin and you keep it; a new match or another server starts you at 0. Hero items add to your hero's stats; Base items are bought for everyone.
- **Strategic View:** press **`** in battle for a top-down camera. Drag or click to select your creeps and your hero (Shift adds), right-click to move them there, WASD to pan, wheel to zoom, **`** to go back.
- **Shift lock:** while playing, the mouse is locked to the centre and your hero faces where the camera looks. Hold **Left Alt** for a free cursor.
- **Orders:** **R** (or the Rally button) sends your creeps to where you're pointing to hold that spot. **Q** (Follow) brings them back to you.
- **Strike:** click, **F**, gamepad R2, or the Strike button.
- If the stash is eaten, the match shows how many waves you held and starts over after 8 seconds. Hold all 10 and it's a victory, then it starts over.

All tuning lives in `src/shared/Config.luau`. The enemy stats there are placeholders until we pull BH2's real spawn tables.

## Run it
1. Install [Rojo](https://rojo.space) (the CLI and the Studio plugin).
2. `rojo serve` in this folder.
3. In Studio, open a new Baseplate, click Connect in the Rojo plugin, then Play.
   To test with more players, go to Test → Clients and Servers.
4. Stress test: in chat, `/stress 2000` adds 2,000 bugs (half allies around the stash, half enemies marching in from 200 studs) and shows a readout at the top: bugs, rigs, dots, fps, snapshot KB/s and the server tick cost. `/stress 0` removes every bug. Works in Studio, or for the game's creator live.

## Layout
- `src/server/Main.server.luau`: strikes, orders, creep spawning, the wave director, stash and reset
- `src/server/Bugs.luau`: bug AI (pick a target, chase, attack, march on the stash, follow or hold a rally point) at 10 Hz. Bugs are data on the server: no bug model is ever replicated, only packed snapshots (`src/shared/BugNet.luau`)
- `src/client/BugView.luau`: draws the bugs from those snapshots in render tiers: the 30 nearest the camera as full models, the rest as dots of their own color
- `src/server/Stress.luau` + `src/client/StressReadout.client.luau`: the stress test (Run it, step 4)
- `src/server/General.luau`: the stash's General and how it deploys its creeps
- `src/server/Field.luau`: the armies' generals (Carnage, siege camps): blocks, lines, relief
- `src/server/AiHeroes.luau`: AI heroes that fill Onslaught's empty seats
- `src/client/Strategic.client.luau`: Strategic View (camera, selection, move orders)
- `src/server/World.luau`: places the battle map and sets the lighting
- `src/server/Nav.luau`: where bugs can walk: clumps (parts over 4 studs tall) block; blocks path round them, bugs slide along them, loose waves follow a field to the stash
- Bugs on every surface ([docs/mobility-plan.md](docs/mobility-plan.md)): `src/shared/Surfaces.luau` (walls, roofs, wires made from the map), `src/shared/Climb.luau` (stepping over them), `src/server/Routes.luau` (routes over clumps), `src/server/Tactics.luau` (rooftop shooters, shields to alleys, pushing up wires), `src/client/HeroClimb.client.luau` (your hero on walls and wires)
- `src/shared/Models/`: every 3D model in the game (see below)
- `src/shared/Rules.luau`: the armor formula, wave size and enemy pick, with a self-check that runs on server start
- `src/client/Hero.client.luau`: input and HUD

## Models
Everything you see in 3D is a model file under `src/shared/Models/`; Rojo syncs it to `ReplicatedStorage.Shared.Models` and the code clones it by name.

| Folder | One file per | Rules the code relies on |
|---|---|---|
| `Heroes/` | hero id (`sira.rbxmx`) | a part named `Body` (`Head` optional, for the portrait camera); stands on y = 0 at the origin, faces -Z. The model *is* the player's character (the Roblox avatar never loads): `src/server/HeroBody.luau` welds it to an invisible root box that a Humanoid walks around, sized to `Body`'s width and depth, with feet 2 studs below the box. Animated by the same part names as bugs (below), knees and elbows included; the weapon arm swings on each strike and ability. Right now every hero is the flea at twice the size; `Banner` parts get the ally flag color |
| `Bugs/` | unit name in Config (`Flea.rbxmx`, `Sword Flea.rbxmx`) | a part named `Body` (it gets moved, flashes on hit and carries the health bar; it may lean in the model, like the Ant's, and keeps that lean as it turns); stands on y = 0 at the origin, faces -Z. Other parts are welded to Body at spawn, no welds needed. `Banner` parts are painted the team's flag color at spawn (`Config.Flags`), so allies and enemies share one model. Animated by name (`src/client/BugAnim.client.luau`): a limb is an upper stick (`Leg`, `Arm`, `WeaponArm`) that swings from the hip or shoulder plus an optional lower one (`Shin`, `Forearm`, `WeaponForearm`) that bends at the knee or elbow; legs and arms swing while walking, and the weapon arm and every `Weapon` part chop on each attack (a recoil for ranged units), the hit landing as the swing connects (`Config.AttackWindup`). `FlagArm`/`FlagForearm` stay still; a `Shield` part swings with the arm it sits beside, and a `Foot` part moves with the shin on its side. A limb grouped in its own Model (the Beetle's `RightFrontLeg`) is one limb, so a bug can have four legs; a leg Model with `Back` in its name steps with the other side's front leg. Every flea and hero has the two-stick limbs, and every flea unit is the basic Flea body holding its own weapons (sword; gun; sword and shield) |
| `Maps/Onslaught/` | battle map (`Ruins.rbxmx`); a city's own maps go in `Maps/Onslaught/<city id>/` (Glasshollow: `glasshollow/GlassView outskirts.rbxmx`) | each server plays a random one: a city server from its own folder when it has maps, everyone else (and cities without a folder) from the loose ones; `Config.ForceMap` pins one for testing. In Studio, a battle map you drop into Workspace (a model with `FoodStash` directly inside) is the one Play runs, moved so its `Ground` is centred on the origin with its top at y = 0; an arena likewise if it's named like one in `Maps/ProvingGrounds`. Live servers ignore Workspace maps. In world coordinates; a part named `FoodStash` directly inside, and one named `HeroSpawn`. Make them with the Clump Tool plugin (`plugins/ClumpTool`, build with `rojo build plugin.project.json --plugin ClumpTool.rbxmx`): Edit map, place clumps and `ClumpNode`s, Save map to file |
| `Clumps.rbxmx` | (one file) | a folder per clump type (`small`, `medium`, `large`, `huge`) of saved clump models; each `ClumpNode` in a map becomes a random one of its `Type` at match start (`World.luau`) |
| `Maps/ProvingGrounds/` | arena (`Arena.rbxmx`), each server picks one at random | built around the origin |
| `Maps/WorldMap` | the overworld, built around the origin | a `Pois` folder with one model per POI id from `WorldMap.luau` |

To change one: with `rojo serve` connected, copy the model from `ReplicatedStorage.Shared.Models` and paste it into Workspace (moving the original fights Rojo), edit it, then right-click → Save to File as `.rbxmx` over the same file, and delete the Workspace copy. Rojo syncs it back in, and the game checks on start that every hero, bug and POI has its model.

## Not built yet
World map with one server per city, hero select and the 39 heroes, game passes, the other modes, and the middle render tiers (simple rigs, flipbooks, regiment blobs).
