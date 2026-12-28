# The ants' armor (build-ant-armor.py) as the game wears it: set 1 (shirt, trousers, scarf, belt, boots and the green helmet) on the Ant and the Ant Banner Bearer,
# and set 3 (padding, chestplate, arm guards, shin plates; the same helmet and boots) on the Ant Major, cut again for his shape, and on the Ant (the Queensguard),
# in the Captain's meshes (build-ant-captain.py), which were cut on him.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --factory-startup --python-exit-code 1 -P tools/build-ant-clothes.py
#   reads assets/models/ant-armor/Ant Armor.blend; runs build-ant.py, build-ant-armor.py and build-ant-major.py for their shapes (without their files)
#   ->  src/shared/Models/Bugs/Ant Clothes.rbxmx and Ant Armor 3.rbxmx (a Model for each ant model, each piece where it goes on it, named for the part that carries it: Gear.equip puts it on),
#       assets/models/big-bugs-upload/ant-armor-1/ and major-armor-3/ (what to upload), assets/models/ant-clothes/sheet.png
# One mesh does for every limb it can: a sleeve is the same all round, so it serves both sides, both pairs of arms, and stretches with the arm.
# shortcut: a piece with no MeshId below, or no picture, is left off in the game; upload it, fill in its ID and run this again.
import json, math, os, sys
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bmesh, bpy, numpy
from mathutils import Matrix, Vector as V
from mathutils.bvhtree import BVHTree
import bugparts, matte, walkrig
from obj_names import named

COLORS = "rbxassetid://115484239876705"  # BB_antarmor1_Colors.png's image ID
MESH_IDS = {"Body": "rbxassetid://85766447199282", "Head": "rbxassetid://81833415411972", "Arm": "rbxassetid://124636709881319", "Forearm": "rbxassetid://122559424462668", "Leg": "rbxassetid://137550570787690", "Shin": "rbxassetid://135238025172666", "Foot": "rbxassetid://89693374907990"}
MAJOR_COLORS = "rbxassetid://129077607916662"  # BB_majorarmor3_Colors.png's
MESH_IDS |= {"Major" + n: i for n, i in {"Body": "rbxassetid://111224836224249", "RightArm": "rbxassetid://111082243500505", "LeftArm": "rbxassetid://91583221579208", "RightForearm": "rbxassetid://105117717159926", "LeftForearm": "rbxassetid://83785584673411", "LowerArm": "rbxassetid://131061514335726", "Leg": "rbxassetid://114387183443935", "Shin": "rbxassetid://89591663719591"}.items()}
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MODELS = os.path.join(ROOT, "assets", "models")
OUT, UPLOAD = os.path.join(MODELS, "ant-clothes"), os.path.join(MODELS, "big-bugs-upload")
SETS = {False: ("ant-armor-1", "BB_antarmor1_"), True: ("major-armor-3", "BB_majorarmor3_")}  # whether it's the Major's -> its folder, its files' names
for folder in (OUT, *(os.path.join(UPLOAD, f) for f, _ in SETS.values())):
	os.makedirs(folder, exist_ok=True)
majors = lambda piece: piece.startswith("Major")
TO_BLENDER = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
CELL = 32
srgb = lambda c: 12.92 * c if c <= 0.0031308 else 1.055 * c ** (1 / 2.4) - 0.055
linear = lambda c: (*[(v / 255 / 12.92 if v <= 10 else ((v / 255 + 0.055) / 1.055) ** 2.4) for v in c], 1)


def script(name, until, swap=("", "")):  # another script's names, run as far as `until`
	names = {"__file__": os.path.join(ROOT, "tools", name), "__name__": "part"}
	with open(names["__file__"], encoding="utf8") as f:
		source = f.read()
	assert until in source and swap[0] in source, name
	exec(source.split(until)[0].replace(*swap) if swap[0] else source.split(until)[0], names)
	return names


major = script("build-ant-major.py", '\nsave("Ant Major"')
bodies = {
	"Ant": script("build-ant.py", "# --- the Roblox model")["parts"],
	"Ant Banner Bearer": script("build-ant.py", "# --- the Roblox model", ('BEARER = "bearer" in sys.argv', "BEARER = True"))["parts"],
	"Ant Major": [p for p in major["parts"] if not any(p is g for g in major["gear"])],
}
sew = script("build-ant-armor.py", "# --- 1: basic clothes")  # its cutting tools, for the Major's
sew["SET"] = 3
one = lambda body, name, side=1: next(p for p in bodies[body] if p["name"] == name and p["cf"].translation.x * side >= -1e-6)
molds = bugparts.molds
pieces = {}  # piece -> [(mesh in the space of the part that carries it, color)]

# --- the ant's, as they were made on him
with bpy.data.libraries.load(os.path.join(MODELS, "ant-armor", "Ant Armor.blend")) as (source, wanted):
	wanted.objects = [n for n in source.objects if n.startswith("1 ")]
CARRIER = {"Body": "Body", "Head": "Head", "Right Arm": "WeaponArm", "Right Forearm": "WeaponForearm", "Right Leg": "Leg", "Right Shin": "Shin", "Right Foot": "Shin"}
for ob in sorted(wanted.objects, key=lambda o: o.name):
	bpy.context.scene.collection.objects.link(ob)
	name = ob.name.split(".")[0][2:]
	if name in CARRIER:
		me = ob.data.copy()
		on = one("Ant", CARRIER[name])["cf"]
		shin = one("Ant", "Shin")
		ankle = shin["cf"] @ V((shin["size"].x / 2, 0, 0))
		me.transform(Matrix.Translation((-ankle.x, 0, -ankle.z)) if name == "Right Foot" else on.inverted())  # the boot's: under his ankle, on the ground
		pieces.setdefault(name.removeprefix("Right "), []).append((me, tuple(ob.color)))

# --- the Major's own: the same cut, laid on his shape
def world(p):  # his part as a tree of faces, in the space of the model
	verts, faces, _, size = molds[p["piece"]]
	return BVHTree.FromPolygons([p["cf"] @ V([a * b / c for a, b, c in zip(v, p["size"], size)]) for v in verts], faces)


def reach(tree, at, way):  # from inside him out to his skin: the last face that way
	far, hit = 0.0, tree.ray_cast(at, way)
	while hit[0] is not None:
		far = (hit[0] - at).length
		hit = tree.ray_cast(hit[0] + way * 1e-3, way)
	return far


body = one("Ant Major", "Body")
skin = world(body)
CHEST, TIP = 4.4, math.radians(14)  # his levels': high behind, as he leans


def trunk(a, h, off):  # angle 0 ahead, height where the level crosses his middle
	# From CHEST up the levels stop rising and fan out instead, so it closes over his hunch: at CHEST + 1 they point straight up his back.
	a, up = math.radians(a), math.radians(90 * max(0, h - CHEST))
	at = V((0, min(h, CHEST), 0))
	way = Matrix.Rotation(-TIP, 3, "X") @ V((math.sin(a) * math.cos(up), math.sin(up), -math.cos(a) * math.cos(up)))
	return at + way * (reach(skin, at, way) + off)


NECK, AHEAD = V((0, 4.55, -0.2)), V((0, 0.02, -1)).normalized()  # his head stands out ahead of his chest: the scarf goes round it


def collar(a, h, off):  # h: degrees out from straight ahead; angle 0: under his chin
	a, h = math.radians(a), math.radians(h)
	up = V((0, 1, 0))
	up = (up - AHEAD * up.dot(AHEAD)).normalized()
	way = AHEAD * math.cos(h) + (V((1, 0, 0)) * math.sin(a) - up * math.cos(a)) * math.sin(h)
	return NECK + way * (reach(skin, NECK, way) + off)


def dome(tree, at, sign=1, wide=22.5):  # his shape from a point inside him, h degrees up from level (down, with sign -1): it closes at 90
	def f(a, h, off):
		a, h = math.radians(a), math.radians(h)
		way = V((math.sin(a) * math.cos(h), sign * math.sin(h), -math.cos(a) * math.cos(h)))
		return at + way * (reach(tree, at, way) + off)
	f.grid = wide, [0, 20, 40, 60, 78]
	return f


def shape(p):  # a limb's own mesh, in the space of its mold
	return BVHTree.FromPolygons([v + molds[p["piece"]][2] for v in molds[p["piece"]][0]], molds[p["piece"]][1])


def sleeve(p, turn=0):  # hangs down its own -Y from the joint; angle 0 its outer side (a left one's, with turn 180), height: studs down it
	mesh = shape(p)

	def at(a, h, off):
		a, mid = math.radians(a + turn), V((0, -h, 0))
		way = V((math.cos(a), 0, math.sin(a)))
		return mid + way * (reach(mesh, mid, way) + off)
	at.grid = 45, [-0.3, 0, 0.35, 0.8, 1.05]
	return at


trunk.grid = 22.5, [2.5, 2.85, 3.3, 3.8, 4.4, 4.6, 4.75, 5.0, 5.2]
collar.grid = 22.5, [32, 38, 44, 50, 57, 64]
plate, box, CANVAS, TROUSER, CLOTH, LEATHER, BRASS, STEEL, PLATE, STRAP = (sew[n] for n in ("plate", "box", "CANVAS", "TROUSER", "CLOTH", "LEATHER", "BRASS", "STEEL", "PLATE", "STRAP"))
sew["FLAT"], sew["layer"] = 0.66, lambda off, on: 0.05 + off * sew["FLAT"]  # offs and thicknesses are the ant's; he's over twice as big, so all of it is thicker


def made(name, into):  # what was cut since the last time, as the Major's piece of that name
	for p in sew["pieces"][made.done:]:
		me = p["ob"].data
		me.transform(into)
		pieces.setdefault("Major" + name, []).append((me, linear(p["color"])))
	made.done = len(sew["pieces"])


def slab(surface, on, shape, color, off, thick):  # a plate that stands off him by `off`, filled in underneath, so no gap shows at its ends
	plate(surface, on, shape, color, -0.05, off + thick + 0.05)


made.done = len(sew["pieces"])
level = lambda y: 2.84 + (y - 1.79) * 1.56  # a height on the ant's chest -> the same on his
ROLL, ROLLS = 0.27, [2.7 + i * 0.27 for i in range(10)]  # quilting, up over his hunch
plate(trunk, "Body", (-180, 180, 2.3, 2.8), CANVAS, 0.03, 0.09)
plate(dome(skin, V((0, 2.5, 0.1)), -1), "Body", (-180, 180, 0, 90), TROUSER, 0.0, 0.07)
plate(trunk, "Body", (-180, 180, ROLLS[0], CHEST + 1), TROUSER, lambda a, y: 0.06 + 0.25 * (ROLL - (y - ROLLS[0]) % ROLL), 0.03, rows=[y + d for y in ROLLS[1:] for d in (-0.012, 0.001)], step=(22.5, 0))
plate(collar, "Body", (45, 315, 32, 41), CLOTH, 0.09, 0.21)
plate(collar, "Body", (56, 304, 39, 47), CLOTH, 0.08, 0.13)  # (its front is under the chestplate)
plate(trunk, "Body", (-180, 180, 2.5, 2.76), LEATHER, 0.09, 0.14)
box("Body", trunk, 0, 2.63, (0.46, 0.38, 0.18), BRASS, 0.13)
for s in (1, -1):
	box("Body", trunk, s * 52, 2.52, (0.44, 0.5, 0.45), LEATHER, 0.13)
	box("Body", trunk, s * 52, 2.67, (0.5, 0.22, 0.51), LEATHER, 0.13)
sink = lambda a, h, off: trunk(a, h, off * (1 - 0.3 * min(1, max(0, (h - level(2.6)) / 0.9))))  # it comes down to him towards its top
sink.grid = trunk.grid
for s, chin in ((0, 4.72), (180, 5.05)):  # the chestplate, front and back: up to his chin, and behind on over his hunch
	low, bend = level(2.6), level(2.6) + (chin - level(2.6)) * 0.47
	slab(trunk, "Body", (s - 63, s + 63, level(2.2), low), STEEL, 0.17, 0.12)
	slab(sink, "Body", [(s - 62, low), (s + 62, low), (s + 54, bend), (s + 30, chin), (s - 30, chin), (s - 54, bend)], STEEL, 0.26, 0.14)
	slab(trunk, "Body", [(s - 28, level(2.3)), (s + 28, level(2.3)), (s + 19, level(2.52)), (s - 19, level(2.52))], PLATE, 0.3, 0.08)
	for y in (1.79, 1.98):
		slab(trunk, "Body", (s - 36, s + 36, level(y), level(y + 0.16)), PLATE, 0.18, 0.12)
	for y in (2.17, 2.54):
		slab(trunk, "Body", (s - 66, s + 66, level(y), level(y + 0.1)), STEEL, 0.3, 0.08)
for s in (1, -1):
	for y in (1.81, 2.0):
		slab(trunk, "Body", (s * 90 - 56, s * 90 + 56, level(y), level(y + 0.12)), STRAP, 0.18, 0.05)
made("Body", body["cf"].inverted())
arms = {"Right": (one("Ant Major", "WeaponArm"), one("Ant Major", "WeaponForearm"), 0), "Left": (one("Ant Major", "Arm", -1), one("Ant Major", "Forearm", -1), 180)}
middle = lambda p: Matrix.Translation(-molds[p["piece"]][2])
sew["FLAT"] = 0.55  # cut at the mold's size, and he wears it bigger
for side, (arm, fore, turn) in arms.items():
	plate(sleeve(arm), "Arm", (-180, 180, -0.05, 1.32), CANVAS, -0.03, 0.1)
	if side == "Right":
		plate(dome(shape(arm), V((0, 0, 0)), wide=45), "Arm", (-180, 180, 0, 90), CANVAS, -0.03, 0.1)
		made("LowerArm", middle(arm))  # his small arms have sleeves only, as the ant's lower ones
		plate(sleeve(arm), "Arm", (-180, 180, -0.05, 1.32), CANVAS, -0.03, 0.1)
	slab(sleeve(arm, turn), "Arm", (-85, 85, -0.05, 1.05), PLATE, 0.1, 0.17)
	slab(dome(shape(arm), V((0, 0, 0)), wide=45), "Arm", (-180, 180, 0, 90), LEATHER, 0.28, 0.08)
	made(side + "Arm", middle(arm))
	slab(sleeve(fore), "Forearm", (-180, 180, -0.24, 0.8), LEATHER, 0.0, 0.1)
	for h in (0.36, 0.6):
		slab(sleeve(fore), "Forearm", (-180, 180, h, h + 0.14), STRAP, 0.1, 0.05)
	slab(sleeve(fore, turn), "Forearm", (-85, 85, -0.2, 0.3), PLATE, 0.15, 0.17)
	made(side + "Forearm", middle(fore))
sew["FLAT"] = 0.66


def rod(p, ball):  # a leg's half, down its +X; angle 0 ahead, height: studs from its middle, and past its end on round the ball there
	long, thick = p["size"].x / 2, p["size"].y / 2 * 1.04

	def at(a, x, off):
		a, bend = math.radians(a), max(0, x - long) / ball
		r = (max(thick, ball) if bend else thick) + off
		return V((min(x, long) + math.sin(bend) * r, -math.cos(a) * math.cos(bend) * r, math.sin(a) * math.cos(bend) * r))
	at.grid = 45, [long, long + 0.25, long + 0.5]
	return at


leg, shin = one("Ant Major", "Leg"), one("Ant Major", "Shin")
thigh, long = rod(leg, 0.45), leg["size"].x / 2
plate(thigh, "Leg", (-180, 180, -long, long + 0.65), TROUSER, 0.0, 0.08)
hip = lambda a, x, off: V((-1 * thigh(a, x, off).x, *thigh(a, x, off).yz))  # its other end
hip.grid = thigh.grid
plate(hip, "Leg", (-180, 180, long, long + 0.65), TROUSER, 0.0, 0.08)
slab(thigh, "Leg", [(-60, long - 0.3), (60, long - 0.3), (70, long), (45, long + 0.3), (-45, long + 0.3), (-70, long)], LEATHER, 0.1, 0.12)
made("Leg", Matrix())
calf, long = rod(shin, 0.4), shin["size"].x
down = lambda t: long * (t - 0.5)
plate(calf, "Shin", (-180, 180, down(0), down(0.7)), TROUSER, 0.0, 0.08)
plate(calf, "Shin", (-180, 180, down(0.55), down(0.97)), LEATHER, 0.06, 0.08)
slab(calf, "Shin", [(-110, down(0.14)), (0, down(0.02)), (110, down(0.14)), (95, down(0.8)), (-95, down(0.8))], STEEL, 0.15, 0.17)
slab(calf, "Shin", [(-20, down(0.1)), (20, down(0.1)), (13, down(0.75)), (-13, down(0.75))], PLATE, 0.3, 0.13)
made("Shin", Matrix())
assert set(pieces) == set(MESH_IDS), set(pieces) ^ set(MESH_IDS)

# --- one mesh a piece, a set's all sharing one picture of its colors
colors = {big: sorted({c for name, cloth in pieces.items() if majors(name) == big for _, c in cloth}) for big in SETS}
assert all(len(c) <= 16 for c in colors.values())
worn = {}  # piece -> its mesh about its middle, that middle, its size
for name, cloth in pieces.items():
	bm = bmesh.new()
	uv = bm.loops.layers.uv.new("UVMap")
	for me, color in cloth:
		n = len(bm.faces)
		while me.uv_layers:
			me.uv_layers.remove(me.uv_layers[0])
		bm.from_mesh(me)
		bm.faces.ensure_lookup_table()
		cell = colors[majors(name)].index(color)
		for f in bm.faces[n:]:
			for l in f.loops:  # inside the color's cell, clear of its edges
				p = l.vert.co
				l[uv].uv = (cell % 4 + 0.5 + 0.04 * (p.x + p.z)) / 4, (cell // 4 + 0.5 + 0.04 * (p.y + p.x)) / 4
	low, high = (V([pick(v.co[i] for v in bm.verts) for i in range(3)]) for pick in (min, max))
	bm.transform(Matrix.Translation(-(low + high) / 2))
	bmesh.ops.triangulate(bm, faces=bm.faces)
	me = bpy.data.meshes.new(name)
	bm.to_mesh(me)
	bm.free()
	worn[name] = me, (low + high) / 2, high - low
pictures = {}
for big, (folder, prefix) in SETS.items():
	pictures[big] = picture = bpy.data.images.new("colors", 4 * CELL, 4 * CELL)
	px = numpy.zeros((4 * CELL, 4 * CELL, 4), numpy.float32)
	px[..., 3] = 1
	for i, c in enumerate(colors[big]):
		px[i // 4 * CELL:(i // 4 + 1) * CELL, i % 4 * CELL:(i % 4 + 1) * CELL, :3] = [srgb(v) for v in c[:3]]
	picture.pixels = px.ravel()
	picture.filepath_raw, picture.file_format = os.path.join(UPLOAD, folder, prefix + "Colors.png"), "PNG"
	picture.save()
for name, (me, _, _) in worn.items():
	ob = bpy.data.objects.new("export", me)
	bpy.context.scene.collection.objects.link(ob)
	ob.matrix_world = TO_BLENDER @ Matrix.Rotation(math.pi, 4, "Y")  # saved turned: the 3D Importer gives an .obj half a turn about Y
	bpy.ops.object.select_all(action="DESELECT")
	ob.select_set(True)
	bpy.ops.wm.obj_export(filepath=(file := os.path.join(UPLOAD, SETS[majors(name)][0], SETS[majors(name)][1] + name.removeprefix("Major") + ".obj")), export_selected_objects=True, export_materials=False, export_triangulated_mesh=True)
	named(file)
	bpy.data.objects.remove(ob)

# --- who wears what: (the part that carries it, piece, its place, its size)
OF = {"Body": "Body", "Head": "Head", "Arm": "Arm", "WeaponArm": "Arm", "FlagArm": "Arm", "Forearm": "Forearm", "WeaponForearm": "Forearm", "FlagForearm": "Forearm", "Leg": "Leg", "Shin": "Shin"}
CARRIES = {"Body": "Body", "Head": "Head", "Arm": "WeaponArm", "Forearm": "WeaponForearm", "Leg": "Leg", "Shin": "Shin"}
HELMET, BOOT, BACK = 1.32, V((2.9, 2.6, 2.6)), 0.13  # the Major's: how many times the ant's; his boots stand further back, round his heels
dressed = {}
for name, parts in bodies.items():
	big, dressed[name] = name == "Ant Major", []
	for p in parts:
		piece = OF.get(p["name"])
		if not piece:
			continue
		own = big and piece != "Head"
		if own:
			side, small = "Left" if p["cf"].translation.x < 0 else "Right", p["size"].y < 2  # (his small arms: only the upper half has a sleeve)
			if small and piece == "Forearm":
				continue
			piece = "Major" + ("LowerArm" if small and piece == "Arm" else side + piece if piece in ("Arm", "Forearm") else piece)
		_, mid, size = worn[piece]
		if own:
			k = V([a / b for a, b in zip(p["size"], molds[p["piece"]][3])]) if "Arm" in piece or "Forearm" in piece else V((1, 1, 1))
		elif big:
			k = V((HELMET,) * 3)
		else:  # stretched along its limb as that is longer, and thicker as it is thicker
			k = V([a / b for a, b in zip(p["size"], one("Ant", CARRIES[piece])["size"])])
		grow = lambda v: V([a * b for a, b in zip(v, k)])
		dressed[name].append((p["name"], piece, p["cf"] @ Matrix.Translation(grow(mid)), grow(size)))
		if p["name"] == "Shin":  # and the boot under it
			ankle = p["cf"] @ V((p["size"].x / 2, 0, 0))
			if (p["cf"] @ V((-p["size"].x / 2, 0, 0))).y < ankle.y:
				ankle = p["cf"] @ V((-p["size"].x / 2, 0, 0))
			k = BOOT if big else V((1, 1, 1))
			_, mid, size = worn["Foot"]
			dressed[name].append(("Foot", "Foot", Matrix.Translation(V((ankle.x, 0, ankle.z + (BACK if big else 0))) + grow(mid)), grow(size)))
	print(name, {w[1]: len(worn[w[1]][0].polygons) for w in dressed[name]} if name == "Ant Major" else "", len(dressed[name]), "pieces,", sum(len(worn[w[1]][0].polygons) for w in dressed[name]), "triangles")

# --- set 3 on the Ant: the Captain's meshes, already uploaded, each where it was cut on the standing ant
THIRD = "Ant in set 3"
captain = script("build-ant-captain.py", "ROOT = ")
FOLDER = os.path.join(UPLOAD, "ant-armor-3")
with open(os.path.join(FOLDER, "places.json")) as f:
	places = json.load(f)
bodies[THIRD], dressed[THIRD] = bodies["Ant"], []
for n, at in places.items():
	verts, faces = walkrig.load_obj(os.path.join(FOLDER, f"BB_antarmor3_{n}.obj"))
	mid, size = V(at["middle"]), V(at["size"])
	me = bpy.data.meshes.new(n)
	me.from_pydata([V([a * b for a, b in zip(v, size)]) for v in verts], [], faces)
	worn["Third" + n], MESH_IDS["Third" + n] = (me, mid, size), captain["MESH_IDS"][n]
	on = n.removeprefix("Right").removeprefix("Left").removeprefix("Lower")
	on = "Weapon" + on if n in ("RightArm", "RightForearm") else on
	dressed[THIRD].append((on, "Third" + n, Matrix.Translation(mid), size))
thirds = lambda piece: piece.startswith("Third")

# --- the team's arm bands, on each one's two highest arms: plain cylinders, so nothing to upload. Each lies in its sleeve's part, and moves with it;
# the game gives it the team's color by its name, TeamBand (BugView, Heroes.buildModel).
bands = {}  # who -> {which of his pieces: (its place, its size)}
for name, wears in dressed.items():
	big, bands[name] = name == "Ant Major", {}
	uppers = sorted((i for i, w in enumerate(wears) if OF.get(w[0]) == "Arm"), key=lambda i: -wears[i][2].translation.y)[:2]
	assert wears[uppers[0]][2].translation.x * wears[uppers[1]][2].translation.x < 0, "one on each side"
	for i in uppers:
		_, piece, cf, size = wears[i]
		me, _, full = worn[piece]
		arm = min((p for p in bodies[name] if OF.get(p["name"]) == "Arm"), key=lambda p: (p["cf"].translation - cf.translation).length)
		if big:  # a molded arm hangs down its own -Y from the joint, a stick lies along its X
			mold = molds[arm["piece"]]
			grow = V([a / b for a, b in zip(arm["size"], mold[3])])
			at, long = arm["cf"] @ V([a * b for a, b in zip(V((0, -0.58, 0)) - mold[2], grow)]), 0.4 * grow.y
			along = arm["cf"].to_3x3() @ V((0, 1, 0))
		else:
			at, long, along = arm["cf"].translation, 0.42 * arm["size"].x, arm["cf"].to_3x3() @ V((1, 0, 0))
		turn = V((1, 0, 0)).rotation_difference(along).to_matrix()  # a Roblox cylinder lies along its X
		cloth = BVHTree.FromPolygons([cf @ V([a * b / c for a, b, c in zip(v.co, size, full)]) for v in me.vertices], [f.vertices[:] for f in me.polygons])
		rim = [V((h, math.cos(a) * r, math.sin(a) * r)) for h in (-long / 2, 0, long / 2) for a in numpy.linspace(0, 2 * math.pi, 33)[:-1]
			for r in [reach(cloth, at + turn @ V((h, 0, 0)), turn @ V((0, math.cos(a), math.sin(a))))]]
		mid = V((0, *((min(q[k] for q in rim) + max(q[k] for q in rim)) / 2 for k in (1, 2))))
		wide = 2 * max((q - mid).yz.length for q in rim) + (0.12 if big else 0.07)
		bands[name][i] = Matrix.Translation(at + turn @ mid) @ turn.to_4x4(), V((long, wide, wide))
		print(name, "band", [round(v, 2) for v in bands[name][i][1]], "sleeve", [round(max(q[k] for q in rim) - min(q[k] for q in rim), 2) for k in (1, 2)])


def place(cf):
	return "".join(f"<{t}>{v:.6f}</{t}>" for t, v in zip("XYZ", cf.translation)) + "".join(f"<R{i}{j}>{cf[i][j]:.7f}</R{i}{j}>" for i in range(3) for j in range(3))


def band(cf, size):  # blue, until the game says whose it is
	return ('<Item class="Part"><Properties><string name="Name">TeamBand</string><bool name="Anchored">true</bool><bool name="CanCollide">false</bool><bool name="CanTouch">false</bool><bool name="CanQuery">false</bool><bool name="CastShadow">false</bool>'
		f'<CoordinateFrame name="CFrame">{place(cf)}</CoordinateFrame><Color3uint8 name="Color3uint8">{0xFF285ADC}</Color3uint8><token name="Material">1312</token><token name="shape">2</token>'
		f'<token name="TopSurface">0</token><token name="BottomSurface">0</token><Vector3 name="size">{"".join(f"<{t}>{v:.5f}</{t}>" for t, v in zip("XYZ", size))}</Vector3></Properties></Item>')


def xml(on, piece, cf, size, extra=""):
	picture = captain["COLORS"] if thirds(piece) else MAJOR_COLORS if majors(piece) else COLORS
	full, size = ("".join(f"<{t}>{v:.5f}</{t}>" for t, v in zip("XYZ", s)) for s in (worn[piece][2], size))
	return (f'<Item class="MeshPart"><Properties><string name="Name">{on}</string><bool name="Anchored">true</bool><bool name="CanCollide">false</bool><bool name="CanTouch">false</bool><bool name="CastShadow">false</bool>'
		f'<CoordinateFrame name="CFrame">{place(cf)}</CoordinateFrame><Color3uint8 name="Color3uint8">4294967295</Color3uint8><token name="Material">{matte.of(on, ())}</token><Content name="MeshId"><url>{MESH_IDS[piece]}</url></Content>'
		f'<Content name="TextureID"><url>{picture}</url></Content><Vector3 name="InitialSize">{full}</Vector3><Vector3 name="size">{size}</Vector3></Properties>{matte.paint(picture)}{extra}</Item>\n')


ready = lambda n: MESH_IDS[n] and (MAJOR_COLORS if majors(n) else COLORS)  # (without its picture it would be white)
for file, wearers in (("Ant Clothes", ("Ant", "Ant Banner Bearer")), ("Ant Armor 3", ("Ant Major", THIRD))):
	with open(os.path.join(ROOT, "src", "shared", "Models", "Bugs", file + ".rbxmx"), "w", encoding="utf8", newline="\n") as f:
		f.write(f'<roblox version="4">\n<Item class="Model"><Properties><string name="Name">{file}</string></Properties>\n')
		for name in wearers:
			f.write(f'<Item class="Model"><Properties><string name="Name">{"Ant" if name == THIRD else name}</string></Properties>\n' + "".join(xml(*w, band(*bands[name][i]) if i in bands[name] else "") for i, w in enumerate(dressed[name]) if ready(w[1])) + "</Item>\n")
		f.write("</Item>\n</roblox>\n")
print(sum(not ready(n) for n in MESH_IDS), "of", len(MESH_IDS), "meshes wait for their IDs, or their picture's")

# --- the views: front, three-quarter, side, back (set 3 on the Ant is the Captain's: see his sheet)
del bodies[THIRD], dressed[THIRD]
worn = {n: w for n, w in worn.items() if not thirds(n)}
scene = bpy.context.scene
for ob in list(scene.objects):
	bpy.data.objects.remove(ob)
for picture in pictures.values():
	picture.pack()


def material(color=None, picture=None):
	mat = bpy.data.materials.new("Paint")
	if color:
		mat.diffuse_color = linear(color)
	else:
		mat.use_nodes = True
		mat.node_tree.nodes.active = node = mat.node_tree.nodes.new("ShaderNodeTexImage")
		node.image = picture
	return mat


paint = {big: material(None, picture) for big, picture in pictures.items()}
for name, (me, _, _) in worn.items():
	me.materials.clear()
	me.materials.append(paint[majors(name)])
	for f in me.polygons:
		f.use_smooth = True
	me.set_sharp_from_angle(angle=math.radians(50))
AT = {"Ant": 0, "Ant Banner Bearer": 5.2, "Ant Major": 11}
shapes = script("build-ant.py", "root = {")
objects = []
for name, parts in bodies.items():
	for p in parts:
		if p["name"] == "Foot":
			continue
		turn = Matrix()
		if "piece" in p or p["kind"] == "mesh":
			me = bpy.data.meshes.new("m")
			if "piece" in p:
				verts, faces, _, full = molds[p["piece"]]
				me.from_pydata([V([a / b for a, b in zip(v, full)]) for v in verts], [], faces)
			else:
				me.from_pydata(*((p["mesh"][2], [], p["mesh"][3]) if "mesh" in p else (shapes["MESH"], [], shapes["faces"])))
			ob = bpy.data.objects.new("m", me)
			scene.collection.objects.link(ob)
		else:
			if p["kind"] == "ball":
				bpy.ops.mesh.primitive_uv_sphere_add(radius=0.5, segments=32, ring_count=16)
			elif p["kind"] == "cylinder":
				bpy.ops.mesh.primitive_cylinder_add(radius=0.5, depth=1, vertices=24)
				turn = Matrix.Rotation(math.pi / 2, 4, "Y")
			else:
				bpy.ops.mesh.primitive_cube_add(size=1)
			ob = bpy.context.object
		for f in ob.data.polygons:
			f.use_smooth = p.get("kind") == "ball" or "piece" in p
		ob.data.materials.append(material(p["color"]))
		objects.append((name, ob, p["cf"] @ Matrix.Diagonal((*p["size"], 1)) @ turn))
	for _, piece, cf, size in dressed[name]:
		ob = bpy.data.objects.new(piece, worn[piece][0])
		scene.collection.objects.link(ob)
		objects.append((name, ob, cf @ Matrix.Diagonal((*[a / b for a, b in zip(size, worn[piece][2])], 1))))
scene.render.engine = "BLENDER_WORKBENCH"
sh = scene.display.shading
sh.light, sh.color_type, sh.show_cavity, sh.cavity_type, sh.show_backface_culling = "STUDIO", "TEXTURE", True, "WORLD", True
scene.display.render_aa = "8"
scene.world = scene.world or bpy.data.worlds.new("World")
scene.world.color = (0.72, 0.7, 0.66)
scene.view_settings.view_transform, scene.view_settings.exposure = "Standard", 0.7
cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
cam.data.type, cam.data.ortho_scale, cam.data.clip_end = "ORTHO", 17.5, 200
scene.collection.objects.link(cam)
scene.camera = cam
cam.matrix_world = Matrix.Translation(TO_BLENDER @ V((5.2, 3.3, 0))) @ Matrix.Rotation(math.pi, 4, "Z") @ Matrix.Translation((0, -50, 0)) @ Matrix.Rotation(math.pi / 2, 4, "X")
scene.render.resolution_x, scene.render.resolution_y = 1500, 620
scene.render.filepath = os.path.join(bpy.app.tempdir, "view.png")
rows = []
for yaw in (0, -math.pi / 5, -math.pi / 2, math.pi):
	for name, ob, cf in objects:
		ob.matrix_world = TO_BLENDER @ Matrix.Translation((AT[name], 0, 0)) @ Matrix.Rotation(yaw, 4, "Y") @ cf
	bpy.ops.render.render(write_still=True)
	img = bpy.data.images.load(scene.render.filepath)
	rows.append(numpy.array(img.pixels[:], dtype=numpy.float32).reshape(620, 1500, 4))
	bpy.data.images.remove(img)
px = numpy.concatenate([numpy.concatenate(rows[2:], 1), numpy.concatenate(rows[:2], 1)], 0)
img = bpy.data.images.new("sheet", px.shape[1], px.shape[0])
img.pixels = px.ravel()
img.filepath_raw, img.file_format = os.path.join(OUT, "sheet.png"), "PNG"
img.save()
