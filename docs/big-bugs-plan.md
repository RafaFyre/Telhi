# The big bugs plan: Beetle, Bumblebee, Ant Major

Three big bugs, modeled after Rafa's pencil drawings. They share proportions, so each is built from the one before.
All three are approved in their low-poly versions (2026-12-19). **Next: Rafa uploads the meshes, Ant Major first** ("Getting one into the game", step 1).

| Bug | Drawing | State |
|---|---|---|
| Beetle | [beetle](img/big-bugs/beetle.webp) | shape approved; meshes not uploaded, not in the game |
| Bumblebee (Kleet, "RumbleBee") | [bumblebee](img/big-bugs/bumblebee.webp), [his lower arms](img/big-bugs/bumblebee-lower-arms.webp) | approved 2026-12-19; meshes not uploaded, not in the game |
| Ant Major | [ant major](img/big-bugs/ant-major.webp) | approved 2026-12-19; meshes not uploaded, not in the game |
| Bee | [bee](img/big-bugs/bee.png) | approved 2026-12-19; meshes uploaded, in the game, not yet seen in Studio |

## Where things are

- `assets/models/beetle/`: `Beetle.blend` (the whole model), `sheet.png` (four views), `meshes/*.obj` (to upload).
- `assets/models/beetle/Beetle Moulded base 1/`: an earlier trial, molded all over, two colors. Its own scripts; leave it be.
- `assets/models/bumblebee/`: the same for Bumblebee.
- `assets/models/ant-major/`: the same for the Ant Major, with `bare.png` besides: him without his gear.
- `tools/build-beetle.py`, `tools/build-bumblebee.py` and `tools/build-ant-major.py` build them; `tools/bugparts.py` is the shared part (molding, the torso and arm
  shapes, hands, rods, balls, views, the Roblox file).
- `assets/models/bee/`: the same for the Bee, built by `tools/build-bee.py`. `tools/beeparts.py` is what it shares with Bumblebee (head, fur, leg fur, feet, colors): after changing it, rebuild both.
- Run: `"C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --python-exit-code 1 -P tools/build-beetle.py`
- There is no Python on this machine but Blender's own.
- `tools/bugparts.py` is shared: after changing it, rebuild all three and look at their sheets.

## Low-poly, like a PS2 game

Asked for by Rafa on 2026-12-19, after he approved the detailed versions. He approved the low-poly Beetle and Ant Major the same day, but not
Bumblebee at 7,158 triangles: he asked for twice that, then for 20% more fur tufts on top (873 to 1,059), then for a
few more under his head, where skin showed (13, `chin` in his script). He approved that one the same day.

| Bug | Parts | Triangles in the game |
|---|---|---|
| Beetle | 42 | 4,184 |
| Ant Major, without his gear | 34 | 4,278 |
| Bumblebee | 51 | 15,968 |

- Every ball and rod is now one of two shared meshes, `Ball` (80 triangles) and `Rod` (32), not a Roblox ball or cylinder. The same two files are in
  each bug's `meshes/`: upload them once, their IDs go in `SHARED_IDS` in `tools/bugparts.py`.
- Each fur clump is a three-sided tuft, bent once. Straight spikes were in the version Rafa turned down; flat leaves looked like scales.
- Bumblebee's head, eyes and wings use a rounder ball of his own, `Round`.
- The sheets hide faces turned the wrong way, as Roblox does, so a hole in a sheet is a hole in the game.
- The Ant Major's gear is as detailed as before: it isn't in the game.
- The detailed versions are saved in `assets/models/big-bugs-detailed/`. To rebuild one, its scripts must go back in `tools/`.

## The style, as settled on the Beetle

- **Torso: one molded mesh, one color.** Not stacked balls, and no second color at the waist: that looked like a shirt.
- **Arms: molded.** Shoulder runs into the arm, forearm and hand are one piece. Regular hands with separate fingers
  (three and a thumb), never mitten fists.
- **Head, antennae, legs: simple jointed shapes** (balls and rods), as on the new ant. Rafa preferred these to molded ones.
- The head is sunk into the chest with a sharp edge: no collar or ring around the neck.
- Nothing on the back: no wing-case plates.
- Side view: a hunch up high, a dip at the waist, a rounded butt, all one continuous curve.
- Legs thick and close together, every knee forward and every foot back under him. Two splayed toes a foot, like the ant.
- Rafa corrects shapes by drawing a red line on the side view. Measure the line and shape to it, don't eyeball it.

## Bumblebee

From Rafa: head lower than the Beetle's, back more rounded, a pair of wings on his back, short antennae pointing up so he
looks attentive. Four arms. The lower pair is small and all four hands are balled into fists, raised like a boxer's.

From the drawing: two legs, blocky feet, big round eyes at the sides of a dark face, short wings standing up off the back.
The lower fists are about half as wide as the upper ones.

Settled with Rafa on 2026-12-19, from his reference photo (a bee with a yellow ruff, a dark mane, chunky pointed fur):
- Black head and antennae, eyelids a shade lighter so they show; a wide oval head, standing out from the chest; eyelids that wrap the eyeballs; the ant's antennae, thinner
  and further apart.
- The torso is fluffy: fur clumps all over, a yellow ruff round the face, a dark brown mane behind it, yellow again at the back
  with two brown stripes: one arched across the back, one all the way round the belly (traced from his purple lines).
  The mane is its own mesh, for its color. The clumps are left out under the arms and legs.
- The same fur on all four arms, the mane's brown with yellow stripes down to the wrists; the fists are bare and black. Each color is its own mesh.
- Feet: plain yellow blocks, wide at the toes and narrowing to the heel.
- Wings folded back over him, the tips raised, traced from his red lines on the side and front views. Their roots are tucked under the mane.
- The same striped fur on the legs, down to the feet, the legs 20% thinner than first built.

- Upper fists up beside his face, in a boxer's guard.

He is approved as in [his sheet](../assets/models/bumblebee/sheet.png). `look.colors` for Kleet in `Heroes.luau` paints his eyelids the
head's black and `look.color` his whole body yellow, and `look.wings` adds four more wings (`StandIns.luau`): all three must go when he is swapped in.

The lower arms are the upper ones at half size (`molded(..., scale)`), so he has fourteen meshes of his own to upload: Body, Round, Mane, Eyelid,
UpperFur, UpperStripe, RightForearm, LeftForearm, ForearmFur,
ForearmStripe, LegFur, LegStripe, Foot and Antennae. The fists
are `fore_arm(..., curl=1.6)`. His antennae are reshaped from
Mereum's.

## Ant Major

From Rafa: the biggest of the three, and wider than the Beetle: a wedge more than a triangle. Head on the shoulders like
the Beetle's. Four arms like Bumblebee, the lower pair the same raised fists. Arms a little longer than the Beetle's.
Big jaws. Usual gear: cigarette, big machine gun, helmet, armor.

Build the bare body first and the gear as separate parts, since the drawing hides most of the body. The upper hands
hold the gun, so they need a gripping hand, and the lower fists must sit clear of it.

Built as in [his sheet](../assets/models/ant-major/sheet.png) and [without his gear](../assets/models/ant-major/bare.png). From the drawing: the gun is
held low across him, with a big square muzzle and the ammo belt hanging from it in front.

Settled with Rafa on 2026-12-19: mandibles the body's color; the small arms lowered by half their height (and the gun with them, to stay
clear); everything above the hips leaned forward 10 degrees; legs 10% taller than first built. His butt is rounder and tucked in, traced from
his red line on the side view; the mouth sits low on the face, between the mandibles. His toes are long,
reaching forward to another red line of his. His arms are exact mirrors of each other, so the gun lies level. The antennae are
50% longer and thicker than first built, on the same curve and roots. The top of his back is one round arc, from his purple line.

Approved with the rest, 2026-12-19: jaws close sideways like a real ant's and tip down so they show from the front; two legs; the Beetle's dark
skin; steel armor in overlapping plates (one green color with full sleeves looked like a shirt) under a green helmet.

**He carries the Heavy MG in the game** (`Gear.luau`; Rafa, 2026-12-19, after weapons became separate from models). **The rest of his gear stays off**, as in [bare.png](../assets/models/ant-major/bare.png), like the other bugs (Rafa, 2026-12-19). So six meshes of his own
to upload: Body, UpperArm, RightForearm, LeftForearm, Jaw, Antennae. The lower arms are the upper ones, smaller. The gear is still built, for the
`.blend` and `sheet.png`; its meshes are in `meshes/gear/` and stay out of `Ant Major.rbxmx`.

He appears in groups, so he has to stay light.

## Bee

Approved by Rafa on 2026-12-19, after the stripes and two rounds of 10% narrower wings.

From Rafa, 2026-12-19: wings like Mereum's but sky blue and without gold; Bumblebee's colors, fur and head. The top of its head is 11
to the ant's 10 (3.97 studs to 3.61). From the drawing: a chest wider than the head, a narrower abdomen tapering down between the
legs, two thin arms, two thin legs, round-tipped wings hanging at its sides. Rafa then added a second, smaller pair of arms under the first,
traced from his purple line.
No mane, unlike Bumblebee: four brown stripes all the way round. The two on the abdomen are level, the two on the chest rise toward the back,
traced from Rafa's purple lines. Tried before this (2026-12-19): the mane alone, all four level, and the mane with a band round the chest.
The top stripe is one unbroken ring, with at least two rows of yellow tufts between it and the next on the front of the chest (Rafa).

Built as in [its sheet](../assets/models/bee/sheet.png), 77 parts, 12,562 triangles. My choices, in the version he approved: the arms hang (the drawing has them straight out), the ant's
hands in black, Bumblebee's feet smaller, wing veins in a deeper blue.

Its head, limb fur and feet are Bumblebee's uploaded meshes, so only six are its own: `BB_bee_*` in `big-bugs-upload/`,
uploaded 2026-12-19. After changing it, run `tools/build-bee.py`, then `tools/build-bee-game.py`, which writes `Bee.rbxmx` and `Bee Banner Bearer.rbxmx` to `Models/Bugs/`.

**How it moves** (Rafa asked for a walk, a run and a punch; not yet approved by him nor seen in Studio): `Walk.gaits.bee`, filmed in
`walk.mp4`, `run.mp4` and `punch.mp4` in its folder, by `tools/walkrig.py`, the copy of the game's posing.

- Walk and run: the ant's, with strides and hop scaled to its legs (0.905 of the ant's).
- Its wings swing back from their roots, a little walking and far running, or its heels would kick through them (`wings`).
- Punch: the bugs' bare-handed one, right arm, landing 0.2 seconds in, as the server's hit does. Only the bee also turns its shoulders, leans into it and closes
  its fingers to a fist (`punch`). It punches only while its unit has no weapon.

## How they move

Built 2026-12-19, not yet seen in Studio. Each has a `motion.mp4` in its folder (the ant's is in `assets/models/ant/`), rendered in Blender by a copy of the game's posing.

- **Walk and run:** the ant's own, from the same two references, with each bug's stride and hop measured on his legs (`like` in `src/shared/Walk.luau`).
  The build script writes the gait's name into the model, so it starts working once the model is in the game.
- The Beetle's two legs on a side step together: in diagonal pairs, as the old Beetle's, they'd pass through each other.
- The arms swing as the ant's do, so Bumblebee's and the Ant Major's raised fists come down while they walk, and go back up when they stop.
- Running, the Ant Major's lower arms swing wide at his sides (`lowOut` in `Walk.luau`), in step with the big ones, which are held a little wider (`upOut`) so the pairs don't pass through each other.
- The Beetle's forearms are turned so his arms hang like a person's: thumbs forward, palms to his sides.
- **Eyes:** the pupils dart about, as every bug's do (`BugFace.luau`).
- **Breathing** (these three and the new ant), standing: the body rises, the chest heaves back and the arms are pushed out (`BUG_BREATH` in `BugAnim.client.luau`). The ant's body also swells; a molded Body's size can't.
- **Head and blinking** (these three and the new ant): now and then, standing or walking but not running or fighting, the head turns, looks up or down, cocks or nods
  (`BUG_LOOKS` in `BugAnim.client.luau`). The big three turn half as far as the ant, since their heads are sunk in their chests.
- The molded arms and Bumblebee's eyelids carry an Attachment named `Joint`, where they turn.
- `Body.obj` of all three is saved facing the other way since that day, so that the game reads his front right. **One uploaded before then must be uploaded again.**

## Getting one into the game

1. `assets/models/big-bugs-upload/` holds all 27 meshes once each, with names of their own (`BB_beetle_Body`). Import them with Studio's 3D Importer, one
   mesh a file (it merges the pieces of a shared file), and read their MeshIds off the parts.
   (Each import makes two assets: one with the piece's name, only a model round it, and one called "default", the mesh. The ID to use is the "default" one's.)
2. Put the IDs in `MESH_IDS` in the build script (Ball's and Rod's in `SHARED_IDS` in `bugparts.py`) and run it again: it then writes `<Name>.rbxmx`.
3. Look at it in Studio, then check the walk, the elbows and the blinking against his `motion.mp4`.
4. Swap it in, all at once (tried on a copy with made-up IDs, 2026-12-19): Beetle and Ant Major to `Models/Bugs/`, Kett and Bumblebee (Kleet) to
   `Models/Heroes/kett` and `kleet`. Kaido borrows the Bumblebee at 1.7 times its size. The Ant Major's `model` in `Units.luau` becomes his own; he keeps his Heavy MG (`Gear.luau`).
5. Kett is the Beetle with the old one's branch, his hitbox. `build-beetle.py` makes him and his swing (`src/shared/Poses/Kett.luau`), the branch
   going where it went before. His hand is the Ant Major's RightForearm (`FIST_ID`).
