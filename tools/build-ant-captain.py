# The Army Ant Captain: the Ant of build-ant.py in armor set 3 (build-ant-armor.py), riding the War Snail of build-war-snail.py, with the old captain's hammer and the Ant Banner Bearer's war flag on the snail.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --factory-startup --python-exit-code 1 -P tools/build-ant-captain.py
#   reads assets/models/ant-captain/Old Ant Captain.rbxmx (made by export-ant-captain.js), src/shared/Models/Bugs/Ant Banner Bearer.rbxmx (build-ant.py -- bearer: run this again after it) and assets/models/ant-armor/Ant Armor.blend
#   ->  src/shared/Models/Bugs/Ant Captain.rbxmx, Creep Flag.rbxmx (one of the old captain's flags, for the heroes' back banners), src/shared/Poses/AntCaptain.luau (every part's place in each swing pose, in the Body's space: PoseSwing),
#       assets/models/big-bugs-upload/ant-armor-3/ (what to upload, and places.json: where each mesh's middle is on the standing ant, and its size),
#       assets/models/ant-captain/sheet.png and poses.png, with all the armor on
# His snail is the game's War Snail.rbxmx: while that is still the old one (the new one's meshes aren't all uploaded), he keeps his old snail there; the
# pictures show the new one, from assets/models/war-snail/War Snail.blend. Run this again once build-war-snail.py has written the game's.
# In the game his eyes are the bee's and his arms the Beetle's and the Major's: run node tools/finish-bugs.mjs after this script
# shortcut: a piece with no MeshId below is left off him in the game (an egg would cover his eyes); upload it, fill in its ID and run this again.
import json, math, os
import xml.etree.ElementTree as ET
import bmesh, bpy, numpy
from mathutils import Matrix, Vector as V
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import matte
from obj_names import named

COLORS = "rbxassetid://89878454489085"  # BB_antarmor3_Colors.png's image ID
MESH_IDS = {
	"Body": "rbxassetid://100148650274178", "Head": "rbxassetid://120279671327836", "RightArm": "rbxassetid://90829682181883", "LeftArm": "rbxassetid://74067520164233", "RightForearm": "rbxassetid://82880046260398", "LeftForearm": "rbxassetid://131043619743661", "RightLowerArm": "rbxassetid://127800882752381", "LeftLowerArm": "rbxassetid://102658495384566",
	"RightLeg": "rbxassetid://72472876754174", "LeftLeg": "rbxassetid://110601207292927", "RightShin": "rbxassetid://117836068503496", "LeftShin": "rbxassetid://113100269932523", "RightFoot": "rbxassetid://109302775435356", "LeftFoot": "rbxassetid://110529032879203",
}
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MODELS = os.path.join(ROOT, "assets", "models")
BUGS = os.path.join(ROOT, "src", "shared", "Models", "Bugs")
OUT, UPLOAD = os.path.join(MODELS, "ant-captain"), os.path.join(MODELS, "big-bugs-upload", "ant-armor-3")
os.makedirs(UPLOAD, exist_ok=True)
TO_BLENDER = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
CELL = 32  # the picture: 4 x 4 cells, one color each
srgb = lambda c: 12.92 * c if c <= 0.0031308 else 1.055 * c ** (1 / 2.4) - 0.055
linear = lambda c: c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4

# --- the armor: one mesh for each part of him it rides on, all sharing one picture of their colors
bpy.ops.wm.open_mainfile(filepath=os.path.join(MODELS, "ant-armor", "Ant Armor.blend"))
deps = bpy.context.evaluated_depsgraph_get()
groups, colors = {}, []
for ob in sorted(bpy.data.objects, key=lambda o: o.name):
	if ob.name.startswith("3 "):
		groups.setdefault(ob.name.split(".")[0][2:].replace(" ", ""), []).append(ob)
		if tuple(ob.color) not in colors:
			colors.append(tuple(ob.color))
assert set(groups) == set(MESH_IDS), set(groups) ^ set(MESH_IDS)
assert len(colors) <= 16
armor = {}  # name -> its mesh about its middle, its middle on the standing ant, its size
for name, obs in groups.items():
	bm = bmesh.new()
	uv = bm.loops.layers.uv.new("UVMap")
	for ob in obs:
		n = len(bm.faces)
		me = bpy.data.meshes.new_from_object(ob.evaluated_get(deps))
		while me.uv_layers:
			me.uv_layers.remove(me.uv_layers[0])
		bm.from_mesh(me)
		bm.faces.ensure_lookup_table()
		cell = colors.index(tuple(ob.color))
		for f in bm.faces[n:]:
			for l in f.loops:  # inside the color's cell, clear of its edges
				p = l.vert.co
				l[uv].uv = (cell % 4 + 0.5 + 0.05 * (p.x + p.z)) / 4, (cell // 4 + 0.5 + 0.05 * (p.y + p.x)) / 4
	low, high = (V([pick(v.co[i] for v in bm.verts) for i in range(3)]) for pick in (min, max))
	bm.transform(Matrix.Translation(-(low + high) / 2))
	me = bpy.data.meshes.new(name)
	bm.to_mesh(me)
	bm.free()
	armor[name] = me, (low + high) / 2, high - low
picture = bpy.data.images.new("colors", 4 * CELL, 4 * CELL)
px = numpy.zeros((4 * CELL, 4 * CELL, 4), numpy.float32)
px[..., 3] = 1
for i, c in enumerate(colors):
	px[i // 4 * CELL:(i // 4 + 1) * CELL, i % 4 * CELL:(i % 4 + 1) * CELL, :3] = [srgb(v) for v in c[:3]]
picture.pixels = px.ravel()
picture.filepath_raw, picture.file_format = os.path.join(UPLOAD, "BB_antarmor3_Colors.png"), "PNG"
picture.save()
for name, (me, _, _) in armor.items():
	ob = bpy.data.objects.new("export", me)
	bpy.context.scene.collection.objects.link(ob)
	ob.matrix_world = TO_BLENDER @ Matrix.Rotation(math.pi, 4, "Y")  # saved turned: the 3D Importer gives an .obj half a turn about Y
	bpy.ops.object.select_all(action="DESELECT")
	ob.select_set(True)
	bpy.ops.wm.obj_export(filepath=(file := os.path.join(UPLOAD, f"BB_antarmor3_{name}.obj")), export_selected_objects=True, export_materials=False, export_triangulated_mesh=True)
	named(file)
	bpy.data.objects.remove(ob)
with open(os.path.join(UPLOAD, "places.json"), "w") as f:
	json.dump({n: {"middle": [round(v, 5) for v in mid], "size": [round(v, 5) for v in size]} for n, (_, mid, size) in armor.items()}, f, indent=1)

with bpy.data.libraries.load(os.path.join(MODELS, "war-snail", "War Snail.blend")) as (source, wanted):
	wanted.objects = [n for n in source.objects if n != "Cam"]
SNAIL = wanted.objects
for ob in SNAIL:
	bpy.context.scene.collection.objects.link(ob)
bpy.context.view_layer.update()

# --- the ant, and how he sits
with open(os.path.join(ROOT, "tools", "build-ant.py"), encoding="utf8") as f:
	source = f.read()
assert "\nWALK = " in source


def frame(item):  # an Item's CFrame
	n = [float(e.text) for e in item.find("Properties/CoordinateFrame[@name='CFrame']")]
	return Matrix([[*n[3 + 3 * r:6 + 3 * r], n[r]] for r in range(3)] + [[0, 0, 0, 1]])


def place(item, cf):
	n = [*cf.translation, *(cf[r][c] for r in range(3) for c in range(3))]
	for e, v in zip(item.find("Properties/CoordinateFrame[@name='CFrame']"), n):
		e.text = f"{v:.7f}"


name_of = lambda item: item.find("Properties/string[@name='Name']").text
solid = lambda item: [i for i in item.iter("Item") if i.get("class") in ("Part", "MeshPart")]
kid = lambda item, name: [i for i in item.findall("Item") if name_of(i) == name]


def swing(at, way, to):  # the shortest turn about `at` that takes one direction to another
	return Matrix.Translation(at) @ way.rotation_difference(to).to_matrix().to_4x4() @ Matrix.Translation(-at)


SEAT = V((0, 2.42, -0.95))  # the standing ant's origin, once he sits on the new snail's saddle, his back to its packs
OLD_SEAT = V((13.039, 2.42, 10.762))  # and on the old captain's snail
THIGH, SHIN = (0.75, -0.52, -0.45), (0.22, -0.95, 0.05)  # right-hand directions, as Gear.holds
ARMS = {"WeaponArm": ((0.5, -0.8, 0.1), (0.5, -0.7, -0.2)), "LeftUpperArm": ((0.5, -0.8, -0.2), (-0.05, -0.75, -0.6)), "Lower": ((0.4, -0.85, -0.15), (0.1, -0.6, -0.75))}
HAMMER_PALM = 3.3  # studs behind the hammer's head his palm is, near the end of its grip (Heroes.luau: the captain's drawn.out)
# The war flag stands in a bracket on the snail's left side, out of the player's aim, in place of the little flag: where (and on the old snail's saddle), the way
# its pole goes from there (straighter than the little one's, or its cloth would hang askew), and how far up the pole its cloth starts, clear of his hammer
FLAG_SPOT, OLD_SPOT, FLAG_WAY, CLEAR = V((-1.12, 2.9, 0.72)), V((-0.96, 2.9, -0.5)), (-0.12, 1, 0.16), 3.6
IRON = (52, 54, 60)
STEEL, LEATHER = (150, 150, 154), (150, 96, 40)
PLATE, PLATE_EDGE = (104, 108, 116), (72, 75, 82)
TARGE, FACING = 0.8, (-1, 0.1, -0.45)  # his shield: studs from its middle to each of its eight sides, and the way it faces as he sits
HANG = V((0.75, 3.39, -0.5))  # where his right stirrup's strap leaves the saddle's side


def dull(tree):  # the old captain's parts shine
	for p in tree.iter("Item"):
		m = p.find("Properties/token[@name='Material']")
		if m is not None:
			m.text = str(matte.of(name_of(p), ()))


def snail(old, preview):
	with open(os.path.join(BUGS, "War Snail.rbxmx"), encoding="utf8") as f:
		game = f.read()
	if preview:
		out = ET.fromstring('<Item class="Model"><Properties><string name="Name">Snail</string></Properties><Item class="Model"><Properties><string name="Name">Shell</string></Properties></Item></Item>')
		for ob in SNAIL:
			m = TO_BLENDER.inverted() @ ob.matrix_world
			name, scale = ob.name.split(".")[0], m.to_scale()
			size = [max(abs(v.co[i]) for v in ob.data.vertices) * 2 * scale[i] for i in range(3)]
			it = ET.fromstring(f'<Item class="MeshPart"><Properties><string name="Name">{name}</string><CoordinateFrame name="CFrame">{"<X>0</X>" * 12}</CoordinateFrame>'
				f'<Content name="MeshId"><url>snail:{ob.name}</url></Content><Color3uint8 name="Color3uint8">0</Color3uint8><Vector3 name="size">{"".join(f"<X>{v}</X>" for v in size)}</Vector3></Properties></Item>')
			place(it, Matrix.LocRotScale(m.translation, m.to_quaternion(), None))
			(kid(out, "Shell")[0] if name in ("Body", "Strap", "Saddle", "Pole", "Banner") else out).append(it)
	elif ">Slime<" in game:
		out = ET.fromstring(game).find("Item")
		kid(out, "Shell")[0].append(kid(out, "Body")[0])
		out.remove(kid(out, "Body")[0])
	else:
		print("the game's War Snail is still the old one: so is his")
		out = kid(old, "Snail")[0]
		for p in solid(out):
			place(p, Matrix.Translation(SEAT - OLD_SEAT) @ frame(p))
		return out
	out.find("Properties/string[@name='Name']").text = "Snail"
	kid(kid(out, "Shell")[0], "Body")[0].find("Properties/string[@name='Name']").text = "Part"  # the captain's Body is the ant's
	return out


def build(ids, image, preview=False):  # the whole model, with the armor that has an ID in ids; and his shoulder
	ant = {"__file__": os.path.join(ROOT, "tools", "build-ant.py"), "__name__": "ant"}
	exec(source.split("\nWALK = ")[0], ant)
	item = lambda p: ET.fromstring(ant["xml"](p))
	group = lambda name: {"name": name, "kind": "model", "kids": []}
	named = lambda name, kids=ant["root"]["kids"]: [k for k in kids if k["name"] == name]
	seat = Matrix.Translation(SEAT)

	def shift(p, by):
		if "cf" in p:
			p["cf"] = by @ p["cf"]
		for k in p["kids"]:
			shift(k, by)

	def wear(piece, on, among, name="Armor"):  # among: whose children it joins
		if ids[piece]:
			_, mid, size = armor[piece]
			among.append({"name": name, "kind": "worn", "cf": on["cf"] @ rest[id(on)].inverted() @ Matrix.Translation(mid), "size": size, "id": ids[piece], "kids": []})

	def bend(upper, lower, ways, side, rider=()):  # poses a limb of two sticks; returns its end's place
		up, low = (V((x * side, y, z)).normalized() for x, y, z in ways)
		x = upper["cf"].to_3x3().col[0]
		top, joint = (upper["cf"].translation + x * upper["size"].x * k for k in (-0.5, 0.5))
		by = swing(top, x, up)
		shift(upper, by)
		fold = swing(joint, lower["cf"].to_3x3().col[0], low)
		by = Matrix.Translation(by @ joint - joint) @ fold
		for p in (lower, *rider):
			shift(p, by)
		return top, lower["cf"].translation + low * lower["size"].x / 2

	def targe(on):  # a thick octagonal steel shield, strapped to the outside of the forearm `on`: its parts are the forearm's (BugAnim's guard faces it by the first one's Z)
		x = on["cf"].to_3x3().col[0]
		back = -(V(FACING) - x * V(FACING).dot(x)).normalized()
		flat = Matrix((x, back.cross(x), back)).transposed()
		side = 2 * TARGE * math.tan(math.pi / 8)
		def put(size, out, color, turn=0, across=0):  # turn: about its middle; across: from there toward the side it's turned to
			rot = flat @ Matrix.Rotation(turn, 3, "Z")
			ant["part"]("Targe", "block", on["cf"].translation - back * out + rot.col[0] * across, size, color, rot, on)
		for i in range(4):  # an octagon is four bars crossed, each a hair thinner so their faces don't flicker
			put((2 * TARGE, side, 0.16 - 0.008 * i), 0.24, PLATE, i * math.pi / 4)
		for i in range(8):
			put((0.17, side + 0.07, 0.27), 0.25, IRON, i * math.pi / 4, TARGE - 0.05)
		for i in range(4):  # the boss: the same again, smaller
			put((0.72, 0.72 * math.tan(math.pi / 8), 0.18 - 0.008 * i), 0.39, PLATE_EDGE, i * math.pi / 4)
		put((0.3, 0.3, 0.1), 0.5, IRON, math.pi / 4)
		for i in (-1, 1):  # the straps round his arm
			put((0.12, 0.36, 0.3), 0.06, LEATHER, 0, i * 0.17)

	rest = {id(p): p["cf"].copy() for p in ant["parts"]}
	for p in ant["root"]["kids"]:
		shift(p, seat)
	model, him = group("Ant Captain"), group("Ant")
	body, head = named("Body")[0], named("Head")[0]
	him["kids"] += named("Abdomen") + [head]
	wear("Body", body, body["kids"])
	wear("Head", head, head["kids"])
	for side, s in (("Right", 1), ("Left", -1)):
		mine = lambda n: [p for p in named(n) if (p["cf"].translation.x - SEAT.x) * s > 0]
		leg, (thigh,), (shin,) = group(side + "Leg"), mine("Leg"), mine("Shin")
		feet = mine("Foot")
		bend(thigh, shin, (THIGH, SHIN), s, feet)
		wear(side + "Leg", thigh, thigh["kids"])
		wear(side + "Shin", shin, shin["kids"])
		leg["kids"] += [thigh, shin]
		# His stirrup, laid out round the boot as he stands: it is the shin's, so it goes wherever the foot does.
		on = feet[0]["cf"] @ rest[id(feet[0])].inverted()
		_, sole, _ = armor[side + "Foot"]
		put = lambda x, y: on @ V((sole.x + s * x, y, -0.2))
		ant["part"]("Stirrup", "block", put(0, -0.03), (0.6, 0.06, 0.28), STEEL, on.to_3x3(), shin)
		bow = [put(*at) for at in ((-0.27, -0.03), (-0.27, 0.27), (-0.14, 0.42), (0.14, 0.42), (0.27, 0.27), (0.27, -0.03))]
		for a, b in zip(bow, bow[1:]):
			ant["stick"]("Stirrup", a, b, 0.08, shin, STEEL)
		a, b = put(0.32, 0.3), V((HANG.x * s, HANG.y, HANG.z))
		x = (b - a).normalized()
		z = x.cross(V((0, 1, 0))).normalized()
		ant["part"]("Stirrup", "block", (a + b) / 2, ((b - a).length + 0.08, 0.17, 0.05), LEATHER, Matrix((x, z.cross(x), z)).transposed(), shin)
		boot = []
		wear(side + "Foot", feet[0], boot, "Foot")
		leg["kids"] += boot or feet  # his feet are in the boots
		him["kids"].append(leg)
		if s > 0:
			upper = group("RightUpperArm")
			upper["kids"] = named("WeaponArm") + named("WeaponForearm")
			shoulder, palm = bend(*upper["kids"], ARMS["WeaponArm"], s)
		else:
			upper = named("LeftUpperArm")[0]
			bend(*upper["kids"], ARMS["LeftUpperArm"], s)
			targe(upper["kids"][1])
		lower = named(side + "LowerArm")[0]
		bend(*lower["kids"], ARMS["Lower"], s)
		for piece, (a, b) in ((side + "Arm", upper["kids"]), (side + "LowerArm", lower["kids"])):
			wear(piece, a, a["kids"])
			if piece == side + "Arm":
				wear(side + "Forearm", b, b["kids"])
		him["kids"] += [upper, lower]

	def worn(p):  # the armor, as export-guns.py writes a gun
		cf = "".join(f"<{t}>{v:.6f}</{t}>" for t, v in zip("XYZ", p["cf"].translation)) + "".join(f"<R{i}{j}>{p['cf'][i][j]:.7f}</R{i}{j}>" for i in range(3) for j in range(3))
		size = "".join(f"<{t}>{v:.5f}</{t}>" for t, v in zip("XYZ", p["size"]))
		return (f'<Item class="MeshPart"><Properties><string name="Name">{p["name"]}</string><bool name="Anchored">true</bool><bool name="CanCollide">false</bool><bool name="CanTouch">false</bool><bool name="CastShadow">false</bool>'
			f'<CoordinateFrame name="CFrame">{cf}</CoordinateFrame><Color3uint8 name="Color3uint8">4294967295</Color3uint8><token name="Material">{matte.of(p["name"], ())}</token><Content name="MeshId"><url>{p["id"]}</url></Content>'
			f'<Content name="TextureID"><url>{image}</url></Content><Vector3 name="InitialSize">{size}</Vector3><Vector3 name="size">{size}</Vector3></Properties>{matte.paint(image)}</Item>\n')

	bare = ant["xml"]
	ant["xml"] = lambda p: worn(p) if p["kind"] == "worn" else bare(p)
	tree = item(model)
	old = ET.parse(os.path.join(OUT, "Old Ant Captain.rbxmx")).getroot().find("Item")
	mount = snail(old, preview)
	tree.append(mount)
	rider, was = item(him), kid(old, "Ant")[0]
	weapon = kid(was, "Weapon")[0]
	dull(weapon)
	grip = frame(kid(weapon, "HammerHead")[0]) @ V((0, 0, HAMMER_PALM))
	for p in solid(weapon):
		place(p, Matrix.Translation(palm - grip) @ frame(p))
	rider.append(weapon)
	shell = kid(mount, "Shell")[0]
	little = kid(shell, "Pole") + kid(shell, "Banner")
	for p in little:
		shell.remove(p)
	spot, out, ahead = FLAG_SPOT if little else OLD_SPOT, V((-1, 0, 0)), V(FLAG_WAY).normalized()
	foot, x = spot + out * 0.2, V((0, 1, 0)).cross(out).normalized()
	flag = [p for p in ET.parse(os.path.join(BUGS, "Ant Banner Bearer.rbxmx")).getroot().find("Item") if p.tag == "Item" and name_of(p) in ("Pole", "Banner", "Mark")]
	pole, first = flag[0], next(p for p in flag if name_of(p) == "Banner")
	way = frame(pole).to_3x3().col[0]
	long = pole.find("Properties/Vector3[@name='size']/X")
	cloth = (frame(first).translation - frame(pole).translation).dot(way) - float(first.find("Properties/Vector3[@name='size']/Y").text) / 2  # up the pole from its middle
	end = frame(pole).translation + way * float(long.text) / 2
	hold = frame(pole).translation + way * (cloth - CLEAR)  # where the bracket has it: the bearer's hands are further down
	long.text = f"{(end - hold).length:.5f}"
	place(pole, Matrix.Translation((end + hold) / 2 - frame(pole).translation) @ frame(pole))
	about = Matrix.Rotation(math.pi, 4, "Y")  # the bearer's cloth hangs to the right: turned round, it hangs to the left, clear of him
	by = Matrix.Translation(foot) @ swing(V(), about.to_3x3() @ way, ahead) @ about @ Matrix.Translation(-hold)
	for p in flag:
		place(p, by @ frame(p))
	flat = Matrix((x, out.cross(x), out)).transposed()
	bracket = group("FlagMount")
	for y in (0.17, -0.17):  # the plate's two straps, round its curve
		ant["part"]("FlagMount", "block", spot + out * 0.02 + flat.col[1] * y, (0.5, 0.1, 0.07), IRON, flat, bracket)
	ant["part"]("FlagMount", "block", spot + out * 0.03, (0.26, 0.46, 0.06), IRON, flat, bracket)
	ant["part"]("FlagMount", "block", spot + out * 0.11, (0.16, 0.24, 0.18), IRON, flat, bracket)
	ant["stick"]("FlagMount", foot - ahead * 0.22, foot + ahead * 0.3, 0.25, bracket, IRON)  # the socket
	for k in bracket["kids"]:
		shell.append(item(k))
	for p in flag:
		if name_of(p) == "Pole":
			shell.append(p)
	tree.append(rider)
	trunk = item(body)
	# Its Size stays the old Body's (the hitbox, the hero's footprint and the banners' size come from it): only its mesh is his shape.
	size = kid(kid(old, "Ant")[0], "Body") or kid(old, "Body")
	size = [float(e.text) for e in size[0].find("Properties/Vector3[@name='size']")]
	k = 0.96 if ids["Body"] else 1  # so it doesn't poke through his chestplate as it swells with his breath
	for e, v in zip(trunk.find("Properties/Vector3[@name='size']"), size):
		e.text = str(v)
	scale = ET.SubElement(kid(trunk, "Mesh")[0].find("Properties"), "Vector3", name="Scale")
	for t, a, b in zip("XYZ", body["size"], size):
		ET.SubElement(scale, t).text = f"{a * k / b:.5f}"
	tree.append(trunk)
	tree.extend(p for p in flag if name_of(p) != "Pole")  # beside his Body, not in the snail: there BugAnim finds the cloth and flaps it
	hammer = frame(kid(weapon, "HammerGrip")[0]).translation, frame(kid(weapon, "HammerHead")[0]).translation
	return tree, shoulder, hammer


# --- the swing poses, as export-ant-captain.js made the old one's: the weapon arm turns about the shoulder (yaw about up, then raise about
# the side: + lifts the hammer), all of him above the legs twists about the Body's middle (+ to his left) and leans (+ back); the Smash lands a little to his right, clear of the snail's eye
POSES = {
	"windup": (-1.3, 0.4, -0.35, 0), "mid": (0, 0.2, 0.05, 0), "finish": (1.1, 0.2, 0.45, 0),
	"slamwindup": (0, 2.3, 0, 0.15), "slammid": (-0.38, -0.1, 0, -0.3), "slamfinish": (-0.38, -0.15, 0, -0.33),
}


def turned(at, axis, angle):
	return Matrix.Translation(at) @ Matrix.Rotation(angle, 4, axis) @ Matrix.Translation(-at)


def posed(tree, shoulder):  # [(part, its place at rest, {pose: its place})] of him, not his snail or its flag
	him, trunk, snail = kid(tree, "Ant")[0], kid(tree, "Body")[0], solid(kid(tree, "Snail")[0])
	legs = {p for n in ("RightLeg", "LeftLeg") for p in solid(kid(him, n)[0])}
	arm = {p for i in (kid(him, "RightUpperArm")[0], kid(him, "Weapon")[0]) for p in solid(i)}
	mid, out = frame(trunk).translation, []
	for p in solid(tree):
		if p in snail or name_of(p) in ("Banner", "Mark"):  # they sway with the snail
			continue
		cf, at = frame(p), {}
		for key, (yaw, up, twist, lean) in POSES.items():
			c = turned(shoulder, "Y", yaw) @ turned(shoulder, "X", up) @ cf if p in arm else cf
			at[key] = cf if p in legs else turned(mid, "Y", twist) @ turned(mid, "X", lean) @ c
		out.append((p, cf, at))
	return out


tree, shoulder, hammer = build(MESH_IDS if COLORS else dict.fromkeys(MESH_IDS, ""), COLORS)  # (without its picture the armor would be white)
mount = solid(kid(tree, "Snail")[0])
names = [name_of(p) for p in solid(tree) if p not in mount]
for n, count in {"Body": 1, "Head": 1, "Weapon": 1, "HammerHead": 1, "Banner": 9, "WeaponArm": 1, "WeaponForearm": 1, "Arm": 3, "Forearm": 3, "Leg": 2, "Shin": 2, "Stirrup": 14, "Targe": 19}.items():
	assert names.count(n) == count, (n, names.count(n))
assert abs(min(frame(p).translation.y - 0.5 for p in mount)) < 0.5, "the snail stands on the ground"
ref = 0
for i in tree.iter("Item"):
	i.set("referent", f"RBX{ref}")
	ref += 1
with open(os.path.join(BUGS, "Ant Captain.rbxmx"), "w", encoding="utf8") as f:
	f.write('<roblox version="4">\n' + ET.tostring(tree, encoding="unicode") + "\n</roblox>\n")
was = ET.parse(os.path.join(OUT, "Old Ant Captain.rbxmx")).getroot().find("Item")
spare = ET.fromstring('<Item class="Model" referent="RBX0"><Properties><string name="Name">Creep Flag</string></Properties></Item>')
spare.append(kid(kid(was, "Ant")[0], "CreepFlag")[0])
dull(spare)
with open(os.path.join(BUGS, "Creep Flag.rbxmx"), "w", encoding="utf8") as f:
	f.write('<roblox version="4">\n' + ET.tostring(spare, encoding="unicode") + "\n</roblox>\n")
home = frame(kid(tree, "Body")[0]).inverted()
lua = lambda cf: "CFrame.new(" + ", ".join(f"{v:.6g}" for v in (*cf.translation, *(cf[r][c] for r in range(3) for c in range(3)))) + ")"
rows = [f'\t{{ name = "{name_of(p)}", idle = {lua(home @ cf)}, ' + ", ".join(f"{k} = {lua(home @ c)}" for k, c in at.items()) + " }," for p, cf, at in posed(tree, shoulder)]
with open(os.path.join(ROOT, "src", "shared", "Poses", "AntCaptain.luau"), "w", encoding="utf8") as f:
	f.write("-- Generated by tools/build-ant-captain.py: re-run it, don't edit. Each part of the Ant Captain's Ant group with its\n"
		"-- place in each pose, in the Body's space at scale 1: the side swing (windup, mid, finish) and the Smash (slam*).\nreturn {\n" + "\n".join(rows) + "\n}\n")
print("HAMMER, for Gear.luau: grip = CFrame.lookAt(" + ", ".join("v(" + ", ".join(f"{c:.3f}" for c in p) + ")" for p in hammer) + ")")
print("built the captain:", len(names) + len(mount), "parts,", len(rows), "posed;", "armor on" if COLORS else "armor waits for its picture's ID")

# --- the views, with all the armor on
tree, shoulder, _ = build({n: "armor:" + n for n in MESH_IDS}, "", True)
scene = bpy.context.scene
shapes = {ob.name: ob.data for ob in SNAIL}
for ob in list(bpy.data.objects):
	bpy.data.objects.remove(ob)
ant = {"__file__": os.path.join(ROOT, "tools", "build-ant.py"), "__name__": "ant"}
exec(source.split("root = {")[0], ant)
antennae = bpy.data.meshes.new("Antennae")
antennae.from_pydata(ant["MESH"], [], ant["faces"])
drawn = {}


def material(color=None, picture=None):
	mat = bpy.data.materials.new("Paint")
	if picture:
		mat.use_nodes = True
		mat.node_tree.nodes.active = node = mat.node_tree.nodes.new("ShaderNodeTexImage")
		node.image = picture
	else:
		mat.diffuse_color = color
	return mat


picture.pack()
paint = material(picture=picture)
for me, _, _ in armor.values():
	me.materials.clear()
	me.materials.append(paint)


def draw(p):
	props, cf = p.find("Properties"), frame(p)
	size = V([float(e.text) for e in props.find("Vector3[@name='size']")])
	color = int(props.find("Color3uint8").text) & 0xFFFFFF
	color = (*[linear((color >> k & 255) / 255) for k in (16, 8, 0)], 1)
	mesh, turn, egg = props.find("Content[@name='MeshId']/url"), Matrix(), p.find("Item[@class='SpecialMesh']")
	if mesh is not None:
		kind, _, name = mesh.text.partition(":")
		data = armor[name][0] if kind == "armor" else shapes[name] if kind == "snail" else antennae.copy()
		ob = bpy.data.objects.new("Mesh", data)
		scene.collection.objects.link(ob)
		if kind == "armor":
			size = V((1, 1, 1))
		elif kind == "snail":
			size = V([a / (2 * max(abs(v.co[i]) for v in data.vertices)) for i, a in enumerate(size)])
		else:
			turn = Matrix.Diagonal((-1, 1, -1, 1))
			data.materials.append(material(color))
	else:
		if egg is not None:
			bpy.ops.mesh.primitive_uv_sphere_add(radius=0.5, segments=32, ring_count=16)
			scale = egg.find("Properties/Vector3[@name='Scale']")
			size = size if scale is None else V([a * float(b.text) for a, b in zip(size, scale)])
		elif props.find("token[@name='shape']").text == "2":
			bpy.ops.mesh.primitive_cylinder_add(radius=0.5, depth=1, vertices=24)
			turn = Matrix.Rotation(math.pi / 2, 4, "Y")
		else:
			bpy.ops.mesh.primitive_cube_add(size=1)
		ob = bpy.context.object
		for f in ob.data.polygons:
			f.use_smooth = egg is not None
		ob.data.materials.append(material(color))
	drawn[p] = lambda cf: setattr(ob, "matrix_world", TO_BLENDER @ cf @ Matrix.Diagonal((*size, 1)) @ turn)
	drawn[p](cf)


for p in solid(tree):
	draw(p)
scene.render.engine = "BLENDER_WORKBENCH"
sh = scene.display.shading
sh.light, sh.color_type, sh.show_cavity, sh.cavity_type, sh.show_backface_culling = "STUDIO", "TEXTURE", True, "WORLD", True
sh.show_shadows, sh.shadow_intensity = True, 0.3
scene.display.render_aa = "8"
scene.world = scene.world or bpy.data.worlds.new("World")
scene.world.color = (0.72, 0.7, 0.66)
scene.view_settings.view_transform, scene.view_settings.exposure = "Standard", 0.7
SIZE = 800
scene.render.resolution_x = scene.render.resolution_y = SIZE
cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
cam.data.type, cam.data.ortho_scale, cam.data.clip_end = "ORTHO", 14.6, 200
scene.collection.objects.link(cam)
scene.camera = cam
scene.render.filepath = os.path.join(bpy.app.tempdir, "view.png")


def shot(yaw):
	cam.matrix_world = Matrix.Translation(TO_BLENDER @ V((SEAT.x, 5.5, SEAT.z + 0.5))) @ Matrix.Rotation(yaw + math.pi, 4, "Z") @ Matrix.Translation((0, -50, 0)) @ Matrix.Rotation(math.pi / 2, 4, "X")
	bpy.ops.render.render(write_still=True)
	img = bpy.data.images.load(scene.render.filepath)
	out = numpy.array(img.pixels[:], dtype=numpy.float32).reshape(SIZE, SIZE, 4)
	bpy.data.images.remove(img)
	return out


def save(rows, name):  # rows: from the top
	pixels = numpy.concatenate([numpy.concatenate(r, 1) for r in rows[::-1]], 0)
	img = bpy.data.images.new(name, pixels.shape[1], pixels.shape[0])
	img.pixels = pixels.ravel()
	img.filepath_raw, img.file_format = os.path.join(OUT, name), "PNG"
	img.save()


save([[shot(a) for a in (0, math.pi / 5, math.pi / 2, math.pi)]], "sheet.png")
views, moves = {a: [] for a in (0, math.pi / 2)}, posed(tree, shoulder)
for key in POSES:
	for p, _, at in moves:
		drawn[p](at[key])
	for a, row in views.items():
		row.append(shot(a))
save(list(views.values()), "poses.png")
