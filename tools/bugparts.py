# Shared by the big bugs' build scripts (build-beetle.py, build-bumblebee.py, build-bee.py, build-ant-major.py): molded meshes, balls, rods, the .rbxmx and the four views.
# A molded piece is a distance function of (x, y, z) arrays, below 0 inside it; blend() runs shapes together like clay.
# Roblox space, as in build-ant.py: it stands on y = 0 facing -Z; its right is +X.
import collections, math, os
import bmesh, bpy, numpy as np, openvdb
from mathutils import Matrix, Vector as V
import matte
from obj_names import named

W, H = 640, 720
MODELS = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "models")
VIEWS = [0, math.pi / 2, math.pi / 5, math.pi]  # the camera's turn about it: front, left, three-quarter, back
root = {"name": "Bug", "kind": "model", "kids": []}
parts = []  # a part's "clear", if it has one, is its Transparency
molds = {}  # name -> (verts about their middle, faces, middle, size)
soft = {}  # name -> the way each of its verts is lit from, for a mold shaded softer than its shape (build-rodents.py's fur)
painted = {}  # name -> (its picture: rows from the bottom up of (r, g, b, a) 0..1, where on it a point of the mold goes: (u, v) 0..1, its uploaded TextureID or ""). Clear where the part's Color shows. No picture (None): the builder saves and shows it itself, and gives every face corner's (u, v), in order (which may go with a picture too)
tiled = set()  # painted pieces whose picture repeats: where on it goes past 1
crisp = set()  # pieces whose corners stay sharp from a smaller angle: plates
even = {"Body"}  # the pieces the game needn't turn back (see xml): they look the same after half a turn about Y, or their .obj is saved turned, as the Body's is: BugAnim reads its axes
JOINTED = {"Arm", "WeaponArm", "Forearm", "WeaponForearm", "Right Eyelid", "Left Eyelid"}  # molded parts that turn where their mold's own origin is: it gets an Attachment, Joint, for BugAnim and BugFace
SHARED_IDS = {"Ball": "rbxassetid://91696357732872", "Rod": "rbxassetid://120943357475213"}  # the MeshIds of the two meshes every bug uses: upload them once


# --- distance functions
def blend(a, b, k):  # both, run together over k studs
	return np.minimum(a, b) - np.maximum(k - abs(a - b), 0) ** 2 / (4 * k)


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


def hand(p, y, size, thumb, curl, across=(-1, 0, 1), thick=0.165):
	# Hangs from y, its palm to +Z: a palm, three fingers and a thumb to the thumb side (1 or -1), two segments each.
	# size: the palm's width; curl: each joint's bend (0.25 slack, 1.6 a fist).
	# across: where each finger is, -1 to 1 over the palm; thick: a finger's radius, in palms.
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

	fingers = [digit((i * size * 0.34, y - size * 0.8, 0), (i * 0.1, -1), size * thick, size * (0.36 if i == 0 else 0.32), curl) for i in across]
	d = blend(d, np.minimum.reduce(fingers), size * 0.12)  # the fingers run into the palm, not into each other
	return blend(d, digit((thumb * size * 0.4, y - size * 0.3, 0), (thumb * 0.68, -0.73), size * 0.16, size * 0.32, curl * 0.7), size * 0.16)


def keep(name, verts, faces):
	lo, hi = (V([g(v[i] for v in verts) for i in range(3)]) for g in (min, max))
	mid = (lo + hi) / 2
	molds[name] = ([v - mid for v in verts], faces, mid, hi - lo)


def mold(name, low, high, step, f, tris, smooth=0):  # meshes f (called with the points and the step) inside the box low..high
	low, high = np.array(low, float), np.array(high, float)
	field = f(np.meshgrid(*[np.arange(a, b + step, step) for a, b in zip(low, high)], indexing="ij"), step)
	assert min(s.min() for i in range(3) for s in (np.take(field, 0, i), np.take(field, -1, i))) > 0, (name, "touches its box")
	grid = openvdb.FloatGrid(1.0)
	grid.copyFromArray(np.clip(field, -1, 1).astype(np.float32))
	points, quads = grid.convertToQuads(0.0)
	cut(name, (points * step + low).tolist(), quads.tolist(), tris, smooth)


def cut(name, verts, faces, tris, smooth=0):  # keeps a closed mesh, cut down to about this many triangles
	have = sum(len(f) - 2 for f in faces)
	me = bpy.data.meshes.new(name)
	me.from_pydata(verts, [], faces)
	ob = bpy.data.objects.new(name, me)
	bpy.context.scene.collection.objects.link(ob)
	m = ob.modifiers.new("Smooth", "SMOOTH")  # irons out the grid it was cut from
	m.factor, m.iterations = 0.5, smooth
	if have > tris:
		m = ob.modifiers.new("Fewer", "DECIMATE")
		m.ratio = tris / have
	bm = bmesh.new()
	bm.from_object(ob, bpy.context.evaluated_depsgraph_get())
	bpy.data.objects.remove(ob)
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
	verts, faces = [v.co.copy() for v in bm.verts], [[v.index for v in f.verts] for f in bm.faces]
	bm.free()
	edges = collections.Counter(frozenset(e) for f in faces for e in zip(f, f[1:] + f[:1]))
	assert all(c == 2 for c in edges.values()), (name, "isn't closed all round")
	keep(name, verts, faces)
	print("molded", name, sum(len(f) - 2 for f in faces), "triangles")


def load(path, origin):  # another model's .obj (a path under assets/models): its verts, measured from origin, and faces
	verts, faces = [], []
	with open(os.path.join(MODELS, path)) as f:
		for t in map(str.split, f):
			if t and t[0] == "v":
				verts.append(V([float(c) for c in t[1:4]]) - V(origin))
			elif t and t[0] == "f":
				faces.append([int(c.split("/")[0]) - 1 for c in t[1:]])
	return verts, faces


# --- the shapes the big bugs share
def line(points, y):  # a smooth curve through the points, at heights y
	h, v = np.array(points, float).T
	slope = np.gradient(v, h)
	i = np.clip(np.searchsorted(h, y) - 1, 0, len(h) - 2)
	gap = h[i + 1] - h[i]
	t = np.clip((y - h[i]) / gap, 0, 1)
	return (1 + 2 * t) * (1 - t) ** 2 * v[i] + t * (1 - t) ** 2 * gap * slope[i] + t * t * (3 - 2 * t) * v[i + 1] - t * t * (1 - t) * gap * slope[i + 1]


def torso(wide_line, front_line, back_line, top, shoulders, hips, bottom):  # each line: (height, value), bottom to top; wide: half its width
	def f(p, step):
		x, y, z = p
		up, down = np.clip((y - shoulders) / (top - shoulders), 0, 1), np.clip((hips - y) / (hips - bottom), 0, 1)
		wide = line(wide_line, y) * np.maximum((1 - up ** 2.1) ** (1 / 2.1) * np.sqrt(1 - down ** 2), 0.02)  # a dome on top, a round bottom
		front, back = line(front_line, y), line(back_line, y)
		deep = np.maximum((back - front) / 2, 0.02)
		d = ((abs(x) / wide) ** 2.3 + (abs(z - (front + back) / 2) / deep) ** 2.3) ** (1 / 2.3) - 1
		return np.maximum(true(d * np.minimum(wide, deep), step), np.maximum(y - top, bottom - y))
	return f


# Each arm piece hangs from its joint down -Y. The upper arm is the same on both sides of its middle, so one serves left and right
def upper_arm(length):
	def f(p, step):
		d = blend(limb(p, (0, 0, 0), (0, -length, 0), 0.42, 0.38), egg(p, (0, -0.1, 0), (0.5, 0.56, 0.54)), 0.4)  # the shoulder runs into the arm
		return blend(d, egg(p, (0, -length * 0.6, -0.1), (0.38, 0.42, 0.36)), 0.3)
	return f


def fore_arm(length, thumb, curl):
	def f(p, step):
		d = blend(limb(p, (0, 0, 0), (0, -length, 0), 0.39, 0.32), egg(p, (0, -length * 0.35, 0.03), (0.42, 0.55, 0.41)), 0.4)
		return blend(d, hand(p, -length, 0.86, thumb, curl), 0.2)
	return f


# --- parts
def group(name):
	g = {"name": name, "kind": "model", "kids": []}
	root["kids"].append(g)
	return g


def part(name, cf, size, color, parent):
	p = {"name": name, "kind": "mesh", "cf": cf, "size": V(size), "color": color, "kids": []}
	parent["kids"].append(p)
	parts.append(p)
	return p


def ball(name, at, size, color, parent=root, rot=None, piece="Ball"):
	return molded(name, piece, color, parent, Matrix.Translation(V(at)) @ (rot or Matrix()), (size,) * 3 if isinstance(size, (int, float)) else size)


def molded(name, piece, color, parent=root, frame=None, scale=(1, 1, 1)):  # frame: where the mold's own origin goes
	middle, size = (V([a * b for a, b in zip(v, scale)]) for v in molds[piece][2:])
	p = part(name, (frame or Matrix()) @ Matrix.Translation(middle), size, color, parent)
	p["piece"] = piece
	if name in JOINTED and piece not in even:
		p["joint"] = -middle
	return p


def stick(name, a, b, width, color, parent=root):  # a rod from a to b
	a, b = V(a), V(b)
	x = (b - a).normalized()
	z = x.cross(V((0, 0, 1)) if abs(x.z) < 0.9 else V((0, 1, 0))).normalized()
	return molded(name, "Rod", color, parent, Matrix.Translation((a + b) / 2) @ Matrix((x, z.cross(x), z)).transposed().to_4x4(), ((b - a).length, width, width))


def straighten(elbow, wrist, palm, fingers, thumb):  # the open hand a bug runs with: palm and fingers in line with the forearm, the thumb along its upper side. fingers: each its segments, from the root
	d = (wrist - elbow).normalized()
	up = Matrix.Rotation(math.pi / 2, 3, "X") @ d
	up = (up - d * up.dot(d)).normalized()

	def lay(it, at, way):  # as stick() lays a rod
		z = way.cross(V((0, 0, 1)) if abs(way.z) < 0.9 else V((0, 1, 0))).normalized()
		end = at + way * it["size"].x
		it["straight"] = Matrix.Translation((at + end) / 2) @ Matrix((way, z.cross(way), z)).transposed().to_4x4()
		return end
	lay(palm, wrist - d * (palm["size"].x - 0.08), d)
	for i, finger in enumerate(fingers):
		at = wrist + d * 0.03 + up * (0.05 - 0.1 * i)
		for it in finger:
			at = lay(it, at, (d + up * (0.04 - 0.08 * i)).normalized())
	at = wrist - d * 0.02 + up * 0.05
	for i, it in enumerate(thumb):
		at = lay(it, at, (d + up * (0.6 - 0.35 * i)).normalized())


def dip(verts, ahead, side):  # how far a brow's inner end dips as modeled (radians), seen along ahead; side: 1 on his right, -1 on his left. Its Roll, for BugFace
	right = ahead.cross(V((0, 1, 0))).normalized()
	flat = np.array([(v.dot(right), v.dot(right.cross(ahead))) for v in verts])
	x, y = np.linalg.eigh(np.cov(flat.T))[1][:, 1]  # the way it runs
	return math.atan2(y * math.copysign(1, x), abs(x)) * side


def hang(a, b):  # the frame at a whose -Y points at b, its X as near the world's as can be
	y = (V(a) - V(b)).normalized()
	x = (V((1, 0, 0)) - y * y.x).normalized()
	return Matrix.Translation(V(a)) @ Matrix((x, y, x.cross(y))).transposed().to_4x4()


def placed(it, cf):  # where the game's part goes for the piece to sit at cf: the 3D Importer gives an .obj half a turn about Y, so it's turned back. A ball or rod looks the same turned, and BugFace reads the eyes' axes
	return cf if it["piece"] in even else cf @ Matrix.Rotation(math.pi, 4, "Y")


def xml(it, ids):
	if it["kind"] == "model":
		e = f'<Item class="Model"><Properties><string name="Name">{it["name"]}</string></Properties>'
	else:
		R, c = placed(it, it["cf"]).to_3x3(), it["color"]
		frame = lambda at, R: "".join(f"<{t}>{v:.6f}</{t}>" for t, v in zip("XYZ", at)) + "".join(f"<R{i}{j}>{R[i][j]:.7f}</R{i}{j}>" for i in range(3) for j in range(3))
		cf = frame(it["cf"].translation, R)
		size, uploaded = ("".join(f"<{t}>{v:.5f}</{t}>" for t, v in zip("XYZ", of)) for of in (it["size"], molds[it["piece"]][3]))
		e = (f'<Item class="MeshPart"><Properties><string name="Name">{it["name"]}</string>'
			'<bool name="Anchored">true</bool><bool name="CanCollide">false</bool><bool name="CanTouch">false</bool><bool name="CastShadow">false</bool>'
			f'<CoordinateFrame name="CFrame">{cf}</CoordinateFrame><Color3uint8 name="Color3uint8">{0xFF000000 | c[0] << 16 | c[1] << 8 | c[2]}</Color3uint8>'
			f'<token name="Material">{matte.of(it["name"], c)}</token><token name="TopSurface">0</token><token name="BottomSurface">0</token>'
			f'<Content name="MeshId"><url>{ids[it["piece"]]}</url></Content><Vector3 name="InitialSize">{uploaded}</Vector3>'
			f'<Vector3 name="size">{size}</Vector3></Properties>')
		if it["piece"] in painted:
			e = e.replace("</Properties>", f'<Content name="TextureID"><url>{painted[it["piece"]][2]}</url></Content></Properties>{matte.paint(painted[it["piece"]][2])}')
		else:
			e += matte.plain(c)
		if it.get("both"):  # its inside is drawn too
			e = e.replace("</Properties>", '<bool name="DoubleSided">true</bool></Properties>', 1)
		if "clear" in it:
			e = e.replace("</Properties>", f'<float name="Transparency">{it["clear"]}</float></Properties>', 1)
		if "joint" in it:  # in the part's own space, which is turned back too
			x, y, z = it["joint"]
			e += f'<Item class="Attachment"><Properties><string name="Name">Joint</string><CoordinateFrame name="CFrame">{frame((-x, y, -z), Matrix.Identity(3))}</CoordinateFrame></Properties></Item>'
		if "tip" in it:  # where a molded shin ends: BugAnim turns the foot there
			x, y, z = it["tip"]
			e += f'<Item class="Attachment"><Properties><string name="Name">Tip</string><CoordinateFrame name="CFrame">{frame((-x, y, -z), Matrix.Identity(3))}</CoordinateFrame></Properties></Item>'
		if "roll" in it:  # a lid hidden in the head till it blinks: how far it rolls over the eye (BugFace)
			e += f'<Item class="NumberValue"><Properties><string name="Name">Roll</string><double name="Value">{it["roll"]:.4f}</double></Properties></Item>'
		if "straight" in it:  # where it goes in a straight hand, in the part's own space: BugAnim opens the hand to that as it runs
			assert it["piece"] in even, "xml would turn it"
			to = it["cf"].inverted() @ it["straight"]
			e += f'<Item class="Attachment"><Properties><string name="Name">Straight</string><CoordinateFrame name="CFrame">{frame(to.translation, to.to_3x3())}</CoordinateFrame></Properties></Item>'
	return e + "".join(xml(k, ids) for k in it["kids"]) + "</Item>\n"


def rbxmx(out, name, ids, walk):  # the model as it now is, for the game, once every piece has its MeshId
	root["name"] = name
	if not all(ids.values()) or not all(p[2] for p in painted.values()):
		print(name + ".rbxmx not written: MESH_IDS isn't filled")
		return
	with open(os.path.join(out, name + ".rbxmx"), "w", encoding="utf8") as f:
		value = f'<Item class="StringValue"><Properties><string name="Name">Walk</string><string name="Value">{walk}</string></Properties></Item>\n'
		f.write('<roblox version="4">\n' + xml(root, ids).removesuffix("</Item>\n") + value + "</Item>\n</roblox>\n")


def save(name, counts, tall, ids, walk, gear=()):
	# Checks the parts, then writes assets/models/<name>/: meshes/<piece>.obj, sheet.png, <Name>.blend and, once ids has every
	# piece's MeshId, <Name>.rbxmx. gear: parts that stay out of the game: not in the .rbxmx nor in bare.png (a second sheet), their
	# meshes in meshes/gear/, no MeshIds needed. walk: its walk and run, in Walk.gaits.
	ids = SHARED_IDS | ids
	names = [p["name"] for p in parts]
	for n, count in counts.items():
		assert names.count(n) == count, (n, names.count(n))
	assert all(abs(p["cf"].to_3x3().determinant() - 1) < 1e-4 for p in parts), "a rotation, never mirrored"
	assert abs(min(p["cf"].translation.y - p["size"].y / 2 for p in parts if p["name"] == "Foot")) < 0.01, "stands on the ground"
	assert set(molds) == {p["piece"] for p in parts}
	assert set(ids) == {p["piece"] for p in parts if not any(p is g for g in gear)}
	for it in [root, *root["kids"], *parts]:  # only xml reads the kids: the sheets go by parts
		it["kids"] = [k for k in it["kids"] if not any(k is g for g in gear)]
	out = os.path.join(MODELS, name.lower().replace(" ", "-"))
	os.makedirs(os.path.join(out, "meshes", "gear" if gear else ""), exist_ok=True)
	rbxmx(out, name, ids, walk)

	scene = bpy.context.scene
	to_blender = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))  # (x, y, z) -> (x, -z, y)
	meshes, worn = {}, []
	for piece, (verts, faces, _, _) in molds.items():
		me = meshes[piece] = bpy.data.meshes.new(piece)
		me.from_pydata(verts, [], faces)
		me.shade_smooth()
		if piece in soft:
			me.normals_split_custom_set_from_vertices(soft[piece])
		else:
			me.set_sharp_from_angle(angle=0.5 if piece in crisp else 0.9)
		if piece in painted:
			picture, where, _ = painted[piece]
			uv = me.uv_layers.new(name="UVMap")
			for l in me.loops:
				uv.data[l.index].uv = where[l.index] if not callable(where) else where(me.vertices[l.vertex_index].co + molds[piece][2])
			if picture is not None:
				img = bpy.data.images.new(piece, picture.shape[1], picture.shape[0], alpha=True)
				img.pixels = picture.astype(np.float32).ravel()
				img.filepath_raw, img.file_format = os.path.join(out, "meshes", piece + ".png"), "PNG"
				img.save()
		ob = bpy.data.objects.new(piece, me)
		scene.collection.objects.link(ob)
		ob.matrix_world = to_blender @ Matrix.Rotation(math.pi if piece == "Body" else 0, 4, "Y")
		bpy.ops.object.select_all(action="DESELECT")
		ob.select_set(True)
		bpy.ops.wm.obj_export(filepath=(file := os.path.join(out, "meshes", "" if piece in ids else "gear", piece + ".obj")), export_selected_objects=True, export_materials=False, export_triangulated_mesh=True)
		named(file)
		bpy.data.objects.remove(ob)
	for p in parts:
		ob = bpy.data.objects.new(p["name"], meshes[p["piece"]])
		scene.collection.objects.link(ob)
		ob.matrix_world = to_blender @ p["cf"] @ Matrix.Diagonal((*[a / b for a, b in zip(p["size"], molds[p["piece"]][3])], 1))
		if any(p is g for g in gear):
			worn.append(ob)
		ob.color = (*[(c / 255 / 12.92 if c <= 10 else ((c / 255 + 0.055) / 1.055) ** 2.4) for c in p["color"]], 1 - p.get("clear", 0))
	for ob in scene.objects:  # so the .blend opens in color too
		if not ob.data.materials:
			ob.data.materials.append(None)
		ob.material_slots[0].link = "OBJECT"  # parts that share a mesh keep their own colors
		ob.active_material = bpy.data.materials.get(str(tuple(ob.color))) or bpy.data.materials.new(str(tuple(ob.color)))
		ob.active_material.diffuse_color = ob.color
	for p in parts:
		if p["piece"] in painted and painted[p["piece"]][0] is not None:  # over its color, as the game lays it on
			picture = painted[p["piece"]][0]
			img = bpy.data.images.new(p["name"] + " colored", picture.shape[1], picture.shape[0])
			img.pixels = np.dstack([picture[..., :3] * picture[..., 3:] + np.array(p["color"]) / 255 * (1 - picture[..., 3:]), np.ones(picture.shape[:2])]).astype(np.float32).ravel()
			img.pack()
			mat = bpy.data.materials.new(p["name"])
			mat.use_nodes = True
			node = mat.node_tree.nodes.new("ShaderNodeTexImage")
			node.image, node.extension = img, "REPEAT" if p["piece"] in tiled else "EXTEND"
			mat.node_tree.links.new(node.outputs[0], next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs[0])
			mat.node_tree.nodes.active = node
			for ob in scene.objects:
				if ob.data == meshes[p["piece"]]:
					ob.active_material = mat
	scene.render.engine = "BLENDER_WORKBENCH"
	sh = scene.display.shading
	sh.light, sh.color_type, sh.show_cavity, sh.cavity_type, sh.show_specular_highlight = "STUDIO", "TEXTURE" if painted else "OBJECT", True, "BOTH", False
	sh.show_backface_culling = True  # as Roblox draws it: a face turned the wrong way shows as a hole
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
	for file in ("bare.png", "sheet.png") if gear else ("sheet.png",):
		for ob in worn:
			ob.hide_render = file == "bare.png"
		row = []
		for yaw in VIEWS:
			cam.matrix_world = Matrix.Translation((0, 0, tall / 2)) @ Matrix.Rotation(yaw + math.pi, 4, "Z") @ Matrix.Translation((0, -50, 0)) @ Matrix.Rotation(math.pi / 2, 4, "X")
			bpy.ops.render.render(write_still=True)
			img = bpy.data.images.load(scene.render.filepath)
			row.append(np.array(img.pixels[:], dtype=np.float32).reshape(H, W, 4))
			bpy.data.images.remove(img)
		sheet = bpy.data.images.new("Sheet", W * len(row), H)
		sheet.pixels = np.concatenate(row, axis=1).ravel()
		sheet.filepath_raw, sheet.file_format = os.path.join(out, file), "PNG"
		sheet.save()
	bpy.context.preferences.filepaths.save_version = 0  # no .blend1 beside it
	bpy.ops.wm.save_as_mainfile(filepath=os.path.join(out, name + ".blend"), compress=True)
	game = [p for p in parts if not any(p is g for g in gear)]
	print("built", name, len(game), "parts,", sum(len(f) - 2 for p in game for f in molds[p["piece"]][1]), "triangles in the game ->", out)


def turned(name, rings, flat=0, around=8):  # a shape turned about X, pointed at -0.5 and 0.5. rings: (x, radius), from end to end; flat=0.5: it lies on a flat side, not an edge
	verts = [(x, r * math.cos((j + flat) * math.tau / around), r * math.sin((j + flat) * math.tau / around)) for x, r in rings for j in range(around)]
	ends = len(verts)
	verts += [(-0.5, 0, 0), (0.5, 0, 0)]
	faces = []
	for j in range(around):
		k = (j + 1) % around
		faces += [[ends, k, j], [ends + 1, ends - around + j, ends - around + k]]
		faces += [[i + j, i + k, i + around + k, i + around + j] for i in range(0, ends - around, around)]
	cut(name, verts, faces, math.inf)
	even.add(name)


def sphere(name, around, along):  # its flat sides 1 apart, so a rod's corners stay inside a joint
	turned(name, [(-0.5 * math.cos(i * math.pi / along), 0.5 * math.sin(i * math.pi / along) / math.cos(math.pi / around)) for i in range(1, along)], 0.5, around)


bpy.ops.wm.read_factory_settings(use_empty=True)
sphere("Ball", 8, 6)
turned("Rod", [(-0.5, 0.5), (0.5, 0.5)])
