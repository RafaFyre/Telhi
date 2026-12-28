# The Axe Rat's game model, from the parts tools/sculpt-mouse-axeman.py cuts him into (its `parts`; docs/rodents-plan.md).
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --python-exit-code 1 -P tools/axe-rat.py -- upload|model|film [fat]
#   upload: what to upload, each file under a name of its own, in assets/models/big-bugs-upload/axe-rat/
#   model: src/shared/Models/Bugs/Axe Rat.rbxmx, with either body. The IDs come from ids.txt there, a line for each file: Axe_Rat_Body = rbxassetid://123
#     A mesh without one is a plain egg till then, and a part without all four of its maps a plain color
#   film: walk, run and chop, posed as the game does (walkrig.py), in his parts/ folder: moves.png and moves.mp4
# It also prints his axe's and shield's rows for Gear.luau: his arms as sculpted.
import json, math, os, shutil, subprocess, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
from mathutils import Matrix, Vector as V
import bugparts, matte, walkrig

WHAT = sys.argv[sys.argv.index("--") + 1:]
FOLDER = os.path.join(walkrig.MODELS, "mouse-axeman" + ("-closed" if "fat" in WHAT else ""), "parts")
UPLOAD = os.path.join(walkrig.MODELS, "big-bugs-upload", "axe-rat")
with open(os.path.join(FOLDER, "parts.json"), encoding="utf8") as f:
	him = json.load(f)
EGG = bugparts.SHARED_IDS["Ball"]
PLAIN = {"Body": 0x6B6E78, "Head": 0xACADB2, "Weapon": 0xA3A6AD, "Shield": 0xE08A1E, "Tail": 0xE59A7C, "Foot": 0x6B3A22, "BootTop": 0x6B3A22}  # the rest is fur
NAME, part = him["name"], {p["piece"]: p for p in him["parts"]}
SHARED = ("Weapon", "Shield", "Axe")  # the same for both, so uploaded once, as the Axe Rat's
asset = lambda what: ("Axe Rat " if what.split(" ")[0] in SHARED else NAME + " ").replace(" ", "_") + what.replace(" ", "_")
MAPS = ("Color", "Metalness", "Normal", "Roughness")
WANTED = {asset(p): (NAME.replace(" ", "_") + f"_{p}.obj") for p in part} | {asset(f"{m} {k}"): f"{m} {k}.png" for m in ("Body", "Axe", "Shield") for k in MAPS}

frame = lambda at, R: "".join(f"<{t}>{v:.6f}</{t}>" for t, v in zip("XYZ", at)) + "".join(f"<R{i}{j}>{R[i][j]:.7f}</R{i}{j}>" for i in range(3) for j in range(3))


def item(name, piece, ids, inside=""):
	p = part[piece]
	mesh = ids.get(asset(piece), EGG)
	size, uploaded = ("".join(f"<{t}>{v:.5f}</{t}>" for t, v in zip("XYZ", of)) for of in (p["size"], (1, 1, 1) if mesh == EGG else p["size"]))
	maps = {k: ids.get(asset(p["map"] + " " + k)) for k in MAPS}
	color = next((c for k, c in PLAIN.items() if piece.endswith(k)), PLAIN["Head"])
	e = (f'<Item class="MeshPart"><Properties><string name="Name">{name}</string>'
		'<bool name="Anchored">true</bool><bool name="CanCollide">false</bool><bool name="CanTouch">false</bool><bool name="CastShadow">false</bool>'
		f'<CoordinateFrame name="CFrame">{frame(p["at"], p["turn"])}</CoordinateFrame><Color3uint8 name="Color3uint8">{0xFF000000 | color}</Color3uint8><token name="Material">{matte.of(name, (color >> 16, color >> 8 & 255, color & 255))}</token>'
		f'<Content name="MeshId"><url>{mesh}</url></Content><Vector3 name="InitialSize">{uploaded}</Vector3><Vector3 name="size">{size}</Vector3></Properties>')
	if mesh != EGG and all(maps.values()):
		e += '<Item class="SurfaceAppearance"><Properties><string name="Name">SurfaceAppearance</string>' + "".join(f'<Content name="{k}Map"><url>{url}</url></Content>' for k, url in maps.items()) + "</Properties></Item>"
	if "joint" in p:
		e += f'<Item class="Attachment"><Properties><string name="Name">Joint</string><CoordinateFrame name="CFrame">{frame(p["joint"], Matrix.Identity(3))}</CoordinateFrame></Properties></Item>'
	return e + inside + "</Item>\n"


group = lambda name, *kids: f'<Item class="Model"><Properties><string name="Name">{name}</string></Properties>' + "".join(kids) + "</Item>\n"


def model(ids, file):
	leg = lambda side: group(side + "Leg", item("Leg", side + "Leg", ids), item("Shin", side + "Shin", ids, item("BootTop", side + "BootTop", ids)), item("Foot", side + "Foot", ids))
	walk = '<Item class="StringValue"><Properties><string name="Name">Walk</string><string name="Value">mouse</string></Properties></Item>\n'
	with open(file, "w", encoding="utf8", newline="\n") as f:
		f.write('<roblox version="4">\n' + group("Axe Rat", item("Body", "Body", ids), item("Head", "Head", ids), item("Tail", "Tail", ids), leg("Right"), leg("Left"),
			group("RightArm", item("WeaponArm", "RightArm", ids), item("WeaponForearm", "RightForearm", ids), item("Weapon", "Weapon", ids)),
			group("LeftArm", item("Arm", "LeftArm", ids), item("Forearm", "LeftForearm", ids), item("Shield", "Shield", ids)), walk) + "</roblox>\n")


def gear():  # how Gear.arm must hold them for his arms to stay as sculpted
	three = lambda v: "v(" + ", ".join(f"{x:.3f}" for x in v) + ")"
	for side, piece, s in (("Right", "Weapon", 1), ("Left", "Shield", -1)):
		up, low = part[side + "Arm"], part[side + "Forearm"]
		cf = {k: Matrix.Translation(p["at"]) @ Matrix(p["turn"]).to_4x4() for k, p in (("up", up), ("low", low))}
		shoulder, elbow = cf["up"] @ V(up["joint"]), cf["low"] @ V(low["joint"])
		down = -cf["low"].to_3x3().col[1]
		palm = elbow + down * (low["joint"][1] + low["size"][1] / 2) * 0.82  # Gear's FIST
		aim, top = map(V, him["aim"][piece])
		out = lambda v: V((v.x * s, v.y, v.z))
		print("GEAR", piece, "upper", three(out((elbow - shoulder).normalized())), "fore", three(out(down)), "aim", three(out(aim)), "top", three(top),
			"grip CFrame.lookAt(%s, %s, %s)" % (three(palm), three(palm + aim), three(top)), "scale %.4f" % (1 / max(1, ((elbow - shoulder).length + (palm - elbow).length) / 1.3)))


def film():
	file = os.path.join(bpy.app.tempdir, "him.rbxmx")
	model({k: k for k in WANTED}, file)
	pieces = {asset(p): p for p in part}
	walkrig.mesh_files = lambda: pieces
	rig = walkrig.Rig(file)
	for held, by in (("Weapon", "WeaponForearm"), ("Shield", "Forearm")):  # the game carries them with the arm they are grouped with
		it, arm = (next(p for p in rig.parts if p["name"] == n) for n in (held, by))
		it["limb"], it["on"] = arm["limb"], "lower"
	src = walkrig.read("src", "client", "BugAnim.client.luau")
	hold = {k: float(walkrig.re.search(rf"\n\t{k} = .*?sway = ([\d.]+)", walkrig.read("src", "shared", "Gear.luau"))[1]) for k in ("lug", "targe")}
	HIT = float(walkrig.re.search(r"AttackWindup = ([\d.]+)", walkrig.read("src", "shared", "Config.luau"))[1])
	windup, recover = (float(v) for v in walkrig.re.search(r"WINDUP, RECOVER = HIT \* ([\d.]+), ([\d.]+)", src).groups())
	blows = [[float(v) for v in b] for b in walkrig.re.findall(r"blow\(t, (-?[\d.]+), (-?[\d.]+)\)", src.split("cleave = function")[1].split("end,")[0])]

	def cleave(t):
		if t is None or not 0 <= t <= HIT + recover:
			return 0, 0, 0
		w = HIT * windup
		return *(b * t / w if t < w else b + (h - b) * (t - w) / (HIT - w) if t < HIT else h * (1 - (t - HIT) / recover) for b, h in blows), min(1, min(t, HIT + recover - t) / 0.1)
	rig.held, rig.blows = {"sway": hold["lug"]}, cleave
	for c in rig.limbs:  # arms that hold something (Gear.equip) keep their hold, only rocking as he walks
		if c["kind"] != "leg":
			c["upper"]["held"] = rig.held if c["kind"] == "weapon" else {"sway": hold["targe"]}
	bpy.ops.wm.open_mainfile(filepath=os.path.join(FOLDER, "parts.blend"))
	scene = bpy.context.scene
	things = [(p, bpy.data.objects[p["mesh"]]) for p in rig.parts]
	stand = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
	scene.render.engine = "BLENDER_WORKBENCH"
	sh = scene.display.shading
	sh.light, sh.color_type, sh.show_backface_culling, sh.show_cavity = "STUDIO", "TEXTURE", True, True
	for m in bpy.data.materials:
		m.node_tree.nodes.active = next(n for n in m.node_tree.nodes if n.type == "TEX_IMAGE" and n.image.name.endswith("Color"))
	scene.world = scene.world or bpy.data.worlds.new("World")
	scene.world.color = (0.045, 0.2, 0.06)
	scene.view_settings.view_transform = "Standard"
	scene.render.resolution_x, scene.render.resolution_y = 360, 400
	cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
	cam.data.type, cam.data.ortho_scale = "ORTHO", 8.4
	scene.collection.objects.link(cam)
	scene.camera = cam
	import numpy as np
	def shot(yaw):
		way = V((math.sin(yaw), -math.cos(yaw), 0.12)).normalized()  # from the front, toward his right
		cam.location = V((0, 0, 2.4)) - way * -20
		cam.rotation_euler = way.to_track_quat("Z", "Y").to_euler()
		scene.render.filepath = os.path.join(bpy.app.tempdir, "f.png")
		bpy.ops.render.render(write_still=True)
		img = bpy.data.images.load(scene.render.filepath)
		px = np.array(img.pixels[:], dtype=np.float32).reshape(400, 360, 4)
		bpy.data.images.remove(img)
		return px
	N, moves = 16, []
	for name in ("walk", "run", "chop"):
		for i in range(N):
			rig.pose(None if name == "chop" else math.tau * i / N, run=int(name == "run"), strike=(HIT + recover) * i / (N - 1) if name == "chop" else None)
			for p, ob in things:
				ob.matrix_world = stand @ p["now"]
			moves.append([shot(yaw) for yaw in (math.pi - 0.4, math.pi / 2, -math.pi / 2, 0)])
	def save(px, file):
		img = bpy.data.images.new("out", px.shape[1], px.shape[0])
		img.pixels = px.ravel()
		img.filepath_raw, img.file_format = file, "PNG"
		img.save()
		bpy.data.images.remove(img)
	save(np.concatenate([np.concatenate([moves[m * N + i][v] for i in range(0, N, 2)], 1) for m in (2, 1, 0) for v in (1, 0)], 0), os.path.join(FOLDER, "moves.png"))
	n = 0
	for m, laps in ((0, 3), (1, 4), (2, 3)):
		for _ in range(laps):
			for i in range(N):
				save(np.concatenate(moves[m * N + i], 1), os.path.join(bpy.app.tempdir, f"m{n:03}.png"))
				n += 1
	subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-framerate", "24", "-i", os.path.join(bpy.app.tempdir, "m%03d.png"), "-pix_fmt", "yuv420p", os.path.join(FOLDER, "moves.mp4")], check=True)


gear()
if "upload" in WHAT:
	os.makedirs(UPLOAD, exist_ok=True)
	for name, file in WANTED.items():
		shutil.copyfile(os.path.join(FOLDER, file), os.path.join(UPLOAD, name + os.path.splitext(file)[1]))
if "model" in WHAT:
	ids, file = {}, os.path.join(UPLOAD, "ids.txt")
	if os.path.exists(file):
		with open(file, encoding="utf8") as f:
			ids = dict(l.strip().split(" = ") for l in f if " = " in l)
	model(ids, os.path.join(walkrig.ROOT, "src", "shared", "Models", "Bugs", "Axe Rat.rbxmx"))
	print("AXE RAT", NAME, "waiting for", len(set(WANTED) - set(ids)), "of", len(WANTED), "uploads")
if "film" in WHAT:
	film()
