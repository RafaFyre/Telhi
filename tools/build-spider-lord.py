# Builds the Spider Lord, a miniboss (Rafa, 2026-12-28): the Spider King's six-armed, two-legged body without the abdomen, in a dark maroon and black robe with an ornate web texture, PlayStation 2 style.
# His body is the Spider King in the big bugs' style (Rafa, 2026-12-27): Mereum's build but thicker and a little taller, long top arms like the Roach's, and the Beetle's rump on thick bent legs.
# Six arms and two legs make a spider's eight limbs. Five eyes, muscular, no clothes for now. His colors are from Rafa's picture (sculpt-spider-king.py): ash pale, gold eyes, and red, here for his abdomen.
# Reshaped to Rafa's lines on 2026-12-28 (longer legs, a slim waist, a head square at its upper sides, round shoulders). The four-armed, four-legged ones are kept with their script in assets/models/spider-king.
# The versions before him are in assets/models/spider-king* and spider-lord-vertical-lids, with their scripts.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --python-exit-code 1 -P tools/build-spider-lord.py [-- purple]
#   purple: his robe in deep purple instead of dark maroon, in assets/models/spider-lord-purple/
#   ->  assets/models/spider-lord/: meshes/<piece>.obj, the robe's pictures beside them, Spider Lord.blend, sheet.png (front, left, three-quarter, back),
#       src/shared/Models/Bugs/Spider Lord.rbxmx, the game's: a piece without its ID yet is a plain egg (for the real ones import each .obj with Studio's 3D Importer, copy each MeshPart's MeshId and TextureID here, run this again)
# About as many triangles as a PlayStation 2 boss, some 5,000 with his robe (Rafa, 2026-12-28): the last number but one in each mold() is its share
# As big as Mereum is in build-mereum.py, whose head's top is at 10.65 studs.
import math, os, re, sys
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bugparts
from mathutils.bvhtree import BVHTree
from bugparts import Matrix, V, ball, blend, cut, egg, even, group, hand, hang, limb, mold, molded, molds, np, painted, save, stick, torso

SKIN = (170, 163, 176)
GOLD, FANG, BLACK = (240, 180, 50), (48, 34, 52), (8, 6, 10)
MESH_IDS = {"Body": "rbxassetid://108602821647555", "Head": "rbxassetid://127323553772890", "Almond": "rbxassetid://70761202962156", "Lid": "rbxassetid://108944627661361", "Mandible": "rbxassetid://78495232653937", "MandibleTip": "rbxassetid://103232952324301", "Pincer": "rbxassetid://72968832772282", "UpperArm": "rbxassetid://89612140763101", "Forearm": "rbxassetid://109441618252480", "RightHand": "rbxassetid://95050821689256", "LeftHand": "rbxassetid://109469289885691", "RightWebHand": "rbxassetid://85555563828115", "LeftWebHand": "rbxassetid://116350729707599",
	"Robe": "rbxassetid://128248208112403", "RightSkirt": "rbxassetid://76629647955979", "LeftSkirt": "rbxassetid://120724950350641", "SkirtBack": "rbxassetid://125414812091849", "Tabard": "rbxassetid://138617493564822", "Sleeve": "rbxassetid://87202454530317", "Sash": "rbxassetid://112886194411579", "Hood": "rbxassetid://72813440899542", "Pauldron": "rbxassetid://77569576497264", "Stud": "rbxassetid://97394506518048"}
PICTURES = {"Robe": "rbxassetid://118546052292969", "Skirt": "rbxassetid://112292996010561", "Tabard": "rbxassetid://113155768729257", "Sleeve": "rbxassetid://83527943773852", "Hood": "rbxassetid://87180229824191", "Pauldron": "rbxassetid://100036617563451"}  # their uploaded TextureIDs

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


mold("Body", (-2.9, 4.2, -1.7), (2.9, 11.8, 1.7), 0.05, body, 400, 2)  # most of it is under his robe
trunk_part = molded("Body", "Body", SKIN)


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
AROUND, UP = 10, 6
rings = [(0.5 * math.sin(math.pi * i / UP) ** 1.5, -0.5 * math.cos(math.pi * i / UP)) for i in range(1, UP)]
verts = [V((w * math.cos(a), y, w * math.sin(a))) for w, y in rings for a in (k * math.tau / AROUND for k in range(AROUND))] + [V((0, -0.5, 0)), V((0, 0.5, 0))]
faces = []
for k in range(AROUND):
	n, last = (k + 1) % AROUND, (UP - 2) * AROUND
	faces += [[last + AROUND, n, k], [last + AROUND + 1, last + k, last + n]] + [[i + k, i + n, i + AROUND + n, i + AROUND + k] for i in range(0, last, AROUND)]
cut("Almond", verts, faces, math.inf)
even.add("Almond")
# The upper half of his eye's outline, from the tip down to straight across the middle, domed over the eye: a lid. Two shut an eye (Rafa's pick over one at each side), the lower one turned half round.
# A slice off its tip is a little narrower than it squashed to that height, so BugFace closes it by its Size alone and its sides tuck under the rim
verts, front_of = [], []
for d in (0.25, 0.6, 0.93, 1):
	row = []
	for q in (-1, -0.6, 0, 0.6, 1):
		out = 2 * d - d * d
		high = max(0.3, (0, 0.85, 1)[round((1 - abs(q)) * 2.2)] * min(1, 1.1 * out ** 0.75)) * (0.86 if d == 1 else 1)
		row.append(len(verts))
		verts.append(V((q * out / 2, 0.5 - d, 0.5 - high)))
	front_of.append(row)
tip = len(verts)
verts.append(V((0, 0.5, 0.2)))
rim = [tip] + [r[0] for r in front_of] + front_of[-1][1:-1] + [r[-1] for r in reversed(front_of)]
faces = [[a[i], a[i + 1], b[i + 1], b[i]] for a, b in zip(front_of, front_of[1:]) for i in range(len(a) - 1)]
faces += [[tip, a, b] for a, b in zip(front_of[0], front_of[0][1:])]
back = {k: len(verts) + i for i, k in enumerate(rim)}
verts += [V((verts[k].x, verts[k].y, 0.5)) for k in rim]
faces += [[a, b, back[b], back[a]] for a, b in zip(rim, rim[1:] + rim[:1])] + [[back[k] for k in rim]]
cut("Lid", verts, faces, math.inf)
skin, sides, middle, _ = molds["Head"]
front = BVHTree.FromPolygons([v + middle for v in skin], sides)
for a, y, wide, tall in EYES:
	for s in (1, -1) if a else (1,):
		way = V((s * math.sin(a / ROUND), 0, -math.cos(a / ROUND)))
		at, out, _, _ = front.ray_cast(V((0, y, 0.2)), way)
		back = -way
		up = V((0, 1, 0))
		frame = Matrix((up.cross(back), up, back)).transposed().to_4x4()
		which = "Secondary" if a else "Main"  # BugFace: the main eye looks where his head does, the others wander, each by itself
		molded(which + " Eye", "Almond", GOLD, head, Matrix.Translation(HEAD + at) @ frame, (wide * 2.3, tall * 2.1, 0.2))
		ball(which + " Pupil", HEAD + at + way * 0.0866, (wide * 0.4, tall * 1.6, 0.07), BLACK, head, frame)  # a thin slit; BugFace widens it to a dot
		for t in (1, -1):  # his lids, shut, clear till he blinks
			lid = molded(which + " Lid", "Lid", SKIN, head, Matrix.Translation(HEAD + at) @ frame @ Matrix.Rotation(0 if t > 0 else math.pi, 4, "Z") @ Matrix.Translation((0, tall * 0.55, -0.0625)), (wide * 2.36, tall * 1.1, 0.125))
			lid["clear"] = 1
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

# --- his robe, cut as in Rafa's first picture: open over his chest, a black band down each edge, a belt, a hood, and a long skirt split in front behind a hanging panel
CLOTH, THREAD, MARK = ((46, 15, 72), (196, 176, 226), (196, 176, 226)) if "purple" in sys.argv else ((82, 12, 23), (10, 6, 9), (138, 28, 40))  # MARK: the diamonds on the black, and round the spiders
TRIM = (22, 19, 24)
OPEN = (5.8, 7.4, 9.2, 10.4), (0.14, 0.4, 0.8, 0.78)  # height, half the width of the opening


def robe(p, step):  # his body's own surface, grown, thicker along the opening; solid, as what is inside him never shows
	x, y, z = abs(p[0]), p[1], p[2]
	edge = x - np.interp(y, *OPEN)
	d = body(p, step) - 0.1 - 0.07 * np.clip((0.3 - edge) / 0.06, 0, 1) * np.clip((0.2 - z) / 0.3, 0, 1)
	neck = np.maximum(np.hypot(x, z + 0.02) - 0.68, 9.7 - y)
	return np.maximum.reduce([d, 5.75 - y, y - 10.22, -np.maximum(edge, z), -neck])


mold("Robe", (-2.9, 5.5, -1.8), (2.9, 11.0, 1.9), 0.05, robe, 380, 2)


def skirt_at(y):  # half its width, how far it stands out in front, room for his knees as he walks, and behind
	return [np.interp(y, (0.85, 3, 5, 6), v) for v in ((2.05, 1.72, 1.38, 1.2), (2.05, 2.24, 1.5, 1.0), (1.75, 1.5, 1.42, 1.12))]


def cloth(name, rows):  # a sheet with a back to it: rows of (outer, inner) points, top to bottom
	wide = len(rows[0])
	verts = [q for side in (0, 1) for row in rows for q in (c[side] for c in row)]
	at = lambda side, i, j: side * len(rows) * wide + i * wide + j
	faces = [[at(s, i, j), at(s, i + 1, j), at(s, i + 1, j + 1), at(s, i, j + 1)] for s in (0, 1) for i in range(len(rows) - 1) for j in range(wide - 1)]
	rim = [(0, j) for j in range(wide)] + [(i, wide - 1) for i in range(1, len(rows))] + [(len(rows) - 1, j) for j in range(wide - 2, -1, -1)] + [(i, 0) for i in range(len(rows) - 2, 0, -1)]
	faces += [[at(0, *a), at(0, *b), at(1, *b), at(1, *a)] for a, b in zip(rim, rim[1:] + rim[:1])]
	cut(name, verts, faces, math.inf)


def skirt(side):
	rows = []
	for y in (6.0, 4.9, 3.0, 0.85):
		wide, front, back = skirt_at(y)
		row = []
		for j in range(11):
			a = math.radians(14 + 166 * j / 10)
			fold = 1 + (0.045 if j % 2 else -0.045) * (6 - y) / 5.15
			row.append([V((side * wide * k * math.sin(a), y, 0.07 - (front if j < 5 else back) * k * math.cos(a))) for k in (fold, fold - 0.06)])
		rows.append(row)
	return rows


cloth("RightSkirt", skirt(1))
cloth("LeftSkirt", skirt(-1))
# Inside them behind, across the seam: as he walks the two swing apart there
cloth("SkirtBack", [[[V((wide * k * math.sin(a), y, 0.07 - back * k * math.cos(a))) for k in (0.93, 0.87)] for a in (math.radians(130 + 20 * j) for j in range(6))] for y in (5.9, 4.9, 3.0, 0.9) for wide, _, back in (skirt_at(y),)])
cloth("Tabard", [[[V((x * (0.8 + 0.2 * (6 - y) / 5), y - (0.35 if not x and y < 1.5 else 0), 0.07 - skirt_at(y)[1] - out + (0.09 if x else 0.03) + 0.13 * (6 - y) / 5)) for out in (0.12, 0.05)] for x in (-0.62, 0, 0.62)] for y in (6.0, 4.6, 3.0, 1.2)])

AROUND = 8
RINGS = [(0.45, 0.52), (-0.3, 0.76), (-2.0, 1.02), (-1.9, 0.9), (-1.0, 0.45)]  # down the outside of a sleeve, and back up its inside
verts = [V((r * math.sin(a), y, r * math.cos(a))) for y, r in RINGS for a in (k * math.tau / AROUND for k in range(AROUND))] + [V((0, 0.74, 0)), V((0, -1.0, 0))]
faces = [[i * AROUND + k, i * AROUND + (k + 1) % AROUND, (i + 1) * AROUND + (k + 1) % AROUND, (i + 1) * AROUND + k] for i in range(4) for k in range(AROUND)]
faces += [[40 + e, base + k, base + (k + 1) % AROUND] for e, base in ((0, 0), (1, 32)) for k in range(AROUND)]
cut("Sleeve", verts, faces, math.inf)
hoop = [[V(((w + o) * math.sin(a), 5.97 + h, 0.07 - (f + o) * math.cos(a))) for o, h in ((0.02, 0.17), (0.17, 0), (0.02, -0.17), (-0.12, 0))] for w, f in ((1.24, 1.08),) for a in (k * math.tau / 14 for k in range(14))]
cut("Sash", [q for four in hoop for q in four], [[i * 4 + k, i * 4 + (k + 1) % 4, (i + 1) % 14 * 4 + (k + 1) % 4, (i + 1) % 14 * 4 + k] for i in range(14) for k in range(4)], math.inf)


# Its pictures: small, few colors, their shading painted in. All measured in studs, so the thread is as thick everywhere
def lace(x, y, hearts, gap, spokes=12):  # how far a point is from the nearest thread of a spread of webs, one round each heart, joined where they meet
	far = np.stack([np.hypot(x - a, y - b) for a, b in hearts])
	near = far.argmin(0)
	a, b = (np.array(hearts, float)[near, k] for k in (0, 1))
	turn = (np.arctan2(y - b, x - a) / math.tau * spokes + 0.5) % 1  # across the gap between two spokes
	far.sort(0)
	sag = 1 - 0.2 * (1 - (2 * turn - 1) ** 2)
	ring = far[0] / sag / gap
	lines = [far[0] * np.sin(np.minimum(turn, 1 - turn) * math.tau / spokes), abs(ring - np.maximum(np.round(ring), 1)) * gap * sag]
	return np.minimum.reduce(lines + ([(far[1] - far[0]) / 2] if len(hearts) > 1 else []))


def spider(x, y, size):  # his mark: its distance, from its middle
	x, y = abs(x) / size, y / size
	d = np.minimum(np.hypot(x / 0.17, (y - 0.12) / 0.16) - 1, np.hypot(x / 0.24, (y + 0.28) / 0.32) - 1) * 0.17
	for knee, toe in (((0.38, 0.62), (0.3, 1.0)), ((0.58, 0.36), (0.78, 0.62)), ((0.58, -0.04), (0.8, -0.42)), ((0.4, -0.3), (0.42, -0.95))):
		for (ax, ay), (bx, by) in (((0.1, 0.1), knee), (knee, toe)):
			k = np.clip(((x - ax) * (bx - ax) + (y - ay) * (by - ay)) / ((bx - ax) ** 2 + (by - ay) ** 2), 0, 1)
			d = np.minimum(d, np.hypot(x - ax - k * (bx - ax), y - ay - k * (by - ay)) - 0.045)
	return d * size


def paint(shade, thread, trim, along, texel):  # thread: how far from one; trim: how deep in a black band (below 0: outside); along: studs along that band
	ink = lambda d, w: np.clip((w - d) / texel + 0.5, 0, 1)[..., None]
	c = np.array(CLOTH) / 255 * shade[..., None]
	c = c + (np.array(THREAD) / 255 * np.clip(shade, 0.45, 1)[..., None] - c) * ink(thread, 0.022) * 0.85
	band = np.array(TRIM) / 255 * (0.72 + 0.28 * shade)[..., None]
	gems = np.abs((along / 0.24) % 1 - 0.5) * 0.24 + abs(trim - 0.12)  # a row of diamonds, and a line along its edge
	band = band + (np.array(MARK) / 255 * 0.8 - band) * np.maximum(ink(gems, 0.055), ink(abs(trim - 0.02), 0.014))
	c = np.where((trim > 0)[..., None], band, c * (1 - 0.45 * np.clip(1 + trim / 0.12, 0, 1) ** 2)[..., None])
	bayer = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) / 16 - 0.47
	c = np.clip(np.round(c * 31 + np.tile(bayer, (c.shape[0] // 4, c.shape[1] // 4))[..., None]) / 31, 0, 1)  # 15-bit color, dithered
	return np.dstack([c, np.ones(c.shape[:2])])


def sheet(wide, tall, x0, x1, y0, y1):  # a picture's texels, in studs, from its bottom row up
	return np.meshgrid(x0 + (np.arange(wide) + 0.5) / wide * (x1 - x0), y0 + (np.arange(tall) + 0.5) / tall * (y1 - y0))


unit = lambda v: min(max(float(v), 0), 1)
# The robe's is wrapped round him from the middle of his chest, where it is open; each texel is where a line out from his middle meets the robe
ROUND_HIM = 1.35
a, y = sheet(256, 256, 0, math.tau, 5.7, 10.5)
shell = BVHTree.FromPolygons([v + molds["Robe"][2] for v in molds["Robe"][0]], molds["Robe"][1])
hit = [shell.ray_cast(V((math.sin(b) * 9, h, 0.05 - math.cos(b) * 9)), V((-math.sin(b), 0, math.cos(b)))) for b, h in zip(a.ravel(), y.ravel())]
x = np.array([abs(h[0].x) if h[0] else 9 for h in hit]).reshape(a.shape)
steep = np.array([abs(h[1].y) if h[0] else 1 for h in hit]).reshape(a.shape)  # on top of his shoulders a web would smear: none there
front = np.cos(a) > 0.05
edge = np.where(front, x - np.interp(y, *OPEN), 9)
hearts = [(math.pi * ROUND_HIM, 8.5)] + [((math.pi + s * 1.95) * ROUND_HIM, h) for s in (1, -1) for h in (8.9, 6.9)] + [((math.pi + s * 0.9) * ROUND_HIM, 6.3) for s in (1, -1)]
shade = np.interp(y, (5.7, 6.6, 9, 10.3), (0.6, 0.85, 1.1, 1.3)) * (0.92 + 0.08 * np.cos(a * 9))
painted["Robe"] = paint(shade, lace(a * ROUND_HIM, y, hearts, 0.3, 16) + np.clip(steep - 0.6, 0, 1) * 0.3, 0.27 - edge, y, 0.03), lambda p: (unit(math.atan2(p.x, 0.05 - p.z) % math.tau / math.tau), unit((p.y - 5.7) / 4.8)), PICTURES["Robe"]


def on_skirt(p):
	wide, ahead, behind = skirt_at(p.y)
	return unit(math.atan2(abs(p.x) / wide, (0.07 - p.z) / (ahead if p.z < 0.07 else behind)) / math.pi), unit((p.y - 0.85) / 5.15)


LONG_WAY = 5.4  # studs round half of him
x, y = sheet(256, 256, 0, LONG_WAY, 0.85, 6)
hearts = [(LONG_WAY * k / 3, 1.2) for k in (0.5, 1.5, 2.5)] + [(LONG_WAY * k / 3, 2.9) for k in range(4)] + [(LONG_WAY * k / 3, 4.7) for k in (0.5, 1.5, 2.5)]
shade = np.interp(y, (0.85, 2.2, 5, 6), (1.15, 1, 0.8, 0.5)) * (0.84 + 0.2 * np.cos((x / LONG_WAY - 0.078) / 0.0919 * math.pi - math.pi))
side = 0.27 - (x - 14 / 180 * LONG_WAY)
hem = 0.27 - (y - 0.85)
picture = paint(shade, lace(x, y, hearts, 0.27), np.maximum(hem, side), np.where(hem > side, x, y), 0.022)
for piece in ("RightSkirt", "LeftSkirt", "SkirtBack"):
	painted[piece] = picture, on_skirt, PICTURES["Skirt"]

x, y = sheet(128, 256, -0.64, 0.64, 0.8, 6)
low = 0.85 + 0.35 * abs(x) / 0.62
half = 0.62 * (0.8 + 0.2 * (6 - y) / 5)
picture = paint(np.interp(y, (0.8, 5.2, 6), (0.75, 0.6, 0.35)), lace(x, y, [(0, 1.75), (0, 3.2), (0, 4.65)], 0.17), 0.2 - np.minimum(half - abs(x), y - low), y, 0.015)
for h in (1.75, 3.2, 4.65):
	for grown, color in ((0.03, MARK), (0, TRIM)):  # black, with an outline or it would be lost
		mark = np.clip(0.5 - (spider(x, y - h, 0.42) - grown) / 0.015, 0, 1)[..., None]
		picture[..., :3] = picture[..., :3] * (1 - mark) + np.array(color) / 255 * mark
painted["Tabard"] = picture, lambda p: (unit((p.x + 0.64) / 1.28), unit((p.y - 0.8) / 5.2)), PICTURES["Tabard"]

# The sleeve's is the same front and back, so it has no seam
x, y = sheet(128, 128, 0, 2.6, -2.05, 0.7)
picture = paint(np.interp(y, (-2, -1, 0.7), (0.85, 0.95, 1.2)) * (0.9 + 0.1 * np.cos(x / 2.6 * math.tau * 2)), lace(x, y, [(0, -1.5), (1.3, -1.5), (2.6, -1.5), (0.65, 0), (1.95, 0)], 0.24), 0.27 - (y + 2.0), x, 0.022)
painted["Sleeve"] = picture, lambda p: (unit(abs(math.atan2(p.x, p.z)) / math.pi), unit((p.y + 2.05) / 2.75)), PICTURES["Sleeve"]

# His hood, up: it frames his face, clear of his outer eyes and his mandibles, hangs over his brow, falls to a soft point behind and lies on his shoulders. It turns with his head
BRIM = (-1.28, -0.5, -0.1, 0.4, 0.9, 1.3, 1.6), (0.12, 0.06, -0.14, -0.42, -0.8, -1.0, -1.08)  # height from HEAD, where its front edge is


def hood(p, step):
	x, y, z = abs(p[0]), p[1], p[2]
	d = blend(egg((x, y, z), (0, 0.12, -0.03), (1.13, 1.45, 1.27)), limb((x, y, z), (0, 0.9, 0.5), (0, 1.05, 1.4), 0.6, 0.12), 0.35)
	d = blend(d, limb((x, y, z), (0, -0.4, 0.25), (0, -1.3, 0.4), 0.95, 1.2), 0.3)
	return np.maximum.reduce([d, -(d + 0.1), np.interp(y, *BRIM) - z, -1.28 - y])


mold("Hood", (-1.7, -1.6, -1.8), (1.7, 2.1, 2.2), 0.04, hood, 300, 1)
# Its picture is laid out from the side of his head, both sides the same: how far from straight out sideways, and which way
u, v = sheet(256, 256, -1.65, 1.65, -1.65, 1.65)  # radians
off = np.hypot(u, v)
dirs = np.dstack([np.cos(off), np.sin(off) * v / off, np.sin(off) * u / off]).reshape(-1, 3)
shell = BVHTree.FromPolygons([q + molds["Hood"][2] for q in molds["Hood"][0]], molds["Hood"][1])
hit = [shell.ray_cast(V(way) * 9, -V(way))[0] or V(way) * 1.3 for way in dirs.tolist()]
y, z = (np.array([h[k] for h in hit]).reshape(off.shape) for k in (1, 2))
shade = np.interp(y, (-1.1, 0, 1.5), (0.7, 0.9, 1.2))
picture = paint(shade, lace(u * 1.3, v * 1.3, [(0.35, 0.1)] + [(0.35 + 1.75 * math.cos(k * math.tau / 6 + 0.3), 0.1 + 1.75 * math.sin(k * math.tau / 6 + 0.3)) for k in range(6)], 0.27, 14), 0.24 - (z - np.interp(y, *BRIM)), y, 0.02)


def on_hood(p):
	way = p.normalized()
	far = math.acos(unit(abs(way.x)))
	k = far / max(math.hypot(way.y, way.z), 1e-6)
	return unit((way.z * k + 1.65) / 3.3), unit((way.y * k + 1.65) / 3.3)


painted["Hood"] = picture, on_hood, PICTURES["Hood"]
molded("Hood", "Hood", CLOTH, head, Matrix.Translation(HEAD))
molded("Robe", "Robe", CLOTH, trunk_part)
molded("Right Skirt", "RightSkirt", CLOTH, trunk_part)
molded("Left Skirt", "LeftSkirt", CLOTH, trunk_part)
molded("Skirt Back", "SkirtBack", CLOTH, trunk_part)
molded("Tabard", "Tabard", CLOTH, trunk_part)
molded("Sash", "Sash", TRIM, trunk_part)

# --- his pauldrons (Rafa): black steel, cut as Kett's back armor is (build-kett.py): a faceted plate bent over the shoulder, its outline an octagon, its middle raised; three studs along it from front to back.
# In the plate's own space X runs out along the shoulder, Y up off it and Z along it, front to back. Alike both ways, so one mesh makes both
STEEL, STUD = (18, 18, 22), (26, 26, 31)
BEND, REACH = (-78, -52, -18, 18, 52, 78), (0.44, 0.8, 0.8, 0.8, 0.8, 0.44)  # round the shoulder, in degrees, and how far out and in the plate goes there
LIFT = 1.0, 0.13  # how far it stands off the joint, and how much more in the middle


def over(x, a, off=0):
	return V((x, (LIFT[0] + off) * math.cos(a), (LIFT[0] + off) * math.sin(a)))


cloth("Pauldron", [[[over(k * far, math.radians(a), (LIFT[1] if abs(k) < 1 else 0) - deep) for deep in (0, 0.06)] for k in (-1, -0.62, 0.62, 1)] for a, far in zip(BEND, REACH)])
a, x = sheet(64, 64, -80, 80, -0.82, 0.82)
far = np.interp(a, BEND, REACH)
rim = np.minimum((far - abs(x)) * 0.9, (78 - abs(a)) / 57)
worn = np.random.default_rng(3).random((16, 16)).repeat(4, 0).repeat(4, 1)
glint = np.maximum(np.clip(1 - rim / 0.035, 0, 1), 0.6 * np.clip(1 - np.minimum.reduce([abs(a - b) / 57 for b in BEND[1:-1]] + [abs(abs(x) / far - 0.62) * 0.8]) / 0.03, 0, 1))
grey = 0.055 + 0.03 * np.cos(np.radians(a)) + glint * (0.2 + 0.12 * worn)
painted["Pauldron"] = np.dstack([np.round(np.clip(grey * k, 0, 1) * 31) / 31 for k in (0.97, 0.97, 1.08)] + [np.ones_like(grey)]), lambda p: (unit((math.degrees(math.atan2(p.z, p.y)) + 80) / 160), unit((p.x + 0.82) / 1.64)), PICTURES["Pauldron"]
SIX = [k * math.tau / 6 for k in range(6)]
cut("Stud", [V((r * math.cos(b), y, r * math.sin(b))) for y, r in ((-0.05, 0.19), (0.13, 0.15)) for b in SIX] + [V((0, -0.05, 0)), V((0, 0.23, 0))],
	[f for k in range(6) for f in ([k, (k + 1) % 6, 6 + (k + 1) % 6, 6 + k], [12, (k + 1) % 6, k], [13, 6 + k, 6 + (k + 1) % 6])], math.inf)


def pauldron(s, upper):
	out = V((s * 0.93, -0.37, 0)).normalized()
	up = V((s * 0.37, 0.93, 0)).normalized()
	at = V((s * SOCKET[0], *SOCKET[1:])) + out * 0.12
	at.x *= 0.85  # 15% closer to his head (Rafa)
	seat = Matrix.Translation(at) @ Matrix((out, up, out.cross(up))).transposed().to_4x4()
	plate = molded("Pauldron", "Pauldron", STEEL, upper, seat)
	for a in (-35, 0, 35):  # each in the middle of a facet
		b = math.radians(a)
		molded("Stud", "Stud", STUD, plate, seat @ Matrix.Translation(over(0, b, LIFT[1] - 0.055)) @ Matrix.Rotation(b, 4, "X"))


# --- arms, the top pair long. The lower pairs are the same meshes, smaller. The hands are apart, so they turn with what they hold
UPPER, LOWER = 3.1, 3.7
mold("UpperArm", (-0.9, -3.6, -0.9), (0.9, 0.8, 0.9), 0.055, lambda p, step: blend(blend(limb(p, (0, 0, 0), (0, -UPPER, 0), 0.33, 0.25), egg(p, (0, -0.35, 0), (0.6, 0.95, 0.58)), 0.35),
	np.minimum(egg(p, (0, -1.75, -0.1), (0.33, 0.85, 0.32)), egg(p, (0, -1.5, 0.12), (0.34, 0.9, 0.31))), 0.2), 76, 2)
mold("Forearm", (-0.9, -4.3, -0.9), (0.9, 0.7, 0.9), 0.045, lambda p, step: blend(limb(p, (0, 0, 0), (0, -LOWER, 0), 0.28, 0.2), egg(p, (0, -0.85, 0), (0.37, 1.05, 0.36)), 0.3), 72, 1)


def fist(name, thumb, web=False):  # web: opened to shoot his web, as Peter Parker's (Rafa, 2026-12-28): thumb and outer fingers out straight, the middle one pressed to his palm (it still holds a handle);
	# or closed round a handle that runs along X through (0, -0.42, 0.36), the middle of its mesh (Gear.luau puts the weapon there); it turns at its own origin, the wrist
	verts, faces = [], []

	def tube(rings):  # four-cornered, closed at both ends
		at = len(verts)
		verts.extend(V((thumb * x, y, z)) for ring in rings for x, y, z in ring)
		faces.extend([[at + i * 4 + k, at + i * 4 + (k + 1) % 4, at + i * 4 + 4 + (k + 1) % 4, at + i * 4 + 4 + k] for i in range(len(rings) - 1) for k in range(4)])
		faces.extend([[at + k for k in range(4)], [at + len(rings) * 4 - 4 + k for k in range(4)]])

	def digit(path, wide, r):
		rings = []
		for i, (x, y, z) in enumerate(path):
			(_, y0, z0), (_, y1, z1) = path[max(i - 1, 0)], path[min(i + 1, len(path) - 1)]
			long = math.hypot(y1 - y0, z1 - z0)
			ny, nz, w, t = (z1 - z0) / long, -(y1 - y0) / long, wide * (1 - 0.06 * i), r * (1 - 0.06 * i)
			rings.append([(x + a * w, y + b * t * ny, z + b * t * nz) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))])
		tube(rings)

	tube([[(a * w, y, z + b * d) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))] for y, w, z, d in ((0.2, 0.13, 0, 0.13), (0, 0.2, 0, 0.2), (-0.2, 0.42, -0.01, 0.17), (-0.8, 0.46, -0.02, 0.16), (-1.04, 0.4, 0.04, 0.12))])  # wrist to knuckles
	for x in (-0.31, 0, 0.31):
		digit([(x, -0.84, 0.02), (x * 1.3, -1.25, -0.04), (x * 1.55, -1.68, 0.0), (x * 1.7, -2.02, 0.1)] if web and x else [(x, -0.84, 0.02), (x, -0.86, 0.42), (x, -0.52, 0.74), (x, -0.22, 0.6)], 0.145, 0.16)
	digit([(0.3, -0.16, 0.05), (0.62, -0.32, 0.12), (0.92, -0.6, 0.18), (1.1, -0.88, 0.2)] if web else [(0.3, -0.16, 0.05), (0.46, -0.06, 0.4), (0.4, -0.24, 0.74), (0.3, -0.46, 0.88)], 0.13, 0.13)
	cut(name, verts, faces, math.inf)


for side, thumb in (("Right", -1), ("Left", 1)):
	fist(side + "Hand", thumb)
	fist(side + "WebHand", thumb, True)


def arm(name, side, main, shoulder, elbow, wrist, size=1, grasp=1):  # elbow and wrist: which way they are; the meshes say how far
	s = 1 if side == "Right" else -1
	shoulder, elbow, wrist = (V((s * x, y, z)) for x, y, z in (shoulder, elbow, wrist))
	elbow = shoulder + (elbow - shoulder).normalized() * UPPER * size
	assert (elbow - shoulder).cross(wrist - elbow).x > 0, "the elbow folds forward (BugAnim bends it the way it's bent at rest)"
	g = group(name)
	upper = molded("WeaponArm" if main else "Arm", "UpperArm", SKIN, g, hang(shoulder, elbow), (size,) * 3)
	molded("Sleeve", "Sleeve", CLOTH, upper, hang(shoulder, elbow), (size,) * 3)
	if name in ("RightArm", "LeftArm"):
		pauldron(s, upper)
	at = hang(elbow, wrist) @ Matrix.Rotation(s * -1.1, 4, "Y")  # thumbs forward
	fore = molded("WeaponForearm" if main else "Forearm", "Forearm", SKIN, g, at, (size,) * 3)
	held = molded("Hand", side + "Hand", SKIN, fore, at @ Matrix.Translation((0, -LOWER * size, 0)), (grasp,) * 3)
	held["joint"] = -molds[side + "Hand"][2] * grasp
	# his web spinner, in the skin inside his wrist, and the open hand that takes his fist's place as he shoots (BugAnim)
	ball("Spinneret", at @ (V((0, 0.2 - LOWER, 0.19)) * size), tuple(x * size for x in (0.13, 0.32, 0.1)), (74, 52, 70), fore, at.to_3x3().to_4x4())
	opened = molded("Web Hand", side + "WebHand", SKIN, fore, at @ Matrix.Translation((0, -LOWER * size, 0)), (grasp,) * 3)
	opened["joint"], opened["clear"] = -molds[side + "WebHand"][2] * grasp, 1


for side, s in (("Right", 1), ("Left", -1)):
	# The top two on each side share a socket (Rafa), spread in a V from it
	arm(side + "Arm", side, s > 0, SOCKET, (4.25, 7.5, 0.62), (5.1, 4.2, -0.35))
	arm(side + "MiddleArm", side, False, (1.62, 8.8, -0.36), (2.95, 6.55, -0.2), (3.6, 3.7, -1.1), 0.85, 0.92)
	arm(side + "LowerArm", side, False, (1.15, 7.0, 0), (2.0, 5.25, 0.25), (2.35, 3.45, -0.4), 0.64, 0.84)
	# Legs as the Beetle's: the knee forward of the hip, the foot back under it
	g, thick = group(side + "Leg"), 1.06
	hip, knee, ankle = V((s * 0.64, 5.2, 0.15)), V((s * 0.92, 2.85, -0.65)), V((s * 0.97, 0.45, 0.15))
	stick("Leg", hip, knee, 0.98 * thick, SKIN, g)  # his robe covers his hips
	shin = stick("Shin", knee, ankle, 0.88 * thick, SKIN, g)
	ball("Knee", knee, 1.03 * thick, SKIN, shin)
	ball("Ankle", ankle, 0.88 * thick, SKIN, shin)
	for t in (1, -1):  # two round toes, twice as long as the Beetle's (Rafa)
		turn, long = Matrix.Rotation(t * -0.24 - s * 0.17, 4, "Y"), 1.4 * thick  # each foot turned out, or his inner toes meet
		heel = V((ankle.x + t * 0.3 * thick, 0.3 * thick, ankle.z - 0.25)) + turn.to_3x3() @ V((0, 0, long / 2))
		ball("Foot", heel + turn.to_3x3() @ V((0, 0, -long)), (0.66 * thick, 0.6 * thick, 2 * long), SKIN, g, turn)

save("Spider Lord" + " Purple" * ("purple" in sys.argv), {"Body": 1, "Robe": 1, "Right Skirt": 1, "Left Skirt": 1, "Skirt Back": 1, "Tabard": 1, "Sash": 1, "Hood": 1, "Pauldron": 2, "Stud": 6, "Sleeve": 6, "Head": 1, "Right Mandible": 1, "Left Mandible": 1, "Right Mandible Tip": 1, "Left Mandible Tip": 1, "Pincer": 2,
	"Main Eye": 1, "Secondary Eye": 4, "Main Pupil": 1, "Secondary Pupil": 4, "Main Lid": 2, "Secondary Lid": 8, "Mouth": 1, "Arm": 5, "Forearm": 5, "Hand": 6, "Web Hand": 6, "Spinneret": 6, "WeaponArm": 1, "WeaponForearm": 1, "Leg": 2, "Shin": 2, "Foot": 4}, 13.5, MESH_IDS, "spiderLord")
with open(os.path.join(bugparts.MODELS, bugparts.root["name"].lower().replace(" ", "-"), "film.rbxmx"), "w", encoding="utf8") as f:  # the model as the game would have it, each MeshId its piece's name: for tools/film-hero.mjs --model, before anything is uploaded
	f.write('<roblox version="4">\n' + bugparts.xml(bugparts.root, {piece: piece for piece in molds}).removesuffix("</Item>\n") + '<Item class="StringValue"><Properties><string name="Name">Walk</string><string name="Value">spiderLord</string></Properties></Item>\n</Item>\n</roblox>\n')
if "purple" not in sys.argv:  # the game's
	ids = bugparts.SHARED_IDS | MESH_IDS
	def egged(item):  # a piece not uploaded yet: the shared ball, in its size and color
		return (re.sub(r'<Vector3 name="InitialSize">.*?</Vector3>', '<Vector3 name="InitialSize"><X>1</X><Y>1</Y><Z>1</Z></Vector3>', re.sub(r'<Content name="TextureID">.*?</Content>', "", item[1]))
			.replace("<url></url>", f'<url>{ids["Ball"]}</url>', 1) + "</Properties>")
	with open(os.path.join(os.path.dirname(os.path.dirname(bugparts.MODELS)), "src", "shared", "Models", "Bugs", "Spider Lord.rbxmx"), "w", encoding="utf8") as f:
		model = bugparts.xml(bugparts.root, ids).removesuffix("</Item>\n") + '<Item class="StringValue"><Properties><string name="Name">Walk</string><string name="Value">spiderLord</string></Properties></Item>\n</Item>\n'
		model = re.sub(r'((?:(?!</Properties>).)*<Content name="MeshId"><url></url>(?:(?!</Properties>).)*)</Properties>(?:<Item class="SurfaceAppearance">.*?</Item>)?', egged, model)
		f.write('<roblox version="4">\n' + model + "</roblox>\n")
	print("in the game, with eggs for", [k for k, v in ids.items() if not v])
