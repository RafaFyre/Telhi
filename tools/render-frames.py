# Renders flipbook frames of every bug model in Blender: the bug is rebuilt from its .rbxmx, posed the way
# src/client/BugAnim.client.luau poses it (walk cycle, attack swing or ranged recoil), and shot with the same camera
# as tools/render-bug.js (orthographic, from the front, 30 degrees down), on transparent 256px PNGs, one set per team.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b -P tools/render-frames.py [-- Flea "Sword Flea"]
#   ->  assets/sprites/frames/<Name>/<team>_<front|left|back|right>_<walk|attack>_<n>.png
# Every frame of one view shares one framing, and every view one scale, so the bug doesn't jitter or resize.
# A bug with a walk of its own (a Walk value in its model) is posed by tools/walkrig.py instead, meshes and all. Its walk
# frames are its run, as units move at 11 studs a second or more (a flyer's are one wingbeat, and its attack's are in the air too), and its card's size and lift are printed, for CARDS in BugView.luau.
# A flag made of strips (the Ant Banner Bearer's) is shot apart from its bearer, so that it can flap at its own pace: <team>_<view>_flag_<n>.png,
# and CARDS gets where it goes on him. A model with no Banner nor TeamBand looks the same on both teams, so it gets the ally set only.
# shortcut: for the other bugs, blocks, cylinders and sphere SpecialMeshes only; MeshScale and mesh files are ignored, like render-bug.js.
import math, os, sys
import xml.etree.ElementTree as ET
import bpy
from mathutils import Matrix, Vector

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import walkrig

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
FLYERS = {"Bee", "Bee Banner Bearer", "Bumblebee"}  # every unit of these models has the Flyer keyword (Units.luau)
RED = {(24, 22, 26): (230, 88, 26), (46, 43, 50): (170, 58, 18)}  # Units.RED: "Red <model>" is that model in these
RANGED = {"Rifle Flea", "Flea Gunner"}  # ranged = true in Config.Enemies
# BugAnim at full walk: legs swing sin(step + phase) * 0.6; four frames = a quarter cycle apart.
WALK = [i * math.pi / 2 for i in range(4)]
# BugAnim's swingAngle / recoilAngle at rest, windup peak, the hit, and halfway through recovery.
SWING = [0, 0.6, -1.4, -0.7]
RECOIL = [0, 0, 0.45, 0.225]
# A bare-handed punch at the same moments: how far drawn back, and how far into the hit.
PUNCH = [(0, 0), (1, 0), (0, 1), (0, 0.5)]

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
		place(p, body["cf"] @ m)


def place(p, cf):
	# Unit primitive -> part size (Roblox cylinders run along X) -> Roblox world -> Blender world.
	turn = Matrix.Rotation(math.pi / 2, 4, "Y") if p["kind"] == "cylinder" else Matrix()
	p["obj"].matrix_world = C @ cf @ Matrix.Diagonal((*p["size"], 1)) @ turn


def build(parts, team):
	for p in parts:
		if p["kind"] == "mesh":
			me = bpy.data.meshes.new(p["name"])
			verts, faces = walkrig.load_obj(p["mesh"])
			me.from_pydata(verts, [], faces)
			obj = bpy.data.objects.new(p["name"], me)
			bpy.context.scene.collection.objects.link(obj)
			bpy.context.view_layer.objects.active = obj
		elif p["kind"] == "ball":
			bpy.ops.mesh.primitive_uv_sphere_add(radius=0.5, segments=24, ring_count=12)
		elif p["kind"] == "cylinder":
			bpy.ops.mesh.primitive_cylinder_add(radius=0.5, depth=1, vertices=24)
		else:
			bpy.ops.mesh.primitive_cube_add(size=1)
		obj = bpy.context.active_object
		col = FLAGS[team] if p["name"] in ("Banner", "TeamBand") else p["color"]
		obj.color = (*[srgb(c) for c in col], 1)  # (see-through wings too: Workbench would darken them)
		if p["kind"] != "block":
			obj.data.shade_smooth()
			if p["kind"] == "mesh":
				obj.data.set_sharp_from_angle(angle=0.9)  # as in their sheets
		p["obj"] = obj


def keyed_frames(keyed, flies):  # walkrig's, as frames() below
	def shot(*args, **more):
		keyed.pose(*args, **more)
		place_all(keyed)
	if flies:
		# One set serves a flyer on its way and one hovering in a fight, so it leans half as far as at full speed.
		return [("walk", i, lambda s=s: shot(fly=(s, 0.5))) for i, s in enumerate(WALK)] + \
			[("attack", i, lambda p=p, s=s: shot(None, p, fly=(s, 0.5))) for i, (p, s) in enumerate(zip(PUNCH, WALK))]
	return [("walk", i, lambda s=s: shot(s)) for i, s in enumerate(WALK)] + \
		[("attack", i, lambda p=p: shot(None, p)) for i, p in enumerate(PUNCH)]


def place_all(keyed):
	for p in keyed.parts:
		if "obj" in p:  # (a flag and its bearer are built one at a time)
			place(p, p["now"])


def frames(name, parts, body):  # (animation, frame, what poses the parts for it)
	ranged = name in RANGED
	walk = [(s, 0) for s in WALK]
	attack = [(0, a) for a in (RECOIL if ranged else SWING)]
	shot = lambda f: lambda: pose(parts, body, *f)
	return [("walk", i, shot(f)) for i, f in enumerate(walk)] + [("attack", i, shot(f)) for i, f in enumerate(attack)]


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


def extent(parts, shots, yaw):  # the corners, on the camera's right and up axes, of all the parts cover in these shots
	right, up, _ = axes(yaw)
	lo, hi = [math.inf] * 2, [-math.inf] * 2
	for shot in shots:
		shot()
		bpy.context.view_layer.update()
		for p in parts:
			for corner in p["obj"].bound_box:
				w = C.inverted() @ (p["obj"].matrix_world @ Vector(corner))  # back to Roblox space
				u, v = w.dot(right), w.dot(up)
				lo = [min(lo[0], u), min(lo[1], v)]
				hi = [max(hi[0], u), max(hi[1], v)]
	return lo, hi


def aim(cam, yaw, x, y):  # centres the view on x, y along the camera's right and up axes
	right, up, fwd = axes(yaw)
	C3 = C.to_3x3()
	cam.matrix_world = Matrix.Translation(C @ (right * x + up * y - fwd * 50)) @ Matrix((C3 @ right, C3 @ up, C3 @ -fwd)).transposed().to_4x4()


def render_flag(scene, cam, keyed, cloth, middles, folder, flies):
	"""The cloth alone, flapping on its still pole, and where each view's goes on its bearer's card (middles: that card's
	middle), for each of the run's frames, then standing: studs right and up, and radians turned with the pole.
	A flyer's: for each of its wingbeat's frames, then each of its attack's, as its whole body turns with the blow."""
	air = (0, 0.5) if flies else None  # as in keyed_frames
	spots_of = [(None, (0, 0))] * len(WALK) + [(None, p) for p in PUNCH] if flies else [(s, (0, 0)) for s in [*WALK, None]]
	waves = [lambda a=a: (keyed.pose(flap=a, fly=air), place_all(keyed)) for a in WALK]

	def pole(step, punch, yaw):  # the cloth's edge at the pole and the pole's lean, as the camera sees them
		keyed.pose(step, punch, fly=air)
		at = keyed.body["now"] @ keyed.hoist
		flat = lambda v: Vector((v.dot(axes(yaw)[0]), v.dot(axes(yaw)[1])))
		way = flat(at.to_3x3().col[1])
		return flat(at.translation), math.atan2(way.y, way.x)

	for team in FLAGS:
		build(cloth, team)
		if team == "ally":
			bounds = {view: extent(cloth, waves, yaw) for view, yaw in VIEWS.items()}
			centre = {view: Vector((lo[0] + hi[0], lo[1] + hi[1])) / 2 for view, (lo, hi) in bounds.items()}
			cam.data.ortho_scale = max(max(h[0] - l[0], h[1] - l[1]) for l, h in bounds.values()) * 1.04
			print(f"card		flag = {{ size = {cam.data.ortho_scale:.2f}, at = {{")
			for view, yaw in VIEWS.items():
				still, lean = pole(None, (0, 0), yaw)
				spots = []
				for shot in spots_of:
					edge, way = pole(*shot, yaw)
					at = edge + Matrix.Rotation(way - lean, 2) @ (centre[view] - still) - Vector(middles[view])
					spots.append(f"{{ {at.x:.2f}, {at.y:.2f}, {way - lean:.3f} }}")
				print("card			{ " + ", ".join(spots) + f" }}, -- {view}")
		for view, yaw in VIEWS.items():
			aim(cam, yaw, *centre[view])
			for i, wave in enumerate(waves):
				wave()
				scene.render.filepath = os.path.join(folder, f"{team}_{view}_flag_{i}.png")
				bpy.ops.render.render(write_still=True)
		unbuild(cloth)


def unbuild(parts):
	for p in parts:
		bpy.data.objects.remove(p.pop("obj"))


def render(name):
	scene, cam = setup_scene()
	red = name.startswith("Red ")
	path = os.path.join(BUGS, name.removeprefix("Red ") + ".rbxmx")
	with open(path, encoding="utf8") as f:
		keyed = walkrig.Rig(path) if '<string name="Name">Walk</string>' in f.read() else None
	if keyed:
		parts, shots = keyed.parts, keyed_frames(keyed, name in FLYERS)
	else:
		parts = load(name)
		shots = frames(name, parts, rig(parts))
	for p in parts if red else []:
		p["color"] = RED.get(p["color"], p["color"])
	cloth = [p for p in parts if p["name"] == "Banner" or "strip" in p] if keyed and keyed.strips else []
	parts = [p for p in parts if not any(p is c for c in cloth)]
	teams = [t for t in FLAGS if t == "ally" or any(p["name"] in ("Banner", "TeamBand") for p in parts)]
	folder = os.path.join(OUT, name.replace(" ", "_"))
	os.makedirs(folder, exist_ok=True)
	for f in os.listdir(folder):  # drop frames from older runs (other names or views)
		if f.endswith(".png"):
			os.remove(os.path.join(folder, f))
	for team in teams:
		build(parts, team)
		if team == "ally":
			# Frame the union of every pose: a centre per view, one ortho scale for all, so the bug keeps its size
			# when the view switches. One team's build is enough (the teams differ in color only).
			bounds = {view: extent(parts, [shot for _, _, shot in shots], yaw) for view, yaw in VIEWS.items()}
			if keyed:
				# Every view about one point over the Body, so that the game can put its card there.
				at = keyed.body["cf"].translation
				mid = {view: (at.dot(axes(yaw)[0]), at.dot(axes(yaw)[1])) for view, yaw in VIEWS.items()}
				low, high = min(l[1] - mid[v][1] for v, (l, _) in bounds.items()), max(h[1] - mid[v][1] for v, (_, h) in bounds.items())
				wide = max(max(h[0] - mid[v][0], mid[v][0] - l[0]) for v, (l, h) in bounds.items())
				bounds = {v: ((x - wide, y + low), (x + wide, y + high)) for v, (x, y) in mid.items()}
			cam.data.ortho_scale = max(max(h[0] - l[0], h[1] - l[1]) for l, h in bounds.values()) * 1.04
			middles = {v: ((l[0] + h[0]) / 2, (l[1] + h[1]) / 2) for v, (l, h) in bounds.items()}
			if keyed:  # the card faces the camera, so it's lifted along the world's up by as much as shows as this
				print(f'card	["{name}"] = {{ size = {cam.data.ortho_scale:.2f}, lift = {(low + high) / 2 / math.cos(PITCH):.2f} }},')
		for view, yaw in VIEWS.items():
			aim(cam, yaw, *middles[view])
			for anim, i, shot in shots:
				shot()
				scene.render.filepath = os.path.join(folder, f"{team}_{view}_{anim}_{i}.png")
				bpy.ops.render.render(write_still=True)
		unbuild(parts)
	if cloth and not red:  # (they fly the black ones' cloth)
		render_flag(scene, cam, keyed, cloth, middles, folder, name in FLYERS)
	print("rendered", name, sum(f.endswith(".png") for f in os.listdir(folder)), "frames ->", folder)


names = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else \
	sorted(f[:-6] for f in os.listdir(BUGS) if f.endswith(".rbxmx"))
for n in names:
	render(n)
