# BugAnim.client.luau's posing of the bugs with a walk of their own (a Walk value in the model, Walk.gaits), for
# tools/render-frames.py: the same limbs, walk, run, flight, bare-handed strike and flapping flag, on the .rbxmx the game gets. Roblox space, +X its right, facing -Z.
# shortcut: at rest otherwise (no breath, looks, blinks or held weapons); add them when a frame needs them.
import math, os, re
import xml.etree.ElementTree as ET
from mathutils import Matrix, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TOOLS, MODELS = os.path.join(ROOT, "tools"), os.path.join(ROOT, "assets", "models")
UPPER = {"Leg": "leg", "Arm": "arm", "WeaponArm": "weapon"}
PAIR = r"\{ back = \{ (-?[\d.]+), (-?[\d.]+) \}, hit = \{ (-?[\d.]+), (-?[\d.]+) \} \}"  # a punch's numbers, in Luau
LOWER = {"Shin": "leg", "Forearm": "arm", "WeaponForearm": "weapon"}


def read(*path):
	with open(os.path.join(ROOT, *path), encoding="utf8") as f:
		return f.read()


FLIGHT = {k: float(v) for k, v in re.findall(r"(\w+) = ([\d.]+)", re.search(r"local FLIGHT = \{(.*)\}", read("src", "client", "BugAnim.client.luau"))[1])}


def mesh_files():  # MeshId -> its .obj, from the build scripts' MESH_IDS
	out = {}
	for f in sorted(os.listdir(TOOLS)):
		if f == "bugparts.py" or f.startswith("build-") and f.endswith(".py"):
			folder = "ant-major" if f == "bugparts.py" else f[6:-3]  # every big bug's meshes/ has the shared Ball and Rod
			for piece, mesh in re.findall(r'"(\w+)": "(rbxassetid://\d+)"', read("tools", f)):
				out[mesh] = os.path.join(MODELS, folder, "meshes", piece + ".obj")
	return out


def load_obj(path):  # verts in a box 1 stud each way, as the part's size scales it, and faces
	verts, faces = [], []
	with open(path) as f:
		for t in map(str.split, f):
			if t and t[0] == "v":
				verts.append(Vector([float(c) for c in t[1:4]]))
			elif t and t[0] == "f":
				faces.append([int(c.split("/")[0]) - 1 for c in t[1:]])
	lo, hi = ([g(v[i] for v in verts) for i in range(3)] for g in (min, max))
	# The 3D Importer gives an .obj half a turn about Y, which the models' CFrames undo.
	return [Vector([(v[i] - (lo[i] + hi[i]) / 2) / (hi[i] - lo[i]) * (1, -1, 1)[i] * -1 for i in range(3)]) for v in verts], faces


def gait(name):  # Walk.gaits[name]'s run: its rows and numbers; its walk's are in "walk", its punch, if any, in "punch"
	src = read("src", "shared", "Walk.luau")
	walk, run = src.split("generic = {")[1].split("-- The big bugs")[0].split("run = {")
	numbers = lambda t: {k: float(v) for k, v in re.findall(r"(\w+) = (-?[\d.]+)", t)}
	table = lambda t: [[float(x) for x in r.split(",")] for r in re.findall(r"\{ ([-\d., ]+) \}", t)]
	leg, rest = run.split("leg = {")[1].split("arm = {")
	arm, hop = rest.split("hop = {")
	g = numbers(run.split("leg = {")[0])
	w = g["walk"] = numbers(walk.split("leg = {")[0])
	w["leg"], w["arm"] = map(table, walk.split("leg = {")[1].split("arm = {"))
	g |= {"leg": table(leg), "arm": table(arm), "hop": table(hop.split("\n")[0]), "lowOut": 0, "lowArms": 0.6, "upOut": 0}
	if name != "generic":
		like = re.search(rf"Walk\.gaits\.{name} = like\(([\d.]+), ([\d.]+), [\d.]+, (\{{.*\}}), ([\d.]+)\)", src)
		w["stride"], g["stride"], g["hop"] = float(like[1]), float(like[2]), table(like[3])
		w["leg"] = [[*r[:3], r[3] * (float(like[4]) if r[3] < 0 else 1)] for r in w["leg"]]
		low = re.search(rf"gaits\.{name}\.run\.upOut = ([\d.]+), ([\d.]+), ([\d.]+)", src)
		if low:
			g["lowOut"], g["lowArms"], g["upOut"] = map(float, low.groups())
	body = re.search(rf"gaits\.{name}\.punch = {PAIR}", src)
	g["punch"] = [[float(v) for v in body.groups()[i:i + 2]] for i in (0, 2)] if body else None
	wings = re.search(rf"gaits\.{name}\.wings = \{{ ([\d.]+), ([\d.]+) \}}", src)
	g["wings"] = [float(v) for v in wings.groups()] if wings else None
	g["fist"] = [[float(v) for v in re.search(rf"local PUNCH = {PAIR}", read("src", "client", "BugAnim.client.luau")).groups()[i:i + 2]] for i in (0, 2)]
	assert len(w["leg"]) == 15 and len(w["arm"]) == 13 and len(g["leg"]) == len(g["arm"]) == len(g["hop"]) == 16, (name, "Walk.luau isn't laid out as this reads it")
	return g


def at(rows, k, phase):  # Walk.at
	n, p = len(rows), phase % 1
	i = max(j for j in range(n) if rows[j][0] <= p)
	(p0, a0), (p1, a1), (p2, a2), (p3, a3) = [(rows[j % n][0] + j // n, rows[j % n][k]) for j in range(i - 1, i + 3)]
	d = p2 - p1
	m1, m2, u = (a2 - a0) / (p2 - p0) * d, (a3 - a1) / (p3 - p1) * d, (p - p1) / d
	return math.radians(a1 + u * (m1 + u * (3 * (a2 - a1) - 2 * m1 - m2 + u * (m1 + m2 - 2 * (a2 - a1)))))


rx, ry, rz = (lambda a, axis=axis: Matrix.Rotation(a, 4, axis) for axis in "XYZ")
turn = lambda point, rot: Matrix.Translation(point) @ rot @ Matrix.Translation(-point)
forward = lambda v: math.atan2(-v.z, -v.y)


def ends(p, to):  # Gear.ends
	h = max(range(3), key=lambda i: p["size"][i])
	v = Vector((0, 0, 0))
	v[h] = p["size"][h] / 2
	return sorted((p["rest"] @ v, p["rest"] @ -v), key=lambda e: (e - to).length)


def jointed(p):  # Gear.joint
	if "joint" not in p:
		return None, None
	a = p["rest"] @ p["joint"]
	return a, a - p["rest"].to_3x3().col[1]


class Rig:
	def __init__(self, path):
		self.parts, files = [], mesh_files()

		def frame(props):
			cf = props.find("CoordinateFrame")
			v = lambda t: float(cf.find(t).text)
			return Matrix([[v(f"R{i}{j}") for j in range(3)] + [v("XYZ"[i])] for i in range(3)] + [[0, 0, 0, 1]])

		def read_items(item, group, up):
			for c in item.findall("Item"):
				kind, props = c.get("class"), c.find("Properties")
				name = props.find("string[@name='Name']").text
				if kind == "Model":
					read_items(c, name, None)
				elif kind == "StringValue" and name == "Walk":
					self.gait = gait(props.find("string[@name='Value']").text)
				elif kind == "Attachment" and name == "Joint":
					up["joint"] = frame(props).translation
				elif kind in ("Part", "MeshPart"):
					color, shape = int(props.find("Color3uint8").text), props.find("token[@name='shape']")
					p = {"name": name, "group": group, "up": up, "cf": frame(props),
						"size": Vector([float(props.find(f"Vector3[@name='size']/{t}").text) for t in "XYZ"]),
						"color": ((color >> 16) & 255, (color >> 8) & 255, color & 255),
						"kind": "mesh" if kind == "MeshPart" else "ball" if c.find("Item[@class='SpecialMesh']") is not None else
							"cylinder" if shape.text == "2" else "block"}
					if kind == "MeshPart":
						p["mesh"] = files[props.find("Content[@name='MeshId']/url").text]
					self.parts.append(p)
					read_items(c, group, p)

		read_items(ET.parse(path).getroot().find("Item"), None, None)
		one = lambda name: next(p for p in self.parts if p["name"] == name)
		self.body = one("Body")
		inv = self.body["cf"].inverted()
		for p in self.parts:
			p["rest"] = inv @ p["cf"]
		up = inv.to_3x3() @ one("Foot")["cf"].to_3x3().col[1]
		self.tilt = rx(math.atan2(-up.z, up.y))  # stands the Body's space upright
		self.level = self.tilt.inverted()
		flat = self.tilt.to_3x3()
		assert (flat @ up - Vector((0, 1, 0))).length < 1e-5, "the Body leans about its side only"

		limbs = {}
		for p in self.parts:
			top = p
			while top["up"]:
				top = top["up"]
			kind = UPPER.get(p["name"]) or LOWER.get(p["name"]) or ("leg" if p["name"] == "Foot" else None)
			if kind:
				key = kind if kind == "weapon" else p["group"] or kind + ("L" if p["rest"].translation.x < 0 else "R")
				p["limb"] = limbs.setdefault(key, {"kind": kind, "feet": [], "low": "LowerArm" in key})
				p["on"] = "upper" if p["name"] in UPPER else "lower" if p["name"] in LOWER else "end"
				if p["on"] == "end":
					p["limb"]["feet"].append(p)
				else:
					p["limb"][p["on"]] = p
			elif "limb" in top:
				p["limb"], p["on"] = top["limb"], top["on"]
			else:
				p["on"] = "head" if top["name"] == "Head" else "wing" if p["group"] in ("LeftWing", "RightWing") else "body"
		for blade in (p for p in self.parts if p["on"] == "wing" and p["name"] == "Wing"):  # BugAnim's a.flaps: hinged by the shoulders, opened out to fly
			at_, size = blade["rest"].translation, self.body["size"]
			side, rear = math.copysign(1, at_.x), math.copysign(1, at_.z)
			root, tip = ends(blade, Vector((0, size.y, rear * size.z)) * 0.3)
			out = (tip - root).rotation_difference(Vector((side, 0.35, rear * 0.35))).to_matrix().to_4x4()
			for p in self.parts:
				if p["group"] == blade["group"]:
					p["flap"] = root, side, out
		self.limbs = list(limbs.values())
		hips = []
		for c in self.limbs:
			c["pivot"] = jointed(c["upper"])[0] or ends(c["upper"], c["lower"]["rest"].translation)[1]
			elbow, tip = jointed(c["lower"])
			if not elbow:
				elbow, tip = ends(c["lower"], c["pivot"])
			c["elbow"], c["tip"] = elbow, tip
			u, l = flat @ (elbow - c["pivot"]), flat @ (tip - elbow)
			c["swung"], c["bent"] = forward(u), (forward(l) - forward(u)) * (-1 if c["kind"] == "leg" else 1)
			right = c["pivot"].x > 0 if c["kind"] == "leg" else c["upper"]["rest"].translation.x <= 0
			c["phase"] = math.pi if right else 0
			if c["kind"] == "leg":
				hips.append(self.tilt @ c["pivot"])
				soles = [(self.tilt @ f["rest"].translation, f["size"] / 2) for f in c["feet"]]
				self.ground = min(a.y - z.y for a, z in soles)
				mid = (self.tilt @ tip).z * 0.2
				for k, z in ("toe", min(a.z - z.z for a, z in soles)), ("heel", max(a.z + z.z for a, z in soles)):
					c[k] = self.level @ Vector((tip.x, self.ground, z * 0.8 + mid))
		self.hips = sum(hips, Vector((0, 0, 0))) / len(hips)
		head = one("Head")
		self.neck = self.tilt @ head["rest"].translation - Vector((0, head["size"].y * 0.45, 0))

		# A flag's strips, from the pole out, each hinged on the one before, and the emblem on the widest (BugAnim's a.flag).
		self.strips = [p for p in self.parts if p["name"] == "Banner"] if sum(p["name"] == "Banner" for p in self.parts) > 1 else []
		if self.strips:
			flap = re.search(r"local FLAP = \{ turn = ([\d.]+), rate = [\d.]+, wave = ([\d.]+) \}", read("src", "client", "BugAnim.client.luau"))
			crest, wave = map(float, flap.groups())
			edge = lambda p, way: p["rest"] @ Vector((way * p["size"].x / 2, 0, 0))
			start = edge(self.strips[0], -1)
			x, y = (edge(self.strips[-1], 1) - start).normalized(), self.strips[0]["rest"].to_3x3().col[1]
			self.hoist = Matrix.Translation(start) @ Matrix((x, y, x.cross(y))).transposed().to_4x4()
			along = 0
			for p in self.strips:
				p["half"] = p["size"].x / 2 - 0.02
				span = wave * p["half"]
				p["turn"], p["behind"] = crest * math.sin(span) / span, wave * (along + p["half"])
				along += 2 * p["half"]
			widest = max(self.strips, key=lambda p: p["size"].x)
			for p in self.parts:
				if p["name"] == "Mark":
					p["strip"], p["off"] = widest, widest["rest"].inverted() @ p["rest"]

	def pose(self, step=None, punch=(0, 0), flap=0, run=1, moving=1, fly=None):
		"""Sets each part's "now", its CFrame: `step` radians into its run (None: standing), or its walk (run=0) or between the two; moving: 0 to 1, how far it's out of standing.
		Its bare fist this far (0 to 1) drawn back and into the hit, its flag `flap` radians into its wave.
		fly: in the air, its legs hanging: radians into a wingbeat, and how far (0 to 1) it leans into its way."""
		g, w = self.gait, 0 if step is None else moving
		mix = lambda a, b: a + (b - a) * run
		swung = lambda limb, k, p: mix(at(g["walk"][limb], k, p), at(g[limb], k, p))
		reach, (back, hit) = mix(g["walk"]["reach"], 1), punch
		blow = lambda by, k: back * by[0][k] + hit * by[1][k]  # an angle that rests at 0
		step = step or 0
		sink = math.inf
		for c in self.limbs:
			if c["kind"] == "leg":
				p = (step + c["phase"]) / math.tau
				thigh, knee, foot = (swung("leg", 1, p) * reach - c["swung"]) * w, (swung("leg", 2, p) - c["bent"]) * w, swung("leg", 3, p) * w
				c["U"] = turn(c["pivot"], rx(thigh))
				c["L"] = c["U"] @ turn(c["elbow"], rx(-knee))
				c["E"] = c["L"] @ turn(c["tip"], rx(foot - thigh + knee))
				sink = min([sink] + [(self.tilt.to_3x3() @ (c["E"] @ c[k] - c[k])).y for k in ("heel", "toe")])
		sink -= max(0, math.degrees(at(g["hop"], 1, step / math.pi))) / 100 * run * w
		tip = rz(mix(g["walk"]["roll"], g["roll"]) * w * math.sin(step))
		yaw, lean = mix(g["walk"]["twist"], g["twist"]) * w * math.cos(step), mix(g["walk"]["lean"], g["lean"]) * w
		if fly:
			lean -= FLIGHT["lean"] * fly[1]
		if g["punch"]:
			yaw, lean = yaw + blow(g["punch"], 0), lean + blow(g["punch"], 1)
		legs = self.body["cf"] @ self.level @ Matrix.Translation((0, -sink, 0)) @ turn(Vector((self.hips.x, self.ground, self.hips.z)), tip)
		body = legs @ turn(self.hips, tip @ rx(lean) @ ry(yaw))
		head = body @ turn(self.neck, ry(-yaw) @ rx(-lean) @ tip.inverted() @ tip.inverted())
		at_ = {"body": body @ self.tilt, "wing": body @ self.tilt, "head": head @ self.tilt}
		legs, body = legs @ self.tilt, at_["body"]
		if g["wings"]:
			hang = next(p for p in self.parts if p["name"] == "WingRoot")["rest"].translation
			at_["wing"] = body @ turn(hang, rx(-w * (mix(*g["wings"]) + 0.03 * math.cos(2 * step))))
		for c in self.limbs:
			if c["kind"] == "leg":
				c["upper_cf"], c["lower_cf"], c["end_cf"] = legs @ c["U"], legs @ c["L"], legs @ c["E"]
				continue
			p = (step + c["phase"]) / math.tau
			far = mix(0.6, g["lowArms"]) if c["low"] else 1
			s, b = (swung("arm", 1, p) * far - c["swung"]) * w, (swung("arm", 2, p) * far - c["bent"]) * w
			if c["kind"] == "weapon":
				fade = 1 - min(1, 5 * (back + hit))
				s, b = s * fade + blow(g["fist"], 0) - (back + hit) * c["swung"], b * fade + blow(g["fist"], 1) - (back + hit) * c["bent"]
			out = math.copysign((g["lowOut"] if c["low"] else g["upOut"]) * run * w, c["pivot"].x)
			u = body @ turn(c["pivot"], self.level @ rz(out) @ self.tilt @ rx(s))
			l = u @ turn(c["elbow"], rx(b))
			if c["low"] and g["lowOut"] and run * w:  # held wide, the forearm points straight ahead
				fore = c["tip"] - c["elbow"]
				ahead = fore.rotation_difference(Vector((0, fore.y, fore.z))).to_matrix().to_4x4()
				l = Matrix.Translation(u @ c["elbow"]) @ body.to_3x3().to_4x4() @ rx(s + b) @ ahead @ Matrix.Translation(-c["elbow"])
			c["upper_cf"], c["lower_cf"], c["end_cf"] = u, l, l
		for p in self.parts:
			p["now"] = (p["limb"][p["on"] + "_cf"] if "limb" in p else at_[p["on"]]) @ p["rest"]
			if fly and "flap" in p:
				root, side, out = p["flap"]
				p["now"] = at_["body"] @ turn(root, rz(side * FLIGHT["sweep"] * math.sin(fly[0])) @ out) @ p["rest"]
			if p["name"] == "Finger" and "limb" in p and g["punch"] and p["limb"]["kind"] == "weapon":  # drawn in to the palm
				palm = next(q["rest"] for q in self.parts if q["name"] == "Hand" and q.get("limb") is p["limb"]).translation
				p["now"] = p["limb"][p["on"] + "_cf"] @ Matrix.Translation((palm - p["rest"].translation) * 0.65 * min(1, 5 * (back + hit))) @ p["rest"]
		if self.strips:
			hinge = body @ self.hoist
			for p in self.strips:
				p["now"] = hinge @ ry(p["turn"] * math.sin(flap - p["behind"])) @ Matrix.Translation((p["half"], 0, 0))
				hinge = Matrix.Translation(p["now"] @ Vector((p["half"], 0, 0)) - hinge.translation) @ hinge
			for p in self.parts:
				if "strip" in p:
					p["now"] = p["strip"]["now"] @ p["off"]
