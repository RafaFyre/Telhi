# Builds the Spider, the Spider Conclave's ordinary soldier (Rafa, 2026-12-28), from his sketch: a big boxy hood with four round eyes in the dark of it,
# four arms in baggy sleeves with bandaged hands, short bent legs, and a great curved blade strapped to his back. As tall as the Ant, without the blade.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --python-exit-code 1 -P tools/build-spider.py
#   ->  assets/models/spider/: meshes/<piece>.obj, Spider.blend, sheet.png (front, left, three-quarter, back), close.png (the sketch's view, larger), Spider.rbxmx (once MESH_IDS is filled)
#   -- bare: him without hood, pack, blades, sleeves and bandages, and since reshaped (Rafa, 2026-12-29): from the side two nubs, the head 30% of its width further forward and a rounder body behind; a mouth -> assets/models/spider-bare/
#   -- bare head-arms: the same, his big arms from the sides of his head -> assets/models/spider-bare-head-arms/
#   -- bare mandibles, -- bare head-arms mandibles: with the Spider Lord's mandibles, smaller -> ...-mandibles/
#   -- bare one-socket: the big and the small arm on a side share a shoulder, spread in a V -> assets/models/spider-bare-one-socket/
#   -- fluffy: Rafa's pick (2026-12-29): one socket and mandibles, the small arms' upper arms longer, his mouth behind the mandibles, dark fur painted all over (3D hairs were tried: "a porcupine that got dropped in oil") -> assets/models/spider-fluffy/
#   -- fluffy hooded: him in the first one's hood, cut to his new head and shoulders, and its backpack without the blade -> assets/models/spider-hooded/
#   -- fluffy helmet: him in the ants' kevlar helmet (helmet() in build-ant-armor.py), dark maroon with a black edge -> assets/models/spider-helmet/
#   Both wear the ants' basic clothes too: a canvas shirt with its sleeves rolled up, trousers, a belt and shoes (Rafa, 2026-12-29: "give em both base clothes")
#   What to upload for the two, each file once, goes in assets/models/big-bugs-upload/spider/, named BB_spider_<piece>. After the upload: the IDs go in big-bugs-upload/ids.txt; run both again for their .rbxmx
# The dagger is only for the pictures (meshes/gear): in the game a weapon comes from Gear.luau.
import math, os, shutil, sys
import xml.etree.ElementTree as ET
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bugparts
from beeparts import EYE, eye_molds, triangles
from mathutils.bvhtree import BVHTree
from obj_names import named
from rabbit_paint import noise
from bugparts import MODELS, Matrix, V, ball, blend, bpy, cut, egg, group, hand, hang, keep, limb, load, mold, molded, molds, np, painted, save, slab, stick, torso

FLUFFY = "fluffy" in sys.argv
HOODED, HELMET = "hooded" in sys.argv, "helmet" in sys.argv
assert FLUFFY and not (HOODED and HELMET) or not (HOODED or HELMET), "one outfit, on the fluffy one"
DRESSED = HOODED or HELMET
BARE, HEAD_ARMS = FLUFFY or "bare" in sys.argv, "head-arms" in sys.argv
MANDIBLES, ONE_SOCKET = FLUFFY or "mandibles" in sys.argv, FLUFFY or "one-socket" in sys.argv
assert BARE or not (HEAD_ARMS or MANDIBLES or ONE_SOCKET), "only the bare one has versions"
assert not (HEAD_ARMS and ONE_SOCKET), "the shared shoulder is on his body"
NAME = "Spider Hooded" if HOODED else "Spider Helmet" if HELMET else "Spider Fluffy" if FLUFFY else "Spider" + " Bare" * BARE + " Head Arms" * HEAD_ARMS + " One Socket" * ONE_SOCKET + " Mandibles" * MANDIBLES
CLOTH, SLEEVE, SKIN, TROUSER = (50, 49, 55), (38, 37, 42), (20, 19, 23), (29, 28, 33)
HOOD_CLOTH = CLOTH
if BARE:  # lighter than in the dark of his hood, so his shape reads
	SKIN = CLOTH = TROUSER = (40, 37, 38) if FLUFFY else (58, 53, 62)
FUR = (12, 11, 12), (36, 33, 34), (64, 59, 60), (104, 97, 96)  # his fur, from its roots to its tips
FUR_PICTURE = ""  # its uploaded TextureID
MAROON, BLACK_EDGE = (58, 15, 20), (22, 20, 22)  # his helmet (Rafa: "dark maroon with a black edge")
CLOTHES_PICTURE = ""  # and of the picture with all the clothes on it, one for each outfit
JAWS, LIP = (64, 59, 60) if FLUFFY else SKIN, (84, 70, 70)  # lighter, or they'd be lost in his fur
WHITE, BLACK, WRAP = (245, 242, 235), (8, 6, 10), (212, 206, 192)
STEEL, DARK_STEEL, LEATHER, BRASS = (122, 124, 130), (78, 80, 87), (128, 72, 26), (184, 136, 58)
if DRESSED:  # Rafa: "Instead of brown, use grey and black as secondary colors for the clothes; silver for the metals"
	LEATHER, BRASS = (98, 98, 104), (186, 188, 194)  # the pack's straps; buckle and studs
	SHIRT, TROUSERS = (HOOD_CLOTH,) * 2 if HOODED else ((112, 111, 117), (50, 49, 54))  # (the hooded one's clothes and hood are one color)
	BELT, SHOES = ((98, 98, 104), (70, 70, 76)) if HOODED else ((34, 33, 37), (40, 39, 44))
	CHIN_STRAP = (128, 127, 132)
MESH_IDS = {"Round": "rbxassetid://81970724207068", "Eyelid": "rbxassetid://84660014598646"} | dict.fromkeys(  # the bees', already uploaded
	("Body", "Head", "UpperArm", "RightForearm", "LeftForearm") if BARE else ("Body", "Hood", "Head", "Sleeve", "Cuff", "RightHand", "LeftHand", "Wrap", "Pack", "Strap", "BackBlade", "BackEdge"), "")
if FLUFFY:
	MESH_IDS["Toe"] = ""
if DRESSED:
	MESH_IDS |= dict.fromkeys(("Shirt", "Seat", "Sleeve", "Roll", "Shoe", "Sole", "Belt", "Buckle") + (("Hood", "Pack", "Strap", "Harness") if HOODED else ("Helmet", "HelmetRim", "ChinStrap", "Trouser")), "")
	sew = {"__file__": os.path.join(os.path.dirname(os.path.abspath(__file__)), "build-ant-armor.py"), "__name__": "part"}  # the ants' colors, boots and helmet
	with open(sew["__file__"], encoding="utf8") as f:
		exec(f.read().split("# --- 1: basic clothes")[0], sew)
if MANDIBLES:  # the Spider Lord's, already uploaded
	MESH_IDS |= {"Mandible": "rbxassetid://78495232653937", "MandibleTip": "rbxassetid://103232952324301", "Pincer": "rbxassetid://72968832772282"}

UPLOAD = os.path.join(MODELS, "big-bugs-upload")
if FLUFFY:
	with open(os.path.join(UPLOAD, "ids.txt"), encoding="utf8") as f:
		IDS = dict(l.strip().split(" = ") for l in f if " = " in l)
	NEW = [piece for piece, uploaded in MESH_IDS.items() if not uploaded]
	MESH_IDS |= {piece: IDS.get("BB_spider_" + piece, "") for piece in NEW}
	SHEET = "HoodedClothes" if HOODED else "HelmetClothes"
	FUR_PICTURE, CLOTHES_PICTURE = (IDS.get(f"BB_spider_{name}.png", "") for name in ("Fur", SHEET))

# Measured off the sketch, blown up four times: 174 of its pixels to a stud, the ground at 945
up = lambda py: (945 - py) / 174



def paint_fur(grows, size=1024):
	# One picture of soft fur for all these pieces: piece -> (the way its hair lies, how lit it is: functions of its points, n x 3; how long a hair is).
	# Thousands of single hairs, each brushed on along the surface itself, so none stops at a seam: dark at its root, paler to its tip, over the tips of those behind it
	verts, tris, of = [], [], []
	for k, piece in enumerate(grows):
		vs, ts = triangles(piece)
		molds[piece] = (molds[piece][0], [list(t) for t in ts], *molds[piece][2:])
		tris += [[len(verts) + i for i in t] for t in ts]
		verts += vs
		of += [k] * len(ts)
	me = bpy.data.meshes.new("All")
	me.from_pydata(verts, [], tris)
	me.shade_smooth()
	ob = bpy.data.objects.new("All", me)
	bpy.context.scene.collection.objects.link(ob)
	bpy.context.view_layer.objects.active = ob
	ob.select_set(True)
	me.uv_layers.new(name="UVMap")
	bpy.ops.object.mode_set(mode="EDIT")
	bpy.ops.mesh.select_all(action="SELECT")
	bpy.ops.uv.smart_project(angle_limit=math.radians(75), island_margin=0.004)
	bpy.ops.object.mode_set(mode="OBJECT")
	uvs = np.array([l.uv[:] for l in me.uv_layers[0].data]).reshape(-1, 3, 2)
	P, T = np.array(verts), np.array(tris)
	bpy.data.objects.remove(ob)
	which = np.full((size, size), -1)
	for t, corners in enumerate(uvs * size - 0.5):
		low, high = np.maximum(np.floor(corners.min(0)).astype(int), 0), np.minimum(np.ceil(corners.max(0)).astype(int), size - 1)
		x, y = np.meshgrid(np.arange(low[0], high[0] + 1), np.arange(low[1], high[1] + 1))
		(ax, ay), (bx, by), (cx, cy) = corners
		area = (bx - ax) * (cy - ay) - (cx - ax) * (by - ay)
		if abs(area) < 1e-9:
			continue
		b, c = ((x - ax) * (cy - ay) - (cx - ax) * (y - ay)) / area, ((bx - ax) * (y - ay) - (x - ax) * (by - ay)) / area
		inside = (b >= -0.01) & (c >= -0.01) & (b + c <= 1.01)
		which[y[inside], x[inside]] = t
	picture, rng = np.zeros((size, size, 3)) + np.array(FUR[0]) / 255, np.random.default_rng(4)
	unit = lambda v: v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)
	areas = np.linalg.norm(np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]]), axis=1) / 2
	a, b = uvs[:, 1] - uvs[:, 0], uvs[:, 2] - uvs[:, 0]
	fine = size * math.sqrt(abs(a[:, 0] * b[:, 1] - a[:, 1] * b[:, 0]).sum() / 2 / areas.sum())  # texels to a stud
	for k, (way_of, lit_of, long) in enumerate(grows.values()):
		mine = np.nonzero(np.array(of) == k)[0]
		count = int(areas[mine].sum() * 1.6 * fine / long)
		t = rng.choice(mine, count, p=areas[mine] / areas[mine].sum())
		u, v = np.sort(rng.random((2, count)), axis=0)[..., None]
		p = P[T[t, 0]] * u + P[T[t, 1]] * (v - u) + P[T[t, 2]] * (1 - v)
		n = unit(np.cross(P[T[t, 1]] - P[T[t, 0]], P[T[t, 2]] - P[T[t, 0]]))
		way = unit(way_of(p)) + 1.3 * np.stack([noise(p, 6, k * 9 + i) - 0.5 for i in range(3)], -1) + rng.normal(0, 0.22, (count, 3))  # in tufts, no two hairs quite alike
		way = unit(way - n * (way * n).sum(1, keepdims=True))
		bend = np.cross(n, way) * rng.normal(0, 0.25, (count, 1))
		pale = np.clip(0.52 + rng.normal(0, 0.13, count) + 0.35 * (noise(p, 7, 5) - 0.5) + 0.3 * (rng.random(count) < 0.04), 0, 1) * lit_of(p)
		order = np.argsort(rng.normal(0, 0.5, count) * long - (p * way).sum(1))
		p, way, bend, pale = p[order], way[order], bend[order], pale[order]
		far = np.linspace(0, 1, int(long * fine * 1.2))
		reach = long * rng.uniform(0.6, 1.2, (count, 1, 1)) * far[None, :, None]
		points = p[:, None] + way[:, None] * reach + bend[:, None] * reach * far[None, :, None]
		skin = BVHTree.FromPolygons(P.tolist(), T[mine].tolist())
		hits = [skin.find_nearest(q)[0::2] for q in points.reshape(-1, 3).tolist()]
		q, t = np.array([h[0][:] for h in hits]), mine[[h[1] for h in hits]]
		a, b, c = P[T[t, 1]] - P[T[t, 0]], P[T[t, 2]] - P[T[t, 0]], q - P[T[t, 0]]  # where on its triangle, so where on the picture
		aa, ab, bb, ca, cb = ((i * j).sum(1) for i, j in ((a, a), (a, b), (b, b), (c, a), (c, b)))
		under = np.maximum(aa * bb - ab * ab, 1e-12)
		i, j = ((bb * ca - ab * cb) / under)[:, None], ((aa * cb - ab * ca) / under)[:, None]
		at = (uvs[t, 0] * (1 - i - j) + uvs[t, 1] * i + uvs[t, 2] * j) * size - 0.5
		v = (pale[:, None] * (0.12 + 0.88 * far[None] ** 0.8)).ravel()
		color = np.stack([np.interp(v, (0, 0.35, 0.7, 1), c) for c in zip(*FUR)], -1) / 255
		thick = np.tile(far < 0.6, count)
		x, y = np.clip(np.round(at).astype(int), 0, size - 2).T
		spots = [(y, x, np.ones(len(x), bool)), (y, x + 1, thick), (y + 1, x, thick)]
		ys, xs, on = (np.stack(c, 1).ravel() for c in zip(*spots))  # hair by hair, so a later one lies over the earlier
		on &= which[ys, xs] >= 0
		picture[ys[on], xs[on]] = np.repeat(color, 3, 0)[on]
	done = which >= 0
	picture[~done] = picture[done].mean(0)
	for _ in range(8):  # run over its edges, so none shows as a line
		around = [(np.roll(picture * done[..., None], a, i), np.roll(done, a, i)) for i in (0, 1) for a in (1, -1)]
		count = sum(d.astype(int) for _, d in around)
		new = ~done & (count > 0)
		picture[new] = (sum(q for q, _ in around) / np.maximum(count, 1)[..., None])[new]
		done |= new
	picture = np.dstack([picture, np.ones((size, size))])
	for k, piece in enumerate(grows):
		painted[piece] = picture, uvs[np.array(of) == k].reshape(-1, 2), FUR_PICTURE


# --- the clothes' picture, PlayStation 2 style (Rafa), as the Spider Lord's robe: a few texels to a stud, 15-bit color, dithered, the light, folds and seams painted on
ATLAS = np.zeros((256, 512, 4)) + 1
CELLS = {  # piece -> its place on it, in texels: left, bottom, wide, tall
	"Hood": (0, 0, 256, 112), "Shirt": (0, 112, 256, 56), "Seat": (0, 168, 256, 32), "Sleeve": (0, 200, 64, 48), "Trouser": (64, 200, 64, 48), "Shoe": (128, 200, 64, 48), "Roll": (192, 200, 64, 24), "Belt": (0, 248, 256, 8),
	"Pack": (256, 0, 128, 64), "Strap": (256, 64, 128, 16), "Harness": (256, 80, 128, 16), "ChinStrap": (256, 96, 128, 16), "HelmetRim": (256, 112, 128, 8), "Buckle": (384, 0, 32, 32), "Helmet": (256, 128, 128, 128)}
TURNS = 1.25  # a wrapped cell goes this many times round, so a face on the seam has somewhere to lie
rng = np.random.default_rng(7)


def dithered(c):  # as few shades as 15-bit color has. By how light it is, not red, green and blue each: that turned the greys brown
	bayer = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) / 16 - 0.47
	light = c.max(-1, keepdims=True)
	return np.clip(c / np.maximum(light, 1e-6) * np.maximum(np.round(light * 31 + np.tile(bayer, (c.shape[0] // 4, c.shape[1] // 4))[..., None]), 1) / 31, 0, 1)


def fill(piece, color, light, mark=None, marks=None):  # paints its cell; marks: how much of the color `mark` lies where
	left, low, wide, tall = CELLS[piece]
	c = np.array(color) / 255 * (light * (1 + rng.normal(0, 0.05, light.shape)))[..., None]  # (grain)
	if mark:
		c += (np.array(mark) / 255 * np.clip(light, 0.6, 1.1)[..., None] - c) * marks[..., None]
	ATLAS[low:low + tall, left:left + wide, :3] = dithered(np.clip(c, 0, 1))


def wrap(piece, color, folds=0, way=0.0, spread=0.4, at=(0.5, 0.3), stitch=None, dark=0.68):
	# Wrapped round the piece from the middle of its back, its height up the picture. folds: how many creases, leaning about `way` from upright, most of them about `at` of its height; stitch: heights with a row of stitches
	verts, faces, _, size = molds[piece]
	left, low, wide, tall = CELLS[piece]
	round_him = math.pi * (size.x + size.z) / 2
	x, y = np.meshgrid((np.arange(wide) + 0.5) / wide * TURNS * round_him, (np.arange(tall) + 0.5) / tall * size.y)
	light = np.interp(y / size.y, (0, 0.5, 1), (dark, 0.97, 1.12))
	for _ in range(folds):  # a dark valley with a lit ridge beside it, fading at its ends
		cx, cy, a, long, thick, deep = rng.uniform(0, round_him), rng.normal(*at) * size.y, rng.normal(way, spread) * rng.choice((1, -1)), rng.uniform(0.16, 0.42) * min(1.6, size.y), rng.uniform(0.035, 0.07), rng.uniform(0.2, 0.42)
		dx, dy = (x - cx + round_him / 2) % round_him - round_him / 2, y - cy
		s, t = dx * math.sin(a) + dy * math.cos(a), dx * math.cos(a) - dy * math.sin(a)
		t = t + 0.25 * s * s / long  # bent a little
		light = light * (1 + np.exp(-(s / long) ** 2) * (deep * 0.6 * np.exp(-((t - 1.6 * thick) / thick) ** 2) - deep * np.exp(-(t / thick) ** 2)))
	marks = np.zeros_like(x)
	for h in stitch or ():  # the seam under them is a dark line
		row = min(tall - 2, max(1, round(h / size.y * tall)))
		light[row - 1] *= 0.6
		marks[row] = (np.arange(wide) % 4 < 2) * 0.75
	fill(piece, color, light, (150, 150, 156), marks)
	uvs = []
	for f in faces:
		mid = sum((verts[k] for k in f), V((0, 0, 0)))
		turn = lambda v, near=None: math.atan2(-v.x, v.z) / math.tau % 1 if near is None else near + (math.atan2(-v.x, v.z) / math.tau - near + 0.5) % 1 - 0.5
		near = turn(mid)
		for k in f:
			u = min(1, max(0, (turn(verts[k], near) + 0.125) / TURNS))  # the seam's overlap, half on each side
			uvs.append(((left + 0.5 + u * (wide - 1)) / 512, (low + 0.5 + (verts[k].y / size.y + 0.5) * (tall - 1)) / 256))
	painted[piece] = ATLAS, uvs, CLOTHES_PICTURE


def paint_buckle():  # a silver frame, its tongue across it
	left, low, wide, tall = CELLS["Buckle"]
	x, y = np.meshgrid(np.linspace(-1, 1, wide), np.linspace(-1, 1, tall))
	edge = np.maximum(abs(x), abs(y))
	light = np.where(edge > 0.62, 1 + 0.14 * np.sign(y - x), np.where(abs(y) < 0.16, 0.95, 0.3))
	fill("Buckle", BRASS, light)
	size = molds["Buckle"][3]
	painted["Buckle"] = ATLAS, lambda p: ((left + 0.5 + (p.x / size.x + 0.5) * (wide - 1)) / 512, (low + 0.5 + (p.y / size.y + 0.5) * (tall - 1)) / 256), CLOTHES_PICTURE


def paint_helmet(middle):  # seen from straight above, its edge near the cell's: rough matte paint, lighter on top, worn and scratched
	left, low, wide, tall = CELLS["Helmet"]
	x, y = np.meshgrid((np.arange(wide) + 0.5) / wide - 0.5, (np.arange(tall) + 0.5) / tall - 0.5)
	light, worn = np.interp(np.hypot(x, y), (0, 0.2, 0.36, 0.45), (1.35, 1.15, 0.9, 0.62)), np.zeros_like(x)
	for _ in range(26):  # soft patches
		cx, cy, r = *rng.uniform(-0.45, 0.45, 2), rng.uniform(0.03, 0.09)
		light *= 1 + rng.uniform(-0.14, 0.14) * np.exp(-((x - cx) ** 2 + (y - cy) ** 2) / r ** 2)
	for _ in range(14):  # scratches
		cx, cy, a, long = *rng.uniform(-0.38, 0.38, 2), rng.uniform(0, math.pi), rng.uniform(0.008, 0.02)
		s, t = (x - cx) * math.cos(a) + (y - cy) * math.sin(a), (y - cy) * math.cos(a) - (x - cx) * math.sin(a)
		worn = np.maximum(worn, (abs(s) < long) * np.clip(1 - abs(t) * wide / 0.9, 0, 1) * 0.55)
	fill("Helmet", MAROON, light, (104, 62, 64), worn)

	def where(p):
		q = p - middle
		out, a = 0.44 * min(1, math.atan2(math.hypot(q.x, q.z), q.y) / 1.95), math.atan2(q.z, q.x)
		return (left + (0.5 + math.cos(a) * out) * wide) / 512, (low + (0.5 + math.sin(a) * out) * tall) / 256
	painted["Helmet"] = ATLAS, where, CLOTHES_PICTURE


# --- under the hood: a round belly that hangs out below it
# The bare one's is a ball, its back flattened to the line Rafa drew on his side view (2026-12-29): (height, how far back)
BACK_LINE = [(0.64, 0.2), (0.66, 0.42), (0.72, 0.58), (0.87, 0.68), (1.2, 0.75), (1.52, 0.72), (1.93, 0.6), (2.15, 0.47), (2.24, 0.35), (2.3, 0.15)]
FRONT_LINE = [(y, 0.2 - 0.75 * math.sqrt(max(0, 1 - ((y - 1.47) / 0.83) ** 2))) for y in (0.64, 0.66, 0.72, 0.87, 1.2, 1.52, 1.93, 2.15, 2.24, 2.3)]
mold("Body", (-1, 0.3, -0.9), (1, 3, 1.2), 0.05, torso([(0.64, 0.78), (1.47, 0.78), (2.3, 0.78)], FRONT_LINE, BACK_LINE, 2.3, 1.47, 1.47, 0.64) if BARE else lambda p, step: blend(egg(p, (0, 1.2, 0), (0.62, 0.56, 0.56)), egg(p, (0, 1.9, 0.1), (0.7, 0.8, 0.5)), 0.2), 220, 1)
body = molded("Body", "Body", SKIN)


def sewn(name, color, about=V((0, 0, 0))):  # what the ants' script just made in this color, as one piece
	verts, faces = [], []
	for me in (p["ob"].data for p in sew["pieces"] if p["color"] == color and "Left" not in p["ob"].name):
		faces += [[len(verts) + i for i in f.vertices] for f in me.polygons]
		verts += [v.co - about for v in me.vertices]
	keep(name, verts, faces)


if DRESSED:
	def trunk(more):  # his body, this much bigger all round
		grown = lambda line, out: [(1.47 + (y - 1.47) * (0.83 + more) / 0.83, z + out) for y, z in line]
		return torso([(0.64 - more, 0.78 + more), (1.47, 0.78 + more), (2.3 + more, 0.78 + more)], grown(FRONT_LINE, -more), grown(BACK_LINE, more), 2.3 + more, 1.47, 1.47, 0.64 - more)

	def shirt(p, step):  # close on him, and straight down from his widest
		x, y, z = p
		return np.maximum(trunk(0.065)((x, np.maximum(y, 1.3), z), step), 1.04 - y)
	mold("Shirt", (-1.1, 0.8, -1), (1.1, 2.6, 1.1), 0.04, shirt, 340)
	mold("Seat", (-1.1, 0.3, -1), (1.1, 1.6, 1.1), 0.04, lambda p, step: np.maximum(trunk(0.045)(p, step), p[1] - 1.2), 170)
	molded("Shirt", "Shirt", SHIRT, body)
	molded("Seat", "Seat", TROUSERS, body)

# --- the hood: a box of cloth with its corners worn round, wider at the hem, drawn in folds round a big opening
HOOD, FACE = V((0, 2.38, 0)), -0.1  # FACE: the middle of the opening, below the hood's
DEEP = 0.66  # half the bare head, front to back
AHEAD = V((0, 0, -0.3 * 2 * DEEP if BARE else 0))


def opening(x, y):  # how far outside it, in studs
	y = y - FACE + 0.12 * x * x - 0.05 * np.sin(x * 2.2 + 0.6)  # it droops at its corners, a little to one side
	return ((abs(x) / (0.96 - 0.09 * y)) ** 3 + (abs(y) / np.where(y > 0, 0.83, 0.74)) ** 3) ** (1 / 3) * 0.85 - 0.85


def hood(p, step):
	x, y, z = p
	wide, deep = np.interp(y, (-1.25, -0.4, 1.22), (1.2, 1.17, 0.94)), np.interp(y, (-1.25, 0.2, 1.22), (0.86, 0.8, 0.62))
	d = ((abs(x / wide) ** 4 + abs(y / 1.24) ** 4 + abs(z / deep) ** 4) ** 0.25 - 1) * 0.78
	off, ahead = opening(x, y), np.clip((-0.25 - z) / 0.3, 0, 1)
	a, turn = np.arctan2(x, -z), np.arctan2(y - FACE, x)
	crease = lambda at, wide: np.exp(-((off - at) / wide) ** 2)
	d = d - ahead * (0.045 + 0.02 * np.sin(turn * 3)) * crease(0.05, 0.06)  # its edge
	d = d + ahead * (0.05 * crease(0.17 + 0.05 * np.sin(turn * 2 + 0.8), 0.045) + 0.045 * crease(0.36 + 0.07 * np.sin(turn * 3), 0.05))  # drapes round it, no two alike
	hangs = a * 7 + y * 1.4 + 0.8 * np.sin(y * 2)
	d = d + (1 - ahead) * 0.06 * (1 - 2 * abs(np.sin(hangs / 2))) * np.clip((1.1 - y) / 1.1, 0, 1)  # it hangs in sharp folds at the sides and behind
	hem = -1.16 + 0.06 * np.sin(a * 7 + 1)
	if HOODED:  # long in front, over his chin; up over his shoulders, clear of his arms, and down on his back
		hem = hem + np.interp(z, (-0.3, 0.12), (0.06, 0.78))
	d = np.maximum(d, hem - y)  # an uneven hem
	return np.maximum(d, -np.maximum(off, z + 0.12))


if BARE:  # a wide, round head, as big as the hood allows
	mold("Head", (-1.2, -1.1, -1), (1.2, 1.1, 1), 0.05, lambda p, step: egg(p, (0, 0, 0), (0.98, 0.84, DEEP)), 420 if FLUFFY else 260)
	head = molded("Head", "Head", SKIN, frame=Matrix.Translation(HOOD + AHEAD + V((0, FACE, 0))))
	MOUTH = V((0, -0.4, -DEEP * 0.86)) if FLUFFY else V((0, -0.42, -DEEP * 0.83))  # from the head's middle. The fluffy one's is behind his mandibles, where they meet, as a real spider's (Rafa)
	ball("Mouth", HOOD + AHEAD + V((0, FACE, 0)) + MOUTH, (0.46, 0.07, 0.14), BLACK, head)
	if FLUFFY:
		ball("Lip", HOOD + AHEAD + V((0, FACE, 0.045)) + MOUTH, (0.62, 0.17, 0.16), LIP, head)
	if HOODED:
		mold("Hood", (-1.5, -1.5, -1.2), (1.5, 1.5, 1.2), 0.035, hood, 1000, 1)
		molded("Hood", "Hood", HOOD_CLOTH, head, Matrix.Translation(HOOD + AHEAD))
	if HELMET:
		at = HOOD + AHEAD + V((0, FACE, 0))
		sew.update(SET=4, HEAD=at, SKULL=sew["about"](Matrix.Translation(at), (0.98, 0.84, DEEP), 2), sockets=lambda *a: None)  # (he has no antennae)
		sew["helmet"](0.88, (1.17, 0.88, 1.0, 0.84), (0, 0.24, -0.03))
		for name, color in (("Helmet", MAROON), ("HelmetRim", BLACK_EDGE)):
			sewn(name, sew["OLIVE" if name == "Helmet" else "RIM"])
			molded(name, name, color, head)
else:
	mold("Hood", (-1.5, -1.5, -1.2), (1.5, 1.5, 1.2), 0.035, hood, 1000, 1)
	mold("Head", (-1.1, -1.1, -0.5), (1.1, 1.1, 0.5), 0.05, lambda p, step: np.maximum(opening(p[0], p[1] + FACE) - 0.04, abs(p[2]) - 0.28), 180)  # fills the opening, just into the cloth
	head = molded("Head", "Head", BLACK, frame=Matrix.Translation(HOOD + V((0, FACE, -0.33))))
	molded("Hood", "Hood", CLOTH, head, Matrix.Translation(HOOD))

# --- four eyes in a row that bends round his face, the inner two bigger and higher. Lids: clear till he blinks (BugFace's Roll)
eye_molds()
LID = 1.05 if FLUFFY else 1  # roomier, or his pupils poke through
for s, side in ((1, "Right"), (-1, "Left")):
	for x, y, z, size, turn in ((0.27, up(518), -0.62, 0.54, 0.05), (0.65, up(548), -0.56, 0.45, 0.3)):
		at, look = V((s * x, y, z)) + AHEAD, Matrix.Rotation(-s * turn, 4, "Y")
		ball("Eye", at, size, WHITE, head, look, "Round")
		ball("Pupil", at + look.to_3x3() @ V((0, -0.01, (-0.42 if FLUFFY else -0.44) * size)), (size * 0.56, size * 0.56, size * (0.2 if FLUFFY else 0.22)), BLACK, head, look, "Round")
		lid = molded(side + " Eyelid", "Eyelid", CLOTH, head, Matrix.Translation(at) @ look, (size / EYE * LID,) * 3)
		lid["clear"], lid["roll"] = 1, 1.25
		if FLUFFY:  # and one from below to meet it, or some white shows under a shut lid
			lid = molded(side + " Lower Eyelid", "Eyelid", CLOTH, head, Matrix.Translation(at) @ look @ Matrix.Rotation(-0.87, 4, "X") @ Matrix.Rotation(math.pi, 4, "Z"), (size / EYE * LID,) * 3)
			lid["clear"], lid["roll"] = 1, -0.55

if MANDIBLES:  # the Spider Lord's meshes, each where it sits on his head in the game's model of him, shrunk by the height of their heads
	SMALLER, LORDS_HEAD = 0.55 if FLUFFY else 0.64, V((0, 11.2, -0.45))  # (HEAD in build-spider-lord.py)
	JAW = HOOD + AHEAD + V((0, FACE + (0.17 if FLUFFY else 0), -0.13))  # forward, or his rounder face would swallow them
	for piece in ("Mandible", "MandibleTip", "Pincer"):
		keep(piece, *load(f"spider-lord/meshes/{piece}.obj", (0, 0, 0)))
	PIECES = {"Mandible": ("Mandible", JAWS), "Mandible Tip": ("MandibleTip", JAWS), "Pincer": ("Pincer", BLACK)}

	def mandibles(item, parent):
		for it in item.findall("Item"):
			name = it.findtext("Properties/string[@name='Name']")
			it_is, onto = PIECES.get(name.removeprefix("Right ").removeprefix("Left ")), parent
			if it_is:
				at = {e.tag: float(e.text) for e in it.find("Properties/CoordinateFrame")}
				turned_back = Matrix([[at[f"R{i}{j}"] for j in range(3)] for i in range(3)]).to_4x4() @ Matrix.Rotation(-math.pi, 4, "Y")  # (placed() in bugparts.py)
				onto = molded(name, it_is[0], it_is[1], parent, Matrix.Translation(JAW + (V((at["X"], at["Y"], at["Z"])) - LORDS_HEAD) * SMALLER) @ turned_back, (SMALLER,) * 3)
				if it_is[0] == "Mandible":  # its top end, where it is set in his face: BugAnim opens it there (Walk.gaits' chew)
					onto["joint"] = V((0, onto["size"].y * 0.4, 0))
			mandibles(it, onto)

	mandibles(ET.parse(os.path.join(MODELS, "..", "..", "src", "shared", "Models", "Bugs", "Spider Lord.rbxmx")).getroot(), head)

# --- arms: a baggy sleeve in two pieces, and a bandaged hand. Each piece hangs from its joint down -Y
UPPER, LOWER = 0.8, 0.62
creased = lambda p, size: size * np.sin((p[1] + 0.45 * p[0] * np.sin(p[1] * 5 + 1) + 0.3 * p[2]) * math.tau / 0.31)  # slanting folds, uneven
if BARE:  # in one piece, hand and all, as the other bugs' are
	mold("UpperArm", (-0.4, -1.1, -0.4), (0.4, 0.4, 0.4), 0.03, lambda p, step: limb(p, (0, 0, 0), (0, -UPPER, 0), 0.17, 0.14), 90)
	for side, thumb in (("Right", -1), ("Left", 1)):
		mold(side + "Forearm", (-0.5, -1.4, -0.35), (0.5, 0.35, 0.5), 0.016, lambda p, step: blend(blend(limb(p, (0, 0, 0), (0, -LOWER, 0), 0.145, 0.115), egg(p, (0, -0.22, 0), (0.17, 0.3, 0.17)), 0.08), hand(p, -LOWER, 0.36, thumb, 0.9), 0.08), 320, 1)
	if FLUFFY:
		mold("Toe", (-0.3, -0.3, -0.45), (0.3, 0.3, 0.45), 0.02, lambda p, step: egg(p, (0, 0, 0), (0.125, 0.11, 0.28)), 90)
	if DRESSED:  # one sleeve for his upper arms, thighs and shins; its roll has a round top, so no fur shows at a bent elbow
		mold("Sleeve", (-0.4, -1.1, -0.4), (0.4, 0.4, 0.4), 0.03, lambda p, step: limb(p, (0, 0, 0), (0, -UPPER, 0), 0.215, 0.185), 90)
		if HELMET:  # the same again: a piece wears one picture, and these are another color
			molds["Trouser"] = molds["Sleeve"]
		mold("Roll", (-0.4, -0.5, -0.4), (0.4, 0.4, 0.4), 0.025, lambda p, step: np.minimum(slab((np.sqrt(p[0] ** 2 + p[2] ** 2), p[1], 0), (0, -0.1, 0), (0.235, 0.12, 1), 0.06), egg(p, (0, 0, 0), (0.22, 0.22, 0.22))), 110)
else:
	mold("Sleeve", (-0.5, -1.3, -0.5), (0.5, 0.5, 0.5), 0.03, lambda p, step: limb(p, (0, 0, 0), (0, -UPPER, 0), 0.21, 0.31) + creased(p, 0.028), 130)
	mold("Cuff", (-0.5, -1.1, -0.5), (0.5, 0.5, 0.5), 0.03, lambda p, step: np.maximum(limb(p, (0, 0, 0), (0, -LOWER, 0), 0.28, 0.23) + creased(p, 0.024), -LOWER - 0.02 - p[1]), 120)
	for side, thumb in (("Right", -1), ("Left", 1)):
		mold(side + "Hand", (-0.5, -0.8, -0.35), (0.5, 0.3, 0.5), 0.016, lambda p, step: blend(limb(p, (0, 0.12, 0), (0, -0.08, 0), 0.13, 0.13), hand(p, -0.04, 0.38, thumb, 1.35), 0.06), 220, 1)
	# Two turns of bandage
	mold("Wrap", (-0.4, -0.3, -0.3), (0.4, 0.3, 0.3), 0.016, lambda p, step: np.minimum(*[slab((p[0], p[1] + t * 0.12 * p[0], p[2]), (0, t * 0.075, 0), (0.215, 0.055, 0.135), 0.05) for t in (1, -1)]), 88)


def arm(name, main, s, shoulder, elbow, wrist, size=1):
	side = "Right" if s > 0 else "Left"
	shoulder, elbow, wrist = (V((s * x, y, z)) for x, y, z in (shoulder, elbow, wrist))
	assert (elbow - shoulder).cross(wrist - elbow).x > 0, "the elbow folds forward (BugAnim bends it the way it's bent at rest)"
	g = group(side + name)
	if BARE:
		for name, piece, at, scale in (("Arm", "UpperArm", hang(shoulder, elbow), (size, (elbow - shoulder).length / UPPER, size)),
				("Forearm", side + "Forearm", hang(elbow, wrist) @ Matrix.Rotation(s * -1.2, 4, "Y"), (size, (wrist - elbow).length / LOWER, size))):
			bone = molded("Weapon" * main + name, piece, SKIN, g, at, scale)
			if DRESSED:
				molded("Sleeve", "Sleeve" if piece == "UpperArm" else "Roll", SHIRT, bone, at, scale)
		return
	upper = molded("WeaponArm" if main else "Arm", "Sleeve", SLEEVE, g, hang(shoulder, elbow), (size, (elbow - shoulder).length / UPPER, size))
	at = hang(elbow, wrist) @ Matrix.Rotation(s * -1.2, 4, "Y")  # thumbs forward, palms to his sides
	fore = molded("WeaponForearm" if main else "Forearm", "Cuff", SLEEVE, g, at, (size, (wrist - elbow).length / LOWER, size))
	at = at @ Matrix.Translation((0, -(wrist - elbow).length, 0))
	molded("Hand", side + "Hand", SKIN, fore, at, (size,) * 3)
	molded("Wrap", "Wrap", WRAP, fore, at @ Matrix.Translation(V((0, -0.2, 0)) * size), (size,) * 3)
	return at


for s in (1, -1):
	SOCKET = (0.62, 1.74, 0.1)
	on_head = [V(at) + AHEAD for at in ((0.93, 2.2, 0.12), (1.5, 1.66, 0.2), (1.6, 1.08, -0.08))]
	grip = arm("Arm", s > 0, s, *(SOCKET, (1.38, 1.56, 0.18), (1.64, 1.0, -0.08)) if ONE_SOCKET else ((0.62, 1.88, 0.14), (1.24, 1.46, 0.22), (1.38, 0.9, -0.06)) if BARE and not HEAD_ARMS else on_head)
	if s > 0:
		held = grip
	arm("LowerArm", False, s, *(SOCKET, (1.16, 1.21, 0), (1.25, 0.93, -0.26)) if FLUFFY else (SOCKET, (0.95, 1.27, 0), (1.03, 1.0, -0.26)) if ONE_SOCKET else ((0.5, 1.45, -0.2), (0.93, 1.2, -0.12), (1.0, 0.98, -0.36)), 0.6)  # the hands clear of his knees

	# --- legs: a crouch, the knee well forward of the hip; long pointed feet, a bandage round each shin
	g = group(("Right" if s > 0 else "Left") + "Leg")
	hip, knee, ankle = V((s * 0.42, 1.02, 0.05)), V((s * 0.72, 0.7, -0.38)), V((s * 0.68, 0.17, 0.06))
	thigh = stick("Leg", hip, knee, 0.29, TROUSER, g)
	ball("Hip", hip, 0.32, TROUSER, thigh)
	shin = stick("Shin", knee, ankle, 0.23, TROUSER, g)
	ball("Knee", knee, (1.26, 1.43, 0.56) if FLUFFY else 0.3, TROUSER, shin, piece="Toe" if FLUFFY else "Ball")  # furry too, or it shows as a bald patch
	if FLUFFY:  # furry sleeves over the plain rods: the upper arm's mesh, to the size of each
		for bone, a, b, wide in ((thigh, hip, knee, 1.12), (shin, knee, ankle, 0.96)):
			molded(*("Trouser", "Trouser" if HELMET else "Sleeve", TROUSERS) if DRESSED else ("Leg Fur", "UpperArm", SKIN), bone, hang(a, b), (wide, (b - a).length / UPPER * (0.9 if DRESSED and bone is shin else 1), wide))  # (his trousers end in his shoes)
	if DRESSED:  # the ants' shoes, over both toes. (Foot: they bend at the ankle)
		if s > 0:
			sew.update(SET=5, ankle=ankle, pieces=[], plate=lambda *a, **more: None)
			sew["boots"](sew["LEATHER"], 0.78, 0.5)
			for name, color in (("Shoe", sew["LEATHER"]), ("Sole", sew["UNDER"])):
				sewn(name, color, V((ankle.x, 0, ankle.z)))
		for name, color in (("Shoe", SHOES), ("Sole", BLACK_EDGE)):
			molded("Foot", name, color, g, Matrix.Translation((ankle.x, 0, ankle.z + 0.07)))
		continue
	if BARE:  # two toes, as the ants'
		for t in (1, -1):
			ball("Foot", (ankle.x + t * 0.11, 0.11, ankle.z - 0.12), (1, 1, 1) if FLUFFY else (0.25, 0.22, 0.56), SKIN, g, Matrix.Rotation(t * -0.3, 4, "Y"), "Toe" if FLUFFY else "Ball")
		continue
	molded("Wrap", "Wrap", WRAP, shin, hang(knee, ankle) @ Matrix.Translation((0, -0.36, 0)), (0.68, 0.9, 1.08))
	ball("Foot", (ankle.x, 0.13, ankle.z - 0.16), (0.32, 0.26, 0.74), SKIN, g, Matrix.Rotation(s * -0.2, 4, "Y"))

# --- on the first one's back: a dark pack with two leather straps round it, and the blade standing in it, traced from the sketch.
# It sweeps back and to his left at once, so it shows from every side; seen as in the sketch it is as wide as drawn
def blade(name, outer, inner, thick):  # from its root to its point, edge to edge, a ridge down the middle; the last pair is the point. Lies in X and Y
	verts, faces = [], []
	for (ax, ay), (bx, by) in zip(outer[:-1], inner[:-1]):
		verts += [V((ax, ay, 0)), V(((ax + bx) / 2, (ay + by) / 2, thick)), V((bx, by, 0)), V(((ax + bx) / 2, (ay + by) / 2, -thick))]
	last = len(verts) - 4
	verts.append(V((*outer[-1], 0)))
	for k in range(4):
		n = (k + 1) % 4
		faces += [[i + k, i + n, i + 4 + n, i + 4 + k] for i in range(0, last, 4)] + [[last + k, last + n, last + 4]]
	cut(name, verts, faces + [[3, 2, 1, 0]], math.inf)


def half(name, edge, ridge, thick):  # one side of a blade, from its edge to the ridge down its middle; as blade()
	verts = [q for (ax, ay), (bx, by) in zip(edge[:-1], ridge[:-1]) for q in (V((ax, ay, 0)), V((bx, by, thick)), V((bx, by, -thick)))]
	last = len(verts) - 3
	verts.append(V((*edge[-1], 0)))
	cut(name, verts, [[2, 1, 0]] + [f for k in range(3) for n in ((k + 1) % 3,) for f in [[i + k, i + n, i + 3 + n, i + 3 + k] for i in range(0, last, 3)] + [[last + k, last + n, last + 3]]], math.inf)


if FLUFFY:
	flat = lambda *way: lambda p: np.tile(np.array(way, float), (len(p), 1))
	limb_lit = lambda p: np.interp(p[:, 1], (-1.1, -0.2), (0.95, 1.08))
	HEAD_AT, MIDDLE = np.array(HOOD + AHEAD + V((0, FACE, 0))), np.array((0, 1.47, 0.1))
	near = lambda p, at, half: np.sqrt((((p - at) / half) ** 2).sum(1))  # 1 on that egg's skin
	paint_fur({
		# back from his face, and down his cheeks; a soft shadow where the other nub meets it
		"Head": (lambda p: np.stack([p[:, 0] * 1.2, p[:, 1] * 1.1 - 0.2, np.full(len(p), 0.9)], -1), lambda p: np.interp(near(p + HEAD_AT, MIDDLE, (0.78, 0.83, 0.66)), (1, 1.3), (0.55, 1)) * np.interp(p[:, 1], (-0.8, 0.6), (0.85, 1.12)), 0.13),
		"Body": (lambda p: np.stack([p[:, 0] * 0.4, np.full(len(p), -1.0), np.full(len(p), 0.4)], -1), lambda p: np.interp(near(p, HEAD_AT, (0.98, 0.84, DEEP)), (1, 1.35), (0.5, 1)) * np.interp(p[:, 1], (0.65, 1.9), (0.8, 1.1)), 0.18),
		"UpperArm": (flat(0, -1, 0), limb_lit, 0.12), "RightForearm": (flat(0, -1, 0), limb_lit, 0.09), "LeftForearm": (flat(0, -1, 0), limb_lit, 0.09), "Toe": (flat(0, 0.2, -1), lambda p: np.full(len(p), 0.95), 0.08)})

gear = ()
if DRESSED:  # his belt, and the pack's straps from it over his shoulders: flat bands laid on his shirt
	verts, faces, _, mid = *molds["Shirt"][:2], None, molds["Shirt"][2]
	skin, bands = BVHTree.FromPolygons([v + mid for v in verts], faces), ([], [])

	def band(ways, across, wide, ring=False):  # ways: (from where inside him, which way out, how far off him), one after another round him
		start, first, (vs, fs) = len(bands[0]), len(bands[1]), bands
		for at, way, *off in ways:
			off = sum(off)
			out = [skin.ray_cast(at + across * k * wide + way * 3, -way)[0] for k in (1, -1)]
			vs += [out[0] + way * (off + 0.03), out[1] + way * (off + 0.03), out[1] + way * (off - 0.04), out[0] + way * (off - 0.04)]
		n = len(ways)
		for i in range(n if ring else n - 1):
			a, b = start + i * 4, start + (i + 1) % n * 4
			fs += [[a + k, a + (k + 1) % 4, b + (k + 1) % 4, b + k] for k in range(4)]
		if not ring:
			fs += [[start + k for k in (3, 2, 1, 0)], [start + n * 4 - 4 + k for k in range(4)]]
		if sum(vs[f[0]].dot(vs[f[i]].cross(vs[f[i + 1]])) for f in fs[first:] for i in (1, 2)) < 0:  # inside out
			fs[first:] = [f[::-1] for f in fs[first:]]
	band([(V((0, 1.2, 0.1)), V((math.sin(a), 0, math.cos(a)))) for a in np.linspace(0, math.tau * 31 / 32, 32)], V((0, 1, 0)), 0.065, True)
	keep("Belt", *bands)
	molded("Belt", "Belt", BELT, body)
	mold("Buckle", (-0.3, -0.3, -0.2), (0.3, 0.3, 0.2), 0.02, lambda p, step: slab(p, (0, 0, 0), (0.12, 0.1, 0.04), 0.02), 44)
	molded("Buckle", "Buckle", BRASS, body, Matrix.Translation(skin.ray_cast(V((0, 1.2, -3)), V((0, 0, 1)))[0] + V((0, 0, -0.05))))
	if HOODED:
		bands = [], []
		for s in (1, -1):
			band([(V((s * 0.4, 1.5, 0.1)), V((0, math.sin(a), math.cos(a)))) for a in np.linspace(-0.35, math.pi + 0.35, 13)], V((1, 0, 0)), 0.075)
		keep("Harness", *bands)
		molded("Harness", "Harness", LEATHER, body)
	if HELMET:  # the chin strap: from the helmet's edge down his cheeks and round under his chin, far enough ahead to clear his shirt (Rafa's orange line)
		verts, faces = molds["Head"][:2]
		skin, bands, tilt = BVHTree.FromPolygons([head["cf"] @ v for v in verts], faces), ([], []), 0.47
		band([(head["cf"].translation, V((math.sin(a), -math.cos(a) * math.cos(tilt), -math.cos(a) * math.sin(tilt))), 0.12 * max(0, abs(a) / 1.57 - 0.4) / 0.6) for a in np.linspace(-1.6, 1.6, 21)], V((0, -math.sin(tilt), math.cos(tilt))), 0.055)
		keep("ChinStrap", *bands)
		molded("ChinStrap", "ChinStrap", CHIN_STRAP, head)
if HOODED:
	BACK = Matrix.Translation((0, 1.46, 0.93)) @ Matrix.Rotation(-0.17, 4, "X")  # leaning as his back does
	mold("Pack", (-1, -1, -0.6), (1, 1, 0.6), 0.04, lambda p, step: slab(p, (0, 0, 0), (0.58, 0.66, 0.25), 0.16), 150)
	pack = molded("Pack", "Pack", SLEEVE, body, BACK)
	mold("Strap", (-1, -0.4, -0.6), (1, 0.4, 0.6), 0.035, lambda p, step: np.maximum(slab(p, (0, 0, 0), (0.63, 0.5, 0.3), 0.18), abs(p[1]) - 0.11), 130)
	for y in (-0.3, 0.3):
		molded("Strap", "Strap", LEATHER, pack, BACK @ Matrix.Translation((0, y, 0)))
		for s in (1, -1):
			ball("Stud", BACK @ V((s * 0.62, y, 0)), 0.12, BRASS, pack)
if DRESSED:
	if HOODED:
		wrap("Hood", HOOD_CLOTH, 34, 0.1, 0.35, (0.45, 0.3), (0.1,))
	wrap("Shirt", SHIRT, 34, 0.5, 0.4, (0.45, 0.25), (0.07,))
	wrap("Seat", TROUSERS, 14, 0.9, 0.4, (0.5, 0.3))
	wrap("Sleeve", SHIRT, 9, 1.0, 0.3, (0.4, 0.3), dark=0.92)
	wrap("Roll", SHIRT, 5, 1.2, 0.2, (0.6, 0.2), (0.07,))
	wrap("Shoe", SHOES, 7, 1.2, 0.25, (0.6, 0.15), (0.09,), 0.75)
	wrap("Belt", BELT, dark=0.8)
	if HOODED:
		wrap("Pack", SLEEVE, 16, 0.7, 0.5, (0.5, 0.3), (0.12, 1.2))
		wrap("Strap", LEATHER, 5, 0.2, 0.3, (0.5, 0.3), (0.03, 0.19), 0.85)
		wrap("Harness", LEATHER, dark=0.8)
	else:
		wrap("Trouser", TROUSERS, 9, 1.0, 0.3, (0.4, 0.3), dark=0.92)
		wrap("ChinStrap", CHIN_STRAP, dark=0.85)
		wrap("HelmetRim", BLACK_EDGE, dark=0.8)
		paint_helmet(HOOD + AHEAD + V((0, FACE + 0.24, -0.03)))
	paint_buckle()
	for piece in ("Head", "Body", "UpperArm", "RightForearm", "LeftForearm", "Toe"):  # his fur too: half as fine, its hairs still showing
		fur, uvs, picture = painted[piece]
		small = fur[..., :3].reshape(512, 2, 512, 2, 3)
		small = small.mean((1, 3)) * 0.4 + small[:, 0, :, 0] * 0.6
		small = dithered(np.clip((small - small.mean((0, 1))) * 1.1 + small.mean((0, 1)), 0, 1))
		painted[piece] = np.dstack([small, np.ones((512, 512))]), uvs, picture
if not BARE:
	BACK = V((0, 1.95, 0.92))
	mold("Pack", (-1, -1, -0.6), (1, 1, 0.6), 0.04, lambda p, step: slab(p, (0, 0, 0), (0.66, 0.78, 0.25), 0.16), 150)
	pack = molded("Pack", "Pack", SLEEVE, body, Matrix.Translation(BACK))
	mold("Strap", (-1, -0.4, -0.6), (1, 0.4, 0.6), 0.035, lambda p, step: np.maximum(slab(p, (0, 0, 0), (0.71, 0.5, 0.3), 0.18), abs(p[1]) - 0.13), 130)
	for y in (up(525), up(690)):
		molded("Strap", "Strap", LEATHER, pack, Matrix.Translation((BACK.x, y, BACK.z)))
		for s in (1, -1):
			ball("Stud", (s * 0.7, y, BACK.z), 0.13, BRASS, pack)

	drawn = lambda line: [((x - 497) / 174, up(y) - BACK.y) for x, y in line]
	outer, inner = (drawn([(418, 520), (408, 400), (400, 320), (450, 250), (520, 180), (620, 95), (715, 52), (830, 55), (940, 87), (1015, 145), (1080, 240)]),
		drawn([(560, 520), (568, 400), (580, 335), (612, 295), (660, 256), (740, 215), (800, 192), (870, 186), (945, 197), (1015, 218), (1080, 240)]))
	ridge = [(a + (c - a) * 0.6, b + (d - b) * 0.6) for (a, b), (c, d) in zip(outer, inner)]
	for name, edge, color in (("BackBlade", outer, STEEL), ("BackEdge", inner, DARK_STEEL)):  # two tones, parted at the ridge as drawn
		half(name, edge, ridge, 0.09)
		molded("Back Blade", name, color, pack, Matrix.Translation(BACK) @ Matrix.Rotation(-math.pi * 3 / 4, 4, "Y"))

	# --- the dagger in his fist: 2.3 studs of leaf-shaped blade, a small guard
	blade("Dagger", [(-0.17, 0.16), (-0.22, 0.6), (-0.21, 1.2), (-0.13, 1.8), (0, 2.45)], [(0.17, 0.16), (0.22, 0.6), (0.21, 1.2), (0.13, 1.8), (0, 2.45)], 0.05)
	turn = held.to_3x3()
	way = (turn @ V((-1, 0, 0)) + V((0.35, 0.5, 0))).normalized()  # out of his fist forward, tipped up and out
	across = way.cross(V((1, 0, 0))).normalized()
	at = Matrix.Translation(held @ V((0, -0.33, 0.11))) @ Matrix((across, way, across.cross(way))).transposed().to_4x4()
	gear = [molded("Weapon", "Dagger", STEEL, frame=at),
		stick("Weapon", at @ V((0, -0.24, 0)), at @ V((0, 0.2, 0)), 0.12, LEATHER),
		stick("Weapon", at @ V((-0.27, 0.17, 0)), at @ V((0.27, 0.17, 0)), 0.11, SKIN)]
	bugparts.W = bugparts.H = 800  # room for the blade

for piece, (verts, faces, _, _) in molds.items():
	assert sum(verts[f[0]].dot(verts[f[i]].cross(verts[f[i + 1]])) for f in faces for i in range(1, len(f) - 1)) > 0, (piece, "is inside out")
if DRESSED:
	outfit = {"Shirt": 1, "Seat": 1, "Sleeve": 8, "Trouser": 4, "Belt": 1, "Buckle": 1} | ({"Hood": 1, "Pack": 1, "Strap": 2, "Stud": 4, "Harness": 1} if HOODED else {"Helmet": 1, "HelmetRim": 1, "ChinStrap": 1})
worn = {"Hood": 1, "Hand": 4, "Wrap": 6, "Pack": 1, "Strap": 2, "Back Blade": 2}
save(NAME, (dict.fromkeys(worn, 0) | (outfit if DRESSED else {}) if BARE else worn) | {"Body": 1, "Head": 1, "Mouth": 1 if BARE else 0, "Right Mandible": MANDIBLES, "Left Mandible": MANDIBLES, "Right Mandible Tip": MANDIBLES, "Left Mandible Tip": MANDIBLES, "Pincer": 2 * MANDIBLES, "Eye": 4, "Pupil": 4, "Right Eyelid": 2, "Left Eyelid": 2, "Right Lower Eyelid": 2 * FLUFFY, "Left Lower Eyelid": 2 * FLUFFY, "WeaponArm": 1, "WeaponForearm": 1, "Arm": 3, "Forearm": 3,
	"Leg": 2, "Shin": 2, "Foot": 4 if BARE else 2}, 4.2 if BARE else 7.2, MESH_IDS, "spider" if FLUFFY else "generic", gear)
if FLUFFY:  # the model as the game would have it, each MeshId its piece's name, for tools/film-hero.mjs --model, before anything is uploaded
	with open(os.path.join(MODELS, NAME.lower().replace(" ", "-"), "film.rbxmx"), "w", encoding="utf8") as f:
		f.write('<roblox version="4">\n' + bugparts.xml(bugparts.root, {piece: piece for piece in molds}).removesuffix("</Item>\n") + '<Item class="StringValue"><Properties><string name="Name">Walk</string><string name="Value">spider</string></Properties></Item>\n</Item>\n</roblox>\n')

if FLUFFY:  # save() wrote its picture beside each piece: one of each will do
	meshes = os.path.join(MODELS, NAME.lower().replace(" ", "-"), "meshes")
	for piece in painted:
		os.replace(os.path.join(meshes, piece + ".png"), os.path.join(meshes, ("Clothes" if painted[piece][0] is ATLAS else "Fur") + ".png"))
if DRESSED:
	os.makedirs(os.path.join(UPLOAD, "spider"), exist_ok=True)
	for piece in NEW:
		shutil.copyfile(os.path.join(meshes, piece + ".obj"), file := os.path.join(UPLOAD, "spider", f"BB_spider_{piece}.obj"))
		named(file)
	for name, picture in (("Fur", "Fur"), (SHEET, "Clothes")):
		shutil.copyfile(os.path.join(meshes, picture + ".png"), os.path.join(UPLOAD, "spider", f"BB_spider_{name}.png"))

scene, cam = bpy.context.scene, bpy.context.scene.camera
scene.render.resolution_x, scene.render.resolution_y = 1200, 1000
cam.data.ortho_scale = 4.8 if BARE else 6.6
cam.matrix_world = Matrix.Translation((0, 0, 1.7 if BARE else 2.55)) @ Matrix.Rotation(math.pi / 5 + math.pi, 4, "Z") @ Matrix.Translation((0 if BARE else 0.9, -50, 0)) @ Matrix.Rotation(math.pi / 2, 4, "X")
scene.render.filepath = os.path.join(MODELS, NAME.lower().replace(" ", "-"), "close.png")
bpy.ops.render.render(write_still=True)
