# The 68 guns for the game (assets/models/guns and gun-chart), each joined into one mesh (and a pump that slides, into one of its own: BB_gun_<name>_Pump), all sharing one little picture of their shades of black.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --factory-startup --python-exit-code 1 -P tools/export-guns.py
# Writes what to upload, BB_gun_<name>.obj and BB_gun_Shades.png, to assets/models/big-bugs-upload/guns/. Once ids.txt is there, a line for each file
# (BB_gun_Carbine = rbxassetid://123), it also writes src/shared/Models/Bugs/Guns.rbxmx, with every gun that has its ID. Their numbers are in
# src/shared/Guns.luau, by the same names. Each is held by the grip, pointing down -Z, its top +Y.
import glob, math, os, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bmesh, bpy
from mathutils import Matrix, Vector as V
import matte
from gunparts import COLORS
from obj_names import named

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
UPLOAD = os.path.join(ROOT, "assets", "models", "big-bugs-upload", "guns")
K = 0.03  # studs to a gun's centimetre: the Carbine is as long as Gear.luau's Gun
PALM = V((-5, 0, -5))  # the middle of the grip
GAME = Matrix(((0, -K, 0, 0), (0, 0, K, 0), (-K, 0, 0, 0), (0, 0, 0, 1))) @ Matrix.Translation(-PALM)
TO_BLENDER = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1))) @ Matrix.Rotation(math.pi, 4, "Y")  # saved turned: the 3D Importer gives an .obj half a turn about Y
SHADES, CELL = list(COLORS), 32  # the picture: 4 x 4 cells, one shade each
file_name = lambda name: "BB_gun_" + name.replace(" ", "_")


def join(gun, deps, pump=False):
	"""Its pieces (or its pump's) as one mesh, in the game's axes and studs, about its own middle; and that middle, from the palm."""
	bm = bmesh.new()
	uv = bm.loops.layers.uv.new("UVMap")
	for o in gun.children:
		if bool(o.get("pump")) != pump:
			continue
		piece = bmesh.new()
		piece.from_mesh(o.evaluated_get(deps).data)
		piece.transform(GAME @ gun.matrix_world.inverted() @ o.matrix_world)
		bmesh.ops.recalc_face_normals(piece, faces=piece.faces)  # all one way, but it can be the wrong one, and the game draws only their fronts
		if piece.calc_volume(signed=True) < 0:
			bmesh.ops.reverse_faces(piece, faces=piece.faces)
		assert all(e.is_manifold for e in piece.edges), f"{gun.name}: {o.name} has a hole in it"
		me = bpy.data.meshes.new("piece")
		piece.to_mesh(me)
		piece.free()
		n = len(bm.faces)
		bm.from_mesh(me)
		bm.faces.ensure_lookup_table()
		shade = SHADES.index(o.data.materials[0].name)
		for f in bm.faces[n:]:
			for l in f.loops:  # inside the shade's cell, clear of its edges
				p = l.vert.co
				l[uv].uv = (shade % 4 + 0.5 + 0.05 * (p.x + p.z)) / 4, (shade // 4 + 0.5 + 0.05 * (p.y + p.x)) / 4
	low, high = (V([pick(v.co[i] for v in bm.verts) for i in range(3)]) for pick in (min, max))
	bm.transform(Matrix.Translation(-(low + high) / 2))
	me = bpy.data.meshes.new(gun.name)
	bm.to_mesh(me)
	bm.free()
	tris = sum(len(p.vertices) - 2 for p in me.polygons)
	assert tris < 20000, gun.name + " is over Roblox's limit"
	assert pump or all(l < 0 < h for l, h in zip(low, high)), gun.name + " isn't round its grip"
	return me, (low + high) / 2, high - low, tris


def save_shades(path):
	im = bpy.data.images.new("shades", 4 * CELL, 4 * CELL)
	px = [0, 0, 0, 1] * (4 * CELL) ** 2
	for i, name in enumerate(SHADES):  # as gunparts.stage makes them, linear to sRGB
		c = 0.0005 if name == "dark" else 0.011 + 0.04 * sum(COLORS[name]) / 3
		c = 12.92 * c if c <= 0.0031308 else 1.055 * c ** (1 / 2.4) - 0.055
		for y in range(i // 4 * CELL, (i // 4 + 1) * CELL):
			for x in range(i % 4 * CELL, (i % 4 + 1) * CELL):
				k = 4 * (y * 4 * CELL + x)
				px[k:k + 3] = c, c, c
	im.pixels = px
	im.filepath_raw, im.file_format = path, "PNG"
	im.save()


def mesh_part(mesh, shades, middle, size, name="Weapon"):  # BugAnim carries a Weapon with the arm, and slides the Pump beside it
	xyz = lambda v: "".join(f"<{t}>{a:.5f}</{t}>" for t, a in zip("XYZ", v))
	turn = "".join(f"<R{i}{j}>{int(i == j)}</R{i}{j}>" for i in range(3) for j in range(3))
	return (f'<Item class="MeshPart"><Properties><string name="Name">{name}</string>'
		'<bool name="Anchored">true</bool><bool name="CanCollide">false</bool><bool name="CanTouch">false</bool><bool name="CastShadow">false</bool>'
		f'<CoordinateFrame name="CFrame">{xyz(middle)}{turn}</CoordinateFrame><Color3uint8 name="Color3uint8">{0xFF1E1E1E}</Color3uint8><token name="Material">{matte.of("Weapon", ())}</token>'
		f'<Content name="MeshId"><url>{mesh}</url></Content><Content name="TextureID"><url>{shades}</url></Content>'
		f'<Vector3 name="InitialSize">{xyz(size)}</Vector3><Vector3 name="size">{xyz(size)}</Vector3></Properties>{matte.paint(shades)}</Item>')


os.makedirs(UPLOAD, exist_ok=True)
save_shades(os.path.join(UPLOAD, "BB_gun_Shades.png"))
made = {}
for blend in sorted(glob.glob(os.path.join(ROOT, "assets", "models", "guns", "*.blend")) + glob.glob(os.path.join(ROOT, "assets", "models", "gun-chart", "*.blend"))):
	bpy.ops.wm.open_mainfile(filepath=blend)
	bpy.context.view_layer.update()
	deps = bpy.context.evaluated_depsgraph_get()
	for name, (me, middle, size, tris) in [(o.name + " Pump" * pump, join(o, deps, pump)) for o in bpy.data.objects if o.type == "EMPTY" for pump in ((False, True) if any(c.get("pump") for c in o.children) else (False,))]:
		assert name not in made, "two guns named " + name
		made[name] = middle, size
		ob = bpy.data.objects.new("export", me)
		bpy.context.scene.collection.objects.link(ob)
		ob.matrix_world = TO_BLENDER
		bpy.ops.object.select_all(action="DESELECT")
		ob.select_set(True)
		bpy.ops.wm.obj_export(filepath=(file := os.path.join(UPLOAD, file_name(name) + ".obj")), export_selected_objects=True, export_materials=False, export_triangulated_mesh=True)
		named(file)
		print(f"GUN {name}: {tris} triangles, {size.z:.2f} studs long")
PUMPED = {n[:-5] for n in made if n.endswith(" Pump")}
assert len(made) - len(PUMPED) == 68, len(made)

ids_file = os.path.join(UPLOAD, "ids.txt")
if os.path.exists(ids_file):
	with open(ids_file, encoding="utf8") as f:
		ids = dict(l.strip().split(" = ") for l in f if " = " in l)
	strange = set(ids) - {file_name(n) for n in (*made, "Shades")}
	assert not strange, f"ids.txt names no such file: {strange}"
	ready = [n for n in made if not n.endswith(" Pump") and file_name(n) in ids and (n not in PUMPED or file_name(n + " Pump") in ids)]
	part = lambda n, name="Weapon": mesh_part(ids[file_name(n)], ids.get("BB_gun_Shades", ""), *made[n], name)
	with open(os.path.join(ROOT, "src", "shared", "Models", "Bugs", "Guns.rbxmx"), "w", encoding="utf8", newline="\n") as f:
		f.write('<roblox version="4">\n<Item class="Model"><Properties><string name="Name">Guns</string></Properties>\n' + "".join(
			f'<Item class="Model"><Properties><string name="Name">{n}</string></Properties>{part(n)}{part(n + " Pump", "Pump") if n in PUMPED else ""}</Item>\n' for n in ready) + "</Item>\n</roblox>\n")
	print("GUNS in the game's file:", len(ready), "of", len(made) - len(PUMPED), "- waiting for", [n for n in made if file_name(n) not in ids], "" if "BB_gun_Shades" in ids else "and the shades")
