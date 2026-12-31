# Builds three minibosses (Rafa, 2026-12-29): the ants' Super Major, the mammals' Giant Rabbit, the fleas' Flea Blademaster. Each is an uploaded bug's own body (the Ant Major's, Flea1's) with painted armor of his own, made with Kett's plates and paints (build-kett.py).
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --factory-startup --python-exit-code 1 -P tools/build-minibosses.py -- super-major (or giant-rabbit, flea-blademaster)
#   ->  assets/models/<name>/: meshes/<piece>.obj, <Name>.blend, sheet.png (front, left, three-quarter, back), film.rbxmx (for tools/film-hero.mjs --model), <Name>.rbxmx (once every ID is in)
#       assets/models/big-bugs-upload/<name>/: what to upload, named BB_<name>_<piece>, and the one picture they share
# After the upload: the IDs go in big-bugs-upload/ids.txt; run this again, copy <Name>.rbxmx to src/shared/Models/Bugs, and in Units.luau give him it for a model, with no look or armor.
import math, os, shutil, sys
sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import bmesh, bpy, numpy as np
from mathutils import Matrix, Vector as V
from mathutils.bvhtree import BVHTree
import beeparts, bugparts
from bugparts import ball, blend, egg, limb, molded, molds, parts, stick

BOSS = sys.argv[sys.argv.index("--") + 1]
NAME = {"super-major": "Super Major", "giant-rabbit": "Giant Rabbit", "flea-blademaster": "Flea Blademaster"}[BOSS]
TAG = BOSS.replace("-", "")
UPLOAD = os.path.join(bugparts.MODELS, "big-bugs-upload", BOSS)
os.makedirs(UPLOAD, exist_ok=True)
with open(os.path.join(bugparts.MODELS, "big-bugs-upload", "ids.txt"), encoding="utf8") as f:
	IDS = dict(l.strip().split(" = ") for l in f if " = " in l)
SIZE, MID = 1024, (0, 3.6, 0.3)
WHITE = (255, 255, 255)
FLEA = BOSS == "flea-blademaster"


def source(file, start, end):
	with open(os.path.join(HERE, file), encoding="utf8") as f:
		text = f.read()
	i = text.index(start) if start else 0
	return text[i:text.index(end, i)]


KETT = "build-kett.py"
exec(source(KETT, "# --- shapes", "# --- the shell").replace("V((0, 3.6, 0.3))", "V(MID)"))  # solid, loft, box, slab, trim, band, ring, noise, the metals

# --- his body, as it's uploaded
base = {"__file__": os.path.join(HERE, "build-flea.py" if FLEA else "build-ant-major.py"), "__name__": "part"}
exec(source("build-flea.py", None, '\nsave("Flea1"') if FLEA else source("build-ant-major.py", None, "# --- gear."), base)


def drop(gone):  # takes parts off him, and the meshes nothing uses any more
	for it in [bugparts.root, *bugparts.root["kids"], *parts]:
		it["kids"] = [k for k in it["kids"] if not gone(k)]
	left, todo = set(), [bugparts.root]
	while todo:
		it = todo.pop()
		left.add(id(it))
		todo += it["kids"]
	parts[:] = [p for p in parts if id(p) in left]


def find(name):
	return next(p for p in parts if p["name"] == name)


def origin(p):  # where its mold's own origin is, and how many times that mold's size it is
	scale = V([a / b for a, b in zip(p["size"], molds[p["piece"]][3])])
	return p["cf"] @ Matrix.Translation(-V([a * b for a, b in zip(molds[p["piece"]][2], scale)])), scale


def down(p):  # a stick's frame: its top at 0, its -Y along it
	return bugparts.hang(p["cf"] @ V((-p["size"].x / 2, 0, 0)), p["cf"] @ V((p["size"].x / 2, 0, 0)))


def cloth(dark, mid, pale, edge):  # woven: finer and flatter than metal
	def paint(p, n):
		c = ramp(rough(p, 1.1, 5), [(0.25, dark), (0.5, mid), (0.78, pale)])
		return c * (0.92 + 0.16 * noise(p * np.array([1, 0.15, 1]), 26, 9))[:, None]
	paint.edge = edge
	return paint


def furry(dark, mid, pale, belly=None, scale=1.0):  # short hair lying down and back; belly(p) -> 0..1, how pale it is there
	def paint(p, n):
		streak = rough(p * np.array([1, 0.45, 0.35]) * scale, 7, 11)
		c = ramp(0.55 * streak + 0.45 * rough(p * scale, 1.4, 4), [(0.28, dark), (0.5, mid), (0.72, pale)])
		return c if belly is None else mix(c, np.array((206, 196, 178)) * (0.8 + 0.35 * streak)[:, None], belly(p))
	paint.edge = None
	return paint


def sheet(piece, rows, thick, paint):  # a plate seen from both sides: cloth, or one that hangs free
	slab(piece, rows, thick, paint, lined=len(rows) - 1)


def around(verts, faces, mid):  # -> f(angle, height, off): angle 0 ahead, 90 to his right, on him or off studs out
	skin = BVHTree.FromPolygons(verts, faces)

	def f(a, h, off):
		way, at = V((math.sin(math.radians(a)), 0, -math.cos(math.radians(a)))), V((0, h, mid))
		return at + way * ((skin.ray_cast(at, way)[0] - at).length + off)
	return f


def plate(piece, a0, a1, h0, h1, off, thick, paint, edge=None, count=6, bow=0.0, keel=0.0, crest=False):
	# a plate laid round his trunk from angle a0 to a1 and height h0 to h1. bow: how much its lower edge dips in front; keel: how far it comes to an edge ahead
	turn = [a1 + (a0 - a1) * i / count for i in range(count + 1)]
	low = lambda a: h0 - bow * math.cos(math.radians(a))
	at = lambda a, k: chest(a, low(a) + (h1 - low(a)) * k, off + (1 - k) * 0.06 + keel * max(0, 1 - abs(a) / 48) * math.sin(math.pi * min(1, k + 0.15)))
	slab(piece, [[at(a, k) for a in turn] for k in (0, 0.33, 0.67, 1)], thick, paint, lined=1)
	if edge:
		trim(piece, [at(a, 0.04) for a in turn], [chest(a, h0, 1) - chest(a, h0, 0) for a in turn], 0.12, thick * 0.2 + 0.13, edge, over=True)
		if crest:
			trim(piece, [at(a, 0.98) for a in turn], [chest(a, h0, 1) - chest(a, h0, 0) for a in turn], 0.12, thick * 0.2 + 0.1, edge, over=True)


def slug(piece, at, way, long, r, brass, lead):  # a round, base at `at`, pointing along way
	way = V(way).normalized()
	cf = Matrix.Translation(at) @ way.to_track_quat("Y", "X").to_matrix().to_4x4()
	loft(piece, [[cf @ v for v in ring(y * long, r * k, 6)] for y, k in ((0, 1.12), (0.07, 1.12), (0.07, 0.96), (0.68, 0.96))], brass, buried=True)
	loft(piece, [[cf @ v for v in ring(y * long, r * k, 6)] for y, k in ((0.66, 0.8), (0.86, 0.66), (1, 0.2))], lead)


WORN = []  # (piece, the part it rides on, its frame, its scale)
OWN = []  # his own pieces, in order: how the picture tells them apart

if not FLEA:
	SKIN = base["SKIN"]
	drop(lambda p: p["name"] in ("Pauldron", "Eye", "Pupil", "Foot", "Ankle") or "Eyelid" in p["name"])
	del molds["Pauldron"]
	beeparts.eye_molds()
	body, head, HEAD = find("Body"), find("Head"), base["HEAD"].copy()
	chest = around([body["cf"] @ v for v in molds["Body"][0]], molds["Body"][1], 0.15)
	legs = [p for p in parts if p["name"] in ("Leg", "Shin", "Hip", "Knee", "Ankle")]


def trousers(paint, belt, buckle, pouch):  # a seat round his hips, and a belt
	seat = [[chest(a, h, 0.09) for a in range(0, 360, 24)] for h in (2.9, 2.5, 2.15)]
	skin = BVHTree.FromPolygons([body["cf"] @ v for v in molds["Body"][0]], molds["Body"][1])
	for low in (18, 40, 62, 82):
		at, rings = V((0, 2.15, 0.15)), []
		for a in range(0, 360, 24):
			way = V((math.sin(math.radians(a)) * math.cos(math.radians(low)), -math.sin(math.radians(low)), -math.cos(math.radians(a)) * math.cos(math.radians(low))))
			rings.append(at + way * ((skin.ray_cast(at, way)[0] - at).length + 0.09))
		seat.append(rings)
	loft("Plate", seat, paint, buried=True)
	loft("Plate", [[chest(a, h, off) for a in range(0, 360, 24)] for h, off in ((2.26, 0.1), (2.28, 0.22), (2.56, 0.22), (2.58, 0.1))], belt, True, lambda i, j: i == 3)
	for a, size, how in ((0, (0.34, 0.24, 0.07), buckle), (0, (0.19, 0.12, 0.09), coal), (38, (0.22, 0.24, 0.16), pouch), (-38, (0.22, 0.24, 0.16), pouch), (68, (0.22, 0.24, 0.16), pouch), (-68, (0.22, 0.24, 0.16), pouch)):
		box("Plate", Matrix.Translation(chest(a, 2.42 if a == 0 else 2.36, 0.24)) @ Matrix.Rotation(-math.radians(a), 4, "Y"), size, how)


def leg_armor(cloth_paint, main, light, sole, front, wide):
	loft("Thigh", [ring(y, r, 8) for y, r in ((0.25, 0.4), (0.1, 0.52), (-0.5, 0.56), (-1.0, 0.5), (-1.2, 0.4))], cloth_paint, buried=True)
	band("Thigh", [ring(y, r, 8) for y, r in ((-0.25, 0.6), (-0.8, 0.58), (-0.8, 0.44), (-0.25, 0.44))], main)
	loft("Greave", [ring(y, r, 8) for y, r in ((0.42, 0.34), (0.2, 0.49), (-0.2, 0.52), (-0.95, 0.42), (-1.0, 0.3))], cloth_paint, buried=True)
	band("Greave", [ring(y, r, 8) for y, r in ((-0.22, 0.53), (-0.92, 0.48), (-0.92, 0.36), (-0.22, 0.36))], main)
	for y, r in ((-0.32, 0.55), (-0.82, 0.51)):
		band("Greave", [ring(y + d, r + o, 8) for d, o in ((0.06, -0.02), (0.04, 0.04), (-0.04, 0.04), (-0.06, -0.02), (-0.06, -0.1), (0.06, -0.1))], light)
	loft("Greave", [[V((x * k, y * k + 0.02, z)) for x, y in ((-0.2, 0.36), (0.2, 0.36), (0.4, 0.05), (0.22, -0.34), (-0.22, -0.34), (-0.4, 0.05))] for z, k in ((-0.3, 1), (-0.58, 0.95), (-0.7, 0.45))], main, buried=True)  # his knee

	def print_of(rows, how, **more):
		loft("Boot", [[V((x * w, y, z)) for x, z in ((-0.62, f), (0.62, f), (1, f * 0.62), (1, 0.34), (0.6, 0.5), (-0.6, 0.5), (-1, 0.34), (-1, f * 0.62))] for y, w, f in rows], how, **more)
	print_of(((0.1, wide * 0.96, front * 0.97), (0.3, wide * 0.92, front * 0.9), (0.46, wide * 0.84, front * 0.55), (0.72, wide * 0.7, -0.36)), main)
	print_of(((0, wide, front), (0.13, wide, front)), sole)
	loft("Boot", [[V((x * wide, y, z)) for x, y, z in ((-0.6, 0.12, front * 1.015), (0.6, 0.12, front * 1.015), (0.88, 0.12, front * 0.68), (-0.88, 0.12, front * 0.68))]] + [[V((x * wide, y, z)) for x, y, z in ((-0.56, 0.38, front * 0.93), (0.56, 0.38, front * 0.93), (0.84, 0.42, front * 0.62), (-0.84, 0.42, front * 0.62))]], light)


def wear_limbs(lower):  # the same plates left and right: a left arm's go half a turn round
	for p in list(parts):
		small = p["size"].x < molds[p["piece"]][3].x if p["piece"] in molds else False
		if p["name"] in ("WeaponArm", "Arm") and not small or p["name"] in ("WeaponForearm", "Forearm") and (lower or not small):
			frame, scale = origin(p)
			upper = p["piece"] == "UpperArm"
			WORN.append(("Pauldron" if upper else "Bracer", p, frame @ Matrix.Rotation(math.pi if p["cf"].translation.x < 0 and upper else 0, 4, "Y"), scale))
	for g in bugparts.root["kids"]:
		if g["name"].endswith("Leg"):
			for p in g["kids"]:
				WORN.append(("Thigh" if p["name"] == "Leg" else "Greave", p, down(p), (1, 1, 1)))
			shin = next(p for p in g["kids"] if p["name"] == "Shin")
			ankle = shin["cf"] @ V((shin["size"].x / 2, 0, 0))
			WORN.append(("Boot", g, Matrix.Translation((ankle.x, 0, ankle.z)) @ Matrix.Rotation(-0.12 if ankle.x > 0 else 0.12, 4, "Y"), (1, 1, 1)))


if BOSS == "super-major":  # like the Ant Major, but super: modern black steel, a bandolier of elephant-gun rounds, and a ragged field coat over his shoulders
	OWN = ["Plate", "Coat", "Helmet", "Pauldron", "Bracer", "Thigh", "Greave", "Boot"]
	coat = cloth((30, 33, 26), (46, 50, 38), (62, 66, 50), (92, 94, 74))
	brass = metal((120, 78, 20), (170, 118, 38), (204, 152, 62), (236, 196, 110), 3)
	lead = metal((84, 80, 78), (118, 112, 106), (150, 144, 136), (190, 182, 170))
	beeparts.eyes(HEAD + V((0, 0.02, -0.3)), 0.47, base["LID"], head, 1.12, -0.16, 1.08, 0.32)
	trousers(trouser, leather, steel, leather)
	plate("Plate", -62, 62, 2.72, 3.3, 0.1, 0.12, coal, gun, bow=0.05)
	plate("Plate", -64, 64, 3.1, 3.72, 0.17, 0.13, coal, gun, bow=0.08)
	plate("Plate", -66, 66, 3.5, 4.5, 0.25, 0.15, gun, steel, bow=0.12, keel=0.12)
	for s in (1, -1):  # his sides, under the arms
		plate("Plate", *sorted((s * 60, s * 118)), 2.8, 4.0, 0.1, 0.12, coal, gun, count=3)
	line = [chest(a, h, off) for a, h, off in [(58 - 11.6 * i, 4.75 - 0.2 * i, 0.5 + 0.12 * math.sin(math.pi * i / 10)) for i in range(11)]]
	mids = [chest(a, h, 1) - chest(a, h, 0) for a, h in [(58 - 11.6 * i, 4.75 - 0.2 * i) for i in range(11)]]
	trim("Plate", line, mids, 0.34, 0.06, leather)
	for i in range(1, 10):
		along = (line[i + 1] - line[i - 1]).normalized()
		up = mids[i].normalized().cross(along).normalized()
		up *= math.copysign(1, up.y)
		slug("Plate", line[i] + mids[i].normalized() * 0.13 - up * 0.4, up, 0.86, 0.125, brass, lead)
	# the coat: from a high collar down over his back, torn at the hem
	turn = [106 + 148 * i / 12 for i in range(13)]
	fall = lambda a, y, out: (lambda v: V((v.x, y, v.z)))(chest(a, 3.0, 0.22 + out))
	rows = [[chest(a, h, off) for a in turn] for h, off in ((5.15, 0.12), (4.6, 0.2), (3.8, 0.24), (3.0, 0.25))]
	rows += [[fall(a, y, out + 0.05 * math.sin(i * 1.9)) for i, a in enumerate(turn)] for y, out in ((2.2, 0.12), (1.4, 0.3))]
	rows.append([fall(a, 0.72 + (0.42 if i % 2 else 0) + 0.14 * math.sin(i * 2.3), 0.46) for i, a in enumerate(turn)])
	sheet("Coat", rows, 0.07, coat)
	skin = BVHTree.FromPolygons([body["cf"] @ v for v in molds["Body"][0]], molds["Body"][1])
	top = lambda x, z, off: skin.ray_cast(V((x, 9, z)), V((0, -1, 0)))[0] + V((0, off, 0))
	sheet("Coat", [[top(x, z, off) for x in (1.5, 1.05, 0.55, 0, -0.55, -1.05, -1.5)] for z, off in ((1.05, 0.1), (0.5, 0.13), (-0.05, 0.14), (-0.42, 0.12))], 0.07, coat)
	turn = [118 + 124 * i / 8 for i in range(9)]
	sheet("Coat", [[chest(a, 4.95, 0.14) for a in turn], [chest(a, 5.0, 0.42) + V((0, 0.36, 0)) for a in turn], [chest(a, 5.0, 0.5) + V((0, 0.62 - 0.1 * (i % 2), 0)) for i, a in enumerate(turn)]], 0.08, coat)
	for s in (1, -1):  # held on by a steel clasp each side of his neck
		at = chest(s * 104, 4.7, 0.34)
		box("Plate", Matrix.Translation(at) @ Matrix.Rotation(-math.radians(s * 104), 4, "Y"), (0.2, 0.34, 0.08), steel)

	def helmet(p, step):  # deep and square-browed, down over his ears
		x, y, z = p
		rim = np.where(z < 0, 0.3, 0.3 - np.minimum(z, 0.42) * 1.1)
		return np.maximum(egg(p, (0, 0.08, 0.03), (0.97, 0.8, 0.77)), rim - y)
	bugparts.mold("Helmet", (-1.3, -0.5, -1.3), (1.3, 1.2, 1.2), 0.035, helmet, 260, 2)
	vs, fs, mid, _ = molds.pop("Helmet")
	solid("Helmet", [v + mid for v in vs], fs, coal)
	brow = [(math.radians(a), 0.3 + 0.03 * math.cos(math.radians(a))) for a in (92, 66, 40, 14, -14, -40, -66, -92)]
	slab("Helmet", [[V((0.9 * k * math.sin(a), y + d, 0.03 - 0.74 * k * math.cos(a))) for a, y in brow] for d, k in ((-0.05, 1.2), (0.03, 1.2), (0.3, 1.0))], 0.07, gun, lined=1)
	box("Helmet", Matrix.Translation((0, 0.86, 0.02)), (0.09, 0.07, 0.5), gun)
	for s in (1, -1):  # ear plates, bolted on
		loft("Helmet", [[V((s * x, 0.12 + y * k, 0.08 + z * k)) for y, z in ((0.36, -0.16), (0.36, 0.2), (0.1, 0.36), (-0.32, 0.2), (-0.38, -0.02), (0.02, -0.28))] for x, k in ((0.7, 1), (1.02, 1), (1.07, 0.84))], gun, buried=True)
		loft("Helmet", [[V((s * x, 0.16 + v.x, 0.06 + v.z)) for v in ring(0, 0.13, 6)] for x in (1.0, 1.12)], steel, buried=True)
	WORN += [("Plate", body, Matrix(), (1, 1, 1)), ("Coat", body, Matrix(), (1, 1, 1)), ("Helmet", head, Matrix.Translation(HEAD), (1, 1, 1))]
	# his shoulders: three heavy lames under a cap; rank bars on the outer side (+X)
	band("Pauldron", [ring(y, r, 8) for y, r in ((-0.55, 0.62), (-1.0, 0.6), (-1.0, 0.42), (-0.55, 0.42))], coal)
	band("Pauldron", [ring(y, r, 8) for y, r in ((-0.15, 0.74), (-0.66, 0.72), (-0.66, 0.54), (-0.15, 0.54))], coal)
	for y, r in ((-0.62, 0.74), (-0.97, 0.62)):
		band("Pauldron", [ring(y + d, r + o, 8) for d, o in ((0.05, -0.02), (0.04, 0.03), (-0.05, 0.03), (-0.06, -0.02), (-0.06, -0.1), (0.05, -0.1))], gun)
	loft("Pauldron", [ring(y, r, 8) for y, r in ((0.8, 0.36), (0.66, 0.68), (0.28, 0.9), (-0.18, 0.93), (-0.18, 0.74), (0.4, 0.4))], gun)
	band("Pauldron", [ring(y, r, 8) for y, r in ((-0.06, 0.92), (-0.08, 0.99), (-0.24, 0.99), (-0.24, 0.76), (-0.06, 0.76))], steel)
	for z in (-0.2, 0, 0.2):
		box("Pauldron", Matrix.Translation((0.86, 0.14, z)) @ Matrix.Rotation(0.04, 4, "Z"), (0.035, 0.12, 0.05), brass)
	band("Bracer", [ring(y, r, 8) for y, r in ((-0.12, 0.56), (-0.85, 0.5), (-0.85, 0.36), (-0.12, 0.36))], coal)
	for y, r in ((-0.16, 0.58), (-0.8, 0.52)):
		band("Bracer", [ring(y + d, r + o, 8) for d, o in ((0.06, -0.02), (0.04, 0.04), (-0.05, 0.04), (-0.07, -0.02), (-0.07, -0.12), (0.06, -0.12))], gun)
	loft("Bracer", [[V((x * k, -0.48 + y * k, -z)) for x, y in ((-0.22, 0.42), (0.22, 0.42), (0.3, 0.1), (0.2, -0.44), (-0.2, -0.44), (-0.3, 0.1))] for z, k in ((0.4, 1), (0.6, 1), (0.66, 0.8))], gun, buried=True)
	leg_armor(trouser, coal, gun, coal, -1.12, 0.52)
	wear_limbs(True)

if BOSS == "giant-rabbit":  # a hare's head on the Major's frame, two arms, and Kett's kind of armor
	OWN = ["Plate", "Face", "Ears", "Ruff", "Pauldron", "Gauntlet", "Thigh", "Greave", "Boot"]
	FUR = (112, 92, 70)
	coatc = ((70, 55, 42), FUR, (150, 126, 98))
	drop(lambda p: p is head or p["name"] in ("RightLowerArm", "LeftLowerArm"))
	del molds["Jaw"], molds["Antennae"]
	HEAD = V((0, 5.42, -1.62))

	def hare(p, step):  # long and wedge-shaped: a flat skull, a straight nose, heavy cheeks, split lips
		d = egg(p, (0, 0.1, 0.12), (0.66, 0.6, 0.86))
		d = blend(d, limb(p, (0, 0.26, -0.2), (0, 0.0, -1.0), 0.46, 0.3), 0.3)
		q = (abs(p[0]), p[1], p[2])
		d = blend(d, egg(q, (0.36, -0.24, -0.2), (0.36, 0.42, 0.5)), 0.2)
		d = blend(d, egg(q, (0.17, -0.2, -1.0), (0.22, 0.21, 0.27)), 0.07)
		d = blend(d, egg(p, (0, -0.44, -0.7), (0.25, 0.17, 0.42)), 0.12)
		d = blend(d, limb(p, (0, -0.1, 0.4), (0, -0.7, 1.0), 0.6, 0.8), 0.3)  # his neck
		return blend(d, egg(q, (0.5, 0.42, -0.28), (0.22, 0.13, 0.34)), 0.12)  # a heavy brow over each eye
	bugparts.mold("Face", (-1.7, -1.9, -1.9), (1.7, 1.2, 2.2), 0.045, hare, 760, 3)
	vs, fs, mid, _ = molds.pop("Face")
	vs = [v + mid for v in vs]
	pale = lambda p: np.clip(step(-0.05, -0.4, p[:, 1]) * step(0.5, 0.1, p[:, 2]) + step(-0.8, -1.0, p[:, 2]) * 0.8 * step(0.1, -0.1, p[:, 1]), 0, 0.85)
	solid("Face", vs, fs, furry(*coatc, pale))
	pink, black, ivory = furry((96, 48, 46), (122, 62, 58), (146, 80, 74)), furry((14, 10, 12), (20, 15, 16), (30, 24, 24)), furry((190, 178, 146), (214, 204, 176), (232, 224, 200))
	loft("Face", [[V((x * k, y * k, 0)) + V((0, -0.02, z)) for x, y in ((-0.17, 0.1), (0.17, 0.1), (0.1, -0.05), (0, -0.13), (-0.1, -0.05))] for z, k in ((-1.12, 1), (-1.33, 0.8), (-1.37, 0.4))], pink)  # his nose
	box("Face", Matrix.Translation((0, -0.23, -1.23)), (0.018, 0.12, 0.05), black)  # the split under it
	for s in (1, -1):
		box("Face", Matrix.Translation((s * 0.085, -0.46, -1.07)) @ Matrix.Rotation(0.12, 4, "X"), (0.075, 0.17, 0.045), ivory)

	# his ears: laid back over his shoulders like a headdress, their insides turned out
	def ear(s):
		path = [V((s * x, y, z)) for x, y, z in ((0.32, 0.4, 0.2), (0.46, 0.86, 0.46), (0.7, 1.22, 1.0), (0.96, 1.42, 1.75), (1.2, 1.42, 2.6), (1.4, 1.2, 3.4))]
		wide = (0.2, 0.36, 0.44, 0.42, 0.3, 0.03)
		rings, inside = [], []
		for i, at in enumerate(path):
			t = (path[min(i + 1, 5)] - path[max(i - 1, 0)]).normalized()
			n = V((s * 1.0, 0.35, -0.25))
			n = (n - t * n.dot(t)).normalized()
			w = t.cross(n)
			rings.append([at + (w * u + n * v) * wide[i] for u, v in ((1, 0.12), (0.72, -0.26), (0, -0.44), (-0.72, -0.26), (-1, 0.12), (-0.5, -0.06), (0, -0.16), (0.5, -0.06))])
			inside.append([at + (w * u + n * v) * wide[i] for u, v in ((0.62, 0.0), (0, -0.1), (-0.62, 0.0), (0, -0.3))])
		return path, rings, inside
	bare = furry((112, 82, 70), (142, 106, 90), (166, 128, 108))
	for s in (1, -1):
		path, rings, inside = ear(s)
		loft("Ears", rings, furry(*coatc))
		loft("Ears", inside[1:5] + [[a.lerp(b, 0.6) for a, b in zip(inside[4], inside[5])]], bare)
		for t, how in ((1, gold), (1.3, bronze), (2.5, gold), (3.6, gold)):  # rings of gold round each, as on a headdress
			i, k = int(t), t % 1
			hoop_at = [a.lerp(b, k) for a, b in zip(rings[i], rings[min(i + 1, 5)])]
			mid = sum(hoop_at, V((0, 0, 0))) / 8
			along = (path[i + 1] - path[i]).normalized()
			band("Ears", [[mid + (v - mid) * g + along * d for v in hoop_at[:5] + [hoop_at[6].lerp(hoop_at[7], 0.0)]] for g, d in ((1.1, -0.07), (1.16, -0.04), (1.16, 0.04), (1.1, 0.07), (0.9, 0.07), (0.9, -0.07))], how)

	face = BVHTree.FromPolygons(vs, fs)

	def on_face(x, z, off):  # straight down on it
		at, n, _, _ = face.ray_cast(V((x, 3, z)), V((0, -1, 0)))
		return at + n * off
	rows = [[on_face(-x * half, z, 0.06 + 0.05 * (x == 0)) for x in (-1, -0.5, 0, 0.5, 1)] for z, half in ((0.55, 0.3), (0.2, 0.34), (-0.12, 0.3), (-0.38, 0.17), (-0.7, 0.16), (-0.98, 0.05))]  # a horse's face plate, between his eyes and down his nose
	slab("Face", rows, 0.06, steel, lined=5)
	rim = [r[0] for r in rows] + [r[-1] for r in rows[::-1]]
	trim("Face", rim, [(q - V((0, -0.1, q.z))).normalized() for q in rim], 0.08, 0.05, gold, loop=True, over=True)
	box("Face", Matrix.Translation(on_face(0, 0.02, 0.16)) @ Matrix.Rotation(math.pi / 4, 4, "Y"), (0.1, 0.05, 0.1), gold)
	# the shell, as Kett's (from its second hoop back: his head is up out of it), then his chest, skirt of plates and belt
	exec(source(KETT, "# --- the shell", "# --- round his chest").replace("0.8)])", "0.8)]) * (1.17, 1.22, 1, 1.24, 1.12) + (-0.155, 0, 0, 0, 0)").replace("((0, 1.45, 0.0), ", "((0.75, 1.5, 0.0), ").replace('"Shell"', '"Plate"').replace("iron", "gun").replace("bronze", "gold"))
	plate("Plate", -64, 64, 2.75, 3.4, 0.12, 0.13, gun, gold, bow=0.06)
	plate("Plate", -66, 66, 3.15, 4.75, 0.24, 0.16, steel, gold, bow=0.22, keel=0.3, crest=True)
	trim("Plate", [chest(0, 2.93 + 1.82 * k, 0.38 + (1 - k) * 0.06 + 0.3 * math.sin(math.pi * min(1, k + 0.15))) for k in (0.05, 0.25, 0.45, 0.65, 0.84)], V((0, 0, -1)), 0.12, 0.06, gold)
	for s in (1, -1):
		plate("Plate", *sorted((s * 60, s * 122)), 2.8, 4.3, 0.14, 0.13, gun, gold, count=3)
	plate("Plate", 114, 246, 2.6, 3.9, 0.12, 0.13, gun, gold)  # the small of his back
	trousers(trouser, leather, gold, leather)
	drop_to = lambda a, y, out: (lambda v: V((v.x, y, v.z)) + V((math.sin(math.radians(a)), 0, -math.cos(math.radians(a)))) * out)(chest(a, 2.4, 0.2))
	for k, (top, low, out) in enumerate(((2.36, 1.72, 0.05), (1.86, 1.2, 0.17))):  # plates hanging from the belt, two deep, open in front and behind
		for a0, a1 in ((18, 72), (78, 132), (-72, -18), (-132, -78), (140, 220)):
			turn = [a1 + (a0 - a1) * i / 3 for i in range(4)]
			rows = [[drop_to(a, y, o) for a in turn] for y, o in ((low, out + 0.2), ((top + low) / 2, out + 0.13), (top, out))]
			slab("Plate", rows, 0.09, (steel, gun)[k], lined=2)
			trim("Plate", rows[0], [V((math.sin(math.radians(a)), 0.1, -math.cos(math.radians(a)))) for a in turn], 0.12, 0.13, gold, over=True)
	# fur, bursting out round his neck: pointed locks in three rows
	tuft = furry((92, 78, 62), (140, 122, 98), (186, 168, 140))
	for row, (y, z, r, long, tip) in enumerate(((5.0, -0.75, 0.95, 0.95, -0.75), (5.35, -0.7, 0.86, 0.85, -0.35), (5.6, -0.6, 0.72, 0.72, 0.15))):
		for i in range(11):
			a = (i + row * 0.5) / 11 * math.tau
			way = V((math.sin(a), 0, -math.cos(a)))
			at, side = V((way.x * r * 1.05, y, z + way.z * r * 0.9)), V((math.cos(a), 0, math.sin(a)))
			to = (way + V((0, tip, 0))).normalized()
			up = side.cross(to)
			big = long * (0.9 + 0.22 * math.sin(i * 2.7 + row))
			loft("Ruff", [[at + to * big * t + side * u * 0.34 * w + up * v * 0.2 * w for u, v in ((1, 0), (0, 1), (-1, 0), (0, -0.6))] for t, w in ((-0.25, 0.9), (0.35, 1), (1, 0.06))], tuft, buried=False)
	exec(source(KETT, "# --- his upper arm", "# --- boots").replace("iron", "gun"))
	leg_armor(trouser, steel, gold, coal, -1.45, 0.5)
	wear_limbs(False)
	WORN = [("Gauntlet" if piece == "Bracer" else piece, *rest) for piece, *rest in WORN]
	WORN += [("Plate", body, Matrix(), (1, 1, 1)), ("Ruff", body, Matrix(), (1, 1, 1))]
	for p in parts:
		p["color"] = FUR if p["color"] == SKIN else p["color"]

if FLEA:  # small, old and very good: a sallet with gold wings, red hair to his heels, a one-winged suit of unalloyed gold
	MID = (0, 1.6, -0.5)
	OWN = ["Helm", "Hair", "Hair2", "Hair3", "Cape", "Shoulder", "Bracer", "Greave"]
	body, head, HEAD = find("Body"), find("Head"), base["HEAD"]
	brass = metal((134, 98, 44), (184, 142, 70), (216, 178, 100), (246, 222, 156), 5)
	dull = metal((92, 66, 30), (130, 98, 48), (160, 126, 68), (206, 172, 106), 5)
	red = cloth((66, 14, 14), (98, 22, 20), (124, 34, 28), (150, 58, 44))
	strand = furry((108, 22, 10), (164, 44, 18), (206, 82, 38), scale=2.2)

	def helm(p, stp):  # a sallet: a smooth bowl, level over his eyes, drawn out into a tail low behind his neck
		x, y, z = p
		rim = np.interp(z, [-0.5, -0.1, 0.25, 0.7, 1.05], [0.36, 0.3, -0.08, -0.22, -0.3])
		d = blend(egg(p, (0, 0.05, 0.03), (0.73, 0.66, 0.8)), limb(p, (0, 0.05, 0.45), (0, -0.24, 1.05), 0.5, 0.1), 0.25)
		return np.maximum(d, rim - y)
	bugparts.mold("Helm", (-1, -0.6, -1.1), (1, 1, 1.5), 0.03, helm, 320, 2)
	vs, fs, mid, _ = molds.pop("Helm")
	solid("Helm", [v + mid for v in vs], fs, brass)
	brow = [math.radians(a) for a in (88, 62, 36, 12, 0, -12, -36, -62, -88)]
	peak = lambda a: 1 + 0.07 * max(0, 1 - abs(a) / 0.5)
	slab("Helm", [[V((0.74 * k * math.sin(a), y + 0.1 * math.cos(a) - (0.2 * max(0, 1 - abs(a) / 0.4) if y < 0.3 else 0), 0.02 - 0.82 * k * peak(a) * math.cos(a))) for a in brow] for y, k in ((0.24, 1.09), (0.42, 1.0), (0.6, 0.62))], 0.05, dull, lined=1)  # its brow, down to a point between his eyes
	trim("Helm", [V((0, 0.06 + 0.66 * math.sqrt(1 - ((z - 0.03) / 0.8) ** 2), z)) for z in (-0.45, -0.15, 0.2, 0.45, 0.65)], [V((0, 1, z)) for z in (-0.6, -0.2, 0.2, 0.6, 1)], 0.1, 0.05, dull)
	for s in (1, -1):
		for i, (long, up, back) in enumerate(((0.95, 0.72, 0.7), (0.82, 0.4, 0.9), (0.66, 0.08, 1.0))):  # three gold feathers each side
			root, way = V((s * 0.68, 0.24 - i * 0.12, -0.04 + i * 0.05)), V((s * 0.32, up, back)).normalized()
			side = way.cross(V((s, 0, -0.9))).normalized()  # turned to be seen from ahead too
			n = side.cross(way)
			loft("Helm", [[root + way * long * t + side * u * 0.13 * w + n * v * 0.035 for u, v in ((1, 0), (0, 1), (-1, 0), (0, -1))] for t, w in ((-0.05, 0.6), (0.35, 1.15), (0.75, 0.9), (1, 0.08))], gold)
		loft("Helm", [[V((s * x, 0.12, -0.02)) + V((0, v.x, v.z)) for v in ring(0, r, 8)] for x, r in ((0.6, 0.17), (0.76, 0.17), (0.8, 0.1))], dull, buried=True)
	# his hair, from under the helm's tail over his back and down behind him: locks in three links, which BugAnim sways one after another
	PATH = [V(q) for q in ((0, 2.0, -0.45), (0, 2.34, -0.02), (0, 2.26, 0.46), (0, 1.86, 0.9), (0, 1.38, 1.24), (0, 1.02, 1.7), (0, 0.98, 2.25))]

	def along(t):  # 0..1
		t = min(max(t, 0), 0.9999) * (len(PATH) - 1)
		i, k = int(t), t % 1
		p = [PATH[min(max(i + d, 0), len(PATH) - 1)] for d in (-1, 0, 1, 2)]
		return 0.5 * (2 * p[1] + (p[2] - p[0]) * k + (2 * p[0] - 5 * p[1] + 4 * p[2] - p[3]) * k * k + (3 * p[1] - p[0] - 3 * p[2] + p[3]) * k ** 3)
	LINKS = (("Hair", 0.0, 0.4), ("Hair2", 0.36, 0.7), ("Hair3", 0.66, 1.0))
	for i in range(13):
		u = (i / 12 - 0.5) * 2
		lift, end = -0.2 * u * u + (0.09 if i % 2 else 0), 1 - 0.2 * abs(math.sin(i * 1.9))

		def lock(t):
			spread = 0.42 + 0.3 * math.sin(math.pi * min(1, t * 1.2)) - 0.12 * t
			return along(t * end) + V((u * spread + 0.07 * math.sin(t * 9 + i * 1.3) * t, lift + 0.05 * math.sin(t * 8 + i) * t, 0))
		for piece, a, b in LINKS:
			rings = []
			for k in range(4):
				t = a + (b - a) * k / 3
				w = 0.14 * (0.75 + 0.5 * math.sin(math.pi * min(1, t + 0.15))) * (1 - 0.94 * max(0, (t - 0.72) / 0.28) ** 1.4)
				way = (lock(t + 0.02) - lock(t - 0.02)).normalized()
				up = V((1, 0, 0)).cross(way).normalized() * -1
				rings.append([lock(t) + V((1, 0, 0)) * w * x + up * w * 0.7 * y for x, y in ((1, 0), (0, 1), (-1, 0), (0, -1))])
			loft(piece, rings, strand)
	# his body: what's left of a red cape
	BODY, LONG = base["BODY"], base["LONG"]

	def on_egg(a, z, off):  # round its long axis: a 0 on top, 90 to his right; z -1 to 1 along it
		r = math.sqrt(max(0, 1 - z * z))
		n = V((math.sin(math.radians(a)) * r, math.cos(math.radians(a)) * r, z))
		at = V([c * l / 2 for c, l in zip(n, LONG)])
		return BODY @ (at + V([c / l for c, l in zip(n, LONG)]).normalized() * off)
	turn = [100 - 200 * i / 10 for i in range(11)]
	rows = [[on_egg(a, z, off) for a in turn] for z, off in ((-0.35, 0.12), (0.1, 0.2), (0.45, 0.24))]
	fall = lambda q, y, out: V((q.x * (1 + out * 0.25), y, q.z + out))
	rows += [[fall(q, q.y * (1 - k) + 0.42 * k + (0.2 * (i % 2) if k == 1 else 0), out) for i, q in enumerate(rows[2])] for k, out in ((0.5, 0.1), (1, 0.24))]
	sheet("Cape", rows, 0.035, red)
	loft("Shoulder", [ring(y, r, 8) for y, r in ((0.7, 0.4), (0.5, 0.95), (0.0, 1.25), (-0.5, 1.3), (-0.5, 1.0), (0.3, 0.5))], brass)
	band("Shoulder", [ring(y, r, 8) for y, r in ((-0.35, 1.0), (-1.05, 0.9), (-1.05, 0.6), (-0.35, 0.6))], dull)
	for y, r in ((-0.42, 1.32), (-0.98, 0.93)):
		band("Shoulder", [ring(y + d, r + o, 8) for d, o in ((0.09, -0.02), (0.06, 0.08), (-0.06, 0.08), (-0.09, -0.02), (-0.09, -0.16), (0.09, -0.16))], gold)
	band("Bracer", [ring(y, r, 8) for y, r in ((-0.25, 0.58), (-1.5, 0.46), (-1.5, 0.3), (-0.25, 0.3))], brass)
	for y, r in ((-0.3, 0.6), (-1.45, 0.48)):
		band("Bracer", [ring(y + d, r + o, 8) for d, o in ((0.09, -0.02), (0.06, 0.08), (-0.06, 0.08), (-0.09, -0.02), (-0.09, -0.16), (0.09, -0.16))], gold)
	band("Greave", [ring(y, r, 8) for y, r in ((-0.06, 0.14), (-0.5, 0.11), (-0.5, 0.06), (-0.06, 0.06))], brass)
	loft("Greave", [[V((x * k, y * k, z)) for x, y in ((-0.07, 0.12), (0.07, 0.12), (0.11, 0), (0, -0.16), (-0.11, 0))] for z, k in ((-0.05, 1), (-0.14, 0.9), (-0.17, 0.4))], gold, buried=True)
	WORN += [("Helm", head, Matrix.Translation(HEAD), (1, 1, 1)), ("Cape", body, Matrix(), (1, 1, 1))]
	WORN += [(piece, bugparts.root, Matrix(), (1, 1, 1)) for piece, _, _ in LINKS]
	for p in list(parts):
		if p["name"] in ("WeaponArm", "Arm", "WeaponForearm", "Forearm"):
			upper = p["piece"] == "UpperArm"
			if not upper or any(k["name"] == "TeamBand" for k in p["kids"]):
				WORN.append(("Shoulder" if upper else "Bracer", p, *origin(p)))
		elif p["name"] == "Shin":
			WORN.append(("Greave", p, down(p), (1, 1, 1)))
	drop(lambda p: p["name"] in ("Eye", "Pupil") or "Eyelid" in p["name"])
	beeparts.eyes(HEAD + V((0, 0.12, -0.56)), 0.35, base["LID"], head, 1.2, -0.3, 1.1, 0.14)  # calm: his lids half down, near level, and roomy enough that no pupil comes through (Rafa)

	# Chainmail clothes under the armor (Rafa): a shirt, sleeves and trousers, blue-black against the gold. Rings too fine for the picture the armor shares, so they have a small one of their own that repeats
	LINK, TILE = 0.075, 8  # studs from ring to ring; rings each way on the picture

	def chain(size):  # rows of rings, every other row half a ring along and leaning the other way
		y, x = np.mgrid[0:size, 0:size] * TILE / size
		best, light = np.full((size, size), -1.0), np.zeros((size, size))
		for row in range(-2, TILE * 2 + 3):  # (two rows to a ring's height)
			for col in range(-1, TILE + 2):
				dx, dy = x - col - 0.5 * (row % 2), y - row / 2
				d = np.hypot(dx, dy) + 1e-9
				off = (d - 0.46) / 0.15
				lean = 1 if row % 2 else -1
				up = np.sqrt(np.maximum(0, 1 - off ** 2)) * 0.15 + lean * dx * 0.3
				on = (abs(off) < 1) & (up > best)
				best = np.where(on, up, best)
				light = np.where(on, 0.62 + 0.34 * off * dy / d + 0.3 * np.sqrt(np.maximum(0, 1 - off ** 2)) - 0.12, light)
		c = np.array((62, 68, 92)) / 255 * np.clip(light, 0, 1.25)[..., None]
		return np.dstack([np.where((best > -1)[..., None], np.minimum(c, 1), np.array((9, 9, 14)) / 255), np.ones((size, size))])
	LINKS_PICTURE = chain(1024).reshape(256, 4, 256, 4, 4).mean((1, 3))

	def mail(piece, rings):  # rings of points round him, from the top down, as cloth of chain: whole rings all the way round
		n, tris, uv, runs = len(rings[0]), [], [], [0]
		for a, b in zip(rings, rings[1:]):
			runs.append(runs[-1] - sum((q - p).length for p, q in zip(a, b)) / n / LINK / TILE)
		turns = round(max(sum((r[j] - r[j - 1]).length for j in range(n)) for r in rings) / LINK) / TILE
		for i in range(len(rings) - 1):
			for j in range(n):
				q = [(i, j), (i, j + 1), (i + 1, j + 1), (i + 1, j)]
				a, b, c = (rings[k][m % n] for k, m in (q[0], q[1], q[3]))
				if (b - a).cross(c - a).dot((a + b) / 2 - sum(rings[i], V()) / n) < 0:
					q.reverse()
				for t in ((0, 1, 2), (0, 2, 3)):
					tris.append([q[k][0] * n + q[k][1] % n for k in t])
					uv += [(q[k][1] / n * turns, runs[q[k][0]]) for k in t]
		bugparts.keep(piece, [q for r in rings for q in r], tris)
		bugparts.painted[piece] = LINKS_PICTURE, uv, IDS.get(f"BB_{TAG}_Chain", "")
		bugparts.tiled.add(piece)
		print("mesh", piece, len(tris), "triangles")
	CLOTHES = ["Shirt", "Sleeve", "Cuff", "Thigh", "Stocking"]
	mail("Shirt", [[on_egg(360 * j / 16, z, 0.035) for j in range(16)] for z in (-0.96, -0.8, -0.5, -0.15, 0.2, 0.5, 0.75, 0.92, 0.995)])
	pipe = lambda at, k=1: [ring(y / k, r / k, 10) for y, r in at]
	mail("Sleeve", pipe(((0.045, 0.03), (0.02, 0.075), (-0.06, 0.088), (-0.28, 0.084), (-0.47, 0.08), (-0.51, 0.03))))
	mail("Cuff", pipe(((0.055, 0.03), (0.03, 0.072), (-0.05, 0.084), (-0.16, 0.084), (-0.34, 0.074))))
	mail("Thigh", pipe(((0.12, 0.04), (0.07, 0.115), (-0.1, 0.122), (-0.5, 0.108), (-0.62, 0.11), (-0.68, 0.05))))
	mail("Stocking", pipe(((0.02, 0.1), (-0.2, 0.098), (-0.52, 0.09))))
	real = lambda p, frame, scale: (frame, (1, scale.y / 0.2, 1))  # (their molds are 5 times as big)
	WORN += [("Shirt", body, Matrix(), (1, 1, 1))]
	for p in list(parts):
		if p["name"] in ("WeaponArm", "Arm", "WeaponForearm", "Forearm"):
			WORN.append(("Sleeve" if p["piece"] == "UpperArm" else "Cuff", p, *real(p, *origin(p))))
		elif p["name"] in ("Leg", "Shin"):
			WORN.append(("Thigh" if p["name"] == "Leg" else "Stocking", p, down(p), (1, 1, 1)))

# --- the picture they share, painted as Kett's is
MESH_IDS = {piece: IDS.get(f"BB_{TAG}_{piece}", "") for piece in OWN}
assert set(OWN) == {s[0] for s in solids}
solids.sort(key=lambda s: OWN.index(s[0]))
exec(source(KETT, "# --- the picture", "# --- the pieces on him").replace("BB_kett_Colors", f"BB_{TAG}_Colors"))
COLORS = IDS.get(f"BB_{TAG}_Colors", "")
small = picture.reshape(SIZE // 2, 2, SIZE // 2, 2, 4).mean((1, 3))  # for the views
for i, piece in enumerate(names):
	mine = np.nonzero(place == i)[0]
	used, index = np.unique(tris[mine], return_inverse=True)
	bugparts.keep(piece, [V(P[k]) for k in used], index.reshape(-1, 3).tolist())
	bugparts.painted[piece] = small, uvs[mine].reshape(-1, 2), COLORS
	if piece not in ("Face", "Ears", "Hair", "Hair2", "Hair3"):
		bugparts.crisp.add(piece)
	print("mesh", piece, len(mine), "triangles")

if BOSS == "giant-rabbit":
	head = molded("Head", "Face", WHITE, bugparts.root, Matrix.Translation(HEAD))
	beeparts.eyes(HEAD + V((0, 0.2, -0.42)), 0.5, (74, 58, 44), head, 0.92, -0.12, 1.08, 0.34)
	WORN.append(("Ears", head, Matrix.Translation(HEAD), (1, 1, 1)))
for piece, on, frame, scale in WORN:
	name = {"Boot": "Foot", "Ears": "Ears", "Coat": "Coat", "Cape": "Cape", "Hair": "Hair", "Hair2": "Hair2", "Hair3": "Hair3"}.get(piece, "Armor")
	p = molded(name, piece, WHITE, on, frame, scale)
	if piece not in ("Boot", "Ears"):
		p["both"] = True
	if piece.startswith("Hair"):  # it turns where it leaves the link before
		p["joint"] = along(dict((n, a) for n, a, _ in LINKS)[piece]) - molds[piece][2]
if not FLEA:
	for p in parts:  # his team's band, under the shoulder plates
		if p["name"] in ("WeaponArm", "Arm") and p["size"].x > molds["UpperArm"][3].x:
			frame, scale = origin(p)
			stick("TeamBand", frame @ V((0, -1.17, 0)), frame @ V((0, -1.43, 0)), 1.26, (40, 90, 220), p)
	above, HIP, LONGER, LEAN = 0, base["HIP"], base["LONGER"], base["LEAN"]
	legs = [p for p in parts if p["name"] in ("Leg", "Shin", "Hip", "Knee", "Ankle", "Foot") or any(p is k for q in parts if q["name"] in ("Leg", "Shin") for k in q["kids"])]
	exec(source("build-ant-major.py", "lean = Matrix", '\nsave("Ant Major"'))

# --- the files
for piece in list(molds):
	if not any(p["piece"] == piece for p in parts):
		del molds[piece]
ids = {"Round": "rbxassetid://81970724207068", "Eyelid": "rbxassetid://84660014598646"} | base["MESH_IDS"] | MESH_IDS
if FLEA:
	ids |= {piece: IDS.get(f"BB_{TAG}_{piece}", "") for piece in CLOTHES}
ids = {piece: ids[piece] for piece in molds if piece not in bugparts.SHARED_IDS}
walk = "generic" if FLEA else "antMajor"
bugparts.save(NAME, {"Body": 1, "Head": 1, "Eye": 2, "Pupil": 2, "Right Eyelid": 1, "Left Eyelid": 1, "WeaponArm": 1, "WeaponForearm": 1, "Leg": 2, "Shin": 2, "TeamBand": 2}, 4 if FLEA else 8, ids, walk)
out = os.path.join(bugparts.MODELS, BOSS)
with open(os.path.join(out, "film.rbxmx"), "w", encoding="utf8") as f:  # the model as the game would have it, each MeshId its piece's name
	f.write('<roblox version="4">\n' + bugparts.xml(bugparts.root, {piece: piece for piece in molds}).removesuffix("</Item>\n") + f'<Item class="StringValue"><Properties><string name="Name">Walk</string><string name="Value">{walk}</string></Properties></Item>\n</Item>\n</roblox>\n')
if FLEA:
	OWN += CLOTHES
	shutil.copyfile(os.path.join(out, "meshes", "Shirt.png"), os.path.join(UPLOAD, f"BB_{TAG}_Chain.png"))
for piece in OWN:
	target = os.path.join(UPLOAD, f"BB_{TAG}_{piece}.obj")
	shutil.copyfile(os.path.join(out, "meshes", piece + ".obj"), target)
	bugparts.named(target)
total = sum(len(f) - 2 for p in parts for f in molds[p["piece"]][1])
assert total < 12000, (total, "is more than a miniboss needs")
