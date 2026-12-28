# Kett: the Beetle (build-beetle.py) in navy with an armor of his own and a forked branch, both after the user's picture (docs/img/big-bugs/kett.png).
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --factory-startup --python-exit-code 1 -P tools/build-kett.py [-- a folder: writes his model and poses there instead, uploaded or not]
#   -> assets/models/kett/ (sheet.png, swing.png, Kett.blend), assets/models/big-bugs-upload/kett/ (one .obj a piece, and the one picture they share)
#      and, once every ID below is filled in, src/shared/Models/Heroes/kett.rbxmx and his swing, src/shared/Poses/Kett.luau: till then the game keeps the Kett it has.
# In the game his eyes are the Bee's: run node tools/finish-bugs.mjs after this script.
# The swing is PoseSwing's; the branch is his hitbox. It goes where the old Beetle's went in each pose, the hand to its grip and the arm after it.
import math, os, sys
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bmesh, bpy, numpy as np
from mathutils import Matrix, Vector as V
from mathutils.bvhtree import BVHTree
import bugparts
from obj_names import named

COLORS = "rbxassetid://102188647275358"  # BB_kett_Colors.png's image ID
MESH_IDS = {"Shell": "rbxassetid://89580771919666", "Brow": "rbxassetid://116622326722332", "Pauldron": "rbxassetid://98590319488995", "Gauntlet": "rbxassetid://138796613812016", "Boot": "rbxassetid://129827131329688", "Leg": "rbxassetid://118681841929504", "Shin": "rbxassetid://118167506010460", "Branch": "rbxassetid://136028916589439"}
TRY = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else None
SHARED = os.path.join(os.path.dirname(os.path.dirname(bugparts.MODELS)), "src", "shared")
OUT, UPLOAD = os.path.join(bugparts.MODELS, "kett"), os.path.join(bugparts.MODELS, "big-bugs-upload", "kett")
for folder in (OUT, UPLOAD):
	os.makedirs(folder, exist_ok=True)
SIZE = 1024
NAVY, LEGS, LID, HORN = (46, 44, 112), (40, 37, 54), (32, 30, 80), (10, 8, 12)

beetle = {"__file__": os.path.join(os.path.dirname(os.path.abspath(__file__)), "build-beetle.py"), "__name__": "part"}
with open(beetle["__file__"], encoding="utf8") as f:  # him, without his files
	source = f.read()
assert '\nsave("Beetle"' in source
exec(source.split('\nsave("Beetle"')[0], beetle)
HEAD, SHOULDER, UPPER, LOWER, fore_arm, hang = (beetle[n] for n in ("HEAD", "SHOULDER", "UPPER", "LOWER", "fore_arm", "hang"))
parts = bugparts.parts
find = lambda name: next(p for p in parts if p["name"] == name)

# --- shapes
solids = []  # (piece, verts, triangles, how it's painted)


def solid(piece, verts, faces, paint, hull=False, closed=True, unseen=()):  # unseen: which faces to leave out in the end, as nothing ever shows them
	bm = bmesh.new()
	vs = [bm.verts.new(v) for v in verts]
	if hull:
		inside = bmesh.ops.convex_hull(bm, input=vs)["geom_interior"]
		bmesh.ops.delete(bm, geom=[v for v in inside if isinstance(v, bmesh.types.BMVert)], context="VERTS")
	else:
		made = [bm.faces.new([vs[i] for i in f]) for f in faces]
		unseen = [made[i] for i in unseen]
	bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
	if closed:
		bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
	assert not closed or all(len(e.link_faces) == 2 for e in bm.edges), (piece, "isn't closed all round")
	bmesh.ops.delete(bm, geom=[f for f in unseen if f.is_valid], context="FACES")
	bmesh.ops.triangulate(bm, faces=bm.faces)
	bm.verts.index_update()
	solids.append((piece, [v.co.copy() for v in bm.verts], [[v.index for v in f.verts] for f in bm.faces], paint))
	bm.free()


def loft(piece, rings, paint, loop=False, unseen=lambda i, j: False, buried=False):  # rings of as many points each, joined up; loop: the last to the first; buried: its first end is inside something
	n, count = len(rings[0]), len(rings)
	faces = [[i * n + j, i * n + (j + 1) % n, (i + 1) % count * n + (j + 1) % n, (i + 1) % count * n + j] for i in range(count if loop else count - 1) for j in range(n)]
	if not loop:
		faces += [list(range(n)), list(range((count - 1) * n, count * n))]
	solid(piece, [v for r in rings for v in r], faces, paint, unseen=[i * n + j for i in range(count if loop else count - 1) for j in range(n) if unseen(i, j)] + [(count - 1) * n] * buried)


def box(piece, cf, half, paint):
	solid(piece, [cf @ V((x * half[0], y * half[1], z * half[2])) for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)], None, paint, hull=True)


def slab(piece, rows, thick, paint, lined=0):  # a plate through rows of points, open on the side nearest him but for its first lined rows
	rows = [[V(q) for q in r] for r in rows]
	m, n = len(rows), len(rows[0])
	inner = []
	for i in range(m):
		for j in range(n):
			across = rows[i][min(j + 1, n - 1)] - rows[i][max(j - 1, 0)]
			on = rows[min(i + 1, m - 1)][j] - rows[max(i - 1, 0)][j]
			inner.append(rows[i][j] + across.cross(on).normalized() * thick)
	at = lambda i, j: i * n + j
	faces = [[at(i, j), at(i, j + 1), at(i + 1, j + 1), at(i + 1, j)] for i in range(m - 1) for j in range(n - 1)]
	faces += [[k + m * n for k in f] for f in faces]
	edge = [at(0, j) for j in range(n)] + [at(i, n - 1) for i in range(1, m)] + [at(m - 1, j) for j in range(n - 2, -1, -1)] + [at(i, 0) for i in range(m - 2, 0, -1)]
	faces += [[a, b, b + m * n, a + m * n] for a, b in zip(edge, edge[1:] + edge[:1])]
	far = lambda points: sum((q - V((0, 3.6, 0.3))).length for q in points)
	sheet = (m - 1) * (n - 1)
	hidden = 0 if far(inner) > far(v for r in rows for v in r) else sheet  # some plates are thickened outward, some inward
	solid(piece, [v for r in rows for v in r] + inner, faces, paint, unseen=range(hidden + lined * (n - 1), hidden + sheet))


def trim(piece, line, out, wide, high, paint, loop=False, over=False):  # a raised edge laid along a line. out: the way off the plate there, one for each point or one for all. over: it hangs over the edge, so its underside shows
	line = [V(q) for q in line]
	n = len(line)
	rings = []
	for i, q in enumerate(line):
		a, b = (line[(i + d) % n] if loop else line[min(max(i + d, 0), n - 1)] for d in (-1, 1))
		up = V(out[i] if isinstance(out, list) else out).normalized()
		side = (b - a).cross(up).normalized()
		rings.append([q + side * wide / 2 - up * 0.03, q + side * wide * 0.32 + up * high, q - side * wide * 0.32 + up * high, q - side * wide / 2 - up * 0.03])
	loft(piece, rings, paint, loop, lambda i, j: j == 3 and not over)


def band(piece, rings, paint):  # a hoop round a limb: the last ring to the first is its inside, which shows only on the forearm
	loft(piece, rings, paint, True, lambda i, j: piece != "Gauntlet" and i == len(rings) - 1)


def ring(y, r, around=8, flat=0.5, deep=1):  # points round the Y axis
	return [V((r * math.cos((j + flat) * math.tau / around), y, deep * r * math.sin((j + flat) * math.tau / around))) for j in range(around)]


# --- paint: (points, normals) -> rgb 0..255
def noise(p, scale, seed=0):  # smooth, 0..1
	p = np.asarray(p) * scale + 100 + seed * 17.3
	i = np.floor(p).astype(np.int64)
	f = p - i
	f = f * f * (3 - 2 * f)
	out = 0
	for c in np.ndindex(2, 2, 2):
		h = (i + c) @ np.array([374761, 668265, 104729]) & 0xFFFFFF
		h = (h ^ (h >> 11)) * 1274126177 & 0xFFFFFFFF
		h = (h ^ (h >> 15)) & 0xFFFF
		out = out + h / 65535 * np.prod(np.where(np.array(c), f, 1 - f), axis=-1)
	return out


rough = lambda p, scale, seed=0: 0.5 * noise(p, scale, seed) + 0.3 * noise(p, scale * 2.1, seed + 1) + 0.2 * noise(p, scale * 4.3, seed + 2)
ramp = lambda t, stops: np.stack([np.interp(t, [s[0] for s in stops], [s[1][i] for s in stops]) for i in range(3)], -1)
mix = lambda a, b, t: np.asarray(a) * (1 - np.asarray(t)[..., None]) + np.asarray(b) * np.asarray(t)[..., None]
step = lambda a, b, x: np.clip((x - a) / (b - a), 0, 1)


def metal(dark, mid, pale, edge, scale=1.6):  # worn plate: blotches, scratches, and paler along its edges
	def paint(p, n):
		c = ramp(rough(p, scale, 3), [(0.25, dark), (0.5, mid), (0.78, pale)])
		return c * (0.86 + 0.28 * noise(p * np.array([1, 0.25, 1]), 22, 8))[:, None]
	paint.edge = edge
	return paint


iron = metal((24, 19, 18), (46, 36, 30), (74, 57, 42), (150, 118, 76))
coal = metal((14, 13, 17), (24, 22, 27), (42, 38, 42), (96, 88, 84))
steel = metal((92, 84, 74), (142, 134, 122), (190, 184, 170), (236, 230, 214))
bronze = metal((74, 50, 26), (128, 92, 50), (176, 134, 80), (232, 196, 130), 3)
gold = metal((186, 116, 14), (236, 166, 26), (252, 198, 52), (255, 226, 120), 3)
gun = metal((50, 48, 47), (74, 72, 71), (100, 98, 95), (178, 174, 164))  # the darker steel
leather = metal((62, 42, 27), (92, 66, 44), (118, 88, 60), (152, 114, 76), 3)
trouser = metal((60, 55, 45), (74, 68, 56), (84, 78, 65), None)  # TROUSER of build-ant-armor.py


def bark(p, n):  # long streaks down it, dark stains, pale where it's worn; X is along the branch
	streak = rough(p * np.array([0.35, 1, 1]), 5, 21)
	c = ramp(streak, [(0.25, (62, 43, 24)), (0.48, (104, 76, 44)), (0.68, (134, 102, 62)), (0.85, (164, 130, 84))])
	c = mix(c, (38, 26, 15), step(0.56, 0.76, rough(p * np.array([0.45, 1, 1]), 1.3, 31)) * 0.8)
	return c * (0.88 + 0.24 * noise(p * np.array([0.2, 1, 1]), 30, 5))[:, None]


bark.edge = (190, 152, 98)

# --- the shell: hoops over his back like an armadillo's, each front edge on top of the hoop before it, roofed so they rise to a point
# where along him: (y, z of its ridge; which way that faces, degrees from up to back; half its width; how far down its sides go)
SPINE = np.array([(4.98, -0.98, -14, 1.12, 0.78), (5.34, -0.42, 12, 1.48, 0.86), (5.5, 0.25, 26, 1.72, 0.9), (5.22, 0.98, 46, 1.84, 0.98), (4.5, 1.52, 74, 1.84, 0.98), (3.55, 1.62, 97, 1.66, 0.92), (2.62, 1.3, 112, 1.3, 0.8)])
HOOP = ((-1, 1), (-0.88, 0.6), (-0.48, 0.27), (0, 0), (0.48, 0.27), (0.88, 0.6), (1, 1))


def hoop(t, off=0.0, back=0.0):  # its points from his left to his right, off studs out; back: how much further along the ridge is than the sides
	out = []
	for u, v in HOOP:
		y, z, turn, wide, drop = (np.interp(t + back * (1 - v), range(len(SPINE)), SPINE[:, i]) for i in range(5))
		up = V((0, math.cos(math.radians(turn)), math.sin(math.radians(turn))))
		out.append(V((u * (wide + off), y, z)) + up * (off - v * drop))
	return out


def off_hoop(t):  # the way out from it at each point
	y, z, turn, _, drop = (np.interp(t, range(len(SPINE)), SPINE[:, i]) for i in range(5))
	up = V((0, math.cos(math.radians(turn)), math.sin(math.radians(turn))))
	return [(V((u, 0, 0)) * (0.25 + v) + up * (1.1 - v)).normalized() for u, v in HOOP]


for i, (a, b, off) in enumerate(((0, 1.45, 0.0), (1.05, 2.6, 0.08), (2.2, 3.7, 0.13), (3.3, 4.8, 0.13), (4.4, 6, 0.1))):
	peak = -0.22 if i else -0.12  # the ridge reaches ahead of the sides
	rows = [hoop(t, off + 0.02 - 0.08 * k, peak) for k, t in zip((0, 0.5, 1), (a, (a + b) / 2, b))]
	slab("Shell", rows, 0.1, iron, lined=1 if i else 2)  # (seen from ahead, under its rim)
	trim("Shell", hoop(a, off + 0.02, peak), off_hoop(a), 0.17, 0.07, bronze, over=True)
	if i:  # and an inlaid line behind it
		trim("Shell", [p.lerp(q, 0.45) for p, q in zip(*rows[:2])][1:-1], off_hoop(a + 0.32)[1:-1], 0.07, 0.03, bronze)

# --- round his chest: laid on him, level by level, up to his chin
body = find("Body")
verts, faces, _, _ = bugparts.molds["Body"]
skin = BVHTree.FromPolygons([body["cf"] @ v for v in verts], faces)


def chest(a, h, off):  # angle 0 ahead, 90 to his right
	way, at = V((math.sin(math.radians(a)), 0, -math.cos(math.radians(a)))), V((0, h, 0.1))
	hit = skin.ray_cast(at, way)[0]
	return at + way * ((hit - at).length + off)


keel = lambda a: 0.14 + 0.2 * max(0, 1 - abs(a) / 48)  # it comes to an edge down the middle
ANGLES = (62, 40, 20, 0, -20, -40, -62)  # (his right to his left, so the plates face out)
under = lambda a: 2.5 + 0.32 * (abs(a) / 62) ** 2
chin = lambda a: 3.66 + 0.4 * (abs(a) / 62) ** 2  # below his mouth
slab("Shell", [[chest(a, under(a) + (chin(a) - under(a)) * k, keel(a) * (0.55 + 0.45 * math.sin(math.pi * min(1, k + 0.18))) + 0.03) for a in ANGLES] for k in (0, 0.2, 0.45, 0.7, 1)], 0.12, coal)
trim("Shell", [chest(a, under(a) + 0.05, keel(a) * 0.78 + 0.03) for a in ANGLES], [chest(a, 3, 1) - chest(a, 3, 0) for a in ANGLES], 0.13, 0.05, bronze)
for s in (1, -1):  # steel at his sides, and from there up round his head to the shell
	turn = [s * a for a in ((112, 90, 70, 52) if s > 0 else (52, 70, 90, 112))]
	slab("Shell", [[chest(a, h, off) for a in turn] for h, off in ((2.72, 0.12), (3.3, 0.2), (3.95, 0.22), (4.45, 0.2))], 0.12, steel)
	for h in (2.78, 3.62):
		trim("Shell", [chest(a, h, 0.12 if h < 3 else 0.205) for a in turn], [chest(a, h, 1) - chest(a, h, 0) for a in turn], 0.12, 0.05, bronze)
	turn = [s * a for a in ((74, 58, 42, 28) if s > 0 else (28, 42, 58, 74))]
	low, high = (lambda a, k=k, h=h: h + k * (abs(a) - 28) for h, k in ((3.5, 0.004), (3.8, 0.018)))  # rising from his jaw to the shell, clear of his eyes
	slab("Shell", [[chest(a, low(a) + (high(a) - low(a)) * k, off) for a in turn] for k, off in ((0, 0.33), (0.5, 0.31), (1, 0.26))], 0.14, steel)
	for edge, off in ((low, 0.33), (high, 0.26)):
		trim("Shell", [chest(a, edge(a), off) for a in turn], [chest(a, 3.75, 1) - chest(a, 3.75, 0) for a in turn], 0.11, 0.05, bronze)

# --- the main armor's trousers: the legs as the Beetle has them in set 3 (build-bug-armor.py: the Ant Major's, with knee pads and shin plates), and a seat, up under the shell
seat = [[chest(a, h, 0.09) for a in range(0, 360, 24)] for h in (2.8, 2.4, 2.05)]
for down in (18, 40, 62, 82):
	rings, at = [], V((0, 2.05, 0.1))
	for a in range(0, 360, 24):
		way = V((math.sin(math.radians(a)) * math.cos(math.radians(down)), -math.sin(math.radians(down)), -math.cos(math.radians(a)) * math.cos(math.radians(down))))
		rings.append(at + way * ((skin.ray_cast(at, way)[0] - at).length + 0.09))
	seat.append(rings)
loft("Shell", seat, trouser, buried=True)
pants = BVHTree.FromPolygons(*solids[-1][1:3])
for v in (body["cf"] @ v for v in bugparts.molds["Body"][0]):  # none of him comes through
	way = (v - V((0, 2.05, 0.1))).normalized()
	assert not 0 < v.y < 2.7 or pants.ray_cast(v, way)[0], ("his skin shows at", v)
# off, was: where their middles are from those of the Major's leg and shin, and how big these are
def worn(piece, off, was):
	folder = os.path.join(bugparts.MODELS, "big-bugs-upload", "major-armor-3")
	size, spots, faces = find(piece)["size"], [], {}
	verts, _ = bugparts.load(os.path.join(folder, f"BB_majorarmor3_{piece}.obj"), (0, 0, 0))
	verts = [V([(a + b) * c / d for a, b, c, d in zip((-v.x, v.y, -v.z), off, size, was)]) for v in verts]  # (a mesh is saved about its middle, and turned half round)
	with open(os.path.join(folder, f"BB_majorarmor3_{piece}.obj")) as f:
		for t in map(str.split, f):
			if t and t[0] == "vt":
				spots.append([int(float(c) * 4) for c in t[1:3]])
			elif t and t[0] == "f":
				at = [[int(i) - 1 for i in c.split("/")[:2]] for c in t[1:]]
				faces.setdefault(tuple(spots[at[0][1]]), []).append([i for i, _ in at])
	img = bpy.data.images.load(os.path.join(folder, "BB_majorarmor3_Colors.png"))
	px = np.array(img.pixels[:]).reshape(img.size[1], img.size[0], 4)
	paints = {(74, 68, 56): trouser, (92, 66, 44): gun if piece == "Shin" else leather, (66, 69, 75): gun, (112, 116, 124): steel}  # his boots are steel to the top, where the Major's are leather
	for (x, y), of in faces.items():
		color = px[int((y + 0.5) * img.size[1] / 4), int((x + 0.5) * img.size[0] / 4), :3] * 255
		near = min(paints, key=lambda c: abs(np.array(c) - color).sum())
		assert abs(np.array(near) - color).max() < 3, (piece, color, "is no color of set 3's")
		used = sorted({i for t in of for i in t})
		solid(piece, [verts[i] for i in used], [[used.index(i) for i in t] for t in of], paints[near], closed=False)


worn("Leg", (0, -0.0462, 0), (1.16104, 0.84, 0.84))
worn("Shin", (-0.0146, -0.0957, 0), (0.97315, 0.74, 0.74))

# --- his belt, as the main armor's: leather, a brass buckle, a pouch each side
loft("Shell", [[chest(a, h, off) for a in range(0, 360, 24)] for h, off in ((2.17, 0.08), (2.19, 0.17), (2.41, 0.17), (2.43, 0.08))], leather, True, lambda i, j: i == 3)
for a, size, paint in ((0, (0.24, 0.17, 0.06), gold), (0, (0.13, 0.08, 0.08), coal), (52, (0.2, 0.2, 0.13), leather), (-52, (0.2, 0.2, 0.13), leather)):
	at = chest(a, 2.3 if a == 0 else 2.24, 0.18)
	box("Shell", Matrix.Translation(at) @ Matrix.Rotation(-math.radians(a), 4, "Y"), size, paint)

# --- on his brow, clear of his eyes: down between them, over the crown and in under the shell
def crown(x, up, off=0.07):  # up: degrees up from straight ahead
	r, up = math.sqrt(max(0.05, 1 - (x / 0.72) ** 2)), math.radians(up)
	return HEAD + V((x, (0.51 * r + off) * math.sin(up), -(0.475 * r + off) * math.cos(up)))


ROWS = ((14, 0.09), (34, 0.13), (50, 0.4), (66, 0.52), (95, 0.55), (130, 0.52))
brow = [[crown(x * half, up) for x in (1, 0.5, 0, -0.5, -1)] for up, half in ROWS]
slab("Brow", brow, 0.06, coal)
rim = [r[0] for r in brow] + [r[-1] for r in brow[::-1]]
trim("Brow", rim, [(q - HEAD).normalized() for q in rim], 0.06, 0.03, bronze, loop=True, over=True)

# --- his upper arm, from the shoulder joint down its -Y, alike both sides: a pauldron in two tiers over a steel sleeve, a gold ring at the elbow
band("Pauldron", [ring(y, r, 8) for y, r in ((-0.3, 0.64), (-0.98, 0.6), (-1.0, 0.42), (-0.3, 0.42))], steel)
band("Pauldron", [ring(y, r, 10) for y, r in ((-0.88, 0.62), (-0.92, 0.68), (-1.1, 0.68), (-1.14, 0.62), (-1.14, 0.42), (-0.88, 0.42))], gold)
band("Pauldron", [ring(y, r, 8) for y, r in ((0.3, 0.6), (-0.08, 0.73), (-0.5, 0.74), (-0.5, 0.6), (0.3, 0.45))], steel)
band("Pauldron", [ring(y, r, 8) for y, r in ((-0.42, 0.72), (-0.42, 0.79), (-0.53, 0.79), (-0.53, 0.72))], bronze)
loft("Pauldron", [ring(y, r, 8) for y, r in ((0.72, 0.3), (0.58, 0.58), (0.2, 0.78), (0.0, 0.8), (0.0, 0.66), (0.5, 0.3))], steel)
band("Pauldron", [ring(y, r, 8) for y, r in ((0.1, 0.78), (0.1, 0.85), (-0.02, 0.85), (-0.02, 0.78))], bronze)

# --- his forearm, from the elbow down its -Y: a flared cuff, and a five-cornered guard in tiers on the back of it (-Z; his palm is +Z)
band("Gauntlet", [ring(y, r, 6, 0) for y, r in ((-0.18, 0.6), (-0.78, 0.64), (-0.78, 0.45), (-0.18, 0.45))], iron)
for y, r, paint in ((-0.2, 0.6, bronze), (-0.68, 0.64, gold), (-0.82, 0.65, steel)):
	band("Gauntlet", [ring(y + d, r + o, 6, 0) for d, o in ((0.07, -0.02), (0.05, 0.05), (-0.05, 0.05), (-0.07, -0.02), (-0.07, -0.12), (0.07, -0.12))], paint)
GUARD = ((-0.5, 0.02), (0.5, 0.02), (0.6, -0.72), (0, -1.12), (-0.6, -0.72))
for k, low, high, paint in ((1, 0.5, 0.64, steel), (0.84, 0.6, 0.7, bronze), (0.72, 0.66, 0.75, iron), (0.4, 0.7, 0.8, bronze)):
	mid = V((0, -0.48))
	loft("Gauntlet", [[V((x * k * e, mid.y + (y - mid.y) * k * e, -z)) for x, y in GUARD] for z, e in ((low, 1), (high, 0.94))], paint, buried=k < 1)
for s in (1, -1):  # the gold stripe along its two lower edges
	loft("Gauntlet", [[V((s * x, y, -z)) for x, y in ((0.06, -0.92), (0.47, -0.65), (0.45, -0.56), (0.06, -0.82))] for z in (0.7, 0.785)], gold)

# --- boots, in place of his toes: from under the ankle, on the ground
loft("Boot", [[V((x * w, y, z)) for x, z in ((-0.7, front), (0.7, front), (1, front * 0.45), (1, 0.24), (0.6, 0.32), (-0.6, 0.32), (-1, 0.24), (-1, front * 0.45))] for y, w, front in ((0, 0.4, -0.52), (0.14, 0.4, -0.52), (0.28, 0.36, -0.4), (0.36, 0.22, -0.24))], steel, buried=True)
loft("Boot", [[V((x * w, y, z)) for x, z in ((-0.7, front), (0.7, front), (1, front * 0.45), (1, 0.26), (0.6, 0.34), (-0.6, 0.34), (-1, 0.26), (-1, front * 0.45))] for y, w, front in ((0, 0.42, -0.55), (0.09, 0.42, -0.55))], coal)

# --- the branch: along X, its butt at +5 and its forks at -5, spread along Z. He holds it at GRIP
def bough(line, around=8, squash=0.94):  # line: (x, y, z, radius) from end to end; bent like a real one, a new cut at every point
	rings = []
	for i, (x, y, z, r) in enumerate(line):
		way = (V(line[min(i + 1, len(line) - 1)][:3]) - V(line[max(i - 1, 0)][:3])).normalized()
		side = way.cross(V((0, 1, 0))).normalized()
		up = side.cross(way)
		rings.append([V((x, y, z)) + (side * math.cos(t) + up * math.sin(t) * squash) * r * (1 + 0.07 * math.sin(j * 2.4 + i * 1.7)) for j in range(around) for t in ((j + 0.5) * math.tau / around,)])
	loft("Branch", rings, bark)


bough([(5.0, 0, -0.28, 0.3), (4.62, 0, -0.16, 0.66), (4.0, 0, -0.02, 0.68), (3.2, 0, 0.04, 0.58), (1.6, 0, 0.1, 0.6), (0.2, 0, 0.04, 0.6), (-1.0, 0, -0.06, 0.56)])
bough([(4.35, 0, 0.3, 0.36), (4.25, 0.02, 0.72, 0.24), (4.02, 0.03, 1.12, 0.1)], 6)  # the thorn at its foot
bough([(-0.62, 0, -0.06, 0.61), (-1.1, 0, -0.1, 0.6), (-2.4, 0, -0.42, 0.5), (-3.6, 0, -0.62, 0.34), (-5.0, 0, -0.78, 0.07)])  # the straight fork
bough([(-0.9, 0, 0.1, 0.44), (-1.8, 0, 0.5, 0.42), (-2.9, 0, 0.94, 0.4), (-3.5, 0, 1.06, 0.33), (-4.7, 0, 0.92, 0.08)])  # the other, which forks again
bough([(-2.75, 0, 0.98, 0.3), (-3.15, 0.02, 1.42, 0.24), (-3.6, 0.03, 1.95, 0.08)], 6)
solids.sort(key=lambda s: list(MESH_IDS).index(s[0]))

# --- the picture: every triangle has its own place on it, and is painted by where it is
verts, tris, owner = [], [], []
for k, (_, vs, fs, _) in enumerate(solids):
	tris += [[len(verts) + i for i in f] for f in fs]
	owner += [k] * len(fs)
	verts += vs
scene = bpy.context.scene
P, tris, owner = np.array(verts), np.array(tris), np.array(owner)
names = list(MESH_IDS)
place = np.array([names.index(solids[k][0]) for k in owner])
me = bpy.data.meshes.new("All")
spread = P.copy()
for t, k in zip(tris, place):  # the pieces stand apart, so none shades another
	spread[t, 0] = P[t, 0] + 30 * k
me.from_pydata(spread.tolist(), [], tris.tolist())
whole = bpy.data.objects.new("All", me)
scene.collection.objects.link(whole)
bpy.context.view_layer.objects.active = whole
whole.select_set(True)
me.uv_layers.new(name="UVMap")
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=math.radians(50), island_margin=0.003)
bpy.ops.object.mode_set(mode="OBJECT")
uvs = np.array([l.uv[:] for l in me.uv_layers[0].data]).reshape(-1, 3, 2)
assert uvs.min() >= 0 and uvs.max() <= 1
N = np.array([f.normal[:] for f in me.polygons])

scene.render.engine = "CYCLES"  # the soft dark where things meet
scene.cycles.samples = 24
scene.world = bpy.data.worlds.new("World")
scene.world.light_settings.distance = 0.8
shade = bpy.data.images.new("shade", SIZE, SIZE, float_buffer=True)
mat = bpy.data.materials.new("shade")
mat.use_nodes = True
node = mat.node_tree.nodes.new("ShaderNodeTexImage")
node.image = shade
mat.node_tree.nodes.active = node
me.materials.append(mat)
bpy.ops.object.bake(type="AO", margin=4)
dark = np.array(shade.pixels[:]).reshape(SIZE, SIZE, 4)[..., 0]
bpy.data.objects.remove(whole)

which, where = np.full((SIZE, SIZE), -1), np.zeros((SIZE, SIZE, 3))
for t, corners in enumerate(uvs * SIZE - 0.5):
	low, high = np.maximum(np.floor(corners.min(0)).astype(int), 0), np.minimum(np.ceil(corners.max(0)).astype(int), SIZE - 1)
	x, y = np.meshgrid(np.arange(low[0], high[0] + 1), np.arange(low[1], high[1] + 1))
	(ax, ay), (bx, by), (cx, cy) = corners
	area = (bx - ax) * (cy - ay) - (cx - ax) * (by - ay)
	if abs(area) < 1e-9:
		continue
	b, c = ((x - ax) * (cy - ay) - (cx - ax) * (y - ay)) / area, ((bx - ax) * (y - ay) - (x - ax) * (by - ay)) / area
	inside = (b >= -0.01) & (c >= -0.01) & (b + c <= 1.01)
	which[y[inside], x[inside]] = t
	where[y[inside], x[inside]] = np.stack([1 - b - c, b, c], -1)[inside]
picture = np.zeros((SIZE, SIZE, 4))
for k, (piece, vs, fs, paint) in enumerate(solids):
	ys, xs = np.nonzero((which >= 0) & (owner[which] == k))
	t, w = which[ys, xs], where[ys, xs][..., None]
	p = (P[tris[t]] * w).sum(1)
	c = paint(p, N[t])
	if paint.edge:  # paler along its edges
		bm = bmesh.new()
		bv = [bm.verts.new(v) for v in vs]
		for f in fs:
			bm.faces.new([bv[i] for i in f])
		bm.normal_update()
		near = np.full(len(p), 9.0)
		for a, b in [(np.array(e.verts[0].co), np.array(e.verts[1].co)) for e in bm.edges if e.calc_face_angle(0) > (0.9 if paint is bark else 0.6)]:
			s = np.clip((p - a) @ (b - a) / ((b - a) @ (b - a)), 0, 1)
			near = np.minimum(near, np.linalg.norm(p - a - s[:, None] * (b - a), axis=1))
		bm.free()
		c = mix(c, paint.edge, step(0.07, 0.015, near + 0.07 * (rough(p, 8, 51) - 0.4)) * 0.75)
	c = np.concatenate([c * (1 - 0.6 * (1 - dark[ys, xs][:, None])), np.full((len(c), 1), 255)], -1)
	picture[ys, xs] = c / 255
done = which >= 0
print("the picture is", round(done.mean() * 100), "% used")
for _ in range(5):  # run over its edges, so none shows as a line
	total, count = np.zeros_like(picture), np.zeros((SIZE, SIZE, 1))
	for axis in (0, 1):
		for way in (1, -1):
			total += np.roll(picture * done[..., None], way, axis)
			count += np.roll(done, way, axis)[..., None]
	new = ~done & (count[..., 0] > 0)
	picture[new] = (total / np.maximum(count, 1))[new]
	done |= new
picture = np.clip(picture, 0, 1)


def image(name, px):
	img = bpy.data.images.new(name, SIZE, SIZE, alpha=True)
	img.pixels = px.astype(np.float32).ravel()
	return img


img = image("Colors", picture)
img.filepath_raw, img.file_format = os.path.join(UPLOAD, "BB_kett_Colors.png"), "PNG"
img.save()

# --- the pieces on him, each on the part that carries it, so BugAnim moves them together
corners = {}
for i, piece in enumerate(names):
	mine = np.nonzero(place == i)[0]
	used, index = np.unique(tris[mine], return_inverse=True)
	bugparts.keep(piece, [V(P[i]) for i in used], index.reshape(-1, 3).tolist())
	corners[piece] = uvs[mine].reshape(-1, 2)
	bugparts.painted[piece] = None, None, COLORS or TRY
count = {piece: len(bugparts.molds[piece][1]) for piece in names}
for p in parts:
	leg = p["name"] in ("Leg", "Shin", "Hip", "Knee", "Ankle")
	p["color"] = LEGS if leg else LID if "Eyelid" in p["name"] else HORN if p["name"] == "Antenna" else NAVY if p["color"] == beetle["SKIN"] else p["color"]
FIST_ID = "rbxassetid://85383914909151"  # the Ant Major's RightForearm (MESH_IDS in build-ant-major.py): the same hand, closed
GRIP, FIST = 3.75, 0.95  # grip: how far from its middle he holds it; FIST: the Major's forearm at this size
bugparts.mold("Fist", (-1.1, -2.6, -0.7), (1.1, 0.6, 0.95), 0.035, fore_arm(1.0, -1, 1.6), 300)  # as in build-ant-major.py
arm, fore = find("WeaponArm"), find("WeaponForearm")
middle, size = (v * FIST for v in bugparts.molds["Fist"][2:])
WHITE = (255, 255, 255)
ARMOR = '<string name="Name">Armor</string>'  # drawn on both sides in the game, as its plates are open behind
for name, piece in (("WeaponArm", "Pauldron"), ("Arm", "Pauldron"), ("WeaponForearm", "Gauntlet"), ("Forearm", "Gauntlet")):
	on = find(name)
	bugparts.molded("Armor", piece, WHITE, on, on["cf"] @ Matrix.Translation(-bugparts.molds[on["piece"]][2]))
bugparts.molded("Armor", "Brow", WHITE, find("Head"))
bugparts.molded("Armor", "Shell", WHITE, body)
for g in bugparts.root["kids"]:
	if g["name"].endswith("Leg"):
		ankle = next(p for p in g["kids"] if p["name"] == "Shin")
		ankle = ankle["cf"] @ V((ankle["size"].x / 2, 0, 0))
		for p in [p for p in g["kids"] if p["name"] == "Foot"]:
			g["kids"].remove(p)
			parts[:] = [q for q in parts if q is not p]
		bugparts.molded("Foot", "Boot", WHITE, g, Matrix.Translation((ankle.x, 0, ankle.z)))
		for p in [p for p in g["kids"] if p["name"] in ("Leg", "Shin")]:
			bugparts.molded("Pants", p["name"], WHITE, p, p["cf"])  # (not "Armor": his legs have no poses, and would get an arm's)
REST = {id(p): p["cf"].copy() for p in parts}
fore.update(piece="Fist", size=size, joint=-middle)
branch = bugparts.molded("Weapon", "Branch", WHITE)
off = bugparts.molds["Branch"][2]
assert abs(off.x) < 0.1 and abs(off.y) < 0.1 and abs(off.z) < 0.7, ("the hitbox is a line through its middle", off)
HELD = 1.38 * FIST  # from the elbow to the middle of the fist
HIPS = V((0, 1.9, 0))
legs = {id(p) for p in parts if p["name"] in ("Leg", "Shin", "Foot", "Pants", "Hip", "Knee", "Ankle")}
# turn, lean: the body's, in degrees, + to his left and forward; grip: where he holds it; long: which way the rest of the branch points from there
POSES = {
	"idle": (0, 0, (2.1, 3.2, -1.75), (-0.27, 0.75, 0.6)),
	"windup": (-35, -5, (2.51, 2.8, -0.62), (0.32, 0.93, 0.18)),
	"mid": (10, 18, (1.12, 1.95, -2.7), (0.46, -0.07, -0.89)),
	"finish": (55, 16, (-1.39, 1.95, -2.63), (-0.3, -0.07, -0.95)),
}


def pose(turn, lean, grip, long):  # -> part -> its frame, the legs planted
	about = lambda R: Matrix.Translation(HIPS) @ R @ Matrix.Translation(-HIPS)
	trunk = about(Matrix.Rotation(math.radians(turn), 4, "Y") @ Matrix.Rotation(math.radians(-lean), 4, "X"))
	neck = trunk @ HEAD
	head = Matrix.Translation(neck) @ Matrix.Rotation(math.radians(turn * 0.4), 4, "Y") @ Matrix.Translation(-HEAD)  # he watches ahead, more or less
	out = {}

	def go(p, by):
		if p["kind"] == "mesh":
			out[id(p)] = REST[id(p)] if id(p) in legs else by @ REST.get(id(p), Matrix())
		for k in p["kids"]:
			go(k, head if k["name"] == "Head" else by)
	go(bugparts.root, trunk)
	shoulder, long, at = trunk @ SHOULDER, V(long).normalized(), V(grip)
	pole = trunk.to_3x3() @ V((1, -0.7, 0.5))
	palm = V((0, 0, 0))
	for _ in range(20):  # the branch lies in the palm, so where the hand goes hangs on which way it faces
		to = at - palm * 0.35 - shoulder
		far = (UPPER + HELD) * 0.985
		if to.length > far:  # out of reach: the branch comes to him
			at -= to * (1 - far / to.length)
			to *= far / to.length
		d = to.length
		along = (UPPER ** 2 - HELD ** 2 + d * d) / (2 * d)
		side = (pole - to * (pole.dot(to) / d ** 2)).normalized()
		elbow = shoulder + to / d * along + side * math.sqrt(UPPER ** 2 - along ** 2)
		y = (elbow - shoulder - to).normalized()
		x = (-long + y * long.dot(y)).normalized()  # the thumb, at -X, toward the long end
		palm = x.cross(y)
	upper, lower = hang(shoulder, elbow), Matrix.Translation(elbow) @ Matrix((x, y, palm)).transposed().to_4x4()
	out[id(arm)] = upper @ Matrix.Translation(bugparts.molds["UpperArm"][2])
	out[id(fore)] = lower @ Matrix.Translation(middle)
	for on, by in ((arm, upper), (fore, lower)):
		out[id(on["kids"][0])] = by @ Matrix.Translation(bugparts.molds[on["kids"][0]["piece"]][2])
	z = long.cross(V((0, 1, 0))).normalized()
	out[id(branch)] = Matrix.Translation(at + long * GRIP) @ Matrix((-long, z.cross(-long), z)).transposed().to_4x4() @ Matrix.Translation(off)
	print("pose", "grip moved", round((at - V(grip)).length, 2), "branch's height", [round((at + long * t).y, 2) for t in (GRIP - 5, GRIP + 5)])
	return out


held = {k: pose(*v) for k, v in POSES.items()}
for p in parts:
	p["cf"] = held["idle"][id(p)]
back = body["cf"].inverted()
lines = ["-- Generated by tools/build-kett.py: run it again, don't edit. Each part of Kett's model (but his legs) with its place in each pose, in",
	"-- the Body's space at scale 1 (multiply positions by the hero's scale). Parts are told apart by name and their idle place, as names repeat.", "return {"]
for p in parts:
	if id(p) not in legs:
		at = [f"{k} = CFrame.new({', '.join(f'{v:.5g}' for v in (*cf.translation, *(v for row in cf.to_3x3() for v in row)))})" for k in POSES for cf in (back @ bugparts.placed(p, held[k][id(p)]),)]
		lines.append(f'\t{{ name = "{p["name"]}", {", ".join(at)} }},')
if TRY or COLORS and all(MESH_IDS.values()):
	ids = bugparts.SHARED_IDS | beetle["MESH_IDS"] | {n: i or "rbxassetid://0" for n, i in MESH_IDS.items()} | {"Fist": FIST_ID}
	bugparts.root["name"] = "Kett"
	walk = '<Item class="StringValue"><Properties><string name="Name">Walk</string><string name="Value">beetle</string></Properties></Item>\n'
	for file, text in ((os.path.join(TRY or os.path.join(SHARED, "Models", "Heroes"), "kett.rbxmx"), '<roblox version="4">\n' + bugparts.xml(bugparts.root, ids).removesuffix("</Item>\n").replace(ARMOR, ARMOR + '<bool name="DoubleSided">true</bool>') + walk + "</Item>\n</roblox>\n"),
			(os.path.join(TRY or os.path.join(SHARED, "Poses"), "Kett.luau"), "\n".join(lines + ["}", ""]))):
		with open(file, "w", encoding="utf8", newline="\n") as f:
			f.write(text)
		print("wrote", file)
else:
	print("the game's Kett left as he was: the IDs aren't filled in")

# --- the uploads and the views
to_blender = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
mat = bpy.data.materials.new("Armor")
mat.use_nodes = True
node = mat.node_tree.nodes.new("ShaderNodeTexImage")
node.image = img
mat.node_tree.links.new(node.outputs[0], next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs[0])
mat.node_tree.nodes.active = node
linear = lambda c: (*[(v / 255 / 12.92 if v <= 10 else ((v / 255 + 0.055) / 1.055) ** 2.4) for v in c], 1)
objects = []
for p in parts:
	me = bpy.data.meshes.new(p["name"])
	me.from_pydata(bugparts.molds[p["piece"]][0], [], bugparts.molds[p["piece"]][1])
	me.shade_smooth()
	me.set_sharp_from_angle(angle=0.5 if p["piece"] in MESH_IDS else 0.9)
	if p["piece"] in MESH_IDS:
		me.uv_layers.new(name="UVMap").data.foreach_set("uv", corners[p["piece"]].astype(np.float32).ravel())
		me.materials.append(mat)
	else:
		plain = bpy.data.materials.new(p["name"])
		plain.diffuse_color = linear(p["color"])
		me.materials.append(plain)
	ob = bpy.data.objects.new(p["name"], me)
	scene.collection.objects.link(ob)
	if p["piece"] in MESH_IDS and not any(p["piece"] == q["piece"] for q, _ in objects):
		ob.matrix_world = to_blender  # unturned: the 3D Importer gives an .obj half a turn about Y, and xml turns it back
		bpy.ops.object.select_all(action="DESELECT")
		ob.select_set(True)
		bpy.ops.wm.obj_export(filepath=(file := os.path.join(UPLOAD, f"BB_kett_{p['piece']}.obj")), export_selected_objects=True, export_materials=False)
		named(file)
	objects.append((p, ob))
scene.render.engine = "BLENDER_WORKBENCH"
sh = scene.display.shading
sh.light, sh.color_type, sh.show_backface_culling, sh.show_specular_highlight = "STUDIO", "TEXTURE", False, False
sh.show_cavity, sh.cavity_type = True, "WORLD"
scene.display.render_aa = "16"
scene.world.color = (0.72, 0.72, 0.72)
scene.view_settings.view_transform, scene.view_settings.exposure = "Standard", 0.7
scene.render.resolution_x = scene.render.resolution_y = W = 760
cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
cam.data.type, cam.data.clip_end = "ORTHO", 200
scene.collection.objects.link(cam)
scene.camera = cam


def shot(name, yaw, pitch=0.0, tall=10.4, mid=(0, 4.6, 0)):  # yaw: degrees from the front round to his left
	for p, ob in objects:
		ob.matrix_world = to_blender @ held[name][id(p)] @ Matrix.Diagonal((*[a / b for a, b in zip(p["size"], bugparts.molds[p["piece"]][3])], 1))
	yaw, pitch = math.radians(yaw), math.radians(pitch)
	way = to_blender.to_3x3() @ V((-math.sin(yaw) * math.cos(pitch), math.sin(pitch), -math.cos(yaw) * math.cos(pitch)))
	cam.data.ortho_scale = tall
	cam.location = to_blender @ V(mid) + way * 60
	cam.rotation_euler = way.to_track_quat("Z", "Y").to_euler()
	scene.render.filepath = os.path.join(bpy.app.tempdir, "view.png")
	bpy.ops.render.render(write_still=True)
	got = bpy.data.images.load(scene.render.filepath)
	px = np.array(got.pixels[:], dtype=np.float32).reshape(W, W, 4)
	bpy.data.images.remove(got)
	return px


def sheet(name, rows):  # top row first
	px = np.concatenate([np.concatenate(r, 1) for r in rows[::-1]], 0)
	img = bpy.data.images.new(name, px.shape[1], px.shape[0])
	img.pixels = px.ravel()
	img.filepath_raw, img.file_format = os.path.join(OUT, name), "PNG"
	img.save()


sheet("sheet.png", [[shot("idle", 0), shot("idle", 35, 12), shot("idle", -35, 12)], [shot("idle", 90), shot("idle", -90), shot("idle", 180)], [shot("idle", a, 10, 6.2, (0, 3.3, 0)) for a in (12, 50, 200)]])
sheet("swing.png", [[shot(k, a, 12, 15, (0, 4, 0)) for k in POSES] for a in (0, 40)])
shot("idle", 0)
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "Kett.blend"), compress=True)
armor = sum(count[p["piece"]] for p in parts if p["piece"] in count and p["piece"] != "Branch")
print("built", len(parts), "parts;", count, "triangles;", armor, "in all he wears")
# from all round, the backs of his open plates are hardly ever the first thing seen: a plate open on the wrong side is
verts, faces = [], []
for piece, vs, fs, _ in [*solids, ("Shell", [body["cf"] @ v for v in bugparts.molds["Body"][0]], bugparts.molds["Body"][1], None)]:
	if piece in ("Shell", "Brow"):
		faces += [[i + len(verts) for i in f] for f in fs]
		verts += vs
seen_by = BVHTree.FromPolygons(verts, faces)
seen, backs = 0, 0
for a in range(0, 360, 30):
	for up in (-20, 0, 25, 50):
		way = Matrix.Rotation(math.radians(a), 3, "Y") @ Matrix.Rotation(math.radians(up), 3, "X") @ V((0, 0, 1))
		x = way.cross(V((0, 1, 0))).normalized()
		y = x.cross(way)
		for i, j in np.ndindex(60, 60):
			at, normal, _, _ = seen_by.ray_cast(V((0, 3.6, 0.3)) + x * (i - 29.5) * 0.09 + y * (j - 29.5) * 0.09 - way * 20, way)
			if at:
				seen += 1
				backs += normal.dot(way) > 0.05
print(f"{backs} of {seen} looks at him meet the back of a plate")
assert backs < seen * 0.01, "a plate is open on the wrong side"
assert armor < 5000, "more than a PS2 character has"
