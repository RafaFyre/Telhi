# The weapons Rafa approved 2026-12-26 (assets/models/weapons, tools/build-guns.py), each joined into one mesh, all sharing one little picture of their colors.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --factory-startup --python-exit-code 1 -P tools/export-weapons.py [-- 500|250]
# With 500 or 250: the set with at most that many triangles each (build-guns.py weapons500, weapons250), to weapons500/ or weapons250/, as BB_weapon_<name>_500.obj.
# Writes what to upload, BB_weapon_<name>.obj and BB_weapon_Colors.png, to assets/models/big-bugs-upload/weapons/, and places.json: where each mesh's
# middle is from the palm and how big it is, in studs, which its MeshPart needs. Axes as tools/export-guns.py: held at the origin, pointing down -Z, its top +Y.
import json, math, os

import bmesh, bpy
from mathutils import Matrix, Vector as V
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from obj_names import named

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MODELS = os.path.join(ROOT, "assets", "models")
LEVEL = sys.argv[-1] if sys.argv[-1] in ("500", "250") else ""
LIMIT = int(LEVEL or 1000)
UPLOAD = os.path.join(MODELS, "big-bugs-upload", "weapons" + LEVEL)
NAMES = ["Kanabo", "Great Kanabo", "Jishin Kanabo", "Fork", "Knife", "Masher", "Super Masher", "Miter", "Straight Hammer", "Sledge Hammer", "Storm Axe", "Razor", "Razor Sword", "Razor Dagger", "Scythe", "Heavy MG", "Butcher Knife", "Long Sword", "Elephant Gun"]
SCALE = 0.0225  # studs to a centimetre: the black Sword would be as long as Gear.luau's
SPECIAL = {"Heavy MG": (0.03, V((0, 0, -7)))}  # its scale (the guns') and the middle of its grip
GLOW = "storm"  # a mesh of its own, <name>_Glow, to be made of Neon
CELL = 32  # the picture: 4 x 4 cells, one color each
TO_BLENDER = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1))) @ Matrix.Rotation(math.pi, 4, "Y")  # saved turned: the 3D Importer gives an .obj half a turn about Y


def outward(piece, name, wound):
	"""Turns a piece's faces out: the game draws only their fronts."""
	if all(e.is_manifold for e in piece.edges):
		bmesh.ops.recalc_face_normals(piece, faces=piece.faces)
		if piece.calc_volume(signed=True) < 0:
			bmesh.ops.reverse_faces(piece, faces=piece.faces)
		return
	left = set(piece.faces)  # open underneath, where it stands on another piece: studs, teeth and wraps
	while left:
		island, todo = [], [left.pop()]
		while todo:
			f = todo.pop()
			island.append(f)
			for e in f.edges:
				for g in e.link_faces:
					if g in left:
						left.remove(g)
						todo.append(g)
		points = {v for f in island for v in f.verts}
		mid = sum((v.co for v in points), V()) / len(points)
		if wound:  # round the handle
			out = sum(f.calc_area() * f.normal.dot(V((0, *(f.calc_center_median() - mid).yz))) for f in island)
		else:
			out = sum(f.calc_area() * f.normal.dot(f.calc_center_median() - mid) for f in island)
		assert abs(out) > 1e-6, name + ": can't tell its outside"
		if out < 0:
			bmesh.ops.reverse_faces(piece, faces=island)


def join(gun, pieces, deps, colors):
	"""Pieces as one mesh, in the game's axes and studs, about its own middle; and that middle, from the palm."""
	k, palm = SPECIAL.get(gun.name, (SCALE, V()))
	game = Matrix(((0, -k, 0, 0), (0, 0, k, 0), (-k, 0, 0, 0), (0, 0, 0, 1))) @ Matrix.Translation(-palm)
	bm = bmesh.new()
	uv = bm.loops.layers.uv.new("UVMap")
	for o in pieces:
		piece = bmesh.new()
		piece.from_mesh(o.evaluated_get(deps).data)
		piece.transform(gun.matrix_world.inverted() @ o.matrix_world)
		piece.normal_update()
		outward(piece, f"{gun.name}: {o.name}", o.data.name.startswith("thread"))
		piece.transform(game)
		me = bpy.data.meshes.new("piece")
		piece.to_mesh(me)
		piece.free()
		n = len(bm.faces)
		bm.from_mesh(me)
		bm.faces.ensure_lookup_table()
		cell = colors.index(o.data.materials[0].name)
		for f in bm.faces[n:]:
			for l in f.loops:  # inside the color's cell, clear of its edges
				p = l.vert.co
				l[uv].uv = (cell % 4 + 0.5 + 0.05 * (p.x + p.z)) / 4, (cell // 4 + 0.5 + 0.05 * (p.y + p.x)) / 4
	low, high = (V([pick(v.co[i] for v in bm.verts) for i in range(3)]) for pick in (min, max))
	bm.transform(Matrix.Translation(-(low + high) / 2))
	me = bpy.data.meshes.new(gun.name)
	bm.to_mesh(me)
	bm.free()
	tris = sum(len(p.vertices) - 2 for p in me.polygons)
	assert tris <= LIMIT, f"{gun.name} is over {LIMIT} triangles: {tris}"
	return me, (low + high) / 2, high - low, tris


def save_colors(path, colors):
	im = bpy.data.images.new("colors", 4 * CELL, 4 * CELL)
	px = [0, 0, 0, 1] * (4 * CELL) ** 2
	for i, name in enumerate(colors):
		c = bpy.data.materials[name].node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value[:3]
		c = [12.92 * v if v <= 0.0031308 else 1.055 * v ** (1 / 2.4) - 0.055 for v in c]  # linear to sRGB
		for y in range(i // 4 * CELL, (i // 4 + 1) * CELL):
			for x in range(i % 4 * CELL, (i % 4 + 1) * CELL):
				k = 4 * (y * 4 * CELL + x)
				px[k:k + 3] = c
	im.pixels = px
	im.filepath_raw, im.file_format = path, "PNG"
	im.save()


os.makedirs(UPLOAD, exist_ok=True)
bpy.ops.wm.open_mainfile(filepath=os.path.join(MODELS, "weapons" + LEVEL, f"Weapons{LEVEL}.blend"))
bpy.context.view_layer.update()
deps = bpy.context.evaluated_depsgraph_get()
guns = [bpy.data.objects[n] for n in NAMES]
colors = sorted({o.data.materials[0].name for g in guns for o in g.children})
assert len(colors) <= 16, colors
save_colors(os.path.join(UPLOAD, "BB_weapon_Colors.png"), colors)
places, meshes = {}, []
for g in guns:
	glow = [o for o in g.children if o.data.materials[0].name == GLOW]
	for name, pieces in ((g.name, [o for o in g.children if o not in glow]), (g.name + " Glow", glow)):
		if pieces:
			meshes.append((name, *join(g, pieces, deps, colors)))
for name, me, middle, size, tris in meshes:
	places[name] = {"middle": [round(v, 5) for v in middle], "size": [round(v, 5) for v in size]}
	ob = bpy.data.objects.new("export", me)
	bpy.context.scene.collection.objects.link(ob)
	ob.matrix_world = TO_BLENDER
	bpy.ops.object.select_all(action="DESELECT")
	ob.select_set(True)
	bpy.ops.wm.obj_export(filepath=(file := os.path.join(UPLOAD, "BB_weapon_" + name.replace(" ", "_") + (LEVEL and "_" + LEVEL) + ".obj")), export_selected_objects=True, export_materials=False, export_triangulated_mesh=True)
	named(file)
	print(f"WEAPON {name}: {tris} triangles, {size.z:.2f} studs long, {size.y:.2f} tall, {size.x:.2f} wide")
with open(os.path.join(UPLOAD, "places.json"), "w", encoding="utf8", newline="\n") as f:
	json.dump(places, f, indent="\t")
