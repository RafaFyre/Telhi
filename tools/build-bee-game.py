# The bees' game models: runs build-bee.py as it stands and writes src/shared/Models/Bugs/Bee.rbxmx, and Bee Banner Bearer.rbxmx: the
# same bee, its left hands on the pole of the ants' big war flag (from Ant Banner Bearer.rbxmx) with a gold bee on it.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --python-exit-code 1 -P tools/build-bee-game.py
# In the game their arms are the Beetle's and the Major's, in one piece: run node tools/finish-bugs.mjs after this script
# shortcut: until build-bee.py's MESH_IDS are filled, its body and wings are plain eggs with two brown stripes, its veins left out;
# upload the six meshes, fill them in and run this again for the real shape.
import math, os, re, runpy, sys
sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import bugparts, matte
from mathutils import Matrix, Vector as V

BUGS = os.path.join(os.path.dirname(HERE), "src", "shared", "Models", "Bugs")
GOLD, DARK = (240, 190, 40), (40, 26, 16)
POLE, LEAN = V((-1.0, 2.0, -0.55)), V((-0.4, 1.6, -0.2)).normalized()  # where the lower hand holds it, and the ants' flag's slant
ANT_POLE = V((-0.42, 1.5, -0.5))  # POLE in build-ant.py


def standins(ids):  # eggs in place of the pieces not uploaded yet
	body = next(p for p in bugparts.parts if p["name"] == "Body")
	for p in list(bugparts.parts):
		if ids[p["piece"]]:
			continue
		if p["name"] in ("Mane", "Vein"):
			for it in [bugparts.root, *bugparts.root["kids"]]:
				it["kids"] = [k for k in it["kids"] if k is not p]
			continue
		if p["name"] == "Body":
			p["size"] = V((p["size"].x * 0.8, p["size"].y, p["size"].z * 0.8))  # its size counts the fur
		if p["name"] == "Wing":
			p["size"] = V((p["size"].x, p["size"].y, 0.08))
		p["piece"] = "Round"
	if not ids["Mane"]:
		for up, wide in ((0.2, 0.97), (-0.12, 1.02)):  # heights of the Body's own, and how wide the egg is there
			at = body["cf"] @ V((0, up * body["size"].y, 0))
			bugparts.ball("Stripe", at, (body["size"].x * wide, 0.3, body["size"].z * wide), DARK, piece="Round")


def walk(it):
	yield it
	for k in it["kids"]:
		yield from walk(k)


def grip(g, lengths, shoulder, hand):  # an arm whose hand goes to `hand`, its elbow out and down. FlagArm: BugAnim holds it still
	upper, lower = g["kids"]
	to_elbow, to_wrist = lengths
	elbow = shoulder + to_elbow
	palm = elbow + to_wrist * 1.15
	a, b, way = to_elbow.length, (palm - elbow).length, hand - shoulder
	assert way.length < a + b, ("the hand reaches the pole", way.length, a + b)
	along = (a * a - b * b + way.length_squared) / (2 * way.length)
	way.normalize()
	out = V((-1, -0.6, 0.3))
	out = (out - way * out.dot(way)).normalized()
	bent = shoulder + way * along + out * math.sqrt(a * a - along * along)
	for part, old, new, start, end in ((upper, shoulder, shoulder, to_elbow, bent - shoulder), (lower, elbow, bent, palm - elbow, hand - bent)):
		turn = Matrix.Translation(new) @ start.rotation_difference(end).to_matrix().to_4x4() @ Matrix.Translation(-old)
		for p in walk(part):
			p["cf"] = turn @ p["cf"]
	upper["name"], lower["name"] = "FlagArm", "FlagForearm"


def flat(name, kind, cf, size, color):  # a plain Roblox part, as build-ant.py writes them. kind: 1 a block, 0 a ball pressed to an oval
	R, at = cf.to_3x3(), cf.translation
	frame = "".join(f"<{t}>{v:.6f}</{t}>" for t, v in zip("XYZ", at)) + "".join(f"<R{i}{j}>{R[i][j]:.7f}</R{i}{j}>" for i in range(3) for j in range(3))
	return (f'<Item class="Part"><Properties><string name="Name">{name}</string><bool name="Anchored">true</bool><bool name="CanCollide">false</bool>'
		f'<bool name="CanTouch">false</bool><bool name="CastShadow">false</bool><CoordinateFrame name="CFrame">{frame}</CoordinateFrame>'
		f'<Color3uint8 name="Color3uint8">{0xFF000000 | color[0] << 16 | color[1] << 8 | color[2]}</Color3uint8><token name="Material">{matte.of(name, color)}</token>'
		'<token name="TopSurface">0</token><token name="BottomSurface">0</token><token name="shape">1</token>'
		f'<Vector3 name="size">{"".join(f"<{t}>{v:.5f}</{t}>" for t, v in zip("XYZ", size))}</Vector3></Properties>'
		+ ('' if kind else '<Item class="SpecialMesh"><Properties><string name="Name">Mesh</string><token name="MeshType">3</token></Properties></Item>') + "</Item>\n")


def flag():  # the ants' pole and cloth moved into his hands, and the emblem: a gold bee flat on the cloth, no disc behind it
	with open(os.path.join(BUGS, "Ant Banner Bearer.rbxmx"), encoding="utf8") as f:
		items = re.findall(r'<Item class="Part"><Properties><string name="Name">(?:Pole|Banner)</string>.*?</Properties>(?:<Item class="SpecialMesh">.*?</Item>\s*)?</Item>', f.read(), re.S)
	assert len(items) == 11, ("a pole, its tip and nine strips", len(items))
	by, out, widest = POLE - ANT_POLE, [], None
	for it in items:
		nums = {k: float(v) for k, v in re.findall(r"<(R\d\d|[XYZ])>([-\d.e]+)</", it.split("</CoordinateFrame>")[0])}
		at = V((nums["X"], nums["Y"], nums["Z"])) + by
		for axis, v in zip("XYZ", at):
			it = re.sub(rf"<{axis}>[^<]*</{axis}>", f"<{axis}>{v:.6f}</{axis}>", it, count=1)
		out.append(it + "\n")
		long = float(re.search(r'name="size"><X>([^<]*)', it)[1])
		if ">Banner<" in it and (widest is None or long > widest[0]):
			widest = long, Matrix.Translation(at) @ Matrix([[nums[f"R{i}{j}"] for j in range(3)] for i in range(3)]).to_4x4()
	cloth = widest[1]

	def mark(kind, x, y, size, color=GOLD, turn=0.0):
		out.append(flat("Mark", kind, cloth @ Matrix.Translation(V((x, y, 0))) @ Matrix.Rotation(turn, 4, "Z"), size, color))

	mark(0, 0, 1.15, (0.75, 0.62, 0.17))  # head
	mark(0, 0, -0.1, (1.0, 2.0, 0.17))  # body
	for y, wide in ((0.2, 0.98), (-0.25, 0.98), (-0.66, 0.8)):
		mark(1, 0, y, (wide, 0.17, 0.18), DARK)
	for s in (1, -1):
		mark(0, s * 0.78, 0.62, (1.25, 0.52, 0.15), turn=s * 0.45)
		mark(0, s * 0.68, 0.1, (0.95, 0.4, 0.15), turn=s * -0.15)
		mark(1, s * 0.24, 1.55, (0.07, 0.5, 0.15), turn=s * -0.5)  # antennae
	return "".join(out)


def save(name, counts, tall, ids, gait, gear=()):
	ids = bugparts.SHARED_IDS | ids
	bee = sys._getframe(1).f_globals  # build-bee.py's own numbers
	if not all(ids.values()):
		print("stand-ins for", [k for k, v in ids.items() if not v])
		standins(ids)
	ids = {k: v for k, v in ids.items() if v}
	bugparts.rbxmx(BUGS, "Bee", ids, gait)

	groups = {g["name"]: g for g in bugparts.root["kids"] if g["kind"] == "model"}
	left = lambda v: V((-v.x, v.y, v.z))
	shoulder, to_elbow, to_wrist = (left(bee[k]) for k in ("SHOULDER", "TO_ELBOW", "TO_WRIST"))
	low, low_elbow, low_wrist = (left(v) for v in bee["LOW_ARM"])
	grip(groups["LeftArm"], (to_elbow, to_wrist), shoulder, POLE + LEAN * 0.75)
	grip(groups["LeftLowerArm"], (low_elbow, low_wrist), low, POLE)
	path = os.path.join(BUGS, "Bee Banner Bearer.rbxmx")
	bugparts.rbxmx(BUGS, "Bee Banner Bearer", ids, gait)
	with open(path, encoding="utf8") as f:
		model = f.read()
	end = model.rindex("</Item>\n</roblox>")
	with open(path, "w", encoding="utf8") as f:
		f.write(model[:end] + flag() + model[end:])
	print("built the bees ->", BUGS)


bugparts.save = save
runpy.run_path(os.path.join(HERE, "build-bee.py"), run_name="__main__")
