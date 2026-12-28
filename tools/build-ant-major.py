# Builds the Ant Major after the pencil sketch: the Beetle's kind of body, bigger and wider, with four arms, big jaws and his gear.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --python-exit-code 1 -P tools/build-ant-major.py
#   ->  assets/models/ant-major/: meshes/<piece>.obj, Ant Major.blend, sheet.png (front, left, three-quarter, back), bare.png (the
#       same without his gear), Ant Major.rbxmx (once MESH_IDS is filled)
# Approved 2026-12-19 (docs/big-bugs-plan.md); not in the game yet.
# To fill MESH_IDS: import each .obj with Studio's 3D Importer, copy each MeshPart's MeshId here, run this again.
import math, os, sys
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from bugparts import Matrix, V, ball, cut, egg, fore_arm, group, hang, keep, limb, load, mold, molded, molds, np, parts, save, slab, stick, torso, true, upper_arm

SKIN, LID = (24, 22, 26), (46, 43, 50)
WHITE, BLACK = (245, 242, 235), (8, 6, 10)
CLOTH, ARMOR, LEATHER, METAL, BRASS = (92, 98, 70), (128, 134, 128), (112, 78, 48), (92, 95, 102), (205, 160, 60)
MESH_IDS = {"Body": "rbxassetid://117369084382881", "UpperArm": "rbxassetid://134227727099506", "RightForearm": "rbxassetid://85383914909151", "LeftForearm": "rbxassetid://127940540225396", "Jaw": "rbxassetid://93034634440407", "Antennae": "rbxassetid://84673859899918"}  # the body only: Rafa wants him without his gear in the game

# --- torso: a wedge, from wide shoulders down to a thick waist. Each line: (height, value), bottom to top
BOTTOM, TALLER, DEEPER = 1.6, 1.17, 1.22  # the Beetle's front and back, his hunch and butt, at this many times the size


def from_beetle(points):
	return [(BOTTOM + (y - 1.5) * TALLER, z * DEEPER) for y, z in points]


WIDE = [(1.5, 1.14), (2.1, 1.24), (2.6, 1.36), (3.1, 1.56), (3.6, 1.8), (4.1, 2.0), (4.5, 2.08), (5.8, 2.08)]  # half its width
FRONT = from_beetle([(1.5, 0.1), (1.56, -0.2), (1.64, -0.4), (1.74, -0.55), (1.85, -0.66), (2.0, -0.71), (2.6, -0.76), (3.0, -0.95), (3.5, -1.08),
	(4.0, -1.05), (4.3, -1.0), (4.5, -0.88), (4.7, -0.74), (4.85, -0.57), (4.95, -0.38), (5.01, -0.19), (5.045, -0.02), (5.06, 0.12)])
BACK = from_beetle([(1.5, 0.1), (1.515, 0.33), (1.558, 0.47), (1.668, 0.59), (1.78, 0.7), (1.89, 0.785), (2.01, 0.837), (2.14, 0.858), (2.24, 0.857),  # the butt, up to 2.975, is traced from Rafa's red line
	(2.34, 0.838), (2.476, 0.812), (2.61, 0.797), (2.737, 0.81), (2.86, 0.847), (2.975, 0.93),
	(3.2, 1.053), (3.4, 1.165), (3.6, 1.262), (3.8, 1.318), (3.95, 1.33), (4.1, 1.32), (4.25, 1.282),
	(4.383, 1.221), (4.494, 1.146), (4.582, 1.067), (4.655, 0.984), (4.725, 0.901), (4.788, 0.819), (4.845, 0.733), (4.893, 0.648), (4.932, 0.559),  # his purple line, over the top
	(4.967, 0.47), (4.998, 0.383), (5.03, 0.27), (5.06, 0.14)])
TOP = FRONT[-1][0]
body = torso(WIDE, FRONT, BACK, TOP, 4.45, 2.2, BOTTOM)
BOX = (-2.5, 1.2, -1.8), (2.5, 6.15, 2.1)
mold("Body", *BOX, 0.05, body, 500, 8)
molded("Body", "Body", SKIN)

# --- head: sunk into the chest, no neck
# In the game his eyes are the bee's: run node tools/finish-bugs.mjs after copying the model there
HEAD = V((0, 4.82, -1.22))
head = ball("Head", HEAD, (1.62, 1.2, 1.1), SKIN)
for s, side in ((1, "Right"), (-1, "Left")):
	eye = HEAD + V((s * 0.5, 0.0, -0.36))
	ball("Eye", eye, 0.56, WHITE, head)
	ball("Pupil", eye + V((s * -0.065, -0.065, -0.25)), (0.18, 0.18, 0.1), BLACK, head)
	ball(side + " Eyelid", eye + V((0, 0.15, -0.01)), (0.62, 0.36, 0.62), LID, head, Matrix.Rotation(s * 0.35, 4, "Z"))  # inner end low: a scowl
ball("Mouth", HEAD + V((0, -0.43, -0.42)), (0.36, 0.085, 0.12), BLACK, head)


# Jaws: big hooks closing sideways, two teeth inside each. The same above and below their own middle, so one mesh, rolled half a turn, serves both sides
def jaw(p, step):  # from its root at 0, out to +X and forward to -Z, the tip hooked back in
	curve = [(0, 0, 0.12), (0.2, 0, -0.14), (0.26, 0, -0.42), (0.14, 0, -0.68), (-0.12, 0, -0.86)]
	thick = [0.17, 0.18, 0.15, 0.105, 0.035]
	d = limb(p, curve[0], curve[1], thick[0], thick[1])
	for i in range(1, 4):
		d = np.minimum(d, limb(p, curve[i], curve[i + 1], thick[i], thick[i + 1]))
	for a, b in (((0.2, 0, -0.36), (-0.02, 0, -0.44)), ((0.16, 0, -0.56), (-0.07, 0, -0.64))):
		d = np.minimum(d, limb(p, a, b, 0.085, 0.025))
	return d


mold("Jaw", (-0.35, -0.35, -1.05), (0.6, 0.35, 0.45), 0.025, jaw, 110, 3)
for s, side in ((1, "Right"), (-1, "Left")):
	at = Matrix.Translation(HEAD + V((s * 0.42, -0.42, -0.3))) @ Matrix.Rotation(-0.65, 4, "X")  # tipped down, so the hooks show from the front
	molded(side + " Jaw", "Jaw", SKIN, head, at @ Matrix.Rotation(0 if s > 0 else math.pi, 4, "Z"), (1.4, 1.2, 1.4))

# Antennae: the ant's, as Bumblebee wears them, both in one mesh, up through the helmet
verts, faces = load("mereum/meshes/Antennae.obj", (0, 10.5, -0.35))  # between their two roots
verts = [V((v.x * 0.62 + math.copysign(0.12, v.x), v.y * 0.36, v.z * 0.5)) for v in verts]
low = min(v.y for v in verts)
for s in (1, -1):  # each half as big again from its own root, which stays put: longer and thicker on the same curve
	one = [v for v in verts if v.x * s > 0]
	foot = [v for v in one if v.y < low + 0.02]
	base = sum(foot, V((0, 0, 0))) / len(foot)
	for v in one:
		v[:] = base + (v - base) * 1.5
cut("Antennae", verts, faces, 110)
molded("Antenna", "Antennae", SKIN, head, Matrix.Translation(HEAD + V((0, 0.46, -0.02))) @ Matrix.Rotation(-0.2, 4, "X"))

# --- arms, all four ending in fists, so one set of meshes serves both pairs: the upper fists close round the gun, the lower ones are raised
UPPER, LOWER, FIST = 1.24, 1.0, 0.4  # FIST: from the wrist to the middle of the fist
mold("UpperArm", (-0.75, -1.8, -0.8), (0.75, 0.7, 0.8), 0.05, upper_arm(UPPER), 170)
for side, thumb in (("Right", -1), ("Left", 1)):
	mold(side + "Forearm", (-1.1, -2.6, -0.7), (1.1, 0.6, 0.95), 0.035, fore_arm(LOWER, thumb, 1.6), 300)


def pauldron(p, step):  # two plates, the upper lapping over the lower: the shoulder's own shape, thicker, cut off above the elbow.
	# On its outer side (+X) only, or it looks like a sleeve
	skin, edge = true(upper_arm(UPPER)(p, step), step), -p[1] - 0.25 * p[0] ** 2
	return np.maximum(np.minimum(np.maximum(skin - 0.16, edge - 0.22), np.maximum(skin - 0.1, edge - 0.66)), -0.26 - p[0])


mold("Pauldron", (-0.9, -1.1, -0.95), (0.9, 0.9, 0.95), 0.03, pauldron, 900, 4)

BIG, SMALL = 1.2, 0.62
GRIPS = {s: V((s * 1.55, 1.9, -1.6)) for s in (1, -1)}  # where the upper fists hold the gun: mirrored, so it lies level
arms = []  # (pair, side, elbow, middle of the fist), for the checks below


def bend(a, hand, upper, lower, out):  # the elbow of an arm from a to hand, pushed out the way out points
	reach = hand - a
	d = reach.length
	assert abs(upper - lower) < d < upper + lower, ("out of reach", d, upper + lower)
	along = (upper ** 2 - lower ** 2 + d * d) / (2 * d)
	way = (V(out) - reach * (V(out).dot(reach) / d ** 2)).normalized()
	return a + reach / d * along + way * math.sqrt(upper ** 2 - along ** 2)


gun_arm = None
for pair, size in (("Arm", BIG), ("LowerArm", SMALL)):
	scale = (size,) * 3
	for s, side in ((1, "Right"), (-1, "Left")):
		g = group(side + pair)
		main = s > 0 and pair == "Arm"  # the arm that carries the gun
		if pair == "Arm":
			shoulder, fist, out, turn = V((s * 1.98, 4.5, 0.05)), GRIPS[s], (s, 0, 0.35), -0.5
		else:
			shoulder, fist, out, turn = V((s * 1.12, 2.9, -0.72)), V((s * 0.8, 3.1, -1.9)), (s, -0.7, 1.5), -1.3
		elbow = bend(shoulder, fist, UPPER * size, (LOWER + FIST) * size, out)
		arms.append((pair, side, elbow, fist))
		frame = hang(shoulder, elbow)
		upper = molded("WeaponArm" if main else "Arm", "UpperArm", SKIN, g, frame, scale)
		if pair == "Arm":
			molded("Pauldron", "Pauldron", ARMOR, upper, frame @ Matrix.Rotation(0 if s > 0 else math.pi, 4, "Y"), scale)
		lower = molded("WeaponForearm" if main else "Forearm", side + "Forearm", SKIN, g, hang(elbow, fist) @ Matrix.Rotation(s * turn, 4, "Y"), scale)
		if main:
			gun_arm = lower

# --- two thick legs, bent as the Beetle's are: the knee forward of the hip, the foot back under it
HIP, LONGER, LEAN = V((0, 2.1, 0.1)), 1.1, math.radians(10)  # the hips before the legs were made LONGER; all above them is raised and leaned at the end
above = len(parts)
for s, side in ((1, "Right"), (-1, "Left")):
	g = group(side + "Leg")
	hip, knee, ankle = V((s * 0.68, HIP.y * LONGER, HIP.z)), V((s * 0.86, 1.235, -0.3)), V((s * 0.9, 0.34, 0.08))
	leg = stick("Leg", hip, knee, 0.84, SKIN, g)
	ball("Hip", hip, 0.84, SKIN, leg)
	shin = stick("Shin", knee, ankle, 0.74, SKIN, g)
	ball("Knee", knee, 0.86, SKIN, shin)
	ball("Ankle", ankle, 0.74, SKIN, shin)  # the heel
	for t in (1, -1):  # two toes, splayed as the ant's are
		ball("Foot", ankle + V((t * 0.31, -0.11, -0.357)), (0.56, 0.46, 1.51), SKIN, g, Matrix.Rotation(t * -0.3, 4, "Y"))
legs = parts[above:]
print("bare:", len(parts), "parts")

# --- gear. Its own parts, so it can come off
# The helmet: a shell low over the brow and lower behind, with a brim
def helmet(p, step):
	x, y, z = p
	rim = 0.27 + 0.32 * np.minimum(-z, 0.3)  # its edge, higher in front
	dome = np.maximum(egg(p, (0, 0.06, 0.02), (0.93, 0.76, 0.72)), rim - y)
	brim = np.maximum(egg(p, (0, 0.3, -0.06), (1.06, 1.06, 0.95)), abs(y - rim - 0.035) - 0.045)
	return np.minimum(dome, brim)


mold("Helmet", (-1.3, -0.3, -1.3), (1.3, 1.1, 1.2), 0.035, helmet, 800, 2)
gear = [molded("Helmet", "Helmet", CLOTH, head, Matrix.Translation(HEAD))]

# The vest: a chest plate lapping over a belly plate, front and back, their lower edges curved as in the sketch. The strap and pouches lie on it
def over(g):  # the torso's shape, g bigger all round
	def out(points, by):
		return [(BOTTOM + (y - BOTTOM) * (1 + g / (TOP - BOTTOM)), v + by) for y, v in points]
	return torso(out(WIDE, g), out(FRONT, -g), out(BACK, g), TOP + g, 4.45, 2.2, BOTTOM)


def vest(p, step):
	x, y, z = p
	edge = 0.12 * x ** 2 - y
	return np.maximum(np.minimum(np.maximum(over(0.17)(p, step), 3.68 + edge), np.maximum(over(0.08)(p, step), 3.0 + edge)), abs(x) - 1.72)


def kit(p, step):
	x, y, z = p
	skin = body(p, step)
	strap = np.maximum(np.maximum(over(0.24)(p, step), -0.02 - skin), np.maximum(abs((x * 0.62 + (y - 3.95) * 0.78)) - 0.13, np.maximum(3.12 - y, y - 5.3)))
	belt = np.maximum(np.maximum(over(0.09)(p, step), -0.04 - skin), abs(y - 2.62) - 0.13)
	d = np.minimum(strap, belt)
	for at in (-0.62, 0, 0.62):
		d = np.minimum(d, slab(p, (at, 2.56, -1.1), (0.25, 0.27, 0.2), 0.05))
	return d


mold("Vest", *BOX, 0.04, vest, 1800, 2)
mold("Kit", *BOX, 0.04, kit, 1400, 2)
gear += [molded("Vest", "Vest", ARMOR), molded("Kit", "Kit", LEATHER)]

# The cigarette, hanging from the corner of his mouth
lip, tip = HEAD + V((0.12, -0.43, -0.42)), HEAD + V((0.34, -0.5, -1.05))
gear += [stick("Cigarette", lip, tip, 0.1, WHITE, head), ball("Ember", tip, 0.115, (235, 95, 30), head)]


# The gun: hard-edged boxes and tubes in one mesh. Its own frame: the muzzle to -Z, up +Y, the rear grip at 0
def solid(shapes):
	verts, faces = [], []
	for kind, at, size in shapes:
		n, (w, h, l) = len(verts), size
		corners = 4 if kind == "box" else 12
		for z in (-l / 2, l / 2):
			for i in range(corners):
				a = math.tau * (i + 0.5) / corners
				r = math.sqrt(0.5) if kind == "box" else 0.5
				verts.append(V(at) + V((math.cos(a) * r * w, math.sin(a) * r * h, z)))
		faces += [[n + i for i in reversed(range(corners))], [n + corners + i for i in range(corners)]]
		faces += [[n + i, n + (i + 1) % corners, n + corners + (i + 1) % corners, n + corners + i] for i in range(corners)]
	return verts, faces


SPAN = (GRIPS[-1] - GRIPS[1]).length  # the front grip
shapes = [("box", (0, 0.12, -0.7), (0.6, 0.85, 2.4)), ("box", (0, 0.05, 0.8), (0.4, 0.6, 0.7)), ("box", (0, 0.57, -0.7), (0.2, 0.1, 1.3)),  # receiver, stock, sight rail
	("tube", (0, 0.1, -2.7), (0.56, 0.56, 1.8)), ("tube", (0, 0.1, -3.8), (0.34, 0.34, 0.8)),  # shroud, barrel
	("box", (0, 0.1, -4.35), (0.78, 0.78, 0.85)), ("box", (0, 0.6, -4.3), (0.1, 0.26, 0.16))]  # the big square muzzle and its sight
shapes += [("tube", (0, 0.1, -2.05 - i * 0.28), (0.68, 0.68, 0.12)) for i in range(6)]  # cooling rings
keep("Gun", *solid(shapes))
# The ammo belt: rounds side by side, out of the receiver's front and hanging down
links = [(0.3, 0.2), (0.42, 0.17), (0.5, 0.07)] + [(0.52 - i * 0.01, -0.07 - i * 0.14) for i in range(8)]
keep("Belt", *solid([("tube", (x, y, -1.2), (0.12, 0.12, 0.62)) for x, y in links] + [("box", (x, y, -1.2), (0.06, 0.15, 0.3)) for x, y in links]))
back = (GRIPS[1] - GRIPS[-1]).normalized()  # +Z
side = V((0, 1, 0)).cross(back).normalized()
frame = Matrix.Translation(GRIPS[1]) @ Matrix((side, back.cross(side), back)).transposed().to_4x4()
gun = molded("Gun", "Gun", METAL, gun_arm, frame)
gear += [gun, molded("Belt", "Belt", BRASS, gun_arm, frame)]
gear += [p for p in parts if p["name"] == "Pauldron"]


def gap(p, a, b):  # how far p is from the line a..b
	t = max(0, min(1, (p - a).dot(b - a) / (b - a).length_squared))
	return (p - a - (b - a) * t).length


stock, muzzle = frame @ V((0, 0.1, 1.15)), frame @ V((0, 0.1, -4.78))
for pair, side, elbow, fist in arms:
	if pair == "LowerArm":
		clear = min(gap(q, stock, muzzle) for q in (elbow, fist))
		print("clear", side, round(clear, 2), elbow, fist)
		assert clear > 0.65, "the lower fists sit clear of the gun"
for name, (_, faces, _, _) in molds.items():
	print("mesh", name, sum(len(f) - 2 for f in faces), "triangles")
print("in all", sum(sum(len(f) - 2 for f in molds[p["piece"]][1]) for p in parts), "triangles with his gear; gun", round(SPAN, 2), "between grips")

lean = Matrix.Translation(V((0, HIP.y * LONGER, HIP.z))) @ Matrix.Rotation(-LEAN, 4, "X") @ Matrix.Translation(-HIP)
for p in parts:
	if not any(p is q for q in legs):
		p["cf"] = lean @ p["cf"]

save("Ant Major", {"Body": 1, "Head": 1, "Mouth": 1, "Eye": 2, "Pupil": 2, "Right Jaw": 1, "Left Jaw": 1, "Antenna": 1, "Arm": 3, "Forearm": 3, "WeaponArm": 1, "WeaponForearm": 1,
	"Leg": 2, "Shin": 2, "Foot": 4, "Pauldron": 2, "Helmet": 1, "Vest": 1, "Gun": 1, "Cigarette": 1}, 6.8, MESH_IDS, "antMajor", gear)
