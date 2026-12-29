# Armor sets 1, 2 and 3 of the Ant (build-ant-armor.py) on the Beetle, the Bee (and its Banner Bearer), the Roach and Flea1.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --factory-startup --python-exit-code 1 -P tools/build-bug-armor.py [-- a folder: writes the models there instead, whole, uploaded or not, for test-clothes.mjs]
#   reads assets/models/ant-armor/Ant Armor.blend and Models/Bugs/Bee Banner Bearer.rbxmx; runs the ants' and these bugs' build scripts for their shapes (without their files)
#   ->  src/shared/Models/Bugs/Bug Armor 1.rbxmx, 2 and 3 (a Model for each bug, as Ant Clothes.rbxmx: Gear.equip puts it on),
#       assets/models/big-bugs-upload/bug-armor/ (what to upload), assets/models/bug-armor/<bug>.png (sets 1 to 3; front, three-quarter, side, back)
# The torso is the ant's own recipe laid on each bug's shape, level by level as that bug leans (SPINE). Limbs are shared: set 1's are the ant's
# (uploaded), set 2's and 3's one mesh for the Bee, the Roach and Flea1. The Beetle, built as the Ant Major is, has the Major's plates (uploaded) and sleeves and
# trousers of his own. Boots are the ant's.
# The Bee's fur is hidden under its armor (Gear.luau's dress()), so its sets are cut for the smooth body and thin limbs under it.
# shortcut: a bug wears nothing of a set until every piece of it is uploaded; fill in MESH_IDS and COLORS and run this again.
import math, os, sys
import xml.etree.ElementTree as ET
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bmesh, bpy, numpy
from mathutils import Matrix, Vector as V
from mathutils.bvhtree import BVHTree
import bugparts, matte
from obj_names import named

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MODELS, BUGS = os.path.join(ROOT, "assets", "models"), os.path.join(ROOT, "src", "shared", "Models", "Bugs")
OUT, UPLOAD = os.path.join(MODELS, "bug-armor"), os.path.join(MODELS, "big-bugs-upload", "bug-armor")
for folder in (OUT, UPLOAD):
	os.makedirs(folder, exist_ok=True)
COLORS = "rbxassetid://90724600942087"  # BB_bugarmor_Colors.png's image ID
MESH_IDS = {"BeetleBody1": "rbxassetid://88845058110325", "BeetleBody2": "rbxassetid://106328180231116", "BeetleBody3": "rbxassetid://114404819833972", "BeetleHead": "rbxassetid://76316200786655", "BeeBody1": "rbxassetid://83424518215021", "BeeBody2": "rbxassetid://98555035375254", "BeeBody3": "rbxassetid://120789609024682", "BeeHead": "rbxassetid://133806026830493", "RoachBody1": "rbxassetid://99556974228533", "RoachBody2": "rbxassetid://108756805215242", "RoachBody3": "rbxassetid://129008183483176", "RoachHead": "rbxassetid://100313347008392",
	"Flea1Body1": "rbxassetid://105623112607012", "Flea1Body2": "rbxassetid://73707299991899", "Flea1Body3": "rbxassetid://99171456550179", "Flea1Head": "rbxassetid://77325849606235",
	"BeetleArm2": "rbxassetid://120723650258727", "BeetleForearm1": "rbxassetid://86916685479183", "BeetleForearm2": "rbxassetid://71406360727115", "BeetleLeg1": "rbxassetid://109868941302419", "BeetleShin1": "rbxassetid://117279430894237", "Arm2": "rbxassetid://91157733601327", "Forearm2": "rbxassetid://106809729021139", "Leg2": "rbxassetid://108367115477458", "Shin2": "rbxassetid://85850442529530", "Arm3": "rbxassetid://89709398887916", "Forearm3": "rbxassetid://115661610310247", "Shin3": "rbxassetid://112694329350251"}


def script(name, until, names=None):  # another script's names, run as far as `until`
	names = names or {"__file__": os.path.join(ROOT, "tools", name), "__name__": "part"}
	with open(names["__file__"], encoding="utf8") as f:
		source = f.read()
	assert until in source, name
	exec(source.split(until)[0], names)
	return names


clothes = script("build-ant-clothes.py", "pictures = {}\n")  # the ants' pieces, before it writes any file
worn = {n: w for n, w in clothes["worn"].items()}  # piece -> its mesh about its middle, that middle, its size
major_molds = dict(bugparts.molds)
linear = clothes["linear"]
with open(os.path.join(ROOT, "tools", "build-ant-armor.py"), encoding="utf8") as f:
	source = f.read()
RECIPE = "# --- 1: basic clothes" + source.split("# --- 1: basic clothes")[1].split("def cuirass(")[0]
UNSEEN, few = source.split("# --- what can't be seen")[1].split("# --- the views")[0].split("\n", 2)[2], "[mid.lerp(v.co, 0.9) + f.normal * 0.002 for v in f.verts]"
assert few in UNSEEN
UNSEEN = UNSEEN.replace(few, "[mid.lerp(q, k) + f.normal * 0.002 for e in f.edges for q in [e.verts[0].co.lerp(e.verts[1].co, t / 4) for t in range(4)] for k in (0.3, 0.6, 0.85, 0.98)]")  # (these bugs' facets are bigger: more places on each may be seen)

# --- the bugs
FILES = {"Beetle": "build-beetle.py", "Bee": "build-bee.py", "Roach": "build-roach.py", "Flea1": "build-flea.py"}
FURS = {"Mane", "Fur", "Stripe"}  # the Bee's parts that go when it's dressed; its Body, furry too, turns clear
script("build-bee.py", "\ndef chest(z)")
SMOOTH = bugparts.molds["Body"]  # that Body before its fur grows
bugs = {}
for name, file in FILES.items():
	bugparts.parts.clear()
	bugparts.root["kids"].clear()
	made = script(file, f'\nsave("{name}"')
	bugs[name] = {"parts": list(bugparts.parts), "molds": dict(bugparts.molds), "script": made}

# Each bug's levels, by the ant's heights (belt at 1.62, chin at 2.85): the middle of the level (y, z), how far it's tipped, high behind
# and low in front, and how far its rays rise off it (degrees): round a head that stands out ahead of the chest they open forward as a cone.
SPINE = {
	"Beetle": {1.2: (1.95, 0.1, 0, 0), 1.33: (2.1, 0.1, 2, 0), 1.62: (2.5, 0.05, 8, 0), 1.75: (2.7, 0.05, 10, 0), 2.1: (3.2, 0.05, 20, 0), 2.35: (3.8, 0, 36, 8),
		2.6: (4.1, -0.05, 58, 28), 2.75: (4.13, -0.17, 68, 42), 2.88: (4.17, -0.27, 76, 54)},
	"Bee": {1.2: (1.5, 0.15, 0, 0), 1.33: (1.62, 0.15, 2, 0), 1.62: (1.95, 0.12, 8, 0), 1.75: (2.12, 0.12, 12, 0), 2.1: (2.5, 0.1, 18, 0), 2.35: (2.78, 0.1, 22, 0),
		2.6: (3.05, 0.08, 28, 0), 2.75: (3.2, 0, 40, 22), 2.88: (3.25, -0.1, 50, 62)},
	"Roach": {},
	"Flea1": {},
}
roach = bugs["Roach"]["script"]
for h, u, rise in ((1.2, 9.8, 0), (1.33, 9.2, 0), (1.62, 7.8, 0), (1.75, 7.1, 0), (2.1, 5, 0), (2.35, 3.4, 0), (2.6, 2.2, 8), (2.75, 1.5, 25), (2.88, 1, 50)):  # its body is made of rings: its levels are those
	i = int(u)
	(a, b, _), (c, d, _) = roach["RINGS"][i:i + 2]
	(by, bz), (fy, fz) = (roach["side"](*V(p).lerp(V(q), u - i)) for p, q in ((a, c), (b, d)))
	SPINE["Roach"][h] = (by + fy) / 2, (bz + fz) / 2, math.degrees(math.atan2(by - fy, bz - fz)), rise
flea = bugs["Flea1"]["script"]  # its levels go along its egg, from low behind to up under the head
up = (flea["BODY"].to_3x3() @ V((0, 0, -1))).normalized()
for h, along in ((1.2, -0.38), (1.33, -0.3), (1.62, -0.13), (1.75, -0.06), (2.1, 0.09), (2.35, 0.18), (2.6, 0.27), (2.75, 0.33), (2.88, 0.39)):
	at = flea["BODY"].translation + up * along
	SPINE["Flea1"][h] = at.y, at.z, math.degrees(math.atan2(-up.z, up.y)), 0
# thick: how many times the ant's its armor is
# seat: the middle of its rear and the way that points. head: the helmet's size, shape and place (helmet()). boot: how many times the ant's, and how far back
SEAT = roach["side"]
at, tail = V((0, *SPINE["Roach"][1.62][:2])), V((0, *SEAT(1005, 1212)))
FIT = {
	"Beetle": {"thick": 1.8, "seat": (V((0, 2.4, 0.1)), V((0, -1, 0))), "head": (1.0, (0.86, 0.66, 0.78, 0.6), (0, 0.13, -0.04)), "boot": (V((2, 1.6, 1.2)), 0.13)},
	"Bee": {"thick": 1.1, "seat": (V((0, 1.85, 0.15)), V((0, -1, 0))), "head": (0.88, (0.98, 0.66, 0.8, 0.66), (0, 0.12, -0.06)), "boot": (V((1, 1, 1)), 0)},
	"Roach": {"thick": 1.2, "seat": (at, (tail - at).normalized()), "head": (0.8, (0.76, 0.62, 0.8, 0.62), (0, 0.1, -0.04)), "boot": (V((1.05, 0.9, 0.95)), 0)},
	"Flea1": {"thick": 0.8, "seat": (flea["BODY"].translation - up * 0.08, -up), "head": (0.8, (0.93, 0.66, 1.12, 0.7), (0, 0.2, -0.04)), "boot": (V((0.8, 0.8, 0.8)), 0)},
}
pieces = {}  # new piece -> [(mesh, color)]


def cut(name):  # its three torsos and its helmet, in the space of the model
	bug, fit, spine = bugs[name], FIT[name], SPINE[name]
	verts, faces, k = [], [], fit["thick"]
	for p in bug["parts"]:
		if p["name"] == "Body":
			vs, faces, mid, full = SMOOTH if name == "Bee" else bug["molds"][p["piece"]]
			verts = [v + mid if name == "Bee" else p["cf"] @ V([a * b / c for a, b, c in zip(v, p["size"], full)]) for v in vs]  # (Flea1's is a stretched egg)
	skin = BVHTree.FromPolygons(verts, faces)
	reach, heights = clothes["reach"], sorted(spine)

	def fitted(ray, wide, rows, clear=lambda h: 0):  # a surface of flat facets round him, no tighter than his skin anywhere on them. ray(a, h): from where inside him, and which way
		far = {(i, h): reach(skin, *ray(i * wide, h)) for i in range(round(360 / wide)) for h in rows}
		n = round(360 / wide)

		def at(a, h):  # how far out it is there
			i, k = divmod(a / wide, 1)
			j = min(max(1, sum(y <= h for y in rows)), len(rows) - 1)
			low, high = rows[j - 1:j + 1]
			m = min(1, max(0, (h - low) / (high - low)))
			return sum(far[(int(i) + di) % n, y] * u * v for di, u in ((0, 1 - k), (1, k)) for y, v in ((low, 1 - m), (high, m)))

		def surface(a, h, off):
			mid, way = ray(a, h)
			return mid + way * (at(a, h) + off * k)
		surface.grid = wide, rows
		corners = {c: ray(c[0] * wide, c[1]) for c in far}
		spots = []  # points all over the facets: the corners round each and their shares in it, which way it faces, and how far out his skin is there
		for i in range(n // 2):  # (one side: the other is alike)
			for low, high in zip(rows, rows[1:]):
				for u in (0, 0.17, 0.33, 0.5, 0.67, 0.83, 1):
					for v in (0, 0.2, 0.4, 0.6, 0.8, 1):
						mid, way = ray((i + u) * wide, low + (high - low) * v)
						spots.append(([((i, low), (1 - u) * (1 - v)), ((i + 1, low), u * (1 - v)), ((i, high), (1 - u) * v), ((i + 1, high), u * v)], mid, way, reach(skin, mid, way) + clear(low + (high - low) * v)))
		for turn in range(40):
			push = {}
			for shares, mid, way, r in spots:  # push out the corners of each facet he shows through
				at_it = sum(((corners[c][0] + corners[c][1] * far[c]) * w for c, w in shares), V((0, 0, 0)))
				short = r - (at_it - mid).dot(way)
				if short > 0.002:
					for c, w in shares:
						push[c] = max(push.get(c, 0), short * min(1, w * 1.6))
			for (i, h), more in push.items():
				far[i, h] += more
				far[-i % n, h] = far[i, h]
			if turn < 2:  # and no pits
				was = dict(far)
				for i, h in far:
					far[i, h] = max(was[i, h], (was[(i - 1) % n, h] + was[(i + 1) % n, h]) / 2)
		return surface

	def level(a, h):
		mid, up = V((0, 0, 0)), numpy.interp(h, heights, [spine[y][3] for y in heights])
		mid.y, mid.z, tip = (float(numpy.interp(h, heights, [spine[y][i] for y in heights])) for i in range(3))
		a, up = math.radians(a), math.radians(up)
		return mid, Matrix.Rotation(-math.radians(tip), 3, "X") @ V((math.sin(a) * math.cos(up), math.sin(up), -math.cos(a) * math.cos(up)))

	bottom, down = fit["seat"]
	ahead = V((1, 0, 0)).cross(down)  # with down straight down: -Z
	assert ahead.z < -0.5

	def under(a, e):
		a, e = math.radians(a), math.radians(-e)
		return bottom, (V((1, 0, 0)) * math.sin(a) + ahead * math.cos(a)) * math.cos(e) + down * math.sin(e)

	sew = script("build-ant-armor.py", "# --- 1: basic clothes")
	trunk = fitted(level, 22.5, [1.33, 1.6, 2.075, 2.2, 2.325, 2.45, 2.575, 2.7, 2.88] if name == "Beetle" else [1.2, 1.33, 1.6, 1.7, 2.075, 2.325, 2.575, 2.7, 2.79, 2.88])  # (from 1.7 up, some of the ant's ROLLS: the quilting bends where he does)
	seat = fitted(under, 22.5, [-90, -78, -55, -30, -10], lambda e: 0.03 * min(1, max(0, (-e - 20) / 20)))  # (close at the top: it goes in under the shirt)
	plate, box, helmet = sew["plate"], sew["box"], sew["helmet"]
	head = next(p for p in bug["parts"] if p["name"] == "Head")
	feelers = next(p for p in bug["parts"] if p["name"] == "Antenna")
	horns = [feelers["cf"] @ v for v in bug["molds"][feelers["piece"]][0]]

	def torso_plate(surface, on, *more, **others):  # the limbs' are cut once for all, below
		if on in ("Body", "Head") and surface:
			if others.get("rows"):  # quilting bends where all the rest does, or that shows through it
				others["step"] = trunk.grid[0], 0
				surface = lambda a, h, off: sew["laid"](trunk, a, h, lambda a, h: off)
			plate(surface, on, *more, **others)
	sew.update(trunk=trunk, plate=torso_plate, boots=lambda *a, **m: None, helmet=lambda: None, shoulderpad=lambda *a: None, EGGS=[],
		box=lambda on, surface, a, h, size, *more, **others: box(on, surface, a, h, [v * k for v in size], *more, **others),
		about=lambda cf, half, *_: seat if half == "Abdomen" else None,  # the trousers' seat
		parts=[{"name": n, "cf": None, "size": type("Half", (), {"__truediv__": lambda self, _, n=n: n})()} for n in ("Abdomen", "Body")])
	exec(RECIPE, sew)
	about = script("build-ant-armor.py", "# --- pieces")["about"]
	sew.update(about=about, HEAD=head["cf"].translation, SKULL=about(Matrix.Translation(head["cf"].translation), head["size"] / 2, 2), ant={"MESH": horns}, SET=4,
		parts=[{"name": "Antenna", "cf": Matrix(), "size": V((1, 1, 1))}])
	if name == "Beetle":  # his come out under its edge
		sew["sockets"] = lambda *a: None
	size, half, spot = fit["head"]
	helmet(size, half, spot)
	sew["parts"] = []
	exec(UNSEEN, sew)
	for n in (1, 2, 3):  # looked at from straight outside, no skin shows
		corners, tris, own = list(verts), [t for t in faces], len(faces)
		for p in sew["pieces"]:
			if p["set"] == n:
				me = p["ob"].data
				tris += [[len(corners) + i for i in f.vertices] for f in me.polygons]
				corners += [v.co.copy() for v in me.vertices]
		tree, bare, all_of = BVHTree.FromPolygons(corners, tris), [], 0
		for ray, heights_seen in ((level, numpy.arange(1.36, 2.86, 0.06)), (under, range(-84, -14, 8))):
			for h in heights_seen:
				for a in range(3, 360, 9):
					mid, way = ray(a, h)
					at = mid + way * 6
					while True:
						hit, normal, face, _ = tree.ray_cast(at, -way)
						if hit is None or face < own or normal.dot(way) > 0:
							break
						at = hit - way * 1e-3  # the back of a face isn't drawn
					all_of += 1
					if hit is not None and face < own:
						bare.append((a, round(float(h), 2)))
		print(name, n, "bare at", len(bare), "of", all_of)
		assert not bare, (name, n, "his skin shows at (angle, height)", bare)
	for p in sew["pieces"]:
		assert all(math.isfinite(c) and abs(c) < 7 for v in p["ob"].data.vertices for c in v.co), (name, p["on"])
		pieces.setdefault(name + ("Head" if p["set"] == 4 else f"Body{p['set']}"), []).append((p["ob"].data, linear(p["color"])))


for name in bugs:
	cut(name)


# --- limbs, each lying along +X about its middle, +Y its outer side (a leg's front)
def lie(cf, leg):
	x, at = cf.to_3x3().col[0].normalized(), cf.translation
	y = V((0, 0, -1)) if leg else V((-1 if at.x < 0 else 1, 0, 0))
	y = (y - x * y.dot(x)).normalized()
	return Matrix.Translation(at) @ Matrix((x, y, x.cross(y))).transposed().to_4x4()


ant = {n: next(p for p in clothes["bodies"]["Ant"] if p["name"] == on) for n, on in (("Arm", "WeaponArm"), ("Forearm", "WeaponForearm"), ("Leg", "Leg"), ("Shin", "Shin"))}
with bpy.data.libraries.load(os.path.join(MODELS, "ant-armor", "Ant Armor.blend")) as (kept, wanted):
	wanted.objects = [n for n in kept.objects if n[:8] in ("2 Right ", "3 Right ")]
for ob in sorted(wanted.objects, key=lambda o: o.name):
	limb = ob.name.split(".")[0][8:]
	if limb in ("Arm", "Forearm", "Leg", "Shin") and limb + ob.name[0] in MESH_IDS:  # (set 3's thighs are set 2's)
		me = ob.data.copy()
		me.transform(lie(ant[limb]["cf"], limb in ("Leg", "Shin")).inverted())
		pieces.setdefault(limb + ob.name[0], []).append((me, tuple(ob.color)))
# the Beetle's: as the Major's are cut (build-ant-clothes.py), in the space of the part that carries them (an arm's, from its joint)
his = {p["name"]: p for p in bugs["Beetle"]["parts"]}
clothes["molds"] = bugs["Beetle"]["molds"]
sew, plate, slab, sleeve, dome, shape, rod = (clothes[n] for n in ("sew", "plate", "slab", "sleeve", "dome", "shape", "rod"))
CANVAS, TROUSER, LEATHER, STRAP = (sew[n] for n in ("CANVAS", "TROUSER", "LEATHER", "STRAP"))
arm, fore, leg, shin = (his[n] for n in ("WeaponArm", "WeaponForearm", "Leg", "Shin"))


def made(name, into):
	for p in sew["pieces"][made.done:]:
		p["ob"].data.transform(into)
		pieces.setdefault("Beetle" + name, []).append((p["ob"].data, linear(p["color"])))
	made.done = len(sew["pieces"])


made.done, sew["FLAT"] = len(sew["pieces"]), 0.55
plate(sleeve(arm), "Arm", (-180, 180, -0.05, 1.3), CANVAS, -0.03, 0.1)
slab(dome(shape(arm), V((0, 0, 0)), wide=45), "Arm", (-180, 180, 0, 90), LEATHER, 0.0, 0.12)
made("Arm2", Matrix())
slab(sleeve(fore), "Forearm", (-180, 180, -0.24, 0.3), CANVAS, 0.0, 0.1)  # sleeves rolled up
made("Forearm1", Matrix())
slab(sleeve(fore), "Forearm", (-180, 180, -0.24, 0.75), LEATHER, 0.0, 0.1)
for h in (0.2, 0.5):
	slab(sleeve(fore), "Forearm", (-180, 180, h, h + 0.14), STRAP, 0.1, 0.05)
made("Forearm2", Matrix())
thigh, long = rod(leg, 0.31), leg["size"].x / 2
hip = lambda a, x, off: V((-1 * thigh(a, x, off).x, *thigh(a, x, off).yz))  # its other end
hip.grid = thigh.grid
plate(thigh, "Leg", (-180, 180, -long, long + 0.45), TROUSER, 0.0, 0.08)
plate(hip, "Leg", (-180, 180, long, long + 0.45), TROUSER, 0.0, 0.08)
made("Leg1", Matrix())
calf, long = rod(shin, 0.3), shin["size"].x
plate(calf, "Shin", (-180, 180, -long / 2, long * 0.2), TROUSER, 0.0, 0.08)
plate(calf, "Shin", (-180, 180, long * 0.05, long * 0.47), LEATHER, 0.06, 0.08)
made("Shin1", Matrix())
assert set(pieces) == set(MESH_IDS), set(pieces) ^ set(MESH_IDS)

# --- one mesh a piece, all sharing one picture of their colors
near = lambda c: tuple(round(v, 3) for v in c[:3])
colors = sorted({near(c) for cloth in pieces.values() for _, c in cloth})
assert len(colors) <= 16
for name, cloth in pieces.items():
	bm = bmesh.new()
	uv = bm.loops.layers.uv.new("UVMap")
	for me, color in cloth:
		n = len(bm.faces)
		while me.uv_layers:
			me.uv_layers.remove(me.uv_layers[0])
		bm.from_mesh(me)
		bm.faces.ensure_lookup_table()
		cell = colors.index(near(color))
		for f in bm.faces[n:]:
			for l in f.loops:  # inside the color's cell, clear of its edges
				p = l.vert.co
				l[uv].uv = (cell % 4 + 0.5 + 0.04 * (p.x + p.z)) / 4, (cell // 4 + 0.5 + 0.03 * (p.y + p.x)) / 4
	low, high = (V([pick(v.co[i] for v in bm.verts) for i in range(3)]) for pick in (min, max))
	bm.transform(Matrix.Translation(-(low + high) / 2))
	bmesh.ops.triangulate(bm, faces=bm.faces)
	me = bpy.data.meshes.new(name)
	bm.to_mesh(me)
	bm.free()
	worn[name] = me, (low + high) / 2, high - low
CELL, srgb = clothes["CELL"], clothes["srgb"]
picture = bpy.data.images.new("colors", 4 * CELL, 4 * CELL)
px = numpy.zeros((4 * CELL, 4 * CELL, 4), numpy.float32)
px[..., 3] = 1
for i, c in enumerate(colors):
	px[i // 4 * CELL:(i // 4 + 1) * CELL, i % 4 * CELL:(i % 4 + 1) * CELL, :3] = [srgb(v) for v in c]
picture.pixels = px.ravel()
picture.filepath_raw, picture.file_format = os.path.join(UPLOAD, "BB_bugarmor_Colors.png"), "PNG"
picture.save()
TO_BLENDER = clothes["TO_BLENDER"]
for name in pieces:
	ob = bpy.data.objects.new("export", worn[name][0])
	bpy.context.scene.collection.objects.link(ob)
	ob.matrix_world = TO_BLENDER @ Matrix.Rotation(math.pi, 4, "Y")  # saved turned: the 3D Importer gives an .obj half a turn about Y
	bpy.ops.object.select_all(action="DESELECT")
	ob.select_set(True)
	bpy.ops.wm.obj_export(filepath=(file := os.path.join(UPLOAD, f"BB_bugarmor_{name}.obj")), export_selected_objects=True, export_materials=False, export_triangulated_mesh=True)
	named(file)
	bpy.data.objects.remove(ob)


# --- who wears what: (the part that carries it, piece, its place, its size)
def limbs(name):  # name, frame, size
	if name == "Bee Banner Bearer":  # its left arms are on the flag's pole: from the game's model
		out = []
		for item in ET.parse(os.path.join(BUGS, name + ".rbxmx")).iter("Item"):
			if item.get("class") == "MeshPart":
				n = [float(e.text) for e in item.find("Properties/CoordinateFrame[@name='CFrame']")]
				out.append((item.find("Properties/string[@name='Name']").text, Matrix([[*n[3 + 3 * r:6 + 3 * r], n[r]] for r in range(3)] + [[0, 0, 0, 1]]),
					V([float(e.text) for e in item.find("Properties/Vector3[@name='size']")])))
		return out
	if name == "Flea":  # his arms are molded, hanging from their joints: as the sticks the shared pieces were cut for
		return [straight(p) if "joint" in p and "rm" in p["name"] else (p["name"], p["cf"], V((p["size"].x * 1.1, *(p["size"].yz * 1.15)))) for p in bugs["Flea1"]["parts"]]  # (roomy trousers: over his knees)
	return [(p["name"], p["cf"], p["size"]) for p in bugs[name]["parts"]]


def straight(p):
	upper = p["piece"] == "UpperArm"
	long = flea["UPPER" if upper else "LOWER"] * p["size"].y / bugs["Flea1"]["molds"][p["piece"]][3].y
	down = -p["cf"].to_3x3().col[1]
	return p["name"], Matrix.Translation(p["cf"] @ p["joint"] + down * long / 2) @ V((1, 0, 0)).rotation_difference(down).to_matrix().to_4x4(), V((long * 1.1, 0.13, 0.13) if upper else (long, 0.115, 0.115))


WEARERS = {"Beetle": "Beetle", "Bee": "Bee", "Bee Banner Bearer": "Bee", "Roach": "Roach", "Flea": "Flea1"}  # model -> whose torso and helmet
dressed = {}
for name, bug in WEARERS.items():
	boot, back = FIT[bug]["boot"]
	for n in (1, 2, 3):
		out, seen = [], []
		dressed[name, n] = out
		for piece, on in ((f"{bug}Body{n}", "Body"), (bug + "Head", "Head")):
			_, mid, size = worn[piece]
			out.append((on, piece, Matrix.Translation(mid), size))
		for on, cf, size in limbs(name):
			limb = on.removeprefix("Weapon").removeprefix("Flag")
			if limb not in ant:
				continue
			leg, side = limb in ("Leg", "Shin"), "Left" if cf.translation.x < 0 else "Right"
			seen.append((limb, side))
			if bug == "Beetle":
				piece, frame = {"Arm": ("MajorLowerArm", "BeetleArm2", f"Major{side}Arm"), "Forearm": ("BeetleForearm1", "BeetleForearm2", f"Major{side}Forearm"),
					"Leg": ("BeetleLeg1", "MajorLeg", "MajorLeg"), "Shin": ("BeetleShin1", "BeetleShin1", "MajorShin")}[limb][n - 1], cf
				if piece.startswith("Major"):
					was = clothes["one"]("Ant Major", limb if leg or side == "Left" else "Weapon" + limb, 1 if leg or side == "Right" else -1)
					of = was["size"] if leg else major_molds[was["piece"]][3]
					k = V([a / b for a, b in zip(size, of)])
				else:
					k = V((1, 1, 1))
					if not leg:
						frame = cf @ Matrix.Translation(bugs[bug]["molds"][("UpperArm" if limb == "Arm" else side + "Forearm")][2] * -1)
			else:
				low = not leg and seen.count((limb, side)) > 1  # its lower arms have sleeves only, as the ant's
				piece = limb if n == 1 or low else limb + ("2" if limb == "Leg" else str(n))
				frame, wide = lie(cf, leg), size.y / ant[limb]["size"].y
				if bug == "Roach" and limb == "Forearm":  # in the game its forearms are thicker than build-roach.py's sticks (finish-bugs.mjs: LANKY)
					wide *= 1.7
				k = V((size.x / ant[limb]["size"].x, wide, wide))
			grow = lambda v: V([a * b for a, b in zip(v, k)])
			_, mid, full = worn[piece]
			out.append((on, piece, frame @ Matrix.Translation(grow(mid)), grow(full)))
			if limb == "Shin":  # and the boot under it
				ankle = cf @ V((size.x / 2, 0, 0))
				_, mid, full = worn["Foot"]
				out.append(("Foot", "Foot", Matrix.Translation(V((ankle.x, 0, ankle.z + back)) + V([a * b for a, b in zip(mid, boot)])), V([a * b for a, b in zip(full, boot)])))
		tris = sum(len(worn[w[1]][0].polygons) for w in out)
		print(name, n, len(out), "pieces,", tris, "triangles")
		assert tris < 5000, "more than a PS2 character has"

ids = clothes["MESH_IDS"] | MESH_IDS
painted = lambda piece: COLORS if piece in MESH_IDS else clothes["MAJOR_COLORS"] if piece.startswith("Major") else clothes["COLORS"]


def xml(on, piece, cf, size):
	at = "".join(f"<{t}>{v:.6f}</{t}>" for t, v in zip("XYZ", cf.translation)) + "".join(f"<R{i}{j}>{cf[i][j]:.7f}</R{i}{j}>" for i in range(3) for j in range(3))
	full, size = ("".join(f"<{t}>{v:.5f}</{t}>" for t, v in zip("XYZ", s)) for s in (worn[piece][2], size))
	return (f'<Item class="MeshPart"><Properties><string name="Name">{on}</string><bool name="Anchored">true</bool><bool name="CanCollide">false</bool><bool name="CanTouch">false</bool><bool name="CastShadow">false</bool>'
		f'<CoordinateFrame name="CFrame">{at}</CoordinateFrame><Color3uint8 name="Color3uint8">4294967295</Color3uint8><token name="Material">{matte.of(on, ())}</token><Content name="MeshId"><url>{ids[piece]}</url></Content>'
		f'<Content name="TextureID"><url>{painted(piece)}</url></Content><Vector3 name="InitialSize">{full}</Vector3><Vector3 name="size">{size}</Vector3></Properties>{matte.paint(painted(piece))}</Item>\n')


TRY = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else None
for n in (1, 2, 3):
	with open(os.path.join(TRY or BUGS, f"Bug Armor {n}.rbxmx"), "w", encoding="utf8", newline="\n") as f:
		f.write(f'<roblox version="4">\n<Item class="Model"><Properties><string name="Name">Bug Armor {n}</string></Properties>\n')
		for name in WEARERS:
			ready = TRY or all(ids[w[1]] and painted(w[1]) for w in dressed[name, n])
			f.write(f'<Item class="Model"><Properties><string name="Name">{name}</string></Properties>\n' + "".join(xml(*w) for w in dressed[name, n] if ready) + "</Item>\n")
		f.write("</Item>\n</roblox>\n")
print(sum(not i for i in MESH_IDS.values()), "of", len(MESH_IDS), "meshes wait for their IDs", "" if COLORS else "(and their picture)")

# --- the views: sets 1 to 3 across, and down: front, three-quarter, side, back
scene = bpy.context.scene
for ob in list(scene.objects):
	bpy.data.objects.remove(ob)


def material(color=None, image=None):
	mat = bpy.data.materials.new("Paint")
	if color:
		mat.diffuse_color = linear(color)
	else:
		mat.use_nodes = True
		mat.node_tree.nodes.active = node = mat.node_tree.nodes.new("ShaderNodeTexImage")
		node.image = image
	return mat


picture.pack()
theirs = {f: material(None, bpy.data.images.load(os.path.join(MODELS, "big-bugs-upload", *f))) for f in (("ant-armor-1", "BB_antarmor1_Colors.png"), ("major-armor-3", "BB_majorarmor3_Colors.png"))}
paint, (plain, plated) = material(None, picture), theirs.values()
for name, (me, _, _) in worn.items():
	me.materials.clear()
	me.materials.append(paint if name in MESH_IDS else plated if name.startswith("Major") else plain)
	for f in me.polygons:
		f.use_smooth = True
	me.set_sharp_from_angle(angle=math.radians(50))
scene.render.engine = "BLENDER_WORKBENCH"
sh = scene.display.shading
sh.light, sh.color_type, sh.show_cavity, sh.cavity_type, sh.show_backface_culling = "STUDIO", "TEXTURE", True, "WORLD", True
scene.display.render_aa = "8"
scene.world = scene.world or bpy.data.worlds.new("World")
scene.world.color = (0.72, 0.7, 0.66)
scene.view_settings.view_transform, scene.view_settings.exposure = "Standard", 0.7
cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
cam.data.type, cam.data.clip_end = "ORTHO", 200
scene.collection.objects.link(cam)
scene.camera = cam
WIDE, HIGH = 1500, 600
scene.render.resolution_x, scene.render.resolution_y = WIDE, HIGH
scene.render.filepath = os.path.join(bpy.app.tempdir, "view.png")
for name in bugs:
	gap = {"Bee": 4.2, "Flea1": 4}.get(name, 5.2)
	cam.data.ortho_scale = gap * 3
	cam.matrix_world = Matrix.Translation(TO_BLENDER @ V((0, gap * 3 * HIGH / WIDE / 2 - 0.15, 0))) @ Matrix.Rotation(math.pi, 4, "Z") @ Matrix.Translation((0, -50, 0)) @ Matrix.Rotation(math.pi / 2, 4, "X")
	objects = []
	for n in (1, 2, 3):
		for p in bugs[name]["parts"]:
			if p["name"] == "Foot" or name == "Bee" and p["name"] in FURS | {"Body"}:
				continue
			verts, faces, _, full = bugs[name]["molds"][p["piece"]]
			me = bpy.data.meshes.new("m")
			me.from_pydata(verts, [], faces)
			me.shade_smooth()
			me.set_sharp_from_angle(angle=0.9)
			me.materials.append(material(p["color"]))
			objects.append((n, bpy.data.objects.new("m", me), p["cf"] @ Matrix.Diagonal((*[a / b for a, b in zip(p["size"], full)], 1))))
		for _, piece, cf, size in dressed["Flea" if name == "Flea1" else name, n]:
			objects.append((n, bpy.data.objects.new(piece, worn[piece][0]), cf @ Matrix.Diagonal((*[a / b for a, b in zip(size, worn[piece][2])], 1))))
	for _, ob, _ in objects:
		scene.collection.objects.link(ob)
	rows = []
	for yaw in (0, -math.pi / 5, -math.pi / 2, math.pi):
		for n, ob, cf in objects:
			ob.matrix_world = TO_BLENDER @ Matrix.Translation(((2 - n) * gap, 0, 0)) @ Matrix.Rotation(yaw, 4, "Y") @ cf
		bpy.ops.render.render(write_still=True)
		img = bpy.data.images.load(scene.render.filepath)
		rows.append(numpy.array(img.pixels[:], dtype=numpy.float32).reshape(HIGH, WIDE, 4))
		bpy.data.images.remove(img)
	sheet = numpy.concatenate(rows[::-1], 0)
	img = bpy.data.images.new("sheet", sheet.shape[1], sheet.shape[0])
	img.pixels = sheet.ravel()
	img.filepath_raw, img.file_format = os.path.join(OUT, name.lower() + ".png"), "PNG"
	img.save()
	for _, ob, _ in objects:
		bpy.data.objects.remove(ob)
