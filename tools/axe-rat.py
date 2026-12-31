# The Axe Rat's game model, from the parts tools/sculpt-mouse-axeman.py cuts him into (its `parts`; docs/rodents-plan.md).
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --python-exit-code 1 -P tools/axe-rat.py -- face|upload|model|film|faces [fat]
#   face: once after the sculpt's `parts`: takes his eyes and brows off his Head as parts of their own, so BugFace can move the brows; they keep their place in his maps.
#     His sculpted lids stay on his Head, too narrow to shut: the Axe Mouse's kind, hidden, come out from under them, in their color
#   faces: every face BugFace has, in his parts/ folder: faces.png
#   upload: what to upload, each file under a name of its own, in assets/models/big-bugs-upload/axe-rat/
#   model: src/shared/Models/Bugs/Axe Rat.rbxmx, with either body. The IDs come from ids.txt there, a line for each file: Axe_Rat_Body = rbxassetid://123
#     A mesh without one is a plain egg till then, and a part without all four of its maps a plain color
#   film: walk, run and chop, posed as the game does (walkrig.py), in his parts/ folder: moves.png and moves.mp4
# It also prints his axe's and shield's rows for Gear.luau: his arms as sculpted.
import importlib, json, math, os, shutil, subprocess, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bmesh, bpy
import numpy as np
from mathutils import Matrix, Vector as V
import bugparts, matte, walkrig
from obj_names import named

WHAT = sys.argv[sys.argv.index("--") + 1:]
FOLDER = os.path.join(walkrig.MODELS, "mouse-axeman" + ("-closed" if "fat" in WHAT else ""), "parts")
UPLOAD = os.path.join(walkrig.MODELS, "big-bugs-upload", "axe-rat")
with open(os.path.join(FOLDER, "parts.json"), encoding="utf8") as f:
	him = json.load(f)
EGG = bugparts.SHARED_IDS["Ball"]
PLAIN = {"Body": 0x6B6E78, "Head": 0xACADB2, "Weapon": 0xA3A6AD, "Shield": 0xE08A1E, "Eye": 0xF2F0E6, "Brow": 0x0F0D0D, "Tail": 0xE59A7C, "Foot": 0x6B3A22, "BootTop": 0x6B3A22}  # the rest is fur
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
	maps = {k: p["map"] and ids.get(asset(p["map"] + " " + k)) for k in MAPS}
	color = next((c for k, c in PLAIN.items() if piece.endswith(k)), PLAIN["Head"])
	if "color" in p:
		color = p["color"][0] << 16 | p["color"][1] << 8 | p["color"][2]
	e = (f'<Item class="MeshPart"><Properties><string name="Name">{name}</string>'
		'<bool name="Anchored">true</bool><bool name="CanCollide">false</bool><bool name="CanTouch">false</bool><bool name="CastShadow">false</bool>'
		f'<CoordinateFrame name="CFrame">{frame(p["at"], p["turn"])}</CoordinateFrame><Color3uint8 name="Color3uint8">{0xFF000000 | color}</Color3uint8><token name="Material">{matte.of(name, (color >> 16, color >> 8 & 255, color & 255))}</token>'
		f'<Content name="MeshId"><url>{mesh}</url></Content><Vector3 name="InitialSize">{uploaded}</Vector3><Vector3 name="size">{size}</Vector3></Properties>')
	if piece.endswith("Eyelid"):  # hidden till it moves
		e = e.replace("</Properties>", '<float name="Transparency">1</float></Properties>')
	if mesh != EGG and all(maps.values()):
		e += '<Item class="SurfaceAppearance"><Properties><string name="Name">SurfaceAppearance</string>' + "".join(f'<Content name="{k}Map"><url>{url}</url></Content>' for k, url in maps.items()) + "</Properties></Item>"
	else:
		e += matte.plain((color >> 16, color >> 8 & 255, color & 255))
	if "joint" in p:
		e += f'<Item class="Attachment"><Properties><string name="Name">Joint</string><CoordinateFrame name="CFrame">{frame(p["joint"], Matrix.Identity(3))}</CoordinateFrame></Properties></Item>'
	if "roll" in p:
		e += f'<Item class="NumberValue"><Properties><string name="Name">Roll</string><double name="Value">{p["roll"]:.4f}</double></Properties></Item>'
	return e + inside + "</Item>\n"


group = lambda name, *kids: f'<Item class="Model"><Properties><string name="Name">{name}</string></Properties>' + "".join(kids) + "</Item>\n"


FACE = {"Eye": "Eye", "Brow": "Brow", "Eyelid": "{} Eyelid", "LowerEyelid": "{} Lower Eyelid"}  # a side's pieces, and what the game calls them
face = lambda ids: "".join(item(n.format(s), s + k, ids) for s in ("Right", "Left") for k, n in FACE.items() if s + k in part)
STAND = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))


def split_face():
	assert "RightEye" not in part, "his face is already in parts"
	blend = os.path.join(FOLDER, "parts.blend")
	bpy.ops.wm.open_mainfile(filepath=blend)
	head, row = bpy.data.objects["Head"], part["Head"]
	left, islands = set(range(len(head.data.polygons))), []
	of = [[] for _ in head.data.vertices]
	for p in head.data.polygons:
		for v in p.vertices:
			of[v].append(p.index)
	while left:
		todo, got = [left.pop()], set()
		while todo:
			f = todo.pop()
			got.add(f)
			near = {g for v in head.data.polygons[f].vertices for g in of[v]} & left
			left -= near
			todo += near
		islands.append(got)
	co = lambda fs: [head.data.vertices[v].co for v in {v for f in fs for v in head.data.polygons[f].vertices}]
	box = lambda vs: [V([g(v[i] for v in vs) for i in range(3)]) for g in (min, max)]
	COUNT = {260: "Eye", 88: "Brow"}  # how many triangles the sculpt gave each
	pieces = {}
	for fs in islands:
		if len(fs) in COUNT:
			lo, hi = box(co(fs))
			pieces[("Right" if lo.x + hi.x > 0 else "Left") + COUNT[len(fs)]] = fs
	assert len(pieces) == 4, sorted(pieces)
	lo, hi = box(co(max((fs for fs in islands if len(fs) < 420), key=len)))
	pivot = (lo + hi) / 2 + V(row["at"])  # the middle of his skull: what his brows slide round
	image = next(n.image for n in head.data.materials[0].node_tree.nodes if n.type == "TEX_IMAGE" and n.image.name.endswith("Color"))
	px, uv = np.array(image.pixels[:]).reshape(image.size[1], image.size[0], 4), head.data.uv_layers.active.data
	spots = [uv[l].uv for fs in islands if len(fs) == 138 for f in fs for l in head.data.polygons[f].loop_indices]
	fur = [round(255 * float(c)) for c in np.median([px[int(v * (image.size[1] - 1)), int(u * (image.size[0] - 1)), :3] for u, v in spots], 0)]
	taken = set().union(*pieces.values())
	rest = set(range(len(head.data.polygons))) - taken
	for fs in islands:  # the glints sink in a little, or they come through his shut lids
		if len(fs) == 18:
			lo, hi = box(co(fs))
			eye = min((sum(box(co(pieces[s + "Eye"])), V()) / 2 for s in ("Right", "Left")), key=lambda e: (e - lo).length)
			by = (eye - (lo + hi) / 2).normalized() * 0.02
			for v in {v for f in fs for v in head.data.polygons[f].vertices}:
				head.data.vertices[v].co += by
	skin = bpy.data.materials.new("Lid")
	skin.diffuse_color = (*[(c / 255) ** 2.2 for c in fur], 1)
	mouse = importlib.import_module("build-axe-mouse")
	lids = {}
	for s in ("Right", "Left"):
		lo, hi = box(co(pieces[s + "Eye"]))
		for n, low, high, roll in mouse.LIDS:
			mouse.lid(n, max(hi - lo) / 2 * 1.105, low + roll, high + roll, 6)
			verts, faces, mid, _ = bugparts.molds[n]
			lids[s + ("Eyelid" if n == "UpperLid" else "LowerEyelid")] = ([v + mid + (lo + hi) / 2 for v in verts], faces, roll)
	for name, fs in (*pieces.items(), *lids.items(), ("Head", rest)):
		bm = bmesh.new()
		if name in lids:
			me = bpy.data.meshes.new("Lid")
			me.from_pydata(fs[0], [], fs[1])
			me.shade_smooth()
			me.uv_layers.new()
			bm.from_mesh(me)
		else:
			bm.from_mesh(head.data)
			bm.faces.ensure_lookup_table()
			bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.index not in fs], context="FACES")
		lo, hi = box([v.co for v in bm.verts])
		mid = (lo + hi) / 2
		for v in bm.verts:
			v.co -= mid
		me = bpy.data.meshes.new(name)
		bm.to_mesh(me)
		me.materials.append(skin if name in lids else head.data.materials[0])
		it = {"piece": name, "map": "Body", "size": [*(hi - lo)], "at": [*(V(row["at"]) + mid)], "turn": row["turn"], "triangles": sum(len(p.vertices) - 2 for p in me.polygons)}
		side = 1 if name.startswith("Right") else -1
		if name.endswith("Brow"):
			at = V(it["at"])
			it["joint"], it["roll"] = [*(pivot - at)], bugparts.dip([v.co for v in bm.verts], (at - pivot).normalized(), side) + 0.3  # hooked at its inner end, it looks angrier than it lies
		elif name in lids:
			it |= {"map": None, "color": fur, "roll": math.radians(fs[2])}
		bm.free()
		if name == "Head":
			him["parts"][him["parts"].index(row)] = it
			bpy.data.objects.remove(head)
		else:
			him["parts"].append(it)
		ob = bpy.data.objects.new(name, me)
		ob.name = name
		bpy.context.scene.collection.objects.link(ob)
		ob.matrix_world = STAND @ Matrix.Rotation(math.pi, 4, "Y")  # as the sculpt saves them
		bpy.ops.object.select_all(action="DESELECT")
		ob.select_set(True)
		bpy.ops.wm.obj_export(filepath=(file := os.path.join(FOLDER, f"{NAME}_{name}.obj".replace(" ", "_"))), export_selected_objects=True, export_materials=False)
		named(file)
		ob.matrix_world = STAND @ Matrix.Translation(it["at"])
	total = sum(p["triangles"] for p in him["parts"])
	assert total <= 15968, (total, "is more than the Bumblebee has (Rafa)")
	with open(os.path.join(FOLDER, "parts.json"), "w", encoding="utf8") as f:
		json.dump(him, f, indent="\t")
	bpy.context.preferences.filepaths.save_version = 0
	bpy.ops.wm.save_as_mainfile(filepath=blend, compress=True)
	print("FACE", total, fur, {p["piece"]: (p["triangles"], round(p.get("roll", 0), 2)) for p in him["parts"][-8:]})


def model(ids, file):
	leg = lambda side: group(side + "Leg", item("Leg", side + "Leg", ids), item("Shin", side + "Shin", ids, item("BootTop", side + "BootTop", ids)), item("Foot", side + "Foot", ids))
	walk = '<Item class="StringValue"><Properties><string name="Name">Walk</string><string name="Value">mouse</string></Properties></Item>\n'
	with open(file, "w", encoding="utf8", newline="\n") as f:
		f.write('<roblox version="4">\n' + group("Axe Rat", item("Body", "Body", ids), item("Head", "Head", ids, face(ids)), item("Tail", "Tail", ids), leg("Right"), leg("Left"),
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


def film(faces=False):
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
	for p, ob in things:
		ob.hide_render = p["name"].endswith("Eyelid")
	scene.render.engine = "BLENDER_WORKBENCH"
	sh = scene.display.shading
	sh.light, sh.color_type, sh.show_backface_culling, sh.show_cavity = "STUDIO", "TEXTURE", True, True
	for m in bpy.data.materials:
		if m.name != "Lid":
			m.node_tree.nodes.active = next(n for n in m.node_tree.nodes if n.type == "TEX_IMAGE" and n.image.name.endswith("Color"))
	scene.world = scene.world or bpy.data.worlds.new("World")
	scene.world.color = (0.045, 0.2, 0.06)
	scene.view_settings.view_transform = "Standard"
	scene.render.resolution_x, scene.render.resolution_y = 360, 400
	cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
	cam.data.type, cam.data.ortho_scale = "ORTHO", 8.4
	scene.collection.objects.link(cam)
	scene.camera = cam
	if faces:
		cam.data.ortho_scale = 3.4
	def shot(yaw):
		way = V((math.sin(yaw), -math.cos(yaw), 0.12)).normalized()  # from the front, toward his right
		cam.location = V((0, 0, 3.0 if faces else 2.4)) - way * -20
		cam.rotation_euler = way.to_track_quat("Z", "Y").to_euler()
		scene.render.filepath = os.path.join(bpy.app.tempdir, "f.png")
		bpy.ops.render.render(write_still=True)
		img = bpy.data.images.load(scene.render.filepath)
		px = np.array(img.pixels[:], dtype=np.float32).reshape(400, 360, 4)
		bpy.data.images.remove(img)
		return px
	def save(px, file):
		img = bpy.data.images.new("out", px.shape[1], px.shape[0])
		img.pixels = px.ravel()
		img.filepath_raw, img.file_format = file, "PNG"
		img.save()
		bpy.data.images.remove(img)
	if faces:
		mouse = importlib.import_module("build-axe-mouse")
		rows = []
		for m, shut in [(m, 0) for m in mouse.moods_of()[0].values()] + [(mouse.moods_of()[0]["neutral"], 1)]:  # and a blink
			rig.pose(None)
			for p, ob in things:
				ob.matrix_world = STAND @ p["now"]
				if "roll" in p:
					ob.hide_render, at = mouse.emote(p, rig.parts, m, shut)
					ob.matrix_world = STAND @ p["now"] @ p["rest"].inverted() @ at
			rows.append([shot(yaw) for yaw in (math.pi, math.pi - 0.6)])
		return save(np.concatenate([np.concatenate([r[v] for r in rows], 1) for v in (1, 0)], 0), os.path.join(FOLDER, "faces.png"))
	N, moves = 16, []
	for name in ("walk", "run", "chop"):
		for i in range(N):
			rig.pose(None if name == "chop" else math.tau * i / N, run=int(name == "run"), strike=(HIT + recover) * i / (N - 1) if name == "chop" else None)
			for p, ob in things:
				ob.matrix_world = STAND @ p["now"]
			moves.append([shot(yaw) for yaw in (math.pi - 0.4, math.pi / 2, -math.pi / 2, 0)])
	save(np.concatenate([np.concatenate([moves[m * N + i][v] for i in range(0, N, 2)], 1) for m in (2, 1, 0) for v in (1, 0)], 0), os.path.join(FOLDER, "moves.png"))
	n = 0
	for m, laps in ((0, 3), (1, 4), (2, 3)):
		for _ in range(laps):
			for i in range(N):
				save(np.concatenate(moves[m * N + i], 1), os.path.join(bpy.app.tempdir, f"m{n:03}.png"))
				n += 1
	subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-framerate", "24", "-i", os.path.join(bpy.app.tempdir, "m%03d.png"), "-pix_fmt", "yuv420p", os.path.join(FOLDER, "moves.mp4")], check=True)


gear()
if "face" in WHAT:
	split_face()
	sys.exit()  # the names above were read before
if "upload" in WHAT:
	os.makedirs(UPLOAD, exist_ok=True)
	for name, file in WANTED.items():
		shutil.copyfile(os.path.join(FOLDER, file), os.path.join(UPLOAD, name + os.path.splitext(file)[1]))
		if file.endswith(".obj"):
			named(os.path.join(UPLOAD, name + ".obj"))
if "model" in WHAT:
	ids, file = {}, os.path.join(UPLOAD, "ids.txt")
	if os.path.exists(file):
		with open(file, encoding="utf8") as f:
			ids = dict(l.strip().split(" = ") for l in f if " = " in l)
	model(ids, os.path.join(walkrig.ROOT, "src", "shared", "Models", "Bugs", "Axe Rat.rbxmx"))
	print("AXE RAT", NAME, "waiting for", len(set(WANTED) - set(ids)), "of", len(WANTED), "uploads")
if "film" in WHAT:
	film()
if "faces" in WHAT:
	film(faces=True)
