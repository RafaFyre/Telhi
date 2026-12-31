# A draft of the Huge fort, the "mega fort" of Rafa's 2026-12-30 references: the first leads (a mountain of plain leaning slabs on flat ground, a fluted great
# tower over them), the rest gives the star of sloping, buttressed walls, the towers standing off it on bridges that can be cut, and the gate: a giant vault door
# between two pillars with turrets and banners, held up by kneeling ants. Makes assets/models/huge-fort/: HugeFort.blend, HugeFort.rbxmx (the same in plain
# Roblox parts: nothing to upload) and the pictures in VIEWS. It fills MegaMap.luau's box: 1380 x 900 x 1380 studs.
# Inside: a great hall under the star, halls one over another in the two great slabs, wide ramps, two stairwells up to the roofs, doors onto the terraces.
# tools/test-huge-fort.mjs walks a hero through all of it. shortcut: its guns and bridges are only shapes. export-large-fort.py makes the game's fort of it (fused meshes, unseen boxes).
# Run from the Telhi root: blender -b --factory-startup --python-exit-code 1 -P tools/build-huge-fort.py [-- parts | gate walk-up ...]
# parts: only the .rbxmx. Names of pictures: only those, and no .blend unless save is among them.
import os, re
SRC = os.path.join(os.path.dirname(os.path.abspath(__file__)), "build-large-fort.py")
LARGE_FORT = open(SRC, encoding="utf8").read()
exec(LARGE_FORT.split("# --- all of it")[0])  # its helpers, none of its fort

OUT = os.path.join(ROOT, "assets", "models", "huge-fort")
os.makedirs(OUT, exist_ok=True)
model["name"] = "Huge Fort"
rnd = random.Random(11)
W, D, H = 1380, 1380, 900
RED = tuple(map(int, re.search(r"enemy = Color3.fromRGB\((\d+), (\d+), (\d+)\)", open(os.path.join(ROOT, "src", "shared", "Config.luau"), encoding="utf8").read()).groups()))
CLOTH = paint("Banner", RED)  # the defenders'
CLOTH.use_backface_culling = False

for m in (STEEL, DARK):  # as matte as in the game: the sun streaks them at this size
	n = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs
	n["Metallic"].default_value, n["Roughness"].default_value = 0, 0.85

# --- drawn as one mesh a colour: a part an object would take gigabytes
heaps, add_one = {}, add
LEAF = None  # which of the gate's leaves is being made: they are meshes of their own, to be swung open for a picture
pieces = []  # (vertices, faces, colour) of each piece, for the cut view


def add(name, verts, faces, mat, frame=None, bevel=0.0):
	if name in ("Banner", "Cargo"):  # these need their own meshes: one for its wave, the other because all of a kind share theirs
		return add_one(name, verts, faces, mat, frame, bevel)
	f = AT @ (frame or Matrix())
	vs, fs = heaps.setdefault((mat, LEAF), ([], []))
	n = len(vs)
	vs += [tuple(f @ V(v)) for v in verts]
	pieces.append((vs[n:], faces, mat))
	fs += [tuple(n + i for i in face_) for face_ in faces]


def pour():  # the heaps into the scene
	for (mat, leaf), (vs, fs) in heaps.items():
		add_one(leaf or "Fort " + mat.name, vs, fs, mat)
	heaps.clear()


@contextlib.contextmanager
def put(x, y, a=0.0, z=0.0, s=1.0):  # what's made in here stands at x, y, turned by a (0: its front to the fort's, turning to the right)
	global AT
	keep_ = AT
	AT = keep_ @ Matrix.Translation((x, y, z)) @ Matrix.Rotation(a, 4, "Z") @ Matrix.Scale(s, 4)
	yield
	AT = keep_


def fence(a, b, z):  # rails are lost at this size: a parapet, breast high to an Ant Major
	a, b = V((*a, z)), V((*b, z))
	if (b - a).length > 3:
		box("Parapet", (0, 0, 1.6), ((b - a).length, 1.6, 3.6), STONE2, Matrix.Translation((a + b) / 2) @ Matrix.Rotation(math.atan2(b.y - a.y, b.x - a.x), 4, "Z"), 0, "FortRoom")


# --- the hollows: AIR is cut out of every upright block it meets, wherever that was put(). Rooms keep clear of the slabs of the leaning walls and of what's sunk in them
TOWER = {  # the great tower's halls, each cut into floors: (from where, what it is), from the bottom up
	"WAR ROOM": [(322, "WAR ROOM"), (370, "OPERATIONS")], "MAGAZINE": [(425, "MAGAZINE"), (458, "POWDER STORE"), (491, "FUZE STORE")],
	"SIGNALS": [(530, "SIGNALS"), (555, "SWITCHBOARD"), (580, "MACHINES"), (605, "CODE ROOM")], "STAFF": [(635, "STAFF"), (660, "OFFICES"), (685, "ARCHIVE"), (710, "OFFICERS' BUNKS")],
	"SUPREME GENERAL": [(740, "BODYGUARD"), (760, "DINING ROOM"), (780, "QUARTERS"), (800, "MAP ROOM"), (820, "SUPREME GENERAL")]}
WELLS = [(60, 86, -4, 72, (1, 130, 225, *(z for floors in TOWER.values() for z, _ in floors), 846)), (-33, -7, -209, -133, (322, 425, 530, 636))]  # the stairwells, and the floors they stop at: the last is a roof
LIFTS = [  # its middle, the way its doors look (0 the front, turning to the right), the floors it stops at
	("Tower elevator", -3, 36, math.pi / 2, [z for floors in TOWER.values() for z, _ in floors if 425 <= z < 820]),  # the supreme general is only come to by the stairs
	("Magazine elevator", -12, -22, math.pi / 2, [370, 425]), ("War room elevator front", 16, -38.5, math.pi, [322, 370]), ("War room elevator back", 16, 70, 0, [322, 370])]
LIFT = 7  # half a shaft's width
HALLS = {  # name: (x0, x1, y0, y1, floor, ceiling)
	"MUSTER HALL": (-250, 250, -250, 250, 130, 219), "ARMOURY": (-148, 148, -60, 118, 225, 316), "GUARD HALL": (-150, 41, -251, -96, 225, 316),
	"COUNCIL HALL": (-150, 26, -236, -108, 322, 419), "WAR ROOM": (-82, 86, -46, 86, 322, 419), "BARRACKS": (-136, 12, -223, -118, 425, 524), "MAGAZINE": (-46, 100, -34, 98, 425, 524),
	"GATEHOUSE": (-150, 150, -420, -336, 130, 194), "LOOKOUT": (-117, -7, -209, -129, 530, 629), "SIGNALS": (-34, 98, -25, 93, 530, 629), "STAFF": (-22, 98, -14, 82, 635, 734), "SUPREME GENERAL": (-10, 86, -4, 72, 740, 838)}
HALLWAYS = [(-24, 4, -98, -58, 225, 245), (-24, 4, -110, -44, 322, 342)]  # guard hall to armoury, council hall to war room, beside the big doors
PASSAGES = [*HALLWAYS, (-16, 16, -337, -249, 130, 156), (-178, -149, -396, -368, 130, 146), (149, 178, -396, -368, 130, 146), (-82, -42, -97, -59, 225, 257), (-74, -50, -292, -250, 225, 239), (-76, -48, -109, -45, 322, 354),  # muster hall to gatehouse and out onto the walls, armoury to guard hall, to the front terrace, council to war room
	(-71, -53, -119, -91, 425, 445), (28, 48, -62, -33, 425, 445)]  # two that face each other over the terrace between the great slabs
SHAFTS = [(50, 100, 100, 231, 121, 131), (-100, -50, 100, 231, 121, 131), (-147, -115, -40, 100, 218, 226), (-149.5, -126.5, -222, -130, 315, 323)]  # where ramps come up through a floor
ROOMS = {}  # each floor by itself, as in HALLS
for k, h in HALLS.items():
	floors = TOWER.get(k, [(h[4], k)])
	for (z, name), above in zip(floors, [z - 2 for z, _ in floors[1:]] + [h[5]]):
		ROOMS[name] = (*h[:4], z, above)
AIR += [*HALLS.values(), *PASSAGES, *SHAFTS, *((x0, x1, y0, y1, max(z[0], 121), z[-1] + 1) for x0, x1, y0, y1, z in WELLS),
	*((x - LIFT, x + LIFT, y - LIFT, y + LIFT, stops[0], stops[-1] + 1) for _, x, y, _, stops in LIFTS)]
DOORWAY.clear()
DOORWAY.update({("Gatehouse", "left"): (14, 46), ("Gatehouse", "right"): (14, 46), ("Storey 0", "front"): (16, 26), ("Front slab 1", "front"): (12, 15), ("Front slab 1", "back"): (67, 33), ("Front slab 2", "back"): (67, 32), ("Front slab 3", "back"): (9, 20), ("Great tower 1", "front"): (10, 21)})


def square_on():  # is AT turned by quarters only?
	return all(abs(abs(v) - round(abs(v))) < 1e-4 for row in AT.to_3x3() for v in row)


def moved(b, f):
	a, c = f @ V(b[::2]), f @ V(b[1::2])
	return tuple(w for p, q in zip(a, c) for w in (min(p, q), max(p, q)))


class Blocks(list):  # CUT, kept in the fort's own space
	def append(self, b):
		if square_on():
			super().append(moved(b, AT))


CUT = Blocks()


def minus(b, holes):  # a box less some others, as boxes
	left = [b]
	for a in holes:
		out = []
		for c in left:
			if any(min(c[i + 1], a[i + 1]) - max(c[i], a[i]) < 1e-3 for i in (0, 2, 4)):
				out.append(c)
				continue
			c = list(c)
			for i in (4, 0, 2):
				if a[i] - c[i] > 1e-3:
					out.append((*c[:i + 1], a[i], *c[i + 2:]))
					c[i] = a[i]
				if c[i + 1] - a[i + 1] > 1e-3:
					out.append((*c[:i], a[i + 1], *c[i + 1:]))
					c[i + 1] = a[i + 1]
		left = out
	return left


def cut(b, clear=0.0, less=()):
	if not square_on():
		return [b]
	back = AT.inverted()
	return minus(b, [tuple(v + (clear if i % 2 else -clear) for i, v in enumerate(moved(a, back))) for a in AIR] + [moved(a, back) if less is CUT else a for a in less])


# --- the guns wait till all the walls stand: then each turns, or points higher, until its barrels are clear of them, or is left out where it has no room
waiting, heavy_, turret_, flak_ = [], heavy, turret, flak


def heavy(x, y, z, s, a=0.0, guns=2, up=20):
	waiting.append((AT.copy(), s * 0.68, s * 0.8, s * 3.7, (x, y, z), a, up, lambda a, up: heavy_(x, y, z, s, a, guns, up)))


def turret(x, y, z, r, turn=FRONT, drum=1.0, guns=2, name="Turret"):
	waiting.append((AT.copy(), r * (drum + 0.3), r, r * 2.6, (x, y, z), turn.to_euler().z, 0, lambda a, up: turret_(x, y, z, r, Matrix.Rotation(a, 4, "Z"), drum, guns, name)))


def flak(x, y, z, s=3.0, a=0.0, up=50, guns=2):
	waiting.append((AT.copy(), s * 1.2, 0, s * 3.2, (x, y, z), a, up, lambda a, up: flak_(x, y, z, s, a, up, guns)))


def arm():
	global AT
	import numpy as np
	walls = []

	def collect(it):
		if "kids" in it:
			for k in it["kids"]:
				collect(k)
		elif max(it["size"]) > 12 and min(it["size"]) > 2.5 and it["name"] != "Hit":
			walls.append(it)
	collect(model)
	back = np.array([np.array(p["cf"].inverted()) for p in walls])
	half = np.array([p["size"][:] for p in walls]) / 2
	corner_ = np.array([p["kind"] == "CornerWedge" for p in walls])  # these fill a third of their box: tall at +X -Z
	middle, reach = np.array([p["cf"].translation[:] for p in walls]), np.linalg.norm(half, axis=1)

	def buried(points):
		q = np.array([(TO_ROBLOX @ AT @ p)[:] for p in points])
		own = np.einsum("nij,kj->nki", back[by, :3, :3], q) + back[by, None, :3, 3]
		u = own / half[by, None, :]
		return bool(((np.abs(u) < 1).all(2) & (~corner_[by, None] | (u[..., 1] < u[..., 0]) & (u[..., 1] < -u[..., 2]))).any())
	left_out = turned_ = 0
	for AT, lift, near, far, at, a, up, make in waiting:
		by = np.linalg.norm(middle - np.array((TO_ROBLOX @ AT @ V(at))[:]), axis=1) < reach + far * 1.5 + lift  # the walls it could touch
		for da, dup in sorted(((da, dup) for da in (0, 0.3, -0.3, 0.6, -0.6, 1, -1, 1.5, -1.5, 2.1, -2.1, math.pi) for dup in ((0, 12, 25, 40) if up else (0,))), key=lambda v: abs(v[0]) * 40 + v[1]):
			f = Matrix.Translation(V(at) + V((0, 0, lift))) @ Matrix.Rotation(a + da, 4, "Z") @ Matrix.Rotation(-math.radians(min(up + dup, 70)), 4, "X")
			side = near * 0.55
			if not buried([f @ V((e * side, -(near + (far - near) * t / 6), 0)) for e in (-1, 0, 1) for t in range(7)] + [V(at) + V((0, 0, lift * 1.4))]):
				make(a + da, min(up + dup, 70))
				turned_ += bool(da or dup)
				break
		else:
			left_out += 1
	AT = Matrix()
	print("guns:", len(waiting) - left_out, "stand,", turned_, "of them turned to be clear of the walls,", left_out, "left out")


# --- the slabs
SIDES = ("front", "right", "back", "left")


def across(b, side, z):  # how wide a block's side is at height z
	t = (z - b[0]) / (b[2] - b[0])
	i = 0 if side in ("front", "back") else 2
	return sum(k * (r[i + 1] - r[i]) for k, r in ((1 - t, b[1]), (t, b[3])))


def strip(b, side, u, za, zb, wide, deep, mat, name="Flute"):  # an upright bar on a leaning wall, from za to zb
	z0, z1 = V(face(b, side, u, za).translation), V(face(b, side, u, zb).translation)
	turn = {"front": FRONT, "right": RIGHT, "back": BACK, "left": LEFT}[side]
	up = (z1 - z0).normalized()
	out = (turn @ V((0, -1, 0)))
	out = (out - up * out.dot(up)).normalized()
	f = Matrix.Translation((z0 + z1) / 2) @ Matrix((out.cross(up) * -1, -out, up)).transposed().to_4x4()
	box(name, (0, 0, 0), (wide, deep * 2, (z1 - z0).length), mat, f, 0)


def flutes(b, side, u0, u1, za, zb):  # a sunk-looking field of upright ribs, as on the reference's two great slabs
	wide = across(b, side, zb) * (u1 - u0)
	n = max(4, round(wide / 7))
	for i in range(n):
		strip(b, side, u0 + (u1 - u0) * (i + 0.5) / n, za, zb, wide / n * 0.5, 1.8, PALE)
	m = (u0 + u1) / 2
	strip(b, side, m, za, zb, wide, 0.4, SEAM, "Flute back")
	for z in (za, zb):
		w = across(b, side, z) * (u1 - u0)
		box("Flute sill", (0, 0, 0), (w + 5, 5, 3), DARK, face(b, side, m, z), 0)


def teeth(b, side, z=None, u0=0.06, u1=0.94, gap=9, size=(3.4, 4.6)):  # a row of small dark notches under a roof
	z = b[2] - 6 if z is None else z
	n = max(2, round(across(b, side, z) * (u1 - u0) / gap))
	for i in range(n):
		box("Notch", (0, 0, 0), (size[0], 0.8, size[1]), HOLE, face(b, side, u0 + (u1 - u0) * (i + 0.5) / n, z), 0)


def ports(b, side, z, cols=3, rows=4, r=3.6, step=12):  # the reference's grid of round holes
	for i in range(cols):
		for j in range(rows):
			f = face(b, side, 0.5 + (i - (cols - 1) / 2) * step / across(b, side, z - j * step), z - j * step) @ Matrix.Rotation(math.pi / 2, 4, "X")
			turned("Port rim", [(r * 1.35, 0), (r * 1.35, 1.2)], DARK, f, 14), turned("Port", [(r, 1), (r, 1.6)], HOLE, f, 14)


def lights(b, side, z, n, u0=0.12, u1=0.88):
	slits(b, side, z, [u0 + (u1 - u0) * (i + 0.5) / n for i in range(n)], (5, 2))


def seams(b, step=46, sides=(), start=None):  # the joints of its concrete, all round it; sides: only on those, as strips, for a hollow block
	z0, low, z1, high = b
	z = start or z0 + step
	while z < z1 - step * 0.4:
		t = (z - z0) / (z1 - z0)
		r = [a + (c - a) * t for a, c in zip(low, high)]
		if sides:
			for side in sides:
				box("Seam", (0, 0, 0), (across(b, side, z) + 0.7, 0.7, 0.8), SEAM, face(b, side, 0.5, z), 0)
		else:
			box("Seam", ((r[0] + r[1]) / 2, (r[2] + r[3]) / 2, z), (r[1] - r[0] + 0.7, r[3] - r[2] + 0.7, 0.8), SEAM, bevel=0)
		z += step


def edge(b, way=0):  # a parapet round its roof; way: how wide a gap in the middle of its back
	x0, x1, y0, y1 = (v + s for v, s in zip(b[3], (1, -1, 1, -1)))
	for p, q in (((x0, y0), (x1, y0)), ((x1, y0), (x1, y1)), ((x1, y1), (x0, y1)), ((x0, y1), (x0, y0))):
		if way and p[1] == q[1] == y1:
			fence((x1, y1), (way / 2, y1), b[2]), fence((-way / 2, y1), (x0, y1), b[2])
		else:
			fence(p, q, b[2])


def slab_(w, d, z0, z1, lean=0.17, mat=None, name="Bastion", lip=3.0, way=0):  # a plain leaning slab about the middle, w and d at its foot
	e = min(lean * (z1 - z0), min(w, d) * 0.36)
	b = block(name, z0, (-w / 2, w / 2, -d / 2, d / 2), z1, (e - w / 2, w / 2 - e, e - d / 2, d / 2 - e), mat or rnd.choice((WALL, PALE, PALE)), lip)
	seams(b), edge(b, way)
	for side in SIDES:
		teeth(b, side)
	return b


def chimney(x, y, z, h, w):  # the reference's thin leaning spires
	with put(x, y):
		b = block("Keep", z - 2, (-w / 2, w / 2, -w / 2, w / 2), z + h, (-w / 4, w / 4, -w / 4, w / 4), PALE, 1.2)
		teeth(b, "front", z + h - 5, 0.1, 0.9, 4, (1.8, 3))


def hood(b, side, u, z0, z1, w, out=16):  # a box with a sloping top hung on a slab, as low on the reference's front one
	f = face(b, side, u, z0)
	back = V(face(b, side, u, z1).translation - f.translation).xy.length + 2
	h = z1 - z0
	prism("Bastion", 0, (-w / 2, w / 2, -out, 10), h * 0.42, (-w / 2, w / 2, -out, 10), PALE, f, 0)
	prism("Bastion", h * 0.42, (-w / 2, w / 2, -out, back), h, (-w * 0.44, w * 0.44, -out * 0.1, back), PALE, f, 0)
	box("Hood sill", (0, -out / 2 + 3, -1), (w + 3, out + 6, 3), DARK, f, 0)
	for i in range(int(w / 9)):
		box("Notch", (-w / 2 + (i + 0.5) * w / int(w / 9), -out, h * 0.2), (4.6, 0.8, 2.4), GLOW if i % 3 else HOLE, f, 0)


def dressed(w, d, z0, z1, kind, lean=0.17, sides=("front", "left", "right")):  # a slab with one of the reference's fronts
	b = slab_(w, d, z0, z1, lean)
	h = z1 - z0
	for side in sides:
		wide = across(b, side, z1)
		if kind == 0:
			flutes(b, side, 0.14, 0.86, z0 + h * 0.3, z1 - h * 0.16)
		elif kind == 1 and wide > 34:
			ports(b, side, z1 - 20, 3, 3 if h > 80 else 2, min(3.6, wide / 14), min(12, wide / 4.5))
		elif kind == 2:
			hood(b, side, 0.5, z0 + h * 0.34, z0 + h * 0.62, wide * 0.7)
		elif kind == 3:
			flutes(b, side, 0.08, 0.5, z0 + h * 0.2, z1 - h * 0.3)
		lights(b, side, z1 - 14, max(2, int(wide / 13))) if kind != 1 else None
		if h > 90:
			lights(b, side, z0 + h * 0.22, max(2, int(wide / 16)))
	return b


# --- the star's walls
WALL_TOP, SLOPE = 130, 0.17


def rampart(p, q, top, clear=(16, 16), ways=()):  # a sloping wall from p to q, seen with p on the left, reinforced by buttresses all along it but clear of its ends. ways: where bridges come in
	p, q = V((*p, 0)), V((*q, 0))
	way = q - p
	with put(*(p + q).xy / 2, math.atan2(way.y, way.x)):
		w = way.length / 2
		b = block("Bastion", 0, (-w, w, -SLOPE * top, 14), top + 0.1, (-w, w, 0, 14), WALL, 4)
		stops = [-w, *(x + e for x in ways for e in (-17, 17)), w]
		for x0, x1 in zip(stops[::2], stops[1::2]):
			fence((x0, 1.4), (x1, 1.4), top)
		teeth(b, "front", top - 9, 0.02, 0.98, 10, (4, 5))
		for z in range(40, int(top) - 20, 40):
			box("Seam", (0, -SLOPE * (top - z) + 1, z), (2 * w, 2.8, 0.8), SEAM, bevel=0)
		u0, u1 = clear[0] - w, w - clear[1]
		n = round((u1 - u0) / 56) if u1 - u0 > 26 else 0
		n = max(n, int(u1 - u0 > 26))
		for i in range(n):
			x = u0 + (u1 - u0) * (i + 0.5) / n
			c = block("Bastion", 0, (x - 13, x + 13, -SLOPE * top - 26, 4), top * 0.78, (x - 9, x + 9, -8, 4), PALE, 0)
			prism("Buttress cap", top * 0.78, (x - 10, x + 10, -10, 4), top * 0.78 + 8, (x - 10, x + 10, -2, 4), DARK, None, 0)
			box("Slit frame", (0, 0, 0), (4, 1, 13), DARK, face(c, "front", 0.5, top * 0.55), 0), box("Slit", (0, -0.3, 0), (2.4, 1, 11), GLOW, face(c, "front", 0.5, top * 0.55), 0)
			if i:
				m = x - (u1 - u0) / n / 2
				lights(b, "front", top - 24, 2, 0.5 + (m - 8) / (2 * w), 0.5 + (m + 8) / (2 * w))


def corner(x, y, a, top, half, gun="heavy", s=20):  # a leaning tower over a corner of the star: it hides where two sloping walls part
	with put(x, y, a):
		b = slab_(2 * half + 2 * SLOPE * top, 2 * half + 2 * SLOPE * top, 0, top, SLOPE, PALE)
		for side in ("front", "left", "right"):
			lights(b, side, top - 18, 3)
		strip(b, "front", 0.5, top * 0.15, top * 0.72, half * 0.5, 2, SEAM)
		if gun == "heavy":
			heavy(0, 0, top, s, 0, 2, rnd.uniform(12, 28))
		elif gun:
			turret(0, 0, top, s, drum=0.5)


def star_():
	half, in_, out, tip, foot, point = 415, 275, 515, 560, 112, 545
	m = (in_ + out) / 2
	for z0, z1, mat in ((WALL_TOP - 8, WALL_TOP - 1, WALL), (WALL_TOP - 1, WALL_TOP, DARK)):
		box("Floor", (0, 0, (z0 + z1) / 2), (2 * half, 2 * half, z1 - z0), mat, bevel=0, solid=True)
	for i in range(4):
		with put(0, 0, i * math.pi / 2):
			for z0, z1, mat in ((WALL_TOP - 8, WALL_TOP - 1, WALL), (WALL_TOP - 1, WALL_TOP - 0.02, DARK)):
				tri((m, -m), (tip, -tip), (in_, -out), z1, z0, mat), tri((m, -m), (tip, -tip), (out, -in_), z1, z0, mat), tri((in_, -in_), (in_, -out), (out, -in_), z1 - 0.03, z0, mat)
			near = lambda a, b, by: tuple(V(a).lerp(V(b), by / (V(b) - V(a)).length))  # the towers cover the last of a wall
			s1, s2, peak = (in_, -out), (out, -in_), (tip, -tip)
			rampart(near(s1, peak, 20), near(peak, s1, 26), WALL_TOP, (46, 48)), rampart(near(peak, s2, 26), near(s2, peak, 20), WALL_TOP, (48, 46))
			rampart((in_, -half), near(s1, (in_, -half), 20), WALL_TOP, (20, 50)), rampart(near(s2, (half, -in_), 20), (half, -in_), WALL_TOP, (50, 20))
			corner(tip - 12, 12 - tip, math.pi / 4, 185, 30, "heavy", 24)
			corner(in_ + 6, 8 - out, 0.2, 164, 22, "dome", 17), corner(out - 8, -in_ - 6, math.pi / 2 - 0.2, 164, 22, "dome", 17)
			stand(428, -428, WALL_TOP + 62, 48, WALL_TOP - 1, "heavy", math.pi / 4 + (0.2, -0.15, 0.1, -0.2)[i], 24, 3, "corbel", True)
			for x, y, a in ((340, -455, 0.1), (455, -340, 1.45)):
				for k in (-1, 1):
					flak(x + k * 13 * math.cos(a), y + k * 13 * math.sin(a), WALL_TOP, 7, a, 55)
			if i:  # a lower point before each side but the front, whose place the gate has
				low = 92
				for s in (-1, 1):
					tri((0, -half), (s * foot, -half), (0, -point), low, 0)
					a, b = (s * foot, -half), (0, -point)
					b = near(b, a, 18)
					rampart(*((a, b) if s < 0 else (b, a)), low, (16, 40) if s < 0 else (40, 16))
				rampart((-in_, -half), (in_, -half), WALL_TOP, ways=(-217, 217))
				corner(0, 14 - point, 0, 124, 20, "dome", 16)
				stand(0, -half - 34, low + 44, 32, low - 1, "heavy", 0, 26, 3, "band", True)
			else:
				rampart((-in_, -half), (-150, -half), WALL_TOP, ways=(-4.5,)), rampart((150, -half), (in_, -half), WALL_TOP, ways=(4.5,))
			for s in (-1, 1):
				outwork(s * 217, -half)


def outwork(x, wall):  # a tower standing off the star, and the bridge to it. The bridge is one Model, so it can be cut and the tower left alone
	y, top = -628, 126  # where it stands, how high the bridge meets it
	with put(x, y):
		b = slab_(112, 104, 0, top + 5, 0.13, PALE, way=30)
		for side in SIDES:
			strip(b, side, 0.5, 8, top * 0.6, 26, 4, WALL, "Buttress")
			for u in (0.14, 0.86):
				strip(b, side, u, 1, top * 0.8, 12, 6, WALL, "Buttress")
			lights(b, side, top - 14, 4)
		c = slab_(64, 58, top + 4, 196, 0.12, WALL)
		for side in ("front", "left", "right"):
			ports(c, side, 182, 3, 3, 3, 11)
		box("Doorway", (0, 26, top + 17), (17, 4, 23), HOLE, bevel=0)
		stand(0, 0, 214, 20, 195, "heavy", rnd.uniform(-0.5, 0.5), rnd.uniform(14, 30), 2, "band", False)
		for e in (-1, 1):
			turret(e * 31, -27, top + 5, 8, drum=0.6)
	y0, y1 = y + 34, wall + 6
	long = y1 - y0
	with put(x, (y0 + y1) / 2), within("Bridge"):
		box("Bridge deck", (0, 0, top + 1), (34, long, 6), WALL, bevel=0, solid=True)
		box("Bridge road", (0, 0, top + 4.2), (28, long, 0.6), DARK, bevel=0)
		for s in (-1, 1):
			box("Bridge kerb", (s * 16, 0, top + 6), (2.4, long, 5), PALE, bevel=0, solid=True)
			at = lambda t, lift: V((s * 16, long * (t - 0.5), top - 2 - lift * (10 + 26 * (2 * t - 1) ** 2)))  # deep at its ends, shallow in the middle
			n = 8
			for i in range(n):
				beam("Bridge truss", at(i / n, 1), at((i + 1) / n, 1), 3, STEEL), beam("Bridge truss", at((i + i % 2) / n, 0), at((i + 1 - i % 2) / n, 1), 2, STEEL)
				beam("Bridge truss", at(i / n, 0), at(i / n, 1), 2, STEEL)
			for e in (-1, 1):
				box("Bridge pylon", (s * 18, e * (long / 2 - 4), top + 14), (6, 8, 24), PALE, bevel=0)
				box("Bridge lamp", (s * 18, e * (long / 2 - 4), top + 27), (3, 3, 3), GLOW, bevel=0)


# --- the gate
GATE = -452  # where its face stands


def ball(name, at, r, mat, frame):
	n, m = 20, 12
	vs = [(r * math.sin(j * math.pi / m) * math.cos(i * math.tau / n), r * math.sin(j * math.pi / m) * math.sin(i * math.tau / n), -r * math.cos(j * math.pi / m)) for j in range(1, m) for i in range(n)]
	fs = [tuple(range(n)), tuple(range(len(vs) - n, len(vs)))] + [(j * n + i, j * n + (i + 1) % n, (j + 1) * n + (i + 1) % n, (j + 1) * n + i) for j in range(m - 2) for i in range(n)]
	f = frame @ Matrix.Translation(at)
	add(name, vs, fs, mat, f), roblox(name, f, (2 * r,) * 3, mat, "Ball")


def tapered(name, rings, mat, frame, around=20):  # turned(), whose parts remember how they narrow: the export draws them smooth, not as steps
	n = len(inside[-1]["kids"])
	turned(name, rings, mat, frame, around)
	lean = [math.atan2(a - b, z - y) for (a, y), (b, z) in zip(rings, rings[1:])]  # how far each side looks up
	at = [lean[0], *((v + w) / 2 for v, w in zip(lean, lean[1:])), lean[-1]]
	for i, p in enumerate(inside[-1]["kids"][n:]):  # one to each pair of rings
		a, b = rings[i][0], rings[i + 1][0]
		p["cone"] = (2 * a / (a + b), 2 * b / (a + b), at[i], at[i + 1])


def dome(r, z, high, n=8):  # half a ball's rings, from z up
	return [(r * math.cos(t), z + high * math.sin(t)) for t in (i / n * math.radians(88) for i in range(n + 1))]


def limb(a, b, r0, r1, mat, frame):
	a, b = V(a), V(b)
	f = frame @ Matrix.Translation(a) @ (b - a).to_track_quat("Z", "Y").to_matrix().to_4x4()
	tapered("Statue limb", [(r0, 0), (r1, (b - a).length)], mat, f, 14)


def kneeling_ant(side):  # stone, in the ant's own measures (put() scales it): on one knee under its pillar, its upper hands up to it, the lower ones on its knees
	f = Matrix()
	with within("Kneeling ant"):
		c = PALE
		tapered("Statue body", [(0.3, 0), (0.47, 0.2), (0.54, 0.55), (0.55, 0.9), (0.46, 1.3), (0.3, 1.55)], c, f @ Matrix.Translation((0, 0.12, 0.85)) @ Matrix.Rotation(0.16, 4, "X"), 20)
		ball("Statue abdomen", (0, 0.45, 0.95), 0.52, c, f)
		tapered("Statue belt", [(0.57, 0), (0.57, 0.14)], STONE2, f @ Matrix.Translation((0, 0.08, 1.2)) @ Matrix.Rotation(0.16, 4, "X"), 20)
		head = f @ Matrix.Translation((0, -0.72, 2.28)) @ Matrix.Rotation(0.3, 4, "X")  # bowed
		ball("Statue head", (0, 0, 0), 0.56, c, head)
		tapered("Statue helmet", [(0.76, 0.1)] + dome(0.76, 0.17, 0.53), STONE2, head @ Matrix.Rotation(-0.1, 4, "X"), 22)
		for s in (-1, 1):
			ball("Statue eye", (s * 0.27, -0.4, -0.02), 0.26, PALE, head), tapered("Statue lid", dome(0.285, 0, 0.28), STONE2, head @ Matrix.Translation((s * 0.27, -0.4, 0.02)) @ Matrix.Rotation(0.12, 4, "X"), 18), ball("Statue pupil", (s * 0.27, -0.63, -0.04), 0.07, SEAM, head)
			for (p, q), r in zip((((0.2, -0.1, 0.55), (0.3, -0.28, 0.95)), ((0.3, -0.28, 0.95), (0.5, -0.62, 1.22))), (0.07, 0.05)):
				limb((s * p[0], *p[1:]), (s * q[0], *q[1:]), r, r - 0.025, c, head)
			limb((s * 0.42, 0.05, 2.1), (s * 1.12, -0.12, 2.35), 0.2, 0.16, c, f), ball("Statue elbow", (s * 1.12, -0.12, 2.35), 0.17, c, f)
			limb((s * 1.12, -0.12, 2.35), (s * 0.95, 0.1, 3.1), 0.16, 0.12, c, f), ball("Statue shoulder", (s * 0.46, 0.05, 2.1), 0.3, STONE2, f)
			ball("Statue hand", (s * 0.93, 0.1, 3.15), 0.17, c, f)
			for k in (-1, 0, 1):
				limb((s * 0.93, 0.1 + k * 0.1, 3.2), (s * 0.86, 0.1 + k * 0.2, 3.5), 0.065, 0.045, c, f)
			elbow, hand = (s * 0.98, -0.3, 1.45), (s * 0.42, -0.85, 1.22) if s == side else (s * 0.45, -0.35, 0.72)
			limb((s * 0.45, 0, 1.72), elbow, 0.16, 0.13, c, f), ball("Statue elbow", elbow, 0.14, c, f), limb(elbow, hand, 0.13, 0.1, c, f), ball("Statue hand", hand, 0.17, c, f)
		for joints in (((0.24, 0.1, 0.95), (0.42, -0.85, 0.98), (0.42, -0.72, 0.14), (0.42, -1.12, 0.1)), ((-0.24, 0.1, 0.95), (-0.42, -0.36, 0.24), (-0.42, 0.62, 0.2), (-0.42, 0.78, 0.08))):
			hip, knee, ankle, toe = ((side * p[0], *p[1:]) for p in joints)
			limb(hip, knee, 0.27, 0.21, c, f), ball("Statue knee", knee, 0.23, STONE2, f), limb(knee, ankle, 0.2, 0.15, c, f), limb(ankle, toe, 0.2, 0.17, STONE2, f)


def ring(R, r, mat, frame):  # a wheel's rim
	n, m = 28, 8
	add("Door wheel", [((R + r * math.cos(j * math.tau / m)) * math.cos(i * math.tau / n), (R + r * math.cos(j * math.tau / m)) * math.sin(i * math.tau / n), r * math.sin(j * math.tau / m)) for i in range(n) for j in range(m)],
		[(i * m + j, (i + 1) % n * m + j, (i + 1) % n * m + (j + 1) % m, i * m + (j + 1) % m) for i in range(n) for j in range(m)], mat, frame)
	for i in range(12):
		roblox("Door wheel", frame @ Matrix.Rotation(i * math.tau / 12, 4, "Z") @ Matrix.Translation((R, 0, 0)), (2 * r, R * 0.58, 2 * r), mat, turn=Matrix())


LEAF_WIDE, LEAF_TALL, GEAR = 39, 83, 2.55  # a leaf of the gate; how many times the fortress's vault its gear is


def leaf(s):  # one leaf of the double door, hinged at its outer edge (s: -1 the left, 1 the right), with a vault's gear, wheel and pins in its middle
	global LEAF
	LEAF = "Leaf left" if s < 0 else "Leaf right"
	w, h, mid = LEAF_WIDE, LEAF_TALL, s * LEAF_WIDE / 2
	with within("Vault Door", tags="VaultDoor"):  # VaultDoor.client.luau swings it about its Pivot: the right one's is upside down, so it turns the other way
		roblox("Pivot", Matrix.Translation((s * w, GATE - 1, 1 + h / 2)), (0.5, 0.5, 0.5), GUN, turn=UPRIGHT @ (Matrix.Rotation(math.pi, 4, "X") if s > 0 else Matrix()))["clear"] = 1
		box("Door leaf", (mid, GATE - 1, 1 + h / 2), (w - 0.1, 6, h - 0.5), STEEL, bevel=0)
		for x in (s * 1.75, s * (w - 1.9)):
			box("Leaf stile", (x, GATE - 4.6, 1 + h / 2), (3.4, 1.4, h - 0.6), DARK, bevel=0)
		for z in (3.4, h - 1.6, 17, h - 15):
			box("Leaf rail", (mid, GATE - 4.6, z), (w - 7.2, 1.4, 4), DARK, bevel=0)
		for z in (10, h - 8):
			for x in (0.3, 0.7):
				box("Leaf panel", (s * w * x, GATE - 4.3, z), (12, 1, 7), DARK, bevel=0)
		for z in (12, 1 + h / 2, h - 10):
			turned("Hinge", [(1.8, -5), (1.8, 5)], GUN, Matrix.Translation((s * (w + 0.4), GATE - 5, z)), 12)
		flat = Matrix.Translation((mid, GATE - 4, 1 + h / 2)) @ Matrix.Scale(GEAR, 4) @ Matrix.Rotation(math.pi / 2, 4, "X")
		turned("Door", [(5.3, -0.4), (5.3, 1), (6.1, 1.35), (6.1, 2.3), (5.5, 2.7)], DARK, flat, 32), turned("Door face", [(4.7, 2.6), (4.7, 3.0), (4.3, 3.2)], STEEL, flat, 32)
		for i in range(12):
			box("Cog", (0, 6.2, 1.85), (1.5, 1.3, 1), DARK, flat @ Matrix.Rotation(i * math.tau / 12, 4, "Z"), 0)
		for i in range(8):
			turned("Door bolt", [(0.3, 2.9), (0.3, 3.3)], BRASS, flat @ Matrix.Rotation(i * math.tau / 8, 4, "Z") @ Matrix.Translation((4.0, 0, 0)), 8)
		with within("Pins"):
			for i in range(8):
				turned("Pin", [(0.36, 4.8), (0.36, 7.4)], BRASS, flat @ Matrix.Rotation((i + 0.5) * math.tau / 8, 4, "Z") @ Matrix.Translation((0, 0, 2.75)) @ Matrix.Rotation(math.pi / 2, 4, "Y"), 10)
		with within("Wheel"):
			ring(2.5, 0.28, BRASS, flat @ Matrix.Translation((0, 0, 4.1)))
			for i in range(3):
				box("Door spoke", (0, 0, 4.1), (5, 0.4, 0.4), BRASS, flat @ Matrix.Rotation(i * math.pi / 3, 4, "Z"), 0)
			turned("Hub", [(0.9, 3), (0.9, 4.5)], BRASS, flat, 12)
		box("Leaf bar", (mid, GATE + 3, 1 + h / 2), (w - 4, 2.4, 6), DARK, bevel=0)  # its inner side
	LEAF = None


def double_door(deep):  # in a steel frame over a passage as wide and high as itself
	w, h = LEAF_WIDE, LEAF_TALL + 1
	for s in (-1, 1):
		box("Gate side", (s * (w + 60) / 2, (GATE + deep) / 2, 50), (60 - w, deep - GATE, 100), PALE, bevel=0, solid="FortRoom")
		box("Door frame", (s * (w + 5), GATE - 1.5, h / 2), (9, 7, h), DARK, bevel=0), box("Door frame edge", (s * (w + 11.5), GATE - 0.5, h / 2 + 3), (4, 5, h + 6), STEEL, bevel=0)
		box("Gate lamp", (s * (w + 16.5), GATE - 1, 62), (4.5, 4, 10), GLOW, bevel=0)
		for i in range(5):
			prism("Passage rib", 1, (s * w - 1.5, s * w + 1.5, GATE + 18 + i * 23, GATE + 24 + i * 23), h, (s * w - 1.5, s * w + 1.5, GATE + 18 + i * 23, GATE + 24 + i * 23), DARK, None, 0)
		leaf(s)
	box("Gate top", (0, (GATE + deep) / 2, (h + 100) / 2), (2 * w, deep - GATE, 100 - h), PALE, bevel=0, solid="FortRoom")
	box("Door frame", (0, GATE - 1.5, h + 4.5), (2 * w + 19, 7, 9), DARK, bevel=0), box("Gate rim", (0, GATE + 6, 97), (127, 24, 8), DARK, bevel=0)
	box("Floor", (0, (GATE - 8 + deep) / 2, 0.5), (2 * w, deep - GATE + 8, 1), DARK, bevel=0, solid="FortRoom")
	for i in range(3):
		lamp((0, GATE + 30 + i * 34, h - 0.6), (16, 3, 1.2), 90)


def the_gate():
	k, half, deep, top = 36, 60, -330, 204
	double_door(deep)
	t = 100
	for s in (-1, 1):  # the wall round the door
		r = lambda x: (min(s * half, s * x), max(s * half, s * x))
		block("Bastion", 0, (*r(186), GATE + 4, deep), t, (*r(176), GATE + 4, deep), WALL, 0)
	b = block("Gatehouse", t, (-176, 176, GATE + 4, deep), top, (-164, 164, GATE + 18, deep), WALL, 4)
	edge(b), teeth(b, "front", top - 10, 0.03, 0.97, 10, (4, 5)), flutes(b, "front", 0.36, 0.64, t + 16, top - 24)
	for u in (0.33, 0.67):
		strip(b, "front", u, t + 4, top - 4, 9, 6, PALE, "Rib")
	lights(b, "front", top - 40, 3, 0.02, 0.12), lights(b, "front", top - 40, 3, 0.88, 0.98)
	for x in (-60, -20, 20, 60):
		flak(x, GATE + 34, top, 7, 0, 38)
	for s in (-1, 1):
		x, y = s * 114, GATE - 28
		block("Bastion", 0, (x - 50, x + 50, GATE - 104, GATE + 6), 20, (x - 46, x + 46, GATE - 98, GATE + 6), PALE, 3)
		with put(x, GATE - 41, 0, 20, k):
			kneeling_ant(s)
		foot = 20 + 2.62 * k
		box("Capital", (x, y, foot + 3), (70, 66, 8), STONE2, bevel=0, solid=True)
		z = tower(x, y, 250, 31, foot + 6, "corbel", 0, True)
		heavy(x, y, z, 30, s * 0.12, 3, 16)
		with put(x, y - 36, 0, 226, 4):  # it hangs clear of the pillar's bands
			banner(0, 0, 0, 9.5, 21)


# --- the mountain
GRIDS = {}  # points all through each hall


def intruders(some):  # which of these pieces stand in a hall: (hall, its colour, its bounds, how much of the hall's air it takes)
	import numpy as np
	out = []
	for k, (x0, x1, y0, y1, z0, z1) in HALLS.items() if not GRIDS else ():
		GRIDS[k] = np.stack(np.meshgrid(np.arange(x0 + 1.5, x1 - 1, 3), np.arange(y0 + 1.5, y1 - 1, 3), np.arange(z0 + 1.5, z1 - 1, 3), indexing="ij"), -1).reshape(-1, 3)
	for vs, fs, mat in some:
		v = np.array(vs)
		lo, hi = v.min(0), v.max(0)
		for k, h in HALLS.items():
			if all(hi[i] > h[2 * i] + 1 and lo[i] < h[2 * i + 1] - 1 for i in range(3)):
				g = GRIDS[k]
				g = g[((g > lo) & (g < hi)).all(1)]
				bm = bmesh.new()  # its hull: a round tower's own faces go in and out
				bmesh.ops.convex_hull(bm, input=[bm.verts.new(q) for q in vs])
				middle = v.mean(0)
				for f in bm.faces:
					n, a = np.array(f.normal), np.array(f.verts[0].co)
					g = g[(g - a) @ n * (1 if (middle - a) @ n < 0 else -1) < 1e-4]
				bm.free()
				if len(g):
					out.append((k, mat.name, [round(float(q)) for q in (*lo, *hi)], len(g)))
	return out


@contextlib.contextmanager
def clear_of_halls():  # what's made in here is thrown away again if it stands in a hall, but the dice have fallen: the rest of the fort stays as it was picked
	kids, many, blocks = inside[-1]["kids"], {k: (len(a), len(b)) for k, (a, b) in heaps.items()}, (len(pieces), len(waiting), len(CUT))
	n = len(kids)
	yield
	if intruders(pieces[blocks[0]:]):
		for k, (a, b) in heaps.items():
			del a[many.get(k, (0, 0))[0]:], b[many.get(k, (0, 0))[1]:]
		del kids[n:], pieces[blocks[0]:], waiting[blocks[1]:], CUT[blocks[2]:]


LEVELS = [(330, 130, 225), (246, 224, 322), (168, 321, 425)]  # half its width at the foot, from where, its roof


def mountain():
	for n, (half, z0, roof) in enumerate(LEVELS):
		h = half - 15
		if n == 0:
			b = block("Storey 0", z0, (-half, half, -half, half), roof, (-h, h, -h, h), WALL, 4)
			seams(b, sides=SIDES), edge(b)
			for side in SIDES:
				teeth(b, side, None, 0.02, 0.98, 12)
		else:  # its front stops at the great front slab's back, whose halls would have its walls in them; what shows beside that slab is blocks of their own
			back, right, left = (-84, 54, -178) if n == 1 else (-94, 38, None)
			b = block("Storey", z0, (-half, half, back, half), roof, (-h, h, back, h), WALL, 4)
			seams(b, sides=("left", "right", "back"))
			for side in ("left", "right", "back"):
				teeth(b, side, None, 0.02, 0.98, 12)
			fence((h - 1, back), (h - 1, h - 1), roof), fence((h - 1, h - 1), (1 - h, h - 1), roof), fence((1 - h, h - 1), (1 - h, back), roof)
			for inner, s in ((right, 1), (left, -1)):
				if inner is not None:
					span = lambda out: (inner, out) if s > 0 else (-out, inner)
					c = block("Storey", z0, (*span(half), -half, back + 0.1), roof, (*span(h), -h, back + 0.1), WALL, 4)
					seams(c, sides=("front", "right" if s > 0 else "left")), teeth(c, "front", None, 0.02, 0.98, 12), teeth(c, "right" if s > 0 else "left", None, 0.02, 0.98, 12)
					fence((c[3][0], 1 - h), (c[3][1], 1 - h), roof), fence((s * (h - 1), 1 - h), (s * (h - 1), back), roof)
		for i in range(4):
			with put(0, 0, i * math.pi / 2):
				u, end, k = -half * 0.94, half * 0.94, i + n
				while end - u > 30:
					w = min(rnd.uniform(62, 112) * (1, 0.9, 0.8)[n], end - u)
					w = end - u if end - u - w < 60 else w
					out = rnd.uniform(16, 46) * (1, 0.8, 0.7)[n]
					top = roof + rnd.uniform(-34, 62)
					middle = u + w / 2
					if not (i == 0 and abs(middle) < (150, 130, 200)[n]):  # the front's middle is laid out by hand
						with put(middle, -half - out + 45), clear_of_halls():
							c = dressed(w, 90, z0, top, k % 5)
							tx, ty = (c[3][0] + c[3][1]) / 2, (c[3][2] + c[3][3]) / 2
							room = min(c[3][1] - c[3][0], c[3][3] - c[3][2]) / 2
							if k % 4 == 0:
								heavy(tx, ty, top, min(room * 0.62, 19), rnd.uniform(-0.4, 0.4), rnd.choice((2, 3)), rnd.uniform(12, 34))
							elif k % 4 == 1:
								for e in (-1, 1):
									turret(tx + e * room * 0.6, ty - 4, top, min(room * 0.42, 9), drum=0.6)
							elif k % 4 == 2:
								with put(tx, ty):
									slab_(room * 1.3, room * 1.2, top - 1, top + rnd.uniform(24, 46), 0.15, PALE)
							else:
								chimney(tx - room * 0.4, ty, top, rnd.uniform(34, 60), 12), flak(tx + room * 0.4, ty, top, 6, rnd.uniform(-0.4, 0.4))
					u += w
					if u < end - 40:
						if not (i == 0 and abs(u) < (170, 140, 210)[n]) and k % 2:
							r = rnd.uniform(17, 25) * (1, 0.9, 0.8)[n]
							stand(u, -half - 14, max(roof, top) + rnd.uniform(6, 34), r, z0, "heavy" if k % 4 == 1 else "dome", rnd.uniform(-0.3, 0.3), rnd.uniform(15, 35), 2, "corbel")
						k += 1
				with put(half - 26, 26 - half, math.pi / 4), clear_of_halls():  # its corners
					c = dressed(112 - n * 16, 112 - n * 16, z0, roof + (46, 34, 22)[n], (i + n) % 4)
					heavy(0, 0, c[2], 24 - n * 4, 0, (2, 3)[(i + n) % 2], 22)


def colonnade():  # a deck on a row of pillars along the foot of the mountain's front and sides, as at the foot of the reference's
	for a, long in ((0, 300), (math.pi / 2, 230), (-math.pi / 2, 230)):
		with put(0, 0, a):
			for s in (-1, 1):  # the front's two halves end at the gatehouse
				near = 168 if a == 0 else 0
				x, w = s * (near + long) / 2, long - near
				box("Deck", (x, -354, 168), (w, 52, 7), PALE, bevel=0, solid=True), box("Deck rim", (x, -380, 168), (w + 1, 2, 4), DARK, bevel=0)
				box("Deck shade", (x, -338, 147), (w - 4, 8, 34), HOLE, bevel=0), fence((x - w / 2, -378), (x + w / 2, -378), 171.5)
			n = round(2 * long / 25)
			for i in range(n + 1):
				x = long * (2 * i / n - 1) * 0.985
				if a == 0 and abs(x) < 192:
					continue  # the gatehouse, and its doors
				block("Pier", 129, (x - 5, x + 5, -379, -345), 165, (x - 3.4, x + 3.4, -375, -345), PALE, 0)


def stacked(name, z0, low, z1, high, floors, lip):  # one leaning slab made of several, each as high as a floor: a hall can only be as wide as its slab's roof
	at = lambda z: tuple(a + (b - a) * (z - z0) / (z1 - z0) for a, b in zip(low, high))
	for i, (a, b) in enumerate(zip(floors, floors[1:]), 1):
		block(f"{name} {i}", a, at(a), b, at(b), PALE, lip if b == z1 else 0)
	return z0, low, z1, high


def monoliths():  # the reference's skyline, from its front left: laid out by hand
	with put(38, 34):  # the great tower
		b = stacked("Great tower", 300, (-128, 128, -108, 108), 846, (-60, 60, -50, 50), (424, 530, 635, 740, 846), 5)
		seams(b, 64, SIDES, 428 + 64), edge(b)
		for side in SIDES:
			flutes(b, side, 0.12, 0.88, 520, 822), teeth(b, side, 836, 0.05, 0.95, 8), lights(b, side, 505, 9)
			for u in (0.03, 0.97):
				strip(b, side, u, 430, 840, 7, 4, WALL, "Rib")
		mast(-6, 28, 846, 52, 14), flak(-34, -26, 846, 8, -0.3, 60), flak(-34, 22, 846, 8, -2.4, 60), turret(8, -24, 846, 11, drum=0.6)
	with put(-62, -176):  # the slab before it
		b = stacked("Front slab", 150, (-142, 142, -112, 112), 636, (-72, 72, -46, 60), (224, 322, 425, 530, 636), 5)
		seams(b, 64, ("front", "left", "right"), 278), seams(b, 64, ("back",), 470), edge(b)
		flutes(b, "front", 0.05, 0.52, 268, 462), teeth(b, "front", 622, 0.3, 0.7, 6, (3, 9)), lights(b, "front", 500, 8), hood(b, "front", 0.77, 304, 380, 98, 22)
		for side in ("left", "right"):
			flutes(b, side, 0.2, 0.8, 380, 590), lights(b, side, 350, 8)
		box("Base sill", (0, -106, 250), (256, 30, 4), DARK, bevel=0), teeth(b, "front", 243, 0.04, 0.96, 9, (4, 6))
		for x in (-52, 52):
			prism("Rib", 172, (x - 13, x + 13, -128, -80), 250, (x - 9, x + 9, -104, -80), PALE, None, 0)
		heavy(-26, 0, 636, 23, -0.4, 3, 30), turret(-50, 42, 636, 13, drum=0.6), flak(6, 44, 636, 8, 0.9)
	with put(-226, -96):  # the carved one behind its left shoulder
		b = dressed(150, 140, 224, 486, 1)
		heavy(0, 0, 486, 24, -0.6, 2, 24)
	chimney(-92, 40, 424, 262, 62)
	with put(176, 50):  # the dark ones on its right
		b = dressed(150, 160, 321, 600, 3, 0.15)
		heavy(0, 0, 600, 25, 0.8, 3, 28)
	with put(222, -78):
		dressed(112, 120, 224, 452, 0), chimney(0, 0, 450, 74, 26)
	with put(128, -196):
		dressed(118, 128, 224, 416, 2), turret(-16, -12, 416, 12, drum=0.6), turret(16, -12, 416, 12, drum=0.6)
	with put(6, 186, math.pi):
		b = dressed(210, 130, 224, 560, 3, 0.16), stand(0, 0, 584, 26, 559, "heavy", 0, 25, 3, "corbel", False)
	stand(-196, 90, 540, 30, 322, "heavy", -1.3, 30, 2, "corbel"), stand(96, -112, 520, 27, 322, "heavy", 0.5, 32, 2, "corbel"), stand(210, 176, 500, 28, 322, "heavy", 2.2, 28, 2, "corbel"), stand(-150, 190, 470, 24, 322, "dome", -2.5, crown="corbel")
	crane(-172, -66, 484, 9, -0.9, 42), crane(196, 84, 598, 9, 1.4, 44)
	# out on the arrowheads: the thin spire on the left, the hooded tower and its row of chimneys on the right
	for x, y in ((-330, -350), (330, 350)):
		with put(x, y):
			slab_(76, 76, WALL_TOP - 1, 196, 0.16)
			b = block("Keep", 195, (-19, 19, -19, 19), 420, (-9, 9, -9, 9), PALE, 2)
			lights(b, "front", 398, 1), teeth(b, "front", 412, 0.1, 0.9, 5, (2, 4)), seams(b)
	for x, y in ((345, -345), (-345, 345)):
		with put(x, y, 0 if y < 0 else math.pi):
			b = slab_(104, 104, WALL_TOP - 1, 276, 0.2)
			teeth(b, "front", 262, 0.2, 0.8, 9, (5, 8)), prism("Buttress", WALL_TOP, (-24, 24, -72, 0), 214, (-15, 15, -34, 0), WALL, None, 0)
			c = block("Keep", 275, (-26, 26, -26, 26), 292, (-40, 40, -40, 40), WALL, 0)  # the hood: wide in the middle, narrow over it
			c = block("Keep", 291.9, (-40, 40, -40, 40), 326, (-24, 24, -24, 24), PALE, 3)
			for side in SIDES:
				teeth(c, side, 314, 0.2, 0.8, 5, (2.6, 6))
			for i in range(4):
				chimney(-70 - i * 24, 22 + i * 4, WALL_TOP, 118 - i * 16, 24)
	for i in range(4):  # the small houses in the yard under the walls
		with put(0, 0, i * math.pi / 2):
			for s in (-1, 1) if i else ():
				with put(s * 130, -398):
					b = slab_(46, 24, WALL_TOP - 0.5, WALL_TOP + 24, 0.15)
					lights(b, "front", WALL_TOP + 12, 3)


# --- the inside. An ant is 3.6 studs to the top of its head: these halls are for whole blocks of them, and for Lobby Beasts
def pillar(x, y, z0, z1, a, b):  # a leaning pillar, a half wide at its foot and b at its head
	busy(x, y, 2 * a + 2.4, 2 * a + 2.4, z0)
	prism("Pillar", z0, (x - a, x + a, y - a, y + a), z1, (x - b, x + b, y - b, y + b), PALE, None, 0, "FortRoom")
	for z, w in ((z0 + 1.5, a + 1.2), (z1 - 2, b + 2.4), (z0 + (z1 - z0) * 0.62, (a + b) / 2 + 0.4)):
		box("Pillar band", (x, y, z), (2 * w, 2 * w, 3), DARK, bevel=0)


def pillars(xs, ys, z0, z1, a, b, keep_off):
	for x in xs:
		for y in ys:
			if all(x + a <= x0 or x - a >= x1 or y + a <= y0 or y - a >= y1 for x0, x1, y0, y1 in keep_off):
				pillar(x, y, z0, z1, a, b)


def lamps(hall, step, reach):
	x0, x1, y0, y1, _, z = hall
	n, m = max(1, round((x1 - x0) / step)), max(1, round((y1 - y0) / step))
	for i in range(n):
		for j in range(m):
			lamp((x0 + (x1 - x0) * (i + 0.5) / n, y0 + (y1 - y0) * (j + 0.5) / m, z - 0.7), (step * 0.3, 2.6, 1.2), reach)


def wainscot(hall):  # ribs and a dark skirting on a hall's walls
	x0, x1, y0, y1, z0, z1 = hall
	for a, b, at, turned_ in ((x0, x1, y1, 0), (x0, x1, y0, 0), (y0, y1, x0, 1), (y0, y1, x1, 1)):
		n, inward = max(2, round((b - a) / 34)), 1 if at in (x0, y0) else -1
		for i in range(1, n):
			u = a + (b - a) * i / n
			x, y = (at + inward * 0.6, u) if turned_ else (u, at + inward * 0.6)
			if all(x < p[0] - 3 or x > p[1] + 3 or y < p[2] - 3 or y > p[3] + 3 or p[4] > z0 + 40 or p[5] < z0 + 1 for p in PASSAGES + [(x0_ - 3, x1_ + 3, y0_, y1_, z_[0], 999) for x0_, x1_, y0_, y1_, z_ in WELLS] + [(x_ - LIFT, x_ + LIFT, y_ - LIFT, y_ + LIFT, z0, 999) for _, x_, y_, _, z_ in LIFTS if z_[0] <= z0 <= z_[-1]]):
				box("Wall rib", (x, y, (z0 + z1) / 2), (1.2, 5, z1 - z0) if turned_ else (5, 1.2, z1 - z0), STONE2, bevel=0)
	for z in (z1 - 5, z1 - 9):
		for y, inward in ((y0, 1), (y1, -1)):
			box("Wall band", ((x0 + x1) / 2, y + inward * 0.4, z), (x1 - x0, 0.8, 1.4), DARK, bevel=0)
		for x, inward in ((x0, 1), (x1, -1)):
			box("Wall band", (x + inward * 0.4, (y0 + y1) / 2, z), (0.8, y1 - y0, 1.4), DARK, bevel=0)


def doorway_(x, y, z, half, tall, inward):  # a frame round an opening in a wall along X, and its two blast leaves slid open on the wall's inner side
	for s in (-1, 1):
		box("Door frame", (x + s * (half + 0.9), y + inward * 0.7, z + tall / 2), (1.8, 2.6, tall), DARK, bevel=0)
		box("Blast leaf", (x + s * (half * 1.5 + 2.2), y + inward * 1.1, z + tall / 2), (half, 1.4, tall - 0.6), STEEL, bevel=0)
		for k in (0.25, 0.75):
			box("Leaf bar", (x + s * (half * 1.5 + 2.2), y + inward * 2, z + tall * k), (half - 1, 0.7, 1.4), BRASS, bevel=0)
	box("Door track", (x, y + inward * 1.2, z + tall + 1.2), (half * 4 + 8, 3, 2.4), DARK, bevel=0), box("Door lamp", (x, y + inward * 2.8, z + tall + 1.2), (half, 0.5, 1), GLOW, bevel=0)


def switchback(xa, xb, wide, ya, yb, end, z0, z1):  # up from ya to yb at xa, a landing as far as end, and back at xb
	zm, x0, x1 = (z0 + z1) / 2, min(xa, xb) - wide / 2, max(xa, xb) + wide / 2
	ramp("Ramp", (xa, ya, z0), (xa, yb, zm), wide, STEEL, 2), ramp("Ramp", (xb, yb, zm), (xb, ya, z1), wide, STEEL, 2)
	box("Landing", ((x0 + x1) / 2, (yb + end) / 2, zm - 1), (x1 - x0, abs(end - yb), 2), STEEL, bevel=0, solid="FortRoom")
	inner = x1 - 0.8 if xa > xb else x0 + 0.8
	s = 1 if end > yb else -1
	fence((x0, end - s * 0.8), (x1, end - s * 0.8), zm), fence((inner, yb), (inner, end), zm)
	for x in (xa, xb):  # what it rests on
		pillar(x, end - s * 5, z0, zm - 2, 4, 3)


def stairwell(x0, x1, y0, y1, floors):  # a concrete shaft with four flights to a floor; its doors look to the left
	t, top, a, b = 1.5, floors[-1] + 16, y0 + 13, y1 - 13
	doors = [(x0 - 1, x0 + 3, y0 + t, y0 + 12, z, z + 11) for z in floors]
	for wall in ((x1 - t, x1, y0, y1, floors[0], top), (x0 + t, x1 - t, y0, y0 + t, floors[0], top), (x0 + t, x1 - t, y1 - t, y1, floors[0], top), *minus((x0, x0 + t, y0, y1, floors[0], top), doors), (x0 - 2, x1 + 2, y0 - 2, y1 + 2, top, top + 2)):
		box("Well wall", *zip(*(((wall[k] + wall[k + 1]) / 2, wall[k + 1] - wall[k]) for k in (0, 2, 4))), PALE, bevel=0, solid="FortRoom")
	for _, _, u, v, z, h in doors:
		box("Door frame", (x0 - 0.3, v + 0.5, (z + h) / 2), (1.6, 1, h - z), DARK, bevel=0), box("Door frame", (x0 - 0.3, (u + v) / 2, h + 0.6), (1.6, v - u + 2, 1.2), DARK, bevel=0), box("Door lamp", (x0 - 1.2, (u + v) / 2, h + 0.6), (0.4, 5, 0.7), GLOW, bevel=0)
	left, right, wide = x0 + 7.2, x1 - 7.2, 10.6
	plate_ = lambda u, v, z: box("Landing", ((x0 + x1) / 2, (u + v) / 2, z - 0.5), (x1 - x0 - 2 * t, v - u, 1), STEEL, bevel=0, solid="FortRoom")
	for z, up in zip(floors, floors[1:]):
		n = 4 if up - z > 60 else 2
		q = (up - z) / n
		for k in range(n):
			ramp("Ramp", (left, a, z + k * q) if k % 2 == 0 else (right, b, z + k * q), (left, b, z + (k + 1) * q) if k % 2 == 0 else (right, a, z + (k + 1) * q), wide, STEEL)
			plate_(*((b, y1 - t) if k % 2 == 0 else (y0 + t, a)), z + (k + 1) * q)
			box("Well lamp", (x1 - t - 0.3, (a + b) / 2, z + (k + 0.7) * q + 9), (0.5, 9, 0.8), GLOW, bevel=0)
	plate_(y0 + t, a, floors[0])


def moving(name, at, size, mat):  # solid, and the script finds it by its name
	box(name, at, size, mat, bevel=0, solid="FortRoom")
	inside[-1]["kids"][-1]["name"] = name


def elevator(name, x, y, a, stops):  # a closed shaft, a car at its lowest stop and a pair of doors at each: open where the car is, shut elsewhere, or men would fall in
	# Elevator.client.luau moves the Car and the leaves, by these names and sizes; each Stop's name has its height and what's there
	w, half, tall, z0, top = LIFT, 4.5, 10, stops[0], stops[-1] + 14.5
	with put(x, y, a), within(name, tags="Elevator"):
		mid, high = (z0 + top) / 2, top - z0
		for s in (-1, 1):
			box("Shaft wall", (s * (w - 0.5), 0, mid), (1, 2 * w, high), PALE, bevel=0, solid="FortRoom")
			box("Shaft wall", (s * (half + w - 1) / 2, 0.5 - w, mid), (w - 1 - half, 1, high), PALE, bevel=0, solid="FortRoom")
			beam("Cable", (s * 1.5, w - 1.2, z0), (s * 1.5, w - 1.2, top), 0.25)  # it runs up along these, behind it
			for v in (-1, 1):
				box("Shaft post", (s * w, v * w, mid), (1.2, 1.2, high), DARK, bevel=0)
		box("Shaft wall", (0, w - 0.5, mid), (2 * w - 2, 1, high), PALE, bevel=0, solid="FortRoom"), box("Shaft roof", (0, 0, top + 0.6), (2 * w + 1.4, 2 * w + 1.4, 1.2), DARK, bevel=0, solid="FortRoom")
		for z, above in zip(stops, [z for z in stops[1:]] + [top]):
			box("Shaft wall", (0, 0.5 - w, (z + tall + above) / 2), (2 * half, 1, above - z - tall), PALE, bevel=0, solid="FortRoom")
			box("Elevator frame", (0, -w - 0.2, z + tall + 0.7), (2 * half + 2.6, 1, 1.4), DARK, bevel=0), box("Elevator lamp", (0, -w - 0.8, z + tall + 0.7), (3, 0.3, 0.7), GLOW, bevel=0)
			with within(f"Stop {z} {next(n for floors in TOWER.values() for f, n in floors if f == z)}"):
				box("Call button", (half + 1.7, -w - 0.2, z + 2.2), (0.7, 0.5, 1.1), BRASS, bevel=0)
				for s in (-1, 1):  # behind the shaft's front wall; open, all but what shows beside it is in the side wall, so that much is left off
					side, a, wide = ("left", "right")[s > 0], half if z == z0 else 0, w - 0.5 - half if z == z0 else half
					moving("Elevator door " + side, (s * (a + wide / 2), 1.35 - w, z + tall / 2), (wide, 0.6, tall), STEEL)
					box("Elevator stripe " + side, (s * (a + wide / 2), 1 - w, z + 3), (wide, 0.12, 0.8), BRASS, bevel=0)
				box("Elevator frame", (-half - 0.4, -w - 0.2, z + tall / 2), (0.8, 1, tall), DARK, bevel=0), box("Elevator frame", (half + 0.4, -w - 0.2, z + tall / 2), (0.8, 1, tall), DARK, bevel=0)
		with within("Car"):  # its floor is half a stud up, over the sill
			c = w - 1.4
			moving("Car floor", (0, 0.4, z0 + 0.25), (2 * c, 2 * c - 0.8, 0.5), DARK), moving("Car roof", (0, 0.4, z0 + 11.4), (2 * c, 2 * c - 0.8, 0.6), STEEL)
			for s in (-1, 1):
				moving("Car side", (s * (c - 0.2), 0.4, z0 + 5.8), (0.4, 2 * c - 0.8, 10.6), STEEL), box("Car rail", (s * (c - 0.7), 0.4, z0 + 2), (0.4, 2 * c - 2, 0.4), BRASS, bevel=0)
			moving("Car back", (0, c - 0.2, z0 + 5.8), (2 * c - 0.8, 0.4, 10.6), STEEL), box("Car buttons", (c - 0.6, -3.5, z0 + 3), (0.3, 1, 1.6), BRASS, bevel=0)
			lamp((0, 0.4, z0 + 10.9), (4, 4, 0.4), 22)


def interior_():
	great = (-395, 395, -330, 395, 1, 122)
	box("Floor", (0, 0, 0.5), (820, 820, 1), DARK, bevel=0, solid="FortRoom")
	for i in range(4):
		with put(0, 0, i * math.pi / 2):
			tri((395, -395), (560, -560), (275, -515), 0.98, 0, DARK), tri((395, -395), (560, -560), (515, -275), 0.98, 0, DARK), tri((275, -275), (275, -515), (515, -275), 0.96, 0, DARK)
	x0, x1, y0, y1, _ = WELLS[0]
	shaft = (x0 - 14, x1 + 4, y0 - 4, y1 + 4)
	pillars((-335, -235, -135, -62, 62, 135, 235, 335), (-300, -210, -120, -30, 60, 160, 260, 350), 1, 122, 15, 10, [(-40, 40, -400, 95), (-122, 122, 85, 300), shaft])
	for k in range(-2, 3):
		for j in range(-2, 3):
			lamp((k * 150, j * 150 + 15, 121.3), (34, 5, 1.4), 190)
	for a in range(4):
		p = Matrix.Rotation(a * math.pi / 2, 3, "Z") @ V((400, -400, 0))
		lamp((p.x, p.y, 121.3), (20, 20, 1.4), 170)
	# the grand ramp: one flight up to a landing, and one back on each side of it
	zm = 65.5
	ramp("Ramp", (0, 100, 1), (0, 230, zm), 58, STEEL, 3)
	box("Landing", (0, 255, zm - 1.5), (208, 50, 3), STEEL, bevel=0, solid="FortRoom"), box("Landing foot", (0, 260, (zm - 2) / 2), (196, 34, zm - 4), WALL, bevel=0, solid="FortRoom")
	fence((-104, 279), (104, 279), zm)
	for s in (-1, 1):
		ramp("Ramp", (s * 75, 230, zm), (s * 75, 100, 130), 48, STEEL, 3), fence((s * 103, 231), (s * 103, 279), zm)
		for x in (49, 101):  # round the hole it comes up through
			fence((s * x, 101), (s * x, 232), 130)
		fence((s * 49, 232), (s * 101, 232), 130)
		for y in (118, 150, 182, 214):  # what the side flights rest on
			prism("Ramp pier", 1, (s * 75 - 20, s * 75 + 20, y - 4, y + 4), 126 - (y - 100) / 2 - 4, (s * 75 - 20, s * 75 + 20, y - 4, y + 4), WALL, None, 0, "FortRoom")
	hall = HALLS["MUSTER HALL"]
	pillars((-215, -165, -60, 60, 130, 215), (-205, -125, -45, 40, 120, 205), 130, 219, 9, 6, [(-28, 28, -260, 20), (-108, 108, 92, 240), shaft, (-150, -80, -70, 130)])
	lamps(hall, 125, 150), wainscot(hall), doorway_(0, -250, 130, 16, 26, 1)
	doorway_(0, -336, 130, 16, 26, -1)
	for s in (-1, 1):
		with put(s * 150, -382, -s * math.pi / 2):
			doorway_(0, 0, 130, 14, 16, -1)
	wainscot(HALLS["GATEHOUSE"]), lamps(HALLS["GATEHOUSE"], 75, 95)
	switchback(-99, -131, 30, 100, -40, -60, 130, 225)
	fence((-114, -40), (-114, 100), 225), fence((-147, -41), (-114, -41), 225)
	for name in [k for k in ROOMS if k not in ("MUSTER HALL", "GATEHOUSE")]:
		wainscot(ROOMS[name]), lamps(ROOMS[name], 75 if ROOMS[name][5] - ROOMS[name][4] > 60 else 48, 95 if ROOMS[name][5] - ROOMS[name][4] > 60 else 55)
	x0, x1, y0, y1, _ = WELLS[0]
	for k, floors in TOWER.items():  # the floors between them, open where the stairs go
		for z, _ in floors[1:]:
			for c in minus((*HALLS[k][:4], z - 2, z), [(x0, x1, y0, y1, 0, 999)] + [(x - LIFT, x + LIFT, y - LIFT, y + LIFT, stops[0] + 1, stops[-1] + 1) for _, x, y, _, stops in LIFTS]):
				box("Floor", *zip(*(((c[i] + c[i + 1]) / 2, c[i + 1] - c[i]) for i in (0, 2, 4))), PALE, bevel=0, solid="FortRoom")
	for x0, x1, y0, y1, z0, z1 in HALLWAYS:
		x, half = (x0 + x1) / 2, (x1 - x0) / 2
		for y, inward in ((y0 + 2, -1), (y1 - 1, 1)):  # its frames stand out into the two halls
			for s in (-1, 1):
				box("Door frame", (x + s * (half + 0.9), y + inward * 0.7, (z0 + z1) / 2), (1.8, 2.6, z1 - z0), DARK, bevel=0)
			box("Door track", (x, y + inward * 1.2, z1 + 1.2), (half * 2 + 6, 3, 2.4), DARK, bevel=0), box("Door lamp", (x, y + inward * 2.8, z1 + 1.2), (half, 0.5, 1), GLOW, bevel=0)
		n = round((y1 - y0) / 13)
		for i in range(n):
			y = y0 + 4 + (y1 - y0 - 8) * (i + 0.5) / n
			for s in (-1, 1):
				box("Passage rib", (x + s * (half - 0.6), y, (z0 + z1) / 2), (1.2, 2.4, z1 - z0), DARK, bevel=0)
			box("Passage rib", (x, y, z1 - 0.6), (2 * half, 2.4, 1.2), DARK, bevel=0)
			if i % 2:
				lamp((x, y + 5, z1 - 0.4), (8, 1.6, 0.8), 45)
	pillars((-90, 20, 112), (-30, 88), 225, 316, 7, 5, [(-92, -32, -60, -20), shaft, (-150, -108, -50, 125)])
	pillars((-92, 14), (-222, -125), 225, 316, 6, 4.5, [(-150, -100, -251, -100)])
	doorway_(-62, -60, 225, 20, 32, 1), doorway_(-62, -251, 225, 12, 14, 1)
	switchback(-115.5, -138, 21, -130, -222, -246, 225, 322)
	fence((-125.7, -222), (-125.7, -130), 322), fence((-149, -222.8), (-125.7, -222.8), 322)
	pillars((-100, -45), (-218, -126), 322, 419, 5, 3.6, [(-80, -44, -130, -100)])
	doorway_(-62, -46, 322, 14, 31, 1)
	pillars((-60, 30), (-24, 64), 322, 419, 5, 3.6, [(-78, -46, -46, -20), shaft])
	doorway_(-62, -118, 425, 9, 19, -1), doorway_(38, -34, 425, 10, 19, 1)
	for hall, u, wide, tall in (("ARMOURY", -10, 26, 56), ("WAR ROOM", -14, 26, 30), ("SUPREME GENERAL", 22, 12, 13)):  # cloths on their back walls
		x0, x1, y0, y1, z0, z1 = ROOMS[hall]
		drape(u, y1 - 1.6, z1 - (z1 - z0) * 0.11, wide, tall)
	for w in WELLS:
		stairwell(*w)
	for lift in LIFTS:
		elevator(*lift)


# --- what's in the halls: the Large fort's furniture and cargo, made to the measure of the ant, and bigger cover for the bigger floors
OLIVE = paint("Olive", max(CARGO["Crate3"], key=lambda q: q["size"][0] * q["size"][1] * q["size"][2])["rgb"], rough=0.9)
KEEP = {  # floor: what nothing may stand on there: the ways to the doors and the ramps (x0, x1, y0, y1)
	1: [(-22, 22, -330, 100), (-106, 106, 98, 284)],
	130: [(-22, 22, -250, -210), (-106, -44, 80, 236), (44, 106, 80, 236), (-150, -80, -78, 140), (-22, 22, -362, -336), (-150, -122, -400, -364), (122, 150, -400, -364)],
	225: [(-84, -40, -60, -32), (-148, -110, -60, 118), (-84, -40, -128, -96), (-78, -46, -251, -226), (-150, -102, -251, -108), (-26, 6, -128, -96), (-26, 6, -60, -36)],
	322: [(-26, 6, -130, -108), (-26, 6, -46, -26), (-150, -122, -236, -106), (-80, -44, -134, -108), (-80, -44, -46, -22)],
	425: [(-76, -48, -138, -118), (22, 54, -34, -12)]}
for z, ways in KEEP.items():
	BUSY += [(*w, z) for w in ways]
for x0, x1, y0, y1, floors in WELLS:
	for z in floors[:-1]:
		BUSY += [(x0, x1 + 2, y0, y1, z), (x0 - 14, x0, y0 - 4, y0 + 16, z)]


for _, x, y, a, stops in LIFTS:
	for z in stops:
		busy(x, y, 2 * LIFT + 1, 2 * LIFT + 1, z), busy(x + math.sin(a) * (LIFT + 5), y - math.cos(a) * (LIFT + 5), 11, 11, z)  # it, and the way to its doors


def free(x, y, w, d, z, gap=0.0):  # is there room for it?
	return not any(x + w / 2 + gap > a and x - w / 2 - gap < b and y + d / 2 + gap > c and y - d / 2 - gap < e for a, b, c, e, h in BUSY if h == z)


def man(x, y, z, turn=0.0):  # an ant, for scale
	ANTS.append((x, y, z, turn))


def standing(x, y, z, turn):  # something's own space: along X its width, its front to -Y
	return Matrix.Translation((x, y, z)) @ Matrix.Rotation(turn, 4, "Z")


def footprint(x, y, w, d, z, turn):
	c, s = abs(math.cos(turn)), abs(math.sin(turn))
	busy(x, y, w * c + d * s, w * s + d * c, z)


def container(x, y, z, turn=0.0, high=1, mat=None):  # a steel shipping container, 13 x 5.4 and an ant and a half high; high: how many, one on another
	footprint(x, y, 13, 5.4, z, turn)
	for i in range(high):
		f = standing(x, y, z + i * 5.5, turn + (0.04 * (-1) ** i if high > 1 else 0))
		mat_ = (mat, OLIVE, STEEL, DARK)[0 if mat else 1 + int(abs(x) + abs(y) + i) % 3]
		box("Container", (0, 0, 2.75), (13, 5.4, 5.3), mat_, f, 0, "FortRoom")
		for u in (-6.3, 6.3):
			for v in (-2.6, 2.6):
				box("Container post", (u, v, 2.75), (0.6, 0.5, 5.5), GUN, f, 0)
		for u in range(-4, 5, 2):
			box("Container rib", (u, 0, 2.75), (0.5, 5.7, 4.5), mat_, f, 0)
		for v in (-1.3, -0.3, 0.3, 1.3):
			box("Container bar", (6.6, v, 2.75), (0.2, 0.16, 4.8), GUN, f, 0)


def barrier(x, y, z, long=9.0, turn=0.0):  # a concrete barrier, breast high: to shoot over
	footprint(x, y, long, 2.4, z, turn)
	f = standing(x, y, z, turn)
	prism("Barrier", 0, (-long / 2, long / 2, -1.1, 1.1), 2.4, (-long / 2, long / 2, -0.45, 0.45), PALE, f, 0, "FortRoom")
	box("Barrier stripe", (0, 0, 2.45), (long, 0.95, 0.2), BRASS, f, 0)


def blast_wall(x, y, z, turn=0.0, n=3):  # n concrete slabs side by side, two ants high: nobody sees past them
	footprint(x, y, n * 4, 3.4, z, turn)
	f = standing(x, y, z, turn)
	for i in range(n):
		u = (i - (n - 1) / 2) * 4
		box("Blast wall", (u, 0, 4), (3.8, 1, 8), PALE, f, 0, "FortRoom"), box("Blast wall foot", (u, 0, 0.5), (3.8, 3.2, 1), PALE, f, 0, "FortRoom"), box("Blast wall cap", (u, 0, 7.6), (3.9, 1.2, 0.5), DARK, f, 0)


def console(x, y, z, turn=0.0, long=3.6):  # a desk of switches with a screen over it, waist high; its man stands or sits before it
	footprint(x, y, long, 2.4, z, turn)
	f = standing(x, y, z, turn)
	hit((0, 0, 1.6), (long, 3.2, 2), f)
	box("Console", (0, -0.2, 0.8), (long - 0.2, 1.8, 1.6), STEEL, f, 0), box("Console back", (0, 0.6, 2.2), (long - 0.2, 0.5, 2), DARK, f, 0), box("Console screen", (0, 0.32, 2.35), (long - 1, 0.1, 1.2), GLOW, f, 0)


def cabinets(x, y, z, n, turn=0.0, tall=5.6, lit=False):  # a row of steel lockers, or of machines with lamps on
	footprint(x, y, n * 2.2, 2, z, turn)
	f = standing(x, y, z, turn)
	hit((0, 0, tall / 2), (n * 2.2, tall, 1.8), f)
	for i in range(n):
		u = (i - (n - 1) / 2) * 2.2
		box("Locker", (u, 0, tall / 2), (2.1, 1.7, tall), STEEL if not lit else DARK, f, 0)
		box("Locker lamp" if lit else "Locker handle", (u + (0 if lit else 0.6), -0.9, tall * (0.75 if lit else 0.5)), (1.4, 0.1, 0.25) if lit else (0.15, 0.15, 0.7), GLOW if lit else BRASS, f, 0)


def gun_rack(x, y, z, long, turn=0.0):  # rifles upright on both sides of a steel frame
	footprint(x, y, long, 2.4, z, turn)
	f = standing(x, y, z, turn)
	hit((0, 0, 1.9), (long, 3.8, 1.4), f)
	box("Gun rack", (0, 0, 0.3), (long, 2, 0.6), DARK, f, 0), box("Gun rack", (0, 0, 2.4), (long, 0.4, 0.35), STEEL, f, 0)
	for i in range(int(long / 1.1)):
		for e in (-1, 1):
			u = (i + 0.5) * 1.1 - long / 2
			box("Rifle", (u, e * 0.5, 2.2), (0.22, 0.3, 3), GUN, f, 0), box("Rifle stock", (u, e * 0.55, 1), (0.26, 0.5, 0.9), OLIVE, f, 0)


def tank(x, y, z, r, tall):  # fuel
	busy(x, y, 2 * r + 1, 2 * r + 1, z)
	f = Matrix.Translation((x, y, z))
	turned("Fuel tank", [(r, 0), (r, tall)], OLIVE, f, 24, "FortRoom"), turned("Fuel tank lid", [(r * 0.96, tall), (r * 0.4, tall + r * 0.3)], DARK, f, 24)
	for h in (0.15, 0.5, 0.85):
		turned("Fuel tank band", [(r + 0.25, tall * h), (r + 0.25, tall * h + 0.9)], BRASS if h == 0.5 else DARK, f, 24)


def map_table(x, y, z, w, d):  # a general's: a map with his armies on it
	table(x, y, z, w, d, BRASS), box("War map", (x, y, z + 1.65), (w - 1.4, d - 1.2, 0.1), CLOTH, bevel=0)
	for i in range(int(w * 0.8)):
		h = 0.4 + (i * 7 % 5) * 0.12
		box("Map piece", (x - w * 0.44 + i * 1.1, y + (i * 5 % 7 - 3) * d * 0.11, z + 1.7 + h / 2), (0.45, 0.45, h), DARK if i % 2 else BRASS, bevel=0)


def desk(x, y, z, sat=True):  # an officer's, his back to +Y
	table(x, y, z, 5, 2.2), seat(x, y + 2.1, z), box("Papers", (x + 0.8, y, z + 1.65), (1.4, 1, 0.1), PALE, bevel=0), box("Console screen", (x - 1.2, y - 0.3, z + 2.1), (1.4, 0.15, 0.9), DARK, bevel=0)
	if sat:
		man(x, y + 3.6, z)


def strewn(name, z, step, margin=8):  # cargo all over the rest of a hall's floor
	x0, x1, y0, y1 = GREAT[:4] if name == "GREAT HALL" else ROOMS[name][:4]
	return cover(z, lambda x, y: x0 + margin < x < x1 - margin and y0 + margin < y < y1 - margin, step, 420)


GREAT = (-395, 395, -330, 395)


def great_hall():
	z = 1
	for s, y in ((-1, -250), (1, -200), (-1, -140), (1, -80), (-1, -20), (1, 40)):  # the way to the ramp: no straight run at it, and never shut
		barrier(s * 11, y, z, 18), man(s * 9, y + 3, z)
	for s in (-1, 1):
		for y in (-255, -75, 15):
			blast_wall(s * 38, y, z, math.pi / 2, 4)
	for i, y in enumerate((-210, -120, -30, 60, 160, 260)):  # stalls down the left wall, for Lobby Beasts: a pillar at each wall's end
		box("Stall", (-374, y, z + 8), (42, 2.4, 16), PALE, bevel=0, solid="FortRoom"), box("Stall rail", (-374, y, z + 16.4), (42, 3, 0.8), DARK, bevel=0)
		busy(-374, y, 46, 4, z)
		if i < 5:
			box("Trough", (-391, y + 45, z + 1.4), (4, 34, 2.8), DARK, bevel=0, solid="FortRoom"), box("Bedding", (-371, y + 47, z + 0.15), (30, 74, 0.3), BRASS, bevel=0)
			busy(-374, y + 46, 46, 90, z)
	for i, x in enumerate((262, 285, 308, 357, 380)):  # the container yard down the right side, its lanes crooked
		for j in range(-7, 9):
			y = j * 38 + (i % 2) * 17
			turn = (0 if (i * 3 + j) % 4 == 0 else math.pi / 2)
			if (i + 2 * j) % 5 and -290 < y < 300 and free(x, y, 14, 14, z, 1):
				container(x, y, z, turn, 1 + (i * j + j) % 3)
	for x in (-290, -185, 185, 290):  # the fuel store at the back
		if free(x, 305, 27, 27, z):
			tank(x, 305, z, 12, 26)
	for x, y in ((-186, -255), (-186, -75), (186, -165), (186, 15), (-290, -165), (-290, 15), (-186, 110), (186, 110), (-290, 210)):
		blast_wall(x, y, z, 0.5 * math.pi * (x > 0), 5)
	for a in range(4):  # guns waiting in the arrowheads
		p = Matrix.Rotation(a * math.pi / 2, 3, "Z") @ V((425, -425, 0))
		flak_(p.x, p.y, z, 7, a * math.pi / 2 + math.pi / 4, 40), hit((p.x, p.y, z + 5), (12, 10, 12)), busy(p.x, p.y, 20, 20, z)
	strewn("GREAT HALL", z, 58)


def muster_hall():
	z = 130
	box("Podium", (0, 238, z + 1), (44, 18, 2), DARK, bevel=0, solid="FortRoom"), busy(0, 238, 46, 22, z)
	for s in (-1, 1):
		ramp("Podium step", (s * 32, 238, z), (s * 21.9, 238, z + 2), 8, STEEL)
	box("Lectern", (0, 232, z + 3.1), (3, 1.2, 2.2), STEEL, bevel=0, solid="FortRoom"), man(0, 235, z + 2)
	for u in (-32, 0, 32):
		drape(u, 248, 214, 22, 60)
	for s, y in ((-1, -185), (1, -140), (-1, -95), (1, -50), (-1, -5), (1, 40)):
		barrier(s * 12, y, z, 16), man(s * 9, y + 3, z)
	for i in range(24):  # the men's mess, down the right side: rows from wall to wall, room for a Major between them
		y = -232 + i * 13
		for x in (160, 187, 214, 235):
			w = 20 if x < 230 else 14
			if y < 80 and free(x, y, w, 6, z, 1.5):
				if i % 6 == 4 and x == 187:
					container(x, y, z, 0)
				else:
					bench(x, y, z, w)
					if (i + x) % 3 == 0:
						man(x + 3, y - 4.4, z), man(x - 4, y + 4.4, z, math.pi)
	for y in range(100, 236, 11):  # its kitchen
		cabinets(247, y, z, 4, -math.pi / 2)
		if free(232, y, 3, 9, z, 1):
			workbench(232, y, z, 8)
	for i, (x, y) in enumerate(((-235, -170), (-235, -80), (-235, -10), (-190, -165), (-190, -85), (-190, 0), (-235, 80), (-190, 80), (-235, 165), (-190, 160), (-100, -165), (-115, -215), (60, -165), (95, -95), (95, -215))):
		if free(x, y, 14, 14, z, 1):
			container(x, y, z, (i % 2) * math.pi / 2 + 0.06, 1 + i % 2)
	for x, y in ((-60, -100), (60, -90), (100, 0), (100, 50), (-190, 40), (-60, 0)):
		if free(x, y, 16, 16, z):
			blast_wall(x, y, z, (x > 0) * math.pi / 2, 4)
	strewn("MUSTER HALL", z, 46)


def gatehouse():  # where the gate is worked from, and the flak on its roof fed
	z = 130
	for s in (-1, 1):  # a winch for each leaf
		x = s * 34
		busy(x, -407, 26, 16, z), box("Winch bed", (x, -407, z + 0.6), (24, 14, 1.2), DARK, bevel=0, solid="FortRoom")
		f = Matrix.Translation((x - 7, -407, z + 7)) @ Matrix.Rotation(math.pi / 2, 4, "Y")
		turned("Winch drum", [(4.4, 0), (4.4, 14)], GUN, f, 20, "FortRoom"), turned("Winch rim", [(6, -1), (6, 0)], BRASS, f, 20), turned("Winch rim", [(6, 14), (6, 15)], BRASS, f, 20)
		for u in (-9.5, 9.5):
			prism("Winch cheek", z + 1.2, (x + u - 1, x + u + 1, -413, -401), z + 9, (x + u - 1, x + u + 1, -410, -404), STEEL, None, 0, "FortRoom")
		console(s * 14, -414, z, 0), man(s * 14, -411.4, z)
		for u0, u1 in ((56, 84), (92, 118)):
			for y in (-416, -409):
				shells(min(s * u0, s * u1), max(s * u0, s * u1), y, z, 6.5)
		gun_rack(s * 60, -339, z, 26), gun_rack(s * 100, -339, z, 26), barrier(s * 40, -372, z, 14, math.pi / 2), blast_wall(s * 84, -376, z, math.pi / 2, 3)
	strewn("GATEHOUSE", z, 27, 10)


def armoury():
	z = 225
	busy(-38, 34, 34, 36, z), box("Cradle", (-38, 34, z + 0.6), (32, 32, 1.2), DARK, bevel=0, solid="FortRoom")
	heavy_(-38, 34, z + 1.2, 13, 0.5, 2, 10), crane(-62, 66, z, 6, -0.7, 48), busy(-62, 66, 9, 9, z), hit((-62, 66, z + 4), (8, 8, 11))
	turret_(6, 60, z + 0.2, 7, FRONT, 0.5), busy(6, 60, 17, 17, z)
	for u0, u1 in ((-100, -30), (15, 80), (90, 144)):
		for y in (114, 107):
			if free((u0 + u1) / 2, y, u1 - u0, 4, z):
				shells(u0, u1, y, z, 6.5)
	for y in (-48, -36, -24, -12):
		for x in (72, 94, 128):
			if free(x, y, 18, 3, z, 1):
				gun_rack(x, y, z, 18)
	for y in (6, 20, 34, 48, 62):
		workbench(143, y, z, 10), workbench(128, y, z, 10), man(135, y + 2, z, math.pi / 2)
	strewn("ARMOURY", z, 28)


def guard_hall():
	z = 225
	for x in (-94, -30):  # the desks by the door to the terrace
		desk(x, -238, z), barrier(x + 16 * (1 if x > -62 else -1) * 0.1, -224, z, 12)
	for y in (-236, -216, -196, -176):
		cabinets(38.5, y, z, 7, -math.pi / 2)
	gun_rack(22, -99, z, 26)
	for x in (-14, 14):
		for y in (-206, -193, -180, -167):
			if free(x, y, 20, 6, z, 1):
				bench(x, y, z, 18), man(x + 2, y + 4.4, z, math.pi)
	blast_wall(-62, -196, z, 0, 5), blast_wall(-62, -150, z, 0, 5)
	strewn("GUARD HALL", z, 25)


def council_hall():
	z = 322
	box("Dais", (-74, -172, z + 0.4), (50, 34, 0.8), DARK, bevel=0, solid="FortRoom"), busy(-74, -172, 52, 36, z)
	table(-74, -172, z + 0.8, 36, 8, BRASS), box("Runner", (-74, -172, z + 2.45), (34, 3, 0.08), CLOTH, bevel=0)
	for i in range(9):
		for e in (-1, 1):
			seat(-90 + i * 4, -172 + e * 5.6, z + 0.8, e)
			if (i + e) % 3 == 0:
				man(-90 + i * 4, -172 + e * 7.6, z + 0.8, math.pi if e > 0 else 0)
	for x, y in ((-116, -200), (-116, -145)):
		if free(x, y, 3, 9, z, 0):
			cabinets(x, y, z, 4, math.pi / 2)
	for y in (-225, -205, -185, -165, -145, -125):
		cabinets(23, y, z, 5, -math.pi / 2)
	for x in (-90, -66, -42):
		desk(x, -228, z)
	for x in (-74,):
		drape(x, -110, 408, 24, 56)
	barrier(8, -190, z, 8), barrier(12, -150, z, 8), strewn("COUNCIL HALL", z, 21)


def war_room():
	z = 322
	box("Dais", (-14, 22, z + 0.4), (48, 30, 0.8), DARK, bevel=0, solid="FortRoom"), busy(-14, 22, 50, 32, z)
	map_table(-14, 22, z + 0.8, 34, 13)
	for i in range(11):
		for e in (-1, 1):
			seat(-29 + i * 3, 22 + e * 8.4, z + 0.8, e)
			if i % 3 == 0:
				man(-29 + i * 3, 22 + e * 10.4, z + 0.8, math.pi if e > 0 else 0)
	for i in range(14):
		x = -78 + i * 4
		if i % 5 != 4:
			console(x, 83.5, z), seat(x, 80.6, z, -1)
			if i % 3 == 0:
				man(x, 79, z, math.pi)
	for y in (-20, -8, 4, 16, 44, 56):
		if free(-76, y, 6, 6, z, 0.5):
			desk(-76, y, z, y % 8 == 0)
	cabinets(66, -42, z, 8, math.pi), strewn("WAR ROOM", z, 21)


def barracks():
	z = 425
	for y in (-218, -205, -192, -179, -166, -153):  # the beds: rows of them, a Major's width apart, and a way through the middle
		for x0, x1 in ((-132, -94), (-84, -48)):
			bunks(x0, x1, y, z)
			if y in (-205, -166):
				man((x0 + x1) / 2, y + 6, z, 1.5)
	for y in (-215, -200, -185, -170, -155, -140):
		cabinets(9, y, z, 6, -math.pi / 2)
	for x in (-126, -108, -90):
		cabinets(x, -120.5, z, 7)
	for x in (-22, -4):
		bench(x, -124, z, 14)
	strewn("BARRACKS", z, 20)


def magazine():
	z = 425
	for x0, x1 in ((-42, -8), (2, 36)):
		for y in (94, 88, 76, 70, 58, 52, 40, 34):
			if free((x0 + x1) / 2, y, x1 - x0, 4, z):
				shells(x0, x1, y, z, 6.5)
	for y in (82, 64, 46):
		man(-3, y, z, 1.5)
	crane(12, 16, z, 5, -1.2, 48), busy(12, 16, 8, 8, z), hit((12, 16, z + 4), (6, 8, 8))
	for y in (86, 93):
		shells(62, 96, y, z, 6.5)
	blast_wall(20, -2, z, 0, 3), strewn("MAGAZINE", z, 19)


def lookout():
	z = 530
	for x in (-105, -90, -75, -60, -45):  # the great glasses, up at the front wall's slits, and the men who read them off
		busy(x, -200, 6, 8, z), hit((x, -200, z + 2.5), (3, 5, 5))
		turned("Scope post", [(1.4, 0), (0.6, 0.6), (0.6, 3.4)], DARK, Matrix.Translation((x, -200, z)), 12)
		for e in (-0.8, 0.8):
			turned("Scope", [(0.55, -2.4), (0.75, 3)], GUN, Matrix.Translation((x + e, -200, z + 4)) @ Matrix.Rotation(math.pi / 2 - 0.12, 4, "X"), 12)
		man(x, -195.6, z)
	for i in range(8):
		if i != 4:
			console(-112 + i * 5, -132, z)
	map_table(-70, -168, z, 22, 9)
	for i in range(5):
		seat(-78 + i * 4, -162, z), seat(-78 + i * 4, -174, z, -1)
	man(-84, -168, z, 1.5), cabinets(-114.5, -170, z, 8, math.pi / 2), strewn("LOOKOUT", z, 20)


def signals():
	z = 530
	for y in (80, 66, 52):  # the machines, in rows to fight between
		for x in (-20, 6, 28):
			cabinets(x, y, z, 8, lit=True)
	for i in range(18):
		if i % 6 != 5:
			console(-30 + i * 4, 90, z)
	for i in range(9):
		if i % 4 != 3:
			console(-26 + i * 5, 24, z), seat(-26 + i * 5, 21, z, -1)
			if i % 2 == 0:
				man(-26 + i * 5, 19.4, z, math.pi)
	map_table(0, 2, z, 18, 8), strewn("SIGNALS", z, 19)


def staff():
	z = 635
	for x in (-14, 0, 14, 28):
		for y in (32, 43, 54, 65):
			if free(x, y, 6, 6, z, 0.5):
				desk(x, y, z, (x + y) % 3 == 0)
	table(6, 8, z, 24, 6, BRASS)
	for i in range(6):
		for e in (-1, 1):
			seat(-4 + i * 4, 8 + e * 4.6, z, e)
	for x in (-14, 4, 22, 40):
		cabinets(x, 80.5, z, 6)
	strewn("STAFF", z, 18, 6)


def rows(name, make, wide, deep, across=8, along=8, gap=0.5, skip=0):  # make(x, y, z, i) wherever there's room for it, all over a floor: across and along are the ways left between them
	x0, x1, y0, y1, z, _ = ROOMS[name]
	n, m, i = int((x1 - x0 - 6 + across) / (wide + across)), int((y1 - y0 - 6 + along) / (deep + along)), 0
	for j in range(m):
		for k in range(n):
			x, y = x0 + 3 + wide / 2 + k * (wide + across), y0 + 3 + deep / 2 + j * (deep + along)
			i += 1
			if free(x, y, wide, deep, z, gap) and not (skip and i % skip == 0):
				make(x, y, z, i)


def low(x, y, z, i):  # something to shoot over
	heap(LOW[i % 3], x, y, z, 0), busy(x, y, 10, 6, z)


def cases(x, y, z, i):  # the same for a general's own rooms: no drums of fuel
	heap(LOW[i % 2 * 2], x - 1, y, z, 0), busy(x, y, 12, 6, z)


def manned(x, y, z, i):  # a console and the man at it
	console(x, y, z), seat(x, y - 2.8, z, -1)
	if i % 3 == 0:
		man(x, y - 4.4, z, math.pi)


def tower_floors():  # what's over the first floor of each of the great tower's halls
	for x in (-60, 30):
		for y in (-24, 64):
			busy(x, y, 14, 14, 370)  # the war room's pillars come up through it
	desk_ = lambda x, y, z, i: desk(x, y - 1, z, i % 3 == 0)
	map_table(-15, 20, 370, 26, 10), man(-20, 28, 370, math.pi), man(-8, 12, 370)
	rows("OPERATIONS", lambda x, y, z, i: low(x, y, z, i) if i % 5 == 0 else manned(x, y, z, i), 10, 7, 6, 9)
	rows("POWDER STORE", lambda x, y, z, i: low(x, y, z, i) if i % 4 == 0 else shells(x - 8, x + 8, y, z), 17, 4, 8, 8)
	rows("FUZE STORE", lambda x, y, z, i: cabinets(x, y, z, 6, tall=4.6) if i % 3 else low(x, y, z, i), 14, 5, 9, 9)
	rows("SWITCHBOARD", lambda x, y, z, i: manned(x, y, z, i) if i % 7 else low(x, y, z, i), 5, 7, 5, 8)
	rows("MACHINES", lambda x, y, z, i: cabinets(x, y, z, 6, lit=True) if i % 4 else low(x, y, z, i), 14, 4, 9, 9)
	rows("CODE ROOM", lambda x, y, z, i: low(x, y, z, i) if i % 6 == 0 else desk_(x, y, z, i), 7, 7, 7, 7)
	rows("OFFICES", lambda x, y, z, i: blast_wall(x, y, z, 0, 2) if i % 3 == 0 else desk_(x, y, z, i), 8, 7, 7, 6)
	rows("ARCHIVE", lambda x, y, z, i: cabinets(x, y, z, 6) if i % 5 else low(x, y, z, i), 14, 4, 9, 9)
	rows("OFFICERS' BUNKS", lambda x, y, z, i: bunks(x - 7, x + 7, y, z) if i % 4 else cabinets(x, y, z, 5), 14, 6, 9, 8)
	z = 740
	for x in (-2, 16):
		gun_rack(x, 69, z, 14), gun_rack(x, 60, z, 14)
	for y in (24, 36, 48):
		bench(26, y, z, 20), man(20, y + 4.4, z, math.pi), man(32, y - 4.4, z)
	cabinets(-8.5, 14, z, 7, math.pi / 2), barrier(30, 12, z, 9), strewn("BODYGUARD", z, 18, 5)
	z = 760
	table(23, 34, z, 9, 34, BRASS), box("Runner", (23, 34, z + 1.65), (3, 32, 0.08), CLOTH, bevel=0)
	for y in range(20, 50, 4):
		for e in (-1, 1):
			box("Seat", (23 + e * 6, y, z + 0.5), (1.2, 1.2, 1), STEEL, bevel=0), box("Seat back", (23 + e * 6.6, y, z + 1.3), (0.2, 1.2, 2), DARK, bevel=0)
	man(15, 26, z, math.pi / 2), man(31, 40, z, -math.pi / 2), cabinets(-8.5, 14, z, 7, math.pi / 2), cabinets(18, 70.5, z, 10), rows("DINING ROOM", cases, 12, 6, 6, 8, 1, 3)
	z = 780
	box("Carpet", (18, 40, z + 0.05), (30, 26, 0.1), CLOTH, bevel=0)
	box("Bed", (-4, 58, z + 0.4), (5, 6.4, 0.8), DARK, bevel=0), box("Blanket", (-4, 57.2, z + 0.95), (4.8, 4.6, 0.3), CLOTH, bevel=0), box("Pillow", (-4, 60.4, z + 0.95), (3.6, 1, 0.3), PALE, bevel=0), hit((-4, 58, z + 0.6), (5, 1.2, 6.4)), busy(-4, 58, 8, 9, z)
	desk(18, 62, z), table(18, 40, z, 6, 6, BRASS)
	for e in (-1, 1):
		seat(18, 40 + e * 4.4, z, e)
	cabinets(-8.5, 14, z, 7, math.pi / 2), cabinets(36, 70.5, z, 8), gun_rack(40, 40, z, 14, math.pi / 2), rows("QUARTERS", cases, 12, 6, 6, 8, 1, 3)
	z = 800
	map_table(29, 40, z, 22, 14), man(22, 50, z, math.pi), man(36, 50, z, math.pi), man(29, 30, z)
	for i in range(9):
		console(-5 + i * 4.6, 70, z)
	cabinets(-8.5, 14, z, 7, math.pi / 2), rows("MAP ROOM", cases, 12, 6, 6, 8, 1, 3)


def supreme_general():
	z = 820
	box("Dais", (22, 58, z + 0.4), (30, 20, 0.8), DARK, bevel=0, solid="FortRoom"), busy(22, 58, 32, 22, z)
	box("Carpet", (22, 30, z + 0.05), (10, 36, 0.1), CLOTH, bevel=0), box("Carpet", (36, 7, z + 0.06), (46, 9, 0.1), CLOTH, bevel=0), busy(22, 30, 10, 36, z)
	table(22, 57, z + 0.8, 11, 4, BRASS), box("Papers", (24, 57, z + 2.45), (2, 1.4, 0.1), PALE, bevel=0), man(22, 60.4, z + 0.8), box("Throne", (22, 63, z + 1.5), (3, 2.4, 1.4), DARK, bevel=0), box("Throne back", (22, 64.4, z + 4), (3.4, 0.7, 6.4), CLOTH, bevel=0)
	for s in (-1, 1):
		gun_rack(22 + s * 12, 52, z + 0.8, 6, math.pi / 2)
	map_table(2, 17, z, 12, 7), man(5, 23, z, math.pi), man(-1, 11.4, z)
	cabinets(-8.5, 54, z, 7, math.pi / 2), cabinets(50, 70.5, z, 6)
	heap(LOW[0], 40, 32, z, 1.5), busy(40, 32, 10, 12, z)


def furnish_():
	for hall in (great_hall, muster_hall, gatehouse, armoury, guard_hall, council_hall, war_room, barracks, magazine, lookout, signals, staff, tower_floors, supreme_general):
		before = count(model)
		hall()
		print(f"{hall.__name__}: {count(model) - before} parts")


def farthest(hall):  # from cover, on a hall's open floor: a dash an ant has to make
	x0, x1, y0, y1, z = hall
	own = [b for b in BUSY if b[4] == z and (*b[:4],) not in KEEP.get(z, ())]
	return max((min(math.hypot(max(a - x, x - b, 0), max(c - y, y - e, 0)) for a, b, c, e, _ in own), x, y) for x in range(int(x0) + 6, int(x1) - 5, 6) for y in range(int(y0) + 6, int(y1) - 5, 6))


# --- all of it
star_()
the_gate()
colonnade()
mountain()
monoliths()
arm()


found = intruders(pieces)
for i in found[:60]:
	print("in a hall:", *i)
assert not found, f"{len(found)} pieces of the outside stand in the halls"
OUTSIDE = len(model["kids"])  # what comes after these is in the rooms (export-large-fort.py)
interior_()
count = lambda it: sum(map(count, it["kids"])) if "kids" in it else 1
furnish_()
for name, hall in (("GREAT HALL", (*GREAT, 1)), *((k, h[:5]) for k, h in ROOMS.items())):
	dash = farthest(hall)
	print(f"{name}: {dash[0]:.0f} studs at most from cover, at {dash[1:]}")

low, top = V((1e9,) * 3), V((-1e9,) * 3)
for vs, _ in heaps.values():
	for v in vs:
		low, top = V(map(min, low, v)), V(map(max, top, v))
print("huge fort:", count(model), "Roblox parts,", sum(len(f) for _, f in heaps.values()), "faces, from", [round(v) for v in low], "to", [round(v) for v in top])
assert max(-low.x, top.x, -low.y, top.y) <= W / 2 + 30 and top.z <= H + 1, "out of its box on the mega map"  # 30: the outworks' gun barrels
write(model, os.path.join(OUT, "HugeFort.rbxmx"))
if "parts" in sys.argv:
	sys.exit()

# --- the pictures: the road and the flat ground are only in them, the game's will be terrain
studio([])
ground = next(m for m, _ in heaps if m.name.startswith("Ground"))
heaps[ground, None] = [], []
del pieces[-1]
FORT = len(pieces)
g = 16000
add("Ground", [(-g, -g, 0), (g, -g, 0), (g, g, 0), (-g, g, 0)], [(0, 1, 2, 3)], ground)
box("Road", (0, -2450, 0.1), (74, 4000, 0.4), paint("Road", (176, 164, 134), rough=1), bevel=0)
ANTS += [(rnd.uniform(-34, 34), GATE - rnd.uniform(60, 330), 0.3, rnd.choice((0, math.pi))) for _ in range(60)]
for hall, n in (((-300, 300, -300, 80, 1), 90), *((ROOMS[k][:5], n) for k, n in (("MUSTER HALL", 60), ("ARMOURY", 20), ("GUARD HALL", 20), ("COUNCIL HALL", 12), ("WAR ROOM", 12), ("MAGAZINE", 10), ("BARRACKS", 10), ("STAFF", 8), ("SUPREME GENERAL", 5)))):
	for _ in range(n):
		x, y = rnd.uniform(hall[0] + 8, hall[1] - 8), rnd.uniform(hall[2] + 8, hall[3] - 8)
		if free(x, y, 3, 3, hall[4]):
			man(x, y, hall[4], rnd.uniform(0, math.tau))
exec("def ants():" + LARGE_FORT.split("\ndef ants():")[1].split("\n\n\nants()")[0])
ants(), pour()
cam.data.clip_start, cam.data.clip_end = 8, 30000
VIEWS = [  # name, from, to, light, lens, size; the first four are the four references
	("walk-up", (-330, -2350, 40), (20, 0, 330), (-0.9, -1, 0.9), 54, 1500, 1200),
	("birds-eye", (-1300, -2150, 1500), (0, 0, 240), (-0.8, -0.7, 1), 50, 1600, 1200),
	("gate", (0, -1010, 16), (0, -420, 235), (-0.5, -1, 1.1), 24, 1000, 1546),
	("silhouette", (900, -2700, 900), (0, 0, 330), (-0.8, -0.7, 0.9), 52, 1600, 1050),
	("statues", (-10, -700, 60), (-100, -470, 120), (-0.4, -1, 1), 30, 1280, 1120),
	("bridges", (-560, -760, 250), (-190, -520, 100), (-0.8, -0.7, 0.9), 38, 1280, 1120),
	("back", (1100, 1900, 700), (0, 0, 260), (0.9, 0.7, 1.1), 50, 1500, 1200),
	("top", (0, -300, 2900), (0, 0, 0), (-0.6, -0.6, 1), 65, 1300, 1300)]
INSIDE = [  # name, from, to
	("inside-great-hall", (-6, -300, 22), (0, 60, 48)), ("inside-grand-ramp", (-180, 112, 92), (40, 215, 50)), ("inside-muster-hall", (24, -240, 168), (-105, 60, 158)),
	("inside-gatehouse", (125, -400, 165), (-120, -350, 140)), ("inside-armoury", (0, -56, 285), (-45, 110, 252)), ("inside-guard-hall", (36, -172, 285), (-140, -176, 250)),
	("inside-war-room", (-18, -42, 360), (2, 80, 334)), ("inside-beast-stalls", (-268, -88, 34), (-385, -68, 6)), ("inside-container-yard", (284, -322, 36), (296, -100, 8)), ("inside-mess", (142, -180, 152), (225, -20, 134)), ("inside-supreme-general", (4, 0, 832), (24, 60, 823)), ("inside-hallway", (-10, -124, 330), (-10, 0, 326)), ("inside-council-hall", (-52, -118, 375), (-85, -200, 330)), ("inside-barracks", (-44, -122, 455), (-105, -200, 428)),
	("inside-magazine", (52, -20, 446), (-10, 70, 428)), ("inside-operations", (-76, -6, 394), (20, 36, 372)), ("inside-switchboard", (40, -18, 570), (-10, 70, 556)), ("inside-archive", (40, -8, 698), (-5, 70, 687)), ("inside-dining-room", (40, 4, 773), (5, 60, 762)), ("inside-tower-elevator", (40, 14, 438), (-3, 40, 430)), ("inside-war-room-elevator", (-16, 38, 340), (18, 72, 330)), ("inside-gate", (0, -205, 30), (0, -452, 44))]
only = set(sys.argv) & ({n for n, *_ in VIEWS + INSIDE} | {"gate-open", "cut", "cut-elevators", "save"})
if not only or "save" in only:
	bpy.context.preferences.filepaths.save_version = 0
	bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "HugeFort.blend"), compress=True)


def shoot(name, at, to, light, lens, w, h, near=8, seen=lambda p: False):  # seen: which lamps are lit: all at once overflow the shadow buffer
	cam.data.lens, cam.data.clip_start, scene.render.resolution_x, scene.render.resolution_y = lens, near, w, h
	look(at, to, light)
	for o in scene.objects:
		if o.name.startswith("Lamp light"):
			o.hide_render = not seen(o.matrix_world.translation)
			o.data.shadow_maximum_resolution, o.data.use_shadow = 1, not name.startswith("cut")
	scene.eevee.shadow_resolution_scale = 0.4 if near < 8 else 1
	scene.render.filepath = os.path.join(OUT, name + ".png")
	bpy.ops.render.render(write_still=True)


for name, at, to, light, *lens_ in VIEWS:
	if not only or name in only:
		shoot(name, at, to, light, *lens_)
bpy.context.view_layer.update()
for o in scene.objects:  # the gate stands open from here on
	if o.name.startswith("Leaf "):
		s = -1 if "left" in o.name else 1
		pivot = Matrix.Translation((s * LEAF_WIDE, GATE - 1, 0))
		o.matrix_world = pivot @ Matrix.Rotation(s * math.radians(105), 4, "Z") @ pivot.inverted() @ o.matrix_world
if not only or "gate-open" in only:
	shoot("gate-open", (30, -760, 26), (0, -440, 62), (-0.5, -1, 1.1), 30, 1280, 1000, 8, lambda p: p.y < -200 and p.z < 125)
for name, at, to in INSIDE:
	if not only or name in only:
		tall = 125 if at[2] < 125 else 100 if at[2] < 322 or at[0] < -40 and at[1] < -100 else 48  # a floor's own lamps, and few of the others'
		shoot(name, at, to, (-0.6, -1, 1.1), 19, 1280, 800, 0.5, lambda p: (p - V(at)).xy.length < 420 and abs(p.z - at[2]) < tall)
if only and not only & {"cut", "cut-elevators"}:
	sys.exit()

# --- the cut view: all to the right of the plane x = CUT_AT goes, and what it goes through is closed with a red face
CUT_FACE, WHITE = paint("Cut", (176, 74, 52)), paint("Label", (255, 255, 255), glow=1.2)
for picture, CUT_AT in (("cut-elevators", 16.01), ("cut", -8.6)):  # the plane further back last: each takes away more
	if only and picture not in only:
		continue
	for o in list(scene.objects):
		if o.type == "FONT" or o.name.startswith("Label") or o.type == "MESH" and (o.name.startswith(("Fort ", "Leaf ", "Banner")) and "Ground" not in o.name and "Road" not in o.name or o.name.startswith(("Scale ant", "Cargo")) and o.matrix_world.translation.x > CUT_AT - 1):
			bpy.data.objects.remove(o)
	for vs, fs, mat in pieces[:FORT]:
		xs = [v[0] for v in vs]
		if min(xs) >= CUT_AT:
			continue
		faces_ = [(fs, mat)]
		if max(xs) > CUT_AT:
			bm = bmesh.new()
			own = [bm.verts.new(v) for v in vs]
			for f in fs:
				bm.faces.new([own[i] for i in f])
			got = bmesh.ops.bisect_plane(bm, geom=[*bm.verts, *bm.edges, *bm.faces], plane_co=(CUT_AT, 0, 0), plane_no=(1, 0, 0), clear_outer=True)
			new = set(bmesh.ops.edgenet_fill(bm, edges=[e for e in got["geom_cut"] if isinstance(e, bmesh.types.BMEdge)])["faces"])
			bm.verts.index_update()
			vs = [tuple(v.co) for v in bm.verts]
			faces_ = [([[v.index for v in f.verts] for f in bm.faces if f not in new], mat), ([[v.index for v in f.verts] for f in new], CUT_FACE)]
			bm.free()
		for fs_, m in faces_:
			a, b = heaps.setdefault((m, None), ([], []))
			n = len(a)
			a += vs
			b += [tuple(n + i for i in f) for f in fs_]
	pour()
	for words, y, z in [("GREAT HALL", -150, 100), ("GATE", -410, 92), ("GRAND RAMP", 180, 100), *((k, (h[2] + h[3]) / 2, h[5] - min(12, (h[5] - h[4]) * 0.3)) for k, h in ROOMS.items() if h[0] <= CUT_AT <= h[1])]:
		t = bpy.data.curves.new("Label", "FONT")
		t.body, t.size, t.align_x, t.align_y = words, 11 if z < 230 else 9 if z < 420 else 7, "CENTER", "CENTER"
		t.materials.append(WHITE)
		o = bpy.data.objects.new("Label", t)
		scene.collection.objects.link(o)
		o.matrix_world = Matrix.Translation((CUT_AT + 3, y, z)) @ Matrix.Rotation(math.pi / 2, 4, "Z") @ Matrix.Rotation(math.pi / 2, 4, "X")
		w, h = len(words) * t.size * 0.33 + 4, t.size * 0.65
		add_one("Label plate", [(CUT_AT + 2, y + a * w, z + b * h) for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))], [(0, 1, 2, 3)], GUN).visible_shadow = False
	shoot(picture, *(((2500, -260, 640), (0, 0, 440), (1, -0.5, 0.8), 70) if picture == "cut" else ((2500, -60, 640), (0, 26, 580), (1, -0.5, 0.8), 122)), 1700, 1400, 8, lambda p: p.x < CUT_AT)
