# The Dragonfly (a Monstrum, Keywords.luau), after the five pencil sketches: two bodies, two pairs of wing shapes, and a saddle that seats three ants in a line.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --factory-startup --python-exit-code 1 -P tools/build-dragonfly.py -- <regular|wide> <square|sharp>
#   ->  assets/models/dragonfly/dragonfly-<body>-<wings>/: meshes/ (the saddle's in meshes/gear), bare.png, sheet.png (saddled, with three ants to show they fit), the .blend and,
#       once MESH_IDS is filled, the .rbxmx and the saddle's own; assets/models/big-bugs-upload/dragonfly/: what to upload, each mesh once over all four
# shortcut: Walk.gaits has no "dragonfly" and BugAnim no four-wing flap yet: write those before the .rbxmx goes in the game.
import math, os, shutil, sys
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bmesh, bpy, numpy as np
import bugparts
from beeparts import eye_molds, eyes
from bugparts import Matrix, V, ball, group, keep, load, molded, molds, parts, root, save, stick

BODY, WINGS = sys.argv[sys.argv.index("--") + 1:]
assert BODY in ("regular", "wide") and WINGS in ("square", "sharp")
WIDE = BODY == "wide"
TOOLS, MODELS = os.path.dirname(os.path.abspath(__file__)), bugparts.MODELS
UPLOAD = os.path.join(MODELS, "big-bugs-upload", "dragonfly")
bugparts.MODELS = os.path.join(MODELS, "dragonfly")
bugparts.JOINTED |= {"Tail", "Wing", "Mandible"}
os.makedirs(UPLOAD, exist_ok=True)

# By upload name: the meshes cut to the body's width have one for each body
MESH_IDS = dict.fromkeys(["RegularBody", "RegularStripes", "WideBody", "WideStripes", "Head", "Mandible", "Block", "Segment", "Band", "Feeler", "SquareWing", "SquareVeins", "SharpWing", "SharpVeins",
	"RegularSaddle", "RegularSeats", "RegularStraps", "WideSaddle", "WideSeats", "WideStraps", "Stirrup"], "")
OLD = {"Antennae": "rbxassetid://138882180858686", "Round": "rbxassetid://81970724207068", "Eyelid": "rbxassetid://84660014598646"}  # uploaded long ago: the ant's antennae (Mereum's) and the bees' (build-bumblebee.py)
FITTED, WINGED = {"Body", "Stripes", "Saddle", "Seats", "Straps"}, {"Wing", "Veins"}
upload_name = lambda piece: (BODY.title() if piece in FITTED else WINGS.title() if piece in WINGED else "") + piece

SKIN, DARK, STRIPE, LID = (36, 122, 132), (22, 44, 56), (164, 190, 70), (24, 84, 94)
GLASS, JAW, BLACK = (190, 226, 236), (196, 178, 132), (10, 8, 12)
HIDE, LEATHER, STEEL = (100, 62, 26), (184, 120, 42), (150, 150, 154)

shapes = {}  # piece -> (verts, faces): solids gathered into one mesh


def solid(piece, verts, faces=None):  # a closed solid; no faces: the hull of its points
	bm = bmesh.new()
	vs = [bm.verts.new(v) for v in verts]
	if faces is None:
		inside = bmesh.ops.convex_hull(bm, input=vs)["geom_interior"]
		bmesh.ops.delete(bm, geom=[v for v in inside if isinstance(v, bmesh.types.BMVert)], context="VERTS")
	else:
		for f in faces:
			bm.faces.new([vs[i] for i in f])
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
	bm.verts.index_update()
	assert all(len(e.link_faces) == 2 for e in bm.edges), (piece, "isn't closed all round")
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


def loft(piece, rings):  # rings of as many points each, joined up and closed at both ends
	n = len(rings[0])
	solid(piece, [v for r in rings for v in r], [[i * n + j, i * n + (j + 1) % n, (i + 1) * n + (j + 1) % n, (i + 1) * n + j] for i in range(len(rings) - 1) for j in range(n)] + [list(range(n)), list(range((len(rings) - 1) * n, len(rings) * n))])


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


loft("Body", [[skin(z, a) for a in np.linspace(0, math.tau, 14, endpoint=False)] for z, _, _ in SHAPE])
for z in (-2.2, 0, 1.75):  # slanting down its flanks, clear of the saddle and the wings
	for s in (1, -1):
		cover("Stripes", (z - 0.13, z + 0.13), s * np.linspace(1.25, 2.3, 5), -0.05, 0.025, 0.25)

# --- the head: a rounded block, its eyes out at the corners, blocky mandibles under them
HEAD, HEAD_SIZE = V((0, MIDDLE - 0.05, -3.5)), V((1.02, 0.74, 0.86))
power = lambda v, e: math.copysign(abs(v) ** e, v)
solid("Head", [V((HEAD_SIZE.x * power(math.cos(b), 0.75) * power(math.cos(a), 0.75), HEAD_SIZE.y * power(math.sin(b), 0.75), HEAD_SIZE.z * power(math.cos(b), 0.75) * power(math.sin(a), 0.75)))
	for b in np.linspace(-math.pi / 2, math.pi / 2, 9) for a in np.linspace(0, math.tau, 14, endpoint=False)])
# one serves both sides: turned half round on its own length, the right is the left. It turns at its root
box("Mandible", (0.08, 0, -0.3), (0.17, 0.17, 0.42))
box("Mandible", (-0.06, 0, -0.78), (0.28, 0.17, 0.15))
box("Mandible", (-0.2, 0, -0.42), (0.13, 0.13, 0.09))

# --- the tail: one segment and one dark band, made smaller and smaller. Each turns where it meets the one before
circle = lambda z, r: [V((r * math.cos(a), r * math.sin(a), z)) for a in np.linspace(0, math.tau, 12, endpoint=False)]
loft("Segment", [circle(z, r) for z, r in ((-0.12, 0.7), (0, 0.93), (0.14, 1), (0.75, 0.96), (1, 0.88))])
loft("Band", [circle(z, r) for z, r in ((0.84, 0.9), (0.87, 0.985), (0.99, 0.95), (1.03, 0.8))])
# one of the four on its stub, out along +Z and curling up: smooth, thick at its root
bend = [V((0, 0.85 * t ** 1.7, 1.55 * t)) for t in np.linspace(0, 1, 9)]
rings = []
for i, (spot, r) in enumerate(zip(bend, np.linspace(1, 0.12, 9) ** 0.8 * 0.13)):
	way = (bend[min(i + 1, 8)] - bend[max(i - 1, 0)]).normalized()
	out = V((1, 0, 0)).cross(way)
	rings.append([spot + (V((1, 0, 0)) * math.cos(a) + out * math.sin(a)) * r for a in np.linspace(0, math.tau, 8, endpoint=False)])
loft("Feeler", rings)
solid("Block", [V((x, y, z)) / 2 for x, y, z in ((s * a, t * b, u * c) for s in (1, -1) for t in (1, -1) for u in (1, -1) for a, b, c in ((1, 0.78, 0.78), (0.9, 1, 0.78), (0.9, 0.78, 1)))])

# --- the wings, flat, out along +X from their root: (x, front edge, back edge). Turned over, one side's is the other's
LONG = 9
OUTLINE = {"square": [(0, -0.26, 0.26), (1.2, -0.42, 0.4), (4.5, -0.78, 0.68), (LONG - 0.15, -1.12, 0.96), (LONG, -1.02, 0.86)],
	"sharp": [(0, -0.24, 0.24), (0.9, -0.34, 0.42), (2.2, -0.46, 0.84), (3.8, -0.6, 1.08), (5.4, -0.76, 0.98), (7, -0.94, 0.5), (8.2, -1.08, -0.2), (LONG, -1.2, -1.14)]}[WINGS]
front, back = (lambda x: np.interp(x, [o[0] for o in OUTLINE], [o[1] for o in OUTLINE])), (lambda x: np.interp(x, [o[0] for o in OUTLINE], [o[2] for o in OUTLINE]))
loft("Wing", [[V((x, y, z)) for y, z in ((-0.025, a), (0.025, a), (0.025, b), (-0.025, b))] for x, a, b in OUTLINE])
inside = lambda x, t: V((x, 0, front(x) + (back(x) - front(x)) * t))  # t: 0 at its front edge, 1 at its back one


def vein(points, wide):
	for a, b in zip(points, points[1:]):
		bar("Veins", a, b + (b - a).normalized() * 0.03, wide, 0.09)


vein([inside(o[0], 0.02) for o in OUTLINE], 0.17)
vein([inside(o[0], 0.98) for o in OUTLINE], 0.07)
if WINGS == "square":  # a stem down its middle with twigs, as in the first sketch, and its end closed off
	vein([inside(x, 0.5) for x in (0, 3, 6, LONG - 0.5)], 0.1)
	vein([inside(LONG - 0.03, 0), inside(LONG - 0.03, 1)], 0.1)
	for x in np.arange(1.6, LONG - 1.2, 1.15):
		vein([inside(x, 0.5), inside(x + 0.75, 0.2)], 0.06)
		vein([inside(x + 0.4, 0.5), inside(x + 1.15, 0.8)], 0.06)
else:  # short ticks off the front edge, as in the fourth
	vein([inside(x, 0.4) for x in (0, 2.2, 4.5, 6.6, 8.2)], 0.08)
	for x in np.arange(1.2, LONG - 1.6, 0.95):
		vein([inside(x, 0.02), inside(x + 0.35, 0.4)], 0.06)
		vein([inside(x + 0.3, 0.4), inside(x + 0.75, 0.8)], 0.05)

# --- the ants that ride it: build-ant.py's own, seated
with open(os.path.join(TOOLS, "build-ant.py"), encoding="utf8") as f:
	source = f.read()
assert "\nWALK = " in source
PLACES, PAD = (-1.62, -0.02, 1.58), 0.45 if WIDE else 0.3  # where along the thorax each one sits, and how high off it
seat_top = lambda z: skin(z, 0).y + PAD
THIGH, SHIN = V((0.92, -0.22, -0.3)), V((0.42, -0.9, 0.05)) if WIDE else V((0.18, -0.97, 0.05))  # right-hand directions


def seated(z):  # an ant's parts, sat at z, and the middle of the sole of each foot by side
	ant = {"__file__": os.path.join(TOOLS, "build-ant.py"), "__name__": "ant"}
	exec(source.split("\nWALK = ")[0], ant)
	for p in ant["parts"]:
		p["cf"] = Matrix.Translation((0, seat_top(z) - 1.17, z - 0.1)) @ p["cf"]
	named = lambda n, s: [p for p in ant["parts"] if p["name"] == n and p["cf"].translation.x * s > 0]
	soles = {}
	for s in (1, -1):
		(thigh,), (shin,), feet = named("Leg", s), named("Shin", s), named("Foot", s)
		moved = [thigh, shin, *feet]
		for p, way in ((thigh, THIGH), (shin, SHIN)):
			x = p["cf"].to_3x3().col[0]
			at = p["cf"].translation - x * p["size"].x / 2
			to = V((way.x * s, way.y, way.z)).normalized()
			by = Matrix.Translation(at) @ x.rotation_difference(to).to_matrix().to_4x4() @ Matrix.Translation(-at)
			for q in moved[moved.index(p):]:
				q["cf"] = by @ q["cf"]
		ankle = shin["cf"] @ V((shin["size"].x / 2, 0, 0))
		for t, p in zip((1, -1), feet):  # flat in the stirrup
			p["cf"] = Matrix.Translation(ankle + V((t * 0.09, -0.03, -0.17))) @ Matrix.Rotation(t * -0.3, 4, "Y")
		soles[s] = ankle + V((0, -0.12, -0.17))
	return ant["parts"], soles


riders = [seated(z) for z in PLACES]

# --- the saddle: a hide over the thorax above the wings, three seats on it, two girths between the wings, the front one's stirrups
cover("Saddle", np.linspace(-2.2, 2.3, 7), np.linspace(-0.88, 0.88, 9), -0.04, 0.07)
for z in PLACES:
	y, wide = skin(z, 0).y, 0.5
	solid("Seats", [V((x * wide * k, y + h, z + d)) for x in (1, -1) for k, h, d in ((1, -0.12, -0.52), (1, -0.12, 0.66), (0.98, PAD - 0.1, -0.5), (0.98, PAD - 0.1, 0.62), (0.75, PAD, -0.42), (0.75, PAD, 0.55))])
	solid("Seats", [V((x * wide * k, y + h, z + d)) for x in (1, -1) for k, h, d in ((1, 0, 0.62), (1, 0, 0.84), (1, PAD + 0.12, 0.7), (1, PAD + 0.12, 0.86), (0.6, PAD + 0.3, 0.76), (0.6, PAD + 0.3, 0.88))])  # its back
y = skin(-2.28, 0).y
solid("Seats", [V((x * k, y + h, d)) for x in (1, -1) for k, h, d in ((0.4, -0.1, -2.42), (0.4, -0.1, -2.12), (0.34, 0.42, -2.4), (0.34, 0.42, -2.2), (0.2, 0.5, -2.38), (0.2, 0.5, -2.24))])  # the pommel
for z in (-1.28, 1.36):
	cover("Straps", (z - 0.13, z + 0.13), np.linspace(-math.pi, math.pi, 25), 0.03, 0.12)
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
keep("Antennae", *load("../mereum/meshes/Antennae.obj", (0, 10.5, -0.35)))  # the ant's, both in one, from between their roots
eye_molds()
bugparts.even.add("Block")

# --- put together
molded("Body", "Body", SKIN)
molded("Stripes", "Stripes", STRIPE)
ball("Neck", (0, MIDDLE - 0.03, FRONT), (0.9, 0.85, 0.7), DARK)
head = molded("Head", "Head", SKIN, frame=Matrix.Translation(HEAD))
eyes(HEAD + V((0, 0.3, -0.42)), 0.84, LID, head, 1.95, -0.3)
ball("Mouth", HEAD + V((0, -0.3, -0.72)), (0.9, 0.36, 0.34), BLACK, head)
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
last = molded("Tail", "Segment", DARK, tail, frame := Matrix.Translation(at) @ frame.to_3x3().to_4x4(), (across * 1.05, tall * 1.05, 0.5))  # the stub
for turn in (55, 125, 235, 305):  # degrees round the tail
	molded("Antenna", "Feeler", DARK, last, frame @ Matrix.Rotation(math.radians(turn), 4, "Z") @ Matrix.Translation((0, 0.09, 0.32)))

for pair, z, knee_z, foot_z in (("Front", -1.75, -0.5, -0.85), ("Middle", 0, 0, 0), ("Hind", 1.65, 0.45, 0.85)):
	for s, side in ((1, "Right"), (-1, "Left")):
		g = group(side + pair + "Leg")
		hip = skin(z, s * 2.15, -0.12)
		knee, ankle = hip + V((s * 0.75, 0.12, knee_z)), V((hip.x + s * 1.15, 0.22, z + foot_z))
		for name, a, b, thick in (("Leg", hip, knee, 0.52), ("Shin", knee, ankle, 0.42)):
			stick(name, a, b, thick, DARK, g)["piece"] = "Block"
		ball("Knee", knee, 0.54, DARK, g)
		way = V((ankle.x - hip.x, 0, ankle.z - hip.z)).normalized() * 0.3
		stick("Foot", ankle + V((0, -0.1, 0)) - way * 0.5, ankle + V((0, -0.1, 0)) + way, 0.24, DARK, g)["piece"] = "Block"

for pair, z, sweep, lift, scale in (("Front", -0.72, 0.17 if WINGS == "square" else 0.1, 0.3, 1), ("Hind", 0.86, -0.07 if WINGS == "square" else -0.1, 0.2, 0.93)):
	for s, side in ((1, "Right"), (-1, "Left")):
		at = skin(z, s * 1.12, -0.1)
		frame = Matrix.Translation(at) @ Matrix.Rotation(s * sweep, 4, "Y") @ Matrix.Rotation(s * lift, 4, "Z") @ Matrix.Rotation(0 if s > 0 else math.pi, 4, "Z")
		g = group(side + pair + "Wing")
		wing = molded("Wing", "Wing", GLASS, g, frame, (scale, 1, scale))
		wing["clear"] = 0.45
		molded("Veins", "Veins", DARK, wing, frame, (scale, 1, scale))
		ball("Hinge", at, 0.56, DARK, g)

saddle = group("Saddle")
gear = [molded("Saddle", "Saddle", HIDE, saddle), molded("Seats", "Seats", LEATHER, saddle), molded("Straps", "Straps", LEATHER, saddle)]
for s, sole in riders[0][1].items():
	gear.append(molded("Stirrup", "Stirrup", STEEL, saddle, Matrix.Translation(sole)))
saddle_kids = list(saddle["kids"])

name = f"Dragonfly {BODY.title()} {WINGS.title()}"
del molds["Rod"], bugparts.SHARED_IDS["Rod"]  # stick() measured by it, but its sticks here are all Blocks
worn = {p["piece"] for p in gear}
ids = {piece: OLD.get(piece) or MESH_IDS[upload_name(piece)] for piece in molds if piece not in worn | set(bugparts.SHARED_IDS)}
save(name, {"Body": 1, "Head": 1, "Mandible": 2, "Eye": 2, "Pupil": 2, "Tail": 9, "Band": 8, "Antenna": 5, "Leg": 6, "Shin": 6, "Foot": 6, "Wing": 4, "Veins": 4, "Saddle": 1, "Stirrup": 2}, 22, ids, "dragonfly", gear)
out = os.path.join(bugparts.MODELS, name.lower().replace(" ", "-"))
root["kids"] = saddle_kids
bugparts.rbxmx(out, f"Dragonfly {BODY.title()} Saddle", {p: MESH_IDS[upload_name(p)] for p in worn}, "")
for piece in molds:
	if piece not in OLD and piece not in bugparts.SHARED_IDS:
		target = os.path.join(bpy.app.tempdir, f"BB_dragonfly_{upload_name(piece)}.obj")
		shutil.copyfile(os.path.join(out, "meshes", "gear" if piece in worn else "", piece + ".obj"), target)
		bugparts.named(target)
		os.replace(target, os.path.join(UPLOAD, os.path.basename(target)))  # whole at once, so builds can run side by side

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
		extra.append(ob)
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
