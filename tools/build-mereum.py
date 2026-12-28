# Builds Mereum from named parts, with meshes for his wings and antennae, measured off the pencil sketch (110 px = 1 stud), and renders four views.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b -P tools/build-mereum.py
#   ->  assets/models/mereum/meshes/<piece>.obj, src/shared/Models/Heroes/mereum.rbxmx (once MESH_IDS is filled), front.png, left.png, right.png, back.png, sheet.png (all four in a row)
# Roblox space: he stands on y = 0 facing -Z; his right is +X. "left" is the view of his left side, as in the sketch.
# Limbs carry the names BugAnim looks for; the second pair of arms is grouped in Models, as the Beetle's legs are.
# In the game his arms are the Beetle's and the Major's, in one piece: run node tools/finish-bugs.mjs after this script.
# To fill MESH_IDS: import each .obj with Studio's 3D Importer (it merges the pieces of a shared file), copy each MeshPart's MeshId here, run this again.
import collections, math, os
import bmesh, bpy, numpy
from mathutils import Matrix, Vector as V
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import matte
from obj_names import named

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "models", "mereum")
SKIN, LID, WING = (38, 27, 46), (60, 43, 72), (40, 85, 185)
GOLD, WHITE, BLACK = (205, 160, 60), (245, 242, 235), (8, 6, 10)
WING_CLEAR = 0.3  # the wings' Transparency
MESH_IDS = {"RightWing": "rbxassetid://111770526478747", "RightVeins": "rbxassetid://107770673990546", "LeftWing": "rbxassetid://95409834586449", "LeftVeins": "rbxassetid://75222550273667", "Antennae": "rbxassetid://138882180858686"}
VIEWS = {"front": 0, "left": math.pi / 2, "right": -math.pi / 2, "back": math.pi}  # camera's turn about him

root = {"name": "Mereum", "kind": "model", "kids": []}
parts = []


def group(name):
	g = {"name": name, "kind": "model", "kids": []}
	root["kids"].append(g)
	return g


def part(name, kind, at, size, color, rot=None, parent=root):
	p = {"name": name, "kind": kind, "cf": Matrix.Translation(V(at)) @ (rot or Matrix()).to_4x4(), "size": V(size), "color": color, "kids": []}
	parent["kids"].append(p)
	parts.append(p)
	return p


def frame(x, y, z):  # a rotation from its three axes
	return Matrix((x, y, z)).transposed()


def stick(name, a, b, width, color, parent=root):  # a cylinder from a to b (Roblox cylinders run along X)
	a, b = V(a), V(b)
	x = (b - a).normalized()
	z = x.cross(V((0, 0, 1)) if abs(x.z) < 0.9 else V((0, 1, 0))).normalized()
	return part(name, "cylinder", (a + b) / 2, ((b - a).length, width, width), color, frame(x, z.cross(x), z), parent)


def ball(name, at, size, color, parent=root, rot=None):
	return part(name, "ball", at, (size,) * 3 if isinstance(size, (int, float)) else size, color, rot, parent)


def curve(pts, t):  # a smooth line through pts (tuples), t from 0 to 1
	p = numpy.array([2 * numpy.array(pts[0]) - pts[1], *pts, 2 * numpy.array(pts[-1]) - pts[-2]])
	i = min(int(t * (len(pts) - 1)), len(pts) - 2)
	u = t * (len(pts) - 1) - i
	a, b, c, d = p[i:i + 4]
	return (2 * b + (c - a) * u + (2 * a - 5 * b + 4 * c - d) * u ** 2 + (3 * b - a - 3 * c + d) * u ** 3) / 2


def tube(shape, pts, radii, sides=10):  # a round rod through pts, as thick as radii, added to shape
	verts, faces = shape
	n = len(verts)
	side = V((1, 0, 0))
	for i, p in enumerate(pts):
		along = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
		side = (side - along * side.dot(along)).normalized()
		verts += [p + (side * math.cos(a) + along.cross(side) * math.sin(a)) * radii[i] for a in (k * 2 * math.pi / sides for k in range(sides))]
	for i in range(len(pts) - 1):
		faces += [(n + i * sides + k, n + i * sides + (k + 1) % sides, n + (i + 1) * sides + (k + 1) % sides, n + (i + 1) * sides + k) for k in range(sides)]
	faces += [tuple(range(n, n + sides)), tuple(range(len(verts) - sides, len(verts)))]


def mesh(name, file, shape, color, parent):  # shape: (verts, faces) in world space; file: its .obj's name
	verts, faces = shape
	low, high = (V([f(v[i] for v in verts) for i in range(3)]) for f in (min, max))
	p = part(name, "mesh", (low + high) / 2, high - low, color, None, parent)
	p["file"], p["verts"], p["faces"] = file, [v - (low + high) / 2 for v in verts], faces


# --- torso
body = ball("Body", (0, 7.9, 0), (2.2, 3.2, 1.45), SKIN)
ball("Shoulders", (0, 9, 0), (2.75, 1.25, 1.15), SKIN)
ball("Abdomen", (0, 6.6, 0), (1.75, 3.6, 1.2), SKIN)
part("Belt", "block", (0, 5.45, 0), (1.7, 0.5, 1.15), GOLD)
part("Belt", "block", (0, 5.78, 0), (1.74, 0.2, 1.19), SKIN)
part("Pouch", "block", (-0.95, 5.2, -0.15), (0.2, 0.55, 0.35), GOLD)
for s in (1, -1):  # medallions, on each a K turned left: a down arrowhead on a flat line
	at = V((s * 0.85, 9.0, -0.52))
	stick("Medallion", at, at + V((0, 0, -0.12)), 0.72, GOLD)
	stick("Medallion", at + V((0, 0, -0.1)), at + V((0, 0, -0.16)), 0.54, WHITE)
	k = at + V((0, 0, -0.17))
	for a, b in (((0.16, -0.1), (-0.16, -0.1)), ((0, -0.1), (0.15, 0.12)), ((0, -0.1), (-0.15, 0.12))):
		stick("Emblem", k + V((*a, 0)), k + V((*b, 0)), 0.06, BLACK)

# --- head
HEAD = V((0, 9.95, -0.35))
antennae = ([], [])
head = ball("Head", HEAD, (1.75, 1.4, 1.3), SKIN)
for s, side in ((1, "Right"), (-1, "Left")):
	eye = HEAD + V((s * 0.52, 0.06, -0.42))
	ball("Eye", eye, 0.74, WHITE, head)
	ball("Pupil", eye + V((s * -0.04, -0.03, -0.25)), 0.28, BLACK, head)
	ball(side + " Eyelid", eye + V((0, 0.2, 0)), (0.82, 0.52, 0.82), LID, head, Matrix.Rotation(s * 0.16, 4, "Z"))
	pts = [(0.28, 10.5, -0.35), (0.31, 11.4, -0.38), (0.37, 12.2, -0.55), (0.45, 12.85, -0.82), (0.53, 13.3, -1.1)]
	line = [curve(pts, t / 24) for t in range(25)]
	tube(antennae, [V((s * x, y, z)) for x, y, z in line], [0.11 - 0.085 * t / 24 for t in range(25)], 12)
mesh("Antenna", "Antennae", antennae, SKIN, head)
part("Mouth", "block", HEAD + V((0, -0.36, -0.57)), (0.42, 0.05, 0.08), BLACK, None, head)


# --- arms: three digits a hand (two fingers and a thumb), two segments a digit
def digit(a, b, c, parent):
	stick("Finger", a, b, 0.17, SKIN, parent)
	stick("Finger", b, c, 0.14, SKIN, parent)
	ball("Finger", b, 0.17, SKIN, parent)


def arm(upper, lower, shoulder, elbow, wrist, width, parent):
	u = stick(upper, shoulder, elbow, width, SKIN, parent)
	ball("Shoulder", shoulder, width, SKIN, u)  # only rounds off the arm, whose end sits inside the torso
	ball("Elbow", elbow, width * 1.15, SKIN, u)
	f = stick(lower, elbow, wrist, width * 0.85, SKIN, parent)
	d = (V(wrist) - V(elbow)).normalized()
	stick("Cuff", V(wrist) - d * 0.25, V(wrist) - d * 0.05, width * 1.15, GOLD, f)
	return f, d


def openHand(f, d, wrist, side):
	w = V(wrist)
	ball("Hand", w + d * 0.15, 0.42, SKIN, f)
	for z in (-0.07, 0.13):
		a = w + d * 0.25 + V((0, 0, z))
		b = a + d * 0.32 + V((side * 0.05, 0, z * 0.3))
		digit(a, b, b + d * 0.27 + V((side * -0.1, 0, 0)), f)
	a = w + d * 0.1 + V((0, 0, -0.12))
	b = a + d * 0.1 + V((0, 0, -0.27))
	digit(a, b, b + d * 0.25 + V((0, 0, -0.04)), f)


for name, side, shoulder, elbow, wrist, width in (
	("LeftUpperArm", -1, (-1.08, 9.05, 0), (-2.05, 6.7, 0.05), (-2.5, 4.65, -0.6), 0.42),
	("LeftLowerArm", -1, (-0.8, 7.75, 0), (-1.5, 5.7, 0.1), (-1.75, 3.5, -0.35), 0.36),
	("RightLowerArm", 1, (0.8, 7.75, 0), (1.5, 5.7, 0.1), (1.75, 3.5, -0.35), 0.36),
):
	f, d = arm("Arm", "Forearm", shoulder, elbow, wrist, width, group(name))
	openHand(f, d, wrist, side)

# --- right upper arm: the scepter, upright. The gripping hand sits inside the Weapon, which BugAnim carries whole.
WRIST = (2.25, 5.65, -1.85)
arm("WeaponArm", "WeaponForearm", (1.08, 9.05, 0), (1.95, 6.7, 0.0), WRIST, 0.42, root)
X, Z = 2.33, -2.35
staff = stick("Weapon", (X, 0.1, Z), (X, 8.4, Z), 0.26, GOLD)
ball("Hand", (2.28, 5.58, -2.02), 0.45, SKIN, staff)
for y in (5.7, 5.43):
	digit(V((X + 0.1, y, Z + 0.3)), V((X + 0.24, y, Z - 0.05)), V((X, y, Z - 0.21)), staff)
digit(V((X - 0.1, 5.57, Z + 0.3)), V((X - 0.23, 5.57, Z)), V((X - 0.06, 5.57, Z - 0.22)), staff)
for y in (6.6, 7.2):
	stick("Band", (X, y, Z), (X, y + 0.22, Z), 0.38, SKIN, staff)
stick("Collar", (X, 8.2, Z), (X, 8.55, Z), 0.5, GOLD, staff)
for s in (1, -1):
	stick("Prong", (X + s * 0.1, 8.5, Z), (X + s * 0.42, 9.45, Z), 0.12, GOLD, staff)

# --- legs: two toes a foot
for s in (1, -1):
	hip, knee, ankle = (s * 0.5, 5.25, 0), (s * 0.55, 3.0, -0.08), (s * 0.6, 0.4, 0.05)
	leg = stick("Leg", hip, knee, 0.58, SKIN)
	ball("Knee", knee, 0.66, SKIN, leg)
	stick("Shin", knee, ankle, 0.5, SKIN)
	ball("Foot", (s * 0.6, 0.25, 0.15), (0.6, 0.5, 0.75), SKIN)
	for t in (1, -1):
		ball("Foot", (s * 0.6 + t * 0.27, 0.19, -0.45), (0.36, 0.38, 1.35), SKIN, root, Matrix.Rotation(t * -0.3, 4, "Y"))

# --- wings, draped: rows of (y, inner x, inner z, outer x, outer z), down to the tip
ROWS = [(9.2, 0.08, 0.6, 0.95, 0.42), (8.2, 0.02, 0.98, 1.4, 0.62), (6.5, 0.02, 1.12, 1.6, 0.72), (4.5, 0.02, 1.28, 1.6, 0.9),
	(2.6, 0.04, 1.5, 1.35, 1.15), (1.2, 0.16, 1.68, 0.98, 1.48), (0.15, 0.5, 1.85, 0.51, 1.84)]
for s, side in ((1, "Right"), (-1, "Left")):
	g = group(side + "Wing")

	def at(u, v, off=0):  # on the wing: u across it from the middle of his back, v down it; bowed out, its middle furthest
		y, xi, zi, xo, zo = curve(ROWS, v)
		bow = 0.5 * (xo - xi) * u * (1 - u)
		return V((s * (xi + (xo - xi) * u), y, zi + (zo - zi) * u + bow + off))

	down, across = 48, 10
	w = across + 1
	verts = [at(u / across, v / down, off) for off in (-0.01, 0.01) for v in range(down + 1) for u in range(w)]
	n = len(verts) // 2
	faces = [(o + v * w + u, o + v * w + u + 1, o + v * w + u + w + 1, o + v * w + u + w) for o in (0, n) for v in range(down) for u in range(across)]
	rim = [u for u in range(w)] + [v * w + across for v in range(1, down + 1)] + [down * w + u for u in range(across - 1, -1, -1)] + [v * w for v in range(down - 1, 0, -1)]
	faces += [(a, b, b + n, a + n) for a, b in zip(rim, rim[1:] + rim[:1])]
	mesh("Wing", side + "Wing", (verts, faces), WING, g)

	veins = ([], [])
	for u, thick in ((1, 0.05), (0.5, 0.042), (0, 0.032)):  # both edges and the midrib
		tube(veins, [at(u, v / down) for v in range(down + 1)], [thick * (1 - 0.5 * v / down) for v in range(down + 1)])
	for v in (0.16, 0.32, 0.48, 0.64):  # branches, sweeping down from the midrib to each edge
		for edge in (1, 0):
			tube(veins, [at(0.5 + (edge - 0.5) * t / 10, v + 0.15 * (t / 10) ** 0.7) for t in range(11)], [0.028 - 0.001 * t for t in range(11)], 8)
	mesh("Vein", side + "Veins", veins, GOLD, g)
	ball("WingRoot", (s * 0.6, 9.15, 0.5), (0.8, 0.4, 0.4), GOLD, g)

# --- self-check: what BugAnim and the sketch need
names = [p["name"] for p in parts]
for n, count in {"Body": 1, "Head": 1, "Mouth": 1, "Eye": 2, "Pupil": 2, "Arm": 3, "Forearm": 3, "WeaponArm": 1, "WeaponForearm": 1,
	"Weapon": 1, "Leg": 2, "Shin": 2, "Foot": 6, "Finger": 4 * 3 * 3}.items():
	assert names.count(n) == count, (n, names.count(n))
for p in parts:
	assert abs(p["cf"].to_3x3().determinant() - 1) < 1e-4, p["name"]  # a rotation, never mirrored
	assert min(p["size"]) > 0.001, p["name"]
	if p["kind"] == "mesh":  # closed all round, and well under Studio's 20,000 triangles
		edges = [frozenset(e) for f in p["faces"] for e in zip(f, f[1:] + f[:1])]
		assert all(c == 2 for c in collections.Counter(edges).values()), p["file"]
		assert sum(len(f) - 2 for f in p["faces"]) < 10000, p["file"]
assert {p["file"] for p in parts if p["kind"] == "mesh"} == set(MESH_IDS)


# --- the Roblox model
def xml(it):
	e = []
	if it["kind"] == "model":
		e.append(f'<Item class="Model"><Properties><string name="Name">{it["name"]}</string></Properties>')
	else:
		at, R, c = it["cf"].translation, it["cf"].to_3x3(), it["color"]
		if it["kind"] == "mesh":  # the 3D Importer gives an .obj half a turn about Y: turn it back
			R = R @ Matrix.Diagonal((-1, 1, -1))
		cf = "".join(f"<{t}>{v:.6f}</{t}>" for t, v in zip("XYZ", at)) + "".join(f"<R{i}{j}>{R[i][j]:.7f}</R{i}{j}>" for i in range(3) for j in range(3))
		size = "".join(f"<{t}>{v:.5f}</{t}>" for t, v in zip("XYZ", it["size"]))
		e.append(f'<Item class="{"MeshPart" if it["kind"] == "mesh" else "Part"}"><Properties><string name="Name">{it["name"]}</string>'
			'<bool name="Anchored">true</bool><bool name="CanCollide">false</bool><bool name="CanTouch">false</bool>'
			f'<CoordinateFrame name="CFrame">{cf}</CoordinateFrame><Color3uint8 name="Color3uint8">{0xFF000000 | c[0] << 16 | c[1] << 8 | c[2]}</Color3uint8>'
			f'<float name="Transparency">{WING_CLEAR if c == WING else 0}</float><token name="Material">{matte.of(it["name"], c)}</token><token name="TopSurface">0</token><token name="BottomSurface">0</token>'
			+ (f'<Content name="MeshId"><url>{MESH_IDS[it["file"]]}</url></Content><Vector3 name="InitialSize">{size}</Vector3>' if it["kind"] == "mesh" else f'<token name="shape">{2 if it["kind"] == "cylinder" else 1}</token>')
			+ f'<Vector3 name="size">{size}</Vector3></Properties>')
		if it["kind"] == "ball":  # a sphere mesh, so it can be an ellipsoid
			e.append('<Item class="SpecialMesh"><Properties><string name="Name">Mesh</string><token name="MeshType">3</token></Properties></Item>')
	return "".join(e + [xml(k) for k in it["kids"]] + ["</Item>\n"])


os.makedirs(OUT, exist_ok=True)
if all(MESH_IDS.values()):
	with open(os.path.join(ROOT, "src", "shared", "Models", "Heroes", "mereum.rbxmx"), "w", encoding="utf8") as f:
		f.write('<roblox version="4">\n' + xml(root) + "</roblox>\n")
else:
	print("mereum.rbxmx left as it was: MESH_IDS isn't filled")

# --- the meshes and the four views
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
TO_BLENDER = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))  # (x, y, z) -> (x, -z, y)
for p in parts:
	turn = Matrix()
	if p["kind"] == "ball":
		bpy.ops.mesh.primitive_uv_sphere_add(radius=0.5, segments=40, ring_count=20)
	elif p["kind"] == "cylinder":
		bpy.ops.mesh.primitive_cylinder_add(radius=0.5, depth=1, vertices=32)
		turn = Matrix.Rotation(math.pi / 2, 4, "Y")
	elif p["kind"] == "block":
		bpy.ops.mesh.primitive_cube_add(size=1)
	else:
		me = bpy.data.meshes.new(p["file"])
		me.from_pydata(p["verts"], [], p["faces"])
		bm = bmesh.new()
		bm.from_mesh(me)
		bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
		bm.to_mesh(me)
		bm.free()
		me.shade_smooth()
		me.set_sharp_from_angle(angle=0.9)
		ob = bpy.data.objects.new(p["file"], me)
		scene.collection.objects.link(ob)
		bpy.context.view_layer.objects.active = ob
	ob = bpy.context.view_layer.objects.active
	if p["kind"] in ("ball", "cylinder"):
		bpy.ops.object.shade_smooth_by_angle(angle=0.7)
	ob.matrix_world = TO_BLENDER @ p["cf"] @ (Matrix() if p["kind"] == "mesh" else Matrix.Diagonal((*p["size"], 1))) @ turn
	ob.color = (*[(c / 255 / 12.92 if c <= 10 else ((c / 255 + 0.055) / 1.055) ** 2.4) for c in p["color"]], 1 - WING_CLEAR if p["color"] == WING else 1)

os.makedirs(os.path.join(OUT, "meshes"), exist_ok=True)
for piece in MESH_IDS:
	for ob in scene.objects:
		ob.select_set(ob.name == piece)
	bpy.ops.wm.obj_export(filepath=(file := os.path.join(OUT, "meshes", piece + ".obj")), export_selected_objects=True, export_materials=False, export_triangulated_mesh=True)
	named(file)

scene.render.engine = "BLENDER_WORKBENCH"
sh = scene.display.shading
sh.light, sh.color_type, sh.show_cavity, sh.cavity_type = "STUDIO", "OBJECT", True, "BOTH"
sh.show_specular_highlight = False  # flat wings flared grey
scene.display.render_aa = "16"
scene.world = bpy.data.worlds.new("World")
scene.world.color = (0.72, 0.7, 0.66)
scene.render.resolution_x, scene.render.resolution_y = 800, 1400
scene.view_settings.view_transform = "Standard"
scene.view_settings.exposure = 0.9
cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
cam.data.type, cam.data.ortho_scale, cam.data.clip_end = "ORTHO", 14.2, 200
scene.collection.objects.link(cam)
scene.camera = cam
row = []
for view, yaw in VIEWS.items():
	cam.matrix_world = Matrix.Translation((0, 0, 6.7)) @ Matrix.Rotation(yaw + math.pi, 4, "Z") @ Matrix.Translation((0, -50, 0)) @ Matrix.Rotation(math.pi / 2, 4, "X")
	scene.render.filepath = os.path.join(OUT, view + ".png")
	bpy.ops.render.render(write_still=True)
	img = bpy.data.images.load(scene.render.filepath)
	row.append(numpy.array(img.pixels[:], dtype=numpy.float32).reshape(1400, 800, 4))
sheet = bpy.data.images.new("Sheet", 800 * len(row), 1400)
sheet.pixels = numpy.concatenate(row, axis=1).ravel()
sheet.filepath_raw, sheet.file_format = os.path.join(OUT, "sheet.png"), "PNG"
sheet.save()
print("built Mereum:", len(parts), "parts ->", OUT)
