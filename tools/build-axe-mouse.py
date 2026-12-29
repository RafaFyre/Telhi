# Axe Mouse: the rigged Mouse Warrior (tools/rig-mouse-warrior.py, its Armed version) as the game takes a model: parts in one color each, joints, studs. His arms hang at his sides;
# Gear.luau's "shoulder" and "strap" holds put them back exactly as sculpted, with the axe and shield in them.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --python-exit-code 1 -P tools/build-axe-mouse.py -- build     (or -- film <folder for stills> stand|walk|run|swing|blink|faces, once Walk.luau and Gear.luau have what build prints)
#   build -> assets/models/axe-mouse/meshes/, the upload package, and src/shared/Models/Bugs/Axe Mouse.rbxmx and Axe Mouse Gear.rbxmx
#   film  -> assets/models/axe-mouse/stand.png, walk.mp4, run.mp4, swing.mp4, blink.png: posed by tools/walkrig.py, which does what BugAnim does
# shortcut: a piece with no MeshId is a plain egg in the game. Upload it, put its ID in IDS (a line each: BB_axemouse_Body = rbxassetid://123) and build again.
import math, os, shutil, sys
sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import bmesh, bpy, bugparts, numpy as np, walkrig
from mathutils import Matrix, Vector as V
from mathutils.bvhtree import BVHTree
from obj_names import named

MESH_IDS = {
	"Body": "", "Cloak": "", "Head": "", "Ears": "", "Dark": "", "Nose": "", "BrowSkin": "", "RightBrow": "", "LeftBrow": "", "Gums": "", "Teeth": "", "RightEye": "", "LeftEye": "", "RightPupil": "", "LeftPupil": "", "UpperLid": "", "LowerLid": "",
	"RightUpperArm": "", "LeftUpperArm": "", "RightForearm": "", "LeftForearm": "", "RightHand": "", "LeftHand": "",
	"RightThigh": "", "LeftThigh": "", "RightShin": "", "LeftShin": "", "RightFoot": "", "LeftFoot": "",
	"Tail1": "", "Tail2": "", "Tail3": "", "Tail4": "", "Tail5": "", "Tail6": "", "Tail7": "", "Axe": "", "RoundShield": "",
}
FRESH = {"Nose", "BrowSkin", "RightBrow", "LeftBrow"}  # what takes the place of Dark, his nose and brows in one, so the brows can move (Rafa, 2026-12-28): until all of these have IDs the game keeps Dark, and he scowls with his lids alone
BROWS = os.path.join(walkrig.MODELS, "big-bugs-upload", "rodent-brows")  # copies of those, from every rodent, to upload together
NAME, GAIT, HOLDING = "Axe Mouse", "axeMouse", {"right": "Axe", "left": "Round Shield"}  # (tools/build-rabbits.py puts its own in these, and in MESH_IDS to GAME)
SOURCE = os.path.join(walkrig.MODELS, "mouse-warrior", "rigged-2", "Mouse Warrior Armed.blend")
OUT = os.path.join(walkrig.MODELS, "axe-mouse")
UPLOAD = os.path.join(walkrig.MODELS, "big-bugs-upload", "axe-mouse")
IDS = os.path.join(walkrig.MODELS, "big-bugs-upload", "ids.txt")  # the rabbits' too
BUGS = os.path.join(walkrig.ROOT, "src", "shared", "Models", "Bugs")
K = 0.035  # studs to the sculpt's unit: 3.3 to the top of his head, as the Mouse Guard
GAME = Matrix(((-K, 0, 0, -14.7 * K), (0, 0, K, 0), (0, K, 0, 3.9 * K), (0, 0, 0, 1)))  # the sculpt faces -Y, its right -X
SIDES = (("Right", 1), ("Left", -1))
LIDS = (("UpperLid", -20, 98, 102), ("LowerLid", -66, -15, -52))  # what each covers when shut, degrees up from straight ahead, and how far it rolls there


def link():
	with bpy.data.libraries.load(SOURCE) as (src, dst):
		dst.objects, dst.actions = src.objects, src.actions
	for o in dst.objects:
		bpy.context.scene.collection.objects.link(o)
	return next(o for o in dst.objects if o.type == "ARMATURE")


def unseen(name, others):  # drops what can't be seen from anywhere ahead, but for the faces round those that can
	def tree(obs):
		verts, faces = [], []
		for o in obs:
			n = len(verts)
			verts += [bpy.data.objects[o].matrix_world @ v.co for v in bpy.data.objects[o].data.vertices]
			faces += [[n + i for i in p.vertices] for p in bpy.data.objects[o].data.polygons]
		return BVHTree.FromPolygons(verts, faces)
	ob, all_ = bpy.data.objects[name], tree([name, *others])
	ways = [V((math.sin(a) * math.cos(b), -math.cos(a) * math.cos(b), math.sin(b))) for a in np.arange(-1.6, 1.7, 0.2) for b in (-1, -0.6, -0.3, 0, 0.3, 0.6, 1)]
	seen = set()
	for p in ob.data.polygons:
		if any(p.normal.dot(d) > 0 and not all_.ray_cast(ob.matrix_world @ p.center + d * 0.05, d)[0] for d in ways):
			seen.update(p.vertices)
	assert seen
	bm = bmesh.new()
	bm.from_mesh(ob.data)
	bmesh.ops.delete(bm, geom=[f for f in bm.faces if not any(v.index in seen for v in f.verts)], context="FACES")
	bm.to_mesh(ob.data)
	bm.free()


def lid(name, size, low, high, across=8):  # a strip of an eyeball's skin from low to high (degrees up from straight ahead), pointed at its sides, its front edge turned in to the eye
	verts, faces = [V((k * size, 0, 0)) for k in (1, -1)], []
	rows = np.linspace(high, low, max(3, round((high - low) / 22)))
	edge = low if high > 45 else high
	rings = [(a, 1) for a in rows] + [(edge, 0.9)] if edge == low else [(edge, 0.9)] + [(a, 1) for a in rows]
	for a, r in rings:
		for i in range(1, across):
			x = math.pi * i / across
			verts.append(V((math.cos(x), math.sin(x) * math.sin(math.radians(a)), -math.sin(x) * math.cos(math.radians(a)))) * size * r)
	at = lambda j, i: 0 if i == 0 else 1 if i == across else 2 + j * (across - 1) + i - 1
	for j in range(len(rings) - 1):
		for i in range(across):
			f = [at(j, i), at(j, i + 1), at(j + 1, i + 1), at(j + 1, i)]
			faces.append([k for n, k in enumerate(f) if k not in f[:n]])
	j = 3 if edge == low else 3 + across  # a face of the skin itself
	a, b, c = (verts[k] for k in faces[j][:3])
	if (b - a).cross(c - a).dot(a + b + c) < 0:  # it faces out
		faces = [f[::-1] for f in faces]
	bugparts.keep(name, verts, faces)


def middle(level=None):  # of the head, less its ears: at this height, or where it's widest, from his eyes down
	skin = [v + bugparts.molds["Head"][2] for v in bugparts.molds["Head"][0]]
	eyes = sum(bugparts.molds[e + "Eye"][2].y for e, _ in SIDES) / 2
	bands = {y: [v for v in skin if abs(v.y - y) < 0.12] for y in ([level] if level else np.arange(eyes, eyes - 0.5, -0.05))}
	y = max(bands, key=lambda y: max(v.x for v in bands[y]) - min(v.x for v in bands[y]))
	mid = V([(min(v[i] for v in bands[y]) + max(v[i] for v in bands[y])) / 2 for i in range(3)])
	mid.y = y
	return mid


def islands(verts, faces):  # its faces by the pieces they make up, the biggest first
	up = list(range(len(verts)))

	def top(i):
		while up[i] != i:
			i = up[i]
		return i
	for f in faces:
		for i in f[1:]:
			up[top(i)] = top(f[0])
	out = {}
	for f in faces:
		out.setdefault(top(f[0]), []).append(f)
	return sorted(out.values(), key=len, reverse=True)


def whole(name):  # drops the slivers cut loose with a brow, which would fly about with it
	verts, faces, mid, _ = bugparts.molds[name]
	faces = islands(verts, faces)[0]
	used = sorted({i for f in faces for i in f})
	new = {i: k for k, i in enumerate(used)}
	bugparts.keep(name, [verts[i] + mid for i in used], [[new[i] for i in f] for f in faces])


def brow_skin(tris):  # what shows where a brow was: a sheet of skin over the holes and dents the sculpts have under them, within the brow's own outline and carried on from the skin round it
	tree = lambda n: BVHTree.FromPolygons([v + bugparts.molds[n][2] for v in bugparts.molds[n][0]], bugparts.molds[n][1])
	center, skin, step = middle(), tree("Head"), 0.03
	verts, faces = [], []
	for s, _ in SIDES:
		brow, mid = tree(s + "Brow"), bugparts.molds[s + "Brow"][2]
		z = (center - mid).normalized()
		x = V((0, 1, 0)).cross(z).normalized()
		n = 26  # cells to each side: past the brow's ends
		way = {(i, j): (x * math.tan(i * step) + z.cross(x) * math.tan(j * step) - z).normalized() for i in range(-n, n + 1) for j in range(-n, n + 1)}
		near = lambda c, r: [(c[0] + i, c[1] + j) for i in range(-r, r + 1) for j in range(-r, r + 1) if (c[0] + i, c[1] + j) in way]
		under = {c for c, w in way.items() if brow.ray_cast(center + w * 3, -w)[0]}
		grown = {d for c in under for d in near(c, 1)}
		far = {}
		for c, w in way.items():
			hit, out = skin.ray_cast(center + w * 3, -w)[:2]
			if c not in grown and hit and out.dot(w) > 0.6:
				far[c] = (hit - center).length
		usual = float(np.median([far[c] for c in far if any(d in grown for d in near(c, 3))]))
		far = {c: d for c, d in far.items() if abs(d - usual) < 0.12}  # not his ears, nor deep in his eyes' sockets
		sheet = dict.fromkeys(way, usual) | far
		for _ in range(400):
			sheet |= {c: sum(sheet[d] for d in near(c, 1)) / len(near(c, 1)) for c in way if c not in far and max(abs(c[0]), abs(c[1])) < n}
		cells = sorted(c for c in grown if all(d in grown for d in ((c[0] + 1, c[1]), (c[0], c[1] + 1), (c[0] + 1, c[1] + 1))))
		at = {}
		for i, j in cells:
			f = [at.setdefault(c, len(at)) for c in ((i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1))]
			faces.append([len(verts) + k for k in f])
		verts += [center + way[c] * (sheet[c] - 0.006) for c in at]
	me = bpy.data.meshes.new("BrowSkin")
	me.from_pydata(verts, [], faces)
	ob = bpy.data.objects.new("BrowSkin", me)
	bpy.context.scene.collection.objects.link(ob)
	m = ob.modifiers.new("Fewer", "DECIMATE")
	m.ratio = tris / (2 * len(faces))
	me = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
	verts, faces = [v.co.copy() for v in me.vertices], [[*p.vertices] for p in me.polygons]
	faces = [f if (verts[f[1]] - verts[f[0]]).cross(verts[f[2]] - verts[f[0]]).dot(verts[f[0]] - center) > 0 else f[::-1] for f in faces]
	bpy.data.objects.remove(ob)
	assert sum(len(f) - 2 for f in faces) <= tris + 4, len(faces)
	bugparts.keep("BrowSkin", verts, faces)


def brow(s, side, head, put):  # hangs a brow where BugFace turns it: about the middle of the head
	pivot = middle()
	verts, _, mid, _ = bugparts.molds[s + "Brow"]
	p = put("Brow", s + "Brow", head)
	p["joint"], p["roll"] = pivot - mid, bugparts.dip(verts, (mid - pivot).normalized(), side)


def build():
	rig = link()
	rig.data.pose_position = "REST"
	bpy.context.view_layer.update()
	joint = {b.name: GAME @ b.head_local for b in rig.data.bones}
	at = lambda o: bpy.data.objects[o].matrix_world
	colors = {}

	def tone(o):
		c = bpy.data.objects[o].data.materials[0].node_tree.nodes["Principled BSDF"].inputs[0].default_value
		return tuple(round(255 * (v * 12.92 if v <= 0.0031308 else 1.055 * v ** (1 / 2.4) - 0.055)) for v in c[:3])

	def piece(name, obs, frame=Matrix(), extra=None):  # these objects as one mesh, measured from frame
		verts, faces, back = [], [], frame.inverted() @ GAME
		for o in obs:
			n = len(verts)
			verts += [back @ at(o) @ v.co for v in bpy.data.objects[o].data.vertices]
			faces += [[n + i for i in p.vertices] for p in bpy.data.objects[o].data.polygons]
		if extra:
			n = len(verts)
			verts += [frame.inverted() @ v for v in extra[0]]
			faces += [[n + i for i in f] for f in extra[1]]
		bugparts.keep(name, verts, faces)
		colors[name] = tone(obs[0])

	def put(name, of, parent=bugparts.root, frame=Matrix(), jointed=False, tip=None):
		p = bugparts.molded(name, of, colors[of], parent, frame)
		p.pop("joint", None)
		if jointed:
			p["joint"] = -bugparts.molds[of][2]
		if tip:
			p["tip"] = frame.inverted() @ tip - bugparts.molds[of][2]
		return p

	spot = lambda n: Matrix.Translation(joint[n])
	piece("Body", ["Chest", "Hips"])
	piece("Cloak", ["Cloak"])
	piece("Head", ["Head", "UpperJaw", "LowerJaw", "RightEarBack", "LeftEarBack"])
	piece("Ears", ["RightEar", "LeftEar"])
	piece("Dark", ["Nose", "RightBrow", "LeftBrow"])
	for n in ("Nose", "RightBrow", "LeftBrow"):
		piece(n, [n])
	unseen("Mouth", ["Head", "UpperJaw", "LowerJaw", "Teeth", "Nose", "RightEye", "LeftEye", "Cloak", "Chest"])
	piece("Gums", ["Mouth"])  # (a part named Mouth would get BugFace's drawn one; his tongue is shut inside)
	piece("Teeth", ["Teeth"])
	put("Body", "Body")
	head = put("Head", "Head")
	for n in ("Ears", "Dark", "Nose", "Gums", "Teeth"):
		put(n, n, head)
	for s, _ in SIDES:
		eye = bpy.data.objects[s + "Eye"]
		ball = [eye.matrix_world @ v.co for v in eye.data.vertices]
		mid = V([(min(v[i] for v in ball) + max(v[i] for v in ball)) / 2 for i in range(3)])
		iris = bpy.data.objects[s + "Pupil"]
		for v in iris.data.vertices:  # they stood up to a fifth of the eye out of it, in the way of his lids: laid close along it
			off = iris.matrix_world @ v.co - mid
			v.co = iris.matrix_world.inverted() @ (mid + off * min(1, 9.3 * 1.05 / off.length))
		for n in ("Eye", "Pupil"):
			piece(s + n, [s + n])
			put(n, s + n, head)
	bugparts.even.update(("RightEye", "LeftEye"))  # round, so nobody sees the half turn; BugFace rolls the pupils about their axes
	# His lids rest rolled back inside his head, past his brow and under his cheek, and meet a little below the middle of the eye (BugFace: Roll)
	size = max(bugparts.molds["RightEye"][3]) / 2 * 1.105  # its flats dip to 0.96 of that: still over his pupils, wherever he looks
	for n, low, high, roll in LIDS:
		lid(n, size, low + roll, high + roll)
		colors[n] = colors["Head"]
		for s, _ in SIDES:
			p = put(f"{s} {'' if n == 'UpperLid' else 'Lower '}Eyelid", n, head, Matrix.Translation(bugparts.molds[s + "Eye"][2]))
			p["roll"], p["clear"] = math.radians(roll), 1
	verts, faces, mid, size = bugparts.molds["RightBrow"]  # a sliver of the sculpt's trails from its outer end, along the eye
	faces = [f for f in faces if not (sum(verts[i].x for i in f) / len(f) > -0.05 * size.x and sum(verts[i].y for i in f) / len(f) < -0.03 * size.y)]
	bugparts.keep("RightBrow", [v + mid for v in verts], faces)
	for s, side in SIDES:
		whole(s + "Brow")
		brow(s, side, head, put)
	brow_skin(48)
	colors["BrowSkin"] = colors["Head"]
	put("BrowSkin", "BrowSkin", head)
	back = bugparts.group("LeftWing")  # his cloak swings back from its WingRoot as he goes, as the Bee's wings do (gait.wings)
	put("Cloak", "Cloak", back)
	bugparts.ball("WingRoot", joint["Cloak"], 0.1, colors["Cloak"], back)

	for s, side in SIDES:
		for n, name, tip in (("Thigh", "Leg", None), ("Shin", "Shin", joint[s + "Foot"]), ("Foot", "Foot", None)):
			piece(s + n, [s + n], spot(s + n))
			put(name, s + n, frame=spot(s + n), jointed=n != "Foot", tip=tip)

	say = {}
	three = lambda v: "Vector3.new(" + ", ".join(f"{c:.3f}" for c in v) + ")"
	from_to = lambda a, b: V(a).rotation_difference(V(b)).to_matrix().to_4x4()
	gear = {"name": "Axe Mouse Gear", "kind": "model", "kids": []}
	for s, side in SIDES:
		shoulder, elbow, wrist = (joint[s + n] for n in ("UpperArm", "Forearm", "Hand"))
		out = lambda v: V((v[0] * side, v[1], v[2]))
		up, low = bugparts.hang(shoulder, elbow), bugparts.hang(elbow, wrist)
		fist = [o.name for o in bpy.data.objects if o.name.startswith((s + "Finger", s + "Thumb"))]
		a, b = {"Right": ("RightFinger1", "RightFinger3"), "Left": ("LeftFinger4", "LeftFinger1")}[s]
		plug, faces = [], []  # fills the hole through his fist, for when it's empty
		for k in (-3.5, 0, 3.5):
			bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=(5.5 if k else 6.5) * K)
			ball = bpy.context.object
			mid = GAME @ V({"Right": (-57.5, -16.5, 60), "Left": (9.5, -22, 35)}[s]) + (joint[a] - joint[b]).normalized() * k * K
			faces += [[len(plug) + i for i in p.vertices] for p in ball.data.polygons]
			plug += [mid + v.co for v in ball.data.vertices]
			bpy.data.objects.remove(ball)
		piece(s + "UpperArm", [s + "UpperArm"], up)
		piece(s + "Forearm", [s + "Forearm"], low)
		piece(s + "Hand", [s + "Hand", *fist], low, (plug, faces))
		palm = low @ bugparts.molds[s + "Hand"][2]
		# hanging at his side; Gear.equip turns each half back by the shortest way, which is how it got here
		hung = from_to(elbow - shoulder, out((0.5, -1, 0.08)))
		bent = shoulder + hung.to_3x3() @ (elbow - shoulder)
		fall = from_to(palm - elbow, out((0.1, -1, -0.22)))
		up, low_ = Matrix.Translation(shoulder) @ hung @ up.to_3x3().to_4x4(), Matrix.Translation(bent) @ fall @ low.to_3x3().to_4x4()
		held = {"Right": ("WeaponArm", "WeaponForearm"), "Left": ("Arm", "Forearm")}[s]
		put(held[0], s + "UpperArm", frame=up, jointed=True)
		fore = put(held[1], s + "Forearm", frame=low_, jointed=True)
		put("Hand", s + "Hand", fore, low_)
		size = max(1, ((elbow - shoulder).length + (palm - elbow).length) / 1.3)  # how much bigger Gear.luau makes a weapon for these arms

		it, name = ("Axe", "Axe") if s == "Right" else ("Shield", "RoundShield")
		pts = np.array([GAME @ at(it) @ v.co for v in bpy.data.objects[it].data.vertices])
		mean = V(pts.mean(0))
		axes = np.linalg.eigh(np.cov(pts.T))[1]
		if it == "Axe":  # ahead: up its handle to the head; top: away from its edge
			aim = V(axes[:, 2])
			aim = aim if aim.dot(mean - palm) > 0 else -aim
			far = V(pts[(pts - np.array(palm)) @ np.array(aim) > 1.6].mean(0)) - palm
			top = -(far - aim * far.dot(aim)).normalized()
		else:  # ahead: out of its face
			aim = V(axes[:, 0])
			aim, top = aim if aim.dot(V((0, 0, -1))) > 0 else -aim, V((0, 1, 0))
		x = top.cross(-aim).normalized()
		frame = Matrix.Translation(palm) @ Matrix((x, (-aim).cross(x), -aim)).transposed().to_4x4()
		piece(name, [it], frame)
		g = {"name": it, "kind": "model", "kids": []}
		gear["kids"].append(g)
		put("Weapon", name, g)
		say[it] = f"upper = {three(out((elbow - shoulder).normalized()))}, fore = {three(out((palm - elbow).normalized()))}, aim = {three(out(aim))}, top = {three(top)}; scale = {1 / size:.4f}"
	for i in range(1, 8):  # each hung on the one before, at its Joint (BugAnim's TAIL)
		piece(f"Tail{i}", [f"Tail{i}"], spot(f"Tail{i}"))
		put("Tail" if i == 1 else f"Tail{i}", f"Tail{i}", frame=spot(f"Tail{i}"), jointed=True)

	for n, v in say.items():
		print("HOLD", n, v)
	rows(rig)
	export(gear)


def rows(rig):  # Walk.gaits.axeMouse's, read off the rig's walk and run; each leg's, averaged, as the game has one set for both
	scene = bpy.context.scene
	rig.data.pose_position = "POSE"
	rig.animation_data_create()
	soles = {s: [v.co for v in bpy.data.objects[s + "Foot"].data.vertices] for s, _ in SIDES}
	print("GAIT")
	for name, frames, legs in (("Walk", 24, 20), ("Run", 14, 24)):
		rig.animation_data.action = bpy.data.actions[name]
		rig.animation_data.action_slot = bpy.data.actions[name].slots[0]

		def look(t):
			f = 1 + (t % 1) * frames
			scene.frame_set(int(f), subframe=f % 1)
			return {b.name: b.matrix.copy() for b in rig.pose.bones}
		base = {b.name: b.matrix_local.to_3x3() for b in rig.data.bones}
		table = []
		for i in range(legs):
			got = []
			for s, off in (("Left", 0), ("Right", 0.5)):  # his left foot lands at 0
				m = look(i / legs + off)
				hip, knee, ankle = (GAME @ m[s + n].translation for n in ("Thigh", "Shin", "Foot"))
				thigh, shin = walkrig.forward(knee - hip), walkrig.forward(ankle - knee)
				toe = GAME.to_3x3() @ (m[s + "Foot"].to_3x3() @ base[s + "Foot"].inverted() @ V((0, -1, 0)))
				got.append((thigh, thigh - shin, math.atan2(toe.y, -toe.z)))
			table.append([i / legs, *(math.degrees(sum(g[k] for g in got) / 2) for k in range(3))])
		print(f"	{name} leg = {{")
		for i in range(0, legs, 8):
			print("		" + " ".join(f"{{ {r[0]:.4f}, {r[1]:.0f}, {r[2]:.0f}, {r[3]:.0f} }}," for r in table[i:i + 8]).replace("-0 ", "0 "))
		if name == "Run":
			hop = []
			for i in range(16):
				look(i / 32)
				bpy.context.view_layer.update()
				hop.append(max(0, min((bpy.data.objects[s + "Foot"].matrix_world @ v).z for s, _ in SIDES for v in soles[s])) * K * 100)
			print("	hop = { " + ", ".join(f"{{ {i / 16:.4f}, {h:.0f} }}" for i, h in enumerate(hop)) + " },")
	for name, size, off, bend in (("Walk", 0.42, 0.05, 0.22), ("Run", 0.75, -0.10, 1.15)):  # arms() in the rig's script
		swing = [size * math.cos(i / 12 * math.tau) + off for i in range(12)]
		print(f"	{name} arm = {{ " + ", ".join(f"{{ {i / 12:.3f}, {math.degrees(a):.0f}, {math.degrees(bend + max(0, a) * 0.4):.0f} }}" for i, a in enumerate(swing)) + " },")


def without(it, pieces):
	return it | {"kids": [without(k, pieces) for k in it["kids"] if k.get("piece") not in pieces]}


def write(path, root, ids, walk=None):
	text = bugparts.xml(root, bugparts.SHARED_IDS | ids)
	if walk:
		text = text.removesuffix("</Item>\n") + f'<Item class="StringValue"><Properties><string name="Name">Walk</string><string name="Value">{walk}</string></Properties></Item>\n</Item>\n'
	with open(path, "w", encoding="utf8") as f:
		f.write('<roblox version="4">\n' + text + "</roblox>\n")


def export(gear):
	bugparts.root["name"] = NAME
	made = [n for n in bugparts.molds if n not in ("Ball", "Rod")]
	assert set(made) == set(MESH_IDS), set(made) ^ set(MESH_IDS)
	if os.path.exists(IDS):
		with open(IDS, encoding="utf8") as f:
			ids = dict(l.strip().split(" = ") for l in f if " = " in l)
		ours = {n.removeprefix(f"BB_{GAIT.lower()}_"): i for n, i in ids.items() if n.startswith(f"BB_{GAIT.lower()}_")}
		ours = {n: i for n, i in ours.items() if n not in SKIP}
		assert set(ours) <= set(MESH_IDS), f"ids.txt names no such mesh: {set(ours) - set(MESH_IDS)}"
		MESH_IDS.update(ours)
	assert all(abs(p["cf"].to_3x3().determinant() - 1) < 1e-4 for p in bugparts.parts), "a rotation, never mirrored"
	shutil.rmtree(UPLOAD, ignore_errors=True)
	os.makedirs(UPLOAD)
	os.makedirs(BROWS, exist_ok=True)
	os.makedirs(os.path.join(OUT, "meshes"), exist_ok=True)
	to_blender = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
	count = 0
	for n in made:
		verts, faces = bugparts.molds[n][:2]
		me = bpy.data.meshes.new(n)
		me.from_pydata(verts, [], faces)
		if n in UVS:
			me.uv_layers.new(name="UVMap").data.foreach_set("uv", UVS[n].astype(np.float32).ravel())
		me.shade_smooth()
		me.set_sharp_from_angle(angle=math.radians(40))
		count += sum(len(f) - 2 for f in faces) if n != "Dark" else 0
		ob = bpy.data.objects.new(n, me)
		bpy.context.scene.collection.objects.link(ob)
		ob.matrix_world = to_blender @ Matrix.Rotation(math.pi if n == "Body" else 0, 4, "Y")
		bpy.ops.object.select_all(action="DESELECT")
		ob.select_set(True)
		file = os.path.join(OUT, "meshes", n + ".obj")
		bpy.ops.wm.obj_export(filepath=file, export_selected_objects=True, export_materials=False, export_triangulated_mesh=True)
		named(file)
		named(shutil.copy(file, os.path.join(UPLOAD, f"BB_{GAIT.lower()}_{n}.obj")))
		if n in FRESH:
			shutil.copy(os.path.join(UPLOAD, f"BB_{GAIT.lower()}_{n}.obj"), BROWS)
		bpy.data.objects.remove(ob)
	# for film: every piece under a stand-in ID of its own
	names = {n: f"rbxassetid://{i + 1}" for i, n in enumerate(MESH_IDS)}
	write(os.path.join(OUT, NAME + ".rbxmx"), without(bugparts.root, {"Dark"}), names, GAIT)
	write(os.path.join(OUT, NAME + " Gear.rbxmx"), gear, names)
	waiting = [n for n, i in MESH_IDS.items() if not i]
	for n in waiting:  # eggs
		bugparts.molds[n] = (*bugparts.molds[n][:3], V((1, 1, 1)))
	ids = {n: i or bugparts.SHARED_IDS["Ball"] for n, i in MESH_IDS.items()}
	write(os.path.join(BUGS, NAME + ".rbxmx"), without(bugparts.root, {"Dark"} if all(MESH_IDS[n] for n in FRESH) else FRESH), ids, GAIT)
	write(os.path.join(BUGS, NAME + " Gear.rbxmx"), gear, ids)
	count += sum(len(f) - 2 for n in ("UpperLid", "LowerLid") for f in bugparts.molds[n][1])  # there are two of each
	assert count <= 15968, "no more than the Bumblebee (Rafa)"
	print("built", NAME + ":", len(bugparts.parts), "parts,", count, "triangles;", len(waiting), "of", len(made), "meshes still eggs")


def moods_of():  # BugFace's FACES
	src = walkrig.read("src", "client", "BugFace.luau")
	rows = walkrig.re.findall(r"\n\t(\w+) = \{ (close = [^}]*) \}", src)
	number = lambda n: float(walkrig.re.search(rf"\nlocal {n} = ([\d.]+)", src)[1])
	return {n: {k: float(v) for k, v in (x.split(" = ") for x in row.split(", "))} for n, row in rows}, number("LID_TILT"), number("PEEK")


def emote(p, parts, m, shut=0):  # BugFace's: is this lid or brow unseen, and where is it, for a face; shut: how far into a blink
	_, lid_tilt, peek = moods_of()
	at, side = p["rest"].translation, math.copysign(1, p["rest"].translation.x)
	if p["name"] == "Brow":
		pivot = p["rest"] @ p["joint"]
		z = (pivot - at).normalized()
		x = V((0, 1, 0)).cross(z).normalized()
		P = Matrix.Translation(pivot) @ Matrix((x, z.cross(x), z)).transposed().to_4x4()
		return False, P @ walkrig.rx(m["raise"] + m["cock"] * side) @ walkrig.rz((m["tilt"] - p["roll"]) * side) @ P.inverted() @ p["rest"]
	eye = min((q["rest"].translation for q in parts if q["name"] == "Eye"), key=lambda e: (e - at).length)
	lower = "Lower" in p["name"]
	want = m["lower" if lower else "close"]
	on = shut + (peek + (1 - peek) * want if want else 0) * (1 - shut)
	lean = 0 if lower else m["tilt"] * lid_tilt * side * (1 - shut)
	return not on, Matrix.Translation(eye) @ walkrig.rz(lean) @ walkrig.rx(-p["roll"] * on) @ Matrix.Translation(-eye) @ p["rest"]


SKIP = set()  # meshes ids.txt may name that this model hasn't got
ZOOM = 1  # how much more of the world the films show, for a big one
BOTH = False  # are the insides of his meshes drawn too?
UVS, PICTURE = {}, None  # (tools/rabbit_paint.py's: where each corner of a mesh is on the picture, and the picture's file)

PICTURES = {}  # a mesh's file: a picture of its own


def clothe(ob, p):  # a part's look in the films: its color, or its place on the picture
	if not PICTURE:
		return
	mat = bpy.data.materials.new(p["name"])
	mat.diffuse_color = ob.color
	with open(p["mesh"]) as f:
		lines = [l.split() for l in f]
	spots = [[float(c) for c in t[1:3]] for t in lines if t and t[0] == "vt"]
	if spots:
		ob.data.uv_layers.new(name="UVMap").data.foreach_set("uv", [c for t in lines if t and t[0] == "f" for v in t[1:] for c in spots[int(v.split("/")[1]) - 1]])
		mat.use_nodes = True
		node = mat.node_tree.nodes.new("ShaderNodeTexImage")
		node.image = bpy.data.images.load(PICTURES.get(os.path.basename(p["mesh"]), PICTURE), check_existing=True)
		mat.node_tree.links.new(node.outputs[0], next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs[0])
		mat.node_tree.nodes.active = node
	ob.data.materials.append(mat)


def film(what, stills_to):
	walkrig.mesh_files = lambda: {f"rbxassetid://{i + 1}": os.path.join(OUT, "meshes", n + ".obj") for i, n in enumerate(MESH_IDS)} | {bugparts.SHARED_IDS["Ball"]: os.path.join(walkrig.MODELS, "ant-major", "meshes", "Ball.obj")}
	scene = bpy.context.scene
	scene.render.engine = "BLENDER_WORKBENCH"
	sh = scene.display.shading
	sh.light, sh.color_type, sh.show_cavity, sh.cavity_type, sh.show_specular_highlight, sh.show_backface_culling = "STUDIO", "TEXTURE" if PICTURE else "OBJECT", True, "BOTH", False, not BOTH
	scene.display.render_aa = "8"
	scene.view_settings.view_transform, scene.view_settings.exposure = "Standard", 0.9
	scene.world = bpy.data.worlds.new("World")
	scene.world.color = (0.72, 0.7, 0.66)
	cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
	cam.data.type, cam.data.clip_end = "ORTHO", 200
	scene.collection.objects.link(cam)
	scene.camera = cam
	world = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
	moods = moods_of()[0]
	rigs = {}
	for key, holding in (("armed", HOLDING), ("bare", None)):
		r = rigs[key] = walkrig.Rig(os.path.join(OUT, NAME + ".rbxmx"), holding, OUT)
		for p in r.parts:
			verts, faces = walkrig.load_obj(p["mesh"])
			me = bpy.data.meshes.new(p["name"])
			me.from_pydata(verts, [], faces)
			me.transform(Matrix.Diagonal((*p["size"], 1)))
			me.shade_smooth()
			me.set_sharp_from_angle(angle=math.radians(40))
			p["ob"] = bpy.data.objects.new(p["name"], me)
			p["ob"].color = (*[(c / 255 / 12.92 if c <= 10 else ((c / 255 + 0.055) / 1.055) ** 2.4) for c in p["color"]], 1)
			clothe(p["ob"], p)
			scene.collection.objects.link(p["ob"])

	def shot(key, yaw, file, px=480, close=False, shut=0, mood="neutral", **how):
		rigs[key].pose(**how)
		for k, r in rigs.items():
			for p in r.parts:
				p["ob"].hide_render = k != key
				if k == key:
					p["ob"].matrix_world = world @ p["now"]
					face = p["now"] @ p["rest"].inverted()  # BugFace's blink
					if "roll" in p:
						p["ob"].hide_render, at = emote(p, r.parts, moods[mood], shut)
						p["ob"].matrix_world = world @ face @ at
		cam.matrix_world = Matrix.Translation((0, 0, (2.7 if close else 2.2) * ZOOM)) @ Matrix.Rotation(yaw + math.pi, 4, "Z") @ Matrix.Translation((0, -50, 0)) @ Matrix.Rotation(math.pi / 2, 4, "X")
		cam.data.ortho_scale = (2.4 if close else 6.8) * ZOOM
		scene.render.resolution_x = scene.render.resolution_y = px
		scene.render.filepath = file
		bpy.ops.render.render(write_still=True)
		img = bpy.data.images.load(file)
		a = np.array(img.pixels[:], dtype=np.float32).reshape(px, px, 4)
		bpy.data.images.remove(img)
		return a

	def keep(a, file):
		img = bpy.data.images.new("Sheet", a.shape[1], a.shape[0])
		img.pixels = a.ravel()
		img.filepath_raw, img.file_format = file, "PNG"
		img.save()
		bpy.data.images.remove(img)
	tmp = os.path.join(bpy.app.tempdir, "one.png")
	yaws = (0, math.pi / 5, math.pi / 2, math.pi)
	if what == "stand":
		return keep(np.concatenate([np.concatenate([shot(k, y, tmp) for y in yaws], 1) for k in ("bare", "armed")], 0), os.path.join(OUT, "stand.png"))
	if what == "blink":
		looks = [np.concatenate([shot("armed", y, tmp, close=True, shut=s) for s in (0, 0.25, 0.5, 0.75, 1)], 1) for y in (math.pi / 2, math.pi / 5, 0)]
		return keep(np.concatenate(looks, 0), os.path.join(OUT, "blink.png"))
	if what == "faces":  # each of BugFace's, in its order
		looks = [np.concatenate([shot("armed", y, tmp, close=True, mood=m) for m in moods], 1) for y in (math.pi / 2, math.pi / 5, 0)]
		return keep(np.concatenate(looks, 0), os.path.join(OUT, "faces.png"))
	reels = {"walk": (24, lambda t: {"step": t * math.tau, "run": 0}), "run": (14, lambda t: {"step": t * math.tau, "run": 1}), "swing": (30, lambda t: {"strike": strike(t * 1.25)})}
	hit = rigs["armed"].hit
	strike = lambda s: s * hit if s < 1 else hit + s - 1  # BugAnim's: a second to the blow, whatever HIT is
	for name, (n, how) in ((what, reels[what]),):
		folder = os.path.join(bpy.app.tempdir, name)
		os.makedirs(folder, exist_ok=True)
		stills = []
		for f in range(n):
			row = [shot(k, y, tmp, **how(f / n)) for k, y in (("armed", math.pi / 5), ("armed", math.pi / 2), ("bare", math.pi / 5) if name != "swing" else ("armed", 0))]
			keep(np.concatenate(row, 1), os.path.join(folder, f"{f:03}.png"))
			if f % (n // 6) == 0 and len(stills) < 6:
				stills.append(np.concatenate(row, 1)[::2, ::2])
		keep(np.concatenate([np.concatenate(stills[i:i + 2], 1) for i in (4, 2, 0)], 0), os.path.join(stills_to, name + "-stills.png"))
		reel = bpy.data.scenes.new(name)
		reel.sequence_editor_create()
		files, again = sorted(os.listdir(folder)), {"walk": 6, "run": 9, "swing": 4}[name]
		for i in range(n * again):
			reel.sequence_editor.strips.new_image("f", os.path.join(folder, files[i % n]), 1, i + 1)
		reel.frame_start, reel.frame_end = 1, n * again
		reel.render.resolution_x, reel.render.resolution_y, reel.render.fps = 1440, 480, 24
		reel.view_settings.view_transform = "Standard"
		reel.render.image_settings.media_type = "VIDEO"
		reel.render.ffmpeg.format, reel.render.ffmpeg.codec, reel.render.ffmpeg.constant_rate_factor = "MPEG4", "H264", "HIGH"
		reel.render.filepath = os.path.join(OUT, name + ".mp4")
		bpy.context.window.scene = reel
		bpy.ops.render.render(animation=True, scene=name)
		bpy.context.window.scene = scene


if __name__ == "__main__":
	build() if "build" in sys.argv else film(sys.argv[-1], sys.argv[-2])
