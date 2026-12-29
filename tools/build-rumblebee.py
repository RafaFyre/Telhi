# Builds the Rumblebee, the bees' biggest: a hunched bruiser after Rafa's five pictures (docs/img/big-bugs/rumblebee-*.webp), in the Bumblebee's fur (Rafa, 2026-12-29: no painted texture), and with a Super Masher. No flags, though the pictures have them (Rafa, same day). The Rumblebee Shotgunner is the same bee with steel pauldrons and boots.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --python-exit-code 1 -P tools/build-rumblebee.py
#   ->  assets/models/rumblebee/ and rumblebee-shotgunner/: meshes/<piece>.obj, Rumblebee.blend, sheet.png (front, left, three-quarter, back), film.rbxmx (for tools/film-hero.mjs --model), Rumblebee.rbxmx (once every ID is in)
#       assets/models/big-bugs-upload/rumblebee/: what to upload, named BB_rumblebee_<piece>
# After the upload: the IDs go in big-bugs-upload/ids.txt; run this again, copy Rumblebee.rbxmx and Rumblebee Shotgunner.rbxmx to src/shared/Models/Bugs, and in Units.luau give each the model of his own name and no look.
import math, os, shutil, sys
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bugparts
from beeparts import BLACK, DARK, LID, MANE, SKIN, eye_molds, eyes, foot, grow, leg_fur, near, skins, stripe
from bugparts import Matrix, V, ball, blend, egg, fore_arm, group, hand, hang, keep, limb, mold, molded, molds, parts, save, stick, upper_arm

UPLOAD = os.path.join(bugparts.MODELS, "big-bugs-upload")
with open(os.path.join(UPLOAD, "ids.txt"), encoding="utf8") as f:
	IDS = dict(l.strip().split(" = ") for l in f if " = " in l)
WING = (220, 230, 255)
BIG = 1.3  # how many times the Bumblebee's his limbs and tufts are: they're the same meshes

# --- the body: a great hunched chest over a pointed abdomen that hangs behind his legs
HEAD = V((0, 4.4, -1.55))
OVAL = V((1.57, 1.04, 1.01))
HIP = V((0.52, 1.95, 0.05))


def torso(p, step):
	d = blend(egg(p, (0, 4.4, 0.05), (2.0, 1.75, 1.6)), egg(p, (0, 5.05, 0.6), (1.7, 1.3, 1.35)), 0.4)
	d = blend(d, egg(p, (0, 3.5, -0.4), (1.65, 1.0, 1.1)), 0.4)
	rear = blend(egg(p, (0, 2.35, 0.95), (1.4, 1.3, 1.35)), limb(p, (0, 2.0, 1.3), (0, 0.85, 2.0), 0.9, 0.12), 0.4)
	return blend(d, rear, 0.12)  # (a crease between the two)


mold("Body", (-2.4, 0.4, -2.1), (2.4, 6.7, 2.6), 0.06, torso, 900, 4)


def ahead(p):  # radians round him from straight ahead of his face
	return math.acos(max(-1, min(1, -(p - V((0, 4.3, 0.1))).normalized().z)))


def is_brown(p):  # the mane, a stripe across his back, his chest under the ruff, and one round his abdomen; the rest is yellow
	if p.y < 3.0:
		return 1.55 < p.y - 0.08 * p.z < 2.25
	face = p - HEAD
	if p.z < -0.35 and V((face.x * 0.8, face.y, face.z * 0.75)).length < 1.42:
		return False
	return p.z < 0.45 or not 4.45 < p.y + 0.12 * p.x * p.x < 5.35


def is_mane(p):
	return p.y > 4.75 and 0.75 < ahead(p) < 2.2 and is_brown(p)


def bare(p):  # behind his head, and where his arms and legs are
	q, h = V((abs(p.x), p.y, p.z)), p - HEAD
	return (h.x / 0.74) ** 2 + (h.y / 0.48) ** 2 + (h.z / 0.6) ** 2 < 1 or any(near(q, V(a), V(b)) < r for a, b, r in (
		((1.72, 4.6, 0.1), (2.67, 3.1, 0.15), 0.5), ((1.3, 3.3, -0.9), (1.8, 2.75, -1.2), 0.28), (HIP, (0.7, 1.15, -0.5), 0.34)))


def coat(p):
	if bare(p) or is_mane(p):
		return None
	brown = is_brown(p - V((0, 0.2, 0)))  # a clump shows lower than its root
	return fur["Mane" if brown else "Body"], (p - HEAD).normalized() + V((0, -0.5, 0)), 0.5


def shards(p):  # the mane: ragged locks up over his shoulders and hump
	return (fur["Mane"], (p - HEAD).normalized() + V((0, 0.9, 0)), 1.1) if is_mane(p) and not bare(p) else None


fur = skins(is_brown)
grow("Body", 0.352, coat)
grow("Body", 0.33, shards, size=0.55)
for name, color in (("Body", SKIN), ("Mane", MANE)):
	keep(name, *fur[name])
	molded(name, name, color)

# --- the head: the bees' own plain dark oval and round eyes (bee_head), at his size
SIZE = 1.36  # how many times theirs his face is
eye_molds()
head = ball("Head", HEAD, OVAL, DARK, piece="Round")
eyes(HEAD + V((0, 0, -0.24)), 0.71, LID, head, SIZE, -0.16, 1.08, 0.3)  # the lids tip forward, over the tops of the pupils, and down to the middle: always angry (Rafa)
# His own antennae: low on his forehead, a short piece up and a little back, then sharply bent forward and down like a 7, as a real bee's are (Rafa's sketch)
verts, faces, AROUND = [], [], 8
for s in (1, -1):
	path = [V((s * x, y, z)) for x, y, z in ((0.22, 0.2, -0.5), (0.55, 1.15, -0.24), (1.2, 0.86, -1.4), (1.24, 0.84, -1.47))]
	first, ways = len(verts), [(b - a).normalized() for a, b in zip(path, path[1:])]
	for k, (at, thick) in enumerate(zip(path, (0.085, 0.07, 0.062, 0.03))):
		before, after = ways[max(k - 1, 0)], ways[min(k, 2)]
		side = ways[0].cross(ways[1]).normalized()  # across the bend, the same all along
		up = side.cross((before + after).normalized()) / max(0.5, (before + after).length / 2)  # wider where it bends, so neither half looks pinched
		verts += [at + (side * math.cos(a) + up * math.sin(a)) * thick for a in (m * math.tau / AROUND for m in range(AROUND))]
	rings = [[first + AROUND * k + m for m in range(AROUND)] for k in range(4)]
	faces += [rings[0][::-1], rings[3]] + [[a[m], a[(m + 1) % AROUND], b[(m + 1) % AROUND], b[m]] for a, b in zip(rings, rings[1:]) for m in range(AROUND)]
middle = sum(verts[:AROUND], V((0, 0, 0))) / AROUND
if sum((verts[m] - middle).cross(verts[m + 1] - middle).dot(V((0.4, 1.3, -0.3))) for m in range(AROUND - 1)) < 0:  # every side faces out
	faces = [f[::-1] for f in faces]
keep("Antennae", verts, faces)
molded("Antenna", "Antennae", DARK, head, Matrix.Translation(HEAD))
ball("Mouth", HEAD + V((0, -0.27, -0.42)), (0.46, 0.07, 0.1), BLACK, head)

# --- four arms, the lower pair the same at less than half size, in the Bumblebee's own fur (uploaded already: made just as build-bumblebee.py does). The fists are apart, so they turn at the wrist (Gear.luau)
UPPER, LOWER = 1.24, 0.88
mold("UpperArm", (-0.75, -1.8, -0.8), (0.75, 0.7, 0.8), 0.04, upper_arm(UPPER), 150)
mold("RightForearm", (-1.1, -2.6, -0.7), (1.1, 0.6, 0.95), 0.035, fore_arm(LOWER, -1, 1.6), 450)
stripe("UpperArm", "UpperFur", "UpperStripe", [(-0.62, -0.15)], 0.5, -UPPER - 0.05, 0.3)
stripe("RightForearm", "ForearmFur", "ForearmStripe", [(-0.3, 0), (-LOWER + 0.02, -0.6)], 0.2, -LOWER + 0.02, 0.2)
del molds["UpperArm"], molds["RightForearm"]
for side, thumb in (("Right", -1), ("Left", 1)):
	mold(side + "Fist", (-1.3, -2.1, -0.9), (1.3, 0.6, 1.5), 0.045, lambda p, step: blend(limb(p, (0, 0.15, 0), (0, -0.3, 0), 0.4, 0.42), hand(p, -0.1, 1.16, thumb, 1.55 if thumb < 0 else 1.2, thick=0.185), 0.2), 420, 2)
for pair, size, shoulder, down, out in (
		("Arm", 1, (1.72, 4.6, 0.1), (0.95, -1.5, 0.05), (-0.05, -1.3, -0.5)),
		("LowerArm", 0.46, (1.3, 3.3, -0.9), (0.5, -0.55, -0.3), (-0.55, 0.1, -0.5))):
	for s, side in ((1, "Right"), (-1, "Left")):
		g, scale = group(side + pair), (BIG * size,) * 3
		main = s > 0 and pair == "Arm"  # the arm the game swings for an attack
		a, d, o = (V((s * x, y, z)) for x, y, z in (shoulder, down, out))
		elbow = a + d.normalized() * UPPER * scale[0]
		wrist = elbow + o.normalized() * LOWER * scale[0]
		upper = molded("WeaponArm" if main else "Arm", "UpperFur", MANE, g, hang(a, elbow), scale)
		molded("Stripe", "UpperStripe", SKIN, upper, hang(a, elbow), scale)  # rides on the arm
		frame = hang(elbow, wrist) @ Matrix.Rotation(s * -1.2, 4, "Y")  # thumbs forward, palms in
		fore = molded("WeaponForearm" if main else "Forearm", "ForearmFur", MANE, g, frame, scale)
		molded("Stripe", "ForearmStripe", SKIN, fore, frame, scale)
		if pair == "Arm":  # the fur is hollow, and a hard bend would show it
			ball("Elbow", elbow, 1.04, MANE, fore)
			stick("Bone", elbow, wrist, 0.92, MANE, fore)
		fist = molded("Hand", side + "Fist", DARK, fore, frame @ Matrix.Translation((0, -LOWER * scale[0], 0)), (size,) * 3)
		fist["joint"] = -molds[side + "Fist"][2] * size


# --- wings: standing up out of his mane
for s, side in ((1, "Right"), (-1, "Left")):
	root, tip = V((s * 0.7, 5.3, 0.85)), V((s * 1.45, 7.15, 1.9))
	along = (tip - root).normalized()
	across = V((s * 0.88, -0.48, 0))
	across = (across - along * across.dot(along)).normalized()
	ball("Wing", (0, 0, 0), (1.15, (tip - root).length, 0.13), WING, group(side + "Wing"), Matrix.Translation((root + tip) / 2) @ Matrix((across, along, across.cross(along))).transposed().to_4x4(), "Round")

# --- two bent legs in the Bumblebee's striped fur, on his blocky feet: short and thin under all that
leg_fur()
foot()
LEG = 0.87  # leg_fur's own length
for s, side in ((1, "Right"), (-1, "Left")):
	g = group(side + "Leg")
	hip, knee, ankle = V((s * HIP.x, HIP.y, HIP.z)), V((s * 0.7, 1.15, -0.5)), V((s * 0.74, 0.28, 0.05))
	for name, joint, a, b in (("Leg", "Hip", hip, knee), ("Shin", "Knee", knee, ankle)):
		it, scale = stick(name, a, b, 0.48, MANE, g), (0.9, (b - a).length / LEG, 0.9)
		ball(joint, a, 0.52, MANE, it)
		molded("Fur", "LegFur", MANE, it, hang(a, b), scale)
		molded("Stripe", "LegStripe", SKIN, it, hang(a, b), scale)
	molded("Foot", "Foot", SKIN, g, Matrix.Translation(V((s * 0.78, 0.22, -0.18))) @ Matrix.Rotation(s * -0.15, 4, "Y"), (1.1,) * 3)

# --- the files
OWN = ("Body", "Mane", "Antennae", "RightFist", "LeftFist", "Pauldron", "Boot")
for piece in ("UpperFur", "UpperStripe", "ForearmFur", "ForearmStripe", "LegFur", "LegStripe", "Foot", "Round", "Eyelid"):  # the same as what was uploaded, or his would be stretched
	verts, _ = bugparts.load(f"bumblebee/meshes/{piece}.obj", (0, 0, 0))
	size = V([max(v[i] for v in verts) - min(v[i] for v in verts) for i in range(3)])
	assert (size - molds[piece][3]).length < 1e-3, (piece, "isn't the Bumblebee's any more")
with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "build-bumblebee.py"), encoding="utf8") as f:
	text = f.read()
BUMBLEBEE = eval(text[text.index("MESH_IDS = ") + 11:text.index("# --- torso")])
FURRY = {"Body": 1, "Mane": 1, "Head": 1, "Mouth": 1, "Eye": 2, "Pupil": 2, "Right Eyelid": 1, "Left Eyelid": 1, "Antenna": 1, "Arm": 3, "Forearm": 3, "WeaponArm": 1, "WeaponForearm": 1, "Hand": 4, "Elbow": 2, "Bone": 2,
	"Wing": 2, "Leg": 2, "Shin": 2, "Foot": 2, "Fur": 4, "Stripe": 12}


def write(name, counts):
	for ob in list(bugparts.bpy.data.objects):  # the version before
		bugparts.bpy.data.objects.remove(ob)
	ids = {piece: IDS.get("BB_rumblebee_" + piece, "") if piece in OWN else BUMBLEBEE[piece] for piece in molds if piece not in bugparts.SHARED_IDS}
	save(name, counts, 7.6, ids, "bumblebee")
	total = sum(len(f) - 2 for p in parts for f in molds[p["piece"]][1])
	assert total <= 15968, (total, "is more than the Bumblebee has (Rafa)")
	out = os.path.join(bugparts.MODELS, name.lower().replace(" ", "-"))
	with open(os.path.join(out, "film.rbxmx"), "w", encoding="utf8") as f:  # the model as the game would have it, each MeshId its piece's name
		f.write('<roblox version="4">\n' + bugparts.xml(bugparts.root, {piece: piece for piece in molds}).removesuffix("</Item>\n") + '<Item class="StringValue"><Properties><string name="Name">Walk</string><string name="Value">bumblebee</string></Properties></Item>\n</Item>\n</roblox>\n')
	up = os.path.join(UPLOAD, "rumblebee")
	os.makedirs(up, exist_ok=True)
	for piece in OWN:
		if piece in molds:
			target = os.path.join(up, f"BB_rumblebee_{piece}.obj")
			shutil.copyfile(os.path.join(out, "meshes", piece + ".obj"), target)
			bugparts.named(target)


write("Rumblebee", FURRY)

# --- the Shotgunner: the same bee in steel (Rafa, 2026-12-29): great rectangular pauldrons, bent as an octagon's sides are, and boots
STEEL = (104, 110, 122)
R, INNER, LOW, DEEP, THICK, RIM, RISE = 1.12, -0.8, -1.2, 1.4, 0.13, 0.17, 0.09  # the octagon's inner half-width round the shoulder; how far the plate goes in over it and down the arm; half its length; its raised middles
BENT = 0.41421  # tan 22.5: where an octagon's corners are


def bend(r):  # seen from ahead: over the shoulder, a slanted side, down the arm
	return [V((INNER, r, 0)), V((r * BENT, r, 0)), V((r, r * BENT, 0)), V((r, LOW, 0))]


verts, faces = [], []
for r in (R + THICK, R):
	verts += [p + V((0, 0, z)) for p in bend(r) for z in (-DEEP, DEEP)]
for k in range(3):
	a, b, c, d = 2 * k, 2 * k + 2, 2 * k + 3, 2 * k + 1
	faces += [[8 + i for i in (a, b, c, d)], [a, b, 8 + b, 8 + a], [d, c, 8 + c, 8 + d]]
	way = (verts[b] - verts[a]).normalized()
	out = V((-way.y, way.x, 0))
	rings = [[a, b, c, d]]
	for off, rim in ((0, RIM), (RISE, RIM + 0.07)):
		rings.append(list(range(len(verts), len(verts) + 4)))
		verts += [verts[i] + way * rim * x + V((0, 0, rim * z)) + out * off for i, x, z in ((a, 1, 1), (b, -1, 1), (c, -1, -1), (d, 1, -1))]
	faces += [[o[i], o[(i + 1) % 4], n[(i + 1) % 4], n[i]] for o, n in zip(rings, rings[1:]) for i in range(4)] + [rings[2]]
faces += [[0, 1, 9, 8], [6, 7, 15, 14]]
bugparts.cut("Pauldron", verts, faces, math.inf)

verts, faces = [], []
for z, wide, side, top in ((-0.88, 0.36, 0.2, 0.3), (-0.62, 0.5, 0.28, 0.42), (-0.05, 0.5, 0.34, 0.58), (0.5, 0.44, 0.3, 0.5)):  # from toe to heel: half its width, how high its sides go, and its top
	verts += [V((x * wide, y, z)) for x, y in ((-1, 0), (1, 0), (1, side), (0.66, top), (-0.66, top), (-1, side))]
faces += [[0, 1, 2, 3, 4, 5], [18, 19, 20, 21, 22, 23]] + [[6 * k + i, 6 * k + (i + 1) % 6, 6 * k + 6 + (i + 1) % 6, 6 * k + 6 + i] for k in range(3) for i in range(6)]
for y, r, z in ((0.35, 0.44, 0.06), (0.7, 0.47, -0.1), (0.95, 0.62, -0.22)):  # its shaft, as octagonal, wider at the top, leaning as his shin does
	verts += [V((r * math.cos(a), y, z + r * math.sin(a))) for a in ((i + 0.5) * math.tau / 8 for i in range(8))]
faces += [list(range(24, 32)), list(range(40, 48))] + [[24 + 8 * k + i, 24 + 8 * k + (i + 1) % 8, 32 + 8 * k + (i + 1) % 8, 32 + 8 * k + i] for k in range(2) for i in range(8)]
bugparts.cut("Boot", verts, faces, math.inf)
bugparts.crisp.update(("Pauldron", "Boot"))

trunk = next(p for p in parts if p["name"] == "Body")
for s in (1, -1):  # on his body, not his arms, which turn under them: on the arm, the left one hits his shield
	out, up = V((s * 0.92, -0.4, 0)).normalized(), V((s * 0.4, 0.92, 0)).normalized()
	molded("Armor", "Pauldron", STEEL, trunk, Matrix.Translation(V((s * 1.85, 4.6, 0.1))) @ Matrix((out, up, out.cross(up))).transposed().to_4x4())
for g in bugparts.root["kids"]:
	for foot_ in [k for k in g["kids"] if k["name"] == "Foot"]:
		s = 1 if foot_["cf"].translation.x > 0 else -1
		g["kids"].remove(foot_)
		parts.remove(foot_)
		molded("Foot", "Boot", STEEL, g, Matrix.Translation(V((s * 0.78, 0, -0.05))) @ Matrix.Rotation(s * -0.15, 4, "Y"))
del molds["Foot"]
write("Rumblebee Shotgunner", FURRY | {"Armor": 2})
