# Builds the Spider King in the big bugs' style (Rafa, 2026-12-27): Mereum's build but thicker and a little taller, long top arms like the Roach's, and the Beetle's lower body: wide round hips on thick bent legs, with a spider's round abdomen behind.
# Two versions, each with a spider's eight limbs (Rafa, the same day): four arms and four legs, or, with six, six arms and two legs. Four eyes, muscular, no clothes for now. His colors are from Rafa's picture (sculpt-spider-king.py): ash pale, gold eyes, and red, here for his abdomen.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --python-exit-code 1 -P tools/build-spider-king.py [-- six] [bare]
#   six: six arms and two legs. bare: no abdomen, just the Beetle's hips
#   ->  assets/models/spider-king/, with -six-arms and -no-abdomen added to its name for those: meshes/<piece>.obj, Spider King.blend, sheet.png (front, left, three-quarter, back),
#       Spider King.rbxmx (once MESH_IDS is filled: import each .obj with Studio's 3D Importer, copy each MeshPart's MeshId here, run this again)
# As big as Mereum is in build-mereum.py, whose head's top is at 10.65 studs.
import os, sys
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from beeparts import eye_molds, eyes
from bugparts import Matrix, V, ball, blend, egg, group, hand, hang, limb, mold, molded, np, parts, save, stick, torso

SIX, BARE = "six" in sys.argv, "bare" in sys.argv
SKIN, LID, RED = (170, 163, 176), (78, 54, 96), (122, 26, 32)
GOLD, BLACK = (240, 180, 50), (8, 6, 10)
MESH_IDS = {"Body": "", "Head": "", "UpperArm": "", "RightForearm": "", "LeftForearm": "",
	# the bees' own eyes, already uploaded (build-bumblebee.py)
	"Round": "rbxassetid://81970724207068", "Eyelid": "rbxassetid://84660014598646"}
if not BARE:
	MESH_IDS["Tail"] = ""

# --- body: a broad chest over a narrower waist, thick front to back. Each line: (height, value), bottom to top
# Below the chest it's the Beetle's: hardly a waist, wide hips, out into the butt and round under
WIDE = [(3.7, 1.32), (4.6, 1.42), (5.6, 1.42), (6.4, 1.36), (7.5, 1.5), (8.8, 1.85), (9.5, 1.85), (10.35, 1.5)]
FRONT = [(3.7, 0.15), (3.8, -0.35), (3.95, -0.7), (4.2, -1.0), (4.6, -1.12), (5.6, -1.12), (6.4, -1.05), (7.5, -1.02), (8.15, -1.08), (8.8, -1.22), (9.5, -1.05), (10.35, -0.6)]
BACK = [(3.7, 0.15), (3.8, 0.75), (4.0, 1.2), (4.3, 1.47), (4.7, 1.56), (5.2, 1.44), (5.8, 1.22), (6.3, 1.1), (7.5, 1.05), (8.8, 1.08), (9.5, 1.0), (10.35, 0.7)]
trunk = torso(WIDE, FRONT, BACK, 10.35, 9.0, 4.6, 3.7)


def body(p, step):  # muscular as a bug is: a split chest plate over a belly in folds, not a man's chest
	x, y, z = abs(p[0]), p[1], p[2]
	d, cut = trunk(p, step), lambda off, wide: np.exp(-(off / wide) ** 2)
	front = np.clip((0.1 - z) / 0.5, 0, 1)
	d = d + front * (0.13 * cut(y - 8.0 - 0.28 * x, 0.1) + 0.1 * sum(cut(y - f - 0.1 * x, 0.085) for f in (7.25, 6.55, 5.85)) + 0.1 * cut(x, 0.09) * np.clip((y - 7.9) / 0.3, 0, 1))
	d = d + np.clip((z - 0.2) / 0.4, 0, 1) * 0.12 * cut(x, 0.14) * np.clip((y - 6.2) / 0.5, 0, 1)  # his spine
	return blend(d, limb((x, y, z), (0.0, 10.3, 0.1), (1.5, 9.55, 0.05), 0.42, 0.42), 0.3)  # neck to shoulder


mold("Body", (-2.4, 3.4, -1.7), (2.4, 11.0, 1.9), 0.05, body, 2200, 2)
molded("Body", "Body", SKIN)


def tail(p, step):  # its rings are shallow, as the Roach's
	x, y, z = p
	d = egg((x, y - 0.12 * (z - 2), z), (0, 0.1, 2.35), (1.3, 1.15, 1.95))
	d = d + 0.07 * sum(np.exp(-((z + 0.25 * y - at) / 0.09) ** 2) for at in (2.1, 2.85, 3.55))
	return blend(d, limb(p, (0, 0.05, 0.3), (0, 0.05, 1.2), 0.62, 0.75), 0.25)


if not BARE:
	mold("Tail", (-1.7, -1.6, -0.6), (1.7, 1.8, 4.7), 0.06, tail, 1100, 2)
	molded("Tail", "Tail", RED, frame=Matrix.Translation((0, 5.0, 0.5)), scale=(1.12, 1.12, 0.74))  # round, as a spider's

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


for side, s in (("Right", 1), ("Left", -1)):
	SOCKET = (1.72, 9.3, 0)
	if SIX:  # the top two on each side share a socket (Rafa), spread in a V from it
		arm(side + "Arm", side, s > 0, SOCKET, (4.1, 7.5, 0.3), (5.0, 4.2, -0.85))
		arm(side + "MiddleArm", side, False, SOCKET, (2.95, 7.0, 0.3), (3.6, 4.0, -0.65), 0.85)
		arm(side + "LowerArm", side, False, (1.3, 6.85, 0), (2.15, 5.1, 0.25), (2.45, 3.3, -0.4), 0.64)
	else:
		arm(side + "Arm", side, s > 0, SOCKET, (3.75, 7.0, 0.3), (4.55, 3.7, -0.85))
		arm(side + "LowerArm", side, False, (1.4, 7.75, 0), (2.6, 6.05, 0.25), (3.1, 3.9, -0.45), 0.72)
	# Legs as the Beetle's, all bent alike: the knee forward of the hip, the foot back under it. Alone, a leg is thicker
	thick, places = (1.18, (("", 0.8, 0.2),)) if SIX else (1, (("Front", 0.7, -0.45), ("Back", 0.85, 0.95)))
	for end, x, z in places:
		g = group(side + end + "Leg")
		hip, knee, ankle = V((s * x, 4.35, z)), V((s * (x + 0.32), 2.45, z - 0.7)), V((s * (x + 0.37), 0.5, z))
		ball("Hip", hip, thick, SKIN, stick("Leg", hip, knee, 0.98 * thick, SKIN, g))
		shin = stick("Shin", knee, ankle, 0.88 * thick, SKIN, g)
		ball("Knee", knee, 1.03 * thick, SKIN, shin)
		ball("Ankle", ankle, 0.88 * thick, SKIN, shin)
		for t in (1, -1):  # two round toes
			ball("Foot", V((ankle.x + t * 0.3 * thick, 0.3 * thick, ankle.z - 0.25)), V((0.66, 0.6, 1.4)) * thick, SKIN, g, Matrix.Rotation(t * -0.3, 4, "Y"))

legs = 2 if SIX else 4
save("Spider King" + " Six Arms" * SIX + " No Abdomen" * BARE, {"Body": 1, "Tail": 0 if BARE else 1, "Head": 1, "Mouth": 1, "Eye": 4, "Pupil": 4, "Right Eyelid": 2, "Left Eyelid": 2, "Arm": 7 - legs, "Forearm": 7 - legs, "WeaponArm": 1,
	"WeaponForearm": 1, "Leg": legs, "Shin": legs, "Foot": legs * 2}, 12.4, MESH_IDS, "roach" if SIX else "beetle")
