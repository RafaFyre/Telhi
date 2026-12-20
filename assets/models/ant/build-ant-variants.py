# Builds the new ant from named parts in each body shape of SHAPES, after the pencil sketches, and renders the chosen one.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b -P tools/build-ant.py
#   ->  assets/models/ant/<shape>/Ant.rbxmx, assets/models/ant/sheet.png (the chosen one: no helmet, front, left, three-quarter, back)
# Trial models: the game still uses src/shared/Models/Bugs/Ant *.rbxmx.
# Roblox space, as in build-mereum.py: it stands on y = 0 facing -Z; its right is +X. Limbs carry the names BugAnim looks for.
import math, os
import bpy, numpy
from mathutils import Matrix, Vector as V

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "models", "ant")
SKIN, LID, STEEL = (52, 36, 42), (80, 56, 62), (112, 114, 124)
WHITE, BLACK, WOOD, FLAG, MARK = (245, 242, 235), (8, 6, 10), (60, 45, 35), (190, 30, 30), (240, 190, 40)
SHAPES = {  # lean: radians the body's top tips forward; hip: how far out the legs start, in body half-widths
	"Slim": {"body": (1.05, 1.95, 1.0), "at": (0, 2.05, 0.1), "lean": 0.2, "head": 1.35, "headAt": (0, 3.265, -0.2), "hip": 0.5},
	"Round": {"body": (1.5, 1.65, 1.6), "at": (0, 1.9, 0.25), "lean": 0.35, "head": 1.45, "headAt": (0, 3.15, -0.35), "hip": 0.5},
}
# Slim with a rear bulb: where it sits, its size
SHAPES["Slim Abdomen"] = {**SHAPES["Slim"], "abdomen": ((0, 1.58, 0.42), (1.1, 1.0, 1.1))}
SHAPES["Slim Low Abdomen"] = {**SHAPES["Slim"], "abdomen": ((0, 1.576, 0.285), (0.98, 0.94, 1.0))}  # meets the back without a notch
# Straight sides from the front and a higher, flatter bottom: the body is shorter too, its top where it was
SHAPES["Slim Straight"] = {**SHAPES["Slim"], "body": (1.05, 1.88, 1.0), "at": (0, 2.085, 0.1), "abdomen": ((0, 1.6, 0.285), (1.0, 0.9, 1.0))}
# A smaller, flatter skull under the same eyes, set wider, so they stick out as Mereum's do; brim: raised clear of them
SHAPES["Slim Small Head"] = {**SHAPES["Slim Straight"], "skull": (1.2, 1.02, 0.98), "headAt": (0, 3.1, -0.2), "eyes": 0.34, "brim": 0.67}
CHOSEN = "Slim Small Head"
SHAPES[CHOSEN]["antennae"] = (0.75, 0.32, 0.75)  # Mereum's, at this scale: far shorter, but not as much thinner
ANTENNAE = "rbxassetid://138882180858686"  # Mereum's uploaded mesh (MESH_IDS in build-mereum.py), both in one
VIEWS = [(0, False), (0, True), (math.pi / 2, True), (math.pi / 5, True), (math.pi, True)]  # camera's turn, helmet on
W, H = 560, 720

verts, faces = [], []  # that mesh, where it sits on Mereum
with open(os.path.join(ROOT, "assets", "models", "mereum", "meshes", "Antennae.obj")) as f:
	for line in f:
		t = line.split()
		if t and t[0] == "v":
			verts.append(V([float(x) for x in t[1:4]]))
		elif t and t[0] == "f":
			faces.append([int(x.split("/")[0]) - 1 for x in t[1:]])
LOW, HIGH = (V([pick(v[i] for v in verts) for i in range(3)]) for pick in (min, max))
MESH_SIZE, MESH_MID, MESH_ROOT = HIGH - LOW, (LOW + HIGH) / 2, V((0, 10.5, -0.35))  # MESH_ROOT: between the two roots
MESH = [V([(v[i] - MESH_MID[i]) / MESH_SIZE[i] for i in range(3)]) for v in verts]  # one stud each way


def build(shape):
	root = {"name": "Ant", "kind": "model", "kids": []}
	parts = []

	def part(name, kind, at, size, color, rot=None, parent=root):
		p = {"name": name, "kind": kind, "cf": Matrix.Translation(V(at)) @ (rot or Matrix()).to_4x4(), "size": V(size), "color": color, "kids": []}
		parent["kids"].append(p)
		parts.append(p)
		return p

	def stick(name, a, b, width, color=SKIN, parent=root):  # a cylinder from a to b (Roblox cylinders run along X)
		a, b = V(a), V(b)
		x = (b - a).normalized()
		z = x.cross(V((0, 0, 1)) if abs(x.z) < 0.9 else V((0, 1, 0))).normalized()
		return part(name, "cylinder", (a + b) / 2, ((b - a).length, width, width), color, Matrix((x, z.cross(x), z)).transposed(), parent)

	def ball(name, at, size, color=SKIN, parent=root, rot=None):
		return part(name, "ball", at, (size,) * 3 if isinstance(size, (int, float)) else size, color, rot, parent)

	body = ball("Body", shape["at"], shape["body"], SKIN, root, Matrix.Rotation(-shape["lean"], 4, "X"))

	if "abdomen" in shape:
		ball("Abdomen", *shape["abdomen"])

	def skin(side, height):  # just under the body's side, height from -1 (its bottom) to 1 (its top)
		size = body["size"] / 2
		return body["cf"] @ V((side * size.x * math.sqrt(1 - height ** 2) * 0.88, height * size.y, 0))

	# --- head
	at, r = V(shape["headAt"]), shape["head"] / 2  # r: the scale of the face and antennae
	skull = V(shape.get("skull", (2 * r,) * 3))
	half, brim = skull / 2, shape.get("brim", 0.52)
	head = ball("Head", at, skull, SKIN)
	helmet = {"name": "Helmet", "kind": "model", "kids": []}  # its own group, so a bare-headed ant only drops this
	root["kids"].append(helmet)
	ball("Shell", at + V((0, (brim + 0.04) * half.y, 0)), (1.86 * half.x, 1.2 * half.y, 1.86 * half.z), STEEL, helmet)
	rim = at + V((0, brim * half.y, 0))
	stick("Brim", rim, rim + V((0, 0.09, 0)), 2.3 * half.x, STEEL, helmet)
	for s, side in ((1, "Right"), (-1, "Left")):
		eye = at + V((s * shape.get("eyes", 0.43 * r), 0.06 * half.y, -0.66 * half.z))
		ball("Eye", eye, 0.84 * r, WHITE, head)
		ball("Pupil", eye + V((s * -0.03, -0.01, -0.29 * r)), 0.34 * r, BLACK, head)
		ball(side + " Eyelid", eye + V((0, 0.26 * r, 0.01)), (0.92 * r, 0.5 * r, 0.92 * r), LID, head)
		if "antennae" in shape:
			continue
		base = at + V((s * 0.3 * half.x, 0.9 * half.y, -0.3 * half.z))
		line = [base + V((s * x, y, z)) * r for x, y, z in ((0, 0, 0), (0.08, 0.7, -0.05), (0.25, 1.1, -0.35), (0.48, 1.15, -0.8), (0.65, 0.9, -1.15))]
		for a, b, width in zip(line, line[1:], (0.12, 0.11, 0.1, 0.08)):
			stick("Antenna", a, b + (b - a).normalized() * width * 0.4, width, SKIN, head)
	if "antennae" in shape:
		scaled = lambda v: V([a * b for a, b in zip(v, shape["antennae"])])
		part("Antenna", "mesh", at + V((0, 0.8 * half.y, -0.1)) + scaled(MESH_MID - MESH_ROOT), scaled(MESH_SIZE), SKIN, None, head)
	part("Mouth", "block", at + V((0, -0.52 * half.y, -0.86 * half.z)), (0.26, 0.05, 0.08), BLACK, None, head)

	# --- arms: one stick a finger. The left upper hand holds the flag, the right upper one is the one that swings.
	def arm(upper, lower, side, height, toElbow, toWrist, width):
		shoulder = skin(side, height)
		elbow = shoulder + V((side * toElbow[0], *toElbow[1:]))
		wrist = elbow + V((side * toWrist[0], *toWrist[1:]))
		stick(upper, shoulder, elbow, width)
		d = (wrist - elbow).normalized()
		f = stick(lower, elbow - d * width * 0.4, wrist, width * 0.95)
		return f, wrist, d

	def openHand(f, wrist, d, side):
		ball("Hand", wrist, 0.24, SKIN, f)
		for spread in (-0.45, 0.15):  # two fingers and a thumb
			stick("Finger", wrist, wrist + (d + V((side * 0.1, 0, spread))).normalized() * 0.32, 0.09, SKIN, f)
		stick("Finger", wrist, wrist + (d * 0.35 + V((-side * 0.35, 0, -0.8))).normalized() * 0.27, 0.09, SKIN, f)

	for side in (1, -1):
		openHand(*arm("Arm", "Forearm", side, 0.1, (0.4, -0.35, 0), (0.12, -0.5, -0.25), 0.15), side)
	openHand(*arm("WeaponArm", "WeaponForearm", 1, 0.5, (0.55, -0.3, 0), (0.25, -0.5, -0.3), 0.16), 1)
	f, wrist, _ = arm("FlagArm", "FlagForearm", -1, 0.5, (0.55, -0.3, 0), (0.25, 0.1, -0.5), 0.16)
	ball("Hand", wrist, 0.24, SKIN, f)
	pole = wrist + V((-0.13, 0, -0.06))
	for y in (0.06, -0.05):
		stick("Finger", wrist + V((0.02, y, -0.1)), pole + V((-0.09, y, -0.07)), 0.09, SKIN, f)
	stick("Finger", wrist + V((0, 0, 0.08)), pole + V((-0.07, 0, 0.08)), 0.09, SKIN, f)
	stick("Pole", (pole.x, 0.7, pole.z), (pole.x, 4.6, pole.z), 0.08, WOOD)
	part("Banner", "block", (pole.x, 4.2, pole.z + 0.5), (0.04, 0.68, 0.98), FLAG)
	part("Mark", "block", (pole.x, 4.2, pole.z + 0.5), (0.06, 0.27, 0.27), MARK)

	# --- legs: two toes a foot
	for s in (1, -1):
		half = body["size"] / 2
		hip = body["cf"] @ V((s * half.x * shape["hip"], -half.y * 0.6, 0))
		ankle = V((hip.x + s * 0.12, 0.12, hip.z))
		knee = (hip + ankle) / 2 + V((s * 0.05, 0.02, -0.12))
		d = (ankle - knee).normalized()
		stick("Leg", hip, knee, 0.22)
		stick("Shin", knee - d * 0.09, ankle, 0.2)
		for t in (1, -1):
			ball("Foot", ankle + V((t * 0.09, -0.03, -0.17)), (0.2, 0.18, 0.62), SKIN, root, Matrix.Rotation(t * -0.3, 4, "Y"))

	# --- self-check: what BugAnim and the sketches need
	names = [p["name"] for p in parts]
	for n, count in {"Body": 1, "Head": 1, "Mouth": 1, "Eye": 2, "Pupil": 2, "Arm": 2, "Forearm": 2, "WeaponArm": 1, "WeaponForearm": 1,
		"FlagArm": 1, "FlagForearm": 1, "Leg": 2, "Shin": 2, "Hand": 4, "Finger": 12, "Foot": 4, "Antenna": 1 if "antennae" in shape else 8, "Banner": 1}.items():
		assert names.count(n) == count, (n, names.count(n))
	assert all(abs(p["cf"].to_3x3().determinant() - 1) < 1e-4 for p in parts), "a rotation, never mirrored"
	assert abs(min(p["cf"].translation.y - p["size"].y / 2 for p in parts if p["name"] == "Foot")) < 0.01, "stands on the ground"
	return root, parts


def xml(it):
	if it["kind"] == "model":
		e = f'<Item class="Model"><Properties><string name="Name">{it["name"]}</string></Properties>'
	else:
		R, c, mesh = it["cf"].to_3x3(), it["color"], it["kind"] == "mesh"
		if mesh:  # the 3D Importer gave the .obj half a turn about Y: turn it back
			R = R @ Matrix.Diagonal((-1, 1, -1))
		cf = "".join(f"<{t}>{v:.6f}</{t}>" for t, v in zip("XYZ", it["cf"].translation)) + "".join(f"<R{i}{j}>{R[i][j]:.7f}</R{i}{j}>" for i in range(3) for j in range(3))
		size, full = ("".join(f"<{t}>{v:.5f}</{t}>" for t, v in zip("XYZ", s)) for s in (it["size"], MESH_SIZE))
		e = (f'<Item class="{"MeshPart" if mesh else "Part"}"><Properties><string name="Name">{it["name"]}</string>'
			'<bool name="Anchored">true</bool><bool name="CanCollide">false</bool><bool name="CanTouch">false</bool><bool name="CastShadow">false</bool>'
			f'<CoordinateFrame name="CFrame">{cf}</CoordinateFrame><Color3uint8 name="Color3uint8">{0xFF000000 | c[0] << 16 | c[1] << 8 | c[2]}</Color3uint8>'
			'<token name="Material">272</token><token name="TopSurface">0</token><token name="BottomSurface">0</token>'
			+ (f'<Content name="MeshId"><url>{ANTENNAE}</url></Content><Vector3 name="InitialSize">{full}</Vector3>' if mesh else f'<token name="shape">{2 if it["kind"] == "cylinder" else 1}</token>')
			+ f'<Vector3 name="size">{size}</Vector3></Properties>')
		if it["kind"] == "ball":  # a sphere mesh, so it can be an ellipsoid
			e += '<Item class="SpecialMesh"><Properties><string name="Name">Mesh</string><token name="MeshType">3</token></Properties></Item>'
	return e + "".join(xml(k) for k in it["kids"]) + "</Item>\n"


def render(parts):  # one row of the sheet
	bpy.ops.wm.read_factory_settings(use_empty=True)
	scene = bpy.context.scene
	to_blender = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))  # (x, y, z) -> (x, -z, y)
	worn = []
	for p in parts:
		turn = Matrix()
		if p["kind"] == "ball":
			bpy.ops.mesh.primitive_uv_sphere_add(radius=0.5, segments=40, ring_count=20)
		elif p["kind"] == "cylinder":
			bpy.ops.mesh.primitive_cylinder_add(radius=0.5, depth=1, vertices=32)
			turn = Matrix.Rotation(math.pi / 2, 4, "Y")
		elif p["kind"] == "mesh":
			me = bpy.data.meshes.new("Antennae")
			me.from_pydata(MESH, [], faces)
			ob = bpy.data.objects.new("Antennae", me)
			scene.collection.objects.link(ob)
			bpy.context.view_layer.objects.active = ob
			ob.select_set(True)
		else:
			bpy.ops.mesh.primitive_cube_add(size=1)
		ob = bpy.context.view_layer.objects.active
		if p["kind"] != "block":
			bpy.ops.object.shade_smooth_by_angle(angle=0.7)
		ob.matrix_world = to_blender @ p["cf"] @ Matrix.Diagonal((*p["size"], 1)) @ turn
		ob.color = (*[(c / 255 / 12.92 if c <= 10 else ((c / 255 + 0.055) / 1.055) ** 2.4) for c in p["color"]], 1)
		if p["name"] in ("Shell", "Brim"):
			worn.append(ob)
	scene.render.engine = "BLENDER_WORKBENCH"
	sh = scene.display.shading
	sh.light, sh.color_type, sh.show_cavity, sh.cavity_type, sh.show_specular_highlight = "STUDIO", "OBJECT", True, "BOTH", False
	scene.display.render_aa = "16"
	scene.world = bpy.data.worlds.new("World")
	scene.world.color = (0.72, 0.7, 0.66)
	scene.render.resolution_x, scene.render.resolution_y = W, H
	scene.view_settings.view_transform, scene.view_settings.exposure = "Standard", 0.9
	cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
	cam.data.type, cam.data.ortho_scale, cam.data.clip_end = "ORTHO", 5.4, 200
	scene.collection.objects.link(cam)
	scene.camera = cam
	scene.render.filepath = os.path.join(bpy.app.tempdir, "view.png")
	row = []
	for yaw, helmet in VIEWS:
		for ob in worn:
			ob.hide_render = not helmet
		cam.matrix_world = Matrix.Translation((0, 0, 2.5)) @ Matrix.Rotation(yaw + math.pi, 4, "Z") @ Matrix.Translation((0, -50, 0)) @ Matrix.Rotation(math.pi / 2, 4, "X")
		bpy.ops.render.render(write_still=True)
		img = bpy.data.images.load(scene.render.filepath)
		row.append(numpy.array(img.pixels[:], dtype=numpy.float32).reshape(H, W, 4))
		bpy.data.images.remove(img)
	return numpy.concatenate(row, axis=1)


rows = []
for name, shape in SHAPES.items():
	root, parts = build(shape)
	os.makedirs(os.path.join(OUT, name), exist_ok=True)
	with open(os.path.join(OUT, name, "Ant.rbxmx"), "w", encoding="utf8") as f:
		f.write('<roblox version="4">\n' + xml(root) + "</roblox>\n")
	if name == CHOSEN:
		rows.append(render(parts))
	print("built", name, "ant:", len(parts), "parts")
sheet = bpy.data.images.new("Sheet", W * len(VIEWS), H * len(rows))
sheet.pixels = numpy.concatenate(rows[::-1], axis=0).ravel()  # pixels run from the bottom row up
sheet.filepath_raw, sheet.file_format = os.path.join(OUT, "sheet.png"), "PNG"
sheet.save()
