# Builds Bumblebee (Kleet) after the pencil sketch: the Beetle's kind of body, rounder, with four fists, two legs and wings.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --python-exit-code 1 -P tools/build-bumblebee.py
#   ->  assets/models/bumblebee/: meshes/<piece>.obj, Bumblebee.blend, sheet.png (front, left, three-quarter, back), Bumblebee.rbxmx (once MESH_IDS is filled)
# Approved 2026-12-19 (docs/big-bugs-plan.md); not in the game yet.
# To fill MESH_IDS: import each .obj with Studio's 3D Importer, copy each MeshPart's MeshId here, run this again.
import math, os, random, sys
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from bugparts import Matrix, V, ball, fore_arm, group, hang, keep, limb, load, mold, molded, molds, save, stick, torso, upper_arm

SKIN, MANE, DARK, LID, WING = (240, 200, 40), (58, 40, 24), (25, 25, 25), (52, 48, 48), (220, 230, 255)
WHITE, BLACK = (245, 242, 235), (8, 6, 10)
MESH_IDS = {"Body": "", "Mane": "", "Eyelid": "", "UpperFur": "", "UpperStripe": "", "ForearmFur": "", "ForearmStripe": "", "LegFur": "", "LegStripe": "", "Foot": "", "RightForearm": "", "LeftForearm": "",
	"Antennae": ""}

# --- torso: a big round chest and back over a small belly. Each line: (height, value), bottom to top
WIDE = [(1.4, 0.82), (2.0, 0.88), (2.4, 0.98), (2.8, 1.3), (3.2, 1.55), (3.6, 1.66), (4.0, 1.68), (5.1, 1.68)]  # half its width
FRONT = [(1.5, 0.1), (1.56, -0.2), (1.64, -0.4), (1.74, -0.55), (1.85, -0.66), (2.0, -0.73), (2.3, -0.79), (2.6, -0.92), (3.0, -1.12), (3.4, -1.22),
	(3.8, -1.2), (4.2, -1.06), (4.5, -0.86), (4.7, -0.65), (4.85, -0.42), (4.94, -0.18), (4.98, 0), (5.0, 0.2)]
BACK = [(1.5, 0.1), (1.54, 0.45), (1.62, 0.7), (1.74, 0.86), (1.9, 0.95), (2.1, 0.98), (2.35, 1.02), (2.6, 1.13), (2.9, 1.31), (3.2, 1.45), (3.5, 1.53), (3.8, 1.53),
	(4.1, 1.44), (4.4, 1.26), (4.6, 1.09), (4.75, 0.91), (4.87, 0.7), (4.95, 0.48), (5.0, 0.22)]

mold("Body", (-1.95, 1.2, -1.5), (1.95, 5.2, 1.8), 0.04, torso(WIDE, FRONT, BACK, 5.0, 3.8, 2.0, 1.5), 5000, 10)

# --- head: a dark face set low in the chest, its round eyes out at the sides
HEAD = V((0, 3.62, -1.33))
EYE = 0.52
# The eyelid: a dome round the eyeball's own middle, just outside it, with a rounded rim. One mesh serves both eyes
RIM, AROUND = 0.085, 32  # how high over the eye's middle it ends; corners a ring
dome = [(math.sin(a), math.cos(a)) for a in (i / 9 * math.acos(RIM / (EYE / 2 + 0.025)) for i in range(1, 10))]
rings = [(r * (EYE / 2 + 0.025), y * (EYE / 2 + 0.025)) for r, y in dome] + [(0.262, RIM - 0.012), (0.23, RIM - 0.012)]
verts = [V((0, EYE / 2 + 0.025, 0))] + [V((r * math.cos(j * math.tau / AROUND), y, r * math.sin(j * math.tau / AROUND))) for r, y in rings for j in range(AROUND)]
verts.append(V((0, RIM - 0.012, 0)))
faces = []
for j in range(AROUND):
	k = (j + 1) % AROUND
	faces += [[0, 1 + k, 1 + j], [len(verts) - 1, len(verts) - 1 - AROUND + j, len(verts) - 1 - AROUND + k]]
	for i in range(1, 1 + (len(rings) - 1) * AROUND, AROUND):
		faces += [[i + j, i + k, i + AROUND + k], [i + j, i + AROUND + k, i + AROUND + j]]
assert all((verts[b] - verts[a]).cross(verts[c] - verts[a]).dot((verts[a] + verts[b] + verts[c]) / 3 - V((0, 0.15, 0))) > 0 for a, b, c in faces), "every side faces out"
keep("Eyelid", verts, faces)
head = ball("Head", HEAD, (1.15, 0.88, 0.95), DARK)
for s, side in ((1, "Right"), (-1, "Left")):
	eye = HEAD + V((s * 0.52, 0, -0.22))
	ball("Eye", eye, EYE, WHITE, head)
	ball("Pupil", eye + V((s * -0.02, 0, -0.19)), 0.21, BLACK, head)
	molded(side + " Eyelid", "Eyelid", LID, head, Matrix.Translation(eye))
# Antennae: the ant's, pointed and bent forward, both in one mesh; thinner and further apart than its own. Thinning flattens
# their bend, so they lean forward to make up for it
APART = 0.11  # how far each is moved out from where thinning leaves it
verts, faces = load("mereum/meshes/Antennae.obj", (0, 10.5, -0.35))  # between their two roots
assert min(abs(v.x) for v in verts) > 0.1, "two antennae, one each side"
keep("Antennae", [V((v.x * 0.45 + math.copysign(APART, v.x), v.y * 0.32, v.z * 0.45)) for v in verts], faces)
molded("Antenna", "Antennae", DARK, head, Matrix.Translation(HEAD + V((0, 0.35, -0.1))) @ Matrix.Rotation(-0.28, 4, "X"))
ball("Mouth", HEAD + V((0, -0.23, -0.4)), (0.34, 0.06, 0.1), BLACK, head)

# --- fur: pointed clumps
def triangles(piece):
	verts, faces, middle, _ = molds[piece]
	return [v + middle for v in verts], [[f[0], f[i], f[i + 1]] for f in faces for i in range(1, len(f) - 1)]


def grow(piece, apart, style, seed=1):
	# Roots clumps all over a piece, this far apart. style(p): None to leave p bare, else the (verts, faces) to add its clump to, the way to comb it and its length
	rng = random.Random(seed)
	verts, tris = triangles(piece)
	roots = []
	for t in rng.choices(tris, [(verts[b] - verts[a]).cross(verts[c] - verts[a]).length for a, b, c in tris], k=20000):
		a, b, c = (verts[i] for i in t)
		u, v = rng.random(), rng.random()
		if u + v > 1:
			u, v = 1 - u, 1 - v
		p = a + (b - a) * u + (c - a) * v
		how = style(p)
		if not how or any((p - q).length < apart for q in roots):
			continue
		roots.append(p)
		(vs, fs), comb, long = how
		out = (b - a).cross(c - a).normalized()
		comb = (comb - out * comb.dot(out)).normalized()
		comb = (comb + out.cross(comb) * rng.uniform(-0.35, 0.35)).normalized()
		side = out.cross(comb)
		long *= rng.uniform(0.8, 1.2)
		wide = rng.uniform(0.57, 0.74) * apart
		n = len(vs)
		for at, w in ((p - out * 0.06 - comb * 0.1, 1), (p + comb * long * 0.45 + out * long * 0.3, 0.8)):  # two diamonds and a point
			vs += [at + side * wide * w, at + out * wide * 0.6 * w, at - side * wide * w, at - out * wide * 0.5 * w]
		vs.append(p + comb * long + out * long * 0.42)
		for i in range(4):
			j = (i + 1) % 4
			fs += [[n + i, n + j, n + 4 + j], [n + i, n + 4 + j, n + 4 + i], [n + 4 + i, n + 4 + j, n + 8]]


# --- four arms, all fists: the lower pair is the upper one at half size, so both share the same meshes
UPPER, LOWER = 1.24, 0.88
mold("UpperArm", (-0.75, -1.8, -0.8), (0.75, 0.7, 0.8), 0.04, upper_arm(UPPER), 1200)
for side, thumb in (("Right", -1), ("Left", 1)):
	mold(side + "Forearm", (-1.1, -2.6, -0.7), (1.1, 0.6, 0.95), 0.035, fore_arm(LOWER, thumb, 1.6), 3000)

# Fur down to the wrists, brown with yellow stripes, each color its own mesh; the fists are bare and black. Grown on the right arm, it serves both
def stripe(piece, brown, yellow, bands, top, end, long, skin_end=None):  # clumps grow from top to end; the skin under them goes on to skin_end
	skin_end = end if skin_end is None else skin_end
	verts, tris = triangles(piece)
	out = [V((0, 0, 0)) for _ in verts]
	for a, b, c in tris:
		for i in (a, b, c):
			out[i] += (verts[b] - verts[a]).cross(verts[c] - verts[a])
	lit = lambda y: any(low < y < high for low, high in bands)
	fur = {}
	for name, want in ((brown, False), (yellow, True)):  # the skin under the fur, lifted just clear of the arm's own
		under = [t for t in tris if (y := sum(verts[i].y for i in t) / 3) > skin_end and lit(y) == want]
		used = {i: at for at, i in enumerate(dict.fromkeys(i for t in under for i in t))}
		fur[want] = ([verts[i] + out[i].normalized() * 0.02 for i in used], [[used[i] for i in t] for t in under])
	grow(piece, 0.19, lambda p: (fur[lit(p.y)], V((0, -1, 0)), long) if end < p.y < top else None)
	keep(brown, *fur[False])
	keep(yellow, *fur[True])


stripe("UpperArm", "UpperFur", "UpperStripe", [(-0.62, -0.15)], 0.5, -UPPER - 0.05, 0.3)
del molds["UpperArm"]  # its fur covers all of it
stripe("RightForearm", "ForearmFur", "ForearmStripe", [(-0.3, 0), (-LOWER + 0.02, -0.6)], 0.2, -LOWER + 0.02, 0.2)

for pair, scale, shoulder, down, out in (
		("Arm", (1, 1, 1), (1.55, 4.0, 0.05), (0.42, -1.12, 0.12), (-0.28, 0.42, -0.72)),
		("LowerArm", (0.5, 0.5, 0.5), (0.9, 2.5, -0.35), (0.34, -0.46, -0.12), (-0.28, 0.24, -0.6))):
	for s, side in ((1, "Right"), (-1, "Left")):
		g = group(side + pair)
		main = s > 0 and pair == "Arm"  # the arm the game swings for an attack
		a, d, o = (V((s * x, y, z)) for x, y, z in (shoulder, down, out))
		elbow = a + d.normalized() * UPPER * scale[0]
		frame = hang(a, elbow)
		upper = molded("WeaponArm" if main else "Arm", "UpperFur", MANE, g, frame, scale)
		molded("Stripe", "UpperStripe", SKIN, upper, frame, scale)  # rides on the arm
		# turned about itself, so the palms face each other and the thumbs are on top
		frame = hang(elbow, elbow + o) @ Matrix.Rotation(s * -1.3, 4, "Y")
		lower = molded("WeaponForearm" if main else "Forearm", side + "Forearm", DARK, g, frame, scale)
		molded("Fur", "ForearmFur", MANE, lower, frame, scale)
		molded("Stripe", "ForearmStripe", SKIN, lower, frame, scale)

# --- wings: folded back over him, the tips raised, sloping down to the outside, traced from Rafa's red lines on the side and front views
WING_SIZE, ROOT, TIP, SLOPE = (0.93, 1.96, 0.12), (0.92, 4.74, -0.12), (1.17, 5.42, 1.74), 0.5


def wing(s):  # its frame: X across it, Y from root to tip
	root, tip = (V((s * x, y, z)) for x, y, z in (ROOT, TIP))
	along = (tip - root).normalized()
	across = V((s * math.cos(SLOPE), -math.sin(SLOPE), 0))
	across = (across - along * across.dot(along)).normalized()
	return Matrix.Translation((root + tip) / 2) @ Matrix((across, along, across.cross(along))).transposed().to_4x4()


TO_WING = wing(1).inverted()


def under_wing(p):  # where a clump would stab up through it. Those in front of it fall over its root, so it grows out of the fur
	at = TO_WING @ V((abs(p.x), p.y, p.z))
	return abs(at.z) < 0.6 and at.y < 0.35 and (at.x / WING_SIZE[0]) ** 2 + (at.y / WING_SIZE[1]) ** 2 < 0.25


# --- the torso's fur, combed away from his face: a yellow ruff round it, a dark mane behind that, then yellow with two
# brown stripes (in the mane's mesh, for its color)
def near(p, a, b):  # how far p is from the line a..b
	t = max(0, min(1, (p - a).dot(b - a) / (b - a).length_squared))
	return (p - a - (b - a) * t).length


def is_mane(p):
	d = (p - V((0, 3.5, 0.1))).normalized()
	return p.y > 2.45 and math.radians(58) < math.acos(max(-1, min(1, -d.z))) < math.radians(108)


def is_stripe(p):  # traced from Rafa's purple lines: one arched across his back, one all the way round his belly, lower in front
	return (p.z > 0.1 and 3.47 - 0.16 * p.x ** 2 < p.y < 4.1 - 0.25 * p.x ** 2) or 2.11 + 0.12 * p.z < p.y < 2.54 + 0.16 * p.z


def coat(p):
	if under_wing(p) or (p - HEAD).length < 0.62 or any(near(V((abs(p.x), p.y, p.z)), V(m), V(n)) < r for m, n, r in (  # bare under the wings, head, arms and legs
			((1.55, 4.0, 0.05), (1.9, 3.0, 0.15), 0.42), ((0.9, 2.5, -0.35), (1.2, 2.1, -0.45), 0.24), ((0.48, 1.85, 0.1), (0.6, 1.05, -0.22), 0.3))):
		return None
	mane = is_mane(p)
	brown = mane or is_stripe(p - V((0, 0.15, 0)))  # a clump shows lower than its root
	return fur["Mane" if brown else "Body"], (p - HEAD).normalized() + V((0, -0.5, 0)), 0.56 if mane else 0.4 if p.z > -0.4 else 0.34


fur = {"Body": ([], []), "Mane": ([], [])}
verts, tris = triangles("Body")
for t in tris:
	a, b, c = (verts[i] for i in t)
	middle = (a + b + c) / 3
	vs, fs = fur["Mane" if is_mane(middle) or is_stripe(middle) else "Body"]
	fs.append([len(vs), len(vs) + 1, len(vs) + 2])
	vs += [a, b, c]
grow("Body", 0.23, coat)
for name, color in (("Body", SKIN), ("Mane", MANE)):
	keep(name, *fur[name])
	molded(name, name, color)
for name, (_, faces, _, _) in molds.items():
	print("mesh", name, len(faces), "faces")
	assert len(faces) < 20000, "more triangles than Roblox takes in one mesh"

# --- two legs on blocky feet, bent as the Beetle's are, striped as the arms are. Thigh and shin are as long, so the same two
# meshes cover all four
LEG = 0.87
mold("Leg", (-0.5, -1.35, -0.5), (0.5, 0.5, 0.5), 0.04, lambda p, step: limb(p, (0, 0, 0), (0, 0.12 - LEG, 0), 0.33, 0.29), 1300)  # ends short, inside the foot; fewer triangles would streak the stripes
stripe("Leg", "LegFur", "LegStripe", [(-0.4, -0.1)], 0.3, -LEG * 0.6, 0.28, -2)
del molds["Leg"]  # its fur covers all of it
# The foot: a block narrowing to the heel. Corners: front then back, each left-bottom, right-bottom, right-top, left-top
FOOT = [V((x * wide / 2, y, z)) for z, wide in ((-0.525, 0.74), (0.525, 0.44)) for x, y in ((-1, -0.2), (1, -0.2), (1, 0.2), (-1, 0.2))]
sides = [[0, 3, 2, 1], [4, 5, 6, 7], [0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]]
assert all((FOOT[b] - FOOT[a]).cross(FOOT[c] - FOOT[a]).dot(FOOT[a] + FOOT[c]) > 0 for a, b, c, _ in sides), "every side faces out"
keep("Foot", FOOT, sides)
for s, side in ((1, "Right"), (-1, "Left")):
	g = group(side + "Leg")
	hip, knee, ankle = V((s * 0.48, 1.85, 0.1)), V((s * 0.6, 1.05, -0.22)), V((s * 0.62, 0.24, 0.1))
	leg = stick("Leg", hip, knee, 0.48, MANE, g)
	ball("Hip", hip, 0.48, MANE, leg)
	molded("Fur", "LegFur", MANE, leg, hang(hip, knee), (0.8, 1, 0.8))
	molded("Stripe", "LegStripe", SKIN, leg, hang(hip, knee), (0.8, 1, 0.8))
	shin = stick("Shin", knee, ankle, 0.43, MANE, g)
	ball("Knee", knee, 0.5, MANE, shin)
	molded("Fur", "LegFur", MANE, shin, hang(knee, ankle), (0.8, 1, 0.8))
	molded("Stripe", "LegStripe", SKIN, shin, hang(knee, ankle), (0.8, 1, 0.8))
	molded("Foot", "Foot", SKIN, g, Matrix.Translation(V((s * 0.66, 0.2, -0.12))) @ Matrix.Rotation(s * -0.15, 4, "Y"))

for s, side in ((1, "Right"), (-1, "Left")):
	ball("Wing", (0, 0, 0), WING_SIZE, WING, group(side + "Wing"), wing(s))

save("Bumblebee", {"Body": 1, "Mane": 1, "Head": 1, "Mouth": 1, "Eye": 2, "Pupil": 2, "Right Eyelid": 1, "Left Eyelid": 1, "Arm": 3, "Forearm": 3, "WeaponArm": 1, "WeaponForearm": 1,
	"Leg": 2, "Shin": 2, "Foot": 2, "Stripe": 12, "Fur": 8, "Wing": 2, "Antenna": 1}, 6.0, MESH_IDS)
