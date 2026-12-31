# Builds the outpost after the pencil sketch (which looks at its back): a box with leaning sides and a trussed roof, a gun turret on each corner,
# a spotlight tower, a big flag and the General's platform at the back; and three stages of it going up: Worksite, Frame and Partial.
# Only Roblox blocks, wedges and cylinders: nothing to upload. server/Structures.luau shows a stage as the engineers build (Structures.site).
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --python-exit-code 1 -P tools/build-military-base.py
#   ->  src/shared/Models/Outpost.rbxmx (a Model of each stage), and in assets/models/military-base/ Outpost.blend and <stage>-<view>.png
# Roblox space: it stands on y = 0 facing -Z, its right is +X. The general and the light's cone are in the pictures only.
# Its solid boxes for bugs are Blueprints.luau's outpost: change them with it.
import math, os, sys
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
from mathutils import Matrix, Vector as V
import walkrig

OUT = os.path.join(walkrig.MODELS, "military-base")
WALL, PLATE, CONCRETE, PALE = (92, 96, 78), (108, 112, 91), (122, 118, 108), (146, 141, 128)
IRON, DARK, BRASS, LIGHT = (52, 55, 61), (30, 32, 36), (188, 142, 62), (255, 236, 178)
WOOD, PLANK, EARTH, SACK, ROPE = (120, 84, 50), (158, 118, 74), (92, 74, 54), (168, 150, 112), (206, 186, 140)
ALLY = (40, 90, 220)  # Config.Flags.ally: such a part is named Banner, and the game paints it its side's color
SCALE = 0.7  # the whole base's size: change it here
TILT = math.atan2(3, 22)  # how far the sides lean in: 3 studs over the wall's 22

root = {"name": "Outpost", "kids": []}
parts = []


def group(name, parent=root):
	g = {"name": name, "kids": []}
	parent["kids"].append(g)
	return g


def part(parent, name, at, size, color, turn=None, kind="block", solid=False):
	p = {"name": "Banner" if color == ALLY else name, "in": parent["name"], "kind": kind, "cf": Matrix.Translation(V(at)) @ (turn or Matrix()), "size": V(size), "color": color, "solid": solid}
	parent["kids"].append(p)
	parts.append(p)
	return p


def facing(x, up=(0, 1, 0)):  # a turn whose X points along x
	x, up = V(x).normalized(), V(up)
	z = x.cross(up).normalized()
	return Matrix((x, z.cross(x), z)).transposed().to_4x4()


def bar(parent, name, a, b, high, deep, color, kind="block", up=(0, 1, 0)):  # from a to b
	a, b = V(a), V(b)
	return part(parent, name, (a + b) / 2, ((b - a).length, high, deep), color, facing(b - a, up), kind)


def cross(parent, a, b, out, thick=0.6):  # an X between two opposite corners of an upright panel; out: the way it faces
	for y1, y2 in ((a[1], b[1]), (b[1], a[1])):
		off = V(out) * (0.05 if y1 == a[1] else -0.05)  # so that neither lies in the other's face where they cross
		bar(parent, "Brace", V((a[0], y1, a[2])) + off, V((b[0], y2, b[2])) + off, thick, thick, IRON, up=V(out).cross(V(b) - V(a)))


turned = lambda degrees: Matrix.Rotation(math.radians(degrees), 4, "Y")

# --- the box: 32 x 30 at the roof, 38 wide at the ground
walls = group("Walls")
part(walls, "Core", (0, 11, 0), (32, 22, 30), WALL, solid=True)
for s in (1, -1):
	part(walls, "Slope", (s * 17.5, 11, 0), (30, 22, 3), WALL, turned(-90 * s), "wedge", solid=True)
	for z in (-7, 0, 7):  # ribs up the leaning side
		bar(walls, "Rib", (s * 19, 0.2, z), (s * 16, 22, z), 0.8, 1.2, IRON, up=(0, 0, 1))
	for f in (1, -1):
		for i in range(6):  # the stacked blocks up each corner
			y = (i + 0.5) * 22 / 6
			part(walls, "Corner", (s * (18.6 - 3 * y / 22), y, f * 14.5), (2.4, 3.5, 2.4), (PALE, CONCRETE)[i % 2], Matrix.Rotation(s * TILT, 4, "Z"))
		for i, y in enumerate((3.6, 11, 18.4)):  # plates, with a rivet in each outer corner
			part(walls, "Plate", (s * 11.1, y, f * 15.1), (8.6, 7, 0.6), PLATE)
			for x in (7.5, 14.7):
				for up in (-2.8, 2.8):
					bar(walls, "Rivet", (s * x, y + up, f * 15.3), (s * x, y + up, f * 15.6), 0.6, 0.6, DARK, "cylinder")

# --- the roof: a deck on a truss of four crossed panels a side, over a dark gap
roof = group("Roof")
part(roof, "Gap", (0, 24.5, 0), (29, 5, 27), DARK, solid=True)
part(roof, "Sill", (0, 22.3, 0), (34, 0.9, 32), IRON, solid=True)
part(roof, "Deck", (0, 27.2, 0), (34.6, 1.2, 32.6), IRON, solid=True)
part(roof, "Floor", (0, 27.85, 0), (32.6, 0.3, 30.6), CONCRETE, solid=True)
for f in (1, -1):
	for i in range(5):
		part(roof, "Post", (-16 + 8 * i, 24.7, f * 15), (1, 4.2, 1), IRON)
		if 0 < i < 4:
			part(roof, "Post", (f * 16, 24.7, -15 + 7.5 * i), (1, 4.2, 1), IRON)
	for i in range(4):
		cross(roof, (-15.5 + 8 * i, 23, f * 15), (-8.5 + 8 * i, 26.5, f * 15), (0, 0, 1))
		cross(roof, (f * 16, 23, -14.5 + 7.5 * i), (f * 16, 26.5, -8 + 7.5 * i), (1, 0, 0))

# --- the turrets, each on a pillar outside its corner, aimed out and a little up
for sx in (1, -1):
	for sz in (1, -1):
		x, z = sx * 22, sz * 15
		pillar = group("Pillar")
		part(pillar, "Pillar", (x, 8.5, z), (7, 17, 7), CONCRETE, solid=True)
		part(pillar, "Foot", (x, 0.6, z), (8, 1.2, 8), IRON, solid=True)
		part(pillar, "Cap", (x, 17.5, z), (8.6, 1, 8.6), IRON, solid=True)
		for a in (1, -1):
			for b in (1, -1):
				part(pillar, "Edge", (x + a * 3.3, 9, z + b * 3.3), (1, 16, 1), IRON)
			part(pillar, "Panel", (x, 10, z + a * 3.5), (4, 9, 0.4), PALE)
			part(pillar, "Panel", (x + a * 3.5, 10, z), (0.4, 9, 4), PALE)
		turret = group("Turret")  # named as in Structures.luau: a Mount, and a Head that turns, with its Body and Barrel
		part(turret, "Mount", (x, 18.5, z), (1.2, 5.6, 5.6), DARK, facing((0, 1, 0), (1, 0, 0)), "cylinder")
		head = group("Head", turret)
		aim = V((sx * 0.8, 0, sz * 0.6))
		flat, tipped = facing(aim), facing(aim + V((0, 0.16, 0)))
		put = lambda at: V((x, 21, z)) + flat.to_3x3() @ V(at)
		part(head, "Body", put((0, 0, 0)), (5.6, 4, 5), IRON, flat)
		part(head, "Roof", put((-0.3, 2.2, 0)), (5.8, 0.5, 5.4), DARK, flat)
		part(head, "Stripe", put((-0.8, 0.2, 0)), (1.4, 2.6, 5.2), ALLY, flat)
		bore = tipped.to_3x3() @ V((1, 0, 0))
		start = put((2.6, 0.3, 0))
		part(head, "Shield", start + bore * 0.4, (1.2, 2.8, 3), DARK, tipped)
		for side in (0.75, -0.75):  # a twin machine gun; server/Structures.luau fires from the Muzzles by turns
			a = start + tipped.to_3x3() @ V((0, 0, side))
			bar(head, "Barrel", a, a + bore * 6, 0.65, 0.65, DARK, "cylinder")
			bar(head, "Muzzle", a + bore * 5.4, a + bore * 7, 0.95, 0.95, IRON, "cylinder")

# --- the spotlight tower, on one side of the roof
TX, TZ = -9, 1
tower = group("Tower")
part(tower, "Shaft", (TX, 36, TZ), (9.4, 16.4, 9.4), WALL, solid=True)
part(tower, "Skirt", (TX, 28.7, TZ), (12.6, 1.6, 12.6), IRON, solid=True)
for a in (1, -1):
	for b in (1, -1):
		bar(tower, "Edge", (TX + a * 5.5, 28.5, TZ + b * 5.5), (TX + a * 4.5, 44.2, TZ + b * 4.5), 1.3, 1.3, IRON, up=(0, 0, 1))
		part(tower, "Post", (TX + a * 4.3, 48.2, TZ + b * 4.3), (0.8, 6.6, 0.8), IRON)
	for y in (32.6, 40):
		part(tower, "Plate", (TX, y, TZ + a * 4.7), (6.6, 6.6, 0.5), PLATE)
		part(tower, "Plate", (TX + a * 4.7, y, TZ), (0.5, 6.6, 6.6), PLATE)
	part(tower, "Rail", (TX, 46.6, TZ + a * 4.6), (9.6, 0.5, 0.4), IRON)
	part(tower, "Rail", (TX + a * 4.6, 46.6, TZ), (0.4, 0.5, 9.6), IRON)
	part(tower, "Slit", (TX, 53.9, TZ + a * 4.75), (6, 1.1, 0.3), LIGHT)
	part(tower, "Slit", (TX + a * 4.75, 53.9, TZ), (0.3, 1.1, 6), LIGHT)
	part(tower, "Slope", (TX + a * 3.75, 57.2, TZ), (10.5, 2, 3), IRON, turned(-90 * a), "wedge")
part(tower, "Balcony", (TX, 44.5, TZ), (12, 0.9, 12), IRON, solid=True)
part(tower, "Eave", (TX, 51.7, TZ), (11.4, 0.8, 11.4), IRON, solid=True)
part(tower, "Cabin", (TX, 54, TZ), (9.4, 4.4, 9.4), WALL, solid=True)
part(tower, "Roof", (TX, 57.2, TZ), (4.5, 2, 10.5), IRON)

light = group("Spotlight")  # turns about its Stand
lamp = V((TX, 48.6, TZ))
beam = V((0.9, -0.2, 0.42)).normalized()
bar(light, "Stand", (TX, 44.9, TZ), lamp, 1.2, 1.2, DARK, "cylinder", up=(1, 0, 0))
bar(light, "Lamp", lamp - beam * 2, lamp + beam * 1.8, 4, 4, DARK, "cylinder")
bar(light, "Rim", lamp + beam * 1.6, lamp + beam * 2.3, 4.6, 4.6, BRASS, "cylinder")
lens = bar(light, "Lens", lamp + beam * 2, lamp + beam * 2.45, 3.8, 3.8, LIGHT, "cylinder")

# --- the flag, on the other side
FX, FZ = 11, 1
flag = group("Flag")
part(flag, "Base", (FX, 28.9, FZ), (4, 2, 4), IRON, solid=True)
bar(flag, "Pole", (FX, 28, FZ), (FX, 53, FZ), 0.9, 0.9, DARK, "cylinder", up=(1, 0, 0))
part(flag, "Finial", (FX, 53.4, FZ), (1.5, 1.5, 1.5), BRASS)
STRIPS = 18
wave = [V((FX + 0.3 + 0.95 * i, 46.5, FZ)) for i in range(STRIPS + 1)]
for a, b in zip(wave, wave[1:]):  # modelled flat: client/Flag.luau waves it strip by strip, each Band with the Banner it lies in
	along = V((b.x - a.x, 0, b.z - a.z))
	part(flag, "Banner", (a + b) / 2, (along.length + 0.15, 11, 0.3), ALLY, facing(along))
	part(flag, "Band", (a + b) / 2, (along.length + 0.15, 1.6, 0.42), BRASS, facing(along))

# --- the General's platform, at the back, in front of a door out of the box
stand = group("GeneralPlatform")
TOP, Z = 8, 20.5
part(stand, "Platform", (0, TOP - 0.8, Z), (15, 1.6, 10.6), PALE, solid=True)
part(stand, "Lip", (0, TOP - 1.9, Z), (13.4, 0.7, 9.8), IRON)
part(stand, "Stripe", (0, TOP - 0.8, Z + 5.3), (13, 0.7, 0.2), ALLY)
for x in (-5, 5):
	for z in (Z - 4, Z + 4):
		part(stand, "Leg", (x, 3, z), (1.2, 6, 1.2), IRON, solid=True)
	cross(stand, (x, 0.6, Z - 3.6), (x, 5.8, Z + 3.6), (1, 0, 0), 0.7)
part(stand, "Leg", (0, 3, Z + 4), (1.2, 6, 1.2), IRON, solid=True)
for a in (-5, 0):
	cross(stand, (a + 0.5, 0.6, Z + 4), (a + 4.5, 5.8, Z + 4), (0, 0, 1), 0.7)
door = group("Door")
part(door, "Door", (0, TOP + 4.5, 15.1), (7.4, 9, 0.5), DARK)
for s in (1, -1):
	part(door, "Jamb", (s * 4.2, TOP + 4.8, 15.3), (1.2, 9.8, 1.2), IRON)
part(door, "Lintel", (0, TOP + 10, 15.6), (10.4, 1.4, 2), IRON)
gate = group("Gate")
part(gate, "Lintel", (0, 14, -15.5), (13, 1.6, 2), IRON)
for s in (1, -1):
	part(gate, "Jamb", (s * 5.9, 6.6, -15.3), (1.2, 13.2, 1.4), IRON)
	part(gate, "Leaf", (s * 2.65, 6.6, -15.2), (5.1, 13.2, 0.6), PLATE)
	cross(gate, (s * 0.6, 0.6, -15.6), (s * 4.8, 12.6, -15.6), (0, 0, 1), 0.7)

# --- the stages before it: pieces of the finished one, and what the builders have about
stages = {"Outpost": (root, parts)}
done = parts


def stage(name, keep):  # starts one with the finished outpost's parts that keep(part, where it is) says are up
	global root, parts
	root, parts = {"name": name, "kids": []}, []
	stages[name] = root, parts
	groups = {}
	for p in done:
		if keep(p, p["cf"].translation):
			g = groups.get(p["in"]) or groups.setdefault(p["in"], group(p["in"], root))
			p = {**p, "cf": p["cf"].copy(), "size": p["size"].copy()}
			g["kids"].append(p)
			parts.append(p)
	return group("Works", root)


def girders(g, x, z, long, rows, along="x", y=0):  # a stack of iron beams, on two sleepers
	put = lambda a, up, b: (x + a, y + up, z + b) if along == "x" else (x + b, y + up, z + a)
	size = lambda a, up, b: (a, up, b) if along == "x" else (b, up, a)
	for a in (-0.3, 0.3):
		part(g, "Sleeper", put(a * long, 0.3, 0), size(0.9, 0.6, 5), WOOD)
	for row in range(rows):
		for i in range(3 - row):
			part(g, "Girder", put(0.4 * (row % 2), 1.1 + row, (i - (2 - row) / 2) * 1.5), size(long, 1, 1), IRON)


def slabs(g, x, z, n, size, color, y=0):  # plates or planks lying in a pile, none quite square on the last
	for i in range(n):
		part(g, "Slab", (x + 0.3 * math.sin(i * 2.1), y + (i + 0.5) * size[1], z + 0.3 * math.cos(i * 1.7)), size, color, turned(5 * math.sin(i * 2.6)))


def blocks(g, x, z, rows, y=0):  # the corners' concrete blocks, in a stepped pile
	for row in range(rows):
		for i in range(rows - row):
			part(g, "Block", (x + (i - (rows - row - 1) / 2) * 3.6, y + 1.2 + 2.4 * row, z), (3.4, 2.4, 2.4), (PALE, CONCRETE)[(i + row) % 2])


def crate(g, x, z, size, turn=0, y=0):
	part(g, "Crate", (x, y + size / 2, z), (size,) * 3, PLANK, turned(turn))
	for up in (0.12, 0.88):
		part(g, "Batten", (x, y + size * up, z), (size + 0.3, size * 0.16, size + 0.3), WOOD, turned(turn))


def barrel(g, x, z, color=IRON):
	bar(g, "Barrel", (x, 0, z), (x, 3.2, z), 2.3, 2.3, color, "cylinder", up=(1, 0, 0))
	bar(g, "Hoop", (x, 1.4, z), (x, 1.8, z), 2.5, 2.5, BRASS, "cylinder", up=(1, 0, 0))


def sacks(g, x, z):
	for i, (a, y, b) in enumerate(((-1.4, 0.55, 0), (1.4, 0.55, 0.2), (0, 0.55, 1.7), (0.1, 1.6, 0.6))):
		part(g, "Sack", (x + a, y, z + b), (2.6, 1.1, 1.6), SACK, turned(20 * i - 25))


def crane(g, load):  # by the left side, its arm out over the roof. load(x, y, z): hangs something with its top there
	x, z, top = 24, 0, 40
	part(g, "Base", (x, 0.6, z), (7, 1.2, 7), WOOD)
	for a in (1, -1):
		bar(g, "Strut", (x + a * 3, 1, z), (x, 11, z), 0.8, 0.8, WOOD, up=(0, 0, 1))
		bar(g, "Strut", (x, 1, z + a * 3), (x, 11, z), 0.8, 0.8, WOOD, up=(1, 0, 0))
	bar(g, "Mast", (x, 0, z), (x, top + 5, z), 1.6, 1.6, WOOD, up=(1, 0, 0))
	bar(g, "Arm", (x + 8, top, z), (x - 22, top, z), 1.2, 1.2, WOOD)
	part(g, "Weight", (x + 7, top - 1.4, z), (3, 3, 3), CONCRETE)
	for end in (x + 7, x - 20):
		bar(g, "Stay", (x, top + 4.8, z), (end, top + 0.4, z), 0.3, 0.3, ROPE, up=(0, 0, 1))
	bar(g, "Rope", (x - 18, top, z), (x - 18, top - 4, z), 0.3, 0.3, ROPE, "cylinder", up=(1, 0, 0))
	part(g, "Hook", (x - 18, top - 4, z), (1, 1.2, 1), BRASS)
	load(x - 18, top - 4.5, z)


def slung(g, long):  # a girder on the crane's hook
	def load(x, y, z):
		for a in (1, -1):
			bar(g, "Rope", (x, y, z), (x, y - 3, z + a * long * 0.3), 0.25, 0.25, ROPE, up=(1, 0, 0))
		part(g, "Girder", (x, y - 3.4, z), (1, 1, long), IRON)
	return load


def scaffold(g, a, b, z, levels, step=6.5, y=0):  # along x from a to b, two poles deep, a plank walk on each level
	n = max(1, round((b - a) / 7))
	for i in range(n + 1):
		for dz in (-1.5, 1.5):
			bar(g, "Pole", (a + (b - a) * i / n, y, z + dz), (a + (b - a) * i / n, y + levels * step + 2.5, z + dz), 0.5, 0.5, WOOD, up=(1, 0, 0))
	for k in range(1, levels + 1):
		part(g, "Walk", ((a + b) / 2, y + k * step, z), (b - a + 1.5, 0.4, 3.4), PLANK)
	for i in range(n):
		up = (i % 2) * step
		out = z + math.copysign(1.5, z)
		bar(g, "Brace", (a + (b - a) * i / n, y + up, out), (a + (b - a) * (i + 1) / n, y + up + step, out), 0.35, 0.35, WOOD, up=(0, 0, 1))


CORNERS = [(sx, sz) for sx in (1, -1) for sz in (1, -1)]

# 0%: the ground dug and roped off, and everything it's made of
g = stage("Worksite", lambda p, at: False)
part(g, "Dug", (0, 0.1, 0), (39, 0.2, 31), EARTH)
for s in (1, -1):
	part(g, "Footing", (0, 0.3, s * 15.5), (39, 0.6, 1.6), CONCRETE)
	part(g, "Footing", (s * 19, 0.3, 0), (1.6, 0.6, 31), CONCRETE)
for sx, sz in CORNERS:
	x, z = sx * 22, sz * 15
	part(g, "Dug", (x, 0.15, z), (8, 0.3, 8), EARTH)
	for a, b in CORNERS:
		bar(g, "Stake", (x + a * 4.2, 0, z + b * 4.2), (x + a * 4.2, 2.6, z + b * 4.2), 0.5, 0.5, WOOD, up=(1, 0, 0))
	for a in (1, -1):
		bar(g, "Rope", (x - 4.2, 2.1, z + a * 4.2), (x + 4.2, 2.1, z + a * 4.2), 0.2, 0.2, ROPE)
		bar(g, "Rope", (x + a * 4.2, 2.1, z - 4.2), (x + a * 4.2, 2.1, z + 4.2), 0.2, 0.2, ROPE)
girders(g, -8, -9, 15, 3, y=0.2)
girders(g, -13, 4, 12, 2, "z", y=0.2)
slabs(g, 10, -8, 6, (9, 0.6, 7), PLATE, 0.2)
slabs(g, 9, 9, 5, (11, 0.4, 4), PLANK, 0.2)
blocks(g, -4, 11, 3, 0.2)
crate(g, -3, 2, 4, 12, 0.2)
crate(g, 1.6, 3.5, 3.2, -20, 0.2)
crate(g, -2.6, 2.2, 2.6, 35, 4.2)
for x, z in ((14, 0.5), (16.3, 1.8), (14.4, 3.2)):
	barrel(g, x, z, (IRON, WALL)[x > 16])
sacks(g, 7, 1)
for x in (-1.6, 1.6):  # the plans, on a table out in front
	part(g, "Leg", (x, 1.2, -20), (0.4, 2.4, 2.4), WOOD)
part(g, "Table", (0, 2.5, -20), (5, 0.4, 3.4), PLANK)
part(g, "Plans", (0.2, 2.75, -20), (3.4, 0.12, 2.4), ALLY, turned(8))
crane(g, lambda x, y, z: None)

# 25%: the iron stands, and nothing is on it yet
g = stage("Frame", lambda p, at: p["in"] == "Walls" and (p["name"] == "Rib" or p["name"] == "Corner" and at.y < 7)
	or p["in"] == "Roof" and p["name"] in ("Post", "Brace")
	or p["in"] == "Pillar" and p["name"] in ("Foot", "Edge")
	or p["in"] == "Tower" and p["name"] == "Edge"
	or p["in"] == "GeneralPlatform" and p["name"] in ("Leg", "Brace")
	or p["in"] == "Gate" and p["name"] in ("Jamb", "Lintel"))
part(g, "Footing", (0, 0.3, 0), (39, 0.6, 31), CONCRETE)
for s in (1, -1):
	for f in (1, -1):
		bar(g, "Post", (s * 18.8, 0.3, f * 14.4), (s * 16, 22, f * 14.4), 1.2, 1.2, IRON, up=(0, 0, 1))
		part(g, "Post", (s * 6.6, 11, f * 14.6), (1, 22, 1), IRON)
	for y in (7.3, 14.7):
		wide = 18.8 - 3 * y / 22
		for x1, x2 in ((-wide, -6.6), (6.6, wide)):
			bar(g, "Girt", (x1, y, s * 14.6), (x2, y, s * 14.6), 0.8, 0.8, IRON)
		bar(g, "Girt", (s * wide, y, -14.4), (s * wide, y, 14.4), 0.8, 0.8, IRON)
	cross(g, (s * 7, 14.9, 14.7), (s * 16, 21.8, 14.7), (0, 0, 1))
	cross(g, (s * 7, 14.9, -14.7), (s * 16, 21.8, -14.7), (0, 0, 1))
	for y in (22.3, 27.2):
		part(g, "Beam", (0, y, s * 15), (33.6, 1, 1.2), IRON)
		part(g, "Beam", (s * 16.2, y, 0), (1.2, 1, 31), IRON)
	for y in (36, 44):  # rings round the tower's legs
		w = 5.5 - (y - 28.5) / 15.7
		part(g, "Beam", (TX, y, TZ + s * w), (2 * w + 1, 0.8, 0.8), IRON)
		part(g, "Beam", (TX + s * w, y, TZ), (0.8, 0.8, 2 * w + 1), IRON)
	part(g, "Joist", (TX + s * 5.5, 28, 0), (1.2, 1.2, 30), IRON)
for x in (3, 9.5):
	part(g, "Joist", (x, 27.4, 0), (1, 0.8, 30), IRON)
for sx, sz in CORNERS:
	for a in (1, -1):
		part(g, "Beam", (sx * 22, 16.8, sz * 15 + a * 3.3), (7.6, 0.8, 1), IRON)
		part(g, "Beam", (sx * 22 + a * 3.3, 16.7, sz * 15), (0.9, 0.8, 7.5), IRON)
slabs(g, -8, -4, 5, (9, 0.6, 7), PLATE, 0.6)
slabs(g, 9, 6, 6, (10, 0.4, 4), PLANK, 0.6)
girders(g, 8, -6, 12, 2, y=0.6)
blocks(g, -8, 7, 2, 0.6)
crate(g, -24, 1, 4, 15)
crate(g, -23.6, -3.4, 3, -10)
barrel(g, -23.5, 4.8)
sacks(g, 12, -20)
crane(g, slung(g, 13))

# 75%: walled in, the roof half laid, the tower going up, two of the four guns in
g = stage("Partial", lambda p, at: p["in"] == "Walls" and not (p["name"] in ("Plate", "Rivet") and at.y > (7.5 if at.x > 0 else 14.8)) and not (p["name"] == "Corner" and at.x > 0 and at.y > 15)
	or p["in"] == "Roof" and p["name"] not in ("Deck", "Floor", "Gap")
	or p["in"] == "Pillar" and not (p["name"] == "Panel" and at.x > 0)
	or p["in"] == "Turret" and p["name"] == "Mount"
	or p["in"] == "Head" and at.x < 0
	or p["in"] == "Tower" and (p["name"] in ("Skirt", "Edge", "Balcony") or p["name"] == "Plate" and at.y < 35 or p["name"] == "Post")
	or p["in"] == "Flag" and p["name"] in ("Base", "Pole")
	or p["in"] == "GeneralPlatform" and p["color"] != ALLY
	or p["in"] in ("Door", "Gate") and not (p["name"] in ("Leaf", "Brace") and at.x > 0))
part(g, "Shaft", (TX, 32.2, TZ), (9.4, 8.8, 9.4), WALL)
part(g, "Gap", (0, 24.4, 0), (29, 4.6, 27), DARK)
part(g, "Deck", (-7.6, 27.2, 0), (19.4, 1.2, 32.6), IRON)
part(g, "Joist", (14.5, 27, 0), (1, 0.9, 31), IRON)
part(g, "Deck", (FX, 27.3, FZ), (12.8, 1.2, 6), IRON)
for i, z in enumerate((-13.6, -9.4, -7, 11.2)):  # boards down where the rest of the deck goes
	part(g, "Plank", (8.5 + (i % 2), 27.4, z), (14, 0.4, 2), PLANK, turned(3 * (-1) ** i))
scaffold(g, 6, 18, -18.2, 3)
scaffold(g, 8.5, 17.5, 18.2, 3)
scaffold(g, TX - 6, TX + 6, TZ - 8.2, 2, 7, 27.8)
slabs(g, 14.4, -9.6, 3, (5, 0.6, 5), PLATE, 27.55)
slabs(g, -23.6, 1, 4, (6, 0.6, 7), PLATE)
crate(g, -24, -5.4, 3, 15)
barrel(g, -22.5, 6.6)
sacks(g, -8, -20)
crane(g, slung(g, 9))

# --- drawn at a round size above, then brought down to the bugs' (an ant is 3.6 studs tall)
for _, own in stages.values():
	for p in own:
		p["cf"].translation *= SCALE
		p["size"] *= SCALE
lamp *= SCALE

# --- checks
assert all(abs(p["cf"].to_3x3().determinant() - 1) < 1e-4 for _, own in stages.values() for p in own), "a rotation, never mirrored"
for name, (_, own) in stages.items():
	boxes = []
	for p in own:
		half = [sum(abs(p["cf"][i][j]) * p["size"][j] / 2 for j in range(3)) for i in range(3)]
		boxes.append([(p["cf"][i][3] - half[i] - 0.02, p["cf"][i][3] + half[i] + 0.02) for i in range(3)])
	held = [i for i, b in enumerate(boxes) if b[1][0] <= 0.02]
	seen = set(held)
	while held:  # spreads from the ground up through whatever touches
		b = boxes[held.pop()]
		new = [i for i, c in enumerate(boxes) if i not in seen and all(b[k][0] <= c[k][1] and c[k][0] <= b[k][1] for k in range(3))]
		seen.update(new)
		held += new
	assert len(seen) == len(own), (name, "floating", [(p["name"], p["cf"].translation[:]) for i, p in enumerate(own) if i not in seen])
	assert min(b[1][0] for b in boxes) > -0.35, (name, "under the ground")
	print(name, len(own), "parts")


# --- the .rbxmx
# Roblox materials: Wood, Fabric, Ground, Neon; the rest is Concrete. SmoothPlastic and Metal shine, CorrodedMetal is too rusty
MATTE = {WOOD: 512, PLANK: 512, SACK: 1312, ROPE: 1312, ALLY: 1312, EARTH: 1360, LIGHT: 288}


def xml(it, solid=False):  # solid: only the finished one is; engineers walk about in the others
	if "kids" in it:
		return f'<Item class="Model"><Properties><string name="Name">{it["name"]}</string></Properties>' + "".join(xml(k, solid) for k in it["kids"]) + "</Item>\n"
	cf, c, solid = it["cf"], it["color"], str(solid and it["solid"]).lower()
	frame = "".join(f"<{t}>{cf[i][3]:.5f}</{t}>" for i, t in enumerate("XYZ")) + "".join(f"<R{i}{j}>{cf[i][j]:.7f}</R{i}{j}>" for i in range(3) for j in range(3))
	size = "".join(f"<{t}>{v:.5f}</{t}>" for t, v in zip("XYZ", it["size"]))
	wedge = it["kind"] == "wedge"
	shape = "" if wedge else f'<token name="shape">{2 if it["kind"] == "cylinder" else 1}</token>'
	glow = '<Item class="SpotLight"><Properties><string name="Name">Beam</string><token name="Face">0</token><float name="Angle">32</float><float name="Range">50</float><float name="Brightness">6</float></Properties></Item>' if it is lens else ""
	return (f'<Item class="{"WedgePart" if wedge else "Part"}"><Properties><string name="Name">{it["name"]}</string><bool name="Anchored">true</bool>'
		f'<bool name="CanCollide">{solid}</bool><bool name="CanQuery">{solid}</bool><bool name="CanTouch">false</bool><bool name="CastShadow">{str(it["solid"]).lower()}</bool><CoordinateFrame name="CFrame">{frame}</CoordinateFrame>'
		f'<Color3uint8 name="Color3uint8">{0xFF000000 | c[0] << 16 | c[1] << 8 | c[2]}</Color3uint8><token name="Material">{MATTE.get(c, 816)}</token>'
		f'<token name="TopSurface">0</token><token name="BottomSurface">0</token>{shape}<Vector3 name="size">{size}</Vector3></Properties>{glow}</Item>\n')


os.makedirs(OUT, exist_ok=True)
with open(os.path.join(walkrig.ROOT, "src", "shared", "Models", "Outpost.rbxmx"), "w", encoding="utf8") as f:
	f.write('<roblox version="4">\n<Item class="Model"><Properties><string name="Name">Outpost</string></Properties>\n'
		+ "".join(xml(it, name == "Outpost") for name, (it, _) in stages.items()) + "</Item>\n</roblox>\n")

# --- the pictures
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
C = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))  # Roblox (x, y, z) -> Blender (x, -z, y)
linear = lambda c: tuple(v / 255 / 12.92 if v <= 10 else ((v / 255 + 0.055) / 1.055) ** 2.4 for v in c)


def material(color, glow=0, clear=False):
	name = str((color, glow, clear))
	m = bpy.data.materials.get(name)
	if not m:
		m = bpy.data.materials.new(name)
		m.use_nodes = True
		m.diffuse_color = (*linear(color), 1)
		n = m.node_tree.nodes["Principled BSDF"].inputs
		n["Base Color"].default_value = n["Emission Color"].default_value = (*linear(color), 1)
		n["Roughness"].default_value, n["Emission Strength"].default_value = 0.8, glow
		if clear:
			n["Alpha"].default_value = 0.07
	return m


def shape(name, verts, faces, matrix, look, smooth=False):
	me = bpy.data.meshes.new(name)
	me.from_pydata(verts, [], faces)
	if smooth:
		me.shade_smooth()
		me.set_sharp_from_angle(angle=0.9)
	me.materials.append(look)
	ob = bpy.data.objects.new(name, me)
	scene.collection.objects.link(ob)
	ob.matrix_world = matrix
	return ob


h, ROUND = 0.5, 24
ring = lambda x, r: [(x, r * math.cos(2 * math.pi * i / ROUND), r * math.sin(2 * math.pi * i / ROUND)) for i in range(ROUND)]
tube = [tuple(range(ROUND))[::-1], tuple(range(ROUND, 2 * ROUND))] + [(i, (i + 1) % ROUND, ROUND + (i + 1) % ROUND, ROUND + i) for i in range(ROUND)]
SHAPES = {
	"block": ([(x, y, z) for x in (-h, h) for y in (-h, h) for z in (-h, h)], [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]),
	"wedge": ([(-h, -h, -h), (h, -h, -h), (-h, -h, h), (h, -h, h), (-h, h, h), (h, h, h)], [(0, 1, 3, 2), (2, 3, 5, 4), (0, 4, 5, 1), (0, 2, 4), (1, 5, 3)]),  # upright at +Z, as Roblox's
	"cylinder": (ring(-h, h) + ring(h, h), tube),
}
general = walkrig.Rig(os.path.join(walkrig.ROOT, "src", "shared", "Models", "Bugs", "Ant Banner Bearer.rbxmx")).parts
at = Matrix.Translation(V((0, TOP, Z + 1.5)) * SCALE) @ turned(180)
bpy.ops.mesh.primitive_uv_sphere_add(radius=0.5, segments=16, ring_count=8)
sphere = bpy.context.active_object
SHAPES["ball"] = ([tuple(v.co) for v in sphere.data.vertices], [tuple(p.vertices) for p in sphere.data.polygons])
bpy.data.objects.remove(sphere)
shown = {}  # stage -> its objects
for p, where, of in [(p, Matrix(), name) for name, (_, own) in stages.items() for p in own] + [(p, at, "Outpost") for p in general]:
	verts, faces = walkrig.load_obj(p["mesh"]) if p["kind"] == "mesh" else SHAPES[p["kind"]]
	ob = shape(p["name"], verts, faces, C @ where @ p["cf"] @ Matrix.Diagonal((*p["size"], 1)), material(ALLY if p["name"] == "Banner" else p["color"], 3 if p["color"] == LIGHT else 0), p["kind"] in ("mesh", "ball", "cylinder"))
	shown.setdefault(of, []).append(ob)
tall = max((p["cf"].translation.y + p["size"].y / 2) for p in general if p["name"] == "Head")
print("the general's head top:", round(tall, 1), "studs")
cone = shape("Beam (picture only)", ring(0, 1.3) + ring(45, 6), tube[2:], C @ Matrix.Translation(lamp + beam * 1.75) @ facing(beam), material(LIGHT, 1, True))
cone.visible_shadow = False
shown["Outpost"].append(cone)
shape("Ground", [(-400, -400, 0), (400, -400, 0), (400, 400, 0), (-400, 400, 0)], [(0, 1, 2, 3)], Matrix(), material((150, 142, 122)))

scene.render.engine = "CYCLES"
scene.cycles.samples, scene.cycles.use_denoising, scene.cycles.transparent_max_bounces = 12, True, 16
scene.view_settings.view_transform = "Standard"
scene.world = bpy.data.worlds.new("Sky")
scene.world.use_nodes = True
scene.world.node_tree.nodes["Background"].inputs[0].default_value = (0.5, 0.58, 0.68, 1)
sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
sun.data.energy, sun.data.angle = 2.6, 0.03
scene.collection.objects.link(sun)
cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
cam.data.clip_end = 1000
scene.collection.objects.link(cam)
scene.camera = cam
scene.render.resolution_x, scene.render.resolution_y = 880, 800
look = lambda ob, way: setattr(ob, "rotation_euler", way.to_track_quat("-Z", "Y").to_euler())
VIEWS = {  # in Roblox space: eye, what it looks at, lens, the sun's way
	"back": ((0, 24, 150), (0, 28, 0), 72, (0.5, -1, -0.7)),
	"back-corner": ((85, 62, 100), (2, 25, 0), 56, (-0.2, -1, -0.8)),
	"front-corner": ((-85, 58, -100), (0, 26, 0), 56, (0.2, -1, 0.8)),
}
only = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else stages  # "-- Frame Partial": new pictures of those only
for name in only:
	for of, obs in shown.items():
		for ob in obs:
			ob.hide_render = ob.hide_viewport = of != name
	for view, (eye, aim, lens_mm, sunward) in VIEWS.items():
		cam.location, cam.data.lens = C @ (V(eye) * SCALE), lens_mm
		look(cam, C.to_3x3() @ (V(aim) - V(eye)))
		look(sun, C.to_3x3() @ V(sunward))
		scene.render.filepath = os.path.join(OUT, f"{name.lower()}-{view}.png")
		bpy.ops.render.render(write_still=True)
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "Outpost.blend"), compress=True)
print("built the outpost ->", OUT)
