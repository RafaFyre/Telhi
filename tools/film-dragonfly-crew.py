# Films a dragonfly with its crew in a fight, with the real meshes, before the dragonfly's are uploaded.
# Usage: node tools/film-hero.mjs --crew "Dragonfly Gunship" 10 crew.json
#        blender -b --factory-startup --python-exit-code 1 -P tools/film-dragonfly-crew.py -- crew.json "Dragonfly Gunship" <folder> <view> [first] [last] [every]
# view: quarter, side, back, top or low: round him; or fight: from above, with whom he fights.
# Pictures on the ants' clothes and on him are laid on; the ants' own arms, whose files have other names, are drawn as rounded sticks.
import json, math, os, re, sys
import bpy, bmesh
from mathutils import Matrix, Vector as V

data, unit, out, view, *span = sys.argv[sys.argv.index("--") + 1:]
first, last, every = [int(n) for n in span] + [0, 10**6, 1][len(span):]
film = json.load(open(data))
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
UP = os.path.join(ROOT, "assets", "models", "big-bugs-upload")
BODY, WINGS = {"Gunship": ("Wide", "Square"), "Fighter": ("Regular", "Sharp"), "Bomber": ("Regular", "Square"), "Dropship": ("Wide", "Sharp")}[unit.split()[-1]]
to_blender = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
frame_of = lambda n: Matrix(((*n[3:6], n[0]), (*n[6:9], n[1]), (*n[9:12], n[2]), (0, 0, 0, 1)))
ids = {}
for f, folder in (("ids.txt", ""), ("guns/ids.txt", "guns")):
	for l in open(os.path.join(UP, f), encoding="utf8"):
		if " = " in l:
			name, i = l.strip().split(" = ")
			ids[re.sub(r"\D", "", i)] = os.path.join(UP, "weapons" if name.startswith("BB_weapon") else folder, name + ".obj")
DRAGON = {"Body": BODY + "Body", "Stripes": BODY + "Stripes", "Neck": "Band", "Band": "Band", "Head": "Head", "Eye": "Round", "Pupil": "Pupil", "Right Eyelid": "Eyelid", "Left Eyelid": "Eyelid", "Maw": "Block", "Mandible": "Mandible",
	"Leg": "Block", "Shin": "Block", "Foot": "Block", "Hinge": "Block", "Wing": WINGS + "Wing", "Veins": WINGS + "Veins", "Saddle": BODY + "Saddle", "Seats": BODY + "Seats", "Straps": BODY + "Straps", "Stirrup": "Stirrup"}
ANT = {"Body": "Body", "Head": "Head", "WeaponArm": "Arm", "Arm": "Arm", "WeaponForearm": "Forearm", "Forearm": "Forearm", "Leg": "Leg", "Shin": "Shin"}

scene = bpy.context.scene
for ob in list(scene.objects):
	bpy.data.objects.remove(ob)
materials, pictures, meshes = {}, {}, {}


def material(color, picture=None, clear=1):
	key = tuple(color), picture, clear
	if key not in materials:
		mat = materials[key] = bpy.data.materials.new(str(key))
		c = [((x / 255 + 0.055) / 1.055) ** 2.4 for x in color]
		mat.diffuse_color = (*c, clear)
		if picture:
			mat.use_nodes = True
			node = mat.node_tree.nodes.new("ShaderNodeTexImage")
			img = bpy.data.images.load(picture)
			px = list(img.pixels)  # over its color, as the game lays it on
			import numpy as np
			a = np.array(px).reshape(-1, 4)
			a[:, :3] = a[:, :3] * a[:, 3:] + np.array(color) / 255 * (1 - a[:, 3:])
			a[:, 3] = 1
			img.pixels = a.ravel().tolist()
			node.image = img
			mat.node_tree.nodes.active = node
			mat.diffuse_color = (1, 1, 1, clear)
	return materials[key]


def mesh_of(file):  # by its .obj, squared to a unit box. In the game's axes: the exporters write them turned half round
	if file not in meshes:
		verts, uvs, faces, corners = [], [], [], []
		for l in open(file, encoding="utf8"):
			w = l.split()
			if not w:
				continue
			if w[0] == "v":
				verts.append(V([float(x) for x in w[1:4]]))
			elif w[0] == "vt":
				uvs.append((float(w[1]), float(w[2])))
			elif w[0] == "f":
				ks = [k.split("/") for k in w[1:]]
				faces.append([int(k[0]) - 1 for k in ks])
				corners += [uvs[int(k[1]) - 1] if len(k) > 1 and k[1] else (0, 0) for k in ks]
		lo, hi = (V([pick(v[i] for v in verts) for i in range(3)]) for pick in (min, max))
		mid, size = (lo + hi) / 2, hi - lo
		me = meshes[file] = bpy.data.meshes.new(os.path.basename(file))
		me.from_pydata([[(v[i] - mid[i]) / max(size[i], 1e-6) for i in range(3)] for v in verts], [], faces)
		layer = me.uv_layers.new(name="UVMap")
		for l, uv in zip(layer.data, corners):
			l.uv = uv
	return meshes[file]


def solid(kind):
	if kind not in meshes:
		bm = bmesh.new()
		if kind == "ball":
			bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=10, radius=0.5)
		elif kind == "rod":  # along its X
			bmesh.ops.create_cone(bm, cap_ends=True, segments=12, radius1=0.5, radius2=0.5, depth=1, matrix=Matrix.Rotation(math.pi / 2, 4, "Y"))
		else:
			bmesh.ops.create_cube(bm, size=1)
		me = meshes[kind] = bpy.data.meshes.new(kind)
		bm.to_mesh(me)
		if kind == "ball":
			me.shade_smooth()
	return meshes[kind]


antenna_ants = os.path.join(ROOT, "assets", "models", "mereum", "meshes", "Antennae.obj")
objects = []
riding = False
for p in film["parts"]:
	name, up, i = p["name"], p["up"], re.sub(r"\D", "", p["id"].split("//")[-1]) if p["id"] else ""
	riding = riding or up == "Riders"
	size, color, picture, clear, file, half = p["size"], p["color"], None, 1, None, False
	mine = len(objects) < next(k for k, q in enumerate(film["parts"]) if q["name"] == "Stirrup") + 2  # his own parts come first, then the crew's
	if i in ids and os.path.exists(ids[i]):
		file = ids[i]
		if "BB_weapon" in file:
			picture = os.path.join(UP, "weapons", "BB_weapon_Colors.png")
		elif "BB_gun" in file:
			picture = os.path.join(UP, "guns", "BB_gun_Shades.png")
	elif mine and p["kind"] == "mesh":
		piece = DRAGON.get(name) or ("Antennae" if up == "Head" else "Feeler") if name != "Tail" else ("Segment" if size[2] > 0.6 else "Block")
		file = os.path.join(UP, "dragonfly", f"BB_dragonfly_{piece}.obj")
		family = next((f for f in ("Regular", "Wide", "Square", "Sharp") if piece.startswith(f)), "")
		picture = None if piece.endswith("Veins") or piece in ("Round", "Pupil") else os.path.join(UP, "dragonfly", f"BB_dragonfly_{family}Colors.png")
		clear = 0.7 if name == "Wing" else 1
	elif name == "Armor" and up in ANT or name == "Foot" and p["kind"] == "mesh":
		file = os.path.join(UP, "ant-armor-1", f"BB_antarmor1_{ANT.get(up) if name == 'Armor' else 'Foot'}.obj")
		picture = os.path.join(UP, "ant-armor-1", "BB_antarmor1_Colors.png")
	elif name == "Antenna":
		file = antenna_ants
	ob = bpy.data.objects.new(name, mesh_of(file) if file else solid("ball" if p["kind"] == "mesh" else p["kind"]))
	scene.collection.objects.link(ob)
	if not ob.data.materials:
		ob.data.materials.append(None)
	ob.material_slots[0].link = "OBJECT"
	ob.material_slots[0].material = material(color, picture, clear)
	turned = Matrix.Rotation(math.pi, 4, "Y") if file and os.environ.get("TURN", "1") == "1" else Matrix()
	objects.append((ob, turned @ Matrix.Diagonal((*size, 1)) if file else Matrix.Diagonal((*size, 1))))

cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
scene.collection.objects.link(cam)
scene.camera = cam
cam.data.type, cam.data.clip_end = "ORTHO", 1000
scene.render.engine = "BLENDER_WORKBENCH"
shade = scene.display.shading
shade.light, shade.color_type, shade.show_cavity, shade.show_shadows, shade.show_object_outline = "STUDIO", "TEXTURE", True, view == "fight", False
scene.display.render_aa = "8"
scene.render.resolution_x, scene.render.resolution_y = 640, 400
scene.world = bpy.data.worlds.new("World")
shade.background_type, shade.background_color = "WORLD", (0.42, 0.52, 0.6)
scene.world.color = (0.42, 0.52, 0.6)
scene.view_settings.view_transform = "Standard"
os.makedirs(out, exist_ok=True)


def thing(kind, size, at, color):
	ob = bpy.data.objects.new("Thing", solid(kind).copy())
	scene.collection.objects.link(ob)
	ob.data.materials.clear()
	ob.data.materials.append(material(color))
	ob.matrix_world = to_blender @ Matrix.Translation(at) @ Matrix.Diagonal((*size, 1))
	return ob


if view in ("fight", "chase"):
	thing("box", (700, 1, 700), (0, -0.5, 0), (108, 124, 84))
	for i in range(-14, 15):
		for j in range(-14, 15):
			if (i + j) % 2:
				thing("box", (10, 0.1, 10), (i * 10, 0, j * 10), (100, 116, 78))
	for k in range(12):  # whom he fights: a knot of rodent-grey troops
		a = k * 2.4
		thing("ball", (1.3, 2.6, 1.3), (math.cos(a) * k * 0.45, 1.3, math.sin(a) * k * 0.45), (150, 130, 112))
beam = [thing("box", (0.14, 0.14, 2.2), (0, -50, 0), (255, 220, 90)) for _ in range(24)]
flash = [thing("ball", (0.9,) * 3, (0, -50, 0), (255, 230, 140)) for _ in range(6)]
bombs = [thing("ball", (0.5, 0.5, 1.1), (0, -50, 0), (70, 76, 52)) for _ in range(12)]
booms = [thing("ball", (1,) * 3, (0, -50, 0), (255, 170, 60)) for _ in range(12)]
AWAY = Matrix.Translation((0, 0, -500))
WAYS = {"quarter": (0.7, 0.32, 17), "side": (math.pi / 2, 0.06, 19), "back": (2.5, 0.35, 16), "top": (0.01, 1.35, 22), "low": (0.8, -0.35, 17), "left": (0.95, 0.12, 12), "close": (0.75, 0.3, 9), "tail": (2.6, 0.3, 10)}
body = next(k for k, p in enumerate(film["parts"]) if p["name"] == "Body")
for n in range(first, min(last, len(film["frames"])), every):
	for (ob, on), row in zip(objects, film["frames"][n]):
		ob.hide_render = not row[12]
		ob.matrix_world = to_blender @ frame_of(row) @ on
	t, used = (n + 1) / 30, dict.fromkeys(("beam", "flash", "bomb", "boom"), 0)
	for ob in beam + flash + bombs + booms:
		ob.matrix_world = AWAY

	def put(kind, pool, at, on):
		if used[kind] < len(pool):
			pool[used[kind]].matrix_world = to_blender @ at @ on
			used[kind] += 1
	for s in film["shots"]:
		a, b, bomb = V(s[1:4]), V(s[4:7]), s[7]
		k = (t - s[0]) / max((b - a).length / (40 if bomb else 120), 0.01)
		way = (b - a).to_track_quat("Z", "Y").to_matrix().to_4x4()
		if bomb:
			if 0 <= k < 1:
				put("bomb", bombs, Matrix.Translation(a.lerp(b, k)) @ way, Matrix.Diagonal((0.5, 0.5, 1.1, 1)))
			elif 0 <= k and t - s[0] < 0.9:
				put("boom", booms, Matrix.Translation(b), Matrix.Diagonal((*[1 + 9 * (t - s[0])] * 3, 1)))
		elif 0 <= k < 1:
			put("beam", beam, Matrix.Translation(a.lerp(b, k)) @ way, Matrix.Diagonal((0.14, 0.14, 2.2, 1)))
			if t - s[0] < 0.05:
				put("flash", flash, Matrix.Translation(a), Matrix.Diagonal((0.45, 0.45, 0.7, 1)))
	at = to_blender @ frame_of(film["frames"][n][body])
	if view == "fight":
		way = V((0.55, -0.75, 0.62)).normalized()
		mid, cam.data.ortho_scale = at.translation * 0.6, 56  # between the two
	else:
		yaw, down, cam.data.ortho_scale = WAYS[view]
		forward = at.to_3x3() @ V((0, 0, -1))
		facing = math.atan2(-forward.x, forward.y)
		way = Matrix.Rotation(facing, 3, "Z") @ V((-math.sin(yaw) * math.cos(down), math.cos(yaw) * math.cos(down), math.sin(down)))
		mid = at.translation + Matrix.Rotation(facing, 3, "Z") @ V((0, -1.6 if view not in ("close", "left") else 0.2, 1))
	cam.matrix_world = Matrix.Translation(mid + way * 300) @ way.to_track_quat("Z", "Y").to_matrix().to_4x4()
	scene.render.filepath = os.path.join(out, f"{view}{n:04d}.png")
	bpy.ops.render.render(write_still=True)
