# Four ways to tell the teams apart, on the Ant and the Ant Major as build-ant-clothes.py dresses them: dyed helmets, dyed scarfs, arm bands, a small flag on the back.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --factory-startup --python-exit-code 1 -P tools/render-team-marks.py
#   (add -- sheet or -- back to make only that one: the two can run side by side)
#   ->  assets/models/team-marks/sheet.png and back.png: a row for each mark; blue Ant, red Ant, blue Major, red Major. Only pictures: nothing in the game changes.
import math, os, sys
import bmesh, bpy, numpy
from mathutils import Matrix, Vector as V

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "models", "team-marks")
os.makedirs(OUT, exist_ok=True)
TEAMS = {"blue": (40, 90, 220), "red": (190, 30, 30)}  # Config.Flags
CELL, SIZE = 32, 700

# --- the two of them, dressed: build-ant-clothes.py without its files and views
c = {"__file__": os.path.join(ROOT, "tools", "build-ant-clothes.py"), "__name__": "part", "pictures": {}}
with open(c["__file__"], encoding="utf8") as f:
	source = f.read()
for start, end in (("\npictures = {}\n", "# --- who wears what"), ("\ndef place(", "# --- the views"), ("\nscene.render.resolution_x", None)):
	assert start in source and (end is None or end in source), start
	source = source[:source.index(start)] + "\n" + (source[source.index(end):] if end else "")


def dyed(big, swap):  # a set's picture of its colors, some of them swapped
	px = numpy.zeros((4 * CELL, 4 * CELL, 4), numpy.float32)
	px[..., 3] = 1
	left = dict(swap)
	for i, color in enumerate(c["colors"][big]):
		now = tuple(round(255 * c["srgb"](v)) for v in color[:3])
		now = left.pop(now, now)
		px[i // 4 * CELL:(i // 4 + 1) * CELL, i % 4 * CELL:(i % 4 + 1) * CELL, :3] = [v / 255 for v in now]
	image = bpy.data.images.new("colors", 4 * CELL, 4 * CELL)
	image.pixels = px.ravel()
	image.pack()
	return image, left


exec(source.replace("\n# --- who wears what", "\npictures = {big: bpy.data.images.new('colors', 8, 8) for big in SETS}\n# --- who wears what"), c)
sew, scene, objects = c["sew"], c["scene"], c["objects"]
OLIVE, RIM, CLOTH, LEATHER, STEEL = (sew[n] for n in ("OLIVE", "RIM", "CLOTH", "LEATHER", "STEEL"))
shade = lambda color, k: tuple(round(v * k) for v in color)

# --- what is new: bands and flags. (whose, mark, object, place, its color or None for the team's)
extras = []


def add(who, mark, me, cf=Matrix(), color=None):
	ob = bpy.data.objects.new(mark, me)
	scene.collection.objects.link(ob)
	me.materials.clear()
	me.materials.append(c["material"](color or (255, 255, 255)))
	extras.append((who, mark, ob, cf, color))


for who in ("Ant", "Ant Major"):  # the game's own (they won, 2026-12-27)
	for cf, size in c["bands"][who].values():
		bpy.ops.mesh.primitive_cylinder_add(radius=0.5, depth=1, vertices=24)
		me = bpy.context.object.data
		bpy.data.objects.remove(bpy.context.object)
		add(who, "bands", me, cf @ Matrix.Diagonal((*size, 1)) @ Matrix.Rotation(math.pi / 2, 4, "Y"))


def stick(who, a, b, r, color):
	way = b - a
	bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=way.length, vertices=10)
	me = bpy.context.object.data
	bpy.data.objects.remove(bpy.context.object)
	add(who, "flag", me, Matrix.Translation((a + b) / 2) @ V((0, 0, 1)).rotation_difference(way).to_matrix().to_4x4(), color)


def flag(who, low, high, top, r, wide, tall):  # a pole held to his back at `low` and `high`, up to `top`; its cloth flies out to the side, so it shows from ahead and behind
	up = (top - low).normalized()
	stick(who, low - up * r * 3, top, r, STEEL)
	for at in (low, high):
		stick(who, at - up * r * 2.5, at + up * r * 2.5, r * 2, LEATHER)
		stick(who, at, at + V((0, 0, -r * 7)), r * 1.6, LEATHER)  # the peg into his clothes
	out, side, n = V((0.99, 0, 0.14)), V((0.14, 0, -0.99)), 10
	verts, faces = [], []
	for thick in (-0.5, 0.5):
		for i in range(n + 1):
			for j in (0, 1):
				verts.append(top - up * (r * 2 + j * tall) + out * wide * i / n + side * (math.sin(i / n * 6) * wide * 0.07 * min(1, i / 3) + thick * r * 0.6) - V((0, 0.12 * wide * (i / n) ** 2, 0)))
	m = 2 * (n + 1)
	for i in range(n):
		q = [2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2]
		faces += [q, [v + m for v in reversed(q)], [q[0], q[3], q[3] + m, q[0] + m], [q[2], q[1], q[1] + m, q[2] + m]]
	faces.append([m - 2, m - 1, 2 * m - 1, 2 * m - 2])
	me = bpy.data.meshes.new("cloth")
	me.from_pydata(verts, [], faces)
	bm = bmesh.new()
	bm.from_mesh(me)
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
	bm.to_mesh(me)
	bm.free()
	add(who, "flag", me)


back = sew["trunk"]
flag("Ant", back(165, 1.75, 0.12), back(165, 2.2, 0.12), V((0.42, 5.0, 1.0)), 0.035, 1.0, 0.75)
back = c["trunk"]
flag("Ant Major", back(160, 3.3, 0.55), back(160, 4.3, 0.55), V((1.3, 8.9, 2.3)), 0.07, 2.0, 1.5)

# --- the views
sh = scene.display.shading
sh.show_specular_highlight = False  # the game's are matte
scene.render.resolution_x = scene.render.resolution_y = SIZE
scene.view_settings.exposure = 1
VIEW = {"Ant": ((2.2, 4.7), (2.65, 5.6)), "Ant Major": ((3.2, 7.0), (4.6, 9.6))}  # the height it looks at, how much it shows; the same with a flag
scene.render.filepath = os.path.join(bpy.app.tempdir, "mark.png")
SWAPS = {"helmets": lambda t: {OLIVE: t, RIM: shade(t, 0.55)}, "scarfs": lambda t: {CLOTH: t}, "bands": lambda t: {}, "flag": lambda t: {}}
for file, yaw in (("sheet", -math.pi / 5), ("back", math.pi + math.pi / 5)):
	if "--" in sys.argv and file not in sys.argv:
		continue
	rows = []
	for mark, swap in SWAPS.items():
		row = []
		for who, view in VIEW.items():
			height, wide = view[mark == "flag"]
			for team in TEAMS.values():
				lost = []
				for big in (False, True):
					image, left = dyed(big, swap(team))
					c["paint"][big].node_tree.nodes.active.image = image
					lost.append(set(left))
				assert not lost[0] & lost[1], "a color to dye is on neither picture"
				turn = c["TO_BLENDER"] @ Matrix.Rotation(yaw, 4, "Y")
				for name, ob, cf in objects:
					ob.hide_render, ob.matrix_world = name != who, turn @ cf
				for name, m, ob, cf, color in extras:
					ob.hide_render, ob.matrix_world = name != who or m != mark, turn @ cf
					if not color:
						ob.data.materials[0].diffuse_color = c["linear"](team)
				c["cam"].data.ortho_scale = wide
				c["cam"].matrix_world = Matrix.Translation(c["TO_BLENDER"] @ V((0, height, 0))) @ Matrix.Rotation(math.pi, 4, "Z") @ Matrix.Translation((0, -50, 0)) @ Matrix.Rotation(math.pi / 2, 4, "X")
				bpy.ops.render.render(write_still=True)
				img = bpy.data.images.load(scene.render.filepath)
				row.append(numpy.array(img.pixels[:], dtype=numpy.float32).reshape(SIZE, SIZE, 4))
				bpy.data.images.remove(img)
		rows.insert(0, numpy.concatenate(row, 1))
	px = numpy.concatenate(rows, 0)
	img = bpy.data.images.new("sheet", px.shape[1], px.shape[0])
	img.pixels = px.ravel()
	img.filepath_raw, img.file_format = os.path.join(OUT, file + ".png"), "PNG"
	img.save()
