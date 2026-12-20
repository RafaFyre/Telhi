# Shared by the big bugs' build scripts (build-beetle.py): molded meshes, balls, the .rbxmx and the four views.
# A molded piece is a distance function of (x, y, z) arrays, below 0 inside it; blend() runs shapes together like clay.
# Roblox space, as in build-ant.py: it stands on y = 0 facing -Z; its right is +X.
import collections, math, os
import bmesh, bpy, numpy as np, openvdb
from mathutils import Matrix, Vector as V

W, H = 640, 720
VIEWS = [0, math.pi / 2, math.pi / 5, math.pi]  # the camera's turn about it: front, left, three-quarter, back
root = {"name": "Bug", "kind": "model", "kids": []}
parts = []
molds = {}  # name -> (verts about their middle, faces, middle, size)


# --- distance functions
def blend(a, b, k):  # both, run together over k studs
	return np.minimum(a, b) - np.maximum(k - abs(a - b), 0) ** 2 / (4 * k)


def cut(a, b, k):  # only where both are, the edge between them rounded over k studs
	return -blend(-a, -b, k)


def egg(p, at, r):  # an ellipsoid; r: its half sizes
	q = [(c - a) / s for c, a, s in zip(p, at, r)]
	k0 = np.sqrt(sum(c * c for c in q))
	k1 = np.sqrt(sum((c / s) ** 2 for c, s in zip(q, r)))
	return k0 * (k0 - 1) / np.maximum(k1, 1e-6)


def limb(p, a, b, ra, rb):  # a rod from a to b, ra thick (its radius) at a and rb at b, round at both ends
	ab = [j - i for i, j in zip(a, b)]
	q = [c - i for c, i in zip(p, a)]
	t = np.clip(sum(c * d for c, d in zip(q, ab)) / sum(d * d for d in ab), 0, 1)
	return np.sqrt(sum((c - d * t) ** 2 for c, d in zip(q, ab))) - (ra + (rb - ra) * t)


def slab(p, at, half, r):  # a box with its edges rounded by r
	q = [abs(c - a) - (h - r) for c, a, h in zip(p, at, half)]
	return np.sqrt(sum(np.maximum(c, 0) ** 2 for c in q)) + np.minimum(np.maximum(np.maximum(q[0], q[1]), q[2]), 0) - r


def true(f, step):  # makes f a distance near its surface, so it can be grown or shrunk evenly
	return f / np.maximum(np.sqrt(sum(g * g for g in np.gradient(f, step))), 0.3)


def hand(p, y, size, thumb, curl):
	# Hangs from y, its palm to +Z: a palm, three fingers and a thumb to the thumb side (1 or -1), two segments each.
	# size: the palm's width; curl: each joint's bend (0.25 slack, 1.6 a fist).
	d = slab(p, (0, y - size * 0.45, 0), (size * 0.5, size * 0.5, size * 0.27), size * 0.22)

	def digit(a, way, r, length, bend):
		f = None
		for i in (1, 2):
			t = bend * i
			b = tuple(c + length * w for c, w in zip(a, (way[0] * math.cos(t), way[1] * math.cos(t), math.sin(t))))
			s = limb(p, a, b, r * (1.08 - i * 0.08), r * (1 - i * 0.08))
			f = s if f is None else np.minimum(f, s)
			a = b
		return f

	fingers = [digit((i * size * 0.34, y - size * 0.8, 0), (i * 0.1, -1), size * 0.165, size * (0.36 if i == 0 else 0.32), curl) for i in (-1, 0, 1)]
	d = blend(d, np.minimum.reduce(fingers), size * 0.12)  # the fingers run into the palm, not into each other
	return blend(d, digit((thumb * size * 0.4, y - size * 0.3, 0), (thumb * 0.68, -0.73), size * 0.16, size * 0.32, curl * 0.7), size * 0.16)


def mold(name, low, high, step, f, tris=2500):  # meshes f (called with the points and the step) inside the box low..high
	low, high = np.array(low, float), np.array(high, float)
	field = f(np.meshgrid(*[np.arange(a, b + step, step) for a, b in zip(low, high)], indexing="ij"), step)
	edge = min(s.min() for i in range(3) for s in (np.take(field, 0, i), np.take(field, -1, i)))
	assert edge > 0, (name, "touches its box")
	grid = openvdb.FloatGrid(1.0)
	grid.copyFromArray(np.clip(field, -1, 1).astype(np.float32))
	points, quads = grid.convertToQuads(0.0)
	me = bpy.data.meshes.new(name)
	me.from_pydata((points * step + low).tolist(), [], quads.tolist())
	ob = bpy.data.objects.new(name, me)
	bpy.context.scene.collection.objects.link(ob)
	if len(quads) * 2 > tris:
		m = ob.modifiers.new("Fewer", "DECIMATE")
		m.ratio = tris / (len(quads) * 2)
	bm = bmesh.new()
	bm.from_object(ob, bpy.context.evaluated_depsgraph_get())
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
	verts, faces = [v.co.copy() for v in bm.verts], [[v.index for v in f.verts] for f in bm.faces]
	seen, pieces = set(), 0
	for v in bm.verts:
		if v not in seen:
			pieces += 1
			stack = [v]
			seen.add(v)
			while stack:
				for e in stack.pop().link_edges:
					for o in e.verts:
						if o not in seen:
							seen.add(o)
							stack.append(o)
	bm.free()
	bpy.data.objects.remove(ob)
	edges = collections.Counter(frozenset(e) for f in faces for e in zip(f, f[1:] + f[:1]))
	assert all(c == 2 for c in edges.values()), (name, "isn't closed all round")
	lo, hi = (V([g(v[i] for v in verts) for i in range(3)]) for g in (min, max))
	mid = (lo + hi) / 2
	molds[name] = ([v - mid for v in verts], faces, mid, hi - lo)
	print("molded", name, sum(len(f) - 2 for f in faces), "triangles,", pieces, "piece(s)")


# --- parts
def group(name):
	g = {"name": name, "kind": "model", "kids": []}
	root["kids"].append(g)
	return g


def part(name, kind, cf, size, color, parent):
	p = {"name": name, "kind": kind, "cf": cf, "size": V(size), "color": color, "kids": []}
	parent["kids"].append(p)
	parts.append(p)
	return p


def ball(name, at, size, color, parent=root, rot=None):
	return part(name, "ball", Matrix.Translation(V(at)) @ (rot or Matrix()), (size,) * 3 if isinstance(size, (int, float)) else size, color, parent)


def molded(name, piece, color, parent=root, frame=None):  # frame: where the mold's own origin goes
	p = part(name, "mesh", (frame or Matrix()) @ Matrix.Translation(molds[piece][2]), molds[piece][3], color, parent)
	p["piece"] = piece
	return p


def hang(a, b):  # the frame at a whose -Y points at b, its X as near the world's as can be
	y = (V(a) - V(b)).normalized()
	x = (V((1, 0, 0)) - y * y.x).normalized()
	return Matrix.Translation(V(a)) @ Matrix((x, y, x.cross(y))).transposed().to_4x4()


def xml(it, ids):
	if it["kind"] == "model":
		e = f'<Item class="Model"><Properties><string name="Name">{it["name"]}</string></Properties>'
	else:
		R, c, mesh = it["cf"].to_3x3(), it["color"], it["kind"] == "mesh"
		if mesh:  # the 3D Importer gives an .obj half a turn about Y: turn it back
			R = R @ Matrix.Diagonal((-1, 1, -1))
		cf = "".join(f"<{t}>{v:.6f}</{t}>" for t, v in zip("XYZ", it["cf"].translation)) + "".join(f"<R{i}{j}>{R[i][j]:.7f}</R{i}{j}>" for i in range(3) for j in range(3))
		size = "".join(f"<{t}>{v:.5f}</{t}>" for t, v in zip("XYZ", it["size"]))
		e = (f'<Item class="{"MeshPart" if mesh else "Part"}"><Properties><string name="Name">{it["name"]}</string>'
			'<bool name="Anchored">true</bool><bool name="CanCollide">false</bool><bool name="CanTouch">false</bool><bool name="CastShadow">false</bool>'
			f'<CoordinateFrame name="CFrame">{cf}</CoordinateFrame><Color3uint8 name="Color3uint8">{0xFF000000 | c[0] << 16 | c[1] << 8 | c[2]}</Color3uint8>'
			'<token name="Material">272</token><token name="TopSurface">0</token><token name="BottomSurface">0</token>'
			+ (f'<Content name="MeshId"><url>{ids[it["piece"]]}</url></Content><Vector3 name="InitialSize">{size}</Vector3>' if mesh else '<token name="shape">1</token>')
			+ f'<Vector3 name="size">{size}</Vector3></Properties>')
		if not mesh:  # a sphere mesh, so it can be an ellipsoid
			e += '<Item class="SpecialMesh"><Properties><string name="Name">Mesh</string><token name="MeshType">3</token></Properties></Item>'
	return e + "".join(xml(k, ids) for k in it["kids"]) + "</Item>\n"


def save(name, counts, tall, ids):
	# Checks the parts, then writes assets/models/<name>/: meshes/<piece>.obj, sheet.png and, once ids has every
	# piece's MeshId, <Name>.rbxmx.
	names = [p["name"] for p in parts]
	for n, count in counts.items():
		assert names.count(n) == count, (n, names.count(n))
	assert all(abs(p["cf"].to_3x3().determinant() - 1) < 1e-4 for p in parts), "a rotation, never mirrored"
	assert abs(min((p["cf"] @ v).y for p in parts if p["kind"] == "mesh" for v in molds[p["piece"]][0])) < 0.03, "stands on the ground"
	assert set(ids) == set(molds) == {p["piece"] for p in parts if p["kind"] == "mesh"}
	out = os.path.dirname(os.path.abspath(__file__))
	os.makedirs(os.path.join(out, "meshes"), exist_ok=True)
	root["name"] = name
	if all(ids.values()):
		with open(os.path.join(out, name + ".rbxmx"), "w", encoding="utf8") as f:
			f.write('<roblox version="4">\n' + xml(root, ids) + "</roblox>\n")
	else:
		print(name + ".rbxmx not written: MESH_IDS isn't filled")

	scene = bpy.context.scene
	to_blender = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))  # (x, y, z) -> (x, -z, y)
	meshes = {}
	for piece, (verts, faces, _, _) in molds.items():
		me = meshes[piece] = bpy.data.meshes.new(piece)
		me.from_pydata(verts, [], faces)
		me.shade_smooth()
		me.set_sharp_from_angle(angle=0.9)
		ob = bpy.data.objects.new(piece, me)
		scene.collection.objects.link(ob)
		ob.matrix_world = to_blender
		bpy.ops.object.select_all(action="DESELECT")
		ob.select_set(True)
		bpy.ops.wm.obj_export(filepath=os.path.join(out, "meshes", piece + ".obj"), export_selected_objects=True, export_materials=False, export_triangulated_mesh=True)
		bpy.data.objects.remove(ob)
	for p in parts:
		if p["kind"] == "mesh":
			ob = bpy.data.objects.new(p["name"], meshes[p["piece"]])
			scene.collection.objects.link(ob)
			ob.matrix_world = to_blender @ p["cf"]
		else:
			bpy.ops.mesh.primitive_uv_sphere_add(radius=0.5, segments=40, ring_count=20)
			ob = bpy.context.view_layer.objects.active
			ob.data.shade_smooth()
			ob.matrix_world = to_blender @ p["cf"] @ Matrix.Diagonal((*p["size"], 1))
		ob.color = (*[(c / 255 / 12.92 if c <= 10 else ((c / 255 + 0.055) / 1.055) ** 2.4) for c in p["color"]], 1)
	scene.render.engine = "BLENDER_WORKBENCH"
	sh = scene.display.shading
	sh.light, sh.color_type, sh.show_cavity, sh.cavity_type, sh.show_specular_highlight = "STUDIO", "OBJECT", True, "BOTH", False
	scene.display.render_aa = "16"
	scene.world = bpy.data.worlds.new("World")
	scene.world.color = (0.72, 0.7, 0.66)
	scene.render.resolution_x, scene.render.resolution_y = W, H
	scene.view_settings.view_transform, scene.view_settings.exposure = "Standard", 0.9
	cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
	cam.data.type, cam.data.ortho_scale, cam.data.clip_end = "ORTHO", tall * 1.12, 200
	scene.collection.objects.link(cam)
	scene.camera = cam
	scene.render.filepath = os.path.join(bpy.app.tempdir, "view.png")
	row = []
	for yaw in VIEWS:
		cam.matrix_world = Matrix.Translation((0, 0, tall / 2)) @ Matrix.Rotation(yaw + math.pi, 4, "Z") @ Matrix.Translation((0, -50, 0)) @ Matrix.Rotation(math.pi / 2, 4, "X")
		bpy.ops.render.render(write_still=True)
		img = bpy.data.images.load(scene.render.filepath)
		row.append(np.array(img.pixels[:], dtype=np.float32).reshape(H, W, 4))
		bpy.data.images.remove(img)
	sheet = bpy.data.images.new("Sheet", W * len(row), H)
	sheet.pixels = np.concatenate(row, axis=1).ravel()
	sheet.filepath_raw, sheet.file_format = os.path.join(out, "sheet.png"), "PNG"
	sheet.save()
	print("built", name, len(parts), "parts ->", out)


bpy.ops.wm.read_factory_settings(use_empty=True)
