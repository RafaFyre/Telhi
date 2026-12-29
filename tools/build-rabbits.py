# Rafa's three rabbits, rigged (tools/rig-mouse-warrior.py, their Armed versions), as the game takes a model: what tools/build-axe-mouse.py does for the Axe Mouse, with its eyelids, gait rows, export and films.
# Each limb is a part in its first color, with its other colors hung on it. Their arms hang at their sides; Gear.luau's holds put them back as sculpted, but for the Berserker's, which stay down.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --python-exit-code 1 -P tools/build-rabbits.py -- berserker|swordsman|mauler build     (or, once Walk.luau and Gear.luau have what build prints, -- <name> <folder for stills> stand|walk|run|swing|blink|faces)
#   build -> assets/models/rabbit-<name>/game/, the upload package big-bugs-upload/rabbit-<name>/, and src/shared/Models/Bugs/Rabbit <Name>.rbxmx and Rabbit <Name> Gear.rbxmx
#   mauler-straight, mauler-mirrored and mauler-tall are the Mauler with his ears another way (Rafa, 2026-12-28), into rabbit-mauler/ears-<which>/. His ears and bare head are the same five new meshes for all three, in big-bugs-upload/rabbit-mauler-ears/
#   mauler-gunner is the Rabbit Gunner (Rafa, 2026-12-28), into assets/models/rabbit-gunner/: the standard rabbit in a medieval gunner's kit, with a Lever Gun
#   mauler-hare is the Hare (Rafa, 2026-12-28), into assets/models/hare/: the mace rabbit twice as tall, more of him trunk, his ears longer and thicker, in quilted armor
# shortcut: a piece with no MeshId is a plain egg in the game. Upload it, put its ID in big-bugs-upload/ids.txt (a line each: BB_rabbitmauler_Body = rbxassetid://123) and build again.
import collections, importlib, math, os, shutil, sys
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bmesh, bpy, bugparts, numpy as np, rabbit_paint, walkrig
from obj_names import named
from mathutils import Matrix, Vector as V
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree

mouse = importlib.import_module("build-axe-mouse")
WHO, _, ALT = sys.argv[sys.argv.index("--") + 1].partition("-")
HARE, GUN = ALT == "hare", ALT == "gunner"
STRAIGHT = ALT in ("straight", "bare", "refit", "hare", "gunner")  # bare: the straight one without his clothes, on a body of his own; refit: that body, his gear fitted to it
OWN = ALT in ("bare", "refit", "hare", "gunner")
KEY = ALT if HARE or GUN else WHO  # what his painted meshes go by
FINE = ALT in ("refit", "hare", "gunner") or WHO != "mauler"  # the three the game gets: their holes closed, then painted (Rafa, 2026-12-28)
MESH_IDS = {
	"berserker": {
		"Body": "", "Hem": "", "Hips": "", "Scarf": "", "Head": "", "Dark": "", "Lash": "", "EarInner": "", "Muzzle": "", "Nose": "", "Teeth": "",
		"RightBrow": "", "LeftBrow": "", "RightEye": "", "RightPupil": "", "LeftEye": "", "LeftPupil": "", "UpperLid": "", "LowerLid": "", "RightThigh": "", "RightShin": "", "RightFoot": "",
		"LeftThigh": "", "LeftShin": "", "LeftFoot": "", "RightUpperArm": "", "RightForearm": "", "RightHand": "", "RightCuff": "", "RightBand": "", "RightAxe": "", "RightHaft": "",
		"LeftUpperArm": "", "LeftForearm": "", "LeftHand": "", "LeftCuff": "", "LeftBand": "", "LeftAxe": "", "LeftHaft": "",
	},
	"swordsman": {
		"Body": "", "Belt": "", "Buckle": "", "Hips": "", "Mantle": "", "Scales": "", "Scarf": "", "Skirt": "", "Strap": "", "Head": "",
		"EarInner": "", "Muzzle": "", "Nose": "", "Teeth": "", "RightBrow": "", "LeftBrow": "", "RightEye": "", "RightPupil": "", "LeftEye": "", "LeftPupil": "", "UpperLid": "", "LowerLid": "", "Tail": "", "RightThigh": "",
		"RightShin": "", "RightFoot": "", "LeftThigh": "", "LeftShin": "", "LeftFoot": "", "RightUpperArm": "", "RightForearm": "", "RightHand": "", "RightTrim": "", "RightCuff": "",
		"Blade": "", "Hilt": "", "LeftUpperArm": "", "LeftForearm": "", "LeftHand": "", "LeftTrim": "", "Shield": "", "Rim": "",
	},
	"mauler": {
		"Body": "", "Belt": "", "Collar": "", "Hips": "", "Loincloth": "", "Patch": "", "Skirt": "", "Head": "", "Dark": "", "BrowSkin": "", "EarInner": "",
		"Muzzle": "", "Nose": "", "Teeth": "", "RightBrow": "", "LeftBrow": "", "RightEye": "", "RightPupil": "", "LeftEye": "", "LeftPupil": "", "UpperLid": "", "LowerLid": "", "Cloak": "",
		"RightThigh": "", "RightShin": "", "RightFoot": "", "LeftThigh": "", "LeftShin": "", "LeftFoot": "", "RightUpperArm": "", "RightForearm": "", "RightHand": "", "RightPauldron": "",
		"Mace": "", "Haft": "", "LeftUpperArm": "", "LeftForearm": "", "LeftHand": "", "LeftFringe": "", "LeftPauldron": "",
	},
}
EARS = ("BareHead", "RightEar", "LeftEar", "RightEarInner", "LeftEarInner")  # the pieces only the Mauler's alts have
# what each hand holds: Gear.luau's weapon, its group in the gear model, and the rig's parts it's made of, the one that says which way it points first
HELD = {
	"berserker": {"Right": ("Rabbit Axe", "Axe", ("RightAxe", "RightHaft")), "Left": ("Rabbit Left Axe", "LeftAxe", ("LeftAxe", "LeftHaft"))},
	"swordsman": {"Right": ("Rabbit Sword", "Sword", ("Blade", "Hilt")), "Left": ("Rabbit Shield", "Shield", ("Shield", "Rim", "Boss"))},
	"mauler": {"Right": ("Rabbit Mace", "Mace", ("Mace", "Haft")), "Left": ("Rabbit Grip", None, ())},  # his left hand only rests on the mace's handle
}[WHO]
if HARE or GUN:
	HELD["Right"] = "Rabbit Mace", None, ()  # the mace's hold, for his own (HARE_WEAPON)
TALL = 3.3  # studs to the top of his head, less his ears, as the Mouse Guard
SIDES = mouse.SIDES
NAMED = {"Brow": "Dark"}
# The Mauler's muzzle, nose and teeth, on these two in place of their own mouths (Rafa, 2026-12-28): the same meshes, so ids.txt gives them his IDs.
# How big (across, up, deep), how far it's tipped back (degrees), and where from their own nose (up, out; studs)
MUZZLE = {
	"swordsman": ((1.25, 1.25, 1.6), 0, (0, 0.05)),
	"berserker": ((1.25, 1.25, 2.2), 13, (-0.108, 0.11)),  # lowered by 0.3 of its height, then raised by 0.15 (Rafa, 2026-12-28)
}
TRIM = {"Mantle": 280, "Skirt": 220, "Shield": 150, "Rim": 200, "Strap": 100}  # triangles
FACE = ("Muzzle", "Nose", "Teeth", "Mouth", "Tongue")


def new_brow(s, side):  # for the Swordsman, sculpted without: a tapered arch laid on his skin over the eye
	verts, faces, mid, _ = bugparts.molds["Head"]
	skin = BVHTree.FromPolygons([v + mid for v in verts], faces)
	center = mouse.middle(sum(bugparts.molds[e + "Eye"][2].y for e, _ in SIDES) / 2)
	pupil, size = bugparts.molds[s + "Pupil"][2], bugparts.molds[s + "Eye"][3].x
	around, spots = 5, []
	for t in (-1, -0.6, -0.2, 0.2, 0.6, 1):  # inner end to outer, as seen from the middle of the head
		way = Matrix.Rotation(-side * t * 0.32, 3, "Y") @ (pupil - center).normalized()
		way = Matrix.Rotation(0.5 + 0.07 * (1 - t * t), 3, V((0, 1, 0)).cross(-way)) @ way
		hit, out = skin.ray_cast(center + way * 5, -way)[:2]
		assert hit, "his brow misses his head"
		spots.append((hit, out, size * (0.065 - 0.02 * t)))
	ring = []
	for i, (hit, out, r) in enumerate(spots):
		along = (spots[min(i + 1, 5)][0] - spots[max(i - 1, 0)][0]).normalized()
		up = along.cross(out).normalized()
		r *= 0.55 if i in (0, 5) else 1
		ring += [hit + (up * math.cos(a) + out * math.sin(a) * 0.7) * r for a in (math.tau * k / around for k in range(around))]
	sides = [[i * around + k, i * around + (k + 1) % around, (i + 1) * around + (k + 1) % around, (i + 1) * around + k] for i in range(5) for k in range(around)]
	bm = bmesh.new()
	vs = [bm.verts.new(v) for v in ring]
	for f in [*sides, [*range(around)], [*range(5 * around, 6 * around)]]:
		bm.faces.new([vs[i] for i in f])
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
	bm.verts.index_update()
	bugparts.keep(s + "Brow", ring, [[v.index for v in f.verts] for f in bm.faces])
	bm.free()


def facing(eyes):  # level with the eyes
	right, left = sorted(eyes, key=lambda e: -e.x)
	x = (right - left).normalized()
	z = x.cross(V((0, 1, 0))).normalized()
	return Matrix((x, z.cross(x), z)).transposed().to_4x4()


def solid(name):  # a mold as a bmesh, where it stands
	verts, faces, mid, _ = bugparts.molds[name]
	me = bpy.data.meshes.new(name)
	me.from_pydata([v + mid for v in verts], [], faces)
	bm = bmesh.new()
	bm.from_mesh(me)
	return bm


def muzzle(put, colors, nose):  # nose: the middle of the one they were sculpted with
	size, tip, (up, out) = MUZZLE[WHO]
	walkrig.mesh_files = lambda: collections.defaultdict(str)
	his = os.path.join(walkrig.MODELS, "rabbit-mauler", "game")
	parts = walkrig.Rig(os.path.join(his, "Rabbit Mauler.rbxmx"), None, his).parts

	mine = facing([bugparts.molds[s + "Eye"][2] for s, _ in SIDES])
	turn = mine @ Matrix.Rotation(math.radians(tip), 4, "X") @ facing([p["cf"].translation for p in parts if p["name"] == "Eye"]).inverted()
	at = {p["name"]: p for p in parts if p["name"] in FACE}
	nose = nose + mine.to_3x3() @ V((0, up, -out))
	for n, p in at.items():
		bugparts.molds[n] = (*bugparts.load(f"rabbit-mauler/game/meshes/{n}.obj", (0, 0, 0)), V(), p["size"])
		colors[n] = p["color"]
		off = p["cf"].translation - at["Nose"]["cf"].translation
		spot = nose + turn.to_3x3() @ V([a * b for a, b in zip(off, size)])
		put(n, n, Matrix.Translation(spot) @ turn, size)
		if n == "Muzzle" and WHO == "swordsman":
			plain((Matrix.Translation(spot) @ turn).inverted(), V([a * b / 2 for a, b in zip(p["size"], size)]))


def plain(to, half):  # the swordsman's own snout came through the muzzle: what's behind it (an oval, seen from ahead) made one flat patch
	bm = solid("Head")
	at = [(v, to @ v.co) for v in bm.verts]
	behind = {v for v, p in at if (p.x / half.x) ** 2 + (p.y / half.y) ** 2 < 0.45 and p.z < half.z * 3}
	cut = {f for v in behind for f in v.link_faces}
	rim = [(b, a) for f in bm.faces if f not in cut for a, b in ((l.vert, l.link_loop_next.vert) for l in f.loops) if any(g in cut for e in a.link_edges if e.other_vert(a) is b for g in e.link_faces)]
	center = bm.verts.new(sum((a.co for a, _ in rim), V()) / len(rim))
	bmesh.ops.delete(bm, geom=list(cut), context="FACES_ONLY")
	for a, b in rim:
		bm.faces.new((a, b, center))
	bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
	bm.verts.index_update()
	trim("Head", bm, 210)


def trim(name, bm, less):  # kept, with this many triangles fewer: room for what's new, under the Bumblebee's
	me = bpy.data.meshes.new(name)
	bm.to_mesh(me)
	bm.free()
	ob = bpy.data.objects.new("Trimmed", me)
	bpy.context.scene.collection.objects.link(ob)
	ob.modifiers.new("Fewer", "DECIMATE").ratio = 1 - less / len(me.polygons)
	me = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
	bugparts.keep(name, [v.co.copy() for v in me.vertices], [list(p.vertices) for p in me.polygons])
	bpy.data.objects.remove(ob)


def ears(piece, put, head, colors, joint, bald):  # the Mauler's as pieces of their own, on a head closed where they stood
	piece("BareHead", bald)

	def near(name):  # how far a point is from a mold's
		verts, _, mid, _ = bugparts.molds[name]
		tree = KDTree(len(verts))
		for i, v in enumerate(verts):
			tree.insert(v + mid, i)
		tree.balance()
		return lambda p: tree.find(p)[2]
	skin = near("BareHead")
	center, up = bugparts.molds["BareHead"][2], facing([bugparts.molds[s + "Eye"][2] for s, _ in SIDES]).col[1]
	lean = lambda v: math.atan2(v.x, v.y)  # to his right
	upright, was, roots = lean(up), {}, []
	for s, _ in SIDES:
		base = joint[s + "Ear"]
		piece("Whole", [s + "Ear"])
		verts, _, mid, _ = bugparts.molds.pop("Whole")
		along = (max(verts, key=lambda v: (v + mid - base).length) + mid - base).normalized()
		turn = V((0, 1, 0)).rotation_difference(along).to_matrix().to_4x4()
		frame = Matrix.Translation(base) @ turn
		was[s] = base, lean(base - center), lean(along), turn
		piece(s + "Ear", [s + "Ear"], frame)
		piece(s + "EarInner", [s + "EarInner"], frame)
		bm = solid(s + "Ear")
		pink = near(s + "EarInner")
		root = [e for e in bm.edges if e.is_boundary and all(skin(frame @ v.co) < pink(v.co) for v in e.verts)]  # where it met his head
		roots += [frame @ v.co for e in root for v in e.verts]
		down = {v: bm.verts.new((v.co.x * 0.8, v.co.y - 0.22, v.co.z * 0.8)) for v in {v for e in root for v in e.verts}}  # goes on down into his head, however it leans
		for a, b in [(l.vert, l.link_loop_next.vert) for e in root for l in e.link_loops]:
			bm.faces.new((b, a, down[a]))
			bm.faces.new((b, down[a], down[b]))
		bm.verts.index_update()
		bugparts.keep(s + "Ear", [v.co.copy() for v in bm.verts], [[v.index for v in f.verts] for f in bm.faces])
		bm.free()
	bm = solid("BareHead")
	open_ = {e for e in bm.edges if e.is_boundary}
	bmesh.ops.delete(bm, geom=[v for v in bm.verts if min((v.co - p).length for p in roots) < 0.15], context="VERTS")
	rim = {l.link_loop_next.vert: l.vert for f in bm.faces for l in f.loops if l.edge.is_boundary and l.edge not in open_}
	assert rim and set(rim) == set(rim.values()), "whole rings where his ears were"
	while rim:  # a dome over each
		ring = [next(iter(rim))]
		while (n := rim.pop(ring[-1])) != ring[0]:
			ring.append(n)
		foot, far = sum((v.co for v in ring), V()) / len(ring), sum((v.co - center).length for v in ring) / len(ring)
		dome = lambda p, out: bm.verts.new(center + (p - center).normalized() * out)
		half, top = [dome((v.co + foot) / 2, ((v.co - center).length + far) / 2) for v in ring], dome(foot, far)
		for i in range(len(ring)):
			k = i - 1
			for f in ((ring[k], ring[i], half[i]), (ring[k], half[i], half[k]), (half[k], half[i], top)):
				bm.faces.new(f)
		out = {v: (v.co - center).length for v in (*ring, *half)}
		for _ in range(4):  # its ragged edge eased, each point as far out as it was
			bmesh.ops.smooth_vert(bm, verts=list(out), factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
		for v, o in out.items():
			v.co = center + (v.co - center).normalized() * o
	if FINE:
		mouth = next(p for p in head["kids"] if p["name"] == "Muzzle")["cf"].translation
		tidy(bm, lambda q: (q - mouth).length < 0.35, 5)
	bm.verts.index_update()
	bugparts.keep("BareHead", [v.co.copy() for v in bm.verts], [[v.index for v in f.verts] for f in bm.faces])
	bm.free()
	head["piece"], head["cf"], head["size"] = "BareHead", Matrix.Translation(bugparts.molds["BareHead"][2]), bugparts.molds["BareHead"][3]
	del bugparts.molds["Head"]
	middle = [(was["Right"][i] + was["Left"][i]) / 2 for i in (1, 2)]
	for s, side in SIDES:
		base, stood, leant, turn = was[s]
		other = was["Left" if s == "Right" else "Right"]
		to = {
			"straight": (upright + stood - middle[0], upright + leant - middle[1]),
			"mirrored": (2 * upright - other[1], 2 * upright - other[2]),
			"tall": (stood + side * math.radians(7), leant + side * math.radians(4)),
		}["straight" if STRAIGHT else ALT]
		if HARE:  # room between them for how thick they are
			to = [a + side * math.radians(HARE_SPREAD) for a in to]
		out = math.hypot(base.x - center.x, base.y - center.y)
		at = V((center.x + out * math.sin(to[0]), center.y + out * math.cos(to[0]), base.z))
		frame = Matrix.Translation(at) @ Matrix.Rotation(leant - to[1], 4, "Z") @ turn
		for n in ("Ear", "EarInner"):
			put(n, s + n, head, frame, size=HARE_EAR if HARE else (1, 1.22 if ALT == "tall" else 1, 1))
	print("ears, degrees to his right: his face", round(math.degrees(upright)), {s: [round(math.degrees(a)) for a in w[1:3]] for s, w in was.items()})


def shut(hinge, off):  # off: the points of her nose, and of each brow, for the holes they leave. The berserker's head and jaw as one again: the skin between welded, and what's behind it (the same skin, nearer the hinge) left out
	bm = solid("Head")
	bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
	tree = KDTree(len(bm.verts))
	for i, v in enumerate(bm.verts):
		tree.insert(v.co, i)
	tree.balance()
	inner = [v for v in bm.verts if any(tree.find(hinge + (v.co - hinge) / k)[2] < 2e-3 for k in (0.78, 0.86))]
	assert inner, "no jaw to shut"
	seam = {e.other_vert(v) for v in inner for e in v.link_edges} - set(inner)
	bmesh.ops.delete(bm, geom=inner, context="VERTS")
	assert not any(e.is_boundary for v in seam for e in v.link_edges), "her face has a hole"
	for points in off:
		round_ = {v for v in bm.verts if v.is_boundary and min((v.co - p).length for p in points) < 0.06}
		assert round_, "it left no hole"
		ring = {e.other_vert(v) for v in round_ for e in v.link_edges} - round_
		bmesh.ops.delete(bm, geom=list(round_), context="VERTS")  # the groove it sat in shows
		made = bmesh.ops.holes_fill(bm, edges=[e for e in bm.edges if e.is_boundary and ring.issuperset(e.verts)], sides=0)["faces"]
		assert made, "it left no ring"
		far = sum((v.co - hinge).length for v in ring) / len(ring)
		for v in bmesh.ops.poke(bm, faces=made)["verts"]:  # as round as the skin about it
			v.co = hinge + (v.co - hinge).normalized() * far
	bm.verts.index_update()
	bugparts.keep("Head", [v.co.copy() for v in bm.verts], [[v.index for v in f.verts] for f in bm.faces])
	bm.free()


def fit(obs, rest, was, x, old, become, spots):  # what he wears, moved from the body it was sculpted on to his new one
	new = BVHTree.FromPolygons([v.co for v in obs["Chest"].data.vertices], [list(p.vertices) for p in obs["Chest"].data.polygons])
	turns, heights = 48, np.arange(32, 61, 2)

	def girth(tree, axis):  # how far out the body is, all round at each height; the old one was ragged, so evened out
		table = np.array([[(tree.ray_cast(V((*axis, z)) + V((math.sin(a), math.cos(a), 0)) * 60, V((-math.sin(a), -math.cos(a), 0)))[3] or 60) for a in np.arange(turns) * math.tau / turns] for z in heights])
		table = 60 - table
		wide = np.pad(np.pad(table, ((0, 0), (2, 2)), "wrap"), ((1, 1), (0, 0)), "edge")
		return np.median([wide[i:i + len(heights), j:j + turns] for i in range(3) for j in range(5)], 0)

	def out(table, a, z):
		a, z = a / math.tau * turns, (min(max(z, 32), 60) - 32) / 2
		i, j = int(a) % turns, min(int(z), len(heights) - 2)
		f, g = a - int(a), z - j
		return (table[j, i] * (1 - f) + table[j, (i + 1) % turns] * f) * (1 - g) + (table[j + 1, i] * (1 - f) + table[j + 1, (i + 1) % turns] * f) * g
	before, after = (11.5, 3), (x, 4)
	tables = girth(old, before), girth(new, after)
	for n in ("Loincloth", "Patch", "Ruff", "Skirt"):
		round_ = [(math.atan2(v[0] - before[0], v[1] - before[1]) % math.tau, math.hypot(v[0] - before[0], v[1] - before[1]), v[2]) for v in spots(n)]
		off = np.array([far - out(tables[0], a, z) for a, far, z in round_])
		off -= max(0, np.percentile(off, 10))  # snug
		if n == "Skirt":  # it stood off his hips: drawn in under his belt, flaring lower down (Rafa, 2026-12-28)
			lift, near = 33 - max(z for a, _, z in round_ if a > math.pi), min(by for (a, _, _), by in zip(round_, off) if a > math.pi)
			for i, (a, far, z) in enumerate(round_):
				outside = (obs[n].matrix_world.to_3x3() @ obs[n].data.vertices[i].normal).dot(V((math.sin(a), math.cos(a), 0))) > 0
				round_[i] = a, far, z + lift
				off[i] = 0.9 + max(0, 30 - z - lift) * 0.2 + (off[i] - near) * (0.25 if z + lift < 28 else 0.1) + (0.6 if outside else 0)
		verts = []
		for (a, _, z), by in zip(round_, off):
			far = out(tables[1], a, z) + max(0.9, by) + (1 if n == "Loincloth" else 0)  # over his belt
			verts.append(V((after[0] + far * math.sin(a), after[1] + far * math.cos(a), z)))
		faces = [list(p.vertices) for p in obs[n].data.polygons]
		if n == "Skirt":  # its left half never reached his belt in front, so it's the right one mirrored
			right = [f for f in faces if round_[f[0]][0] > math.pi]
			faces = right + [[v + len(verts) for v in reversed(f)] for f in right]
			verts += [V((2 * x - v.x, v.y, v.z)) for v in verts]
			used = sorted({v for f in faces for v in f})
			verts, faces = [verts[v] for v in used], [[used.index(v) for v in f] for f in faces]
		become(n, verts, faces)
	ring = [(a, *at) for a in np.arange(turns) * math.tau / turns for at in ((0, 28.5), (2.4, 28.5), (2.8, 31.2), (2.4, 34), (0, 34))]  # his belt, all the way round: the sculpted one stopped short of his left hip
	verts = [V((after[0] + (out(tables[1], a, z) + by) * math.sin(a), after[1] + (out(tables[1], a, z) + by) * math.cos(a), z)) for a, by, z in ring]
	become("Belt", verts, [[i * 5 + j, i * 5 + (j + 1) % 5, (i + 1) % turns * 5 + (j + 1) % 5, (i + 1) % turns * 5 + j] for i in range(turns) for j in range(5)])
	for s, side in SIDES:  # his shoulders' go where his shoulders went
		shoulder, elbow = V((x - side * 18, 5, 55)), V((x - side * 24, 5, 38))
		turn = (was[s + "Forearm"] - was[s + "UpperArm"]).rotation_difference(elbow - shoulder).to_matrix()
		for n in (s + "Pauldron", s + "Fringe"):
			if n in obs:
				verts = [shoulder + turn @ (V(v) - was[s + "UpperArm"]) * (0.8 if s == "Left" else 0.92) for v in spots(n)]
				for v in verts:  # none of it inside his arm
					near = shoulder.lerp(elbow, min(1, max(0, (v - shoulder).dot(elbow - shoulder) / (elbow - shoulder).length_squared)))
					if (v - near).length < 10:
						v[:] = near + (v - near).normalized() * 10
					v.y = min(v.y, 16.5 + (v.y - 16.5) * 0.15)  # nor through his cape
				become(n, verts, [list(p.vertices) for p in obs[n].data.polygons])


def drape(obs, rest, x, become, shaped):  # a new hood, down, and cape (Rafa, 2026-12-28): the sculpted ones were cut to his old hunched back, and hung off this one
	egg, limb, blend = bugparts.egg, bugparts.limb, bugparts.blend

	def hood(p):  # a roll of cloth all round his neck, low under his chin, with the bag of it hanging behind
		a = np.arctan2((p[0] - x) / 17, (p[1] - 5) / 15)  # 0 behind him
		behind = (1 + np.cos(a)) / 2
		wide, thick = 1 + 0.04 * np.cos(2 * a), 3.4 + 2.2 * behind + 0.45 * np.sin(5 * a + 1) + 0.3 * np.sin(9 * a)
		roll = np.sqrt((p[0] - x - 17 * wide * np.sin(a)) ** 2 + (p[1] - 5 - 15 * wide * np.cos(a)) ** 2 + (p[2] - 56 - 9 * behind ** 0.7) ** 2) - thick
		bag = blend(egg(p, V((x, 23, 59)), V((18, 7, 11))), limb(p, V((x, 25, 57)), V((x, 28.5, 43)), 9, 2.5), 8)
		bag = np.maximum(bag, -egg(p, V((x, 24, 71)), V((13, 5, 12))))  # open at the top
		return blend(roll, bag, 3)
	shaped("Collar", V((x - 30, -20, 34)), V((x + 30, 40, 80)), hood, 1900)
	# his gold emblem is pinned on the front of it (Rafa, 2026-12-28)
	roll = BVHTree.FromPolygons([v.co for v in obs["Collar"].data.vertices], [list(p.vertices) for p in obs["Collar"].data.polygons])
	verts = [Matrix.Rotation(math.radians(20), 3, "X") @ v.co for v in obs["Patch"].data.vertices]  # its foot tipped in to his chest
	up = 61 - max(v.z for v in verts)
	verts = [v + V((0, 0, up)) for v in verts]
	fronts = [(v.y, roll.ray_cast(V((v.x, -60, v.z)), V((0, 1, 0)))[0]) for v in verts]
	behind = max(y - at.y for y, at in fronts if at)  # how far its back is inside the roll
	become("Patch", [v - V((0, behind - 0.5, 0)) for v in verts], [list(p.vertices) for p in obs["Patch"].data.polygons])

	points = [9, 3, 8, 0, 7, 4, 0, 8, 3]  # where each of its rags ends, from his right
	cols, rows = 4 * len(points), 10

	def cloth(i, j, inner):
		u, v = 2 * i / cols - 1, j / rows
		rag, k = points[min(i // 4, len(points) - 1)], i % 4
		hem = 14 + 2 * math.sin(i) if k == 0 else rag + (0 if k == 2 else 4)
		sway = math.cos(u * 13 + 0.6) + 0.4 * math.cos(u * 23 + 2)  # its folds, deeper the lower
		return V((x + u * (15 + 19 * v ** 0.6) + (1.5 * v * math.sin(i * 2.4) if i % 4 == 2 else 0), 20.5 + 13 * v ** 1.2 - (3.5 + 9 * v ** 1.5) * abs(u) ** 2.5 + (0.2 + 1.5 * v) * sway - (1.3 if inner else 0), 64 + (12 - 64) * v + (hem - 12) * v ** 4))
	at = lambda i, j, inner: (i * (rows + 1) + j) * 2 + inner
	verts = [cloth(i, j, inner) for i in range(cols + 1) for j in range(rows + 1) for inner in (0, 1)]
	faces = [[at(i, j, s), at(i + 1, j, s), at(i + 1, j + 1, s), at(i, j + 1, s)][::1 - 2 * s] for i in range(cols) for j in range(rows) for s in (0, 1)]
	rim = [(i, 0) for i in range(cols)] + [(cols, j) for j in range(rows)] + [(i, rows) for i in range(cols, 0, -1)] + [(0, j) for j in range(rows, 0, -1)]
	faces += [[at(*b, 0), at(*a, 0), at(*a, 1), at(*b, 1)] for a, b in zip(rim, rim[1:] + rim[:1])]
	bugparts.cut("Cloak", verts, faces, 9999)
	verts, faces, mid, _ = bugparts.molds.pop("Cloak")
	become("Cloak", [v + mid for v in verts], faces)
	rest["Cloak"] = V((x, 18, 56))


LONGER = 0.3 * 24  # his legs, hip to sole, 0.3 longer than first built bare (Rafa, 2026-12-28): made downwards, then all of him is lifted


def undress(obs, rest, x):  # the Mauler had no body under his clothes, and his joints were as crooked as his pose. So here's one of plain fur, in the sculpt's own measures, the same on both sides of x, with joints to match; he's built as he stands, arms down
	fur, was, dressed = obs["Head"].data.materials[0], dict(rest), ALT in ("refit", "gunner")
	spots = lambda n: np.array([obs[n].matrix_world @ v.co for v in obs[n].data.vertices])
	old_chest = BVHTree.FromPolygons([V(v) for v in spots("Chest")], [list(p.vertices) for p in obs["Chest"].data.polygons])
	for n in [n for n in obs if "Finger" in n]:
		del obs[n]
	for n in [] if ALT == "refit" else ["Belt", "Cloak", "Collar", *([] if dressed else ["Hips"]), "LeftFringe", "LeftPauldron", "RightPauldron", "Loincloth", "Patch", "Ruff", "Skirt"]:
		del obs[n]
	egg, limb, blend = bugparts.egg, bugparts.limb, bugparts.blend

	def become(n, verts, faces):
		me = bpy.data.meshes.new(n)
		me.from_pydata(verts, [], faces)
		me.materials.append(obs[n].data.materials[0] if dressed and n != "Head" else fur)  # his shirt, trousers, bracers and boots are his body, dyed
		obs[n].data, obs[n].matrix_world = me, Matrix()

	def shaped(n, low, high, f, tris, step=0.8):
		tris = round(tris * 0.6) if dressed else tris  # his gear needs them more
		bugparts.mold(n, low, high, step, lambda p, _: f(p), tris, 3)
		verts, faces, mid, _ = bugparts.molds.pop(n)
		become(n, [v + mid for v in verts], faces)

	body = lambda p: blend(egg(p, V((x, 4, 36)), V((22, 17, 19))), egg(p, V((x, 5, 54)), V((19, 13.5, 14))), 9)
	if HARE:  # a barrel, as deep in the chest as in the belly
		body = lambda p: blend(egg(p, V((x, 4, 37)), V((23, 18, 20))), egg(p, V((x, 5, 54)), V((22, 16.5, 16))), 9)
	room_ = V((x - 30, -20, 10)), V((x + 30, 28, 74))
	shaped("Chest", *room_, body, 420 if HARE else 900)  # (nearly all of it under the Hare's vest)
	if dressed:
		shaped("Hips", *room_, lambda p: np.maximum(body(p) - 0.7, p[2] - 31), 420)
	if ALT == "refit":
		fit(obs, rest, was, x, old_chest, become, spots)
		drape(obs, rest, x, become, shaped)
	# his head's underside was creased and hung to his left, under the collar: drawn to the oval the rest of it makes, but for the face
	eyes = [spots(s + "Eye").mean(0) for s, _ in SIDES]
	tip = math.atan2(eyes[1][2] - eyes[0][2], eyes[1][0] - eyes[0][0])
	level = np.array(Matrix.Rotation(tip, 3, "Y"))
	verts, lips = spots("Head") @ level.T, spots("Muzzle") @ level.T
	ends = verts.min(0), verts.max(0)
	center, radii = (ends[0] + ends[1]) / 2, (ends[1] - ends[0]) / 2
	keep_ = np.vstack([lips, *(spots(s + "Eye") @ level.T for s, _ in SIDES)])
	face = np.clip((np.linalg.norm(verts[:, None] - keep_[None], axis=2).min(1) - 2) / 5, 0, 1)
	low = (np.clip((center[2] - 2 - verts[:, 2]) / 8, 0, 1) * face)[:, None]
	edges = np.array([list(e.vertices) for e in obs["Head"].data.edges])
	for _ in range(30):  # its creases ironed out, then back to the oval
		total, count = np.zeros_like(verts), np.zeros((len(verts), 1))
		for i, j in (edges.T, edges.T[::-1]):
			np.add.at(total, i, verts[j])
			np.add.at(count, i, 1)
		verts = verts + (total / np.maximum(count, 1) - verts) * low * 0.5 * (count > 0)
		off = verts - center
		verts = verts + (center + off / np.linalg.norm(off / radii, axis=1)[:, None] - verts) * low
	verts = verts @ level
	become("Head", [V(v) for v in verts], [list(p.vertices) for p in obs["Head"].data.polygons])
	for s, side in SIDES:
		at = lambda u, y, z: V((x - side * u, y, z))  # u: outwards; his right is -X
		shoulder, elbow, wrist, hip, knee, ankle = at(18, 5, 55), at(24, 5, 38), at(27, 4, 24.5), at(10.5, 5, 24), at(11.5, 4, 15 - LONGER / 2), at(12.5, 5, 7 - LONGER)
		old = V([(min(c) + max(c)) / 2 for c in zip(*(obs[s + "Hand"].matrix_world @ v.co for v in obs[s + "Hand"].data.vertices))])
		for n, v in (("UpperArm", shoulder), ("Forearm", elbow), ("Hand", wrist), ("Thigh", hip), ("Shin", knee), ("Foot", ankle)):
			rest[s + n] = v
		room = lambda a, b, r: (V(map(min, a, b)) - V((r, r, r)), V(map(max, a, b)) + V((r, r, r)))
		shaped(s + "UpperArm", *room(shoulder, elbow, 10), lambda p: limb(p, shoulder, elbow, 7.5, 6), 260)
		shaped(s + "Forearm", *room(elbow, wrist, 9), lambda p: limb(p, elbow, wrist, 5.6, 6.9) if dressed else limb(p, elbow, wrist, 6, 5.5), 240)
		shaped(s + "Thigh", *room(hip, knee, 13), lambda p: limb(p, hip, knee, 10, 8.5), 260)
		shaped(s + "Shin", *room(knee, ankle, 11), lambda p: np.minimum(limb(p, knee, ankle, 8.7, 7), egg(p, knee.lerp(ankle, 0.15), V((10.4, 10.4, 2.6)))) if dressed else limb(p, knee, ankle, 8.5, 6.9), 400 if dressed else 240)  # a boot has a cuff
		palm = at(27.8, 3.5, 19)

		# turned so that, once Gear.equip has raised his arm, it's square about the mace's handle, its thumb toward the head
		sculpt = lambda v, k=1: V((-v.x * k, v.z, v.y))
		fore, along = sculpt(HOLDS["Rabbit Mace" if s == "Right" else "Rabbit Grip"]["fore"], side).normalized(), -sculpt(HOLDS["Rabbit Mace"]["aim"]).normalized()
		if GUN and s == "Right":  # its grip runs up and down
			along = -sculpt(V((0, 1, -0.29)))
		along = (along - fore * along.dot(fore)).normalized() if GUN else along
		back = (along * fore.dot(along) - fore).normalized()  # to his wrist
		held = Matrix((back.cross(along) * -1, along, back)).transposed()
		if GUN and s == "Left":  # its fore-end lies in it: across it to the far side, along the barrel, and up
			barrel, up = sculpt(HOLDS["Rabbit Mace"]["aim"]).normalized(), V((0, 0, 1))
			far = -up.cross(barrel).normalized()
			held = Matrix((far, barrel, barrel.cross(far) * -1)).transposed()
		into = held.transposed() @ (palm - elbow).rotation_difference(fore).to_matrix()

		def fist(p):  # three fingers curled under from its outside, one behind the other, and the thumb across its front
			p = [sum(into[i][j] * (p[j] - palm[j]) for j in range(3)) + palm[i] for i in range(3)]
			f = blend(egg(p, palm, V((5.6, 7.2, 6.8))), limb(p, palm + V((0, 0, wrist.z - palm.z)), palm, 5, 5), 3)
			for y in (-4.6, 0, 4.6):
				out, under, in_ = palm + V((-side * 4.2, y, -1)), palm + V((-side * 2, y, -6)), palm + V((side * 3.4, y, -4.6))
				f = blend(f, np.minimum(limb(p, out, under, 2.9, 2.8), limb(p, under, in_, 2.8, 2.6)), 1)
			return blend(f, limb(p, palm + V((side * 3, -5, 3)), palm + V((-side * 1.5, -8, -2.5)), 2.8, 2.5), 1)

		def grip(p):  # open, for a fore-end some 7 across and 9 tall about the origin: the palm under it, three fingers up its far side and the thumb up its near one (Rafa, 2026-12-28)
			mid = V((0, 0, -7))  # the palm's
			p = [sum(into[i][j] * (p[j] - palm[j]) for j in range(3)) + mid[i] for i in range(3)]
			f = blend(egg(p, mid, V((5.4, 7, 4.2))), limb(p, mid + (into @ (elbow - palm)).normalized() * 7, mid, 5, 4.6), 3)
			for y in (-4.6, 0, 4.6):
				knuckle, joint_, end = V((5, y, -6.5)), V((6, y, 0)), V((4.6, y, 4))
				f = blend(f, np.minimum(limb(p, V((0, y, -8)), knuckle, 2.8, 2.8), np.minimum(limb(p, knuckle, joint_, 2.8, 2.5), limb(p, joint_, end, 2.5, 2.1))), 1)
			return blend(f, limb(p, V((-4, 0, -6)), V((-5.6, 4.5, 1)), 2.8, 2.3), 1)
		shaped(s + "Hand", *room(palm, palm, 18 if GUN and s == "Left" else 16), grip if GUN and s == "Left" else fist, 620, 0.6)

		def foot(p):  # long and flat-soled, three toes ahead
			f = egg(p, at(13, 0, 4.5 - LONGER), V((8.2, 13, 7)))
			if dressed:  # a boot, a little pointed
				return np.maximum(blend(f, egg(p, at(13, -11, 3 - LONGER), V((5, 7, 4))), 4), -LONGER - p[2])
			for u, y in ((7.6, -9.5), (13.2, -11.5), (18.8, -9.5)):
				f = blend(f, egg(p, at(u, y, 3.8 - LONGER), V((3.6, 5, 4.6))), 1.2)
			return np.maximum(f, -LONGER - p[2])
		shaped(s + "Foot", at(13, 0, 3 - LONGER) - V((16, 20, 6)), at(13, 0, 3 - LONGER) + V((16, 20, 14)), foot, 560, 0.6)
		if s == "Right":  # his mace goes with his fist, its handle through the middle
			haft = np.array([obs["Haft"].matrix_world @ v.co for v in obs["Haft"].data.vertices])
			line, mid = V(np.linalg.eigh(np.cov(haft.T))[1][:, 2]), V(haft.mean(0))
			move = Matrix.Translation(palm - (mid + line * (old - mid).dot(line)))
			for n in ("Haft", "Mace"):
				obs[n].matrix_world = move @ obs[n].matrix_world


HARE_TRUNK = 1.5  # how much bigger the Hare's trunk and arms are than the Mauler's, beside his head
HARE_LEGS = [k * 1.4 * 0.85 for k in (1.4, 1.35, 1.2)]  # and his legs: across, deep, tall; 0.4 bigger than first built, then 0.15 smaller, to run into his trunk (Rafa, 2026-12-28)
HARE_GROWN = 1.539 * 0.9  # all of him, beside the Mauler: this made him twice as tall, then a tenth smaller (Rafa, 2026-12-28); his legs were cut down after that
# what he holds, one of Gear.luau's own: its name, how many times its size, how far up its handle his right fist is from where one hand would hold it, and how far ahead of there its middle is (both in studs, before it's sized up)
# (Rafa, 2026-12-28, tried the Masher as it is, then ("Sledge Hammer", 1, 0.5, 0.52538), then the Masher sized up)
HARE_WEAPON = "Masher", 1.8, 0.24, 0.34875
HARE_MUZZLE = 1.17  # how much wider his muzzle is again, side to side only; his nose and teeth aren't (Rafa, 2026-12-28)
HARE_WIDER = 9  # how much further out his shoulders are, before he's grown (Rafa, 2026-12-28)
HARE_EYE, HARE_MOUTH = 0.9, 1.18  # his eyes and muzzle, beside the Mauler's (Rafa, 2026-12-28: a tenth smaller, a tenth bigger; hem trims the muzzle, so 1.18 to end up 1.1 as seen)
HARE_EAR = (1.35, 1.5, 1.4)  # and his ears: across, long, thick
HARE_SPREAD = 5  # degrees each ear is further out
STRAW, THREAD, GREEN, LINEN = (196, 158, 58), (112, 82, 30), (112, 146, 78), (214, 200, 170)  # as in Rafa's pictures


def tailor(obs):  # what hare and gunner dress him with
	tree = lambda n: BVHTree.FromPolygons([v.co for v in obs[n].data.vertices], [list(p.vertices) for p in obs[n].data.polygons])

	def wear(n, bone, color, verts, faces):
		me = bpy.data.meshes.new(n)
		me.from_pydata(verts, [], faces)
		m = bpy.data.materials.new(n)
		m.use_nodes = True
		m.node_tree.nodes["Principled BSDF"].inputs[0].default_value = (*[((c / 255 + 0.055) / 1.055) ** 2.4 for c in color], 1)
		me.materials.append(m)
		obs[n] = bpy.data.objects.new(n, me)
		obs[n]["moves with"] = bone
		bpy.context.scene.collection.objects.link(obs[n])

	def shaped(n, bone, color, low, high, f, tris, step=0.8):
		bugparts.mold(n, low, high, step, lambda p, _: f(p), tris, 2)
		verts, faces, mid, _ = bugparts.molds.pop(n)
		wear(n, bone, color, [v + mid for v in verts], faces)

	def sewn(n, bone, on, lines, thread=THREAD):  # seams: each line is (from inside, which way out) all along it; a low ridge on the cloth there
		cloth, verts, faces = tree(on), [], []
		for line in lines:
			hits = [cloth.ray_cast(a + d * 60, -d)[:2] for a, d in line]
			hits = [h for h in hits if h[1].z > -0.5]  # none under a pad
			for i, (at, out) in enumerate(hits):
				along = (hits[min(i + 1, len(hits) - 1)][0] - hits[max(i - 1, 0)][0]).normalized()
				over = along.cross(out).normalized() * 0.5
				verts += [at - over - out * 0.25, at + out * 0.4, at + over - out * 0.25]
				if i:
					k = len(verts) - 6
					faces += [[k, k + 1, k + 4, k + 3], [k + 1, k + 2, k + 5, k + 4]]
		wear(n, bone, thread, verts, faces)
	return shaped, sewn


def hare(obs, rest, x):  # the bare Mauler, dressed and then grown into the Hare. Returns where a point of his trunk goes
	egg, limb, blend = bugparts.egg, bugparts.limb, bugparts.blend
	shaped, sewn = tailor(obs)
	around = lambda a: V((math.sin(a), -math.cos(a), 0))  # 0 ahead

	about = lambda at, by: Matrix.Translation(at) @ Matrix.Scale(by, 4) @ Matrix.Translation(-at)
	spots = lambda n: [obs[n].matrix_world @ v.co for v in obs[n].data.vertices]
	middle_of = lambda n: sum(spots(n), V()) / len(obs[n].data.vertices)
	for s, side in SIDES:
		eye, pupil = middle_of(s + "Eye"), middle_of(s + "Pupil")
		small = about(eye.lerp(pupil, 0.5), HARE_EYE)  # nearer its front, so it doesn't sink in
		for n in ("Eye", "Pupil"):
			obs[s + n].matrix_world = small @ obs[s + n].matrix_world
		out = Matrix.Translation(V((-side * HARE_WIDER, 0, 0)))
		arm = lambda bone: bone.startswith(tuple(s + n for n in ("UpperArm", "Forearm", "Hand", "Finger", "Thumb")))
		for n, o in obs.items():
			if arm(o["moves with"]):
				o.matrix_world = out @ o.matrix_world
		for n in rest:
			if arm(n):
				rest[n] = out @ rest[n]
	at = middle_of("Muzzle")
	at.y = max(v.y for v in spots("Muzzle"))  # where it meets his face
	for n in FACE:
		if n in obs:
			obs[n].matrix_world = about(at, HARE_MOUTH) @ obs[n].matrix_world
	across = (middle_of("LeftEye") - middle_of("RightEye")).normalized()
	at = middle_of("Nose")
	obs["Muzzle"].matrix_world = Matrix.Translation(at) @ Matrix.Scale(HARE_MUZZLE, 4, across) @ Matrix.Translation(-at) @ obs["Muzzle"].matrix_world

	body = lambda p: blend(egg(p, V((x, 4, 37)), V((23, 18, 20))), egg(p, V((x, 5, 54)), V((22, 16.5, 16))), 9)  # undress's
	room = V((x - 32, -24, 10)), V((x + 32, 34, 80))
	shaped("Vest", "Chest", STRAW, *room, lambda p: np.maximum(body(p) - 1.7 - np.clip((31 - p[2]) * 0.12, 0, 1), 25 - p[2]), 1100)
	seams = [[(V((x, 5, z)), around(a + way * (z - 26) / 38 * 0.95)) for z in np.linspace(26, 64, 10)] for a in np.arange(14) * math.tau / 14 for way in (1, -1)]
	sewn("Stitch", "Chest", "Vest", seams)

	def scarf(p):  # wound twice round his neck, low in front; and a sash of the same cloth
		a = np.arctan2(p[0] - x, 5 - p[1])  # 0 ahead
		ahead = (1 + np.cos(a)) / 2
		far = np.sqrt((p[0] - x) ** 2 + ((p[1] - 5) * 1.05) ** 2)
		roll = lambda r, z, thick: np.sqrt((far - r) ** 2 + (p[2] - z) ** 2) - thick - 0.35 * np.sin(7 * a + z) - 0.25 * np.sin(12 * a)
		f = blend(roll(14.5, 63 - 3.5 * ahead ** 2, 4.3), roll(12.5, 68 - 3 * ahead ** 2, 3.6), 1)
		f = blend(f, np.maximum(body(p) - 3.3, 62 - 5 * ahead ** 2 - 0.4 * np.sin(6 * a) - p[2]), 1.5)  # over the vest
		return np.minimum(f, np.maximum(body(p) - 3.1, abs(p[2] - 30 - 0.5 * np.sin(5 * a)) - 2.6))
	shaped("Scarf", "Chest", GREEN, *room, scarf, 1100)

	for s, side in SIDES:
		at = lambda u, y, z: V((x - side * u, y, z))
		shoulder, elbow, wrist = rest[s + "UpperArm"], rest[s + "Forearm"], rest[s + "Hand"]
		middle = at(20.5 + HARE_WIDER, 5, 55)
		dome = lambda p, by=0: egg(p, middle, V((11.5 + by, 13 + by, 11 + by)))
		box = lambda c, r: (c - V((r, r, r)), c + V((r, r, r)))
		shaped(s + "Pad", "Chest", STRAW, *box(middle, 18), lambda p: np.maximum(dome(p), 51.5 - p[2] + (p[0] - middle.x) * -side * 0.25), 300)
		way = lambda u, v: V((u - side * 0.35, v, 1)).normalized()
		sewn(s + "Seam", "Chest", s + "Pad", [[(middle, way((c + t) / 1.4, (c - t) * k / 1.4)) for t in np.linspace(-1.5, 1.5, 7)] for c in (-1.1, 0, 1.1) for k in (1, -1)])
		arm = lambda k: elbow.lerp(wrist, k)
		shaped(s + "Cuff", s + "Forearm", GREEN, *box(arm(0.7), 14), lambda p: np.maximum(limb(p, elbow, wrist, 7.1, 6.8) + 0.35 * np.cos((p[2] - wrist.z) * 1.9), np.maximum(p[2] - arm(0.4).z, arm(1).z - p[2])), 260)
		knee, ankle = rest[s + "Shin"], rest[s + "Foot"]
		shaped(s + "Wrap", s + "Shin", LINEN, *box(knee.lerp(ankle, 0.6), 17), lambda p: np.maximum(limb(p, knee, ankle, 9.4, 7.9) + 0.4 * np.cos((p[2] + (p[0] - knee.x) * 0.25) * 1.7), np.maximum(p[2] - knee.lerp(ankle, 0.35).z, ankle.z + 1 - p[2])), 340)

	for n in ("Mace", "Haft"):  # he has HARE_WEAPON
		del obs[n]

	low = V((x, 5, 18))  # grown about his seat
	trunk = Matrix.Translation(low + V((0, 0, (HARE_LEGS[2] - 1.2) * (24 + LONGER)))) @ Matrix.Scale(HARE_TRUNK, 4) @ Matrix.Translation(-low)
	floor = V((x, 5, -LONGER))
	legs = Matrix.Translation(floor) @ Matrix.Diagonal((*HARE_LEGS, 1)) @ Matrix.Translation(-floor)
	head = Matrix.Translation(V((0, 0, (trunk @ V((x, 5, 61.5))).z - 61.5)))
	where = lambda bone: head if bone in ("Head", "RightEar", "LeftEar", "LowerJaw") else legs if bone.endswith(("Thigh", "Shin", "Foot")) else trunk
	for o in obs.values():
		o.matrix_world = where(o["moves with"]) @ o.matrix_world
	for n in rest:
		rest[n] = where(n) @ rest[n]
	return trunk


def gunner(obs, rest, x):  # the standard rabbit as a medieval gunner: a kettle hat his ears come through, a quilted coat, mail, a breastplate, and a strap of powder flasks
	egg, limb, blend = bugparts.egg, bugparts.limb, bugparts.blend
	shaped, sewn = tailor(obs)
	fur, coat, trousers, brown, dark, steel, mail, wood = (178, 136, 88), (84, 98, 56), (96, 84, 70), (92, 56, 32), (58, 36, 22), (128, 134, 142), (84, 88, 94), (134, 94, 54)
	shader = lambda m: m.node_tree.nodes["Principled BSDF"].inputs[0]
	linear = lambda color: (*[((c / 255 + 0.055) / 1.055) ** 2.4 for c in color], 1)
	old = tuple(shader(obs["Head"].data.materials[0]).default_value)
	for m in {o.data.materials[0] for o in obs.values()}:
		if max(abs(a - b) for a, b in zip(shader(m).default_value, old)) < 1e-3:
			shader(m).default_value = linear(fur)
	for names, color in ((("Chest", "Hips", "RightThigh", "LeftThigh"), trousers), (("RightUpperArm", "LeftUpperArm"), coat), (("RightForearm", "LeftForearm", "RightShin", "LeftShin", "RightFoot", "LeftFoot"), brown)):
		m = bpy.data.materials.new(names[0])
		m.use_nodes = True
		shader(m).default_value = linear(color)
		for n in names:
			obs[n].data.materials.clear()
			obs[n].data.materials.append(m)
	for n in ("Mace", "Haft"):
		del obs[n]

	body = lambda p: blend(egg(p, V((x, 4, 36)), V((22, 17, 19))), egg(p, V((x, 5, 54)), V((19, 13.5, 14))), 9)  # undress's
	room = V((x - 36, -30, 8)), V((x + 36, 38, 80))
	around = lambda a: V((math.sin(a), -math.cos(a), 0))  # 0 ahead

	def skirted(p):  # his coat: snug to the belt, then hanging out over his thighs, slit up the front
		f = np.maximum(body(p) - 1.6, 28 - p[2])
		far = np.sqrt(((p[0] - x) / 1.2) ** 2 + (p[1] - 4) ** 2)
		tail = np.maximum(abs(far - 18.6 - (30 - p[2]) * 0.24) - 1.1, abs(p[2] - 25) - 6.5 - 0.5 * np.sin(5 * np.arctan2(p[0] - x, 4 - p[1])))
		tail = np.maximum(tail, np.where(p[1] < 4, (29.5 - p[2]) * 0.3 - abs(p[0] - x), -9))
		return blend(f, tail, 1.5)
	shaped("Vest", "Chest", coat, *room, skirted, 1000)
	seams = [[(V((x, 5, z)), around(a)) for z in np.linspace(20, 62, 9)] for a in (np.arange(18) + 0.5) * math.tau / 18]
	sewn("Stitch", "Chest", "Vest", seams, (44, 52, 30))

	ahead = lambda p: (1 + np.cos(np.arctan2(p[0] - x, 5 - p[1]))) / 2
	def plate(p):  # the breastplate, with a ridge down its middle
		ridge = 1.5 * np.exp(-((p[0] - x) / 5) ** 2)
		return np.maximum(np.maximum(body(p) - 3.4 - ridge, p[1] - 5), np.maximum(33 - p[2], p[2] - 60))
	shaped("Plate", "Chest", steel, *room, plate, 520)
	shaped("Mail", "Chest", mail, *room, lambda p: np.maximum(np.minimum(body(p) - 5.3, egg(p, V((x, 4, 62)), V((17.5, 16, 9)))), 56 - 4 * ahead(p) - 0.7 * abs(np.sin(6 * np.arctan2(p[0] - x, 5 - p[1]))) - p[2]), 520)
	shaped("Belt", "Chest", brown, *room, lambda p: np.maximum(body(p) - 4, abs(p[2] - 31) - 2.3), 360)
	slope = lambda p: (p[2] - 45 + (p[0] - x) * 0.62) / 1.18  # over his right shoulder, down to his left hip
	strap = lambda p: np.maximum(body(p) - 6.2 + 2.4 * np.clip((p[1] + 1) / 5, 0, 1), abs(slope(p)) - 2)  # over the plate, then close to his back
	shaped("Strap", "Chest", dark, *room, lambda p: np.maximum(strap(p), 1.2 - body(p)), 520)
	skin = BVHTree.FromPolygons([v.co for v in obs["Strap"].data.vertices], [list(f.vertices) for f in obs["Strap"].data.polygons])
	hung = []
	for u in (-13, -6.5, 0, 6.5, 13):
		z = 45 - u * 0.62
		hit = skin.ray_cast(V((x + u, -60, z)), V((0, 1, 0)))[0]
		hung.append(V((x + u, hit.y - 1.2, z - 1)))
	flasks = lambda p: np.min([np.minimum(limb(p, at, at - V((0, 0, 5)), 1.9, 2.4), limb(p, at + V((0, 0, 1)), at + V((0, 0, 3)), 1.2, 1.2)) for at in hung], axis=0)
	shaped("Flask", "Chest", wood, *room, flasks, 420, 0.6)
	pouch = V((x + 17, 17, 28))
	shaped("Pouch", "Chest", dark, pouch - V((11, 11, 11)), pouch + V((11, 11, 11)), lambda p: egg(p, pouch, V((6.5, 6.5, 6.5))), 120)

	for s, side in SIDES:  # two plates on each shoulder
		middle = V((x - side * 19.5, 5, 54))
		out = lambda p: (p[0] - middle.x) * -side
		dome = lambda p, by, low: np.maximum(egg(p, middle, V((10.6 + by, 12 + by, 11 + by))), low - (p[2] - middle.z) + out(p) * -0.35)
		shaped(s + "Pad", "Chest", steel, middle - V((18, 18, 18)), middle + V((18, 18, 18)), lambda p: np.minimum(dome(p, 1.4, 2.5), dome(p, 0, -2.5)), 260)

	# his hat, level with his eyes: they tip, as his head does till it's set straight
	spots = lambda n: [obs[n].matrix_world @ v.co for v in obs[n].data.vertices]
	eyes = [sum(spots(s + "Eye"), V()) / len(obs[s + "Eye"].data.vertices) for s, _ in SIDES]
	level = Matrix.Rotation(math.atan2(eyes[1].z - eyes[0].z, eyes[1].x - eyes[0].x), 3, "Y")
	skull = np.array([level @ v for v in spots("Head")])
	center, radii = V((skull.max(0) + skull.min(0)) / 2), V((skull.max(0) - skull.min(0)) / 2)
	brow = max((level @ v).z for s, _ in SIDES if s + "Brow" in obs for v in spots(s + "Brow"))
	at = V((center.x, center.y, brow + 3.2))
	wide = math.sqrt(max(0.05, 1 - ((at.z - center.z) / radii.z) ** 2))
	print("HAT head", [round(c, 1) for c in center], [round(c, 1) for c in radii], "brow", round(brow, 1), "wide", round(wide, 2))
	tip = level.transposed() @ Matrix.Rotation(math.radians(-9), 3, "X")  # back off his brows

	def hat(p):
		q = [sum(tip[j][i] * (p[j] - pivot[j]) for j in range(3)) + at[i] for i in range(3)]
		dome = np.maximum(egg(q, center, radii + V((2, 2, 2.6))), at.z - 1 - q[2])
		far = (np.sqrt(((q[0] - at.x) / (radii.x * wide)) ** 2 + ((q[1] - at.y) / (radii.y * wide)) ** 2) - 1) * radii.x * wide
		brim = np.maximum(abs(q[2] - at.z + far * 0.3) - 0.9, np.maximum(far - 11, -far - 3))
		band = np.maximum(egg(q, center, radii + V((2.9, 2.9, 3.5))), abs(q[2] - at.z - 2) - 1.4)
		return blend(np.minimum(dome, band), brim, 1)
	pivot = level.transposed() @ at
	reach = V((radii.x + 18, radii.y + 18, 24))
	shaped("Hat", "Head", steel, pivot - reach, pivot + reach, hat, 760)


def add(name, p, verts, faces):  # more skin on a mold that p, a part not turned yet, shows
	old, tris, mid, _ = bugparts.molds[name]
	bugparts.keep(name, [v + mid for v in old] + verts, tris + [[len(old) + i for i in f] for f in faces])
	p["cf"], p["size"] = Matrix.Translation(bugparts.molds[name][2]), bugparts.molds[name][3]


def rims(on, p, skins, thick, over=1):  # a smooth rim round each eye (Rafa, 2026-12-28): the skin ended raggedly there, with gaps to see into the head through
	trees = [BVHTree.FromPolygons([v + bugparts.molds[n][2] for v in bugparts.molds[n][0]], bugparts.molds[n][1]) for n in skins]
	# thick: of the rim, in eye radii; over: how far it reaches in over the eye
	around, verts, faces = 22, [], []
	for s, _ in SIDES:
		eye, r = bugparts.molds[s + "Eye"][2], max(bugparts.molds[s + "Eye"][3]) / 2
		ball = BVHTree.FromPolygons([v + eye for v in bugparts.molds[s + "Eye"][0]], bugparts.molds[s + "Eye"][1])
		gaze = (bugparts.molds[s + "Pupil"][2] - eye).normalized()
		x = V((0, 1, 0)).cross(gaze).normalized()
		y = gaze.cross(x)
		way = lambda a, t: gaze * math.cos(t) + (x * math.cos(a) + y * math.sin(a)) * math.sin(t)
		white = lambda d: ball.ray_cast(eye, d)[3] or r

		def skin(d):  # how far out of the eye's middle the skin is, that way
			return max((h for h in (t.ray_cast(eye, d)[3] for t in trees) if h), default=0)
		ways = np.arange(around) * math.tau / around
		edge = []
		for a in ways:  # where the skin comes out over the eye
			edge.append(next((t for t in np.arange(0.5, 1.9, 0.03) if r * 1.6 > skin(way(a, t)) > white(way(a, t)) and skin(way(a, t + 0.06))), np.nan))
		ease = lambda row, n: [np.nanmean(sorted([v for v in (row[(i + k) % around] for k in range(-n, n + 1)) if v == v] or [np.nanmedian(row)])[1:-1] or [np.nanmedian(row)]) for i in range(around)]
		edge = ease(ease(edge, 3), 2)
		tall = ease([min(max(skin(way(a, t + 0.05)), white(way(a, t))), r * 1.35) for a, t in zip(ways, edge)], 2)
		out, under = (ease([skin(way(a, t + thick * k)) or np.nan for a, t in zip(ways, edge)], 1) for k in (0.9, 1.7))
		first = len(verts)
		for a, t, up, near, far in zip(ways, edge, tall, out, under):
			w, lip = white(way(a, t - thick * over)), t - thick * over
			verts += [eye + way(a, lip + thick * 0.4) * w * 0.9, eye + way(a, lip) * w * 1.03, eye + way(a, t - thick * 0.1) * (up + r * thick * 0.35), eye + way(a, t + thick * 0.9) * (near - r * 0.015), eye + way(a, t + thick * 1.7) * (far - r * 0.12)]
		for i in range(around):
			for k in range(4):
				a, b = first + i * 5 + k, first + (i + 1) % around * 5 + k
				faces.append([a, b, b + 1, a + 1])
		a, b, c, _ = (verts[i] for i in faces[-3])
		if (b - a).cross(c - a).dot(a - eye) < 0:
			faces[-4 * around:] = [f[::-1] for f in faces[-4 * around:]]
	add(on, p, verts, faces)


def bed(name, p, roots):  # the ears and what they stand on were cut apart, with cracks between: a round of skin just below them, about each ear's root
	center = mouse.middle()
	tree = BVHTree.FromPolygons([v + bugparts.molds[name][2] for v in bugparts.molds[name][0]], bugparts.molds[name][1])
	usual = np.percentile([(v + bugparts.molds[name][2] - center).length for v in bugparts.molds[name][0]], 60)
	verts, faces, n = [], [], 14
	for root in roots:
		z = (root - center).normalized()
		x = z.orthogonal().normalized()
		y, first = z.cross(x), len(verts)
		ways = [z] + [z * math.cos(t) + (x * math.cos(a) + y * math.sin(a)) * math.sin(t) for t in (0.14, 0.28, 0.42, 0.56) for a in np.arange(n) * math.tau / n]
		far = np.array([usual * 1.1 - (tree.ray_cast(center + w * usual * 1.1, -w)[3] or np.nan) for w in ways])
		near = np.array([[a.dot(b) > 0.975 for b in ways] for a in ways])
		far = np.array([np.nanmedian(np.where(row, far, np.nan)) for row in near])
		verts += [center + w * (f - 0.018) for w, f in zip(ways, far)]
		at = lambda ring, i: first + 1 + ring * n + i % n
		faces += [[first, at(0, i), at(0, i + 1)] for i in range(n)] + [[at(r, i), at(r + 1, i), at(r + 1, i + 1), at(r, i + 1)] for r in range(3) for i in range(n)]
	add(name, p, verts, faces)


def yoke(p, under, scarf):  # the front of the swordsman's mantle was sunk in his shirt, with only strips of it showing (Rafa, 2026-12-28): a new one, from under his scarf down over his chest, lying on whatever's there. p: the mantle's part; under: what it lies on
	bm = solid("Mantle")
	c = V((0.13, 1.45, 0))
	loose = [v for v in bm.verts if v.co.z < -0.2 and abs(v.co.x - c.x) < -1.1 * v.co.z]  # the strips
	bmesh.ops.delete(bm, geom=loose, context="VERTS")
	bm.verts.index_update()
	bugparts.keep("Mantle", [v.co.copy() for v in bm.verts], [[v.index for v in f.verts] for f in bm.faces])
	bm.free()
	far = lambda tree, d: 3 - (tree.ray_cast(c + d * 3, -d)[3] or 3)  # how far out it is, that way
	lot, wide, rows = np.random.default_rng(4), math.radians(78), 7
	cols = 41
	verts, faces = [], []
	reach = np.zeros((cols, rows))
	ways = {}
	for i in range(cols):
		a = -wide + 2 * wide * i / (cols - 1)  # 0: straight ahead
		if i % 5 == 0:
			drop, slant = lot.uniform(-0.05, 0.08), lot.uniform(-0.03, 0.03)
		end = math.radians(97 - 25 * abs(math.sin(a)) ** 1.5) + (drop + slant * (i % 5 - 2.5) if i % 5 else -lot.uniform(0.12, 0.2))
		held = [t for t in np.arange(0.4, 1.4, 0.03) if far(scarf, V((math.sin(a) * math.sin(t), math.cos(t), -math.cos(a) * math.sin(t)))) > 0]
		start = min(held[0] - 0.05, end - 0.25) if held else math.radians(34)  # from behind the roll round his neck
		for k in range(rows):
			t = start + (end - start) * k / (rows - 1)
			ways[i, k] = d = V((math.sin(a) * math.sin(t), math.cos(t), -math.cos(a) * math.sin(t)))
			reach[i, k] = far(under, d)
	padded = np.pad(reach, 1, mode="edge")
	eased = np.maximum(reach, sum(padded[1 + x:cols + 1 + x, 1 + y:rows + 1 + y] for x in (-1, 0, 1) for y in (-1, 0, 1)) / 9)  # hangs over the dips
	for i in range(cols):
		for k in range(rows + 1):  # the last: its hem, turned in
			d = ways[i, min(k, rows - 1)]
			out = eased[i, min(k, rows - 1)] + 0.045
			over = far(scarf, d)
			if over > 0 and k < rows:
				out = min(out, max(over - 0.02, eased[i, k] + 0.045))
			verts.append(c + d * (out if k < rows else reach[i, rows - 1] - 0.02))
	for i in range(cols - 1):
		for k in range(rows):
			a, b = i * (rows + 1) + k, (i + 1) * (rows + 1) + k
			faces += [[a, b, b + 1], [a, b + 1, a + 1]]
	x, y, z = (verts[i] for i in faces[len(faces) // 2])
	if (y - x).cross(z - x).dot(x - c) < 0:
		faces = [f[::-1] for f in faces]
	add("Mantle", p, verts, faces)


def tidy(bm, near=lambda p: True, passes=3):  # where his parts were cut from each other the edge was turned in, a strip some 0.03 wide; thinned, it stuck out as teeth (Rafa, 2026-12-28). Off with it: the cut itself is the same line on both sides
	strip = {v for e in bm.edges if e.is_boundary and near((e.verts[0].co + e.verts[1].co) / 2) and 2 * e.link_faces[0].calc_area() < 0.06 * e.calc_length() for v in e.verts}
	bmesh.ops.delete(bm, geom=list(strip), context="VERTS")
	edge = [v for v in bm.verts if v.is_boundary and near(v.co)]
	for _ in range(passes):  # the same easing on both sides, so they still meet
		at = {v: sum((e.other_vert(v).co for e in v.link_edges if e.is_boundary), V()) / sum(e.is_boundary for e in v.link_edges) for v in edge}
		for v, to in at.items():
			v.co = v.co.lerp(to, 0.5)
	return edge


def tidy_ears(p, pink, mouth):  # p: the head part, pink: the one of its ears' insides; mouth: where his muzzle covers the edge, and needs all of it
	skin, inner = solid("Head"), solid("EarInner")
	ease = 3 if WHO == "berserker" else 1  # his are of fewer, longer edges: they'd draw apart
	for name, bm, part, edge in (("Head", skin, p, tidy(skin, lambda q: (q - mouth).length > 0.32, ease)), ("EarInner", inner, pink, tidy(inner, passes=ease))):
		if name == "Head":
			line = KDTree(len(edge))
			for i, v in enumerate(edge):
				line.insert(v.co, i)
			line.balance()
		else:
			off = [line.find(v.co) for v in edge]
			print("ears: the pink's edge is off the fur's by", np.percentile([d for *_, d in off], [50, 90, 100]).round(3))
		bm.verts.index_update()
		bugparts.keep(name, [v.co.copy() for v in bm.verts], [[v.index for v in f.verts] for f in bm.faces])
		bm.free()
		part["cf"], part["size"] = Matrix.Translation(bugparts.molds[name][2]), bugparts.molds[name][3]


def hem(bm, into):  # the muzzle was torn off its face: its edge eased, then carried on into the head
	mid = bugparts.molds["Muzzle"][2]
	seen = set()
	for v in list(bm.verts):  # less the crumbs beside it
		if v in seen:
			continue
		mine = [v]
		seen.add(v)
		for u in mine:
			new = {e.other_vert(u) for e in u.link_edges} - seen
			seen |= new
			mine += new
		if len(mine) < 12:
			bmesh.ops.delete(bm, geom=mine, context="VERTS")
	tidy(bm, passes=5)
	edge = {v for v in bm.verts if v.is_boundary}
	new = {v: bm.verts.new(mid + (v.co - mid) * 0.93 + into) for v in edge}
	for a, b in [(l.vert, l.link_loop_next.vert) for e in list(bm.edges) if e.is_boundary and e.verts[0] in new and e.verts[1] in new for l in e.link_loops]:
		bm.faces.new((b, a, new[a], new[b]))
	bm.verts.index_update()
	out = [v.co.copy() for v in bm.verts], [[v.index for v in f.verts] for f in bm.faces]
	bm.free()
	return out


def build():
	rig = mouse.link()
	rig.data.pose_position = "REST"
	bpy.context.view_layer.update()
	obs = {o.name: o for o in bpy.data.objects if o.type == "MESH"}
	rest = {b.name: b.head_local.copy() for b in rig.data.bones}
	if OWN:
		undress(obs, rest, (rest["RightThigh"].x + rest["LeftThigh"].x) / 2)
	tall = max((o.matrix_world @ v.co).z for o in [obs["Head"]] for v in o.data.vertices)
	if GUN:
		gunner(obs, rest, (rest["RightThigh"].x + rest["LeftThigh"].x) / 2)
	if HARE:
		trunk_at = hare(obs, rest, (rest["RightThigh"].x + rest["LeftThigh"].x) / 2)
	world = {n: [o.matrix_world @ v.co for v in o.data.vertices] for n, o in obs.items()}
	K = TALL / tall
	middle = (rest["RightThigh"] + rest["LeftThigh"]) / 2
	mouse.K = K
	GAME = mouse.GAME = Matrix(((-K, 0, 0, middle.x * K), (0, 0, K, 0), (0, K, 0, -middle.y * K), (0, 0, 0, 1)))  # the sculpt faces -Y, its right -X
	joint = {n: GAME @ v for n, v in rest.items()}
	colors, spot = {}, lambda n: Matrix.Translation(joint[n])
	bare = lambda n: n.removeprefix("Right").removeprefix("Left").rstrip("0123456789")

	def tone(o):
		c = obs[o].data.materials[0].node_tree.nodes["Principled BSDF"].inputs[0].default_value
		return tuple(round(255 * (v * 12.92 if v <= 0.0031308 else 1.055 * v ** (1 / 2.4) - 0.055)) for v in c[:3])

	def piece(name, of, frame=Matrix()):  # these objects as one mesh, measured from frame
		verts, faces, back = [], [], frame.inverted() @ GAME
		for o in of:
			n = len(verts)
			verts += [back @ v for v in world[o]]
			faces += [[n + i for i in p.vertices] for p in obs[o].data.polygons]
		assert name not in bugparts.molds, name
		bugparts.keep(name, verts, faces)
		colors[name] = tone(of[0])
		if WHO == "swordsman" and name in TRIM:  # room for his rims and flaps
			bm = solid(name)
			if name in ("Shield", "Rim"):
				tidy(bm, passes=1)
			trim(name, bm, TRIM[name])

	def put(name, of, parent=bugparts.root, frame=Matrix(), jointed=False, tip=None, size=(1, 1, 1)):
		p = bugparts.molded(name, of, colors[of], parent, frame, size)
		p.pop("joint", None)
		if jointed:
			p["joint"] = V([-a * b for a, b in zip(bugparts.molds[of][2], size)])
		if tip:
			p["tip"] = frame.inverted() @ tip - bugparts.molds[of][2]
		return p

	def in_hand(name, file, at, times=1):  # a weapon's own mesh, gripped at the origin
		verts, faces = bugparts.load("big-bugs-upload/" + file, (0, 0, 0))
		bugparts.keep(name, [V((-v.x, v.y, -v.z)) for v in verts], faces)
		with open(os.path.join(walkrig.MODELS, "big-bugs-upload", file)) as f:
			lines = [l.split() for l in f]
		spots = [[float(c) for c in t[1:3]] for t in lines if t and t[0] == "vt"]
		mouse.UVS[name] = np.array([[spots[int(c.split("/")[1]) - 1] for c in t[1:]] for t in lines if t and t[0] == "f"])
		colors[name] = (58, 60, 64)
		gear["kids"].append({"name": name, "kind": "model", "kids": []})
		put("Weapon", name, gear["kids"][-1], Matrix.Translation(at), size=(times,) * 3)

	used = set()

	def by_color(*bones, less=()):  # what moves with these, the bones' own color first
		of = [n for n in obs if obs[n]["moves with"] in bones and bare(n) not in less]
		used.update(of)
		out = {tone(bones[0]): []}
		for n in of:
			out.setdefault(tone(n), []).append(n)
		return list(out.values())

	def extras(rows, parent, side="", frame=None, place=None):  # one mesh to a color
		for of in rows:
			name = NAMED.get(bare(of[0]), bare(of[0]))
			piece(side + name, of, frame or Matrix())
			put(name, side + name, parent, place or Matrix())

	main, *rest_ = by_color("Chest", "Hips")
	piece("Body", main)
	put("Body", "Body")
	extras(rest_, bugparts.root)
	if WHO == "swordsman":
		tree = lambda kinds: BVHTree.FromPolygons(*(lambda of: ([GAME @ v for n in of for v in world[n]], [[i + sum(len(world[m]) for m in of[:k]) for i in f.vertices] for k, n in enumerate(of) for f in obs[n].data.polygons]))([n for n in obs if bare(n) in kinds]))
		yoke(next(p for p in bugparts.root["kids"] if p["name"] == "Mantle"), tree(("Hips", "Chest", "UpperArm", "Strap", "Trim")), tree(("Scarf",)))
		next(p for p in bugparts.root["kids"] if p["name"] == "Scarf")["color"] = colors["Scarf"] = colors["Mantle"]  # the roll at its top: green all the way round (Rafa, 2026-12-28)
	less = FACE if WHO in MUZZLE else ()
	used.update(n for n in obs if bare(n) in less)
	main, *rest_ = by_color("Head", "RightEar", "LeftEar", "LowerJaw", less=("Eye", "Pupil", *less))
	bald = [o for o in main if "Ear" not in o]
	if ALT:
		rest_ = [of for of in rest_ if "Ear" not in of[0]]
	piece("Head", main)
	if "LowerJaw" in main:
		shut(joint["LowerJaw"], [[GAME @ v for v in world[n]] for n in ("Nose", "RightBrow", "LeftBrow")])
	head = put("Head", "Head")
	extras(rest_, head)
	brows = {s: s + "Brow" in obs for s, _ in SIDES}
	if any(brows.values()):  # the Dark mesh, taken apart: see the mouse's FRESH
		black = next(of for of in rest_ if "RightBrow" in of)
		if lash := [o for o in black if bare(o) != "Brow"]:
			piece("Lash", lash)
			put("Lash", "Lash", head)
	for s, _ in SIDES:
		for n in ("Eye", "Pupil"):
			used.add(s + n)
			piece(s + n, [s + n])
			put(n, s + n, head)
	if WHO in MUZZLE:
		nose = [GAME @ v for v in world["Nose"]]
		muzzle(lambda n, of, cf, size: put(n, of, head, cf, size=size), colors, sum(nose, V()) / len(nose))
		head["cf"], head["size"] = Matrix.Translation(bugparts.molds["Head"][2]), bugparts.molds["Head"][3]  # plain changed it
	bugparts.even.update(("RightEye", "LeftEye"))  # round, so nobody sees the half turn; BugFace rolls the pupils about their axes
	for s, side in SIDES:
		if brows[s]:
			piece(s + "Brow", [s + "Brow"])
			mouse.whole(s + "Brow")
		else:
			new_brow(s, side)
			colors[s + "Brow"] = tuple(round(c * 0.35) for c in colors["Head"])
		mouse.brow(s, side, head, put)
	if all(brows.values()) and WHO != "berserker":  # shut closed hers
		mouse.brow_skin(140)
		colors["BrowSkin"] = colors["Head"]
		put("BrowSkin", "BrowSkin", head)
	# His lids rest rolled back inside his head, as the Axe Mouse's
	size = max(bugparts.molds["RightEye"][3]) / 2 * (1.17 if WHO == "berserker" else 1.105)  # hers must clear the black ring
	for n, low, high, roll in mouse.LIDS:
		mouse.lid(n, size, low + roll, high + roll)
		colors[n] = colors["Head"]
		for s, _ in SIDES:
			p = put(f"{s} {'' if n == 'UpperLid' else 'Lower '}Eyelid", n, head, Matrix.Translation(bugparts.molds[s + "Eye"][2]))
			p["roll"], p["clear"] = math.radians(roll), 1
	if FINE:  # no holes about his eyes, ears and mouth
		muzzle_ = next(p for p in head["kids"] if p["name"] == "Muzzle")
		bm = solid("Muzzle")
		verts, faces = hem(bm, V((0, 0, 0.25 if HARE else 0.05)))  # (the Hare's is bigger, and showed a gap)
		old = bugparts.molds["Muzzle"]
		bugparts.keep("Muzzle", verts, faces)
		mid, size = bugparts.molds["Muzzle"][2:]
		scale = [a / b for a, b in zip(muzzle_["size"], old[3])]
		muzzle_["cf"] = muzzle_["cf"] @ Matrix.Translation(V([(a - b) * k for a, b, k in zip(mid, old[2], scale)]))
		muzzle_["size"] = V([a * k for a, k in zip(size, scale)])
		named_ = lambda n: next(p for p in head["kids"] if p["name"] == n)
		if WHO != "mauler":
			tidy_ears(head, named_("EarInner"), muzzle_["cf"].translation)
		if WHO == "mauler":
			rims("BrowSkin", named_("BrowSkin"), ("Head", "BrowSkin"), 0.13)
		elif WHO == "berserker":
			rims("Lash", named_("Lash"), ("Head",), 0.05, 3)
		else:
			rims("Head", head, ("Head",), 0.075)
		if WHO == "swordsman":
			bed("Head", head, [joint[s + "Ear"] for s, _ in SIDES])
	if ALT:
		ears(piece, put, head, colors, joint, bald)
	if STRAIGHT:  # his head level: it leaned to his left
		level = facing([bugparts.molds[s + "Eye"][2] for s, _ in SIDES]).col[1]
		upright = Matrix.Translation(joint["Head"]) @ Matrix.Rotation(math.atan2(level.x, level.y), 4, "Z") @ Matrix.Translation(-joint["Head"])
		under = [head]
		for p in under:
			p["cf"] = upright @ p["cf"]
			under += p["kids"]
	if WHO == "berserker":  # her eyes a tenth of their height lower, with their lids, lashes and the skin round them (Rafa, 2026-12-28)
		_, _, _, eye = bugparts.molds["RightEye"]
		down = V((0, -0.1 * eye.y, 0))
		away = lambda v: min((v - bugparts.molds[s + "Eye"][2]).length for s, _ in SIDES) / (max(eye) / 2)  # in eye radii
		verts, faces, mid, _ = bugparts.molds["Head"]
		bugparts.keep("Head", [v + mid + down * min(1, max(0, (1.75 - away(v + mid)) / 0.55)) for v in verts], faces)
		head["cf"], head["size"] = Matrix.Translation(bugparts.molds["Head"][2]), bugparts.molds["Head"][3]
		for p in head["kids"]:
			if p["name"] in ("Eye", "Pupil", "Lash") or "Eyelid" in p["name"]:
				p["cf"] = Matrix.Translation(down) @ p["cf"]
			elif p["name"] == "Brow":  # the skin under it went down and in
				p["cf"] = Matrix.Translation((joint["LowerJaw"] - p["cf"].translation).normalized() * 0.055) @ p["cf"]
	if WHO == "berserker":  # her head set back into her shoulders and looking down (Rafa, 2026-12-28): its parts are moved, their meshes stay as they are
		middle_ = joint["LowerJaw"]
		set_ = Matrix.Translation(middle_ + V((0, 0, 0.25))) @ Matrix.Rotation(math.radians(-15), 4, "X") @ Matrix.Translation(-middle_)
		print("HEAD about", *middle_)
		under = [head]
		for p in under:
			p["cf"] = set_ @ p["cf"]
			under += p["kids"]
		bugparts.ball("Neck", GAME @ V((0.3, -1.5, 62.5)), (36 * K, 14 * K, 33 * K), colors["Scarf"])  # fills her collar: as she leans into a run, her level head left a gap to see through
	if "Cloak" in obs:  # swings back from its WingRoot as he goes, as the Bee's wings do (gait.wings)
		piece("Cloak", *by_color("Cloak"))
		back = bugparts.group("LeftWing")
		put("Cloak", "Cloak", back)
		bugparts.ball("WingRoot", joint["Cloak"], 0.1, colors["Cloak"], back)
	if "Tail" in obs:
		piece("Tail", *by_color("Tail"))
		put("Tail", "Tail")
	if HARE:
		bugparts.ball("Tail", GAME @ (trunk_at @ V((middle.x, 23, 25))), 16 * K, colors["Muzzle"])
		bugparts.ball("WingRoot", GAME @ (trunk_at @ V((middle.x, 4, 45))), 0.1, colors["Head"], bugparts.group("LeftWing"))
	if ALT == "bare" or GUN:
		bugparts.ball("Tail", GAME @ V((middle.x, *((25, 24) if GUN else (20, 30)))), 13 * K, colors["Muzzle"])
		bugparts.ball("WingRoot", GAME @ V((middle.x, 4, 45)), 0.1, colors["Head"], bugparts.group("LeftWing"))  # inside him: his gait still swings a cloak

	for s, side in SIDES:
		for n, name, tip in (("Thigh", "Leg", None), ("Shin", "Shin", joint[s + "Foot"]), ("Foot", "Foot", None)):
			main, *rest_ = by_color(s + n)
			piece(s + n, main, spot(s + n))
			extras(rest_, put(name, s + n, frame=spot(s + n), jointed=n != "Foot", tip=tip), s, spot(s + n), spot(s + n))

	trunk = bugparts.molds["Body"][2].x  # the middle of his chest, across
	three = lambda v: "Vector3.new(" + ", ".join(f"{c:.3f}" for c in v) + ")"
	from_to = lambda a, b: V(a).rotation_difference(V(b)).to_matrix().to_4x4()
	gear = {"name": mouse.NAME + " Gear", "kind": "model", "kids": []}
	for s, side in SIDES:
		shoulder, elbow, wrist = (joint[s + n] for n in ("UpperArm", "Forearm", "Hand"))
		out = lambda v: V((v[0] * side, v[1], v[2]))
		up, low = bugparts.hang(shoulder, elbow), bugparts.hang(elbow, wrist)
		uppers, lowers, hands = by_color(s + "UpperArm"), by_color(s + "Forearm"), by_color(s + "Hand", *(n for n in rest if n.startswith((s + "Finger", s + "Thumb"))))
		piece(s + "UpperArm", uppers[0], up)
		piece(s + "Forearm", lowers[0], low)
		assert len(hands) == 1, "a hand is one color"
		piece(s + "Hand", hands[0], low)
		palm = low @ bugparts.molds[s + "Hand"][2]
		# hanging at his side; Gear.equip turns each half back by the shortest way, which is how it got here
		hang, drop, socket, long = out((0.5, -1, 0.08)), out((0.1, -1, -0.22)), shoulder, 1
		if STRAIGHT:  # like a regular person's (Rafa, 2026-12-28): both arms as long, straight down, from shoulders as far out as each other
			hang = drop = out((0.2, -1, 0))
			ends = {e: (joint[e + "UpperArm"], joint[e + "Forearm"]) for e, _ in SIDES}
			socket = V((sum(abs(a.x - trunk) for a, _ in ends.values()) / 2 * side + trunk, shoulder.y, sum(a.z for a, _ in ends.values()) / 2))
			long = sum((b - a).length for a, b in ends.values()) / 2 * 0.94 / (elbow - shoulder).length
		if OWN:  # built hanging
			hang, drop, socket, long = elbow - shoulder, palm - elbow, shoulder, 1
		hung = from_to(elbow - shoulder, hang)
		bent = socket + hung.to_3x3() @ (elbow - shoulder) * long
		fall = from_to(palm - elbow, drop)
		if WHO == "berserker" or ALT == "straight" and s == "Right":  # she carries her axes there (Gear.luau's "sides"), so each fist turns till its handle points ahead; his right one too, to match his left
			haft, axe = (np.array([GAME @ v for v in world[n]]) for n in ((s + "Haft", s + "Axe") if WHO == "berserker" else ("Haft", "Mace")))
			line = V(np.linalg.eigh(np.cov(haft.T))[1][:, 2])
			line = fall.to_3x3() @ (line * math.copysign(1, line.dot(V(axe.mean(0)) - V(haft.mean(0)))))
			down, ahead = drop.normalized(), V((0, 0, -1))
			line, ahead = (a - down * a.dot(down) for a in (line, ahead))
			fall = Matrix.Rotation(math.atan2(down.dot(line.cross(ahead)), line.dot(ahead)), 4, down) @ fall
		up_, low_ = Matrix.Translation(socket) @ hung @ up.to_3x3().to_4x4(), Matrix.Translation(bent) @ fall @ low.to_3x3().to_4x4()
		held = {"Right": ("WeaponArm", "WeaponForearm"), "Left": ("Arm", "Forearm")}[s]
		extras(uppers[1:], put(held[0], s + "UpperArm", frame=up_, jointed=True, size=(1, long, 1)), s, up, up_)
		fore = put(held[1], s + "Forearm", frame=low_, jointed=True)
		put("Hand", s + "Hand", fore, low_)
		extras(lowers[1:], fore, s, low, low_)

		weapon, name, of = HELD[s]
		aim, top = V((0, 0, -1)), V((0, 1, 0))
		if of:
			pts = {o: np.array([GAME @ v for v in world[o]]) for o in of}
			whole = np.concatenate(list(pts.values()))
			axes = [V(a) for a in np.linalg.eigh(np.cov(whole.T))[1].T]  # its thinnest way first
			if name == "Shield":  # ahead: out of its face
				aim = axes[0] * math.copysign(1, axes[0].dot(V(whole.mean(0)) - joint["Chest"]))
			else:  # ahead: up its handle to the head; top: away from an axe's edge
				line = [V(a) for a in np.linalg.eigh(np.cov((pts[of[1]] if name != "Sword" else whole).T))[1].T]
				far = V(pts[of[0]].mean(0)) - palm
				aim = line[2] * math.copysign(1, line[2].dot(far))
				top = -(far - aim * far.dot(aim)).normalized() if "Axe" in name else line[1]
			x = top.cross(-aim).normalized()
			frame = Matrix.Translation(palm) @ Matrix((x, (-aim).cross(x), -aim)).transposed().to_4x4()
			g = {"name": name, "kind": "model", "kids": []}
			gear["kids"].append(g)
			for o in of:
				used.add(o)
				if o == "Boss":
					continue
				piece(o, [o] + (["Boss"] if o == "Rim" else []), frame)
				put("Weapon", o, g)
		size = max(1, ((elbow - shoulder).length + (palm - elbow).length) / 1.3)  # how much bigger Gear.luau makes a weapon for these arms
		print("HOLD", weapon, f"upper = {three(out((elbow - shoulder).normalized()))}, fore = {three(out((palm - elbow).normalized()))}, aim = {three(out(aim))}, top = {three(top)}; scale = {1 / size:.4f}")
	assert used == set(obs), (set(obs) ^ used, "left out")
	if WHO == "berserker":  # half the gap between her feet, and legs a fifth longer from the ankle up; her feet keep their shape (Rafa, 2026-12-28). Sizes and places only, no mesh changes
		edge = lambda foot: abs(foot["cf"].translation.x) - foot["size"].x / 2
		inward = sum(edge(p) for p in bugparts.parts if p["name"] == "Foot") / 4
		rise = sum(joint[s + "Thigh"].y - joint[s + "Foot"].y for s, _ in SIDES) / 2 * 0.2
		print("LEGS inward", inward, "rise", rise, "ankles", *(joint[s + "Foot"].y for s, _ in SIDES))
		for p in bugparts.parts:
			at = p["cf"].translation.copy()
			if p["name"] not in ("Leg", "Shin", "Foot"):
				at.y += rise
			else:
				if p["name"] != "Foot":
					ankle = joint[("Right" if at.x > 0 else "Left") + "Foot"].y
					at.y = ankle + (at.y - ankle) * 1.2
					for k in {"size", "joint", "tip"} & {*p}:
						p[k] = V((p[k].x, p[k].y * 1.2, p[k].z))
				at.x -= math.copysign(inward, at.x)
			p["cf"].translation = at
	if OWN:
		for p in bugparts.parts:
			p["cf"].translation.y += LONGER * K * (p["name"] != "Weapon")  # his mace is measured from his fist
	if HARE:  # all of him grown. Only sizes and places, so his face stays the Mauler's meshes
		grown = HARE_GROWN
		for p in bugparts.parts:
			p["cf"].translation *= grown
			for k in {"size", "joint", "tip"} & {*p}:
				p[k] = p[k] * grown
		print("HARE grown", round(grown, 3), "studs to the top of his head", round((max(v.z for v in world["Head"]) + LONGER) * K * grown, 2))
		# HARE_WEAPON: Gear.luau, as walkrig here, grows it for his arms besides. (Its .obj is saved turned.) Only for his films: in the game it comes from Weapons.rbxmx
		weapon, times, grip, ahead = HARE_WEAPON
		in_hand("Hammer", f"weapons/BB_weapon_{weapon.replace(' ', '_')}.obj", V((0, 0, (grip - ahead) * times)), times)
	if GUN:  # as in Guns.rbxmx. Only for his films, as the Hare's
		in_hand("Gun", "guns/BB_gun_Lever_Gun.obj", V((0, 0.08504, -0.51852)))
	for p in bugparts.parts:
		p["both"] = mouse.BOTH and p["piece"] != "Ball"
	mouse.rows(rig)
	if FINE:
		rabbit_paint.dress(mouse, KEY, gear, COLORS)
		for n in os.listdir(os.path.join(mouse.OUT, "meshes")):  # what's now part of another
			if n.endswith(".obj") and n[:-4] not in mouse.MESH_IDS:
				os.remove(os.path.join(mouse.OUT, "meshes", n))
	mouse.export(gear)


mouse.MESH_IDS = MESH_IDS[WHO]
mouse.SKIP = set(EARS) if WHO == "mauler" else set()
if ALT:
	mouse.SKIP = {"Head", "EarInner"}
	mouse.MESH_IDS = MESH_IDS[WHO] = {n: "" for n in (*MESH_IDS[WHO], *EARS) if n not in mouse.SKIP}
if OWN:
	for n in ("Belt", "Collar", "Hips", "Loincloth", "Patch", "Skirt", "Cloak", "RightPauldron", "LeftPauldron", "LeftFringe"):
		if ALT in ("bare", "hare", "gunner"):
			del MESH_IDS[WHO][n]
		else:
			mouse.SKIP.add(n)
	mouse.SKIP |= {l.split(" = ")[0].removeprefix("BB_rabbitmauler_") for l in open(mouse.IDS, encoding="utf8") if l.startswith("BB_rabbitmauler_")} - {*MESH_IDS[WHO]}
	mouse.SKIP |= {"Body"} | {s + n for s, _ in SIDES for n in ("UpperArm", "Forearm", "Thigh", "Shin", "Foot", "Hand")}  # new shapes: the IDs are his clothes'
mouse.FRESH = {n for n in MESH_IDS[WHO] if n in ("BrowSkin", "Lash", "RightBrow", "LeftBrow")}
mouse.NAME, mouse.GAIT, mouse.HOLDING = "Rabbit " + WHO.title(), "rabbit" + WHO.title(), {s.lower(): h[0] for s, h in HELD.items()}
mouse.SOURCE = os.path.join(walkrig.MODELS, "rabbit-" + WHO, "rigged", mouse.NAME + " Armed.blend")
mouse.OUT = os.path.join(walkrig.MODELS, "rabbit-" + WHO, "game")
mouse.UPLOAD = os.path.join(walkrig.MODELS, "big-bugs-upload", "rabbit-" + WHO)
if ALT:  # shortcut: only a model to look at, until Rafa says who wears which ears; then put it in the game
	mouse.OUT = os.path.join(walkrig.MODELS, "rabbit-mauler", ALT if OWN else "ears-" + ALT)
	mouse.UPLOAD, mouse.BROWS, mouse.BUGS = (os.path.join(bpy.app.tempdir, n) for n in ("upload", "brows", ""))
if HARE:
	mouse.NAME, mouse.GAIT, mouse.OUT, mouse.ZOOM = "Hare", "hare", os.path.join(walkrig.MODELS, "hare"), 2.1
if GUN:
	mouse.NAME, mouse.OUT = "Rabbit Gunner", os.path.join(walkrig.MODELS, "rabbit-gunner")
	HOLDS = {"Rabbit Mace": walkrig.hold("cradle") | {"from": ("Rabbit Gunner Gear", "Gun"), "scale": 1}, "Rabbit Grip": {"fore": V((-0.682, 0.24, -0.69))}}  # his left arm ends up so, reaching for it (Gear.equip's support)
	mouse.HOLDING = {"right": "Rabbit Mace"}
	walkrig.weapon = lambda name: HOLDS[name] | {"parts": []}
elif OWN:  # both fists on the mace, his elbows flared (Rafa, 2026-12-28). shortcut: only for his films, until he's in the game; then these, printed as he's built, go in Gear.luau's "across" and "rest"
	def reach(shoulder, palm, pole):  # inverse kinematics: which way his upper arm and forearm point for his palm to be there, his elbow swung toward the pole
		long, short = V((6, 0, 17)).length, V((3.8, 1.5, 19)).length  # undress's arms
		to = palm - shoulder
		far = to.length
		assert abs(long - short) < far < long + short, "out of his reach"
		way = to / far
		along = (long ** 2 - short ** 2 + far ** 2) / (2 * far)
		elbow = shoulder + way * along + (pole - way * pole.dot(way)).normalized() * math.sqrt(long ** 2 - along ** 2)
		return (elbow - shoulder) / long, (palm - elbow) / short

	# in the sculpt's measures, but as the game sees him: his right, up, behind him. The left's are given as if it were a right arm, as Gear's are
	near, far_ = V((11, 46, -19.5)), V((-11, 38, -19.5))  # his right fist by the mace's head, his left by its end
	if HARE:  # further out, past his belly
		near, far_ = V((17, 46, -25)), V((-17, 36, -25))
	flip = lambda v: V((-v.x, v.y, v.z))
	socket = V((18 + HARE_WIDER * HARE, 55, 5))
	right, left = reach(socket, near, V((1, 0.1, 0.25))), reach(socket, flip(far_), V((1, 0.1, 0.25)))
	HOLDS = {
		"Rabbit Mace": {"upper": right[0], "fore": right[1], "aim": (near - far_).normalized()},
		"Rabbit Grip": {"upper": left[0], "fore": left[1]},
	}
	if HARE:
		HOLDS["Rabbit Mace"] |= {"from": ("Hare Gear", "Hammer"), "top": V((-0.2, 0.9, -0.35))}
	print("HOLDS", {n: {k: k == "from" and v or [round(c, 3) for c in v] for k, v in h.items()} for n, h in HOLDS.items()})
	in_game = walkrig.weapon
	walkrig.weapon = lambda name: in_game(name) | HOLDS.get(name, {})
if WHO == "mauler" and not ALT:
	mouse.BUGS = bpy.app.tempdir  # the refit takes his place in the game (Rafa, 2026-12-28), once its meshes are uploaded; till then his last model stays
if ALT in ("refit", "gunner"):  # the rodents' standard rabbit
	mouse.GAIT = "mauler"
if FINE:  # painted, so every mesh but the eyes is new: they go by BB_mauler_, BB_berserker_ and BB_swordsman_, with a picture each, BB_<name>_Colors
	limbs = [s + n for s, _ in SIDES for n in ("Thigh", "Shin", "Foot", "UpperArm", "Forearm", "Hand", "Eye", "Pupil", "Brow")]
	own = {
		"berserker": ("Head", "RightCuff", "RightBand", "RightAxe", "RightHaft", "LeftCuff", "LeftBand", "LeftAxe", "LeftHaft"),
		"swordsman": ("Head", "Tail", "RightTrim", "RightCuff", "Blade", "Hilt", "LeftTrim", "Shield", "Rim"),
		"mauler": ("BareHead", *EARS[1:], "Cloak", "RightPauldron", "LeftSleeve", "Mace", "Haft"),
		"gunner": ("BareHead", *EARS[1:], "Hat"),
		"hare": ("BareHead", *EARS[1:], *(s + n for s, _ in SIDES for n in ("Cuff", "Wrap"))),
	}[KEY]
	with open(mouse.IDS, encoding="utf8") as f:
		had = dict(l.strip().split(" = ") for l in f if " = " in l)
	MESH_IDS[WHO] = mouse.MESH_IDS = {n: had.get(f"BB_{KEY}_{n}") or (had.get(f"BB_rabbit{WHO}_{n}", "") if n in rabbit_paint.PLAIN else "") for n in ("Body", "Clothes", "Face", "UpperLid", "LowerLid", *limbs, *own)}
	COLORS = had.get(f"BB_{KEY}_Colors", "")
	if HARE:
		mouse.MESH_IDS["Hammer"] = had["BB_weapon_" + HARE_WEAPON[0].replace(" ", "_")]
		mouse.PICTURES = {"Hammer.obj": os.path.join(walkrig.MODELS, "big-bugs-upload", "weapons", "BB_weapon_Colors.png")}
	if GUN:
		with open(os.path.join(walkrig.MODELS, "big-bugs-upload", "guns", "ids.txt"), encoding="utf8") as f:
			mouse.MESH_IDS["Gun"] = dict(l.strip().split(" = ") for l in f if " = " in l)["BB_gun_Lever_Gun"]
		mouse.PICTURES = {"Gun.obj": os.path.join(walkrig.MODELS, "big-bugs-upload", "guns", "BB_gun_Shades.png")}
	waiting = [n for n, i in mouse.MESH_IDS.items() if not i]
	mouse.SKIP, mouse.FRESH = {n.split("_", 2)[2] for n in had}, set()  # (looked up here already)
	mouse.PICTURE = os.path.join(mouse.OUT, "meshes", "Colors.png")
	mouse.UPLOAD = os.path.join(bpy.app.tempdir, "upload")
	mouse.BUGS = os.path.join(walkrig.ROOT, "src", "shared", "Models", "Bugs") if COLORS and not waiting else bpy.app.tempdir  # until all are uploaded the game keeps the last model
mouse.BOTH = FINE  # sleeves, collars and hoods show their insides
if "anims" in sys.argv:  # his new ones, both fists on the mace
	importlib.import_module("hare_anims" if HARE else "mauler_anims").film(mouse, sys.argv[sys.argv.index("anims") + 1:])
elif sys.argv[-1] != "build":
	mouse.film(sys.argv[-1], sys.argv[-2])
else:
	build()
	if FINE:
		folder = os.path.join(walkrig.MODELS, "big-bugs-upload", KEY)
		shutil.rmtree(folder, ignore_errors=True)
		os.makedirs(folder)
		for n in waiting:
			named(shutil.copy(os.path.join(mouse.OUT, "meshes", n + ".obj"), os.path.join(folder, f"BB_{KEY}_{n}.obj")))
		if not COLORS:
			shutil.copy(mouse.PICTURE, os.path.join(folder, f"BB_{KEY}_Colors.png"))
		print("in the game" if COLORS and not waiting else f"not in the game yet: {len(waiting)} meshes{'' if COLORS else ' and a picture'} to upload, in {folder}")
	if ALT and not OWN:  # his head and body are his own
		folder = os.path.join(walkrig.MODELS, "big-bugs-upload", "rabbit-mauler-ears")
		os.makedirs(folder, exist_ok=True)
		for n in EARS:
			shutil.copy(os.path.join(mouse.UPLOAD, f"BB_rabbitmauler_{n}.obj"), folder)
