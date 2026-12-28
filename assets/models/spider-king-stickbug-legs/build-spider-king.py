# Builds the Spider King in the big bugs' style (Rafa, 2026-12-27): Mereum's build but thicker and a little taller, long top arms like the Roach's, four legs under him like the Stickbug's.
# Two versions, each with a spider's eight limbs (Rafa, the same day): four arms and four legs, or, with six, six arms and two legs. Four eyes, muscular, no clothes for now. His colors are from Rafa's picture (sculpt-spider-king.py): ash pale, gold eyes, and red, here for his abdomen.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --python-exit-code 1 -P tools/build-spider-king.py [-- six]
#   ->  assets/models/spider-king/, or spider-king-six-arms/: meshes/<piece>.obj, Spider King.blend, sheet.png (front, left, three-quarter, back),
#       Spider King.rbxmx (once MESH_IDS is filled: import each .obj with Studio's 3D Importer, copy each MeshPart's MeshId here, run this again)
# As big as Mereum is in build-mereum.py, whose head's top is at 10.65 studs.
import os, sys
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from beeparts import eye_molds, eyes, foot
from bugparts import Matrix, V, ball, blend, egg, group, hand, hang, limb, mold, molded, np, parts, save, stick, torso

SIX = "six" in sys.argv[sys.argv.index("--"):] if "--" in sys.argv else False
SKIN, LID, RED = (170, 163, 176), (78, 54, 96), (122, 26, 32)
GOLD, BLACK = (240, 180, 50), (8, 6, 10)
MESH_IDS = {"Body": "", "Tail": "", "Head": "", "UpperArm": "", "RightForearm": "", "LeftForearm": "",
	# the bees' own eyes and foot, already uploaded (build-bumblebee.py)
	"Round": "rbxassetid://81970724207068", "Eyelid": "rbxassetid://84660014598646", "Foot": "rbxassetid://139683412499775"}

# --- body: a broad chest over a narrower waist, thick front to back. Each line: (height, value), bottom to top
WIDE = [(4.3, 0.95), (5.2, 1.12), (6.3, 1.12), (7.5, 1.42), (8.8, 1.85), (9.5, 1.85), (10.35, 1.5)]
FRONT = [(4.3, -0.6), (5.2, -0.74), (6.3, -0.76), (7.5, -0.9), (8.15, -1.08), (8.8, -1.22), (9.5, -1.05), (10.35, -0.6)]
BACK = [(4.3, 0.6), (5.2, 0.75), (6.3, 0.72), (7.5, 0.9), (8.8, 1.08), (9.5, 1.0), (10.35, 0.7)]
trunk = torso(WIDE, FRONT, BACK, 10.35, 9.0, 5.2, 4.3)


def body(p, step):  # muscular as a bug is: a split chest plate over a belly in folds, not a man's chest
	x, y, z = abs(p[0]), p[1], p[2]
	d, cut = trunk(p, step), lambda off, wide: np.exp(-(off / wide) ** 2)
	front = np.clip((0.1 - z) / 0.5, 0, 1)
	d = d + front * (0.13 * cut(y - 8.0 - 0.28 * x, 0.1) + 0.1 * sum(cut(y - f - 0.1 * x, 0.085) for f in (7.25, 6.55, 5.85)) + 0.1 * cut(x, 0.09) * np.clip((y - 7.9) / 0.3, 0, 1))
	d = d + np.clip((z - 0.2) / 0.4, 0, 1) * 0.12 * cut(x, 0.14) * np.clip((y - 5.5) / 0.5, 0, 1)  # his spine
	return blend(d, limb((x, y, z), (0.0, 10.3, 0.1), (1.5, 9.55, 0.05), 0.42, 0.42), 0.3)  # neck to shoulder


mold("Body", (-2.4, 4.0, -1.7), (2.4, 11.0, 1.5), 0.05, body, 2200, 2)
molded("Body", "Body", SKIN)
HIPS = V((0, 5.0, 0))  # what the back legs hang from, as the Stickbug's do from its tail: here a spider's round abdomen
def tail(p, step):  # its rings are shallow, as the Roach's
	x, y, z = p
	d = egg((x, y - 0.12 * (z - 2), z), (0, 0.1, 2.35), (1.3, 1.15, 1.95))
	d = d + 0.07 * sum(np.exp(-((z + 0.25 * y - at) / 0.09) ** 2) for at in (2.1, 2.85, 3.55))
	return blend(d, limb(p, (0, 0.05, 0.3), (0, 0.05, 1.2), 0.62, 0.75), 0.25)


mold("Tail", (-1.7, -1.6, -0.6), (1.7, 1.8, 4.7), 0.06, tail, 1100, 2)
molded("Tail", "Tail", RED, frame=Matrix.Translation(HIPS) @ Matrix.Rotation(0.22 if SIX else 0, 4, "X"), scale=(1.12, 1.12, 0.74))  # round, as a spider's

# --- head: a tall skull down to a narrow chin
eye_molds()
HEAD = V((0, 11.0, -0.45))
skull = lambda p, step: blend(egg(p, (0, 0.05, 0), (0.98, 0.9, 0.86)), egg(p, (0, -0.55, -0.22), (0.5, 0.52, 0.52)), 0.4)
mold("Head", (-1.3, -1.4, -1.2), (1.3, 1.3, 1.2), 0.05, skull, 500, 2)
head = molded("Head", "Head", SKIN, frame=Matrix.Translation(HEAD))
eyes(HEAD + V((0, -0.08, -0.68)), 0.35, LID, head, 1.15)
eyes(HEAD + V((0, 0.42, -0.6)), 0.63, LID, head, 0.72)
for it in parts:
	if it["name"] == "Eye":
		it["color"] = GOLD
ball("Mouth", HEAD + V((0, -0.62, -0.76)), (0.42, 0.06, 0.14), BLACK, head)

# --- arms, each in one piece with its hand; the top pair long. The lower pair are the same meshes, smaller
UPPER, LOWER = 3.1, 3.7
mold("UpperArm", (-0.9, -3.6, -0.9), (0.9, 0.8, 0.9), 0.055, lambda p, step: blend(blend(limb(p, (0, 0, 0), (0, -UPPER, 0), 0.33, 0.25), egg(p, (0, -0.15, 0), (0.5, 0.66, 0.52)), 0.3),
	np.minimum(egg(p, (0, -1.75, -0.1), (0.33, 0.85, 0.32)), egg(p, (0, -1.5, 0.12), (0.34, 0.9, 0.31))), 0.2), 260, 2)
for side, thumb in (("Right", -1), ("Left", 1)):
	mold(side + "Forearm", (-1.3, -5.4, -0.9), (1.3, 0.7, 1.4), 0.045, lambda p, step: blend(blend(limb(p, (0, 0, 0), (0, -LOWER, 0), 0.28, 0.2), egg(p, (0, -0.85, 0), (0.37, 1.05, 0.36)), 0.3), hand(p, -LOWER, 0.78, thumb, 0.35), 0.2), 520, 1)


def arm(name, side, main, shoulder, elbow, wrist, size=1):  # elbow and wrist: which way they are; the meshes say how far
	s = 1 if side == "Right" else -1
	shoulder, elbow, wrist = (V((s * x, y, z)) for x, y, z in (shoulder, elbow, wrist))
	elbow = shoulder + (elbow - shoulder).normalized() * UPPER * size
	assert (elbow - shoulder).cross(wrist - elbow).x > 0, "the elbow folds forward (BugAnim bends it the way it's bent at rest)"
	g = group(name)
	molded("WeaponArm" if main else "Arm", "UpperArm", SKIN, g, hang(shoulder, elbow), (size,) * 3)
	molded("WeaponForearm" if main else "Forearm", side + "Forearm", SKIN, g, hang(elbow, wrist) @ Matrix.Rotation(s * -1.1, 4, "Y"), (size,) * 3)  # thumbs forward


foot()
for side, s in (("Right", 1), ("Left", -1)):
	arm(side + "Arm", side, s > 0, (1.72, 9.3, 0), (3.75, 7.0, 0.3), (4.55, 3.7, -0.85))
	if SIX:
		arm(side + "MiddleArm", side, False, (1.4, 8.05, 0), (2.9, 6.05, 0.3), (3.45, 3.7, -0.65), 0.8)
		arm(side + "LowerArm", side, False, (1.05, 6.85, 0), (1.95, 5.2, 0.25), (2.3, 3.3, -0.4), 0.64)
		legs = (("", ((0.62, 4.9, 0.1), (0.8, 2.7, -0.3), (0.88, 0.35, 0.1))),)
	else:
		arm(side + "LowerArm", side, False, (1.25, 7.7, 0), (2.3, 5.95, 0.25), (2.75, 3.9, -0.45), 0.72)
		# Legs as the Stickbug's: the knee forward of the hip, the foot under the knee; thighs as long as each other, and shins, and the hips level (Walk.gaits.stickbug)
		legs = (("Front", ((0.55, 4.9, -0.2), (0.8, 2.7, -1.15), (0.9, 0.35, -1.0))), ("Back", ((0.75, 4.9, 1.75), (1.2, 2.7, 0.88), (1.35, 0.35, 0.98))))
	thick = 1.2 if SIX else 1
	for end, points in legs:
		g = group(side + end + "Leg")
		hip, knee, ankle = (V((s * x, y, z)) for x, y, z in points)
		ball("Hip", hip, 0.7 * thick, SKIN, stick("Leg", hip, knee, 0.56 * thick, SKIN, g))
		shin = stick("Shin", knee, ankle, 0.5 * thick, SKIN, g)
		ball("Knee", knee, 0.68 * thick, SKIN, shin)
		ball("Ankle", ankle, 0.5 * thick, SKIN, shin)
		molded("Foot", "Foot", SKIN, g, Matrix.Translation(V((ankle.x, 0.19, ankle.z - 0.3))), (1.05, 0.95, 1.3))

legs = 2 if SIX else 4
save("Spider King Six Arms" if SIX else "Spider King", {"Body": 1, "Tail": 1, "Head": 1, "Mouth": 1, "Eye": 4, "Pupil": 4, "Right Eyelid": 2, "Left Eyelid": 2, "Arm": 7 - legs, "Forearm": 7 - legs, "WeaponArm": 1,
	"WeaponForearm": 1, "Leg": legs, "Shin": legs, "Foot": legs}, 12.4, MESH_IDS, "roach" if SIX else "stickbug")
