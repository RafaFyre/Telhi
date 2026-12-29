# Builds Flea1 (Rafa's pick, 2026-12-28), after his paper reference and drawings: two eggs, the head and a short hunched body, big scowling eyes,
# antennae swept back, four thin arms with three-digit hands, the Roach's legs.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --python-exit-code 1 -P tools/build-flea.py
#   ->  assets/models/flea1/: meshes/<piece>.obj, Flea1.blend, sheet.png (front, left, three-quarter, back), Flea1.rbxmx (once MESH_IDS is filled)
#       and src/shared/Models/Bugs/Flea.rbxmx, the game's Flea. Then run build-bug-armor.py, if his shape changed
#   -- ridged, -- shell: the two he passed over, with horse-like ridged legs -> assets/models/flea/ and flea-shell/
# To fill MESH_IDS: import each .obj with Studio's 3D Importer, copy each MeshPart's MeshId here, run this again. The Flea before him: assets/models/old-flea.
import math, os, sys
import numpy as np
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from beeparts import eye_molds, eyes
from bugparts import MODELS, SHARED_IDS, Matrix, V, ball, blend, egg, even, group, hand, hang, keep, limb, load, mold, molded, parts, rbxmx, save, stick, turned

SHELL = "shell" in sys.argv
FLEA1 = not SHELL and "ridged" not in sys.argv
SKIN, TIP, BAND, LID = (204, 98, 30), (150, 40, 22), (150, 62, 22), (140, 58, 22)
BLACK, JAW = (8, 6, 10), (84, 36, 18)
MESH_IDS = {
	"Round": "rbxassetid://81970724207068", "Eyelid": "rbxassetid://84660014598646",  # the bees', already uploaded
	"Jaw": "rbxassetid://93034634440407",  # the Ant Major's
	"UpperArm": "rbxassetid://87905279769834", "Shank": "", "RightForearm": "rbxassetid://135819477986293", "LeftForearm": "rbxassetid://73533318153126"}
# shortcut: the Beetle's arms (build-beetle.py), four-fingered, on the game's Flea until his own three are uploaded
STANDINS = dict(UpperArm="rbxassetid://128178267841075", RightForearm="rbxassetid://109201296789520", LeftForearm="rbxassetid://77059441514012")
if SHELL:
	MESH_IDS |= {"Body": "", "Shell": ""}
if FLEA1:
	del MESH_IDS["Shank"], MESH_IDS["Jaw"]
	MESH_IDS["Antennae"] = "rbxassetid://107243245960517"  # the Bee's

# --- the two eggs. The body is his yellow outline: its back end hangs, its front end runs under the chin
eye_molds()
BODY, LONG = Matrix.Translation((0, 1.62, -0.42)) @ Matrix.Rotation(0.2, 4, "X"), V((1.3, 1.14, 1.62))
if FLEA1:  # shorter behind, its back dropping steeply: fitted to Rafa's yellow line
	BODY, LONG = Matrix.Translation((0, 1.66, -0.494)) @ Matrix.Rotation(0.721, 4, "X"), V((1.3, 1.07, 1.552))
RUMP, DOME = (V((0, 0.1, 0.2)), V((0.64, 0.564, 0.59))), (V((0, 0.2, 0.09)), V((0.71, 0.5, 1)))  # the fork's (middle, half size), in BODY's frame, traced from Rafa's drawing


def height(x, z, middle, half):  # an egg's top there, above its middle
	return half.y * math.sqrt(max(0, 1 - (x / half.x) ** 2 - ((z - middle.z) / half.z) ** 2))


def fork_body(p, step):
	return blend(egg(p, (0, 0, 0), tuple(LONG / 2)), egg(p, tuple(RUMP[0]), tuple(RUMP[1])), 0.03)


def fork_shell(p, step):  # its lip leans forward on the way down, until the sides sink into the body; its front end is inside the head
	lip = (p[2] - 0.638) * 0.91 - (p[1] - 0.617) * 0.414
	return np.maximum(np.maximum(egg(p, tuple(DOME[0]), tuple(DOME[1])), lip), -0.5 - p[2])


if SHELL:
	mold("Body", (-0.8, -0.75, -1), (0.8, 0.85, 1), 0.04, fork_body, 300, 2)
	mold("Shell", (-0.85, -0.5, -0.7), (0.85, 0.9, 0.85), 0.025, fork_shell, 260)
	molded("Body", "Body", SKIN, frame=BODY)
	molded("Shell", "Shell", SKIN, frame=BODY)
else:
	ball("Body", (0, 0, 0), LONG, SKIN, piece="Round", rot=BODY)
for z in () if FLEA1 else (0.14, 0.38, 0.59):  # the seams of its plates: thin discs, just wider than the body there
	low = high = height(0, z, V((0, 0, 0)), LONG / 2)
	wide = LONG.x * low / LONG.y
	if SHELL:
		high = RUMP[0].y + height(0, z, *RUMP)
		wide = max(wide, RUMP[1].x * height(0, z, *RUMP) / RUMP[1].y)
	ball("Carapace", (0, 0, 0), (wide * 2 * 1.05, (low + high) * 1.05, 0.1), BAND, piece="Round", rot=BODY @ Matrix.Translation((0, (high - low) / 2, z)))
for x, z in () if SHELL or FLEA1 else ((0.16, 0.04), (-0.18, 0.26), (0.14, 0.48)):  # a few bristles, combed back; none on the shell (Rafa)
	top = height(x, z, V((0, 0, 0)), LONG / 2)
	stick("Bristle", BODY @ V((x, top - 0.08, z)), BODY @ V((x * 1.3, top + 0.2, z + 0.12)), 0.045, BLACK)

HEAD = V((0, 1.84, -0.92))
head = ball("Head", HEAD, (1.24, 1.04, 1.36), SKIN, piece="Round")
eyes(HEAD + V((0, 0.12, -0.56)), 0.35, LID, head, 1.2)
for p in parts:  # its scowl: each lid's inner end low
	if p["name"].endswith("Eyelid"):
		s = 1 if p["name"].startswith("Right") else -1
		hinge = p["cf"] @ Matrix.Translation(p["joint"])
		p["cf"] = hinge @ Matrix.Rotation(s * 0.3, 4, "Z") @ hinge.inverted() @ p["cf"]
ball("Mouth", HEAD + V((0, -0.24, -0.57)), (0.26, 0.06, 0.12), BLACK, head)

if FLEA1:  # the Bee's antennae, turned round and laid back so they sweep over the body. (0, -0.45, 0.15): between their roots
	keep("Antennae", *load("bee/meshes/Antennae.obj", (0, 0, 0)))
	molded("Antenna", "Antennae", LID, head, Matrix.Translation(HEAD + V((0, 0.42, -0.1))) @ Matrix.Rotation(0.8, 4, "X") @ Matrix.Rotation(math.pi, 4, "Y") @ Matrix.Translation((0, 0.45, -0.15)))

# little mandibles: the Ant Major's hooks, out from the corners of the mouth and curved down
if not FLEA1:
	keep("Jaw", *load("ant-major/meshes/Jaw.obj", (0, 0, 0)))
for s, side in () if FLEA1 else ((1, "Right"), (-1, "Left")):
	molded(side + " Jaw", "Jaw", JAW, head, Matrix.Translation(HEAD + V((s * 0.2, -0.315, -0.643))) @ Matrix.Rotation(-1.0, 4, "X") @ Matrix.Rotation(math.pi / 2, 4, "Z"), (0.289, 0.289, 0.408))

# --- arms: as the Beetle's, hand and all, but slim, the forearm swelling only a little (Rafa), from where the head meets the body. Molded 5 times as big
SCALE, UPPER, LOWER, PALM = 0.2, 2.4, 2.1, 0.4  # PALM: from the wrist to the middle of the hand


def upper_arm(p, step):
	return limb(p, (0, 0, 0), (0, -UPPER, 0), 0.36, 0.3)


def fore_arm(thumb):
	def f(p, step):
		d = blend(limb(p, (0, 0, 0), (0, -LOWER, 0), 0.31, 0.25), egg(p, (0, -LOWER * 0.35, 0.02), (0.3, 0.8, 0.3)), 0.2)
		return blend(d, hand(p, -LOWER, 0.88, thumb, 1.2, (-0.7, 0.7), 0.21), 0.25)
	return f


mold("UpperArm", (-0.6, -3.0, -0.6), (0.6, 0.6, 0.6), 0.05, upper_arm, 120)
for side, thumb in (("Right", -1), ("Left", 1)):
	mold(side + "Forearm", (-1.1, -3.9, -0.7), (1.1, 0.6, 1.0), 0.035, fore_arm(thumb), 360, 2)


def arm(where, upper, lower, s, shoulder, elbow, palm):
	side = "Right" if s > 0 else "Left"
	g = group(side + where)
	shoulder, elbow, palm = (V((s * x, y, z)) for x, y, z in (shoulder, elbow, palm))
	assert (elbow - shoulder).cross(palm - elbow).x > 0, "the elbow folds forward (BugAnim bends it the way it's bent at rest)"
	bone = molded(upper, "UpperArm", SKIN, g, hang(shoulder, elbow), (SCALE, (elbow - shoulder).length / UPPER, SCALE))
	if FLEA1 and where == "Arm":  # his team's band, over any sleeve; the game colors it by its name
		stick("TeamBand", shoulder.lerp(elbow, 0.5), shoulder.lerp(elbow, 0.78), 0.25, (40, 90, 220), bone)
	molded(lower, side + "Forearm", SKIN, g, hang(elbow, palm) @ Matrix.Rotation(s * -1.3, 4, "Y"), (SCALE, (palm - elbow).length / (LOWER + PALM), SCALE))


HIGH = (0.42, 1.66, -0.86), (0.93, 1.42, -0.9), (1.36, 1.3, -1.12)
LOW = (0.34, 1.46, -0.76), (0.72, 1.08, -0.72), (0.96, 0.74, -0.92)
arm("Arm", "WeaponArm", "WeaponForearm", 1, *HIGH)
arm("Arm", "Arm", "Forearm", -1, *HIGH)
for s in (1, -1):
	arm("LowerArm", "Arm", "Forearm", s, *LOW)

# --- legs: a horse's hind ones: a jumper's thigh forward to the knee, a short shin back to the hock, a long bone down, long red toes with a joint (traced from Rafa's drawing)
# the bone under the hock: three segments, each flaring down over the next, narrow end up (-X)
if not FLEA1:
	turned("Shank", [(-0.5, 0.3), (-0.04, 0.5), (-0.01, 0.48), (0, 0.36), (0.29, 0.516), (0.315, 0.492), (0.325, 0.324), (0.47, 0.456), (0.5, 0.42)], around=10)
	even.discard("Shank")  # its ends differ, so it can't go in half a turn round
for s in (1, -1) if FLEA1 else ():  # the Roach's: two thin rods, balls at the joints, two long toes
	hip, knee, ankle = (V((s * x, y, z)) for x, y, z in ((0.32, 1.26, -0.5), (0.4, 0.7, -0.72), (0.46, 0.12, -0.54)))
	g = group(("Right" if s > 0 else "Left") + "Leg")
	ball("Hip", hip, 0.2, SKIN, stick("Leg", hip, knee, 0.16, SKIN, g))
	ball("Knee", knee, 0.18, SKIN, stick("Shin", knee, ankle, 0.14, SKIN, g))
	for t in (1, -1):
		ball("Foot", ankle + V((t * 0.07, -0.045, -0.12)), (0.16, 0.15, 0.48), TIP, g, Matrix.Rotation(t * -0.3, 4, "Y"))
for s in () if FLEA1 else (1, -1):
	hip, knee, hock, ankle = (V((s * x, y, z)) for x, y, z in ((0.32, 1.22, -0.61), (0.46, 0.8, -0.91), (0.49, 0.85, -0.49), (0.52, 0.12, -0.64)))
	g = group(("Right" if s > 0 else "Left") + "Leg")
	leg = stick("Leg", hip, knee, 0.2, SKIN, g)
	ball("Thigh", (0, 0, 0), ((knee - hip).length * 1.3, 0.38, 0.38), SKIN, leg, leg["cf"] @ Matrix.Translation((-0.06, 0, 0)), "Round")  # thickest near the hip
	shin = stick("Shin", knee, hock, 0.18, SKIN, g)
	ball("Calf", (0, 0, 0), ((hock - knee).length * 1.15, 0.26, 0.26), SKIN, shin, Matrix.Translation((0, -0.02, 0)) @ shin["cf"] @ Matrix.Translation((-0.06, 0, 0)), "Round")
	ball("Knee", knee, 0.21, SKIN, shin)
	ball("Hock", hock, 0.21, SKIN, shin)
	foot = ankle - V((0, 0.03, 0))
	stick("Foot", hock, foot, 0.279, SKIN, g)["piece"] = "Shank"
	# it's a Foot, as BugAnim turns a Foot where the shin ends: bone and toes move as one
	for t in (1, -1):
		splay = Matrix.Translation(ankle) @ Matrix.Rotation(t * -0.22, 4, "Y")
		ball("Foot", (0, 0, 0), (0.17, 0.15, 0.44), TIP, g, splay @ Matrix.Translation((t * 0.05, -0.045, -0.13)), "Round")
		ball("Foot", (0, 0, 0), (0.13, 0.11, 0.3), TIP, g, splay @ Matrix.Translation((t * 0.05, -0.065, -0.4)), "Round")

save("Flea1" if FLEA1 else "Flea Shell" if SHELL else "Flea", {"Body": 1, "Head": 1, "Mouth": 1, "Eye": 2, "Pupil": 2, "Right Eyelid": 1, "Left Eyelid": 1, "Right Jaw": 0 if FLEA1 else 1, "Left Jaw": 0 if FLEA1 else 1, "Antenna": 1 if FLEA1 else 0, "Arm": 3, "Forearm": 3, "WeaponArm": 1, "WeaponForearm": 1,
	"Leg": 2, "Shin": 2, "Foot": 4 if FLEA1 else 10}, 3.9, MESH_IDS, "generic")
if FLEA1:
	rbxmx(os.path.join(MODELS, "..", "..", "src", "shared", "Models", "Bugs"), "Flea", SHARED_IDS | {k: v or STANDINS[k] for k, v in MESH_IDS.items()}, "generic")
