# Rafa's three rabbits, rigged (tools/rig-mouse-warrior.py, their Armed versions), as the game takes a model: what tools/build-axe-mouse.py does for the Axe Mouse, with its eyelids, gait rows, export and films.
# Each limb is a part in its first color, with its other colors hung on it. Their arms hang at their sides; Gear.luau's holds put them back as sculpted.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --python-exit-code 1 -P tools/build-rabbits.py -- berserker|swordsman|mauler build     (or, once Walk.luau and Gear.luau have what build prints, -- <name> <folder for stills> stand|walk|run|swing|blink)
#   build -> assets/models/rabbit-<name>/game/, the upload package big-bugs-upload/rabbit-<name>/, and src/shared/Models/Bugs/Rabbit <Name>.rbxmx and Rabbit <Name> Gear.rbxmx
# shortcut: a piece with no MeshId is a plain egg in the game. Upload it, put its ID in big-bugs-upload/ids.txt (a line each: BB_rabbitmauler_Body = rbxassetid://123) and build again.
import importlib, math, os, sys
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy, bugparts, numpy as np, walkrig
from mathutils import Matrix, Vector as V

mouse = importlib.import_module("build-axe-mouse")
WHO = sys.argv[sys.argv.index("--") + 1]
MESH_IDS = {
	"berserker": {
		"Body": "", "Hem": "", "Hips": "", "Scarf": "", "Head": "", "Dark": "", "EarInner": "", "Gums": "", "Nose": "", "Teeth": "",
		"Tongue": "", "RightEye": "", "RightPupil": "", "LeftEye": "", "LeftPupil": "", "UpperLid": "", "LowerLid": "", "RightThigh": "", "RightShin": "", "RightFoot": "",
		"LeftThigh": "", "LeftShin": "", "LeftFoot": "", "RightUpperArm": "", "RightForearm": "", "RightHand": "", "RightCuff": "", "RightBand": "", "RightAxe": "", "RightHaft": "",
		"LeftUpperArm": "", "LeftForearm": "", "LeftHand": "", "LeftCuff": "", "LeftBand": "", "LeftAxe": "", "LeftHaft": "",
	},
	"swordsman": {
		"Body": "", "Belt": "", "Buckle": "", "Hips": "", "Mantle": "", "Scales": "", "Scarf": "", "Skirt": "", "Strap": "", "Head": "",
		"EarInner": "", "Nose": "", "RightEye": "", "RightPupil": "", "LeftEye": "", "LeftPupil": "", "UpperLid": "", "LowerLid": "", "Tail": "", "RightThigh": "",
		"RightShin": "", "RightFoot": "", "LeftThigh": "", "LeftShin": "", "LeftFoot": "", "RightUpperArm": "", "RightForearm": "", "RightHand": "", "RightTrim": "", "RightCuff": "",
		"Blade": "", "Hilt": "", "LeftUpperArm": "", "LeftForearm": "", "LeftHand": "", "LeftTrim": "", "Shield": "", "Rim": "",
	},
	"mauler": {
		"Body": "", "Belt": "", "Collar": "", "Hips": "", "Loincloth": "", "Patch": "", "Skirt": "", "Head": "", "Dark": "", "EarInner": "",
		"Muzzle": "", "Nose": "", "Teeth": "", "RightEye": "", "RightPupil": "", "LeftEye": "", "LeftPupil": "", "UpperLid": "", "LowerLid": "", "Cloak": "",
		"RightThigh": "", "RightShin": "", "RightFoot": "", "LeftThigh": "", "LeftShin": "", "LeftFoot": "", "RightUpperArm": "", "RightForearm": "", "RightHand": "", "RightPauldron": "",
		"Mace": "", "Haft": "", "LeftUpperArm": "", "LeftForearm": "", "LeftHand": "", "LeftFringe": "", "LeftPauldron": "",
	},
}
# what each hand holds: Gear.luau's weapon, its group in the gear model, and the rig's parts it's made of, the one that says which way it points first
HELD = {
	"berserker": {"Right": ("Rabbit Axe", "Axe", ("RightAxe", "RightHaft")), "Left": ("Rabbit Left Axe", "LeftAxe", ("LeftAxe", "LeftHaft"))},
	"swordsman": {"Right": ("Rabbit Sword", "Sword", ("Blade", "Hilt")), "Left": ("Rabbit Shield", "Shield", ("Shield", "Rim", "Boss"))},
	"mauler": {"Right": ("Rabbit Mace", "Mace", ("Mace", "Haft")), "Left": ("Rabbit Grip", None, ())},  # his left hand only rests on the mace's handle
}[WHO]
TALL = 3.3  # studs to the top of his head, less his ears, as the Mouse Guard
SIDES = mouse.SIDES
NAMED = {"Mouth": "Gums", "Brow": "Dark"}  # (a part named Mouth would get BugFace's drawn one)


def build():
	rig = mouse.link()
	rig.data.pose_position = "REST"
	bpy.context.view_layer.update()
	obs = {o.name: o for o in bpy.data.objects if o.type == "MESH"}
	world = {n: [o.matrix_world @ v.co for v in o.data.vertices] for n, o in obs.items()}
	rest = {b.name: b.head_local.copy() for b in rig.data.bones}
	K = TALL / max(v.z for v in world["Head"])
	middle = (rest["RightThigh"] + rest["LeftThigh"]) / 2
	mouse.K = K
	GAME = mouse.GAME = Matrix(((-K, 0, 0, middle.x * K), (0, 0, K, 0), (0, K, 0, -middle.y * K), (0, 0, 0, 1)))  # the sculpt faces -Y, its right -X
	joint = {n: GAME @ v for n, v in rest.items()}
	colors, spot = {}, lambda n: Matrix.Translation(joint[n])
	bare = lambda n: n.removeprefix("Right").removeprefix("Left").rstrip("0123456789")

	def tone(o):
		c = obs[o].data.materials[0].node_tree.nodes["Principled BSDF"].inputs[0].default_value
		return tuple(round(255 * (v * 12.92 if v <= 0.0031308 else 1.055 * v ** (1 / 2.4) - 0.055)) for v in c[:3])

	def piece(name, of, frame=Matrix()):  # these objects as one mesh, measured from frame
		verts, faces, back = [], [], frame.inverted() @ GAME
		for o in of:
			n = len(verts)
			verts += [back @ v for v in world[o]]
			faces += [[n + i for i in p.vertices] for p in obs[o].data.polygons]
		assert name not in bugparts.molds, name
		bugparts.keep(name, verts, faces)
		colors[name] = tone(of[0])

	def put(name, of, parent=bugparts.root, frame=Matrix(), jointed=False, tip=None):
		p = bugparts.molded(name, of, colors[of], parent, frame)
		p.pop("joint", None)
		if jointed:
			p["joint"] = -bugparts.molds[of][2]
		if tip:
			p["tip"] = frame.inverted() @ tip - bugparts.molds[of][2]
		return p

	used = set()

	def by_color(*bones, less=()):  # what moves with these, the bones' own color first
		of = [n for n in obs if obs[n]["moves with"] in bones and bare(n) not in less]
		used.update(of)
		out = {tone(bones[0]): []}
		for n in of:
			out.setdefault(tone(n), []).append(n)
		return list(out.values())

	def extras(rows, parent, side="", frame=None, place=None):  # one mesh to a color
		for of in rows:
			name = NAMED.get(bare(of[0]), bare(of[0]))
			piece(side + name, of, frame or Matrix())
			put(name, side + name, parent, place or Matrix())

	main, *rest_ = by_color("Chest", "Hips")
	piece("Body", main)
	put("Body", "Body")
	extras(rest_, bugparts.root)
	main, *rest_ = by_color("Head", "RightEar", "LeftEar", less=("Eye", "Pupil"))
	piece("Head", main)
	head = put("Head", "Head")
	extras(rest_, head)
	for s, _ in SIDES:
		for n in ("Eye", "Pupil"):
			used.add(s + n)
			piece(s + n, [s + n])
			put(n, s + n, head)
	bugparts.even.update(("RightEye", "LeftEye"))  # round, so nobody sees the half turn; BugFace rolls the pupils about their axes
	# His lids rest rolled back inside his head, as the Axe Mouse's
	size = max(bugparts.molds["RightEye"][3]) / 2 * 1.105
	for n, low, high, roll in (("UpperLid", -20, 98, 102), ("LowerLid", -66, -15, -52)):
		mouse.lid(n, size, low + roll, high + roll)
		colors[n] = colors["Head"]
		for s, _ in SIDES:
			p = put(f"{s} {'' if n == 'UpperLid' else 'Lower '}Eyelid", n, head, Matrix.Translation(bugparts.molds[s + "Eye"][2]))
			p["roll"], p["clear"] = math.radians(roll), 1
	if "Cloak" in obs:  # swings back from its WingRoot as he goes, as the Bee's wings do (gait.wings)
		piece("Cloak", *by_color("Cloak"))
		back = bugparts.group("LeftWing")
		put("Cloak", "Cloak", back)
		bugparts.ball("WingRoot", joint["Cloak"], 0.1, colors["Cloak"], back)
	if "Tail" in obs:
		piece("Tail", *by_color("Tail"))
		put("Tail", "Tail")

	for s, side in SIDES:
		for n, name, tip in (("Thigh", "Leg", None), ("Shin", "Shin", joint[s + "Foot"]), ("Foot", "Foot", None)):
			piece(s + n, *by_color(s + n), spot(s + n))
			put(name, s + n, frame=spot(s + n), jointed=n != "Foot", tip=tip)

	three = lambda v: "Vector3.new(" + ", ".join(f"{c:.3f}" for c in v) + ")"
	from_to = lambda a, b: V(a).rotation_difference(V(b)).to_matrix().to_4x4()
	gear = {"name": mouse.NAME + " Gear", "kind": "model", "kids": []}
	for s, side in SIDES:
		shoulder, elbow, wrist = (joint[s + n] for n in ("UpperArm", "Forearm", "Hand"))
		out = lambda v: V((v[0] * side, v[1], v[2]))
		up, low = bugparts.hang(shoulder, elbow), bugparts.hang(elbow, wrist)
		uppers, lowers, hands = by_color(s + "UpperArm"), by_color(s + "Forearm"), by_color(s + "Hand", *(n for n in rest if n.startswith((s + "Finger", s + "Thumb"))))
		piece(s + "UpperArm", uppers[0], up)
		piece(s + "Forearm", lowers[0], low)
		assert len(hands) == 1, "a hand is one color"
		piece(s + "Hand", hands[0], low)
		palm = low @ bugparts.molds[s + "Hand"][2]
		# hanging at his side; Gear.equip turns each half back by the shortest way, which is how it got here
		hung = from_to(elbow - shoulder, out((0.5, -1, 0.08)))
		bent = shoulder + hung.to_3x3() @ (elbow - shoulder)
		fall = from_to(palm - elbow, out((0.1, -1, -0.22)))
		up_, low_ = Matrix.Translation(shoulder) @ hung @ up.to_3x3().to_4x4(), Matrix.Translation(bent) @ fall @ low.to_3x3().to_4x4()
		held = {"Right": ("WeaponArm", "WeaponForearm"), "Left": ("Arm", "Forearm")}[s]
		extras(uppers[1:], put(held[0], s + "UpperArm", frame=up_, jointed=True), s, up, up_)
		fore = put(held[1], s + "Forearm", frame=low_, jointed=True)
		put("Hand", s + "Hand", fore, low_)
		extras(lowers[1:], fore, s, low, low_)

		weapon, name, of = HELD[s]
		aim, top = V((0, 0, -1)), V((0, 1, 0))
		if of:
			pts = {o: np.array([GAME @ v for v in world[o]]) for o in of}
			whole = np.concatenate(list(pts.values()))
			axes = [V(a) for a in np.linalg.eigh(np.cov(whole.T))[1].T]  # its thinnest way first
			if name == "Shield":  # ahead: out of its face
				aim = axes[0] * math.copysign(1, axes[0].dot(V(whole.mean(0)) - joint["Chest"]))
			else:  # ahead: up its handle to the head; top: away from an axe's edge
				line = [V(a) for a in np.linalg.eigh(np.cov((pts[of[1]] if name != "Sword" else whole).T))[1].T]
				far = V(pts[of[0]].mean(0)) - palm
				aim = line[2] * math.copysign(1, line[2].dot(far))
				top = -(far - aim * far.dot(aim)).normalized() if "Axe" in name else line[1]
			x = top.cross(-aim).normalized()
			frame = Matrix.Translation(palm) @ Matrix((x, (-aim).cross(x), -aim)).transposed().to_4x4()
			g = {"name": name, "kind": "model", "kids": []}
			gear["kids"].append(g)
			for o in of:
				used.add(o)
				if o == "Boss":
					continue
				piece(o, [o] + (["Boss"] if o == "Rim" else []), frame)
				put("Weapon", o, g)
		size = max(1, ((elbow - shoulder).length + (palm - elbow).length) / 1.3)  # how much bigger Gear.luau makes a weapon for these arms
		print("HOLD", weapon, f"upper = {three(out((elbow - shoulder).normalized()))}, fore = {three(out((palm - elbow).normalized()))}, aim = {three(out(aim))}, top = {three(top)}; scale = {1 / size:.4f}")
	assert used == set(obs), (set(obs) ^ used, "left out")
	mouse.rows(rig)
	mouse.export(gear)


mouse.MESH_IDS = MESH_IDS[WHO]
mouse.NAME, mouse.GAIT, mouse.HOLDING = "Rabbit " + WHO.title(), "rabbit" + WHO.title(), {s.lower(): h[0] for s, h in HELD.items()}
mouse.SOURCE = os.path.join(walkrig.MODELS, "rabbit-" + WHO, "rigged", mouse.NAME + " Armed.blend")
mouse.OUT = os.path.join(walkrig.MODELS, "rabbit-" + WHO, "game")
mouse.UPLOAD = os.path.join(walkrig.MODELS, "big-bugs-upload", "rabbit-" + WHO)
build() if sys.argv[-1] == "build" else mouse.film(sys.argv[-1], sys.argv[-2])
