# The Dragonfly (a Monstrum, Keywords.luau), after the five pencil sketches: two bodies, two pairs of wing shapes, and a saddle that seats three ants in a line.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --factory-startup --python-exit-code 1 -P tools/build-dragonfly.py -- <regular|wide> <square|sharp>
#   ->  assets/models/dragonfly/dragonfly-<body>-<wings>/: meshes/ (the saddle's in meshes/gear), bare.png, sheet.png (saddled, with three ants to show they fit), the .blend and,
#       once MESH_IDS is filled, the .rbxmx and the saddle's own; assets/models/big-bugs-upload/dragonfly/: what to upload, each mesh once over all four
# Low-poly, as a PS2 game's; the smoother one before it is in assets/models/dragonfly/detailed/, with its script (put it back in tools/ to run it).
#   Its motion is src/shared/Dragonfly.luau; to film it, tools/film-dragonfly.py
import math, os, re, shutil, sys
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bmesh, bpy, numpy as np
import bugparts
from beeparts import EYE, eyes
from rabbit_paint import leather, line, mix, noise, rough, steel, step
from bugparts import Matrix, V, ball, cut, group, keep, load, molded, molds, parts, root, save, sphere, stick

BODY, WINGS = sys.argv[sys.argv.index("--") + 1:]
assert BODY in ("regular", "wide") and WINGS in ("square", "sharp")
WIDE = BODY == "wide"
TOOLS, MODELS = os.path.dirname(os.path.abspath(__file__)), bugparts.MODELS
UPLOAD = os.path.join(MODELS, "big-bugs-upload", "dragonfly")
bugparts.MODELS = os.path.join(MODELS, "dragonfly")
bugparts.JOINTED |= {"Tail", "Wing", "Mandible"}
os.makedirs(UPLOAD, exist_ok=True)

# By upload name: the meshes cut to the body's width have one for each body
GAME = {("wide", "square"): "Dragonfly Gunship", ("regular", "sharp"): "Dragonfly Fighter", ("regular", "square"): "Dragonfly Dive Bomber", ("wide", "sharp"): "Dragonfly Dropship"}  # each build is one of the game's four (Units.luau), as src/shared/Models/Bugs/<name>.rbxmx
MESH_IDS = {"RegularBody": "rbxassetid://131753151961388", "RegularStripes": "rbxassetid://71312432877729", "WideBody": "rbxassetid://74123477786332", "WideStripes": "rbxassetid://107992823475536", "Head": "rbxassetid://134973281981383", "Mandible": "rbxassetid://112281833837904", "Block": "rbxassetid://98737476773864", "Segment": "rbxassetid://137176507369018", "Band": "rbxassetid://113970986993547", "Feeler": "rbxassetid://80402572939320", "Antennae": "rbxassetid://86361209411351", "Round": "rbxassetid://114410518330288", "Pupil": "rbxassetid://84460894832957", "Eyelid": "rbxassetid://136684520560889", "SquareWing": "rbxassetid://138089672616963", "SquareVeins": "rbxassetid://94478273191058", "SharpWing": "rbxassetid://93649022607579", "SharpVeins": "rbxassetid://92844667109011",
	"RegularSaddle": "rbxassetid://107697485204633", "RegularSeats": "rbxassetid://118342671165257", "RegularStraps": "rbxassetid://113972445729507", "WideSaddle": "rbxassetid://82677831015978", "WideSeats": "rbxassetid://129849504900899", "WideStraps": "rbxassetid://80307793684874", "Stirrup": "rbxassetid://109139867414579"}
PICTURES = {"Colors": "rbxassetid://105915691147656", "RegularColors": "rbxassetid://107352128043309", "WideColors": "rbxassetid://110194182740969", "SquareColors": "rbxassetid://100593148593665", "SharpColors": "rbxassetid://82284600987456"}  # the pictures' image IDs: what all share, each body's (its saddle too), each wing shape's
FITTED, WINGED = {"Body", "Stripes", "Saddle", "Seats", "Straps"}, {"Wing", "Veins"}
upload_name = lambda piece: (BODY.title() if piece in FITTED else WINGS.title() if piece in WINGED else "") + piece

SKIN, DARK, STRIPE, LID = (36, 122, 132), (22, 44, 56), (164, 190, 70), (24, 84, 94)
GLASS, JAW, BLACK = (190, 226, 236), (196, 178, 132), (10, 8, 12)
HIDE, LEATHER, STEEL = (100, 62, 26), (184, 120, 42), (150, 150, 154)

shapes = {}  # piece -> (verts, faces): solids gathered into one mesh


def solid(piece, verts, faces=None, out=None):  # a closed solid; no faces: the hull of its points. out: it's open where nobody sees, and a face at p looks the way out(p)
	bm = bmesh.new()
	vs = [bm.verts.new(v) for v in verts]
	if faces is None:
		inside = bmesh.ops.convex_hull(bm, input=vs)["geom_interior"]
		bmesh.ops.delete(bm, geom=[v for v in inside if isinstance(v, bmesh.types.BMVert)], context="VERTS")
	else:
		for f in faces:
			bm.faces.new([vs[i] for i in f])
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
	if out:
		bm.normal_update()
		bmesh.ops.reverse_faces(bm, faces=[f for f in bm.faces if f.normal.dot(out(f.calc_center_median())) < 0])
	bm.verts.index_update()
	assert out or all(len(e.link_faces) == 2 for e in bm.edges), (piece, "isn't closed all round")
	all_verts, all_faces = shapes.setdefault(piece, ([], []))
	n = len(all_verts)
	all_verts += [v.co.copy() for v in bm.verts]
	all_faces += [[n + v.index for v in f.verts] for f in bm.faces]
	bm.free()


def box(piece, at, half, turn=Matrix(), taper=1):  # taper: its top's size to its bottom's
	solid(piece, [V(at) + turn.to_3x3() @ V((x * half[0] * (taper if y > 0 else 1), y * half[1], z * half[2] * (taper if y > 0 else 1))) for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)])


def bar(piece, a, b, wide, high):  # a flat bar from a to b
	a, b = V(a), V(b)
	x = (b - a).normalized()
	z = x.cross(V((0, 1, 0)) if abs(x.y) < 0.9 else V((0, 0, 1))).normalized()
	box(piece, (a + b) / 2, ((b - a).length / 2, high / 2, wide / 2), Matrix((x, z.cross(x), z)).transposed())


def loft(piece, rings, out=None):  # rings of as many points each, joined up and closed at both ends (not with out: see solid)
	n = len(rings[0])
	solid(piece, [v for r in rings for v in r], [[i * n + j, i * n + (j + 1) % n, (i + 1) * n + (j + 1) % n, (i + 1) * n + j] for i in range(len(rings) - 1) for j in range(n)] + ([] if out else [list(range(n)), list(range((len(rings) - 1) * n, len(rings) * n))]), out)


# --- the thorax: long enough for three ants behind each other
HALF, HIGH, MIDDLE, ROUND = 1.42 if WIDE else 0.85, 0.82, 2.2, 2.3
SHAPE = [(-2.75, 0.46, 0.5), (-2.4, 0.74, 0.76), (-1.6, 0.96, 0.94), (-0.6, 1.0, 1.0), (0.6, 1.0, 1.0), (1.6, 0.93, 0.93), (2.3, 0.82, 0.82), (2.75, 0.72, 0.7)]  # (z, its half width and half height, in HALF and HIGH)
FRONT, REAR = SHAPE[0][0], SHAPE[-1][0]


def skin(z, a, off=0):  # a point `off` studs out from the thorax at z, a round from its top (radians, + to its right)
	w, h = (np.interp(z, [s[0] for s in SHAPE], [s[i] for s in SHAPE]) * size for i, size in ((1, HALF), (2, HIGH)))
	s, c = math.sin(a), math.cos(a)
	return V(((w + off) * math.copysign(abs(s) ** (2 / ROUND), s), MIDDLE + (h + off) * math.copysign(abs(c) ** (2 / ROUND), c), z))


def cover(piece, zs, angles, low, high, slant=0):  # a sheet lying on the thorax, its two faces low and high off it; slant: studs it runs back per radian down the side
	m, n = len(zs), len(angles)
	verts = [skin(z + slant * abs(a), a, off) for off in (low, high) for z in zs for a in angles]
	at = lambda k, i, j: k * m * n + i * n + j
	faces = [[at(k, i, j), at(k, i, j + 1), at(k, i + 1, j + 1), at(k, i + 1, j)] for k in (0, 1) for i in range(m - 1) for j in range(n - 1)]
	edge = [(0, j) for j in range(n)] + [(i, n - 1) for i in range(1, m)] + [(m - 1, j) for j in range(n - 2, -1, -1)] + [(i, 0) for i in range(m - 2, 0, -1)]
	faces += [[at(0, *a), at(0, *b), at(1, *b), at(1, *a)] for a, b in zip(edge, edge[1:] + edge[:1])]
	solid(piece, verts, faces)


loft("Body", [[skin(z, a) for a in np.linspace(0, math.tau, 10, endpoint=False)] for z, _, _ in SHAPE])
for z in (-2.2, 0, 1.75):  # slanting down its flanks, clear of the saddle and the wings
	for s in (1, -1):
		angles = s * np.radians((72, 108, 132))  # the thorax's own corners, so it lies flat on it
		solid("Stripes", [skin(z + d + 0.25 * abs(a), a, 0.035) for d in (-0.13, 0.13) for a in angles], [[0, 1, 4, 3], [1, 2, 5, 4]], lambda p: p - V((0, MIDDLE, p.z)))

# --- the head: a rounded block, its eyes out at the corners, blocky mandibles under them
HEAD, HEAD_SIZE = V((0, MIDDLE - 0.05, -3.5)), V((1.02, 0.74, 0.86))
power = lambda v, e: math.copysign(abs(v) ** e, v)
solid("Head", [V((HEAD_SIZE.x * power(math.cos(b), 0.75) * power(math.cos(a), 0.75), HEAD_SIZE.y * power(math.sin(b), 0.75), HEAD_SIZE.z * power(math.cos(b), 0.75) * power(math.sin(a), 0.75)))
	for b in np.linspace(-math.pi / 2, math.pi / 2, 7) for a in np.linspace(0, math.tau, 10, endpoint=False)])
# one serves both sides: turned half round on its own length, the right is the left. It turns at its root
box("Mandible", (0.08, 0, -0.3), (0.17, 0.17, 0.42))
box("Mandible", (-0.06, 0, -0.78), (0.28, 0.17, 0.15))
box("Mandible", (-0.2, 0, -0.42), (0.13, 0.13, 0.09))

# --- the tail: one segment and one dark band, made smaller and smaller. Each turns where it meets the one before
circle = lambda z, r: [V((r * math.cos(a), r * math.sin(a), z)) for a in np.linspace(0, math.tau, 8, endpoint=False)]
tube = lambda p: V((p.x, p.y, 0))
loft("Segment", [circle(z, r) for z, r in ((-0.12, 0.8), (0.12, 1), (1, 0.88))], tube)
loft("Band", [circle(z, r) for z, r in ((0.84, 0.88), (0.9, 0.99), (1.04, 0.84))], tube)
# one of the four on its stub, out along +Z and curling up: smooth, thick at its root
bend = [V((0, 0.85 * t ** 1.7, 1.55 * t)) for t in np.linspace(0, 1, 6)]
rings = []
for i, (spot, r) in enumerate(zip(bend, np.linspace(1, 0.05, 6) ** 0.8 * 0.13)):
	way = (bend[min(i + 1, 5)] - bend[max(i - 1, 0)]).normalized()
	out = V((1, 0, 0)).cross(way)
	rings.append([spot + (V((1, 0, 0)) * math.cos(a) + out * math.sin(a)) * r for a in np.linspace(0, math.tau, 6, endpoint=False)])
loft("Feeler", rings)
box("Block", (0, 0, 0), (0.5, 0.5, 0.5))

# --- the wings, flat, out along +X from their root: (x, front edge, back edge). Turned over, one side's is the other's
LONG = 9
OUTLINE = {"square": [(0, -0.26, 0.26), (4.5, -0.78, 0.68), (LONG - 0.15, -1.12, 0.96), (LONG, -1.02, 0.86)],
	"sharp": [(0, -0.24, 0.24), (1.6, -0.4, 0.66), (3.6, -0.58, 1.07), (5.6, -0.78, 0.94), (7.6, -1.02, 0.18), (LONG, -1.2, -1.14)]}[WINGS]
front, back = (lambda x: np.interp(x, [o[0] for o in OUTLINE], [o[1] for o in OUTLINE])), (lambda x: np.interp(x, [o[0] for o in OUTLINE], [o[2] for o in OUTLINE]))
for y in (-0.008, 0.008):  # two sheets, no rims: the veins cover them
	edges = [V((x, y, z)) for x, a, b in OUTLINE for z in (a, b)]
	solid("Wing", edges, [[i, i + 1, i + 3, i + 2] for i in range(0, len(edges) - 2, 2)], lambda p: V((0, p.y, 0)))
inside = lambda x, t: V((x, 0, front(x) + (back(x) - front(x)) * t))  # t: 0 at its front edge, 1 at its back one


def vein(points, wide, rim=0):  # rim: which way (along Z) the wing ends there: it's sharp to that side and flat to the other
	ring = [(0.045, -rim * wide / 2), (-0.045, -rim * wide / 2), (0, rim * wide / 2)] if rim else [(0.045, 0), (0, wide / 2), (-0.045, 0), (0, -wide / 2)]
	loft("Veins", [[p + V((0, y, z)) for y, z in ring] for p in points])


def twig(a, b, wide):  # runs out to a point
	side = (b - a).cross(V((0, 1, 0))).normalized() * wide / 2
	solid("Veins", [a + side, a - side, a + V((0, 0.045, 0)), a - V((0, 0.045, 0)), b])


vein([inside(o[0], 0.02) for o in OUTLINE], 0.18, -1)
vein([inside(o[0], 0.98) for o in OUTLINE], 0.1, 1)
if WINGS == "square":  # a stem down its middle with twigs, as in the first sketch, and its end closed off
	vein([inside(0, 0.5), inside(4.5, 0.5), inside(LONG - 0.5, 0.5)], 0.14)
	bar("Veins", inside(LONG - 0.03, 0), inside(LONG - 0.03, 1), 0.1, 0.09)
	for x in np.arange(1.7, LONG - 1.2, 1.45):
		twig(inside(x, 0.5), inside(x + 0.85, 0.16), 0.12)
		twig(inside(x + 0.5, 0.5), inside(x + 1.35, 0.84), 0.12)
else:  # short ticks off the front edge, as in the fourth
	vein([inside(x, 0.4) for x in (0, 3.6, 5.6, 8.2)], 0.12)
	for x in np.arange(1.3, LONG - 1.6, 1.3):
		twig(inside(x, 0.02), inside(x + 0.4, 0.4), 0.12)
		twig(inside(x + 0.4, 0.4), inside(x + 0.9, 0.84), 0.1)

# --- the ants that ride it: build-ant.py's own, seated
with open(os.path.join(TOOLS, "build-ant.py"), encoding="utf8") as f:
	source = f.read()
assert "\nWALK = " in source
PLACES, PAD = (-1.62, -0.02, 1.58), 0.45 if WIDE else 0.3  # where along the thorax each one sits, and how high off it
seat_top = lambda z: skin(z, 0).y + PAD
THIGH, SHIN = V((0.92, -0.22, -0.3)), V((0.42, -0.9, 0.05)) if WIDE else V((0.18, -0.97, 0.05))  # right-hand directions


places = {}  # by seat, where the right ankle of who sits there is
BACK = dict(zip(PLACES, (0, 0.42, 0.62)))  # how far back his feet are: between the wings' roots, and behind them
def seated(z):  # an ant's parts, sat at z, and the middle of the sole of each foot by side
	ant = {"__file__": os.path.join(TOOLS, "build-ant.py"), "__name__": "ant"}
	exec(source.split("\nWALK = ")[0], ant)
	for p in ant["parts"]:
		p["cf"] = Matrix.Translation((0, seat_top(z) - 1.17, z - 0.1)) @ p["cf"]
	named = lambda n, s: [p for p in ant["parts"] if p["name"] == n and p["cf"].translation.x * s > 0]
	soles = {}
	ankles = []
	for s in (1, -1):
		(thigh,), (shin,), feet = named("Leg", s), named("Shin", s), named("Foot", s)
		moved = [thigh, shin, *feet]
		for p, way in ((thigh, THIGH), (shin, SHIN + V((0, 0, BACK[z])))):
			x = p["cf"].to_3x3().col[0]
			at = p["cf"].translation - x * p["size"].x / 2
			to = V((way.x * s, way.y, way.z)).normalized()
			by = Matrix.Translation(at) @ x.rotation_difference(to).to_matrix().to_4x4() @ Matrix.Translation(-at)
			for q in moved[moved.index(p):]:
				q["cf"] = by @ q["cf"]
		ankle = shin["cf"] @ V((shin["size"].x / 2, 0, 0))
		ankles.append(ankle)
		for t, p in zip((1, -1), feet):  # flat in the stirrup
			p["cf"] = Matrix.Translation(ankle + V((t * 0.09, -0.03, -0.17))) @ Matrix.Rotation(t * -0.3, 4, "Y")
		soles[s] = ankle + V((0, -0.12, -0.17))
	places[z] = ankles[0]
	return ant["parts"], soles


riders = [seated(z) for z in PLACES]

# --- the saddle: a hide over the thorax above the wings, three seats on it, two girths between the wings, the front one's stirrups
cover("Saddle", (-2.2, -1.6, -0.6, 0.6, 1.6, 2.3), np.radians((-51, -36, 0, 36, 51)), -0.04, 0.07)
for z in PLACES:
	y, wide = skin(z, 0).y, 0.5
	solid("Seats", [V((x * wide * k, y + h, z + d)) for x in (1, -1) for k, h, d in ((1, -0.12, -0.52), (1, -0.12, 0.66), (0.98, PAD - 0.1, -0.5), (0.98, PAD - 0.1, 0.62), (0.75, PAD, -0.42), (0.75, PAD, 0.55))])
	solid("Seats", [V((x * wide * k, y + h, z + d)) for x in (1, -1) for k, h, d in ((1, 0, 0.62), (1, 0, 0.84), (1, PAD + 0.12, 0.7), (1, PAD + 0.12, 0.86), (0.6, PAD + 0.3, 0.76), (0.6, PAD + 0.3, 0.88))])  # its back
y = skin(-2.28, 0).y
solid("Seats", [V((x * k, y + h, d)) for x in (1, -1) for k, h, d in ((0.4, -0.1, -2.42), (0.4, -0.1, -2.12), (0.34, 0.42, -2.4), (0.34, 0.42, -2.2), (0.2, 0.5, -2.38), (0.2, 0.5, -2.24))])  # the pommel
for z in (-1.28, 1.36):
	cover("Straps", (z - 0.13, z + 0.13), np.linspace(-math.pi, math.pi, 11), 0.03, 0.12)
grip = [V((x, y + h, -2.32)) for x, h in ((-0.26, 0.4), (-0.26, 0.72), (0.26, 0.72), (0.26, 0.4))]
for a, b in zip(grip, grip[1:]):
	bar("Straps", a, b, 0.11, 0.11)
# the stirrup, about the middle of its tread
box("Stirrup", (0, -0.035, 0), (0.33, 0.035, 0.17))
BOW = [(-0.3, 0, 0), (-0.3, 0.3, 0), (-0.13, 0.5, 0), (0.13, 0.5, 0), (0.3, 0.3, 0), (0.3, 0, 0)]
for a, b in zip(BOW, BOW[1:]):
	bar("Stirrup", a, b, 0.09, 0.07)
for s, sole in riders[0][1].items():
	bar("Straps", sole + V((0, 0.47, 0)), V((s * 0.47, seat_top(PLACES[0]) - 0.16, PLACES[0] - 0.1)), 0.2, 0.06)  # from the side of his seat

for piece, shape in shapes.items():
	keep(piece, *shape)
cut("Antennae", *load("../mereum/meshes/Antennae.obj", (0, 10.5, -0.35)), 160)  # the ant's, both in one, from between their roots
sphere("Round", 10, 6)
sphere("Pupil", 8, 4)
dome, low = EYE / 2 + 0.05, 0.085  # the bees' eyelid in fewer sides: a cap over the eyeball, flat under
solid("Eyelid", [V((0, dome, 0))] + [V((dome * math.sin(b) * math.cos(a), dome * math.cos(b), dome * math.sin(b) * math.sin(a))) for b in (math.acos(low / dome) / 2, math.acos(low / dome)) for a in np.linspace(0, math.tau, 10, endpoint=False)])
keep("Eyelid", *shapes["Eyelid"])
bugparts.even.add("Block")

# --- put together
molded("Body", "Body", SKIN)
molded("Stripes", "Stripes", STRIPE)
molded("Neck", "Band", DARK, frame=Matrix.Translation((0, MIDDLE - 0.03, FRONT - 0.05 - 0.94 * 3.4)), scale=(0.46, 0.43, 3.4))
head = molded("Head", "Head", SKIN, frame=Matrix.Translation(HEAD))
eyes(HEAD + V((0, 0.3, -0.42)), 0.84, LID, head, 1.95, -0.3)
for p in head["kids"]:
	if p["name"] == "Pupil":
		p["piece"], p["cf"] = "Pupil", Matrix.Translation((0, -0.15, 0.02)) @ p["cf"]  # clear of the lid, which it would poke through
ball("Maw", HEAD + V((0, -0.3, -0.72)), (0.8, 0.3, 0.34), BLACK, head, piece="Block")  # (not a "Mouth": BugFace would draw it talking and smiling)
for s in (1, -1):
	molded("Mandible", "Mandible", JAW, head, Matrix.Translation(HEAD + V((s * 0.45, -0.4, -0.5))) @ Matrix.Rotation(0 if s > 0 else math.pi, 4, "Z"))
molded("Antenna", "Antennae", DARK, head, Matrix.Translation(HEAD + V((0, 0.58, -0.2))), (1.7, 0.6, 1.7))

tail, at = group("Tail"), V((0, MIDDLE + 0.02, REAR - 0.1))
across, tall, long = HALF * 0.8, HIGH * 0.76, 1.42
for i in range(8):
	frame = Matrix.Translation(at) @ Matrix.Rotation(-0.02 - 0.012 * i, 4, "X")  # up a little toward its end
	last = molded("Tail", "Segment", SKIN, tail, frame, (across, tall, long))
	molded("Band", "Band", DARK, last, frame, (across, tall, long))
	at = frame @ V((0, 0, long * 0.97))
	across, tall, long = across * (0.84 if WIDE else 0.88), tall * 0.9, long * 0.965
frame = Matrix.Translation(at) @ frame.to_3x3().to_4x4()
last = molded("Tail", "Block", DARK, tail, frame @ Matrix.Translation((0, 0, 0.2)), (across * 1.75, tall * 1.75, 0.5))  # the stub
for turn in (55, 125, 235, 305):  # degrees round the tail
	molded("Antenna", "Feeler", DARK, last, frame @ Matrix.Rotation(math.radians(turn), 4, "Z") @ Matrix.Translation((0, 0.09, 0.32)))

for pair, z, knee_z, foot_z in (("Front", -1.75, -0.5, -0.85), ("Middle", 0, 0, 0), ("Hind", 1.65, 0.45, 0.85)):
	for s, side in ((1, "Right"), (-1, "Left")):
		g = group(side + pair + "Leg")
		hip = skin(z, s * 2.15, -0.12)
		knee, ankle = hip + V((s * 0.75, 0.12, knee_z)), V((hip.x + s * 1.15, 0.22, z + foot_z))
		over = (knee - hip).normalized() * 0.2  # the thigh runs on over the shin's top, for a knee
		for name, a, b, thick in (("Leg", hip, knee + over, 0.5), ("Shin", knee, ankle, 0.42)):
			stick(name, a, b, thick, DARK, g)["piece"] = "Block"
		way = V((ankle.x - hip.x, 0, ankle.z - hip.z)).normalized() * 0.3
		stick("Foot", ankle + V((0, -0.1, 0)) - way * 0.5, ankle + V((0, -0.1, 0)) + way, 0.24, DARK, g)["piece"] = "Block"

for pair, z, sweep, lift, scale in (("Front", -0.72, 0.17 if WINGS == "square" else 0.1, 0.3, 1), ("Hind", 0.86, -0.07 if WINGS == "square" else -0.1, 0.2, 0.93)):
	for s, side in ((1, "Right"), (-1, "Left")):
		at = skin(z, s * 1.12, -0.1)
		frame = Matrix.Translation(at) @ Matrix.Rotation(s * sweep, 4, "Y") @ Matrix.Rotation(s * lift, 4, "Z") @ Matrix.Rotation(0 if s > 0 else math.pi, 4, "Z")
		g = group(side + pair + "Wing")
		wing = molded("Wing", "Wing", GLASS, g, frame, (scale, 1, scale))
		wing["clear"] = 0.3
		molded("Veins", "Veins", DARK, wing, frame, (scale, 1, scale))
		molded("Hinge", "Block", DARK, g, frame, (0.55, 0.3, 0.56))

saddle = group("Saddle")
gear = [molded("Saddle", "Saddle", HIDE, saddle), molded("Seats", "Seats", LEATHER, saddle), molded("Straps", "Straps", LEATHER, saddle)]
for s, sole in riders[0][1].items():
	gear.append(molded("Stirrup", "Stirrup", STEEL, saddle, Matrix.Translation(sole)))
saddle_kids = list(saddle["kids"])

# --- its colors: every face has its own place on a picture, painted by where it is on the piece. The eyes and pupils stay plain, for BugFace; so do the veins
REAL = {"Segment": (0.65, 0.6, 1.4), "Band": (0.65, 0.6, 1.4), "Block": (1.5, 0.5, 0.5), "Eyelid": (1.95,) * 3, "Antennae": (1.7, 0.6, 1.7)}  # a piece's usual scale, so its marks are as big as the others'
rgb = lambda c: np.array(c) / 255
PALE, EDGE = rgb((104, 164, 150)), rgb((64, 104, 116))
turn_of = lambda p, w, h, y=0: np.arctan2(abs(p[:, 0]) / w, (p[:, 1] - y) / h)  # how far round from the top a point is: 0 to pi


def shell(p, c, much=1):  # mottled, pitted, faintly cracked
	k = 1 + much * (0.55 * (rough(p, 2.6, 3) - 0.5) + 0.3 * (rough(p, 11, 7) - 0.5) - 0.22 * line(p, 4.5, 0.02, 9))
	return rgb(c) * k[:, None]


def body(p, near):
	a, wild = turn_of(p, HALF, HIGH, MIDDLE), 0.16 * (rough(p, 5, 21) - 0.5)
	c = mix(shell(p, SKIN), shell(p, (104, 164, 150)), 0.75 * step(1.9, 2.5, a + wild))
	c = mix(c, c * 0.62, step(0.75, 0.2, a + wild))  # darker down its back, with a black line
	c = mix(c, rgb(DARK), 0.85 * step(0.12, 0.07, abs(p[:, 0]) + wild * 0.3))
	for z in (-1.45, -0.35, 1.05):  # its plates' seams
		c = mix(c, c * 0.4, step(0.05, 0.02, abs(p[:, 2] - z - 0.25 * a + wild * 0.2)))
	return mix(c, c * 0.5, step(0.35, 0, np.minimum(p[:, 2] - FRONT, REAR - p[:, 2])))


def segment(p, near):
	a, z, wild = turn_of(p, 0.65, 0.6), p[:, 2] / 1.4, 0.3 * (rough(p, 5, 23) - 0.5)
	c = mix(shell(p, SKIN), shell(p, (104, 164, 150)), 0.7 * step(2.1, 2.6, a + wild))
	c = mix(c, c * 0.55, step(0.45, 1, z + wild))
	c = mix(c, rgb(DARK), 0.85 * step(0.05, -0.05, a - 0.16 - 0.42 * z ** 2 + wild * 0.4))  # its back's line, wider to the rear
	return mix(c, shell(p, STRIPE), step(1.1, 0.85, np.hypot((a - 1.3) / 0.34, (z - 0.36) / 0.2) + wild))  # a spot on each flank


def head_paint(p, near):
	wild = 0.2 * (rough(p, 4, 25) - 0.5)
	c = mix(shell(p, SKIN), shell(p, STRIPE), 0.6 * step(-0.45, -0.75, p[:, 2] + wild) * step(0.3, 0, p[:, 1] + wild))  # a pale face
	c = mix(c, rgb(DARK), 0.8 * step(0.16, 0.1, abs(p[:, 0]) + wild * 0.3) * step(0.1, 0.3, p[:, 1]))
	return mix(c, c * 0.5, step(0.45, 0.8, p[:, 2]))


def lid(p, near):
	return mix(shell(p, LID), rgb(DARK), 0.75 * step(0.27, 0.19, p[:, 1]))


def dark(p, near):
	return mix(shell(p, DARK, 1.3), EDGE, 0.75 * step(0.07, 0.01, near + 0.06 * (rough(p, 8, 27) - 0.5)))


def horn(p, near):  # ringed
	return shell(p, DARK, 1.2) * (1 + 0.35 * np.sin(p[:, 1] * 34 + p[:, 2] * 34) * step(0.9, 0.2, noise(p, 3, 29)))[:, None]


def jaw(p, near):
	c = shell(p, JAW) * (0.9 + 0.2 * noise(p * np.array([1, 1, 0.15]), 24, 31))[:, None]
	c = mix(c, rgb((92, 62, 38)), 0.8 * step(-0.72, -0.98, p[:, 2] + 0.2 * (rough(p, 6, 33) - 0.5)))
	return mix(c, rgb((234, 220, 178)), 0.6 * step(0.05, 0.01, near))


def lime(p, near):
	return mix(shell(p, STRIPE), rgb(DARK), 0.7 * step(0.05, 0.01, near))


def stitched(p, near):  # the hide, sewn round its edge
	c = mix(leather(p, None, rgb(HIDE)), rgb((156, 110, 60)), 0.5 * step(0.05, 0.01, near))
	return mix(c, rgb((214, 180, 120)), 0.85 * step(0.025, 0.012, abs(near - 0.11)) * (np.sin((p[:, 0] + p[:, 2]) * 42) > -0.2))


def worn_leather(p, near):
	return mix(leather(p, None, rgb(LEATHER)), rgb((236, 204, 134)), 0.7 * step(0.05, 0.01, near + 0.05 * (rough(p, 9, 51) - 0.5)))


def seats(p, near):  # dark where they meet the hide
	low = p[:, 1] - np.array([skin(z, 0).y for z in p[:, 2]])
	c = worn_leather(p, near)
	return mix(c, c * 0.45, step(0.22, 0.04, low))


def iron(p, near):
	return mix(steel(p, None, rgb(STEEL)), rgb((216, 214, 208)), 0.6 * step(0.03, 0.005, near))


def lay(pieces, size):  # (piece -> its paint) -> their picture; leaves each one's place on it in bugparts.painted
	points, faces, spans = [], [], {}
	for i, piece in enumerate(pieces):
		vs, fs, mid, _ = molds[piece]
		at, real = np.array([v + mid for v in vs]), np.array(REAL.get(piece, (1, 1, 1)))
		spans[piece] = len(points), len(faces), len(faces) + len(fs)
		faces += [[len(points) + k for k in f] for f in fs]
		points += list(at * real)
	me = bpy.data.meshes.new("Lay")
	me.from_pydata([V(p) for p in points], [], faces)
	ob = bpy.data.objects.new("Lay", me)
	bpy.context.scene.collection.objects.link(ob)
	bpy.context.view_layer.objects.active = ob
	ob.select_set(True)
	me.uv_layers.new(name="UVMap")
	bpy.ops.object.mode_set(mode="EDIT")
	bpy.ops.mesh.select_all(action="SELECT")
	bpy.ops.uv.smart_project(angle_limit=math.radians(50), island_margin=0.006)
	bpy.ops.object.mode_set(mode="OBJECT")
	uvs = np.array([l.uv[:] for l in me.uv_layers[0].data])
	starts = [f.loop_start for f in me.polygons]
	bpy.data.objects.remove(ob)
	assert uvs.min() >= 0 and uvs.max() <= 1
	points, picture, done = np.array(points), np.zeros((size, size, 4)), np.zeros((size, size), bool)
	for piece, (_, first, last) in spans.items():
		seen, ys, xs = [], [], []
		for f in range(first, last):
			n = len(faces[f])
			for k in range(1, n - 1):
				loops = [starts[f], starts[f] + k, starts[f] + k + 1]
				(ax, ay), (bx, by), (cx, cy) = corners = uvs[loops] * size - 0.5
				area = (bx - ax) * (cy - ay) - (cx - ax) * (by - ay)
				if abs(area) < 1e-9:
					continue
				lo, hi = np.maximum(np.floor(corners.min(0)).astype(int), 0), np.minimum(np.ceil(corners.max(0)).astype(int), size - 1)
				x, y = np.meshgrid(np.arange(lo[0], hi[0] + 1), np.arange(lo[1], hi[1] + 1))
				b, c = ((x - ax) * (cy - ay) - (cx - ax) * (y - ay)) / area, ((bx - ax) * (y - ay) - (x - ax) * (by - ay)) / area
				within = (b >= -0.02) & (c >= -0.02) & (b + c <= 1.02)
				b, c = b[within][:, None], c[within][:, None]
				p = points[[faces[f][0], faces[f][k], faces[f][k + 1]]]
				seen.append(p[0] * (1 - b - c) + p[1] * b + p[2] * c)
				ys.append(y[within])
				xs.append(x[within])
		p, ys, xs = np.concatenate(seen), np.concatenate(ys), np.concatenate(xs)
		bm = bmesh.new()  # how far each point is from an edge
		bv = {i: bm.verts.new(V(points[i])) for f in faces[first:last] for i in f}
		for f in faces[first:last]:
			bm.faces.new([bv[i] for i in f])
		bm.normal_update()
		near = np.full(len(p), 9.0)
		for e in bm.edges:
			if len(e.link_faces) < 2 or e.calc_face_angle() > 0.75:
				a, b = (np.array(v.co) for v in e.verts)
				t = np.clip((p - a) @ (b - a) / max((b - a) @ (b - a), 1e-9), 0, 1)
				near = np.minimum(near, np.linalg.norm(p - a - t[:, None] * (b - a), axis=1))
		bm.free()
		picture[ys, xs] = np.concatenate([np.clip(pieces[piece](p, near), 0, 1), np.ones((len(p), 1))], -1)
		done[ys, xs] = True
		ends = starts[last] if last < len(starts) else len(uvs)
		bugparts.painted[piece] = None, uvs[starts[first]:ends].tolist(), PICTURES[picture_name(piece)]
	print("the picture is", round(done.mean() * 100), "% used")
	for _ in range(5):  # run over its edges, so none shows as a line
		total, count = np.zeros_like(picture), np.zeros((size, size, 1))
		for axis in (0, 1):
			for way in (1, -1):
				total += np.roll(picture * done[..., None], way, axis)
				count += np.roll(done, way, axis)[..., None]
		new = ~done & (count[..., 0] > 0)
		picture[new] = (total / np.maximum(count, 1))[new]
		done |= new
	return picture


def glass():  # the wing's, seen flat, the same on both its faces: a net of cells, a dark mark by the tip, amber at the root. Clear elsewhere
	x, z = np.meshgrid((np.arange(1024) + 0.5) / 1024 * LONG, (np.arange(256) + 0.5) / 256 * DEEP - DEEP_FROM)
	size, spot = np.array([0.34, 0.24]), np.stack([x, z], -1)
	cell = np.floor(spot / size)
	gaps = []
	for i in np.ndindex(3, 3):
		at = cell + np.array(i) - 1
		jolt = np.stack([np.sin(at @ np.array([127.1, 311.7]) + k * 2.4) * 43758.5453 % 1 for k in (0, 1)], -1)
		gaps.append(np.linalg.norm((at + 0.5 + 0.7 * (jolt - 0.5)) * size - spot, axis=-1))
	first, second = np.sort(gaps, axis=0)[:2]
	net = step(0.06, 0.035, second - first) * 0.95
	t = (z - front(x)) / np.maximum(back(x) - front(x), 0.05)
	mark = step(0.27, 0.2, t) * step(7.0, 7.08, x) * step(7.95, 7.87, x) * 0.95
	root = step(1.7, 0.1, x + 0.6 * abs(t - 0.5)) * 0.7
	c = np.ones((*x.shape, 3)) * rgb(DARK)
	c = np.where((root > net)[..., None], rgb((214, 150, 52)), c)
	c = np.where((mark > net)[..., None], rgb((120, 66, 26)), c)
	return np.concatenate([c, np.maximum.reduce([net, mark, root])[..., None]], -1)


picture_name = lambda piece: (BODY.title() if piece in FITTED else WINGS.title() if piece in WINGED else "") + "Colors"
DEEP, DEEP_FROM = 2.35, 1.25  # how much of the wing's depth its picture shows, and how far ahead of its middle that starts
pictures = {
	picture_name("Head"): lay({"Head": head_paint, "Mandible": jaw, "Block": dark, "Segment": segment, "Band": dark, "Feeler": horn, "Antennae": horn, "Eyelid": lid, "Stirrup": iron}, 512),
	picture_name("Body"): lay({"Body": body, "Stripes": lime, "Saddle": stitched, "Seats": seats, "Straps": worn_leather}, 512),
	picture_name("Wing"): glass(),
}
vs, fs, mid, _ = molds["Wing"]
bugparts.painted["Wing"] = None, [((vs[i] + mid).x / LONG, ((vs[i] + mid).z + DEEP_FROM) / DEEP) for f in fs for i in f], PICTURES[picture_name("Wing")]

name = f"Dragonfly {BODY.title()} {WINGS.title()}"
BALL = bugparts.SHARED_IDS["Ball"]
for shared in ("Ball", "Rod"):  # none of its parts is one: stick() only measured by the Rod
	del molds[shared], bugparts.SHARED_IDS[shared]
worn = {p["piece"] for p in gear}
ids = {piece: MESH_IDS[upload_name(piece)] for piece in molds if piece not in worn}
save(name, {"Body": 1, "Head": 1, "Mandible": 2, "Eye": 2, "Pupil": 2, "Tail": 9, "Band": 8, "Antenna": 5, "Leg": 6, "Shin": 6, "Foot": 6, "Wing": 4, "Veins": 4, "Saddle": 1, "Stirrup": 2}, 22, ids, "dragonfly", gear)
out = os.path.join(bugparts.MODELS, name.lower().replace(" ", "-"))
if (BODY, WINGS) in GAME:  # the game's, saddled, with where his riders go: seats from front to back, their right ankles, and the grip (Dragonfly.seat). A piece not uploaded yet is an egg, as big and of its color
	body_part = next(p for p in parts if p["name"] == "Body")
	at_rest = bugparts.placed(body_part, body_part["cf"]).inverted()
	spots = {"Grip": V((0.2, skin(-2.28, 0).y + 0.72, -2.32))}
	for i, z in enumerate(PLACES):
		spots |= {f"Seat {i + 1}": V((0, seat_top(z), z - 0.1)), f"Ankle {i + 1}": places[z]}
	marks = "".join(f'<Item class="Attachment"><Properties><string name="Name">{n}</string><CoordinateFrame name="CFrame">' + "".join(f"<{t}>{v:.5f}</{t}>" for t, v in zip("XYZ", at_rest @ p)) + "".join(f"<R{i}{j}>{int(i == j)}</R{i}{j}>" for i in range(3) for j in range(3)) + "</CoordinateFrame></Properties></Item>" for n, p in spots.items())
	def egged(item):
		hidden = '<float name="Transparency">1</float>' * (re.search(r'<string name="Name">(.*?)<', item[1])[1] in ("Straps", "Veins") or 'name="Name">Antenna<' in item[1] and "<Z>1.5" in item[1])  # as eggs these would swallow him
		return (re.sub(r'<Vector3 name="InitialSize">.*?</Vector3>', '<Vector3 name="InitialSize"><X>1</X><Y>1</Y><Z>1</Z></Vector3>', re.sub(r'<Content name="TextureID">.*?</Content>', "", item[1]))
			.replace("<url></url>", f'<url>{BALL}</url>', 1) + hidden + "</Properties>")
	root["name"], saddle["kids"] = GAME[BODY, WINGS], saddle_kids
	model = bugparts.xml(root, {piece: MESH_IDS[upload_name(piece)] for piece in molds}).removesuffix("</Item>\n") + '<Item class="StringValue"><Properties><string name="Name">Walk</string><string name="Value">dragonfly</string></Properties></Item>\n</Item>\n'
	model = re.sub(r'((?:(?!</Properties>).)*<Content name="MeshId"><url></url>(?:(?!</Properties>).)*)</Properties>(?:<Item class="SurfaceAppearance">.*?</Item>)?', egged, model)
	model, n = re.subn(r'(<string name="Name">Body</string>.*?</Properties>(?:<Item class="SurfaceAppearance">.*?</Item>)?)', lambda m: m[1] + marks, model, count=1)
	assert n == 1
	with open(os.path.join(os.path.dirname(TOOLS), "src", "shared", "Models", "Bugs", root["name"] + ".rbxmx"), "w", encoding="utf8") as f:
		f.write('<roblox version="4">\n' + model + "</roblox>\n")
	print("in the game as", root["name"], "with eggs for", [k for k in molds if not MESH_IDS[upload_name(k)]])
	saddle["kids"] = []
with open(os.path.join(out, "film.rbxmx"), "w", encoding="utf8") as f:  # the model as the game would have it, each MeshId its piece's name: for tools/film-hero.mjs --model, before anything is uploaded
	f.write('<roblox version="4">\n' + bugparts.xml(root, {piece: piece for piece in molds}).removesuffix("</Item>\n") + '<Item class="StringValue"><Properties><string name="Name">Walk</string><string name="Value">dragonfly</string></Properties></Item>\n</Item>\n</roblox>\n')
root["kids"] = saddle_kids
bugparts.rbxmx(out, f"Dragonfly {BODY.title()} Saddle", {p: MESH_IDS[upload_name(p)] for p in worn}, "")
for piece in molds:
	target = os.path.join(bpy.app.tempdir, f"BB_dragonfly_{upload_name(piece)}.obj")
	shutil.copyfile(os.path.join(out, "meshes", "gear" if piece in worn else "", piece + ".obj"), target)
	bugparts.named(target)
	os.replace(target, os.path.join(UPLOAD, os.path.basename(target)))  # whole at once, so builds can run side by side

for picture, px in pictures.items():
	img = bpy.data.images.new(picture, px.shape[1], px.shape[0], alpha=True)
	img.pixels = px.astype(np.float32).ravel()
	img.filepath_raw, img.file_format = os.path.join(bpy.app.tempdir, f"BB_dragonfly_{picture}.png"), "PNG"
	img.save()
	os.replace(img.filepath_raw, os.path.join(UPLOAD, os.path.basename(img.filepath_raw)))
	bpy.data.images.remove(img)
painted_as = {}
for p, ob in zip(parts, [ob for ob in bpy.context.scene.objects if ob.type == "MESH"]):  # over its color, as the game lays it on
	assert ob.name.split(".")[0] == p["name"]
	if p["piece"] in bugparts.painted:
		picture = picture_name(p["piece"])
		if picture not in painted_as:
			px = pictures[picture]
			img = bpy.data.images.new(picture + " laid on", px.shape[1], px.shape[0])
			img.pixels = np.dstack([px[..., :3] * px[..., 3:] + rgb(p["color"]) * (1 - px[..., 3:]), np.ones(px.shape[:2])]).astype(np.float32).ravel()
			img.pack()
			mat = painted_as[picture] = bpy.data.materials.new(picture)
			mat.use_nodes = True
			node = mat.node_tree.nodes.new("ShaderNodeTexImage")
			node.image = img
			mat.node_tree.links.new(node.outputs[0], next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs[0])
			mat.node_tree.nodes.active = node
			mat.diffuse_color = (1, 1, 1, 1 - p.get("clear", 0))
		ob.active_material = painted_as[picture]
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(out, name + ".blend"), compress=True)

# --- the views: from the front quarter, the side, above, the front, the back quarter and close by the seats; without its saddle, then with it and three ants
scene, cam = bpy.context.scene, bpy.context.scene.camera
to_blender = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
extra = [ob for ob in scene.objects if ob.name.split(".")[0] in ("Saddle", "Seats", "Straps", "Stirrup")]
prims = {}
for ant, _ in riders:
	for p in ant:
		kind, turn = p["kind"], Matrix()
		if kind not in prims:
			bm = bmesh.new()
			if kind == "ball":
				bmesh.ops.create_uvsphere(bm, u_segments=20, v_segments=12, radius=0.5)
			elif kind == "cylinder":
				bmesh.ops.create_cone(bm, cap_ends=True, segments=16, radius1=0.5, radius2=0.5, depth=1)
			else:
				bmesh.ops.create_cube(bm, size=1)
			prims[kind] = bpy.data.meshes.new(kind)
			bm.to_mesh(prims[kind])
			bm.free()
			if kind == "mesh":
				prims[kind] = bpy.data.meshes.new("Antennae")
				build = {"__file__": os.path.join(TOOLS, "build-ant.py"), "__name__": "ant"}
				exec(source.split("root = {")[0], build)
				prims[kind].from_pydata(build["MESH"], [], build["faces"])
			prims[kind].shade_smooth() if kind == "ball" else None
			prims[kind].materials.append(None)
		if kind == "cylinder":
			turn = Matrix.Rotation(math.pi / 2, 4, "Y")
		ob = bpy.data.objects.new("Rider", prims[kind])
		scene.collection.objects.link(ob)
		ob.matrix_world = to_blender @ p["cf"] @ Matrix.Diagonal((*p["size"], 1)) @ turn
		ob.color = (*[((c / 255 + 0.055) / 1.055) ** 2.4 for c in p["color"]], 1)
		ob.material_slots[0].link = "OBJECT"
		ob.active_material = bpy.data.materials.get(str(p["color"])) or bpy.data.materials.new(str(p["color"]))
		ob.active_material.diffuse_color = ob.color
		extra.append(ob)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(out, "film.blend"), compress=True, copy=True)  # with its ants, for tools/film-dragonfly.py
W, H = 900, 560
scene.render.resolution_x, scene.render.resolution_y = W, H
bpy.context.view_layer.update()
VIEWS = [((-1, 0.55, -1.25), (0, 2.6, 2), 21), ((-1, 0, 0), (0, 3, 4), 20), ((0, 1, 0), (0, 0, 4), 36), ((0, 0.12, -1), (0, 3.4, 0), 21), ((1, 0.6, 1.3), (0, 2.6, 3), 23), ((-1, 0.45, -0.8), (0, 3.2, -1), 9.5)]  # from where, at what, studs across
for file, shown in (("bare.png", False), ("sheet.png", True)):
	for ob in extra:
		ob.hide_render = not shown
	images = []
	for way, at, wide in VIEWS:
		way, at = (to_blender.to_3x3() @ V(v) for v in (way, at))
		cam.matrix_world = Matrix.Translation(at + way.normalized() * 60) @ way.to_track_quat("Z", "Y").to_matrix().to_4x4()
		cam.data.ortho_scale = wide
		bpy.ops.render.render(write_still=True)
		img = bpy.data.images.load(scene.render.filepath)
		images.append(np.array(img.pixels[:], dtype=np.float32).reshape(H, W, 4))
		bpy.data.images.remove(img)
	grid = np.concatenate([np.concatenate(images[3:], axis=1), np.concatenate(images[:3], axis=1)])
	sheet = bpy.data.images.new("Sheet", W * 3, H * 2)
	sheet.pixels = grid.ravel()
	sheet.filepath_raw, sheet.file_format = os.path.join(out, file), "PNG"
	sheet.save()
