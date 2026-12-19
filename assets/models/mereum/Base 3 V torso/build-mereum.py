# Builds Mereum's blockout from named parts, measured off the pencil sketch (110 px = 1 stud), and renders four views.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b -P tools/build-mereum.py
#   ->  assets/models/mereum/Mereum.rbxmx, front.png, left.png, right.png, back.png, sheet.png (all four in a row)
# Roblox space: he stands on y = 0 facing -Z; his right is +X. "left" is the view of his left side, as in the sketch.
# Limbs carry the names BugAnim looks for; the second pair of arms is grouped in Models, as the Beetle's legs are.
# shortcut: wings are wedges and antennae straight sticks; swap in Blender meshes once the shape is agreed.
import math, os
import bpy, numpy
from mathutils import Matrix, Vector as V

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "models", "mereum")
SKIN, LID, WING = (38, 27, 46), (60, 43, 72), (58, 36, 72)
GOLD, WHITE, BLACK = (205, 160, 60), (245, 242, 235), (8, 6, 10)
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


def triangle(name, a, b, c, thick, color, parent):  # two right-angled wedges, split at the foot of the longest side's height
	a, b, c = max(((a, b, c), (b, c, a), (c, a, b)), key=lambda t: (t[1] - t[0]).length)
	foot = a + (b - a) * ((c - a).dot(b - a) / (b - a).length_squared)
	y = (c - foot).normalized()
	for end in (a, b):
		z = (foot - end).normalized()
		part(name, "wedge", (c + end) / 2, (thick, (c - foot).length, (foot - end).length), color, frame(y.cross(z), y, z), parent)


# --- torso
# a straight-sided V with a flat chest: a slab and two wedges, its edges rounded off by sticks
TOP, WAIST, DEEP = (0.83, 9.0), (0.18, 5.8), 1.04  # (half width, y) of the slab; the sticks add DEEP / 2 to each side
tall, middle, flare = TOP[1] - WAIST[1], (TOP[1] + WAIST[1]) / 2, TOP[0] - WAIST[0]
part("Body", "block", (0, middle, 0), (WAIST[0] * 2, tall, DEEP), SKIN)
stick("Shoulders", (-TOP[0], TOP[1], 0), (TOP[0], TOP[1], 0), DEEP, SKIN)
for s in (1, -1):
	part("Flank", "wedge", (s * (WAIST[0] + flare / 2), middle, 0), (DEEP, tall, flare), SKIN, frame(V((0, 0, -s)), V((0, -1, 0)), V((-s, 0, 0))))
	stick("Flank", (s * TOP[0], TOP[1], 0), (s * WAIST[0], WAIST[1], 0), DEEP, SKIN)
	ball("Shoulders", (s * TOP[0], TOP[1], 0), DEEP, SKIN)
ball("Abdomen", (0, 5.3, 0), (1.3, 1.1, 1.0), SKIN)
part("Belt", "block", (0, 5.45, 0), (1.5, 0.5, 1.15), GOLD)
part("Belt", "block", (0, 5.78, 0), (1.54, 0.2, 1.19), SKIN)
part("Pouch", "block", (-0.85, 5.2, -0.15), (0.2, 0.55, 0.35), GOLD)
for s in (1, -1):  # medallions, on each a K turned left: a down arrowhead on a flat line
	at = V((s * 0.8, 8.85, -0.52))
	stick("Medallion", at + V((0, 0, 0.15)), at + V((0, 0, -0.12)), 0.72, GOLD)
	stick("Medallion", at + V((0, 0, -0.1)), at + V((0, 0, -0.16)), 0.54, WHITE)
	k = at + V((0, 0, -0.17))
	for a, b in (((0.16, -0.1), (-0.16, -0.1)), ((0, -0.1), (0.15, 0.12)), ((0, -0.1), (-0.15, 0.12))):
		stick("Emblem", k + V((*a, 0)), k + V((*b, 0)), 0.06, BLACK)

# --- head
HEAD = V((0, 9.95, -0.35))
head = ball("Head", HEAD, (1.75, 1.4, 1.3), SKIN)
for s, side in ((1, "Right"), (-1, "Left")):
	eye = HEAD + V((s * 0.52, 0.06, -0.42))
	ball("Eye", eye, 0.74, WHITE, head)
	ball("Pupil", eye + V((s * -0.04, -0.03, -0.25)), 0.28, BLACK, head)
	ball(side + " Eyelid", eye + V((0, 0.2, 0)), (0.82, 0.52, 0.82), LID, head, Matrix.Rotation(s * 0.16, 4, "Z"))
	pts = [(0.28, 10.5, -0.35), (0.31, 11.4, -0.38), (0.37, 12.2, -0.55), (0.45, 12.85, -0.82), (0.53, 13.3, -1.1)]
	for i in range(4):
		a, b = (V((s * x, y, z)) for x, y, z in pts[i:i + 2])
		stick("Antenna", a, b, 0.21 - i * 0.045, SKIN, head)
part("Mouth", "block", HEAD + V((0, -0.36, -0.57)), (0.42, 0.05, 0.08), BLACK, None, head)


# --- arms: three digits a hand (two fingers and a thumb), two segments a digit
def digit(a, b, c, parent):
	stick("Finger", a, b, 0.17, SKIN, parent)
	stick("Finger", b, c, 0.14, SKIN, parent)
	ball("Finger", b, 0.17, SKIN, parent)


def arm(upper, lower, shoulder, elbow, wrist, width, parent, bulge=1.9):  # bulge: the shoulder ball, in arm widths; 1 only rounds the end off
	u = stick(upper, shoulder, elbow, width, SKIN, parent)
	ball("Shoulder", shoulder, width * bulge, SKIN, u)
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
	("LeftUpperArm", -1, (-1.4, 9.0, 0), (-2.05, 6.7, 0.05), (-2.5, 4.65, -0.6), 0.42),
	("LeftLowerArm", -1, (-0.9, 7.6, 0), (-1.5, 5.7, 0.1), (-1.75, 3.5, -0.35), 0.36),
	("RightLowerArm", 1, (0.9, 7.6, 0), (1.5, 5.7, 0.1), (1.75, 3.5, -0.35), 0.36),
):
	f, d = arm("Arm", "Forearm", shoulder, elbow, wrist, width, group(name), 1 if "Lower" in name else 1.9)
	openHand(f, d, wrist, side)

# --- right upper arm: the scepter, upright. The gripping hand sits inside the Weapon, which BugAnim carries whole.
WRIST = (2.25, 5.65, -1.85)
arm("WeaponArm", "WeaponForearm", (1.4, 9.0, 0), (1.95, 6.7, 0.0), WRIST, 0.42, root)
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
	hip, knee, ankle = (s * 0.42, 5.25, 0), (s * 0.55, 3.0, -0.08), (s * 0.6, 0.4, 0.05)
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
	inner = [V((s * r[1], r[0], r[2])) for r in ROWS]
	outer = [V((s * r[3], r[0], r[4])) for r in ROWS]
	for i in range(len(ROWS) - 1):
		triangle("Wing", inner[i], outer[i], inner[i + 1], 0.07, WING, g)
		if i < len(ROWS) - 2:
			triangle("Wing", outer[i], outer[i + 1], inner[i + 1], 0.07, WING, g)
		mid = [inner[j].lerp(outer[j], 0.5) + V((0, 0, 0.03)) for j in (i, i + 1)]
		stick("Vein", outer[i], outer[i + 1], 0.09, GOLD, g)
		stick("Vein", *mid, 0.06, GOLD, g)
	ball("WingRoot", (s * 0.6, 9.15, 0.5), (0.8, 0.4, 0.4), GOLD, g)

# --- self-check: what BugAnim and the sketch need
names = [p["name"] for p in parts]
for n, count in {"Body": 1, "Head": 1, "Mouth": 1, "Eye": 2, "Pupil": 2, "Arm": 3, "Forearm": 3, "WeaponArm": 1, "WeaponForearm": 1,
	"Weapon": 1, "Leg": 2, "Shin": 2, "Foot": 6, "Finger": 4 * 3 * 3}.items():
	assert names.count(n) == count, (n, names.count(n))
for p in parts:
	assert abs(p["cf"].to_3x3().determinant() - 1) < 1e-4, p["name"]  # a rotation, never mirrored
	assert min(p["size"]) > 0.001, p["name"]


# --- the Roblox model
def xml(it):
	e = []
	if it["kind"] == "model":
		e.append(f'<Item class="Model"><Properties><string name="Name">{it["name"]}</string></Properties>')
	else:
		at, R, c = it["cf"].translation, it["cf"].to_3x3(), it["color"]
		cf = "".join(f"<{t}>{v:.6f}</{t}>" for t, v in zip("XYZ", at)) + "".join(f"<R{i}{j}>{R[i][j]:.7f}</R{i}{j}>" for i in range(3) for j in range(3))
		size = "".join(f"<{t}>{v:.5f}</{t}>" for t, v in zip("XYZ", it["size"]))
		e.append(f'<Item class="{"WedgePart" if it["kind"] == "wedge" else "Part"}"><Properties><string name="Name">{it["name"]}</string>'
			'<bool name="Anchored">true</bool><bool name="CanCollide">false</bool><bool name="CanTouch">false</bool>'
			f'<CoordinateFrame name="CFrame">{cf}</CoordinateFrame><Color3uint8 name="Color3uint8">{0xFF000000 | c[0] << 16 | c[1] << 8 | c[2]}</Color3uint8>'
			'<token name="Material">272</token><token name="TopSurface">0</token><token name="BottomSurface">0</token>'
			+ ("" if it["kind"] == "wedge" else f'<token name="shape">{2 if it["kind"] == "cylinder" else 1}</token>')
			+ f'<Vector3 name="size">{size}</Vector3></Properties>')
		if it["kind"] == "ball":  # a sphere mesh, so it can be an ellipsoid
			e.append('<Item class="SpecialMesh"><Properties><string name="Name">Mesh</string><token name="MeshType">3</token></Properties></Item>')
	return "".join(e + [xml(k) for k in it["kids"]] + ["</Item>\n"])


os.makedirs(OUT, exist_ok=True)
with open(os.path.join(OUT, "Mereum.rbxmx"), "w", encoding="utf8") as f:
	f.write('<roblox version="4">\n' + xml(root) + "</roblox>\n")

# --- the four views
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
	else:  # Roblox's wedge: full height at +Z, sloping to nothing at -Z
		h = 0.5
		me = bpy.data.meshes.new("Wedge")
		me.from_pydata([(-h, -h, -h), (h, -h, -h), (-h, -h, h), (h, -h, h), (-h, h, h), (h, h, h)], [],
			[(0, 1, 3, 2), (2, 3, 5, 4), (0, 4, 5, 1), (0, 2, 4), (1, 5, 3)])
		ob = bpy.data.objects.new("Wedge", me)
		scene.collection.objects.link(ob)
		bpy.context.view_layer.objects.active = ob
	ob = bpy.context.view_layer.objects.active
	if p["kind"] in ("ball", "cylinder"):
		bpy.ops.object.shade_smooth_by_angle(angle=0.7)
	ob.matrix_world = TO_BLENDER @ p["cf"] @ Matrix.Diagonal((*p["size"], 1)) @ turn
	ob.color = (*[(c / 255 / 12.92 if c <= 10 else ((c / 255 + 0.055) / 1.055) ** 2.4) for c in p["color"]], 1)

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
