# Rigs the cut mouse warrior: one skeleton, three versions (Armed; Unarmed, his stance without axe and shield; Relaxed, hands at his sides), each with an Idle, a Walk and a Run.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b "assets/models/mouse-warrior/Mouse Warrior.blend" --python-exit-code 1 -P tools/rig-mouse-warrior.py -- <folder for the stills> Armed|Unarmed|Relaxed
#   writes assets/models/mouse-warrior/rigged-2/Mouse Warrior <version>.blend and .glb: every part whole on one bone, the three moves as actions at 24 frames a second, in place.
# Then the same with idle|walk|run|poses in the version's place films all three side by side: rigged-2/<move>.mp4, or rigged-2/versions.png.
# Rafa's rabbits (tools/cut-rabbits.py) the same way: -b "assets/models/rabbit-berserker/Rabbit Berserker.blend", and berserker|swordsman|mauler as a last argument; writes to rabbit-<name>/rigged/.
# Moves only turn parts, and shift the hips and chest: the game's joints can do that, but not stretch a part.
import bmesh, bpy, math, os, sys
import numpy as np
from mathutils import Matrix, Quaternion, Vector
from mathutils.bvhtree import BVHTree

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
STILLS, WHAT, *WHO = sys.argv[sys.argv.index("--") + 1:]
WHO = WHO[0] if WHO else "mouse"
MOUSE = WHO == "mouse"
NAME = "Mouse Warrior" if MOUSE else "Rabbit " + WHO.title()
OUT = os.environ.get("OUT") or os.path.join(ROOT, "assets", "models", *(("mouse-warrior", "rigged-2") if MOUSE else ("rabbit-" + WHO, "rigged")))  # the mouse's rigged/ is his first version, with ears all pink
# each hand's handle: the parts its line is read from, and what goes with the weapons when they're put down
HANDLE = {"mouse": {}, "berserker": {"Right": ["RightHaft"], "Left": ["LeftHaft"]}, "swordsman": {"Right": ["Blade", "Hilt"]}, "mauler": {"Right": ["Haft"], "Left": ["Haft"]}}[WHO]
ARMS = {"mouse": ("Axe", "Shield"), "berserker": ("RightAxe", "LeftAxe", "RightHaft", "LeftHaft"), "swordsman": ("Blade", "Hilt", "Shield", "Rim", "Boss"), "mauler": ("Mace", "Haft")}[WHO]
VERSIONS = ("Armed", "Unarmed", "Relaxed")
FRAMES = {"Idle": 192, "Walk": 24, "Run": 14}
os.makedirs(OUT, exist_ok=True)
scene = bpy.context.scene
bpy.context.preferences.filepaths.save_version = 0
X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))
turn = lambda axis, a: Quaternion(axis, a)
sin, cos, tau = math.sin, math.cos, math.tau
SIDES = (("Right", -1), ("Left", 1))
MOUSE_LEG = 26.85  # his thigh, shin and foot, in the sculpt's units


def frame(a, b):
	a = Vector(a).normalized()
	b = (Vector(b) - a * a.dot(Vector(b))).normalized()
	return Matrix((a, b, a.cross(b))).transposed()


from_to = lambda a, b, c, d: (frame(c, d) @ frame(a, b).transposed()).to_quaternion()  # the turn that brings a to c, and b as near d as it goes
ease = lambda u: u * u * (3 - 2 * u)


def split_ear(ear):  # its front stays the pink part, and its back, up to the crest of the rim, is a new one in his fur's yellow. Each is open where they meet
	whole, count = ear.data.copy(), sum(len(p.vertices) - 2 for p in ear.data.polygons)
	for fewer in range(0, 400, 4):  # the cut adds triangles along the rim: the ear first gives up as many
		bm = bmesh.new()
		bm.from_mesh(whole)
		bmesh.ops.triangulate(bm, faces=bm.faces)
		if fewer:
			ear.data = whole
			m = ear.modifiers.new("Fewer", "DECIMATE")
			m.ratio = (count - fewer) / count
			bm.free()
			bm = bmesh.new()
			bm.from_mesh(ear.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh())
			ear.modifiers.remove(m)
		bm.normal_update()
		spread = np.array([v.co for v in bm.verts])
		axis = Vector(np.linalg.eigh(np.cov(spread.T))[1][:, 0])  # the ear is thinnest this way
		axis = -axis if axis.y > 0 else axis
		f = {v: v.normal.dot(axis) for v in bm.verts}
		for _ in range(2):
			f = {v: f[v] * 0.5 + 0.5 * sum(f[e.other_vert(v)] for e in v.link_edges) / len(v.link_edges) for v in bm.verts}
		f = {v: (0 if abs(a) < 0.12 else a) for v, a in f.items()}  # close to the line: on it, so no slivers
		for e in list(bm.edges):
			a, b = e.verts
			if f[a] * f[b] < 0:
				at = f[a] / (f[a] - f[b])
				new = bmesh.utils.edge_split(e, a, at)[1]
				f[new] = 0
		bmesh.ops.connect_verts(bm, verts=[v for v in bm.verts if f[v] == 0])
		bmesh.ops.triangulate(bm, faces=[g for g in bm.faces if len(g.verts) > 3])
		if len(bm.faces) <= count:
			break
		bm.free()
	front = {g for g in bm.faces if sum(f[v] for v in g.verts) > 0}
	bm.faces.index_update()
	pieces, left = [], set(front)
	while left:  # only the ear's own hollow, not bits behind it that happen to face ahead
		piece, edge = set(), [left.pop()]
		while edge:
			g = edge.pop()
			piece.add(g)
			for h in {h for e in g.edges for h in e.link_faces} & left:
				left.remove(h)
				edge.append(h)
		pieces.append(piece)
	front = {g.index for g in max(pieces, key=lambda q: sum(g.calc_area() for g in q))}
	total = len(bm.faces)
	back = ear.copy()
	back.name = ear.name + "Back"
	scene.collection.objects.link(back)
	for o, keep in ((ear, True), (back, False)):
		part = bm.copy()
		part.faces.ensure_lookup_table()
		bmesh.ops.delete(part, geom=[g for g in part.faces if (g.index in front) != keep], context="FACES")
		o.data = bpy.data.meshes.new(o.name)
		part.to_mesh(o.data)
		part.free()
		o.data.shade_smooth()
		o.data.materials.append(whole.materials[0] if keep else scene.objects["Head"].data.materials[0])
	back.parent, back.location, back.rotation_quaternion = ear, (0, 0, 0), Quaternion()
	print(ear.name, "was", count, "triangles, now", len(ear.data.polygons), "in front and", len(back.data.polygons), "behind")
	assert len(ear.data.polygons) + len(back.data.polygons) == total <= count and min(len(ear.data.polygons), len(back.data.polygons)) > count * 0.2


def grip_middles(joint, mesh):  # where in the world the middle of each fist's hole is
	if MOUSE:
		return ("Right", (-57.5, -16.5, 60)), ("Left", (9.5, -22, 35))
	got = []
	for s, parts in HANDLE.items():
		line = np.array([joint[n] + v.co for n in parts for v in mesh[n].vertices])
		fist = np.mean([joint[n] + v.co for n in mesh if n.startswith((s + "Hand", s + "Finger")) for v in mesh[n].vertices], 0)
		along = np.linalg.eigh(np.cov(line.T))[1][:, 2]
		if parts == ["Haft"] or s + "Haft" in parts:
			mid = (line.min(0) + line.max(0)) / 2
		else:
			mid = line.mean(0)
		got.append((s, mid + along * along.dot(fist - mid)))
	return got


def build(version):
	for s, _ in SIDES if MOUSE else ():
		split_ear(scene.objects[s + "Ear"])
	bpy.context.view_layer.update()
	obs = {o.name: o for o in scene.objects}
	parent = {n: o.parent.name if o.parent else None for n, o in obs.items()}
	order = []
	while len(order) < len(obs):
		order += [n for n in obs if n not in order and (parent[n] is None or parent[n] in order)]
	obs_moves = {n: o.get("moves with") for n, o in obs.items()}
	joint = {n: obs[n].matrix_world.translation.copy() for n in order}
	mesh = {n: obs[n].data for n in order}

	# the version's own stance: turned about the joints, then kept as how he rests
	way = {}
	fore = {s: joint[s + "Hand"] - joint[s + "Forearm"] for s, _ in SIDES}
	thumb = {"Right": joint["RightFinger1"] - joint["RightFinger3"], "Left": joint["LeftFinger4"] - joint["LeftFinger1"] if MOUSE else joint["LeftFinger1"] - joint["LeftFinger3"]}  # toward the thumb's side of the hand
	if version != "Armed":
		grips = grip_middles(joint, mesh)
		for n in ARMS:
			order.remove(n)
		for s, at in grips:  # fills the hole the handle left in his fist
			bm = bmesh.new()
			bm.from_mesh(mesh[s + "Hand"])
			for along in (-3.5, 0, 3.5):
				bmesh.ops.create_icosphere(bm, subdivisions=2 if not along else 1, radius=6 if not along else 5, matrix=Matrix.Translation(Vector(at) + thumb[s].normalized() * along - joint[s + "Hand"]))
			bm.to_mesh(mesh[s + "Hand"])
			bm.free()
			mesh[s + "Hand"].shade_smooth()
			mesh[s + "Hand"].set_sharp_from_angle(angle=math.radians(40))
	if version == "Unarmed" and MOUSE:
		way["LeftHand"] = from_to(fore["Left"], thumb["Left"], fore["Left"], Z)
	if version == "Relaxed":
		for s, side in SIDES:
			up, down = Vector((side * 0.50, 0.08, -1)), Vector((side * 0.10, -0.22, -1))
			way[s + "UpperArm"] = (joint[s + "Forearm"] - joint[s + "UpperArm"]).rotation_difference(up)
			way[s + "Forearm"] = from_to(fore[s], thumb[s], down, (-side, -0.8, 0))
			way[s + "Hand"] = from_to(fore[s], thumb[s], (0, -0.12, -1), (-side, -0.45, 0))  # the backs of his hands ahead
	# the sculpt's tail grew out of his left sleeve: from his hips it now goes out through the slit in the cloak and curls up beside him, clear of the arm
	q = Quaternion()
	for i, to in enumerate(((-0.35, 0.80, -0.50), (0.80, 0.60, -0.05), (0.95, 0.10, 0.10), (0.95, 0, 0.30), (0.85, 0, 0.60), (0.50, 0, 0.90), (0.10, 0, 1)) if MOUSE else (), 1):
		tip = joint[f"Tail{i + 1}"] if i < 7 else max((joint["Tail7"] + v.co for v in mesh["Tail7"].vertices), key=lambda v: v.z)
		q = (q @ (tip - joint[f"Tail{i}"])).rotation_difference(Vector(to)) @ q  # no twist from one to the next
		way[f"Tail{i}"] = q
	turned, rest = {}, {}
	for n in order:
		p = parent[n]
		turned[n] = way.get(n, turned[p] if p else Quaternion())
		rest[n] = rest[p] + turned[p] @ (joint[n] - joint[p]) if p else joint[n]
		mesh[n].transform(turned[n].to_matrix().to_4x4())
	if version == "Relaxed" and MOUSE:  # what the raised arms hid
		for v in mesh["Chest"].vertices:  # a scrap of armor by his right shoulder
			x, z = rest["Chest"].x + v.co.x, rest["Chest"].z + v.co.z
			if x < -36 and z > 42:
				v.co.x += (-36 - x) * 0.85
		for s, side in SIDES:  # the torn ends of the sleeves, on the inside of his elbows: tucked in
			elbow = rest[s + "Forearm"] - rest[s + "UpperArm"]
			for v in mesh[s + "UpperArm"].vertices:
				off = v.co - elbow
				if v.co.dot(elbow.normalized()) > elbow.length * 0.8 and off.length > 7.2 and off.x * side < -1:
					v.co = elbow + off.normalized() * 7.2
	bpy.data.batch_remove([obs[n] for n in obs if n not in order])

	# the skeleton: a bone at every joint that turns; the rest of the face goes with the head
	carrier = {n: n for n in order} | {n: "Head" for n in ("UpperJaw", "Nose", "Teeth", "Mouth", "RightEye", "LeftEye")} | {"Tongue": "LowerJaw", "RightEarBack": "RightEar", "LeftEarBack": "LeftEar"}
	if not MOUSE:
		carrier = {n: n if n.endswith("Pupil") else obs_moves[n] for n in order}
	bones = [n for n in order if carrier[n] == n]
	above = {n: carrier[parent[n]] if parent[n] else "Root" for n in bones}
	middle = lambda n: sum((v.co for v in mesh[n].vertices), Vector()) / len(mesh[n].vertices)
	AIM = {"Hips": "Chest", "Chest": "Head"} | {s + a: s + b for s, _ in SIDES for a, b in (("UpperArm", "Forearm"), ("Forearm", "Hand"), ("Thigh", "Shin"), ("Shin", "Foot"))} | {f"Tail{i}": f"Tail{i + 1}" for i in range(1, 7) if MOUSE}
	arm = bpy.data.armatures.new("Skeleton")
	rig = bpy.data.objects.new(NAME + " " + version, arm)
	scene.collection.objects.link(rig)
	bpy.context.view_layer.objects.active = rig
	bpy.ops.object.mode_set(mode="EDIT")
	root = arm.edit_bones.new("Root")
	root.head, root.tail = (rest["Hips"].x, 0, 0), (rest["Hips"].x, -12, 0)
	for n in bones:
		b = arm.edit_bones.new(n)
		out = rest[AIM[n]] - rest[n] if n in AIM else middle(n)
		b.head, b.tail = rest[n], rest[n] + out.normalized() * max(3, out.length)
		b.parent = arm.edit_bones[above[n]]
	bpy.ops.object.mode_set(mode="OBJECT")
	arm.display_type, rig.show_in_front = "STICK", True
	for n in order:
		o, b = obs[n], arm.bones[carrier[n]]
		o.rotation_quaternion = Quaternion()
		o.parent, o.parent_type, o.parent_bone = rig, "BONE", b.name
		o.matrix_parent_inverse = (rig.matrix_world @ b.matrix_local @ Matrix.Translation((0, b.length, 0))).inverted()
		o.location = rest[n]
	bpy.context.view_layer.update()
	for n in order:
		assert (obs[n].matrix_world.translation - rest[n]).length < 1e-3, (n, "isn't on its joint")
	for b in rig.pose.bones:
		b.rotation_mode = "QUATERNION"
	base = {n: arm.bones[n].matrix_local.to_quaternion() for n in bones}

	# legs that keep their feet where the step wants them
	leg = {}
	for s, side in SIDES:
		hip, knee, ankle = (rest[s + p] for p in ("Thigh", "Shin", "Foot"))
		sole = [rest[s + "Foot"] + v.co for v in mesh[s + "Foot"].vertices]
		leg[s] = {"hip": hip, "ankle": ankle, "a": knee - hip, "b": ankle - knee, "floor": min(v.z for v in sole), "toe": min(v.y for v in sole) + 2.5, "heel": max(v.y for v in sole) - 2, "sole": [v for v in sole if v.z < 4]}
	most = [0]
	size = 1 if MOUSE else sum(leg[s]["ankle"].z - leg[s]["floor"] + leg[s]["a"].length + leg[s]["b"].length for s in leg) / 2 / MOUSE_LEG  # his step, to the mouse's
	print(version, "legs", [round(leg[s]["ankle"].z - leg[s]["floor"] + leg[s]["a"].length + leg[s]["b"].length, 1) for s in leg], "steps", round(size, 2))
	stiff = version == "Armed" and WHO == "mauler"  # both hands on one handle: his arms go with his chest

	def pose(way, shift=Vector(), rise=0, feet=None):  # way: part -> its turn in the world from rest; the others go with what they hang from. shift: the hips'. rise: the chest's. feet: side -> (back, up, tipped onto the toes)
		way = dict(way)
		hips = way.get("Hips", Quaternion())
		for s, side in SIDES:
			l = leg[s]
			back, up, tip = (feet or {}).get(s, (0, 0, 0))
			about = Vector((l["ankle"].x, l["toe"] if tip > 0 else l["heel"], l["floor"]))
			ankle = about + turn(X, tip) @ (l["ankle"] - about) + Vector((0, back * size, up * size - l["floor"]))
			ankle.z -= min((turn(X, tip) @ (v - about)).z for v in l["sole"])  # rolls on its own edge, not through the ground
			hip = rest["Hips"] + shift * size + hips @ (l["hip"] - rest["Hips"])
			v, a, b = ankle - hip, l["a"].length, l["b"].length
			most[0] = max(most[0], v.length / (a + b))
			d = min(v.length, (a + b) * 0.9999)
			along = (a * a - b * b + d * d) / (2 * d)
			fore = (-Y - v.normalized() * v.normalized().dot(-Y)).normalized()
			knee = v.normalized() * along + fore * math.sqrt(max(0, a * a - along * along))
			way[s + "Thigh"] = from_to(l["a"], -Y, knee, -Y)
			way[s + "Shin"] = from_to(l["b"], -Y, v.normalized() * d - knee, -Y)
			way[s + "Foot"] = turn(X, tip)
		seen = {"Root": Quaternion()}
		for n in bones:
			up = seen[above[n]]
			seen[n] = way.get(n, up)
			p = rig.pose.bones[n]
			q = base[n].inverted() @ up.inverted() @ seen[n] @ base[n]
			p.rotation_quaternion = q if q.dot(last.get(n, q)) >= 0 else -q  # the short way round between keys
			last[n] = p.rotation_quaternion.copy()
		rig.pose.bones["Hips"].location = base["Hips"].inverted() @ (shift * size)
		rig.pose.bones["Chest"].location = base["Chest"].inverted() @ (Z * rise)
	last = {}

	def tail(way, start, far, p, lag=0.6):  # a wave down it
		q = start
		for i in range(1, 8):
			q = q @ turn(Z, far * sin(p - i * lag))
			way[f"Tail{i}"] = q
		way["Tail"] = start @ turn(Z, far * sin(p)) @ turn(X, far * sin(2 * p))  # a rabbit's

	def arms(way, body, swing, bend=0.0, out=0.0):  # swing: side -> how far back
		if stiff:
			return
		for s, side in SIDES:
			q = body @ turn(Y, -side * out) @ turn(X, swing[s])
			way[s + "UpperArm"] = q
			way[s + "Forearm"] = q @ turn(X, -bend - max(0, -swing[s]) * 0.4) if version == "Relaxed" else q

	def step(p, stay, reach, lift, push, land):  # a foot's place at p, 0 to 1 from when it lands, on the ground until stay
		if p < stay:
			u = p / stay
			tip = land * max(0, 1 - u / 0.22) + push * ease(max(0, (u - 0.55) / 0.45))
			return -reach + 2 * reach * u, 0, tip
		u = (p - stay) / (1 - stay)
		m = 2 * reach / stay * (1 - stay)  # it leaves and lands at the ground's speed
		back = reach * (2 * u**3 - 3 * u**2 + 1) + m * (u**3 - 2 * u**2 + u) - reach * (3 * u**2 - 2 * u**3) + m * (u**3 - u**2)
		return back, lift * sin(math.pi * u) ** 1.2, push * (1 - ease(min(1, u / 0.6))) + land * ease(max(0, (u - 0.5) / 0.5))

	def walk(t):
		p = t * tau
		sway, twist = sin(p + 0.5), cos(p)  # his left foot lands at 0
		feet = {"Left": step(t % 1, 0.62, 7.6, 3.4, 0.55, -0.22), "Right": step((t + 0.5) % 1, 0.62, 7.6, 3.4, 0.55, -0.22)}
		hips = turn(Z, -0.09 * twist) @ turn(Y, 0.035 * sway)
		body = turn(Z, 0.10 * twist) @ turn(Y, -0.04 * sway) @ turn(X, 0.05 + 0.02 * cos(2 * p))
		way = {"Hips": hips, "Chest": body, "Head": turn(Z, 0.02 * twist) @ turn(Y, 0.03 * sway) @ turn(X, 0.03 * cos(2 * p + 0.8)), "Cloak": body @ turn(X, 0.04 + 0.03 * cos(2 * p - 0.9))}
		if version == "Relaxed":
			arms(way, body, {"Left": 0.42 * twist - 0.05, "Right": -0.42 * twist - 0.05}, 0.22, 0.03)
		elif version == "Unarmed":
			arms(way, body, {"Left": 0.17 * twist, "Right": -0.17 * twist})
		else:
			arms(way, body, {"Left": 0.10 * twist - 0.06, "Right": -0.04 * twist})
		tail(way, hips, 0.10, p + 1)
		ears(way, 0.05 * cos(2 * p - 0.8))
		pose(way, Vector((1.3 * sway, 0, -2.0 - 0.7 * cos(2 * p + 0.4))), 0, feet)

	def ears(way, back, extra=(0, 0)):
		for (s, side), e in zip(SIDES, extra):
			way[s + "Ear"] = way["Head"] @ turn(X, -back) @ turn(Y, side * e)

	def run(t):
		p = t * tau
		twist, sway = cos(p), sin(p + 0.4)
		far = {"swordsman": 6.6, "mauler": 5.4}.get(WHO, 7.5)  # as far as his legs reach
		feet = {"Left": step(t % 1, 0.36, far, 4.6, 0.75, -0.15), "Right": step((t + 0.5) % 1, 0.36, far, 4.6, 0.75, -0.15)}
		lean = 0.10 if version == "Armed" else 0.20
		hips = turn(Z, -0.14 * twist) @ turn(Y, 0.04 * sway) @ turn(X, 0.08)
		body = turn(Z, 0.17 * twist) @ turn(Y, -0.04 * sway) @ turn(X, lean + 0.03 * cos(2 * p))
		way = {"Hips": hips, "Chest": body, "Head": turn(Z, 0.03 * twist) @ turn(X, 0.04 + 0.05 * cos(2 * p + 0.8)), "Cloak": body @ turn(X, 0.22 - lean * 0.4 + 0.06 * cos(2 * p - 0.9))}
		if version == "Relaxed":
			arms(way, body, {"Left": 0.75 * twist + 0.1, "Right": -0.75 * twist + 0.1}, 1.15, 0.10)
		elif version == "Unarmed":
			arms(way, body, {"Left": 0.36 * twist - 0.06, "Right": -0.36 * twist}, 0, 0.10)
		else:
			arms(way, body, {"Left": 0.16 * twist - 0.10, "Right": -0.06 * twist})
		tail(way, hips @ turn(Y, -0.10), 0.13, p + 1)
		ears(way, 0.16 + 0.09 * cos(2 * p - 0.8))
		pose(way, Vector((0.8 * sway, 0, -2.5 - 1.9 * cos(2 * (p - 0.18 * tau)))), 0, feet)

	# when he looks where, in seconds: his eyes' turn to his left and down, his head's to his left, down and tilted
	LOOKS = [(0, (0, 0), (0, 0, 0)), (1.3, (0.42, 0.02), (0.30, 0.02, 0.05)), (3.3, (-0.42, -0.06), (-0.26, -0.04, -0.06)), (4.6, (-0.20, 0.18), (-0.24, 0.05, -0.03)), (5.7, (0, 0), (0, 0, 0)), (6.7, (0.16, -0.12), (0.03, -0.03, 0.07)), (7.3, (0, 0), (0, 0, 0))]

	def glance(t, k, wait, long):  # eyes dart; the head comes after, slower
		at = np.array(LOOKS[0][k], float)
		for a, b in zip(LOOKS, LOOKS[1:]):
			at += (np.array(b[k]) - np.array(a[k])) * ease(min(1, max(0, (t - b[0] - wait) / long)))
		return at

	def idle(t):
		s_, p = t * 8, t * tau
		b = sin(3 * p - 1.2)  # three breaths
		late = sin(3 * p - 1.7)
		weight = sin(p)
		eye, head = glance(s_, 1, 0, 0.12), glance(s_, 2, 0.10, 0.55)
		hips = turn(Y, 0.025 * weight) @ turn(Z, 0.02 * weight)
		body = turn(Z, 0.03 * weight + head[0] * 0.12) @ turn(Y, -0.02 * weight) @ turn(X, -0.028 * b)
		q = turn(Z, head[0]) @ turn(X, head[1] + 0.022 * late) @ turn(Y, head[2])
		way = {"Hips": hips, "Chest": body, "Head": q, "Cloak": body @ turn(X, 0.012 * late)}
		for s, side in SIDES:
			way[s + "Pupil"] = q @ turn(Z, eye[0]) @ turn(X, eye[1])
			way[s + "Brow"] = q @ turn(Y, side * 0.05 * (1 if eye[1] < 0 else 0) * min(1, abs(eye[1]) * 10))
			if stiff:
				continue
			hang = (0.045 if version == "Relaxed" else 0.03) * b
			way[s + "UpperArm"] = body @ turn(Y, -side * (0.02 + hang)) if (WHO, version, s) != ("mouse", "Armed", "Right") else body @ turn(X, 0.02 * b)  # his axe rests on his shoulder
			way[s + "Forearm"] = way[s + "UpperArm"] @ turn(X, 0.03 * late)
		tail(way, turn(Z, 0.05 * weight), 0.075, 2 * p, 0.55)
		flick = lambda at: 0.22 * max(0, 1 - abs(s_ - at) / 0.14)
		ears(way, 0.02 * late, (flick(3.5) + flick(3.85), flick(1.6) + flick(6.8)))
		pose(way, Vector((1.4 * weight, 0, -1.5 - 0.25 * abs(weight) + 0.15 * b)), 0.75 * b)

	over_all = {"mouse": ("Hips",), "berserker": (), "swordsman": ("Skirt",), "mauler": ("Skirt", "Loincloth")}[WHO]

	def poking():  # the verts of his legs that show through the front of what covers them, and how far back they'd have to go
		bpy.context.view_layer.update()
		tree = {n: BVHTree.FromPolygons([obs[n].matrix_world @ v.co for v in mesh[n].vertices], [p.vertices[:] for p in mesh[n].polygons]) for n in (*over_all, "RightShin", "LeftShin")}
		for s, _ in SIDES:
			for n, over, most_ in (*((s + n, o, 9) for o in over_all for n in ("Thigh", "Shin")), *([(s + "Thigh", s + "Shin", 2.5)] if MOUSE else [])):  # (the rabbits' trousers hang out over their socks and boots)
				m = obs[n].matrix_world
				for v in mesh[n].vertices:
					at = m @ v.co
					hit = tree[over].ray_cast(at - Y * 0.1, Y, most_)
					if hit[0] and hit[1].y < 0 and not tree[over].ray_cast(at - Y * 0.2, -Y)[0]:
						yield n, v.index, m.to_quaternion().inverted() @ Y, hit[3]
	steps = [(move, f / n) for move, n in ((walk, 24), (run, 14), (idle, 12)) for f in range(n)]
	for again in range(12):  # so they're cut back to stay under it in every step
		push = {}
		for move, t in steps:
			move(t)
			for n, i, way_, far in poking():
				if far > push.get((n, i), (0,))[0]:
					push[n, i] = far, way_
		print(version, "leg verts through what covers them:", len(push), "by", round(max([f for f, _ in push.values()], default=0), 1))
		if not push:
			break
		for (n, i), (far, way_) in push.items():
			mesh[n].vertices[i].co += way_ * (far + 0.9)

	rig.animation_data_create()
	for name, move in (("Walk", walk), ("Run", run), ("Idle", idle)):
		action = rig.animation_data.action = bpy.data.actions.new(name)
		action.use_fake_user = True
		last.clear()
		most[0], n = 0, FRAMES[name]
		deep = {}
		low, high = 99, -99
		for f in range(n + 1):
			move(f / n)
			for b in bones:
				rig.pose.bones[b].keyframe_insert("rotation_quaternion", frame=f + 1)
			for b in ("Hips", "Chest"):
				rig.pose.bones[b].keyframe_insert("location", frame=f + 1)
			bpy.context.view_layer.update()
			if f == 0:
				first = {b: rig.pose.bones[b].matrix.copy() for b in bones}
			if f % max(1, n // 24) == 0:
				floor = min((obs[s + "Foot"].matrix_world @ v.co).z for s, _ in SIDES for v in mesh[s + "Foot"].vertices)
				low, high = min(low, floor), max(high, floor)
				trees = {k: BVHTree.FromPolygons([obs[k].matrix_world @ v.co for v in mesh[k].vertices], [p.vertices[:] for p in mesh[k].polygons]) for k in ("Chest", "Hips", "Head")}
				for h in [m for m in order if "Hand" in m or "Finger" in m or "Forearm" in m]:
					for v in mesh[h].vertices:
						c = obs[h].matrix_world @ v.co
						for k, tr in trees.items():
							near, _, _, far = tr.find_nearest(c)
							if far > deep.get((h, k), (1.5, 0))[0] and all((hit := tr.ray_cast(c, d))[0] and hit[1].dot(d) > 0 for d in (X, -X, Y, -Y, Vector((0.6, 0.3, 0.74)), Vector((0.3, 0.6, -0.74)))):  # inside, seen from every side
								deep[h, k] = (round(far, 1), f)
		assert all(abs(first[b][i][j] - rig.pose.bones[b].matrix[i][j]) < 1e-3 for b in bones for i in range(4) for j in range(4)), (name, "doesn't loop")
		print(version, name, "legs reach", round(most[0], 3), "of their length; lowest sole", round(low, 2), "to", round(high, 2), "; in the body:", deep)
		assert most[0] <= 1, (name, "a foot slides: its leg is too short for the step")
		assert low > -0.6, (name, "a foot goes into the ground")
	scene.frame_start, scene.frame_end, scene.render.fps = 1, FRAMES["Idle"], 24
	scene.frame_set(1)
	print(version, len(order), "parts,", len(bones) + 1, "bones,", sum(len(p.vertices) - 2 for n in order for p in mesh[n].polygons), "triangles")
	bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, f"{NAME} {version}.blend"), compress=True)
	bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, f"{NAME} {version}.glb"), export_animations=True, export_animation_mode="ACTIONS")


def film(move):
	bpy.ops.wm.read_factory_settings(use_empty=True)
	bpy.context.preferences.filepaths.save_version = 0
	scene = bpy.context.scene
	name = {"poses": "Idle"}.get(move, move.title())
	rigs = []
	for i, v in enumerate(VERSIONS):
		with bpy.data.libraries.load(os.path.join(OUT, f"{NAME} {v}.blend")) as (src, dst):
			dst.objects, dst.actions = src.objects, [name]
		for o in dst.objects:
			scene.collection.objects.link(o)
			if o.type == "ARMATURE":
				o.hide_render = True
				o.animation_data.action = dst.actions[0]
				o.animation_data.action_slot = dst.actions[0].slots[0]
				rigs.append(o)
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

	def shot(yaw, file, wide=480, tall=170, px=1440, mid=68 if MOUSE else 77):  # the three in a row, each seen from the same side
		side = Vector((cos(yaw), sin(yaw), 0))
		for i, r in enumerate(rigs):
			r.location = side * ((i - 1) * wide / 3) + Vector((8 if i else 0, 0, 0)) * abs(cos(yaw))
		d = Vector((sin(yaw), -cos(yaw), 0.12)).normalized()
		cam.location, cam.rotation_euler, cam.data.ortho_scale = Vector((-8, 0, mid)) + d * 900, d.to_track_quat("Z", "Y").to_euler(), wide
		scene.render.resolution_x, scene.render.resolution_y = px, int(px * tall / wide)
		scene.render.filepath = file
		bpy.ops.render.render(write_still=True)
		img = bpy.data.images.load(file)
		a = np.array(img.pixels[:], dtype=np.float32).reshape(img.size[1], img.size[0], 4)
		bpy.data.images.remove(img)
		return a

	def keep(rows, file):
		a = np.concatenate(rows[::-1], 0)
		img = bpy.data.images.new("Sheet", a.shape[1], a.shape[0])
		img.pixels = a.ravel()
		img.filepath_raw, img.file_format = file, "PNG"
		img.save()
		bpy.data.images.remove(img)

	tmp = os.path.join(bpy.app.tempdir, "one.png")
	if move == "poses":
		for r in rigs:  # as they rest
			r.animation_data_clear()
			for b in r.pose.bones:
				b.matrix_basis = Matrix()
		return keep([shot(a, tmp, px=2100) for a in (0, 0.6, math.pi / 2, math.pi)], os.path.join(OUT, "versions.png"))
	frames, folder = FRAMES[name], os.path.join(bpy.app.tempdir, move)
	os.makedirs(folder, exist_ok=True)
	stills, every = [], {"idle": 24, "walk": 4, "run": 3}[move]
	for f in range(frames):
		scene.frame_set(f + 1)
		file = os.path.join(folder, f"{f:03}.png")
		if move == "idle":
			rows = [shot(0.45, file)]
		else:
			rows = [shot(0.45, tmp), shot(-math.pi / 2, tmp)]
			keep(rows, file)
		if f % every == 0:
			stills.append(np.concatenate(rows[::-1], 0))
	keep([np.concatenate(stills[i:i + 2], 1)[::2, ::2] if len(stills[i:i + 2]) == 2 else np.concatenate([stills[i]] * 2, 1)[::2, ::2] for i in range(0, len(stills), 2)], os.path.join(STILLS, move + "-stills.png"))
	reel = bpy.data.scenes.new("Film")
	reel.sequence_editor_create()
	files = sorted(os.listdir(folder))
	again = {"idle": 1, "walk": 6, "run": 9}[move]
	for i in range(len(files) * again):
		reel.sequence_editor.strips.new_image("f", os.path.join(folder, files[i % len(files)]), 1, i + 1)
	reel.frame_start, reel.frame_end = 1, len(files) * again
	reel.render.resolution_x, reel.render.resolution_y, reel.render.fps = 1440, 510 * len(rows), 24
	reel.view_settings.view_transform = "Standard"
	reel.render.image_settings.media_type = "VIDEO"
	reel.render.ffmpeg.format, reel.render.ffmpeg.codec, reel.render.ffmpeg.constant_rate_factor = "MPEG4", "H264", "HIGH"
	reel.render.filepath = os.path.join(OUT, move + ".mp4")
	bpy.context.window.scene = reel
	bpy.ops.render.render(animation=True, scene="Film")


build(WHAT) if WHAT in VERSIONS else film(WHAT)
