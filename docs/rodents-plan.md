# The rodents

From Rafa's sketches, 2026-12-25: the start of the rodents faction. "Similar to the bees, make their surface fluffy." The first two mouse sketches are two styles, the third came later the same day.
All five approved (Rafa, 2026-12-25: "use all these"; a sixth, the Bunny, was cut 2026-12-27: "he doesn't make the cut"), side by side in [lineup.png](img/rodents/lineup.png). They walk, run, swing and shoot in [moves.mp4](img/rodents/moves.mp4), awaiting approval; nothing uploaded, not in the game.

| Model | Sketch | Folder | Height to the top of the head | Triangles in the game |
|---|---|---|---|---|
| Mouse Guard | [guard](img/rodents/mouse-guard.png) | `assets/models/mouse-guard/` | 3.3 studs | 15,323 |
| Mouse Ranger | [ranger](img/rodents/mouse-ranger.png) | `assets/models/mouse-ranger/` | 3.2 studs, 3.8 with ears | 18,566 |
| Mouse Scout | [three heads](img/rodents/mouse-scout.png) | `assets/models/mouse-scout/` | 3.1 studs, 3.5 with ears | 19,628 |
| Rat Courier | two film stills Rafa sent, for build and pose only | `assets/models/rat-courier/` | 3.6 studs | 18,222 |
| Rat Bruiser | the same | `assets/models/rat-bruiser/` | 4.4 studs | 19,568 |

- Each folder: `sheet.png` (four views), `bare.png` (without what they hold), the `.blend`, `meshes/` (weapons in `meshes/gear/`), and `walk.mp4`, `run.mp4`, `swing.mp4`, `shoot.mp4`.
- Built by `tools/build-rodents.py -- guard|ranger|scout|courier|bruiser`. It uses `beeparts.py` and `bugparts.py`: after changing those, rebuild these too.
- **The fur is their own**, but for the Guard's (`coat()` in the script; Rafa, 2026-12-25: the bees' tufts, tried first, were too pronounced for these). Short, wide locks lie along the skin and overlap,
  their points 0.035 studs off it (`LOW`). They are lit nearly as the smooth skin under them is (`soft` in `bugparts.py`), so they melt together. Longer tufts only where the sketches have them:
  the Ranger's cheeks. Arms and legs share one furry mesh, `Limb`.
- **The eyes are the Bee's**, but for the Guard's (`eyes()` in `beeparts.py`; Rafa, 2026-12-25), instead of the sketched ones: eyeball, pupil and half-closed lid, the lid a shade darker than the fur.
- The game's model wears its clothes, but has empty, closed paws and its arms at its sides (`finish()` in the script), so `Gear.luau` can put any weapon in its right paw. The sheets keep the sketched poses and weapons.
- **How they move** (Rafa asked for a walk, a run, a swing and a shot; not yet approved nor seen in Studio): `Walk.gaits.mouse` (Guard and Ranger), and `scout`, `courier`, `bruiser`: the same steps at each one's own stride,
  measured so planted feet stay put. The Courier runs bent low, the Bruiser waddles. The swing and the shot are the ones every unit has (`Gear.holds` swing and shoot), filmed with the Sword and the Rifle by `tools/walkrig.py`.
- "Guard", "Ranger" and "Scout" are working names.
- **The Guard is the exception** (Rafa, 2026-12-25: "this design wins"): the first version, in the bees' tufts (`tufts()`, and their uploaded leg fur), with dot eyes, a dot nose and the sketch's smile.
  The soft fur, the bees' eyes and a pink nose over a Y mouth were all tried on him and lost. Dots have no lids, so he won't blink.
- The rats' muzzles (Rafa, 2026-12-25, after gray sculpts Rafa sent): one color with the head, small, and stacked on one middle line: wedge nose, split, two lip pads, a W mouth carved in, teeth
  behind the lip, little chin. No black mouth line and no pale muzzle patch: those were what was wrong with the first try. The Ranger and Scout still have black lines. Close-ups: `docs/img/rodents/rat-heads.png`.
- The rats (Rafa, 2026-12-25, "mouse 5 and 6") are our own characters, on purpose: the stills were of a film's rats, and a lookalike could get the game taken down. Taken from them: a slim
  pear and a huge heavy build, blunt snouts, open hands, the pointing and the arms-spread poses. Colors, faces, gear, names and jobs are ours. Keep it so when changing them.
  Their hands are open in the sheets only.
- The Scout has the Ant's proportions but for his legs (Rafa, 2026-12-25): head 1.2 wide by 1 tall, a slim torso, thin arms from high shoulders. His legs were the Ant's too, then Rafa had what shows of them halved, so he stands half a stud shorter.
- The Scout's head is sculpted (Rafa, 2026-12-25: "more depth, especially the mouth and nose", from [a photo of a miniature](img/rodents/mouse-scout-mini.png)): bridge, slim cheeks (puffed ones were tried; Rafa had them slimmed), a two-padded muzzle, a nose with nostrils, a closed mouth with the buck tooth over the lip (an open one was tried; Rafa had it closed), cupped ears.
  The eyes sit on the head: a first try with sockets and a brow ridge made him look like an old man (Rafa).
  Every rodent's eyelids tip back 0.45 radians (`ARCH`; first the Scout's, then all of them, so they don't look tired: Rafa), so their edge arches up from the front instead of running straight across (Rafa drew the line). Before they blink in the game, `BLINK.roll` in
  src/client/BugFace.luau must roll their lids that much further, or they stop short of shut. His mouth is a texture on the muzzle, not a part (Rafa):
  meshes/HeadPale.png, clear but for the mouth (a black lip line filling the crease between the lips, as Rafa painted it), so the part's own Color shows. It wraps round the muzzle, so the line carries on along the side: laid on flat from the front it looked like a mustache (Rafa). Upload it beside HeadPale.obj and put its ID in `painted["HeadPale"]` in tools/build-rodents.py.
  With no part named `Mouth`, BugFace draws him no moving mouth. His whiskers are one pale mesh, `Whiskers`, as in the picture. The face is smooth; the fur starts behind it.
  The pale muzzle is the same shape a hair proud of the head, so its edge is clean. Beside the photo: [head.png](../assets/models/mouse-scout/head.png).
- The Scout (Rafa, 2026-12-25: "a third edition of the mouse", from a picture of its head at three angles) is one head checked against all three, in the colors and clothes of the one in front.
  My choices: the hood is down, though two of the three wear it up; both paws are on the spyglass, where the picture has one on a tree; everything below the chest, which grass hides.

My guesses, as the sketches are black and white and each shows one side: all colors, all sizes, the backs, the Ranger's legs and feet (his sketch stops at the hem),
the pink noses.

## Before they go in the game

1. Rafa's word on the four moves.
2. Upload the 66 meshes and 3 pictures in `assets/models/big-bugs-upload/rodents/` (each mesh once), fill `MESH_IDS`, `Limb` in `SHARED`, and the picture's ID in `painted` in tools/build-rodents.py.
   The soft light is in the files' normals: check in Studio that the import keeps them, or the fur will look sharper than in the sheets.
3. Copy each `<Name>.rbxmx` to `src/shared/Models/Bugs/`, and roll their eyelids further in `BLINK.roll` (above).
4. Entries in `Units.luau`. Since 2026-12-27 the Republic fights in battles (`Sides.luau`) with the Axe Mouse, the three rabbits, and since 2026-12-28 the Rabbit Gunner in place of the Rat Trooper (who is still hired and summoned).
5. Rafa's word on the sketched weapons (the Guard's ladybug axe, the Ranger's big sword): not in `Gear.luau` yet.
6. For far-view frames, `mesh_files()` in tools/walkrig.py must be told the rodents' folders: it takes a build script's name for its folder.

## The Mouse Axeman, by a new method

From [a picture Rafa sent](img/rodents/mouse-axeman.png), 2026-12-26: "make a new character model based on this", then "Develop a new method to build this character." So he isn't built like the five above. In the game he is the **Axe Rat** (Rafa, 2026-12-26), a unit of his own beside the Axe Mouse below; the files still say Axeman.

- `tools/sculpt-mouse-axeman.py -- look|game` (usage at its top) shares no code with `build-rodents.py`. First a smooth, detailed sculpt with real materials: soft forms run together by voxel remesh, armor plates bent off the body's own surface.
  Then a light copy of it, with the sculpt's detail baked into color, normal, roughness and metalness maps.
- In `assets/models/mouse-axeman/`: `hero.png` and `sheet.png` (the sculpt), `game.png` and `game-sheet.png` (the light mesh), `Mouse Axeman.glb` and `.blend`, the maps.
- The light mesh is three: Body 12,509 triangles, Axe 1,478, Shield 1,894: 15,881 in all, no more than the Bumblebee's 15,968 (Rafa, 2026-12-26; it was 23,171), and the script stops if it is. 3.3 studs to the top of the head, as the Mouse Guard.
- **Fit, not fat** (Rafa, 2026-12-26: "His round head is a stylistic choice, not a sign of obesity"; "at a minimum level, the shoulders should be wider than the hips"). The first try had a barrel of a body. Now 1.74 across the armored chest, 1.42 at the hips with plates and cloak (in the script's units); the script stops if the hips come within a tenth of the shoulders.
- **The shawl** (Rafa, 2026-12-26: it "shouldn't end abruptly at the chest. It should be a thing laid on top of the armor at the shoulders"): one cloth all the way round, draped by `shawl()` over the armor, upper arms and cloak, so it can't sink into them.
- **Two versions** (Rafa, 2026-12-26): mouth open, and `assets/models/mouse-axeman-closed/` with it closed in a smirk (add `closed` to the command), 15,798 triangles. That one is also **fat**: Rafa asked for the first try's barrel of a body back on him (`FAT` in the script; the shoulder rule is for the fit one). Closed, his chin sits a tenth of a unit higher (`JAW`; Rafa noticed it was as low as when open); the Axe and Shield are the same, so upload them once.
- Light grey skin and a green background in the pictures, not the picture's yellow and dark grey (Rafa, 2026-12-26). The fronts of his ears, his hands and tail are still pink; the backs of his ears are grey and furry, and the ears are thin (`behind()`; Rafa, the same day). His pupils are solid black, with no brown round them (Rafa, the same day).
- **Fur** (Rafa, 2026-12-26: "now add fur"): about 10,000 short soft locks on the sculpt, combed back from his nose and thinning out toward his face (`grow()`). They are only in the light mesh's maps, so cost no triangles; about 125 real tufts of 9 triangles (`tufts()`: cheeks, crown, nape, elbows) break his outline. Locks must face out, or they bake black. Bare: the fronts of his ears, hands, tail, nose, eyelids.
- **Hands** (Rafa, 2026-12-26: "smaller", "actual bent fingers", "3 fingers and a thumb"): three fingers of three straight bones with a knuckle at each bend, and a thumb, made one by one (`fist()`), narrower than his bracers. Close up: `hands.png`.
- My guesses, as the picture shows one side: the back, the cloak's length, the left hand's grip, the tail's path.
- **In the game: Axe Rat.** `sculpt-mouse-axeman.py -- parts [closed]` cuts him into 17 meshes where he bends (15,800 triangles fat, 15,885 fit), and `axe-rat.py -- face fat`, once after it, takes his eyes and brows off his head and adds eyelids: 25 (15,960), the axe laid back over his shoulder so a chop clears his head. `tools/axe-rat.py -- upload|model|film [fat]` does the rest; `parts/moves.mp4` in each of his folders is his walk, run and chop as the game poses them.
  - He is the fat, closed-mouthed one: my reading of Rafa's words. For the fit one, run `parts`, then `upload model` without `fat`, and put the Shield row it prints in `Gear.luau`. A unit has one model.
  - **Until he is uploaded he is plain eggs.** Upload the 25 meshes and 12 pictures in `assets/models/big-bugs-upload/axe-rat/`, write `ids.txt` there (a line each: `Axe_Rat_Weapon = rbxassetid://123`), then `axe-rat.py -- model fat`.
  - Unit "Axe Rat" in `Units.luau`, with `Great Axe` and `Quartered Shield` (holds `lug` and `targe`, strike `cleave`). Stats are placeholders; no army fields him, so he's in the Proving Grounds. He walks with `Walk.gaits.mouse`.
  - Not done: far-view frames (a dot from afar), a cloak and tail that swing, Studio.

## The Mouse Warrior, cut from a one-piece model

From Rafa's `mouse warrior 3d model.stl`, 2026-12-26: first brought down from 117,306 triangles to the Bumblebee's count, then "cut it into parts so it can walk and swing". Awaiting approval; nothing uploaded, not in the game.

- `tools/cut-mouse-warrior.py -- "<the .stl>"` cuts it along its own creases into 47 closed parts, 15,968 triangles, each one's origin at its joint. `tools/film-mouse-warrior.py` makes the pictures and films.
- In `assets/models/mouse-warrior/`: `Mouse Warrior.blend` and `.glb` (the parts hung from each other), `meshes/`, `sheet.png`, `parts.png`, `walk.mp4`, `swing.mp4`, `mouth.mp4` and a keyed `.blend` of each. `mouse-warrior.stl` and `.obj` are the one-piece version.
- **The mouth** (Rafa, 2026-12-26: "close the mouth, and do so in a way that looks as good as the rest"): it rests shut, and `LowerJaw` drops 0.42 radians about its joint to open. The sculpt's was open and all one with the muzzle, and swung shut its corners would come out through the snout,
  so the chin is new, as wide as the muzzle's sides where they meet. `UpperJaw` is the sculpt's own muzzle and lip pads. `Teeth` are two, where the sculpt had one pointed one; `Nose`, `Tongue` and `Mouth` (its dark inside) are extra parts, for their colors.
- **The tail** is `Tail1` to `Tail7`, each hung from the one before: two under the cloak, five in sight. Neighbors share their edge, and go on as balls inside it, so no joint shows or opens.
- **The rig** (Rafa, 2026-12-26): `tools/rig-mouse-warrior.py` puts him on one skeleton, each part whole on one bone, in three versions: Armed; Unarmed, the same stance without axe and shield; Relaxed, hands at his sides. Each has `Idle` (8 seconds: breathing, darting eyes, the head after them, ear flicks), `Walk` and `Run`, in place, 24 frames a second.
  In `assets/models/mouse-warrior/rigged/`: a `.blend` and `.glb` of each, `versions.png`, and `idle.mp4`, `walk.mp4`, `run.mp4` with all three side by side. Awaiting approval.
  - Second version, in `rigged-2/` (Rafa, 2026-12-26): each ear is a pink front and a back in his fur's yellow (`RightEarBack`, `LeftEarBack`), parted along the rim, on the same bone and in the same triangles. The script now makes this one; `rigged/` keeps the first.
  - Moves only turn parts and shift the hips and chest, as the game's joints can. Feet are placed on the ground and the legs follow, so none slides.
  - Changed from the cut model: the tail comes out through the slit in the cloak, not his left sleeve, which moves; the legs are cut back where they came through the armor's skirt in a step; his fists are filled where the handles were.
  - The axe swing is still only on the unrigged parts (`film-mouse-warrior.py`). The talking mouth is to be redone (Rafa: "looks terrible"); the jaw has a bone, and stays shut.
- Parts Rafa listed, and a Cloak. As sculpted: three fingers and a thumb on the right hand, four fingers on the left.
- Changed from the sculpt: the axe's handle is one straight rod (it was two, out of line behind his neck), and the tail, which grew out of his left sleeve, runs on to his hips.
- Flat colors after [the Axeman's picture](img/rodents/mouse-axeman.png), one a part: my choice.
- Still in the .stl's units (134.7 tall with the axe). For the game: scale, the game's part names (`Body`, `Leg`, `WeaponArm`...) and `Joint`s, upload, and how `Gear.luau` holds his axe and shield.

### In the game: Axe Mouse

Rafa's name for him, 2026-12-26 ("let's get him in game", "call him 'Axe Mouse'"). `tools/build-axe-mouse.py -- build` makes the game's model from `rigged-2/`'s Armed version; `-- film <folder> stand|walk|run|swing` shows it as the game poses it.

- Files: `Axe Mouse.rbxmx` and `Axe Mouse Gear.rbxmx` (axe and shield) in `src/shared/Models/Bugs/`; pictures and films in `assets/models/axe-mouse/`. 37 parts and 15,918 triangles with the gear, under the Bumblebee's 15,968; 3.3 studs to the top of his head.
- **His 34 meshes are uploaded and in** (2026-12-27). To change one, upload it from `assets/models/big-bugs-upload/axe-mouse/`, put the IDs in `big-bugs-upload/ids.txt` (a line each: `BB_axemouse_Body = rbxassetid://123`), build again. He and the three rabbits below go first (Rafa, 2026-12-27).
- Unit "Axe Mouse" in `Units.luau`, with `Axe` and `Round Shield` from `Gear.luau`. Stats are placeholders. No army fields him; he stands in the Proving Grounds, which line up every unit.
- His walk and run are `Walk.gaits.axeMouse`, read off the rig's. New in BugAnim: a tail in links (`Tail`, `Tail2`...) that swings in a wave; a shin's `Tip`; and a hold's `ready`, for a weapon carried one way and swung another: he brings the axe from his shoulders over his head, then chops.
- His cloak is in a group called `LeftWing`, so it swings back by the same code as the Bee's wings.
- He blinks with lids of his own, his skin's yellow (Rafa: "hidden until the blink animation starts, like actual eyelids"): an upper and a lower one per eye, unseen inside his head, that roll over the eye and meet (`Roll` in the model; BugFace). `-- film <folder> blink` shows it: `blink.png`. His pupils stood out of his eyes, in the lids' way, so they lie closer to them now.
- Not done: far-view frames (he's a dot from afar), the talking mouth (Rafa set it aside), Studio.

## The three rabbit warriors, cut from one-piece models

From Rafa's three `.stl` files, 2026-12-27 ("do the same thing we did to the Axe Mouse to these 3"). Cut, rigged, uploaded and in the game the same day. Awaiting approval; not seen in Studio.

| Unit | From | Weapons |
|---|---|---|
| Rabbit Berserker | `rabbit warrior 3d model.stl` | an axe in each hand |
| Rabbit Swordsman | `warrior rabbit 3d model (1).stl` | sword and round shield |
| Rabbit Mauler | `warrior rabbit 3d model.stl` | spiked mace held across the body |

- **My guesses, for Rafa to change:** the names, all the colors (the `.stl` files have none; `RABBITS` in `tools/cut-rabbits.py`) and the stats (placeholders). No army fields them: they're in the Proving Grounds.
- `tools/cut-rabbits.py -- "<the .stl>" berserker|swordsman|mauler` cuts one into 46 to 49 jointed parts. It shares `tools/cutparts.py` with the mouse's script. In `assets/models/rabbit-<name>/`: `.blend`, `.glb`, `meshes/`, `sheet.png`.
- `tools/rig-mouse-warrior.py` rigs them too (their name as a last argument), into `rigged/`: Armed, Unarmed and Relaxed, each with idle, walk and run, and a film of each.
- `tools/build-rabbits.py -- <name> build` makes the game's model with the Axe Mouse's code; `-- <name> <folder> stand|walk|run|swing|blink` shows it as the game poses it, in `game/`. 15,822 triangles each with the gear, under the Bumblebee's 15,968; 3.3 studs to the top of the head, ears not counted.
- **Uploaded**, all 112 meshes: `assets/models/big-bugs-upload/rabbit-berserker/` (37 meshes), `rabbit-swordsman/` (38), `rabbit-mauler/` (37). Their IDs are in the same `ids.txt`.
- Added where the sculpts had nothing, behind an arm or in a fist: the chests of the Swordsman and Mauler, some elbows and a wrist, and the middle of the mace's handle.
- The Mauler lets go with his left hand to swing: his right arm chops, the left stays at his belly. It has a hold with no weapon, `Rabbit Grip`.
- **The Mauler's muzzle, nose and teeth are on the Swordsman and the Berserker too** (Rafa, 2026-12-28), in place of their own mouths: `MUZZLE` in `build-rabbits.py`, his uploaded meshes resized, so `ids.txt` gives them his IDs. The skin under it was closed, so both need a new `Head`. The Berserker's movable jaw (made the same day by `tools/cut-rabbits.py`) is left out: its five meshes are in `assets/models/rabbit-berserker/jaw-unused/`, not to be uploaded.
- **Three more ways to wear his ears, for the Mauler** (Rafa, 2026-12-28): straight, slanted the other way, and taller (22%) and wider apart. `-- mauler-straight|mauler-mirrored|mauler-tall build` makes each in `assets/models/rabbit-mauler/ears-<which>/`; `ears.png` beside them shows his own first, then these. They share five new meshes in `big-bugs-upload/rabbit-mauler-ears/`. Not in the game: Rafa hasn't said who wears which.
- **Her arms hang at her sides** (Rafa, 2026-12-28), axes pointing ahead: the hold `sides` in `Gear.luau`, in place of the two that held them high as sculpted. She brings them up to strike.
- **Her muzzle is lowered by 0.3 of its height** (Rafa, 2026-12-28), nose and teeth with it. That bared the groove of her old nose, so `shut` in `build-rabbits.py` fills it with rounded skin.
- **The straight-eared Mauler also stands straight** (Rafa, 2026-12-28): his head level, both arms the same length and down at his sides, his fists alike. Places and sizes only, no mesh changes; the other three Maulers are as they were. With the mace he still holds it across him.
- **A Mauler without his clothes** (Rafa, 2026-12-28): `build-rabbits.py -- mauler-bare`, in `assets/models/rabbit-mauler/bare/`. The straight-eared one in plain fur; there was no body under the clothes, so `undress` makes one: even on both sides, with its own joints, fists and feet, a tail, and the underside of his head rounded. His legs are 0.3 longer than first built (`LONGER`). Only a model to look at: 14 new meshes (head, body, arms, hands, legs, feet) to upload if he goes in the game.
- **His gear refitted to that new body** (Rafa, 2026-12-28): `build-rabbits.py -- mauler-refit`, in `assets/models/rabbit-mauler/refit/`. Shirt, trousers, bracers and boots are his body dyed; the hood, cape and belt are new, the hood and cape made by `drape` (Rafa, 2026-12-28: the old ones were cut to his hunched back); the rest is the sculpted gear, moved by `fit`. 15,200 triangles. His emblem is pinned on the hood; the skirt hangs from the belt, its left half the right one mirrored. Only a model yet. To put him in the game: upload 24 new meshes (besides the ears and brows already waiting), and put `HOLDS` (both fists square on the mace, elbows flared, worked out by `reach`; printed as he is built) in `Gear.luau` as `across` and `rest`.
- **New animations for him** (Rafa, 2026-12-28): `tools/mauler_anims.py`, run by `build-rabbits.py -- mauler-refit anims idle walk run combo block hit death`; films in `refit/anims/` (`all.mp4` has every one). Both fists stay on the mace by inverse kinematics; ears and cape trail on springs. Approved, and **he's the rodents' standard rabbit** (Rafa, 2026-12-28): from wave 1, the commonest rabbit in `Sides.luau` (the weight, 6, is a guess). In the game's code: `-- mauler-refit anims bake` writes `src/shared/Poses/RabbitMauler.luau`, and `Clips.luau` plays it over BugAnim's pose while he holds the mace (gait `mauler`): idle, walk, run, the three blows by turns, block. Being hit and dying aren't baked: the game plays neither. **Still to do:** upload him (see "Waiting for upload" below) and build. Then put the `HOLDS` it prints in `Gear.luau`'s `across` and `rest`.
- **Her eyes are a tenth of their height lower, and her muzzle 0.15 of its own height up from where it was last lowered** (Rafa, 2026-12-28): in `build-rabbits.py`; the skin of her `Head` goes with the eyes.
- **Her head is set back a quarter of a stud and tipped down 15 degrees** (Rafa, 2026-12-28), by moving its parts in `build-rabbits.py`, so no mesh changed. A ball in her scarf's red (`Neck`) fills the collar behind it.
- **Her legs** (Rafa, 2026-12-28): half the gap between her feet, and thighs and shins a fifth longer from the ankle up, by part sizes and places in `build-rabbits.py`; her feet keep their shape and no mesh changed.
- **No holes** (Rafa, 2026-12-28): every mesh of hers but the plain balls is double-sided (`mouse.BOTH` in `build-rabbits.py`), so the insides of her sleeves, collar, ears and lips are drawn.
- **No holes about the eyes, ears and neck, on all three** (Rafa, 2026-12-28): `build-rabbits.py` lays a smooth rim round each eye (`rims`; black on the Berserker, part of her lashes), skin under the cracks round the Swordsman's ears (`bed`), and a tidy edge on the muzzle (`hem`). Sleeves, collars and hoods are drawn from both sides on all three now.
- **Painted** (Rafa, 2026-12-28: "give them textures"): `tools/rabbit_paint.py`, run by every build. One 1024 picture each (fur, cloth, leather, steel, gold, wood, and soft dark where things meet), `meshes/Colors.png`. Only the refitted Mauler, the Berserker and the Swordsman; his other versions stay plain. Pieces that move together are one mesh now (`Clothes`, `Face`, `LeftSleeve`).
- **Edges tidied** (Rafa, 2026-12-28): the cuts between ears, muzzle and shield left a thin turned-in strip that stuck out as teeth; `tidy` takes it off. The three are 14,458 to 15,393 triangles now.
- **The Swordsman's green mantle lies over his shirt** (Rafa, 2026-12-28): its front was sunk in the shirt with only strips showing; `yoke` lays a new front from his neck over chest and strap, torn at the hem like the back. The roll round his neck, cream before, is green too, so the collar goes all the way round. He is 14,727 triangles.
- **What the paint costs:** one picture per kind of rabbit, shared by all of that kind, at most about 5 MB of graphics memory each uncompressed. No more parts or triangles than before, and at most 30 bugs are full models at once (`BugView.luau`). Not measured in Studio yet.
- **Waiting for upload, in place of every earlier rabbit list:** all of `big-bugs-upload/mauler/` (29 meshes, 1 picture), `berserker/` (28 and 1) and `swordsman/` (28 and 1). IDs go in `ids.txt` by file name, the picture's too (`BB_mauler_Colors = rbxassetid://123`; the Image's ID, not the Decal's). Then `build-rabbits.py -- mauler-refit|berserker|swordsman build` puts each in the game; until then its last model stays. The eyes and pupils keep the IDs they have.
- Ears are pink in front and furry behind, and they blink with hidden lids, as the Axe Mouse does.
- Not done: far-view frames (a dot from afar), Studio.

## The Hare

Rafa, 2026-12-28: "a large bunny unit, like the major is an ant", from two pictures and with the mace rabbit as the base. Twice as tall, more of him trunk, ears thicker and taller.

- `tools/build-rabbits.py -- mauler-hare build`, into `assets/models/hare/` (`stand.png`; `beside-bunny.png` is him and the standard rabbit at one scale). `hare()` dresses the bare Mauler and grows him; the numbers are `HARE_TRUNK`, `HARE_LEGS`, `HARE_WIDER` (shoulders), `HARE_EAR`, `HARE_SPREAD`, `HARE_EYE` and `HARE_MOUTH`. Rafa's changes the same day: eyes a tenth smaller, muzzle a tenth bigger, shoulders further out, legs 0.4 bigger beside the rest of him (at twice the Mauler's height still, so all else shrank by a tenth). Then: all of him a tenth smaller (`HARE_GROWN`), his legs 0.15 smaller again, his muzzle 0.17 wider (`HARE_MUZZLE`), and in place of the mace a Masher sized up 1.8 times (chosen by Rafa over it as it is and a Sledge Hammer). 6 studs to the top of his head, the Mauler 3.5.
- From the pictures: the quilted straw-yellow vest and shoulder pads, green scarf, sash and cuffs, wrapped shins, bare feet. From the Mauler: his grey fur and face. He holds the game's own Masher, sized up, in both hands (`HARE_WEAPON`); in the game it needs a two-handed hold of its own in `Gear.luau`, from the `HOLDS` the build prints.
- Painted by `tools/rabbit_paint.py`, under the name `hare`.
- **In the game** since 2026-12-29 as the unit "Hare", from wave 5 as the Ant Major is for the ants, not yet seen in Studio. His animations are `src/shared/Poses/Hare.luau` (`-- mauler-hare anims bake`). Stats are first guesses. No far-view frames: a dot from afar.

His animations (2026-12-28, not yet approved): idle, walk, run and three blows with the Masher (around, back, overhead into the ground), in `tools/hare_anims.py`, filmed into `assets/models/hare/anims/`. In the game by "anims bake", with a held block and his second blow drawn back further, so it lands ahead of him.

## Faces: brows and eyelids that move

Rafa, 2026-12-28: "functioning eyebrows and eyelids so they can properly emote". For the five in the game: Axe Mouse, the three rabbits, Axe Rat.

- The faces are `FACES` in `src/client/BugFace.luau`: neutral, smile, smirk, frown, scowl, glare, squint. They play by themselves (scowl in a fight, squint when hurt, neutral, smirk and smile when idle); a `Face` attribute on the Body holds one. Blinks go on top.
- Each brow is a part named `Brow` that slides over the skin about the middle of the head (its `Joint`); its `Roll` is how far its inner end dips as sculpted. Lids come part of the way down, and their edges tilt with the brows.
- Pictures of every face, in that order: `faces.png` in each one's folder (`-- film <folder> faces`; rabbits `-- <name> <folder> faces`; Axe Rat `-- faces fat`).
- New pieces: the brows, `BrowSkin` (skin over the holes the sculpts have under them), and what else was in the old `Dark` mesh (`Nose`, `Lash`). The Swordsman had no brows: his are new, in a dark brown, my guess.
- **Waiting for upload:** the 14 meshes in `assets/models/big-bugs-upload/rodent-brows/` (12 for the brows, and two new heads; the Berserker needs no `BrowSkin`, her new head is closed under her brows). Put their IDs in `big-bugs-upload/ids.txt` and build the four again. Until all of one's are in, the game keeps his old mesh: only his lids move. The Axe Rat's come with the rest of him.
- Mouths don't move. The Guard, Ranger, Scout and the two older rats aren't in the game and have no moving faces.
- Check: `node tools/film-hero.mjs "" rodents`. Not seen in Studio.

## The Rabbit Gunner

Rafa, 2026-12-28: "we'll have the rodent republic use more medieval style armor while the ants go modern. Now do a bunny gunner unit."

- `tools/build-rabbits.py -- mauler-gunner build` (or `x stand|faces|blink|walk|run|swing`), into `assets/models/rabbit-gunner/`: the standard rabbit's body, about 14,500 triangles, one picture.
- My choices, not Rafa's yet: sandy fur; a steel kettle hat his ears come through; a quilted green coat, mail collar, ridged breastplate and shoulder plates; a strap of wooden powder flasks; the Lever Gun, as the oldest-looking of the 66.
- Both hands are on the gun: the hold `cradle` in `Gear.luau`, made for the rabbits' reach. His left hand is an open grip round the fore-end, palm under it and fingers up its far side, not a fist (Rafa, 2026-12-28); the stock is tucked under his right arm. The gun points about 30 degrees to his left, as far as short arms need.
- In the game: the unit "Rabbit Gunner" (`Units.luau`), with the Rat Trooper's numbers and his place in the Republic's armies. Until his 25 meshes and 1 picture in `assets/models/big-bugs-upload/gunner/` are uploaded he wears the Mauler's body.
  Then: IDs in `ids.txt` (`BB_gunner_...`; the picture's Image ID, not the Decal's), build again, and `model = "Rabbit Gunner"` in `Units.luau`.
