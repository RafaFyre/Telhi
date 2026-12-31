# The Bee Kingdom's armor: bees don't wear clothes, their fur covers that, so this goes over the fur (Rafa, 2026-12-29). Bees hired by others wear the Bug Armors (build-bug-armor.py).
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --factory-startup --python-exit-code 1 -P tools/build-bee-armor.py [-- a folder: writes the models there instead, whole, uploaded or not]
#   reads Models/Bugs/Bee.rbxmx and its meshes
#   ->  src/shared/Models/Bugs/Bee Armor 1.rbxmx (a Spartan helmet, Rafa's word, the chestplate and pauldrons) and 2 (forearms and shins too): Gear.equip puts them on
#       assets/models/big-bugs-upload/bee-armor/ (what to upload; their picture is the Bug Armors', uploaded)
# shortcut: a piece is left out of the game until its mesh is uploaded; fill in MESH_IDS and run this again.
import math, os, random, re, sys
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy, numpy
from mathutils import Matrix, Vector as V
from mathutils.bvhtree import BVHTree
import matte

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BUGS, MODELS = os.path.join(ROOT, "src", "shared", "Models", "Bugs"), os.path.join(ROOT, "assets", "models")
UPLOAD = os.path.join(MODELS, "big-bugs-upload", "bee-armor")
COLORS = "rbxassetid://90724600942087"  # BB_bugarmor_Colors.png
MESH_IDS = {"Helmet": "rbxassetid://112054246530200", "MohawkYellow": "rbxassetid://101380568814218", "MohawkBrown": "rbxassetid://77158379702570", "Chest": "rbxassetid://92870869647471", "Shoulder": "rbxassetid://115684770353495", "Bracer": "rbxassetid://100684498051781", "Greave": "rbxassetid://125190385626541"}
FURRY = {"MohawkYellow": (240, 200, 40), "MohawkBrown": (58, 40, 24)}  # plain meshes, in the bee's own fur colors
TRY = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else None
os.makedirs(UPLOAD, exist_ok=True)

# --- the bee as it stands in the game, fur and all
read = lambda file: open(os.path.join(BUGS, file), encoding="utf8").read()


def frame(item):
	n = [float(x) for x in re.findall(r">([-\d.e]+)<", re.search(r'name="CFrame">(.*?)</CoordinateFrame>', item, re.S)[1])]
	return Matrix([[*n[3 + 3 * r:6 + 3 * r], n[r]] for r in range(3)] + [[0, 0, 0, 1]])


def shape(piece, item):  # a mesh's corners and faces, where the game puts it (an .obj is saved half a turn round)
	verts, faces = [], []
	for l in open(os.path.join(MODELS, "bee", "meshes", piece + ".obj"), encoding="utf8"):
		w = l.split()
		if w and w[0] == "v":
			verts.append(V((-float(w[1]), float(w[2]), -float(w[3]))))
		elif w and w[0] == "f":
			faces.append([int(k.split("/")[0]) - 1 for k in w[1:]])
	size = V([float(x) for x in re.findall(r">([-\d.e]+)<", re.search(r'name="size">(.*?)</Vector3>', item, re.S)[1])])
	low, high = (V([pick(v[i] for v in verts) for i in range(3)]) for pick in (min, max))
	cf = frame(item)
	return [cf @ V([(v[i] - (low[i] + high[i]) / 2) * size[i] / (high[i] - low[i]) for i in range(3)]) for v in verts], faces


parts, carrier = [], None  # (name, item, the limb it's in)
for item in re.split(r'(?=<Item class="MeshPart")', read("Bee.rbxmx"))[1:]:
	name = re.search(r'name="Name">([^<]*)', item)[1]
	if name not in ("Fur", "Stripe"):
		carrier = len(parts)
	parts.append((name, item, carrier))
body = next(item for name, item, _ in parts if name == "Body")
fur_verts, fur_faces = [], []
for piece in ("Body", "Mane"):
	vs, fs = shape(piece, next(item for name, item, _ in parts if name == piece))
	fur_faces += [[i + len(fur_verts) for i in f] for f in fs]
	fur_verts += vs
fur = BVHTree.FromPolygons(fur_verts, fur_faces)

# --- the colors: those of the Bug Armors' picture nearest to these
img = bpy.data.images.load(os.path.join(MODELS, "big-bugs-upload", "bug-armor", "BB_bugarmor_Colors.png"))
W, H = img.size
px = numpy.array(img.pixels).reshape(H, W, 4)
cells = [px[int((i // 4 + 0.5) * H / 4), int((i % 4 + 0.5) * W / 4), :3] * 255 for i in range(16)]
cell = lambda *c: min(range(16), key=lambda i: sum((a - b) ** 2 for a, b in zip(cells[i], c)))
STEEL, DARK, LEATHER, GOLD = cell(104, 110, 122), cell(60, 64, 72), cell(92, 62, 40), cell(210, 160, 60)
print("colors:", {n: [round(v) for v in cells[c]] for n, c in (("steel", STEEL), ("dark", DARK), ("leather", LEATHER), ("gold", GOLD))})

meshes = {n: ([], []) for n in MESH_IDS}  # corners; faces: (corners, color)


def slab(name, at, us, vs, off, thick, color):  # a bent plate. at(u, v, off): a place on the surface, that far off it
	verts, faces = meshes[name]
	loop = abs(us[-1] - us[0]) >= 360
	n, m, first = len(us), len(vs), len(verts)
	for o in (off + thick, off):
		verts.extend(at(u, v, o) for v in vs for u in us)
	corner = lambda i, j, inner: first + inner * n * m + j * n + i
	quads = []
	for i in range(n - 1):
		for j in range(m - 1):
			quads.append([corner(i, j, 0), corner(i + 1, j, 0), corner(i + 1, j + 1, 0), corner(i, j + 1, 0)])
			quads.append([corner(i, j + 1, 1), corner(i + 1, j + 1, 1), corner(i + 1, j, 1), corner(i, j, 1)])
		for j, flip in ((0, False), (m - 1, True)):
			q = [corner(i, j, 1), corner(i + 1, j, 1), corner(i + 1, j, 0), corner(i, j, 0)]
			quads.append(q[::-1] if flip else q)
	for i, flip in () if loop else ((0, True), (n - 1, False)):
		for j in range(m - 1):
			q = [corner(i, j, 0), corner(i, j, 1), corner(i, j + 1, 1), corner(i, j + 1, 0)]
			quads.append(q[::-1] if flip else q)
	middle = sum((verts[k] for k in quads[0]), V()) / 4  # the outside faces out
	a, b, c = (verts[k] for k in quads[0][:3])
	out = (b - a).cross(c - a).dot(middle - sum((verts[k + n * m] for k in quads[0]), V()) / 4) > 0
	faces.extend((q if out else q[::-1], color) for q in quads)


# --- the chestplate: levels up the bee as it leans (build-bug-armor.py's SPINE, straighter toward the top, which ends just below the head), rays out of each, no tighter than its fur
SPINE = {1.2: (1.5, 0.15, 0), 1.62: (1.95, 0.12, 8), 1.75: (2.12, 0.12, 12), 2.1: (2.5, 0.1, 18), 2.35: (2.74, 0.1, 19), 2.6: (2.93, 0.08, 15), 2.95: (3.13, 0.04, 9)}


def level(a, h):
	y, z, tip = (float(numpy.interp(h, list(SPINE), [s[i] for s in SPINE.values()])) for i in range(3))
	a = math.radians(a)
	return V((0, y, z)), Matrix.Rotation(-math.radians(tip), 3, "X") @ V((math.sin(a), 0, -math.cos(a)))


AS, HS = numpy.arange(0, 360, 5), numpy.arange(1.4, 2.97, 0.04)
far = numpy.zeros((len(AS), len(HS)))
for i, a in enumerate(AS):
	for j, h in enumerate(HS):
		mid, way = level(a, h)
		hit = fur.ray_cast(mid + way * 5, -way)[0]
		assert hit, (a, h)
		far[i, j] = (hit - mid).dot(way)
wide = lambda grid, pick: pick([numpy.roll(grid, k, 0)[:, numpy.clip(numpy.arange(len(HS)) + d, 0, len(HS) - 1)] for k in range(-2, 3) for d in range(-2, 3)], axis=0)
far = wide(wide((far + far[-numpy.arange(len(AS)) % len(AS)]) / 2, numpy.max), numpy.mean)  # over the tips of the fur, smooth, alike on both sides


def chest(a, h, off):
	mid, way = level(a, h)
	i, j = a % 360 / 5, min(max((h - HS[0]) / 0.04, 0), len(HS) - 1.001)
	i0, j0, di, dj = int(i), int(j), i % 1, j % 1
	at = lambda i, j: far[i % len(AS), j]
	r = (at(i0, j0) * (1 - di) + at(i0 + 1, j0) * di) * (1 - dj) + (at(i0, j0 + 1) * (1 - di) + at(i0 + 1, j0 + 1) * di) * dj
	return mid + way * (r + off)


ring = lambda half, step: list(numpy.linspace(-half, half, round(2 * half / step) + 1))
round_ = [22.5 * k for k in range(17)]
for low, high in ((1.68, 1.78), (1.94, 2.04)):  # the straps that hold it on
	slab("Chest", chest, round_, [low, high], -0.05, 0.07, LEATHER)
slab("Chest", chest, ring(56, 14), [1.6, 1.86], -0.02, 0.06, STEEL)  # belly plates, each under the one above
slab("Chest", chest, ring(64, 16), [1.82, 2.12], 0.02, 0.06, STEEL)
breast = lambda a, h, off: chest(a * float(numpy.interp(h, [2.3, 2.6, 2.95], [1, 0.86, 0.72])), h, off)  # cut in toward the top, clear of the arms
slab("Chest", breast, ring(72, 18), [2.08, 2.34, 2.6, 2.78, 2.93], 0.06, 0.07, STEEL)
slab("Chest", breast, ring(72, 18), [2.05, 2.13], 0.08, 0.08, DARK)  # its rims
slab("Chest", breast, ring(72, 18), [2.89, 2.95], 0.08, 0.08, DARK)
hexagon = lambda grow: lambda u, v, off: chest(math.sin(math.radians(u)) * v * grow * 17, 2.5 + math.cos(math.radians(u)) * v * grow * 0.135, off)
slab("Chest", hexagon(1), [60 * k for k in range(7)], [0.02, 1], 0.12, 0.05, GOLD)  # a cell of the comb
slab("Chest", hexagon(0.66), [60 * k for k in range(7)], [0.02, 1], 0.16, 0.03, DARK)


# --- the helmet: a Spartan's, with a nose plate, cheek plates and a crest, open round the eyes, which stand out at the sides of the head
head = frame(next(item for name, item, _ in parts if name == "Head")).translation
WIDE, DEEP, TALL = 0.66, 0.57, 0.53  # half its size: the head's, and room


def helm(a, h, off):  # h: how far above the head's middle. Straighter below it than a ball
	k = math.sqrt(max(0, 1 - (h / TALL) ** 2)) if h > 0 else 1 - 0.35 * h * h
	a = math.radians(a)
	return head + V((math.sin(a) * (WIDE * k + off * min(1, k * 2)), h + off * max(0, h / TALL), -math.cos(a) * (DEEP * k + off * min(1, k * 2))))


def between(low, high):  # a plate whose edges are lines round the head: (how far round, how high); v from 0 to 1
	line = lambda l, a: float(numpy.interp(abs((a + 180) % 360 - 180), *zip(*l)))
	return lambda a, v, off: helm(a, line(low, a) + (line(high, a) - line(low, a)) * v, off)


BROW = [(0, 0.24), (18, 0.27), (40, 0.33), (78, 0.33), (100, 0.2), (112, -0.05), (180, -0.12)]
CROWN = [(0, TALL - 0.001), (180, TALL - 0.001)]
raised = lambda line, by: [(a, h + by) for a, h in line]
around = [20 * k for k in range(19)]
slab("Helmet", between(BROW, CROWN), around, [0, 0.35, 0.7, 0.92, 1], 0, 0.06, STEEL)
slab("Helmet", between(raised(BROW, -0.02), raised(BROW, 0.05)), [27, *around[2:-2], 333], [0, 1], 0.03, 0.06, GOLD)  # the trim, which goes on round the nose plate
NOSE = [(0, 0.04), (16, 0.05), (27, 0.285)]
slab("Helmet", between(NOSE, BROW), [-27, -20, 0, 20, 27], [0, 1], 0, 0.06, STEEL)  # the nose plate, wide and short, one with the dome
EDGE, IN = [(27, 0.275), (26.8, 0.27), (15, 0.04)], [(27, 0.345), (22.5, 0.325), (12, 0.095)]
EDGE, IN = ([(-a, h) for a, h in line] + line[::-1] for line in (EDGE, IN))
slab("Helmet", lambda k, v, off: helm(*(o + (i - o) * v for o, i in zip(EDGE[k], IN[k])), off), range(6), [0, 1], 0.03, 0.06, GOLD)
for s in (1, -1):  # cheeks: under the eye, forward to a point beside the mouth
	turn = lambda at: lambda a, v, off: at(a * s, v, off)
	TOP, CHIN = [(13, -0.06), (24, -0.12), (36, -0.33), (80, -0.33), (98, -0.1), (112, 0)], [(13, -0.5), (24, -0.56), (45, -0.5), (80, -0.42), (112, -0.3)]
	steps = [13, 24, 36, 58, 80, 98, 112]
	slab("Helmet", turn(between(CHIN, TOP)), steps, [0, 0.5, 1], 0, 0.06, STEEL)
	slab("Helmet", turn(between(raised(TOP, -0.05), raised(TOP, 0.01))), steps, [0, 1], 0.03, 0.05, GOLD)


def crest(t, v, off):  # t: degrees back from straight ahead, over the top; v: from its foot to the tips
	t = math.radians(t)
	y, z = math.sin(t), -math.cos(t)
	r = 1 / math.sqrt((y / TALL) ** 2 + (z / DEEP) ** 2)
	return head + V((off, y * (r + v), z * (r + v)))


slab("Helmet", crest, [38, 62, 86, 110, 134, 158, 180], [0.02, 0.12], -0.07, 0.14, DARK)
for k in range(9):  # a ridge of plates, striped as the bee is
	t = 40 + 16 * k
	tall = 0.44 - 0.12 * abs(k - 4) / 4
	slab("Helmet", crest, [t, t + 15.9], [0.1, tall], -0.05, 0.1, (GOLD, DARK)[k % 2])

# the mohawk: the bee's own tufts of fur (beeparts.py's grow), out of that ridge, striped with it. TIPS: how far from the head's middle they reach, by crest's t (Rafa's outline)
TIPS = [(42, 1.36), (59, 1.46), (69, 1.48), (85, 1.43), (112, 1.41), (140, 1.33), (166, 1.4)]
rng = random.Random(1)


def tuft(piece, p, tip, out, wide):
	verts, faces = meshes[piece]
	long = (tip - p).length
	comb = (tip - p) / long
	side = out.cross(comb).normalized()
	n = len(verts)
	for at, w in ((p, 0.8), (p + comb * long * 0.45 + out * long * 0.08, 1)):
		verts += [at + side * wide * w, at + out * wide * 0.6 * w, at - side * wide * w]
	verts.append(tip)
	for i in range(3):
		j = (i + 1) % 3
		faces += [([n + i, n + j, n + 3 + j, n + 3 + i], 0), ([n + 3 + i, n + 3 + j, n + 6, n + 6], 0)]


for k in range(16):
	t = 44 + 8 * k
	piece = ("MohawkYellow", "MohawkBrown")[(t - 40) // 16 % 2]
	for s in (1, -1, 0):
		for reach, foot, splay, wide in ((1, 0.02, 0.07, 0.12), (0.8, 0.055, 0.16, 0.1)) if s else ((1.02, 0, 0, 0.09), (0.86, 0, 0, 0.11)):  # the tall ones, and shorter ones that hide their feet; those down the middle face ahead
			at = t + (4 if s < 0 else 2 if s == 0 else 0) + rng.uniform(-2, 2)
			lean = float(numpy.interp(at, [44, 90, 166], [-3, 5, 3]))
			a = math.radians(at + lean)
			far_out = float(numpy.interp(at + lean, *zip(*TIPS))) * reach * rng.uniform(0.95, 1.03)
			tuft(piece, crest(at, 0.26, foot * s), head + V((splay * s, far_out * math.sin(a), -far_out * math.cos(a))), V((s, 0, 0)) if s else V((0, -math.cos(a), -math.sin(a))), wide)

# --- the limbs' plates, turned round the limb: +Y up it, -Z its outer side (a leg's front). Alike left and right
def along(item, leg=False):
	cf = frame(item)
	up = cf.to_3x3().col[0 if leg else 1].normalized()
	up = up if up.y > 0 else -up
	out = V((0, 0, -1)) if leg else V((1 if cf.translation.x > 0 else -1, 0, 0))
	z = -(out - up * out.dot(up)).normalized()
	return Matrix.Translation(cf.translation) @ Matrix((up.cross(z), up, z)).transposed().to_4x4()


def limb(k):
	name, item, _ = parts[k]
	f = along(item, name == "Shin")
	tufts = [f.inverted() @ v for n, it, on in parts if on == k and n in ("Fur", "Stripe") for v in shape("Leg" + n, it)[0]]
	assert tufts, name + " has no fur"
	return f, tufts


def lathe(profile, sink=0):  # round a limb: (how far up it, how far out)
	ys, rs = zip(*sorted(profile))
	return lambda a, y, off: V((math.sin(math.radians(a)) * (float(numpy.interp(y, ys, rs)) + off), y, -math.cos(math.radians(a)) * (float(numpy.interp(y, ys, rs)) + off)))


where = [(n, k) for k, (n, _, on) in enumerate(parts) if n in ("WeaponArm", "WeaponForearm", "Arm", "Forearm", "Shin")]
big = [(n, k) for n, k in where if n in ("Shin", "WeaponArm", "WeaponForearm")]  # and the left arm that is as big
for n in ("Arm", "Forearm"):
	big.append(max(((m, k) for m, k in where if m == n and frame(parts[k][1]).translation.x < 0), key=lambda m: frame(parts[m[1]][1]).translation.y))
frames = {k: limb(k) for _, k in big}


def girth(k):  # its fur: from, to, and how far out it is that far up
	tufts = frames[k][1]
	low, high = min(v.y for v in tufts), max(v.y for v in tufts)
	ys = numpy.linspace(low, high, 7)
	return low, high, [(y, max(math.hypot(v.x, v.z) for v in tufts if abs(v.y - y) <= (high - low) / 6)) for y in ys]


of = lambda name: next(k for n, k in big if n == name)
low, high, thick = girth(of("WeaponArm"))
r = max(r for _, r in thick)
def flared(profile):  # a lathe that sweeps out on the arm's outer side: (how far up it, how far out, how much further out there)
	ys, rs, outs = zip(*sorted(profile))
	return lambda a, y, off: lathe([(y, float(numpy.interp(y, ys, rs)) + float(numpy.interp(y, ys, outs)) * (0.5 + 0.5 * math.cos(math.radians(a))) ** 0.7)])(a, y, off)


dome = flared([(high + 0.12, 0.03, 0), (high + 0.08, r * 0.62, 0.06), (high - 0.03, r * 0.95, 0.18), (high - 0.16, r + 0.05, 0.34), (high - 0.24, r + 0.07, 0.5)])
slab("Shoulder", dome, ring(180, 22.5), [high - 0.24, high - 0.16, high - 0.03, high + 0.08, high + 0.12], 0.03, 0.05, STEEL)
slab("Shoulder", dome, ring(180, 22.5), [high - 0.26, high - 0.2], 0.05, 0.06, DARK)
slab("Shoulder", flared([(high - 0.2, r + 0.02, 0.24), (high - 0.46, r + 0.04, 0.36)]), ring(120, 20), [high - 0.46, high - 0.2], 0, 0.05, STEEL)
low, high, thick = girth(of("WeaponForearm"))
long, sleeve = high - low, lathe(thick)
slab("Bracer", sleeve, ring(180, 45), [low + long * 0.2, low + long * 0.8], 0, 0.05, STEEL)
for k in (0.2, 0.72):
	slab("Bracer", sleeve, ring(180, 45), [low + long * k, low + long * (k + 0.1)], 0.02, 0.05, DARK)
low, high, thick = girth(of("Shin"))
long, calf = high - low, lathe(thick)
for k in (0.3, 0.62):
	slab("Greave", calf, ring(180, 45), [low + long * k, low + long * (k + 0.12)], -0.03, 0.05, LEATHER)
slab("Greave", calf, ring(75, 25), [low + long * 0.12, low + long * 0.5, low + long * 0.95], 0.01, 0.06, STEEL)
slab("Greave", calf, ring(75, 25), [low + long * 0.88, low + long], 0.04, 0.06, DARK)

# --- the files
sizes = {}
for name, (verts, faces) in meshes.items():
	low, high = (V([pick(v[i] for v in verts) for i in range(3)]) for pick in (min, max))
	mid = (low + high) / 2
	sizes[name] = mid, high - low
	tris = [(t, c) for q, c in faces for t in ((q[0], q[1], q[2]), (q[0], q[2], q[3])) if (verts[t[1]] - verts[t[0]]).cross(verts[t[2]] - verts[t[0]]).length > 1e-7]
	assert all(math.isfinite(x) and abs(x) < 6 for v in verts for x in v), name
	with open(os.path.join(UPLOAD, f"BB_beearmor_{name}.obj"), "w", encoding="utf8", newline="\n") as f:
		f.write(f"o BB_beearmor_{name}\n" + "".join(f"v {mid.x - v.x:.6f} {v.y - mid.y:.6f} {mid.z - v.z:.6f}\n" for v in verts))
		f.write("".join(f"vt {(c % 4 + x) / 4:.4f} {(c // 4 + y) / 4:.4f}\n" for c in range(16) for x, y in ((0.4, 0.4), (0.6, 0.4), (0.5, 0.6))))
		f.write(f"g BB_beearmor_{name}\ns off\n" + "".join("f " + " ".join(f"{i + 1}/{c * 3 + k + 1}" for k, i in enumerate(t)) + "\n" for t, c in tris))
	print(name, len(tris), "triangles,", [round(x, 2) for x in high - low])
	assert len(tris) < 1000


def xml(on, piece, cf):
	fur, look = FURRY.get(piece), (f'<Content name="TextureID"><url>{COLORS}</url></Content>', matte.paint(COLORS))
	mid, size = sizes[piece]
	cf = cf @ Matrix.Translation(mid)
	at = "".join(f"<{t}>{v:.6f}</{t}>" for t, v in zip("XYZ", cf.translation)) + "".join(f"<R{i}{j}>{cf[i][j]:.7f}</R{i}{j}>" for i in range(3) for j in range(3))
	size = "".join(f"<{t}>{v:.5f}</{t}>" for t, v in zip("XYZ", size))
	return (f'<Item class="MeshPart"><Properties><string name="Name">{on}</string><bool name="Anchored">true</bool><bool name="CanCollide">false</bool><bool name="CanTouch">false</bool><bool name="CastShadow">false</bool>'
		f'<CoordinateFrame name="CFrame">{at}</CoordinateFrame><Color3uint8 name="Color3uint8">{0xFF000000 + (fur[0] << 16) + (fur[1] << 8) + fur[2] if fur else 4294967295}</Color3uint8><token name="Material">{matte.of(on, fur or ())}</token><Content name="MeshId"><url>{MESH_IDS[piece] or "BB_beearmor_" + piece}</url></Content>'
		f'{"" if fur else look[0]}<Vector3 name="InitialSize">{size}</Vector3><Vector3 name="size">{size}</Vector3></Properties>{matte.plain(fur) if fur else look[1]}</Item>\n')


bearer = next(i for i in re.split(r'(?=<Item class="MeshPart")', read("Bee Banner Bearer.rbxmx"))[1:] if '<string name="Name">Body</string>' in i)
his = lambda name: [i for i in re.split(r'(?=<Item class="MeshPart")', read("Bee Banner Bearer.rbxmx"))[1:] if f'<string name="Name">{name}</string>' in i]
top, flag = his("Head")[0], max(his("FlagArm"), key=lambda i: frame(i).translation.y)
assert (frame(top).translation - head).length < 0.01, "and so is his head"
assert (frame(bearer).translation - frame(body).translation).length < 0.01, "the Banner Bearer's body is the Bee's"
PLATE = {"WeaponArm": "Shoulder", "Arm": "Shoulder", "WeaponForearm": "Bracer", "Forearm": "Bracer", "Shin": "Greave"}
worn = [("Head", "Helmet", Matrix()), *(("Head", m, Matrix()) for m in FURRY), ("Body", "Chest", Matrix())]
on_limbs = [(n, PLATE[n], frames[k][0]) for n, k in big]
pauldrons = [w for w in on_limbs if w[1] == "Shoulder"]
SETS = {1: {"Bee": worn + pauldrons, "Bee Banner Bearer": worn + [("WeaponArm", "Shoulder", along(his("WeaponArm")[0])), ("FlagArm", "Shoulder", along(flag))]}, 2: {"Bee": worn + on_limbs}}
for n, wearers in SETS.items():
	with open(os.path.join(TRY or BUGS, f"Bee Armor {n}.rbxmx"), "w", encoding="utf8", newline="\n") as f:
		f.write(f'<roblox version="4">\n<Item class="Model"><Properties><string name="Name">Bee Armor {n}</string></Properties>\n')
		for who, suit in wearers.items():
			f.write(f'<Item class="Model"><Properties><string name="Name">{who}</string></Properties>\n' + "".join(xml(*w) for w in suit if TRY or MESH_IDS[w[1]]) + "</Item>\n")
		f.write("</Item>\n</roblox>\n")
print(sum(not i for i in MESH_IDS.values()), "of", len(MESH_IDS), "meshes wait for their IDs")
