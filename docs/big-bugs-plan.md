# The big bugs plan: Beetle, Bumblebee, Ant Major

Three big bugs, modeled after Rafa's pencil drawings. They share proportions, so each is built from the one before.
All three are approved in their low-poly versions (2026-12-19). **Next: Rafa uploads the meshes, Ant Major first** ("Getting one into the game", step 1).

| Bug | Drawing | State |
|---|---|---|
| Beetle | [beetle](img/big-bugs/beetle.webp) | shape approved; meshes not uploaded, not in the game |
| Bumblebee (Kleet, "RumbleBee") | [bumblebee](img/big-bugs/bumblebee.webp), [his lower arms](img/big-bugs/bumblebee-lower-arms.webp) | approved 2026-12-19; meshes not uploaded, not in the game |
| Ant Major | [ant major](img/big-bugs/ant-major.webp) | approved 2026-12-19; meshes not uploaded, not in the game |
| Bee | [bee](img/big-bugs/bee.png) | approved 2026-12-19; meshes uploaded, in the game, not yet seen in Studio |
| Stickbug | [front](img/big-bugs/stickbug-front.webp), [side](img/big-bugs/stickbug-side.webp) | shape, walk and run approved 2026-12-24; meshes not uploaded (`BB_stickbug_*` in `big-bugs-upload/roach-stickbug-pillbug/`), not in the game |
| Stickbug 2 | [front](img/big-bugs/stickbug-2-front.webp), [side](img/big-bugs/stickbug-2-side.webp) | shape, walk and run approved 2026-12-25; meshes not uploaded (`BB_stickbug2_*` in `big-bugs-upload/`), not in the game |
| Roach | [front](img/big-bugs/roach-front.webp), [side](img/big-bugs/roach-side.webp) | shape approved 2026-12-24; meshes not uploaded (`BB_roach_*` in `big-bugs-upload/roach-stickbug-pillbug/`); in the game since 2026-12-27 as the Roach Warrior, with eggs for a body (`tools/build-roach-game.py`) |
| Pillbug | [naked](img/big-bugs/pillbug-naked.webp), [shell, front](img/big-bugs/pillbug-front.webp), [shell, side](img/big-bugs/pillbug-side.webp) | shape approved 2026-12-24, walk and run awaiting approval; meshes not uploaded (`BB_pillbug_*` and `BB_pillbugeyes_*` in `big-bugs-upload/roach-stickbug-pillbug/`), not in the game |
| Dragonfly (a Monstrum) | five sketches, in chat | built 2026-12-28 by `tools/build-dragonfly.py`: regular or wide body, square or sharp wings, a three-seat saddle, about 2,600 triangles (the smoother one is in `assets/models/dragonfly/detailed/`); low-poly shape approved, painted (not yet approved), meshes and five pictures not uploaded (`big-bugs-upload/dragonfly/`), walks and flies (`src/shared/Dragonfly.luau`, filmed, not yet approved). Four units since 2026-12-28 (`Units.luau`, crews and mounts in `DragonflyCrew.luau`, flying in `server/Dogfight.luau`), eggs until the meshes are up: Gunship (wide, square), Fighter (regular, sharp), Dive Bomber (regular, square), Dropship (wide, sharp; comes with a Gunship); films `assets/models/dragonfly/fight-*.mp4`; not yet seen in Studio |

## Where things are

- `assets/models/beetle/`: `Beetle.blend` (the whole model), `sheet.png` (four views), `meshes/*.obj` (to upload).
- `assets/models/beetle/Beetle Moulded base 1/`: an earlier trial, molded all over, two colors. Its own scripts; leave it be.
- `assets/models/bumblebee/`: the same for Bumblebee.
- `assets/models/ant-major/`: the same for the Ant Major, with `bare.png` besides: him without his gear.
- `tools/build-beetle.py`, `tools/build-bumblebee.py` and `tools/build-ant-major.py` build them; `tools/bugparts.py` is the shared part (molding, the torso and arm
  shapes, hands, rods, balls, views, the Roblox file).
- `assets/models/bee/`: the same for the Bee, built by `tools/build-bee.py`. `tools/beeparts.py` is what it shares with Bumblebee (head, fur, leg fur, feet, colors), and its eyes with the Stickbug, the Roach and the Pillbug: after changing it, rebuild all five.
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

## Stickbug

From Rafa, 2026-12-24, the first of the "completely new forms": four legs, two long arms, a long cylindrical L-shaped body. No head: the eyes and antennae
sit on the upright, above the bend, and the arms sprout from behind them.

Built by `tools/build-stickbug.py` as in [its sheet](../assets/models/stickbug/sheet.png) and [without the staff](../assets/models/stickbug/bare.png). The body is traced
from the side sketch, 250 of its pixels to a stud. The eyes are the bees' (Rafa, 2026-12-24), smaller: `eyes` in `tools/beeparts.py`, so their two meshes are already uploaded. The antennae are lower than sketched, just above the eyelids (Rafa, same day). The legs are where the sketch has them: he tried them half and a quarter stud further back, and returned them. Approved by Rafa the same day, with my guesses: the size (6.1 studs to the ant's 3.61), the browns, all four feet planted (the
side sketch shows him mid-stride), and the staff as a weapon apart from the model, as every weapon is.

**How it moves** (approved by Rafa 2026-12-24 from the films, not yet seen in Studio): `Walk.gaits.stickbug`, a walk and run of its own, filmed without the staff in `walk.mp4` and `run.mp4` in its folder.

- After the side sketch: the two legs on a side step together, one side planted while the other trails with its toes down; knees always bent.
- The arms swing as a confident person's: well forward, then behind, the elbow nearly straight in the walk (7 to 21 degrees); in the run it folds to 90 degrees at the top of the forward swing (Rafa) and opens to 20 behind, drawn in to his sides (`tuck`). A first version kept the elbows far back, as he stands: Rafa found it nervous and awkward.
- As he runs, his hands open straight, in line with the forearm (Rafa): each palm and finger carries an Attachment, `Straight`, with its place in the open hand. Not while he holds a weapon.
- The leg angles were solved from the path of a foot, so a planted one stays still (within 0.04 studs). They hold for his leg lengths only: solve them again if the legs change.
- For this all four legs were made the same length with level hips (the back knees moved 0.08 studs), and the feet became the bees' block, turned the way the game measures feet.
- He has no Head, so his face stays with his body (`BugAnim`): only the eyes look around, and he can't wear a helmet.

3,768 triangles in the game, without the staff: the least of the low-poly bugs (Beetle 4,184, Ant Major 4,278).

Before he goes in the game: the two meshes, and an entry and a hold for the staff in `Gear.luau`.

## Stickbug 2

From Rafa, 2026-12-24: a new version of the Stickbug, beside the first, which stays. The head is on top, wide like the ant's; four arms, the upper pair at the
top as shoulders, the lower from the middle of the upright; four legs.

Built by `tools/build-stickbug-2.py` as in [its sheet](../assets/models/stickbug-2/sheet.png) and [without the staff](../assets/models/stickbug-2/bare.png), 72 parts, 6,184 triangles
without the staff. The body is traced from the side sketch. My guesses: the size (6.67 studs to the top of its head, to the first's 6.1), the
first's browns, the thorns (the side sketch's small marks down the back and sides), and the standing pose (the side sketch is mid-stride).
The head, with its eyes and antennae, is 40% smaller than first built, and the upright is as wide all the way up, not widening to the top as sketched. Its back curves as a person's with good posture: in above the hips, the upper shoulders 0.14 studs behind the front hips. He tried a short upright with a long tail and went back. Seen from the side the antennae reach twice as far forward as sketched, and they are about twice as thick as first built. Two thin, shallow dark grooves, nearly as wide from the front as the body, cut into the body, mark his parts off: above the lower arms and round the bend above the legs, that one tilted only about 12 degrees from level seen from the side, along the line he drew (he tried 26 and went back). The two sections above the lower groove swell and close in again, long round eggs (squared off was tried, and undone); the tail below it is a plain tube with a flat end, as first built (all Rafa, same day).

The feet are further back than the first's, under its weight (Rafa, 2026-12-24; the script checks it), with the knees bent more. Shape approved by Rafa 2026-12-25; the three versions came right after:

- `stickbug-2/`: four arms, the staff in the upper right hand (Rafa moved it from the lower one the sketch has it in).
- `stickbug-2-bare/` (`-- bare`): the same without the staff, all hands open. 6,088 triangles.
- `stickbug-2-two-arms/` (`-- two`): only the upper arms, with the staff (my guess: Rafa didn't say). 5,480 triangles; `-- two bare` builds it without.

They share all their meshes, so one upload does for the three.

**How it moves** (approved by Rafa 2026-12-25 from the films, not yet seen in Studio): `Walk.gaits.stickbug2`, the first's own walk and run, but its upper body rocks forward and back as a rider on a horse (Rafa, 2026-12-25): once a cycle, 3 degrees each way walking and 4 running (halved from the first try, Rafa), the head and the tail staying level. For that the upright (`Body`) and the hind part (`Tail`) are two meshes, meeting at a dark ball (`Waist`) in the lower groove: `BugAnim` keeps a part named Tail with the legs, and turns the rest about the Waist. Its thighs, shins and hip height are the first's, and those angles don't depend on how it stands, so they fit: a planted foot drifts 0.04 studs at most. The lower arms swing 0.6 as far as the upper ones, in step. The hands open straight in the run, as the first's. Measured through both cycles, no limb touches another or the body. Filmed without the staff, in `walk.mp4` and `run.mp4` in `stickbug-2-bare/` and `stickbug-2-two-arms/`.

Before it goes in the game: the four meshes (Body, Tail, Bands, Antennae), an entry in `Units.luau` and a hold for the staff in `Gear.luau`.

## Roach

From Rafa, 2026-12-24: a relatively small head, a bulbous body divided in two, antennae with a wide gap, two pairs of long arms that nearly reach the
ground, two bent legs, hunched all over.

Built by `tools/build-roach.py` as in [its sheet](../assets/models/roach/sheet.png), 54 parts, 4,288 triangles. The body is traced from both sketches, one mesh pinched
between chest and abdomen, with a rim where the wing cases end and three folds across the belly. The bees' eyes (0.72 of the size) are
already uploaded, so only Body and Antennae are its own.

Approved by Rafa on 2026-12-24, with my guesses: the size (4.35 studs to the top of its head, to the ant's 3.61), the red-brown, and the rest pose: the side
sketch shows it mid-stride, so the arms hang between their two swings and the feet stand side by side.
The feet are the ant's two toes, in the skin's color (Rafa, 2026-12-24), not the sketch's dark blocks. The antennae are black, and stretched down a tenth so their roots are inside the head (Rafa, same day). The hands are held as a person's, in the model itself: thumbs forward as the arms hang, up as the forearms come up, palms to its sides (Rafa, same day; the front sketch has them flat).

**How it moves** (approved by Rafa 2026-12-24, not yet seen in Studio): `Walk.gaits.roach`, a walk and run of its own, filmed in `walk.mp4` and `run.mp4` in its folder.

- After the side sketch, mid-stride: a low shamble on bent knees, the arms dangling, both on a side swinging together, the lower pair less far.
- Running, it bends further over, its head level. The upper forearms fold up as they come forward. Rafa tried the arms hovering, with 40% less swing, and went back to this.
- The leg angles were solved from the path of a foot, as the Stickbug's: a planted one stays still within 0.04 studs. Solve them again if the legs change.

Before it goes in the game: the mesh uploads and an entry in `Units.luau`.

## Pillbug

From Rafa, 2026-12-24: naked, a very short form with long antennae. With its shell very round, a corrugated donut, its bottom jaw sticking out like a
medieval sallet helm. Four arms, two legs.

Built by `tools/build-pillbug.py` as in [its sheet](../assets/models/pillbug/sheet.png) and [naked](../assets/models/pillbug/bare.png). Low-poly as the others: 4,266 triangles with its shell on, 2,952 in 54 parts without (Rafa asked for the PS2 level; it was 6,774). Its joints, feet and pupils are a plainer ball of its own, Joint, to upload with Body and Antennae.
The shell is gear, as the Ant Major's is: the script leaves it out of `Pillbug.rbxmx`, and its meshes (Shell and Gap, the black inside of the opening) are in `meshes/gear/`. It is 16 plates meeting in a point on each side, its outline
traced from the side sketch. The visor hides the eyes, as sketched. A second version ([its sheet](../assets/models/pillbug-eyes/sheet.png), the script with `-- eyes`) has the opening higher: the eyes show and the jaw covers the mouth. Its eyes are further apart and 23% bigger, and its head and antennae are as black as the opening behind them (Rafa). Of the meshes only Shell and Gap differ. Rafa's changes, same day: a broad body in two parts, kind of like the Roach's, not the sketch's narrow one; legs twice as thick; no teeth; body and antennae black (the bees'), with the bees' eyes at 0.75 of the size; the shell round from the front, so 2.5 studs wide, not the sketch's 1.8, and wound tight as a ball, with no hole in its sides; the shell solid, both ends of the opening flat, the jaw's last plate reaching the base of the head (a plate of its own: he turned down rounding the one before it); the plates wide and flat with shallow grooves; a thick lip along both edges of the opening and all between them black, in both versions; the antennae are one plain line, no points.

Shape approved by Rafa on 2026-12-24, both versions, with my guesses: the size (naked 3.15 studs to the top of its head, 4.2 to the top of the shell, to the ant's 3.61), the shell's blue-grey, and the ant's toes for feet, as on the Roach. The arms stand wider than in the naked sketch, so they clear the shell. The hands are held as the Roach's (Rafa, 2026-12-24): thumbs forward as the arms hang, up as the forearms come up, palms to its sides.

This is not the Pillbug in the game (`Models/Bugs/Pillbug.rbxmx`, the autocannon hero): that one is untouched, and whether this replaces it is Rafa's call.
**How it moves** (built 2026-12-24, not yet approved, not yet seen in Studio): `Walk.gaits.pillbug`, a walk and run of its own, filmed with the shell on in `walk.mp4` and `run.mp4` in both versions' folders.

- A brisk waddle on short, bent legs, the ball rocking from foot to foot. It hardly leans or turns, as the shell is stiff.
- Running, it leans in a little and bounces a tenth of a stud off the ground. The arms swing outside the shell, both on a side together, the lower pair less far.
- The head stays level while the shell rocks round it, as every bug's does (`BugAnim`). More rock than this shows the eyes under the first version's visor; as it is, a thin sliver of white still shows at times from the side.
- The leg angles were solved from the path of a foot, as the Stickbug's: a planted one stays still within 0.04 studs. Solve them again if the legs change.
- The films have the shell fixed to the Body, so in the game it has to be worn on the Body, not the Head.

Before it goes in the game: the mesh uploads, how the shell is worn, and an entry in `Units.luau`.

## Rumblebee

From Rafa, 2026-12-29: "a new bee unit: The Rumblebee", based on five pictures ([1](img/big-bugs/rumblebee-1.webp), [2](img/big-bugs/rumblebee-2.webp), [3](img/big-bugs/rumblebee-3.webp),
[4](img/big-bugs/rumblebee-4.webp), [5](img/big-bugs/rumblebee-5.webp)), bigger than the Bumblebee, with the Super Masher. Then, same day: no painted texture but the bees' own fur, eyelids that
really cover the pupils, no shoulder braces, flags or brow, the head 30% smaller, eyes like the other bees', the antennae lower, and the lids slanted so he always looks angry. The same day: long antennae with a sharp bend, like a 7, as a real bee's (short up and back, then long forward and a little down, from Rafa's sketch). Then two versions of him:
**Rumblebee**, the Super Masher in his big right hand and a CBJ-MS in each small one, which fire in turn as he closes in ([picture](../assets/models/rumblebee/armed.png)); and **Rumblebee Shotgunner**, the Super Shotgun in both big hands,
and an octagon shield (his extra armor) in the small left one ([picture](../assets/models/rumblebee/armed-shotgun.png)). One of each comes with every 2000 or so bees. Look not yet approved.

Built by `tools/build-rumblebee.py` as in [his sheet](../assets/models/rumblebee/sheet.png) and [armed](../assets/models/rumblebee/armed.png). About 6.6 studs to the top of his mane (the Bumblebee has 5),
55 parts, no more triangles than the Bumblebee's 15,968 (the script stops if there are).

- From the pictures: the hunch, the abdomen hanging behind short bent legs, the ragged dark mane, small lower arms, and the hammer over the
  shoulder (`heave` in `Gear.holds`).
- The Bumblebee's: colors, the fur on arms and legs (his own meshes, the arms' at 1.3 times the size), feet, eyes, antennae and wings.
- His fists are parts of their own, so they turn at the wrist. He walks as the Bumblebee does.

**In the game** as the units "Rumblebee" and "Rumblebee Shotgunner", in their own bodies: meshes uploaded 2026-12-29, not yet seen in Studio. Stats are first guesses.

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
5. Kett is the Beetle with a branch, his hitbox. `build-kett.py` makes him and his swing (`src/shared/Poses/Kett.luau`), the branch
   going where it went before. His hand is the Ant Major's RightForearm (`FIST_ID`).

## Kett's armor and branch

From Rafa's picture, 2026-12-27 ([it](img/big-bugs/kett.png)): "overhaul beetle. Give armor that looks like this, and upgrade the branch to look like the branch too".
Built by `tools/build-kett.py` as in [its sheet](../assets/models/kett/sheet.png) and [his swing](../assets/models/kett/swing.png). A roofed shell in five hoops, a dark breastplate,
steel shoulders with gold rings, five-cornered forearm guards, steel boots; his skin is navy. Rafa, same day: "good job. Remove the banner, flag, and give him the same pants from the main armor set": then "make it armor 3 pants, so it's got steel boots. Then give him a belt": the legs are set 3's own shapes, steel where its boots are leather. The branch is as long as before, so he hits as far. The picture's cigar was left out.

In the game since 2026-12-27. After a change to his shapes: run the script, upload what changed from `assets/models/big-bugs-upload/kett/`, put the new IDs in `MESH_IDS` and `COLORS`, and run it again.

## Minibosses

From Rafa, 2026-12-29: the Rumblebee and the Spider Lord are minibosses, and "we need 3 more. One the ants, one for the mammals, and one for the fleas." The keyword is `Miniboss`; an army fields about one to every 2000 of its
troops (`Sides.luau`). The three new ones come from `tools/build-minibosses.py` (sheets: [Super Major](../assets/models/super-major/sheet.png), [Giant Rabbit](../assets/models/giant-rabbit/sheet.png),
[Flea Blademaster](../assets/models/flea-blademaster/sheet.png)), on the Ant Major's and Flea1's own meshes. Looks awaiting approval.

- **Super Major**: "like a regular major, but super", with a giant butcher's knife (after Zaraki's in Bleach) and an elephant gun. He changes over by how far his enemy is (`swap` in `Units.luau`, `Bugs.step`): the gun beyond 26 studs, the knife within 16. Its bullet goes through up to 7 enemies (`pierces`; Rafa, 2026-12-29), the hero's too.
- **Giant Rabbit**: an animal's head, ears swept back like a headdress, "heavy metal armor, like Kett". The Jishin Kanabo is our guess.
- **Flea Blademaster**: small and "extremely skilled ... think Yoda", with Malenia's long sword, flowing hair (`Hair` links in `BugAnim.client.luau`) and winged sallet. He steps aside from shots (`dodges`). The name is our guess. Under the armor he wears dark blue-black chainmail (Rafa, same day; the skirt was dropped, and the gold bands over his shoulders and back too: "the cape will fill that role"): shirt, sleeves and trousers, with a ring picture of their own that repeats, `BB_fleablademaster_Chain.png`.

**In the game** in their own bodies, with their own weapons: meshes and pictures uploaded 2026-12-29, not yet seen in Studio.

Since 2026-12-29 (Rafa), all five are also:
- **in Clash**: one to every 2,000 of an army's troops, leading a melee block in place of its flag, half of them on the field from the start (`muster` in `Clash.luau`).
- **an Onslaught event**: the attackers' miniboss marches on the stash; slay it for 400 Coin and 10 supplies (`KINDS.miniboss` in `Missions.luau`).
- **legendary heroes**: the Spider Lord is Zil; the others go by their own names (`Heroes.luau`).
- **Super Creeps**: the keyword `Super Creep`. A player fields one, and one more a level, up to 5 (`Warband.levels`); they stay live round their hero. The - and + on the warband screen are free, for testing.

The Spider Lord and Zil are 10% smaller than the model (`SpiderLord.look`).
All stats are first guesses.
