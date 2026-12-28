# Builds the Spider King in the big bugs' style (Rafa, 2026-12-27): Mereum's build but thicker and a little taller, long top arms like the Roach's, and the Beetle's rump on thick bent legs.
# Six arms and two legs make a spider's eight limbs. Five eyes, muscular, no clothes for now. His colors are from Rafa's picture (sculpt-spider-king.py): ash pale, gold eyes, and red, here for his abdomen.
# Reshaped to Rafa's lines on 2026-12-28 (longer legs, a slim waist, a head square at its upper sides, round shoulders). The four-armed, four-legged ones are kept with their script in assets/models/spider-king.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --python-exit-code 1 -P tools/build-spider-king.py [-- bare]
#   bare: no abdomen, just the Beetle's rump
#   ->  assets/models/spider-king-six-arms/, or spider-king-six-arms-no-abdomen/: meshes/<piece>.obj, Spider King.blend, sheet.png (front, left, three-quarter, back),
#       Spider King.rbxmx (once MESH_IDS is filled: import each .obj with Studio's 3D Importer, copy each MeshPart's MeshId here, run this again)
# About as many triangles as a PlayStation 2 boss, some 4,000 (Rafa, 2026-12-28): the last number but one in each mold() is its share
# As big as Mereum is in build-mereum.py, whose head's top is at 10.65 studs.
import math, os, sys
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mathutils.bvhtree import BVHTree
from bugparts import Matrix, V, ball, blend, cut, egg, group, hand, hang, limb, mold, molded, molds, np, save, stick, torso

BARE = "bare" in sys.argv
SKIN, RED = (170, 163, 176), (122, 26, 32)
GOLD, FANG, BLACK = (240, 180, 50), (48, 34, 52), (8, 6, 10)
MESH_IDS = {"Body": "", "Head": "", "Almond": "", "Mandible": "", "MandibleTip": "", "Pincer": "", "UpperArm": "", "RightForearm": "", "LeftForearm": "",}
if not BARE:
	MESH_IDS["Tail"] = ""

# --- body: a broad chest over a narrower waist, thick front to back. Each line: (height, value), bottom to top
# Below the chest, a slim waist, then the Beetle's rump
WIDE = [(4.55, 1.08), (5.3, 1.14), (6.1, 1.06), (6.8, 1.14), (7.6, 1.42), (8.8, 1.85), (9.5, 1.8), (10.35, 1.3)]
FRONT = [(4.55, 0.12), (4.65, -0.35), (4.85, -0.68), (5.1, -0.85), (5.5, -0.9), (6.2, -0.83), (6.9, -0.88), (7.5, -0.95), (8.15, -1.08), (8.8, -1.22), (9.5, -1.05), (10.35, -0.6)]
# Traced from the lines Rafa drew on his side view (2026-12-28): a full upper back, in at the waist, a small rump
BACK = [(4.55, 0.12), (4.62, 0.42), (4.75, 0.66), (4.97, 0.91), (5.4, 1.08), (5.95, 1.1), (6.3, 0.98), (6.9, 0.92), (7.5, 0.94), (7.9, 1.06), (8.3, 1.23), (8.85, 1.34), (9.3, 1.28), (9.6, 1.18), (10.03, 0.9), (10.35, 0.5)]
SOCKET = (1.86, 9.33, 0.42)  # set back, for a straight posture (Rafa)
trunk = torso(WIDE, FRONT, BACK, 10.35, 9.0, 5.4, 4.55)


def body(p, step):  # muscular as a bug is: a split chest plate over a belly in folds, not a man's chest
	x, y, z = abs(p[0]), p[1], p[2]
	d, cut = trunk(p, step), lambda off, wide: np.exp(-(off / wide) ** 2)
	front = np.clip((0.1 - z) / 0.5, 0, 1)
	d = d + front * (0.13 * cut(y - 8.0 - 0.28 * x, 0.1) + 0.1 * sum(cut(y - f - 0.1 * x, 0.085) for f in (7.25, 6.55, 5.85)) + 0.1 * cut(x, 0.09) * np.clip((y - 7.9) / 0.3, 0, 1))
	d = d + np.clip((z - 0.2) / 0.4, 0, 1) * 0.12 * cut(x, 0.14) * np.clip((y - 6.6) / 0.5, 0, 1)  # his spine
	d = blend(d, limb((x, y, z), (0.0, 9.9, 0.05), (1.4, 9.4, 0.35), 0.42, 0.36), 0.3)  # neck to shoulder
	d = blend(d, limb((x, y, z), (0, 9.7, 0.0), (0, 11.0, -0.2), 0.52, 0.42), 0.18)  # his neck, up into his skull (Rafa's yellow line)
	return blend(d, egg((x, y, z), SOCKET, (0.7, 0.74, 0.68)), 0.22)  # round shoulders; the second arm on a side comes out just in front, where Rafa circled


mold("Body", (-2.9, 4.2, -1.7), (2.9, 11.8, 1.7), 0.05, body, 480, 2)
molded("Body", "Body", SKIN)


def tail(p, step):  # its rings are shallow, as the Roach's
	x, y, z = p
	d = egg((x, y - 0.12 * (z - 2), z), (0, 0.1, 2.35), (1.3, 1.15, 1.95))
	d = d + 0.07 * sum(np.exp(-((z + 0.25 * y - at) / 0.09) ** 2) for at in (2.1, 2.85, 3.55))
	return blend(d, limb(p, (0, 0.05, 0.3), (0, 0.05, 1.2), 0.62, 0.75), 0.25)


if not BARE:
	mold("Tail", (-1.7, -1.6, -0.6), (1.7, 1.8, 4.7), 0.06, tail, 180, 2)
	molded("Tail", "Tail", RED, frame=Matrix.Translation((0, 5.6, 0.25)), scale=(1.12, 1.12, 0.74))  # round, as a spider's

# --- head, measured off Rafa's picture (2026-12-28): a skull taller than wide, five gold eyes sunk in it, the middle one biggest, and under them a long blank wedge of a face with a small flat mouth. All one color: the dark in the picture is only shading
HEAD = V((0, 11.2, -0.45))
# Its side is traced from Rafa's red line (2026-12-28): a lower crown, and the back of it tucked in over his neck
dome = torso([(-1.35, 0.42), (-1.0, 0.54), (-0.6, 0.72), (-0.2, 0.87), (0.1, 0.92), (0.7, 0.88), (1.28, 0.8)],
	[(-1.35, -0.72), (-1.0, -0.85), (-0.5, -0.93), (0, -0.95), (0.5, -0.95), (0.76, -0.91), (1.0, -0.8), (1.18, -0.66), (1.28, -0.5)],
	[(-1.35, -0.4), (-1.1, -0.25), (-0.95, 0.05), (-0.75, 0.3), (-0.45, 0.5), (-0.25, 0.72), (0, 0.84), (0.35, 0.92), (0.65, 0.93), (0.9, 0.85), (1.1, 0.67), (1.28, 0.4)], 1.28, 0.8, -1.1, -1.37)
EYES = [(0, 0, 0.155, 0.4), (0.42, -0.01, 0.13, 0.31), (0.78, -0.05, 0.1, 0.22)]  # round his face, up, half as wide, half as tall
ROUND = 0.95  # studs round his face to a radian


def skull(p, step):
	x, y, z = abs(p[0]), p[1], p[2]
	planed = np.interp(y, (-1.0, -0.3), (0.12, 0.4)) * x - 0.92 * z - np.interp(y, (-1.35, -0.9, -0.3, 0.5, 1.28), (0.7, 0.8, 0.88, 0.98, 1.2))  # two planes meet down the middle of his face, flatter at his mouth
	return -blend(-dome(p, step), -planed, 0.06)


def face(p, step):  # his skull with his eyes sunk in it, each in a raised rim of his own skin drawn out to long points
	x, y, z = abs(p[0]), p[1], p[2]
	u = ROUND * np.arctan2(x, 0.2 - z)
	almond = lambda at, up, wide, tall: abs(u - at) - wide * (1 - np.clip(abs(y - up) / tall, 0, 1) ** 2) + 0.6 * np.clip(abs(y - up) - tall, 0, 9)
	point = lambda at, up, wide, tall: abs(u - at) - wide * (1 - np.clip(abs(y - up) / tall, 0, 1)) + 0.6 * np.clip(abs(y - up) - tall, 0, 9)
	holes = np.minimum.reduce([almond(*eye) for eye in EYES])
	rims = np.minimum.reduce([np.minimum(almond(a, b, w + 0.1, h * 1.2), point(a, b, w * 0.95, h * 2)) for a, b, w, h in EYES])
	raised = 0.07 * np.clip(-rims / 0.05, 0, 1) * np.clip(np.minimum(1.15 - y, y + 1.25) / 0.2, 0, 1)  # none at the very ends, where torso() is no true distance
	d = skull(p, step)
	return np.maximum(d - raised, np.minimum(-holes, d + 0.06))


mold("Head", (-1.5, -2.0, -1.8), (1.5, 2.6, 1.8), 0.03, face, 660, 1)
head = molded("Head", "Head", SKIN, frame=Matrix.Translation(HEAD))
# An almond, pointed above and below: an eye
AROUND, UP = 6, 6
rings = [(0.5 * math.sin(math.pi * i / UP) ** 1.5, -0.5 * math.cos(math.pi * i / UP)) for i in range(1, UP)]
verts = [V((w * math.cos(a), y, w * math.sin(a))) for w, y in rings for a in (k * math.tau / AROUND for k in range(AROUND))] + [V((0, -0.5, 0)), V((0, 0.5, 0))]
faces = []
for k in range(AROUND):
	n, last = (k + 1) % AROUND, (UP - 2) * AROUND
	faces += [[last + AROUND, n, k], [last + AROUND + 1, last + k, last + n]] + [[i + k, i + n, i + AROUND + n, i + AROUND + k] for i in range(0, last, AROUND)]
cut("Almond", verts, faces, math.inf)
skin, sides, middle, _ = molds["Head"]
front = BVHTree.FromPolygons([v + middle for v in skin], sides)
for a, y, wide, tall in EYES:
	for s in (1, -1) if a else (1,):
		way = V((s * math.sin(a / ROUND), 0, -math.cos(a / ROUND)))
		at, out, _, _ = front.ray_cast(V((0, y, 0.2)), way)
		back = -way
		up = V((0, 1, 0))
		frame = Matrix((up.cross(back), up, back)).transposed().to_4x4()
		molded("Eye", "Almond", GOLD, head, Matrix.Translation(HEAD + at) @ frame, (wide * 2.3, tall * 2.1, 0.2))
		molded("Pupil", "Almond", BLACK, head, Matrix.Translation(HEAD + at + way * 0.02) @ frame, (wide * 0.4, tall * 1.6, 0.2))  # a thin slit
at, _, _, _ = front.ray_cast(V((0, -1.08, -3)), V((0, 0, 1)))
ball("Mouth", HEAD + at, (0.42, 0.05, 0.12), BLACK, head)
# His mandibles, measured off Rafa's red lines (2026-12-28), three pieces each: a rounded block from the corner of his jaw, pointing forward and a little down; a second one
# bent inward from its end, across his mouth; and a pincer on that, the two nearly meeting in the middle.
# Each piece lies down its own -Y and is the same on both sides of its Z, so one mesh makes both
def block(long, wide, deep, root, tip):  # between an egg and a box; root, tip: how thick its ends are
	def f(p, step):
		x, y, z = p
		thick = np.interp(y, (-long, 0), (tip, root))
		return ((abs(x / (wide * thick)) ** 2.9 + abs((y + long / 2) / (long * 0.56)) ** 2.9 + abs(z / (deep * thick)) ** 2.9) ** (1 / 2.9) - 1) * min(wide, deep)
	return f


def pincer(p, step):
	hook = [(0, 0.08), (-0.01, -0.09), (0.02, -0.19), (0.08, -0.28)]
	return np.minimum.reduce([limb(p, (*a, 0), (*b, 0), 0.125 - 0.036 * i, 0.089 - 0.036 * i) for i, (a, b) in enumerate(zip(hook, hook[1:]))])


def along(root, tip, x):  # a frame at root, its -Y to the tip and its X as near x as can be
	up = (root - tip).normalized()
	x = (x - up * x.dot(up)).normalized()
	return Matrix.Translation(HEAD + root) @ Matrix((x, up, x.cross(up))).transposed().to_4x4()


mold("Mandible", (-0.5, -1.1, -0.5), (0.5, 0.3, 0.5), 0.035, block(0.84, 0.29, 0.32, 1.04, 0.86), 64, 2)
mold("MandibleTip", (-0.45, -0.8, -0.45), (0.45, 0.3, 0.45), 0.03, block(0.48, 0.29, 0.23, 0.84, 1), 48, 2)
mold("Pincer", (-0.3, -0.5, -0.3), (0.3, 0.4, 0.3), 0.015, pincer, 28, 2)
for side, s in (("Right", 1), ("Left", -1)):
	jaw, bend, end = V((s * 0.72, -0.79, -0.21)), V((s * 0.66, -0.96, -1.0)), V((s * 0.21, -1.05, -1.16))
	base = molded(side + " Mandible", "Mandible", SKIN, head, along(jaw, V((s * 0.55, -1.02, -0.99)), V((s, 0, 0))))
	tip = molded(side + " Mandible Tip", "MandibleTip", SKIN, base, along(bend, end, V((0, 1, 0))))
	molded("Pincer", "Pincer", FANG, tip, along(end + V((s * 0.02, 0, -0.04)), V((s * 0.06, -1.03, -1.42)), V((-s * 0.5, 1, 0))))

# --- arms, each in one piece with its hand; the top pair long. The lower pair are the same meshes, smaller
UPPER, LOWER = 3.1, 3.7
mold("UpperArm", (-0.9, -3.6, -0.9), (0.9, 0.8, 0.9), 0.055, lambda p, step: blend(blend(limb(p, (0, 0, 0), (0, -UPPER, 0), 0.33, 0.25), egg(p, (0, -0.35, 0), (0.6, 0.95, 0.58)), 0.35),
	np.minimum(egg(p, (0, -1.75, -0.1), (0.33, 0.85, 0.32)), egg(p, (0, -1.5, 0.12), (0.34, 0.9, 0.31))), 0.2), 76, 2)
for side, thumb in (("Right", -1), ("Left", 1)):
	mold(side + "Forearm", (-1.3, -5.4, -0.9), (1.3, 0.7, 1.4), 0.045, lambda p, step: blend(blend(limb(p, (0, 0, 0), (0, -LOWER, 0), 0.28, 0.2), egg(p, (0, -0.85, 0), (0.37, 1.05, 0.36)), 0.3), hand(p, -LOWER, 0.78, thumb, 0.35), 0.2), 144, 1)


def arm(name, side, main, shoulder, elbow, wrist, size=1):  # elbow and wrist: which way they are; the meshes say how far
	s = 1 if side == "Right" else -1
	shoulder, elbow, wrist = (V((s * x, y, z)) for x, y, z in (shoulder, elbow, wrist))
	elbow = shoulder + (elbow - shoulder).normalized() * UPPER * size
	assert (elbow - shoulder).cross(wrist - elbow).x > 0, "the elbow folds forward (BugAnim bends it the way it's bent at rest)"
	g = group(name)
	molded("WeaponArm" if main else "Arm", "UpperArm", SKIN, g, hang(shoulder, elbow), (size,) * 3)
	molded("WeaponForearm" if main else "Forearm", side + "Forearm", SKIN, g, hang(elbow, wrist) @ Matrix.Rotation(s * -1.1, 4, "Y"), (size,) * 3)  # thumbs forward


for side, s in (("Right", 1), ("Left", -1)):
	# The top two on each side share a socket (Rafa), spread in a V from it
	arm(side + "Arm", side, s > 0, SOCKET, (4.25, 7.5, 0.62), (5.1, 4.2, -0.35))
	arm(side + "MiddleArm", side, False, (1.62, 8.8, -0.36), (2.95, 6.55, -0.2), (3.6, 3.7, -1.1), 0.85)
	arm(side + "LowerArm", side, False, (1.15, 7.0, 0), (2.0, 5.25, 0.25), (2.35, 3.45, -0.4), 0.64)
	# Legs as the Beetle's: the knee forward of the hip, the foot back under it
	g, thick = group(side + "Leg"), 1.06
	hip, knee, ankle = V((s * 0.64, 5.2, 0.15)), V((s * 0.92, 2.85, -0.65)), V((s * 0.97, 0.45, 0.15))
	ball("Hip", hip, thick, SKIN, stick("Leg", hip, knee, 0.98 * thick, SKIN, g))
	shin = stick("Shin", knee, ankle, 0.88 * thick, SKIN, g)
	ball("Knee", knee, 1.03 * thick, SKIN, shin)
	ball("Ankle", ankle, 0.88 * thick, SKIN, shin)
	for t in (1, -1):  # two round toes, twice as long as the Beetle's (Rafa)
		turn, long = Matrix.Rotation(t * -0.24 - s * 0.17, 4, "Y"), 1.4 * thick  # each foot turned out, or his inner toes meet
		heel = V((ankle.x + t * 0.3 * thick, 0.3 * thick, ankle.z - 0.25)) + turn.to_3x3() @ V((0, 0, long / 2))
		ball("Foot", heel + turn.to_3x3() @ V((0, 0, -long)), (0.66 * thick, 0.6 * thick, 2 * long), SKIN, g, turn)

save("Spider King Six Arms" + " No Abdomen" * BARE, {"Body": 1, "Tail": 0 if BARE else 1, "Head": 1, "Right Mandible": 1, "Left Mandible": 1, "Right Mandible Tip": 1, "Left Mandible Tip": 1, "Pincer": 2, "Eye": 5, "Pupil": 5, "Mouth": 1, "Arm": 5, "Forearm": 5, "WeaponArm": 1,
	"WeaponForearm": 1, "Leg": 2, "Shin": 2, "Foot": 4}, 13.5, MESH_IDS, "roach")
