# Walks and swings the cut mouse warrior, to check his joints: assets/models/mouse-warrior/walk.mp4, swing.mp4, sheet.png, parts.png, and each move keyed in "Mouse Warrior <move>.blend".
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b "assets/models/mouse-warrior/Mouse Warrior.blend" --python-exit-code 1 -P tools/film-mouse-warrior.py -- <folder for the stills> sheet|walk|swing|mouth|close
# The legs step as in Walk.gaits.bruiser. The arms, the swing and the cape are posed here: the game holds weapons its own way (Gear.luau).
import bpy, math, os, sys
import numpy as np
from mathutils import Matrix, Quaternion, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import walkrig

OUT, WHAT = os.path.join(walkrig.MODELS, "mouse-warrior"), sys.argv[-1]
scene, obs = bpy.context.scene, {o.name: o for o in bpy.data.objects}
HOME = obs["Hips"].location.copy()
REST = {n: o.matrix_world.translation.copy() for n, o in obs.items()}
X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))
turn = lambda axis, a: Quaternion(axis, a)


def pose(way, drop=None):  # way: part -> how it's turned in the world; the rest go with what they hang from. Stands him on the ground, or drops his hips this far
	seen = {}

	def world(o):
		if o.name not in seen:
			up = world(o.parent) if o.parent else Quaternion()
			seen[o.name] = way.get(o.name, up)
			o.rotation_quaternion = up.inverted() @ seen[o.name]
		return seen[o.name]
	for o in obs.values():
		world(o)
	obs["Hips"].location = HOME
	bpy.context.view_layer.update()
	low = min((obs[n].matrix_world @ v.co).z for n in ("RightFoot", "LeftFoot") for v in obs[n].data.vertices)
	obs["Hips"].location = HOME - Z * low
	bpy.context.view_layer.update()


G = walkrig.gait("bruiser")["walk"]


def walk(t):  # t: 0 to 1, two steps
	way, p = {}, t * math.tau
	body = turn(Y, G["roll"] * math.sin(p)) @ turn(Z, G["twist"] * math.cos(p))
	way |= {"Hips": turn(Y, G["roll"] * math.sin(p)), "Chest": body, "Head": turn(Y, -0.03 * math.sin(p)), "Cloak": body @ turn(X, 0.05 + 0.03 * math.cos(2 * p))}
	tail = Quaternion()
	for i in range(1, 8):  # a wave down it
		tail = tail @ turn(Z, 0.10 * math.sin(p + 1 - i * 0.6))
		way[f"Tail{i}"] = tail
	for s, off in (("Right", 0.5), ("Left", 0)):
		thigh, knee, foot = (walkrig.at(G["leg"], k, t + off) for k in (1, 2, 3))
		thigh, knee = (thigh - math.radians(15)) * 0.75, knee * 0.55
		way |= {s + "Thigh": turn(X, -thigh), s + "Shin": turn(X, knee - thigh), s + "Foot": turn(X, -foot * 0.6)}
	way["RightUpperArm"] = body @ turn(X, 0.06 * math.cos(p))
	way["LeftUpperArm"] = body @ turn(X, -0.16 * math.cos(p))
	pose(way)


AIM = {n: (REST[b] - REST[n]).normalized() for n, b in (("RightUpperArm", "RightForearm"), ("RightForearm", "RightHand"))}
axe = [obs["Axe"].matrix_world @ v.co for v in obs["Axe"].data.vertices]
AXE = (sum((v for v in axe if v.x > 30 and v.z < 95), Vector()) / sum(v.x > 30 and v.z < 95 for v in axe) - REST["Axe"]).normalized()
top = sum((v for v in axe if v.z > 95), Vector()) / sum(v.z > 95 for v in axe) - REST["Axe"]
EDGE = -(top - AXE * top.dot(AXE)).normalized()  # across the handle, away from where the head sits: which way is up on it


def frame(a, b):
	a = Vector(a).normalized()
	b = (Vector(b) - a * a.dot(Vector(b))).normalized()
	return Matrix((a, b, a.cross(b))).transposed()


BLADE = frame(AXE, -EDGE)
# when (0 to 1), the upper arm's way, the forearm's, the handle's, the blade's edge, the body's turn left, its lean ahead
KEYS = [(0, None), (0.12, None),
	(0.40, (-0.75, 0.15, 0.35), (-0.25, 0.25, 1), (0.15, 0.75, 0.9), (0, -0.9, 0.75), -0.35, -0.14),
	(0.48, (-0.75, 0.15, 0.35), (-0.25, 0.25, 1), (0.15, 0.80, 0.8), (0, -0.8, 0.80), -0.38, -0.16),
	(0.60, (-0.55, -0.9, -0.1), (0.1, -1, 0.0), (0.15, -1, 0.05), (0, 0.35, -1), 0.35, 0.22),
	(0.70, (-0.55, -0.9, -0.2), (0.1, -1, -0.1), (0.15, -1, 0.0), (0, 0.45, -1), 0.38, 0.24),
	(0.84, (-0.75, -0.3, 0.1), (-0.25, -0.5, 1), (0.15, 0.35, 1.0), (0, -1, 0.35), 0.0, 0.0), (0.97, None), (1, None)]


def swing(t):
	def key(k):
		if k[1] is None:
			return [Quaternion()] * 3 + [0, 0]
		return [AIM["RightUpperArm"].rotation_difference(Vector(k[1])), AIM["RightForearm"].rotation_difference(Vector(k[2])), (frame(k[3], k[4]) @ BLADE.transposed()).to_quaternion(), k[5], k[6]]
	i = max(j for j in range(len(KEYS) - 1) if KEYS[j][0] <= t)
	u = (t - KEYS[i][0]) / (KEYS[i + 1][0] - KEYS[i][0])
	u = u * u * (3 - 2 * u)
	a, b = key(KEYS[i]), key(KEYS[i + 1])
	arm, fore, hand = (p.slerp(q, u) for p, q in zip(a[:3], b[:3]))
	yaw, lean = (p + (q - p) * u for p, q in zip(a[3:], b[3:]))
	body = turn(Z, yaw) @ turn(X, lean)
	pose({"Hips": turn(Z, yaw * 0.25), "Chest": body, "Head": turn(X, lean * 0.4), "RightThigh": turn(X, -0.12 * lean / 0.2), "RightShin": turn(X, 0), "RightFoot": Quaternion(), "LeftThigh": turn(X, 0), "LeftShin": Quaternion(), "LeftFoot": Quaternion(),
		"RightUpperArm": arm, "RightForearm": fore, "RightHand": hand})


def talk(t):  # shut, wide open, shut
	drop = 0.42 * math.sin(math.pi * min(1, max(0, (t - 0.15) / 0.7))) ** 0.8
	pose({"LowerJaw": turn(X, drop)})


scene.render.engine = "BLENDER_WORKBENCH"
sh = scene.display.shading
sh.light, sh.color_type, sh.show_cavity, sh.cavity_type, sh.show_specular_highlight, sh.show_backface_culling = "STUDIO", "MATERIAL", True, "BOTH", False, True
scene.display.render_aa = "8"
scene.view_settings.view_transform, scene.view_settings.exposure = "Standard", 0.9
scene.world = bpy.data.worlds.new("World")
scene.world.color = (0.36, 0.35, 0.33)
cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
cam.data.type, cam.data.clip_end = "ORTHO", 5000
scene.collection.objects.link(cam)
scene.camera = cam
TMP = os.path.join(bpy.app.tempdir, WHAT + ".png")


def shot(yaw, wide, mid, size):
	d = Vector((math.sin(yaw), -math.cos(yaw), 0.12)).normalized()
	cam.location, cam.rotation_euler, cam.data.ortho_scale = Vector(mid) + d * 500, d.to_track_quat("Z", "Y").to_euler(), wide
	scene.render.resolution_x = scene.render.resolution_y = size
	scene.render.filepath = TMP
	bpy.ops.render.render(write_still=True)
	img = bpy.data.images.load(TMP)
	a = np.array(img.pixels[:], dtype=np.float32).reshape(size, size, 4)
	bpy.data.images.remove(img)
	return a


def keep(rows, file):
	a = np.concatenate([np.concatenate(r, 1) for r in rows[::-1]], 0)
	img = bpy.data.images.new("Sheet", a.shape[1], a.shape[0])
	img.pixels = a.ravel()
	img.filepath_raw, img.file_format = os.path.join(OUT, file), "PNG"
	img.save()


if WHAT == "sheet":
	pose({})
	assert max(abs(c) for c in obs["Hips"].location - HOME) < 0.5, "he stands where he was"
	keep([[shot(a, 175, (0, 0, 67), 800) for a in (0, math.pi / 5, math.pi / 2, math.pi)]], "sheet.png")
	middle = Vector((-14, 0, 50))
	for n, o in obs.items():  # pulled apart
		mid = sum((o.matrix_world @ v.co for v in o.data.vertices), Vector()) / len(o.data.vertices)
		o["mid"] = mid
	far = {}
	for n, o in obs.items():
		v = Vector(o["mid"]) - middle
		far[n] = Vector((v.x * 0.9, v.y * 0.5, v.z * 0.8))
	for n in obs:
		if "Finger" in n or "Thumb" in n:
			s = n.split("Finger")[0].split("Thumb")[0]
			far[n] = far[s + "Hand"] + (Vector(obs[n]["mid"]) - Vector(obs[s + "Hand"]["mid"])) * 1.6
	for n, v in (("UpperJaw", (0, -50, -2)), ("Nose", (0, -66, 0)), ("Teeth", (0, -58, -12)), ("Mouth", (0, -36, -18)), ("LowerJaw", (0, -58, -30)), ("Tongue", (0, -58, -21))):
		far[n] = far["Head"] + Vector(v)
	for i in range(1, 8):
		far[f"Tail{i}"] = Vector((20 + i * 5, 25, -12 + i * 3))
	far["Cloak"], far["Axe"], far["Shield"] = Vector((0, 60, 45)), Vector((25, 20, 88)), Vector((45, -40, -15))
	for s in ("Right", "Left"):
		far[s + "Pupil"], far[s + "Brow"] = far["Head"] + Vector((0, -45, -4)), far["Head"] + Vector((0, -35, 12))
		far[s + "Eye"] = far["Head"] + Vector((0, -26, 0))
	for n, o in obs.items():
		o.parent = None
		o.rotation_quaternion = Quaternion()
		o.location = REST[n] + far[n]
	bpy.context.view_layer.update()
	keep([[shot(a, 310, (0, 0, 92), 1100) for a in (-math.pi / 5, math.pi * 0.8)]], "parts.png")
elif WHAT == "close":  # his face, shut and open, and his tail, for checking
	rows = []
	for t in (0, 0.5):
		talk(t)
		rows.append([shot(a, 34, (-14, -10, 71), 640) for a in (0, -0.7, 0.75)])
	rows.append([])
	for t in (None, 0.2, 0.7):  # and his tail, still and in the walk
		pose({}) if t is None else walk(t)
		rows[-1].append(shot(2.7, 62, (40, 10, 56), 640))
	keep(rows, sys.argv[-2] + "/close.png")
else:
	move, frames = {"walk": (walk, 24), "swing": (swing, 36), "mouth": (talk, 24)}[WHAT]
	views = {"walk": (-math.pi / 2, math.pi / 7), "swing": (-math.pi / 2.6, math.pi / 7), "mouth": (0, -0.7)}[WHAT]
	folder = os.path.join(bpy.app.tempdir, WHAT)
	os.makedirs(folder, exist_ok=True)
	stills = []
	for f in range(frames):
		scene.frame_set(f + 1)  # first, or rendering puts him back on the frame before's keys
		move(f / (frames if WHAT == "walk" else frames - 1))
		for o in obs.values():
			o.keyframe_insert("rotation_quaternion", frame=f + 1)
		obs["Hips"].keyframe_insert("location", frame=f + 1)
		pair = np.concatenate([shot(a, *((75, (-14, 0, 80)) if WHAT == "mouth" else (320, (-10, -12, 90))), 540) for a in views], 1)
		img = bpy.data.images.new("f", 1080, 540)
		img.pixels = pair.ravel()
		img.filepath_raw, img.file_format = os.path.join(folder, f"{f:03}.png"), "PNG"
		img.save()
		bpy.data.images.remove(img)
		if f % (frames // 12) == 0:
			stills.append(pair[::2, ::2])
	keep([stills[i:i + 4] for i in range(0, 12, 4)], os.path.join(sys.argv[-2], WHAT + "-stills.png"))
	bpy.data.objects.remove(cam)
	scene.frame_start, scene.frame_end = 1, frames
	bpy.context.preferences.filepaths.save_version = 0
	bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, f"Mouse Warrior {WHAT}.blend"), compress=True)
	film = bpy.data.scenes.new("Film")
	film.sequence_editor_create()
	files = sorted(os.listdir(folder))
	strip = film.sequence_editor.strips.new_image("f", os.path.join(folder, files[0]), 1, 1)
	again = 6 if WHAT == "walk" else 3
	for i in range(1, len(files) * again):
		film.sequence_editor.strips.new_image("f", os.path.join(folder, files[i % len(files)]), 1, i + 1)
	film.frame_start, film.frame_end = 1, len(files) * again
	film.render.resolution_x, film.render.resolution_y, film.render.fps = 1080, 540, 24
	film.view_settings.view_transform = "Standard"
	film.render.image_settings.media_type = "VIDEO"
	film.render.ffmpeg.format, film.render.ffmpeg.codec, film.render.ffmpeg.constant_rate_factor = "MPEG4", "H264", "HIGH"
	film.render.filepath = os.path.join(OUT, WHAT + ".mp4")
	bpy.context.window.scene = film
	bpy.ops.render.render(animation=True, scene="Film")
