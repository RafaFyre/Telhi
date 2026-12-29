# Builds the Ant (the character model the ant units share) from named parts, after the pencil sketches, and renders four views of it; or, with "-- bearer",
# the Ant Banner Bearer: the same ant, three hands on the pole of a big war flag (the fourth fights).
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b -P tools/build-ant.py [-- bearer]
#   ->  src/shared/Models/Bugs/Ant.rbxmx, assets/models/ant/sheet.png (front, left, three-quarter, back);
#       the bearer's are Ant Banner Bearer.rbxmx (once BANNER_HEAD is filled), bearer.png and BannerHead.obj
# To fill BANNER_HEAD: import BannerHead.obj with Studio's 3D Importer, copy the MeshPart's MeshId here, run this again.
# The shapes tried on the way here are in
# assets/models/ant/<shape>, with the script that built them, build-ant-variants.py.
# Roblox space, as in build-mereum.py: it stands on y = 0 facing -Z; its right is +X. Limbs carry the names BugAnim looks for.
import math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bmesh, bpy, numpy
from mathutils import Matrix, Vector as V
import matte

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "models", "ant")
BEARER = "bearer" in sys.argv
NAME, SHEET, TALL = ("Ant Banner Bearer", "bearer.png", 12.8) if BEARER else ("Ant", "sheet.png", 4.9)  # TALL: studs a view shows
SKIN, LID, WHITE, BLACK = (24, 22, 26), (46, 43, 50), (245, 242, 235), (8, 6, 10)
STEEL, GOLD, FLAG = (95, 98, 105), (240, 190, 40), (190, 30, 30)  # FLAG: only for the views, the game paints every Banner its team's color
ANTENNAE = "rbxassetid://138882180858686"  # Mereum's uploaded mesh (MESH_IDS in build-mereum.py), both in one
BANNER_HEAD = "rbxassetid://134118680813596"  # the ant's head on the banner
ANTENNAE_SCALE = (0.75, 0.32, 0.75)  # far shorter than his, but not as much thinner
VIEWS = [0, math.pi / 2, math.pi / 5, math.pi]  # the camera's turn about it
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

root = {"name": NAME, "kind": "model", "kids": []}
parts = []


def part(name, kind, at, size, color=SKIN, rot=None, parent=root):
	p = {"name": name, "kind": kind, "cf": Matrix.Translation(V(at)) @ (rot or Matrix()).to_4x4(), "size": V(size), "color": color, "kids": []}
	parent["kids"].append(p)
	parts.append(p)
	return p


def stick(name, a, b, width, parent=root, color=SKIN):  # a cylinder from a to b (Roblox cylinders run along X)
	a, b = V(a), V(b)
	x = (b - a).normalized()
	z = x.cross(V((0, 0, 1)) if abs(x.z) < 0.9 else V((0, 1, 0))).normalized()
	return part(name, "cylinder", (a + b) / 2, ((b - a).length, width, width), color, Matrix((x, z.cross(x), z)).transposed(), parent)


def ball(name, at, size, color=SKIN, parent=root, rot=None):
	return part(name, "ball", at, (size,) * 3 if isinstance(size, (int, float)) else size, color, rot, parent)


# --- body
body = ball("Body", (0, 2.085, 0.1), (1.05, 1.88, 1.0), SKIN, root, Matrix.Rotation(-0.2, 4, "X"))  # its top tips forward
ball("Abdomen", (0, 1.6, 0.285), (1.0, 0.9, 1.0))


def skin(side, height):  # just under the body's side, height from -1 (its bottom) to 1 (its top)
	half = body["size"] / 2
	return body["cf"] @ V((side * half.x * math.sqrt(1 - height ** 2) * 0.88, height * half.y, 0))


# --- head: a small, flat skull, so the eyes stick out as Mereum's do
# In the game his eyes are the bee's and his arms the Beetle's and the Major's: run node tools/finish-bugs.mjs after this script
HEAD = V((0, 3.1, -0.2))
head = ball("Head", HEAD, (1.2, 1.02, 0.98))
for s, side in ((1, "Right"), (-1, "Left")):
	eye = HEAD + V((s * 0.34, 0.03, -0.32))
	ball("Eye", eye, 0.57, WHITE, head)
	ball("Pupil", eye + V((s * -0.03, -0.01, -0.2)), 0.23, BLACK, head)
	ball(side + " Eyelid", eye + V((0, 0.175, 0.01)), (0.62, 0.34, 0.62), LID, head)
scaled = lambda v: V([a * b for a, b in zip(v, ANTENNAE_SCALE)])
part("Antenna", "mesh", HEAD + V((0, 0.41, -0.1)) + scaled(MESH_MID - MESH_ROOT), scaled(MESH_SIZE), SKIN, None, head)
part("Mouth", "block", HEAD + V((0, -0.265, -0.42)), (0.26, 0.05, 0.08), BLACK, None, head)


# --- arms, hanging slack: two fingers and a thumb a hand, one stick each
def arm(upper, lower, side, height, toElbow, toWrist, width, parent=root):
	shoulder = skin(side, height)
	toElbow, toWrist = (V((side * x, y, z)) for x, y, z in (toElbow, toWrist))
	hinge = toElbow.cross(toWrist).normalized()
	assert hinge.x > 0.8, "the elbow folds forward, not sideways (BugAnim bends it the way it's bent at rest)"
	elbow, d = shoulder + toElbow, toWrist.normalized()
	wrist = elbow + toWrist
	stick(upper, shoulder, elbow, width, parent)
	f = stick(lower, elbow - d * width * 0.4, wrist, width * 0.95, parent)
	ball("Hand", wrist, 0.24, SKIN, f)
	for spread in (-0.35, 0.15):
		stick("Finger", wrist, wrist + (d + V((0, 0, spread))).normalized() * 0.32, 0.09, f)
	stick("Finger", wrist, wrist + (d * 0.7 + V((-side * 0.2, 0, -0.7))).normalized() * 0.27, 0.09, f)


LOWER = (-0.05, (0.11, -0.38, 0.05), (0.1, -0.4, -0.14), 0.15)
UPPER = (0.5, (0.22, -0.46, 0.05), (0.2, -0.46, -0.16), 0.16)
if not BEARER:
	arm("WeaponArm", "WeaponForearm", 1, *UPPER)  # the one that swings
left = {"name": "LeftUpperArm", "kind": "model", "kids": []}  # grouped, so BugAnim tells it from the lower left arm
root["kids"].append(left)
POLE = V((-0.42, 1.5, -0.5))  # where the lowest hand holds it, in front of his belly
LEAN = V((-0.4, 1.6, -0.2)).normalized()  # it slants up past his left cheek, so the right hand reaches it too


def grip(side, side_height, up, upper, lower, hint, width, parent):  # an arm whose hand is closed on the pole, `up` studs along it. FlagArm: BugAnim holds it still
	hold = POLE + LEAN * up
	near = lambda x, y, z: hold + V((x, 0, z)) + LEAN * y
	shoulder, wrist = skin(side, side_height), near(0.06, 0, 0.14)
	way = wrist - shoulder
	d = way.length
	assert d < upper + lower, ("the hand reaches the pole", d)
	along = (upper ** 2 - lower ** 2 + d ** 2) / (2 * d)
	way.normalize()
	out = V(hint)  # which way the elbow points
	out = (out - way * out.dot(way)).normalized()
	elbow = shoulder + way * along + out * math.sqrt(upper ** 2 - along ** 2)
	for egg in parts[:2]:  # the Body and the Abdomen
		for i in range(11):
			q = egg["cf"].inverted() @ elbow.lerp(wrist, i / 10)
			assert sum((c / (s / 2 + width * 0.4)) ** 2 for c, s in zip(q, egg["size"])) > 1, (side, i, "the forearm goes round him, not through")
	stick("FlagArm", shoulder, elbow, width, parent)
	f = stick("FlagForearm", elbow - (wrist - elbow).normalized() * width * 0.4, wrist, width * 0.95, parent)
	ball("Hand", wrist, 0.24, SKIN, f)
	for y in (0.05, -0.06):
		stick("Finger", near(-0.08, y, 0.1), near(-0.06, y, -0.1), 0.09, f)
	stick("Finger", near(0.14, 0, 0.08), near(0.07, 0, -0.1), 0.09, f)


if BEARER:
	grip(-1, 0.5, 1.25, 0.51, 0.53, (-0.5, -1, 0.3), 0.16, left)
	grip(1, 0.5, 0.6, 0.671, 0.824, (-0.1, -0.35, -0.57), 0.16, root)  # reaches across his chest, so it's longer
	arm("WeaponArm", "WeaponForearm", 1, *LOWER)  # the free one, so it's the one that swings
else:
	arm("Arm", "Forearm", -1, *UPPER, left)
for side, name in ((1, "RightLowerArm"), (-1, "LeftLowerArm")):  # by that name, their swing trails the upper pair's
	if BEARER and side > 0:
		continue  # his is the WeaponArm
	lower = {"name": name, "kind": "model", "kids": []}
	root["kids"].append(lower)
	if BEARER:
		grip(-1, -0.05, 0, 0.42, 0.44, (-0.7, -1, 0), 0.15, lower)
	else:
		arm("Arm", "Forearm", side, *LOWER, lower)

# --- legs: two toes a foot
for s in (1, -1):
	half = body["size"] / 2
	hip = body["cf"] @ V((s * half.x * 0.5, -half.y * 0.6, 0))
	ankle = V((hip.x + s * 0.12, 0.12, hip.z))
	knee = (hip + ankle) / 2 + V((s * 0.05, 0.02, -0.12))
	d = (ankle - knee).normalized()
	stick("Leg", hip, knee, 0.22)
	stick("Shin", knee - d * 0.09, ankle, 0.2)
	for t in (1, -1):
		ball("Foot", ankle + V((t * 0.09, -0.03, -0.17)), (0.2, 0.18, 0.62), SKIN, root, Matrix.Rotation(t * -0.3, 4, "Y"))

# --- the war flag: 6 studs by 3.8, high over everyone's heads. It streams back and across him, so it shows from the
# front and the side; upright strips make the ripple, round one wide flat strip for the emblem.
if BEARER:
	TOP, TALLNESS, MIDDLE = 9.3, 3.8, 7.3  # studs along the pole from the lowest hand
	frame = Matrix.Translation(POLE) @ V((0, 1, 0)).rotation_difference(LEAN).to_matrix().to_4x4()
	stick("Pole", POLE - LEAN * 0.3, POLE + LEAN * TOP, 0.14, root, STEEL)
	ball("Pole", POLE + LEAN * (TOP + 0.1), (0.26, 0.5, 0.26), STEEL, root, frame.to_3x3().to_4x4())
	at = V((0, MIDDLE, 0))
	for yaw, long in ((-1.1, 0.45), (-1.3, 0.45), (-1.1, 0.45), (-0.85, 0.45), (-0.65, 2.4), (-0.85, 0.45), (-1.1, 0.45), (-1.3, 0.45), (-1.1, 0.45)):
		turn = Matrix.Rotation(yaw, 4, "Y")
		way = turn @ V((long, 0, 0))
		strip = frame @ Matrix.Translation(at + way / 2) @ turn
		part("Banner", "block", strip.translation, (long + 0.04, TALLNESS, 0.07), FLAG, strip.to_3x3())
		at += way
		if long > 1:
			emblem = strip
	# The emblem, a gold ant's head, lies flat on the cloth, on both sides. All Mark: an Eye would blink.
	# No white disc behind it: on the enemy's red that looks like the Nazi flag.
	flat = emblem.to_3x3().to_4x4()
	# The head: a cylinder pressed to an oval, two more cut out of it for the eyes, so the flag's own cloth shows through.
	WIDE, HIGH, DEEP, HOLE = 2.2, 1.2, 0.174, 0.23

	def cylinder(x, y, wide, high, deep):
		bpy.ops.mesh.primitive_cylinder_add(radius=0.5, depth=1, vertices=64, location=(x, y, 0))
		bpy.context.object.scale = (wide, high, deep)
		return bpy.context.object

	skull = cylinder(0, 0, WIDE, HIGH, DEEP)
	for x in (1, -1):
		cut = skull.modifiers.new("Eye", "BOOLEAN")
		cut.operation, cut.solver, cut.object = "DIFFERENCE", "EXACT", cylinder(x * 0.6, 0.06, HOLE * 2, HOLE * 2, 1)
	bm = bmesh.new()
	bm.from_object(skull, bpy.context.evaluated_depsgraph_get())
	bm.transform(skull.matrix_world)
	bmesh.ops.triangulate(bm, faces=bm.faces)
	volume = math.pi * DEEP * (WIDE * HIGH / 4 - 2 * HOLE ** 2)
	assert all(e.is_manifold for e in bm.edges) and abs(bm.calc_volume() / volume - 1) < 0.01, "a closed head with both eyes cut right through"
	headMesh = [v.co.copy() for v in bm.verts], [[v.index for v in f.verts] for f in bm.faces]
	bm.free()
	with open(os.path.join(OUT, "BannerHead.obj"), "w") as f:
		f.write("o BannerHead\n" + "".join("v %.6f %.6f %.6f\n" % tuple(v) for v in headMesh[0]) + "g BannerHead\n" + "".join("f %d %d %d\n" % tuple(i + 1 for i in face) for face in headMesh[1]))
	size = V((WIDE, HIGH, DEEP))
	skull = part("Mark", "mesh", emblem @ V((0, -0.75, 0)), size, GOLD, flat)
	skull["mesh"] = BANNER_HEAD, size, [V([a / b for a, b in zip(v, size)]) for v in headMesh[0]], headMesh[1]
	for x in (1, -1):
		# Both antennae, his own mesh pressed flat, once a side: they narrow smoothly to a point.
		size = (1.9, 1.6, 0.05)
		part("Mark", "mesh", emblem @ V((0, 0.45, x * 0.062)), size, GOLD, flat)
		# Blown up this much its tips are blunt, so a needle carries each on to a point.
		ring = lambda low, high: [V((v.x * size[0], v.y * size[1] + 0.45, 0)) for v in MESH if v.x * x > 0 and low <= v.y <= high]
		tip, below = ring(0.47, 0.5), ring(0.3, 0.42)
		wide = max(v.x for v in tip) - min(v.x for v in tip)
		tip, below = (sum(r, V((0, 0, 0))) / len(r) for r in (tip, below))
		way = tip - below
		ball("Mark", emblem @ tip, (max(wide, 0.06), 0.6, 0.174), GOLD, root, flat @ Matrix.Rotation(math.atan2(-way.x, way.y), 4, "Z"))

# --- self-check: what BugAnim and the sketches need
names = [p["name"] for p in parts]
for n, count in {"Body": 1, "Head": 1, "Mouth": 1, "Eye": 2, "Pupil": 2, "Arm": 0 if BEARER else 3, "Forearm": 0 if BEARER else 3, "FlagArm": 3 if BEARER else 0, "FlagForearm": 3 if BEARER else 0, "WeaponArm": 1, "WeaponForearm": 1,
	"Leg": 2, "Shin": 2, "Hand": 4, "Finger": 12, "Foot": 4, "Antenna": 1}.items():
	assert names.count(n) == count, (n, names.count(n))
assert all(abs(p["cf"].to_3x3().determinant() - 1) < 1e-4 for p in parts), "a rotation, never mirrored"
assert abs(min(p["cf"].translation.y - p["size"].y / 2 for p in parts if p["name"] == "Foot")) < 0.01, "stands on the ground"


# --- the Roblox model
def xml(it):
	if it["kind"] == "model":
		e = f'<Item class="Model"><Properties><string name="Name">{it["name"]}</string></Properties>'
	else:
		R, c, mesh = it["cf"].to_3x3(), it["color"], it["kind"] == "mesh"
		meshId, uploaded = it.get("mesh", (ANTENNAE, MESH_SIZE))[:2]
		if mesh:  # the 3D Importer gave the .obj half a turn about Y: turn it back
			R = R @ Matrix.Diagonal((-1, 1, -1))
		cf = "".join(f"<{t}>{v:.6f}</{t}>" for t, v in zip("XYZ", it["cf"].translation)) + "".join(f"<R{i}{j}>{R[i][j]:.7f}</R{i}{j}>" for i in range(3) for j in range(3))
		size, full = ("".join(f"<{t}>{v:.5f}</{t}>" for t, v in zip("XYZ", s)) for s in (it["size"], uploaded))
		e = (f'<Item class="{"MeshPart" if mesh else "Part"}"><Properties><string name="Name">{it["name"]}</string>'
			'<bool name="Anchored">true</bool><bool name="CanCollide">false</bool><bool name="CanTouch">false</bool><bool name="CastShadow">false</bool>'
			f'<CoordinateFrame name="CFrame">{cf}</CoordinateFrame><Color3uint8 name="Color3uint8">{0xFF000000 | c[0] << 16 | c[1] << 8 | c[2]}</Color3uint8>'
			f'<token name="Material">{matte.of(it["name"], c)}</token><token name="TopSurface">0</token><token name="BottomSurface">0</token>'
			+ (f'<Content name="MeshId"><url>{meshId}</url></Content><Vector3 name="InitialSize">{full}</Vector3>' if mesh else f'<token name="shape">{2 if it["kind"] == "cylinder" else 1}</token>')
			+ f'<Vector3 name="size">{size}</Vector3></Properties>')
		if it["kind"] == "ball":  # a sphere mesh, so it can be an ellipsoid
			e += '<Item class="SpecialMesh"><Properties><string name="Name">Mesh</string><token name="MeshType">3</token></Properties></Item>'
	return e + "".join(xml(k) for k in it["kids"]) + "</Item>\n"


WALK = '<Item class="StringValue"><Properties><string name="Name">Walk</string><string name="Value">generic</string></Properties></Item>\n'  # its walk, in Walk.gaits
if BEARER and not BANNER_HEAD:
	print(NAME + ".rbxmx left as it was: BANNER_HEAD isn't filled")
else:
	with open(os.path.join(ROOT, "src", "shared", "Models", "Bugs", NAME + ".rbxmx"), "w", encoding="utf8") as f:
		f.write('<roblox version="4">\n' + xml(root).removesuffix("</Item>\n") + WALK + "</Item>\n</roblox>\n")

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
	elif p["kind"] == "mesh":
		me = bpy.data.meshes.new("Antennae")
		me.from_pydata(*(p["mesh"][2], [], p["mesh"][3]) if "mesh" in p else (MESH, [], faces))
		ob = bpy.data.objects.new("Antennae", me)
		scene.collection.objects.link(ob)
		bpy.context.view_layer.objects.active = ob
		ob.select_set(True)
	else:
		bpy.ops.mesh.primitive_cube_add(size=1)
	ob = bpy.context.view_layer.objects.active
	if p["kind"] != "block":
		bpy.ops.object.shade_smooth_by_angle(angle=0.7)
	ob.matrix_world = TO_BLENDER @ p["cf"] @ Matrix.Diagonal((*p["size"], 1)) @ turn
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
cam.data.type, cam.data.ortho_scale, cam.data.clip_end = "ORTHO", TALL, 200
scene.collection.objects.link(cam)
scene.camera = cam
scene.render.filepath = os.path.join(bpy.app.tempdir, "view.png")
row = []
for yaw in VIEWS:
	cam.matrix_world = Matrix.Translation((0, 0, TALL * 0.49 if BEARER else 2.2)) @ Matrix.Rotation(yaw + math.pi, 4, "Z") @ Matrix.Translation((0, -50, 0)) @ Matrix.Rotation(math.pi / 2, 4, "X")
	bpy.ops.render.render(write_still=True)
	img = bpy.data.images.load(scene.render.filepath)
	row.append(numpy.array(img.pixels[:], dtype=numpy.float32).reshape(H, W, 4))
	bpy.data.images.remove(img)
sheet = bpy.data.images.new("Sheet", W * len(row), H)
sheet.pixels = numpy.concatenate(row, axis=1).ravel()
sheet.filepath_raw, sheet.file_format = os.path.join(OUT, SHEET), "PNG"
sheet.save()
print("built the ant:", len(parts), "parts ->", OUT)
