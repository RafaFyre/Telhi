# Renders flipbook frames of every bug model in Blender: the bug is rebuilt from its .rbxmx, posed the way
# src/client/BugAnim.client.luau poses it (walk cycle, attack swing or ranged recoil), and shot with the same camera
# as tools/render-bug.js (orthographic, from the front, 30 degrees down), on transparent 256px PNGs, one set per team.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b -P tools/render-frames.py [-- Flea "Sword Flea"]
#   ->  assets/sprites/frames/<Name>/<team>_<front|left|back|right>_<walk|attack>_<n>.png
# Every frame of one view shares one framing, and every view one scale, so the bug doesn't jitter or resize.
# shortcut: Blocks, cylinders and sphere SpecialMeshes only; MeshScale and mesh files are ignored, like render-bug.js.
import math, os, sys
import xml.etree.ElementTree as ET
import bpy
from mathutils import Matrix, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BUGS = os.path.join(ROOT, "src", "shared", "Models", "Bugs")
OUT = os.path.join(ROOT, "assets", "sprites", "frames")
SIZE = 256
PITCH = math.radians(30)
# Camera yaw off dead-front, named by the side of the bug it sees (the bug faces -Z, its right is +X). Both sides,
# not one mirrored: the weapon and flag are on one side only.
VIEWS = {"front": 0, "left": math.pi / 2, "back": math.pi, "right": -math.pi / 2}
FLAG_TURN = math.radians(-45)
FLAGS = {"ally": (40, 90, 220), "enemy": (190, 30, 30)}  # keep in step with Config.Flags
RANGED = {"Rifle Flea", "Flea Gunner"}  # ranged = true in Config.Enemies
# BugAnim at full walk: legs swing sin(step + phase) * 0.6; four frames = a quarter cycle apart.
WALK = [i * math.pi / 2 for i in range(4)]
# BugAnim's swingAngle / recoilAngle at rest, windup peak, the hit, and halfway through recovery.
SWING = [0, 0.6, -1.4, -0.7]
RECOIL = [0, 0, 0.45, 0.225]

# Roblox is Y-up with -Z forward; Blender is Z-up. Roblox (x, y, z) -> Blender (x, -z, y).
C = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))


def srgb(c):  # 0-255 sRGB -> linear, for Blender colors
	c /= 255
	return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def load(name):
	parts = []
	for item in ET.parse(os.path.join(BUGS, name + ".rbxmx")).iter("Item"):
		if item.get("class") != "Part":
			continue
		props = item.find("Properties")
		get = lambda tag, n: props.find(f"{tag}[@name='{n}']")
		trans = get("float", "Transparency")
		if trans is not None and float(trans.text) >= 1:
			continue
		cf = get("CoordinateFrame", "CFrame")
		v = lambda t: float(cf.find(t).text)
		R = [v(t) for t in ("R00", "R01", "R02", "R10", "R11", "R12", "R20", "R21", "R22")]
		cframe = Matrix(((R[0], R[1], R[2], v("X")), (R[3], R[4], R[5], v("Y")), (R[6], R[7], R[8], v("Z")), (0, 0, 0, 1)))
		sz = get("Vector3", "size")
		size = Vector([float(sz.find(t).text) for t in "XYZ"])
		c = int(get("Color3uint8", "Color3uint8").text)
		shape = get("token", "shape")
		mesh = item.find("Item[@class='SpecialMesh']/Properties/token[@name='MeshType']")
		kind = "ball" if (mesh is not None and mesh.text == "3") or (shape is not None and shape.text == "0") else \
			"cylinder" if shape is not None and shape.text == "2" else "block"
		parts.append({"name": get("string", "Name").text, "cf": cframe, "size": size, "kind": kind,
			"color": ((c >> 16) & 255, (c >> 8) & 255, c & 255)})
	return parts


def around(pivot, angle, rest):  # BugAnim's around(): turn `rest` about the body's X axis through `pivot`
	return Matrix.Translation(pivot) @ Matrix.Rotation(angle, 4, "X") @ Matrix.Translation(-pivot) @ rest


def around_y(pivot, angle, rest):
	return Matrix.Translation(pivot) @ Matrix.Rotation(angle, 4, "Y") @ Matrix.Translation(-pivot) @ rest


def rig(parts):
	"""Rest offsets from Body plus each animated part's pivot and phase, as BugAnim.track works them out."""
	body = next(p for p in parts if p["name"] == "Body")
	inv = body["cf"].inverted()
	weapon, side, shoulder = [], 0, None
	for p in parts:
		p["rest"] = inv @ p["cf"]
		t = p["rest"].translation
		if p["name"] == "Leg":
			p["pivot"] = (p["rest"] @ Matrix.Translation((0, p["size"].y / 2, 0))).translation
			p["phase"] = 0 if (t.x > 0) == (t.z > 0) else math.pi
		elif p["name"] in ("Weapon", "WeaponArm"):
			weapon.append(p)
			side += t.x
			if p["name"] == "WeaponArm":
				h = p["size"].x / 2
				a1 = (p["rest"] @ Matrix.Translation((h, 0, 0))).translation
				a2 = (p["rest"] @ Matrix.Translation((-h, 0, 0))).translation
				shoulder = a1 if abs(a1.x) < abs(a2.x) else a2
	# The banner hangs straight back from its pole, edge-on from the front: swing it (and its Mark) 45 degrees out
	# around the pole so the team color shows, as render-bug.js does. Only in the render.
	pole = next((p for p in parts if p["name"] == "Pole"), None)
	for p in parts if pole else []:
		if p["name"] in ("Banner", "Mark"):
			p["rest"] = around_y(pole["rest"].translation, FLAG_TURN, p["rest"])
	shoulder = shoulder or Vector((math.copysign(1, side) * body["size"].x / 2 if side else 0, 0, 0))
	for p in weapon:
		p["pivot"] = shoulder
	return body


def pose(parts, body, step, swing):
	for p in parts:
		if p["name"] == "Leg":
			m = around(p["pivot"], math.sin(step + p["phase"]) * 0.6, p["rest"])
		elif p["name"] in ("Weapon", "WeaponArm"):
			m = around(p["pivot"], swing, p["rest"])
		else:
			m = p["rest"]
		# Unit primitive -> part size (Roblox cylinders run along X) -> Roblox world -> Blender world.
		turn = Matrix.Rotation(math.pi / 2, 4, "Y") if p["kind"] == "cylinder" else Matrix()
		p["obj"].matrix_world = C @ body["cf"] @ m @ Matrix.Diagonal((*p["size"], 1)) @ turn


def build(parts, team):
	for p in parts:
		if p["kind"] == "ball":
			bpy.ops.mesh.primitive_uv_sphere_add(radius=0.5, segments=24, ring_count=12)
		elif p["kind"] == "cylinder":
			bpy.ops.mesh.primitive_cylinder_add(radius=0.5, depth=1, vertices=24)
		else:
			bpy.ops.mesh.primitive_cube_add(size=1)
		obj = bpy.context.active_object
		col = FLAGS[team] if p["name"] == "Banner" else p["color"]
		obj.color = (*[srgb(c) for c in col], 1)
		if p["kind"] != "block":
			bpy.ops.object.shade_smooth()
		p["obj"] = obj


def frames(name):
	ranged = name in RANGED
	walk = [(s, 0) for s in WALK]
	attack = [(0, a) for a in (RECOIL if ranged else SWING)]
	return [("walk", i, f) for i, f in enumerate(walk)] + [("attack", i, f) for i, f in enumerate(attack)]


def setup_scene():
	bpy.ops.wm.read_factory_settings(use_empty=True)
	scene = bpy.context.scene
	scene.render.engine = "BLENDER_WORKBENCH"
	scene.display.shading.light = "STUDIO"
	scene.display.shading.color_type = "OBJECT"
	scene.display.shading.show_shadows = False
	scene.render.film_transparent = True
	scene.render.resolution_x = scene.render.resolution_y = SIZE
	scene.render.image_settings.file_format = "PNG"
	scene.render.image_settings.color_mode = "RGBA"
	scene.view_settings.view_transform = "Standard"  # keep the model's colors as they are in Studio
	scene.view_settings.exposure = 0.8  # Workbench's studio light is dimmer than Roblox's
	cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
	cam.data.type = "ORTHO"
	scene.collection.objects.link(cam)
	scene.camera = cam
	cam.data.clip_end = 200
	return scene, cam


def axes(yaw):
	"""Roblox camera axes (render-bug.js's formulas): right, up, and looking along fwd, turned by yaw off dead-front."""
	cy, sy = math.cos(yaw), math.sin(yaw)
	flat = Vector((sy, 0, cy))
	return Vector((-cy, 0, sy)), Vector((flat.x * math.sin(PITCH), math.cos(PITCH), flat.z * math.sin(PITCH))), \
		Vector((flat.x * math.cos(PITCH), -math.sin(PITCH), flat.z * math.cos(PITCH)))


def render(name):
	scene, cam = setup_scene()
	parts = load(name)
	body = rig(parts)
	shots = frames(name)
	C3, Cinv = C.to_3x3(), C.inverted()
	folder = os.path.join(OUT, name.replace(" ", "_"))
	os.makedirs(folder, exist_ok=True)
	for f in os.listdir(folder):  # drop frames from older runs (other names or views)
		if f.endswith(".png"):
			os.remove(os.path.join(folder, f))
	for team in FLAGS:
		build(parts, team)
		if team == "ally":
			# Frame the union of every pose: a centre per view, one ortho scale for all, so the bug keeps its size
			# when the view switches. One team's build is enough (the teams differ in color only).
			bounds = {}
			for view, yaw in VIEWS.items():
				right, up, _ = axes(yaw)
				lo, hi = [math.inf] * 2, [-math.inf] * 2
				for _, _, (step, swing) in shots:
					pose(parts, body, step, swing)
					bpy.context.view_layer.update()
					for p in parts:
						for corner in p["obj"].bound_box:
							w = Cinv @ (p["obj"].matrix_world @ Vector(corner))  # back to Roblox space
							u, v = w.dot(right), w.dot(up)
							lo = [min(lo[0], u), min(lo[1], v)]
							hi = [max(hi[0], u), max(hi[1], v)]
				bounds[view] = (lo, hi)
			cam.data.ortho_scale = max(max(h[0] - l[0], h[1] - l[1]) for l, h in bounds.values()) * 1.04
		for view, yaw in VIEWS.items():
			right, up, fwd = axes(yaw)
			lo, hi = bounds[view]
			centre = right * ((lo[0] + hi[0]) / 2) + up * ((lo[1] + hi[1]) / 2) - fwd * 50
			cam.matrix_world = Matrix.Translation(C @ centre) @ Matrix((C3 @ right, C3 @ up, C3 @ -fwd)).transposed().to_4x4()
			for anim, i, (step, swing) in shots:
				pose(parts, body, step, swing)
				scene.render.filepath = os.path.join(folder, f"{team}_{view}_{anim}_{i}.png")
				bpy.ops.render.render(write_still=True)
		for p in parts:
			bpy.data.objects.remove(p["obj"])
	print("rendered", name, len(shots) * len(FLAGS) * len(VIEWS), "frames ->", folder)


names = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else \
	sorted(f[:-6] for f in os.listdir(BUGS) if f.endswith(".rbxmx"))
for n in names:
	render(n)
