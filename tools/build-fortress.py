# A draft of the stacked fortress, from Rafa's 2026-12-26 sketch (0.2 studs to a pixel of it): assets/models/fortress/Fortress.blend,
# front.png, angle.png, back.png, side.png, Fortress.rbxmx (the same in plain Roblox parts: nothing to upload) and, with "film" after --, wind.mp4 (the banners' loop).
# With "door" after -- it only films the vault door: vault.mp4.
# It's hollow (AIR) to heroes and solid to bugs (Surfaces.solid): parts named FortRoom are the first's, FortMass the second's.
# Its watchtower alone, the standard for the maps' corner towers, goes in assets/models/watchtower/: Watchtower.rbxmx and tower.png.
# tools/test-fortress-zfight.mjs checks that no faces flicker in its rooms.
# With "parts" it only writes Fortress.rbxmx, no pictures. With "walls" it makes only the perimeter walls' pieces, in assets/models/walls/ ("walls parts": no pictures).
# Run from the Telhi root: blender -b --factory-startup --python-exit-code 1 -P tools/build-fortress.py [-- film]
# Blender space, in studs: it stands on z = 0, its front to -Y, X to the right as you face it.
import base64, contextlib, math, os, subprocess, sys
import bmesh, bpy
from mathutils import Matrix, Vector as V

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "models", "fortress")
LOOP = 48  # frames of the banners' wave
FRONT, RIGHT, BACK, LEFT = (Matrix.Rotation(i * math.pi / 2, 4, "Z") for i in range(4))
AT = Matrix()  # where what's being built goes: facade() turns it round for the back
os.makedirs(OUT, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


# --- the same pieces as Roblox parts, kept beside the Blender ones as they're made
TO_ROBLOX = Matrix(((-1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))  # its front goes from -Y to -Z, its up to +Y
UPRIGHT = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))  # a part's own (x, y, z) in a piece's: (x, -z, y)
ROUND = Matrix(((0, 0, 1, 0), (0, 1, 0, 0), (-1, 0, 0, 0), (0, 0, 0, 1))).inverted()  # a cylinder's own X up a piece's Z
model = {"name": "Fortress", "kids": []}
inside = [model]
FLOOR = 2.6  # the ground hall's floor: the bottom of the round tunnels
AIR = [  # the rooms, their stairwells and the doorways, as (x0, x1, y0, y1, z0, z1): cut out of every block they meet. They keep clear of the slabs of the leaning walls
	(-34.5, 34.5, -20, 20, FLOOR, 19), (-34.5, 34.5, -20, 20, 20.2, 37.6),  # the great hall and the gallery round it
	(-15, 15, -9, 9, 19, 20.2), (27.5, 34.5, -15, 14, 19, 20.2), (-33, -26, -13, 16, 37.6, 39),
	(-33, 34.5, -18, 18, 39, 59.6), (-18, 16, 5.8, 12, 59.6, 61),  # the war room
	(-25, 22, -12, 12, 61, 85.1), (-8, 3, -6, -0.3, 85.1, 86.5),  # the upper hall
	(-13, 3, -6, 6, 86.5, 106.5), (-13, -1.5, -6, -0.3, 106.5, 108.1),  # the keep and the hatch to its roof
	(-7.2, 7.2, -31, -20, 0.3, 14.9), (-7.2, 7.2, 20, 31, 0.3, 14.9),  # the doorways
]
DOORWAY = {("Base", "front"): (7.3, 14.9), ("Base", "back"): (7.3, 14.9)}  # a hole in a leaning wall: half its width, its height


CUT = []  # the blocks cut so far: a later one leaves out what it shares with them, or their walls flicker in one plane


def cut(b, clear=0.0, less=()):  # a box less the AIR in it, and clear studs round that, as boxes: (x0, x1, y0, y1, z0, z1), where AT is
	left = [b]
	for a in [*(tuple(v + (clear if i % 2 else -clear) for i, v in enumerate(a)) for a in AIR), *less]:
		if AT[0][0] < 0:
			a = (-a[1], -a[0], -a[3], -a[2], a[4], a[5])
		out = []
		for c in left:
			if any(min(c[i + 1], a[i + 1]) - max(c[i], a[i]) < 1e-3 for i in (0, 2, 4)):
				out.append(c)
				continue
			c = list(c)
			for i in (4, 0, 2):  # floors and ceilings whole, then the walls between them
				if a[i] - c[i] > 1e-3:
					out.append((*c[:i + 1], a[i], *c[i + 2:]))
					c[i] = a[i]
				if c[i + 1] - a[i + 1] > 1e-3:
					out.append((*c[:i], a[i + 1], *c[i + 1:]))
					c[i + 1] = a[i + 1]
		left = out
	return left


def draw(p):  # a Block, Wedge or CornerWedge in Blender too
	verts = [(-0.5, -0.5, -0.5), (0.5, -0.5, -0.5), (0.5, -0.5, 0.5), (-0.5, -0.5, 0.5)]
	if p["kind"] == "Block":
		verts += [(x, 0.5, z) for x, _, z in verts]
		faces = [(0, 1, 2, 3), (4, 5, 6, 7), *((i, (i + 1) % 4, (i + 1) % 4 + 4, i + 4) for i in range(4))]
	elif p["kind"] == "Wedge":  # its upright face to +Z
		verts, faces = [(x, y, z) for x in (-0.5, 0.5) for y, z in ((-0.5, -0.5), (-0.5, 0.5), (0.5, 0.5))], [(0, 1, 2), (3, 4, 5), *((i, (i + 1) % 3, (i + 1) % 3 + 3, i + 3) for i in range(3))]
	else:
		verts, faces = verts + [(0.5, 0.5, -0.5)], [(0, 1, 2, 3), *((i, (i + 1) % 4, 4) for i in range(4))]
	size = p["size"]
	add(p["name"], [[v * s for v, s in zip(c, size)] for c in verts], faces, p["mat"], AT.inverted() @ TO_ROBLOX.inverted() @ p["cf"])
colors = {}  # material -> rgb


@contextlib.contextmanager
def within(name, **more):  # what's made in here goes in a Model of its own
	g = {"name": name, "kids": [], **more}
	inside[-1]["kids"].append(g)
	inside.append(g)
	yield g
	inside.pop()


def roblox(name, frame, size, mat, kind="Block", solid=False, turn=UPRIGHT):  # size: in the part's own axes
	if isinstance(solid, str):  # solid to only one of them, by its name
		name, solid = solid, solid == "FortRoom"
	p = {"name": name, "cf": TO_ROBLOX @ AT @ (frame or Matrix()) @ turn, "size": V(size), "mat": mat, "kind": kind, "solid": solid}
	p["size"] *= p["cf"].to_scale().x  # a sponson's frame can be scaled
	p["cf"] = Matrix.LocRotScale(p["cf"].translation, p["cf"].to_quaternion(), None)
	inside[-1]["kids"].append(p)
	return p


def leaning(name, z0, low, z1, high, mat, frame, solid):
	# A box with leaning sides: a core as wide as its narrow end, a tilted slab on each leaning side and a corner wedge between
	# two. The game takes every solid part for a box (Surfaces.luau), so the slabs are what bugs climb and heroes hit; wedges would be stood off from.
	shown, frame = solid is True, frame or Matrix()  # a block: prism leaves the drawing of it to here
	(w0, d0), (w1, d1) = ((r[1] - r[0], r[3] - r[2]) for r in (low, high))
	def core(b):
		rooms = cut(b) if shown else [b]
		at = lambda c: (frame @ Matrix.Translation([(c[i] + c[i + 1]) / 2 for i in (0, 2, 4)]), (c[1] - c[0], c[5] - c[4], c[3] - c[2]))
		if rooms == [b]:
			p = roblox(name, *at(b), mat, solid=solid)
			if shown:
				draw(p)
			return
		roblox(name, *at(b), mat, solid="FortMass")["clear"] = 1
		rooms = cut(b, less=CUT)
		CUT.append(b)
		for c in rooms:
			draw(roblox(name, *at(c), mat, solid="FortRoom"))

	if shown and low == high:
		return core((low[0], low[1], low[2], low[3], z0, z1))
	if abs(w0 - w1) < 1e-6 and abs(d0 - d1) < 1e-6:  # the same at both ends: one box, tilted if it leans
		a, b = (V(((r[0] + r[1]) / 2, (r[2] + r[3]) / 2, z)) for r, z in ((low, z0), (high, z1)))
		up = (b - a).normalized()
		x = (V((1, 0, 0)) - up * up.x).normalized()
		roblox(name, frame @ Matrix.Translation((a + b) / 2) @ Matrix((x, up.cross(x), up)).transposed().to_4x4(), (w0, (b - a).length, d0), mat, solid=solid)
		return
	if w1 > w0:  # wider at the top: the same upside down
		over = lambda r: (r[0], r[1], -r[3], -r[2])
		return leaning(name, -z1, over(high), -z0, over(low), mat, frame @ Matrix.Rotation(math.pi, 4, "X"), solid)
	h, zm = z1 - z0, (z0 + z1) / 2
	x0, x1, y0, y1 = high
	out = {"front": high[2] - low[2], "right": low[1] - high[1], "back": low[3] - high[3], "left": high[0] - low[0]}
	assert min(out.values()) > -1e-6, (name, "leans in on some sides and out on others")
	tuck = {side: 0.25 if e > 1e-6 else 0 for side, e in out.items()}  # its sides lie under the slabs, or Surfaces.luau links the slabs' tops to them and not to the roof
	a0, a1, b0, b1 = x0 + tuck["left"], x1 - tuck["right"], y0 + tuck["front"], y1 - tuck["back"]
	core((a0, a1, b0, b1, z0, z1))
	for (side, e), turn in zip(out.items(), (FRONT, RIGHT, BACK, LEFT)):
		if e > 1e-6:
			at = {"front": ((x0 + x1) / 2, y0 - e / 2), "right": (x1 + e / 2, (y0 + y1) / 2), "back": ((x0 + x1) / 2, y1 + e / 2), "left": (x0 - e / 2, (y0 + y1) / 2)}[side]
			tilt = math.atan2(e, h)
			thick = e * math.cos(tilt) + 0.6  # reaches the core all the way down, so no gap is left inside
			slab, wide, tall = frame @ Matrix.Translation((*at, zm)) @ turn @ Matrix.Rotation(-tilt, 4, "X") @ Matrix.Translation((0, thick / 2, 0)), w1 if side in ("front", "back") else d1, math.hypot(e, h)
			if thick / math.cos(tilt) > (d1 if side in ("front", "back") else w1):  # it'd come out of the far side: half as thick, on a step up the lower half of the core
				thick = thick / 2 + 0.3
				slab = frame @ Matrix.Translation((*at, zm)) @ turn @ Matrix.Rotation(-tilt, 4, "X") @ Matrix.Translation((0, thick / 2, 0))
				p = roblox(name, frame @ Matrix.Translation((*at, (z0 + zm) / 2)) @ turn @ Matrix.Translation((0, e / 4 + 0.125, 0)), (wide, h / 2, e / 2 - 0.25), mat, solid=solid)
				if shown:
					draw(p)
			hole = DOORWAY.get((name, side))
			if hole:
				roblox(name, slab, (wide, tall, thick), mat, solid="FortMass")["clear"] = 1
				x, top = hole[0], hole[1] / math.cos(tilt) - tall / 2
				for u, v, w, l in ((-(x + wide / 2) / 2, 0, wide / 2 - x, tall), ((x + wide / 2) / 2, 0, wide / 2 - x, tall), (0, (top + tall / 2) / 2, 2 * x, tall / 2 - top)):
					draw(roblox(name, slab @ Matrix.Translation((u, 0, v)), (w, l, thick), mat, solid="FortRoom"))
				continue
			p = roblox(name, slab, (wide, tall, thick), mat, solid=solid)
			if shown:
				draw(p)
	for i, (sx, sy) in enumerate(((-1, -1), (1, -1), (1, 1), (-1, 1))):  # its tall corner is +X -Z of its own: here +x +y, turned to the core
		ex, ey = out["right" if sx > 0 else "left"], out["back" if sy > 0 else "front"]
		if min(ex, ey) > 1e-6:
			at = ((x1 if sx > 0 else x0) + sx * ex / 2, (y1 if sy > 0 else y0) + sy * ey / 2, zm)
			p = roblox(name, frame @ Matrix.Translation(at) @ Matrix.Rotation(i * math.pi / 2, 4, "Z"), (ex, h, ey) if i % 2 == 0 else (ey, h, ex), mat, "CornerWedge")
			if shown:
				draw(p)


def paint(name, rgb, metal=0.0, rough=0.8, glow=0.0):
	m = bpy.data.materials.new(name)
	m.use_nodes = True
	c = (*[(v / 255) ** 2.2 for v in rgb], 1)
	m.diffuse_color = c
	colors[m] = rgb, glow > 0
	n = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs
	n["Base Color"].default_value, n["Metallic"].default_value, n["Roughness"].default_value = c, metal, rough
	n["Emission Color"].default_value, n["Emission Strength"].default_value = c, glow
	return m


WALL, PALE, DARK = paint("Wall", (128, 126, 122)), paint("Pale wall", (152, 148, 140)), paint("Trim", (66, 69, 75), 0.3, 0.55)
STEEL, GUN, BRASS = paint("Steel", (98, 104, 112), 0.5, 0.45), paint("Gun", (42, 44, 49), 0.6, 0.4), paint("Brass", (184, 138, 62), 0.6, 0.4)
CLOTH, GLOW = paint("Banner", (40, 90, 220)), paint("Window", (255, 176, 74), glow=3)  # the cloth is Config.Flags.ally
CLOTH.use_backface_culling = False


def add(name, verts, faces, mat, frame=None, bevel=0.0):
	me = bpy.data.meshes.new(name)
	me.from_pydata([V(v) for v in verts], [], faces)
	bm = bmesh.new()
	bm.from_mesh(me)
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
	bm.to_mesh(me)
	bm.free()
	me.materials.append(mat)
	ob = bpy.data.objects.new(name, me)
	scene.collection.objects.link(ob)
	ob.matrix_world = AT @ (frame or Matrix())
	if bevel:
		m = ob.modifiers.new("Bevel", "BEVEL")
		m.width, m.segments, m.limit_method = bevel, 1, "ANGLE"
	return ob


def prism(name, z0, low, z1, high, mat, frame=None, bevel=0.15, solid=False):  # low, high: (x0, x1, y0, y1) at heights z0 and z1
	verts = [(r[i], r[j], z) for z, r in ((z0, low), (z1, high)) for i, j in ((0, 2), (1, 2), (1, 3), (0, 3))]
	if solid is not True:
		add(name, verts, [(0, 1, 2, 3), (4, 5, 6, 7), *((i, (i + 1) % 4, (i + 1) % 4 + 4, i + 4) for i in range(4))], mat, frame, bevel)
	leaning(name, z0, low, z1, high, mat, frame, solid)


def box(name, at, size, mat, frame=None, bevel=0.1, solid=False):
	(x, y, z), (w, d, h) = at, size
	r = (x - w / 2, x + w / 2, y - d / 2, y + d / 2)
	prism(name, z - h / 2, r, z + h / 2, r, mat, frame, bevel, solid)


def turned(name, rings, mat, frame, around=20, solid=False):  # a round shape about its Z. rings: (radius, height), from the bottom up
	verts = [(r * math.cos(j * math.tau / around), r * math.sin(j * math.tau / around), z) for r, z in rings for j in range(around)]
	faces = [tuple(range(around)), tuple(range(len(verts) - around, len(verts)))]
	faces += [(i + j, i + (j + 1) % around, i + around + (j + 1) % around, i + around + j) for i in range(0, len(verts) - around, around) for j in range(around)]
	add(name, verts, faces, mat, frame)
	if name.endswith("dome"):  # a ball sunk in its drum
		return roblox(name, frame @ Matrix.Translation((0, 0, rings[0][1])), (2 * (rings[-1][1] - rings[0][1]),) * 3, mat, "Ball")
	for (a, y), (b, z) in zip(rings, rings[1:]):
		if z > y:
			roblox(name, frame @ Matrix.Translation((0, 0, (y + z) / 2)), (z - y, a + b, a + b), mat, "Cylinder", solid, ROUND)


def barrel(name, a, length, r, frame):  # a gun pointing to -Y from a
	f = frame @ Matrix.Translation(a) @ Matrix.Rotation(math.pi / 2, 4, "X")
	turned(name, [(r, 0), (r, length)], GUN, f, 10)
	turned(name + " muzzle", [(r * 1.45, length - r * 3), (r * 1.45, length)], GUN, f, 10)


# --- the pieces
def block(name, z0, low, z1, high, mat=WALL, lip=1.2):  # one rectangle or trapezoid of the stack, with a rim round its roof
	prism(name, z0, low, z1, high, mat, solid=True)
	if lip:
		rims = cut((high[0] - 0.7, high[1] + 0.7, high[2] - 0.7, high[3] + 0.7, z1 + 0.05 - lip, z1 + 0.05), 0.4)  # sunk in the rooms' walls and floors
		for c in rims:
			prism(name + " rim", c[4], c[:4], c[5], c[:4], DARK, bevel=0.1 if len(rims) == 1 else 0)
	return z0, low, z1, high


def face(b, side, u, z):  # a frame on a block's wall, looking out of it: u, 0..1, from its left to its right as you face it
	z0, low, z1, high = b
	t = (z - z0) / (z1 - z0)
	x0, x1, y0, y1 = (a + (c - a) * t for a, c in zip(low, high))
	x, y = {"front": (x0 + (x1 - x0) * u, y0), "right": (x1, y0 + (y1 - y0) * u), "back": (x1 + (x0 - x1) * u, y1), "left": (x0, y1 + (y0 - y1) * u)}[side]
	return Matrix.Translation((x, y, z)) @ {"front": FRONT, "right": RIGHT, "back": BACK, "left": LEFT}[side]


def slits(b, side, z, us, size=(2.4, 0.9)):
	for u in us:
		f = face(b, side, u, z)
		box("Slit frame", (0, 0, 0), (size[0] + 0.9, 0.9, size[1] + 0.9), DARK, f)
		box("Slit", (0, -0.2, 0), (size[0], 0.7, size[1]), GLOW, f, 0)


def ribs(b, side, us, width=1.8, deep=1.0):  # upright ribs, leaning with the wall
	z0, _, z1, _ = b
	for u in us:
		(x, y), (p, q) = (face(b, side, u, z).translation.xy for z in (z0, z1 - 1))
		w, d = (width / 2, deep) if side in ("front", "back") else (deep, width / 2)
		prism("Rib", z0, (x - w, x + w, y - d, y + d), z1 - 1, (p - w, p + w, q - d, q + d), PALE)


def turret(x, y, z, r, turn=FRONT, drum=1.0, guns=2, name="Turret"):  # a round turret with a domed roof; drum: its height, in radii
	with within(name):  # a Head apart from its mount, as in Structures.luau, to be turned
		f = Matrix.Translation((x, y, z)) @ turn
		h = r * drum
		turned(name + " drum", [(r * 1.12, -0.3), (r * 1.12, 0.6), (r, 0.6), (r, h)], STEEL, f)
		turned(name + " ring", [(r * 1.14, h - 0.5), (r * 1.14, h)], DARK, f)
		with within("Head"):  # Structures.luau finds every Head with an Aim and fires from its muzzles
			roblox("Aim", f @ Matrix.Translation((0, 0, h + r * 0.3)), (0.5, 0.5, 0.5), GUN, turn=UPRIGHT @ Matrix.Rotation(math.pi, 4, "Y"))["clear"] = 1  # it turns about this, whose front is the guns'
			turned(name + " dome", [(r * 1.04 * math.cos(a), h + r * math.sin(a)) for a in (i * math.pi / 12 for i in range(6))] + [(0.02, h + r)], STEEL, f)
			at = h + r * 0.3
			box(name + " mantlet", (0, -r * 0.9, at), (r * 1.15, r * 0.6, r * 0.5), DARK, f)
			for side in {1: (0,), 2: (-0.3, 0.3)}[guns]:
				barrel(name + " gun", (side * r, -r * 0.9, at), r * 1.5, r * 0.13, f)


def sponson(b, side, u, z, size=1.0):  # a gun box jutting out of a wall
	f = face(b, side, u, z) @ Matrix.Scale(size, 4)
	prism("Sponson foot", -5, (-1.6, 1.6, -0.3, 2), -2, (-3, 3, -6, 2), DARK, f)
	box("Sponson", (0, -2.2, 0), (6, 8.4, 4), STEEL, f, 0.3)
	box("Sponson roof", (0, -2.4, 2.2), (6.8, 9.2, 0.7), DARK, f)
	box("Sponson port", (0, -6.4, 0), (3.6, 0.5, 1.6), GUN, f)
	with within("Sponson"), within("Head"):  # turned about its port, as a turret's
		roblox("Aim", f @ Matrix.Translation((0, -6.4, 0)), (0.5, 0.5, 0.5), GUN, turn=UPRIGHT @ Matrix.Rotation(math.pi, 4, "Y"))["clear"] = 1
		for x in (-0.8, 0.8):
			barrel("Sponson gun", (x, -6.4, 0), 4.6, 0.36, f)


def battery(x0, x1, y0, y1, z):  # three machine gun turrets on a rectangle
	b = block("Battery", 0, (x0, x1, y0, y1), z, (x0, x1, y0, y1), PALE)
	slits(b, "front", z * 0.5, (0.2, 0.5, 0.8), (2.2, 0.8))
	for i in range(3):
		turret(x0 + (x1 - x0) * (i + 0.5) / 3, (y0 + y1) / 2, z + 0.3, 2.3, drum=0.7, name="Machine gun")


def banner(x, y, top, wide, tall):  # hung from a rod, blown out from the wall, its wave running down it: two shape keys a quarter wave apart make it loop
	NX, NZ = 14, 26
	f = Matrix.Translation((x, y, top))
	ROWS = 10
	with within("Wind Banner", tags="WindBanner"):  # Wind.client.luau waves its Banner and Band parts, row by row
		for i in range(ROWS):
			long = tall / ROWS
			row = f @ Matrix.Translation((0, 0, -(i + 0.5) * long))
			edge = i in (0, ROWS - 1)
			roblox("Band" if edge else "Banner", row, (wide, long + 0.2, 0.2), BRASS if edge else CLOTH)
			for s in () if edge else (-1, 1):
				roblox("Band", row @ Matrix.Translation((s * (wide / 2 - 0.5), 0, 0)), (1, long + 0.2, 0.3), BRASS)
	turned("Banner rod", [(0.35, -wide / 2 - 1.2), (0.35, wide / 2 + 1.2)], BRASS, f @ Matrix.Rotation(math.pi / 2, 4, "Y"), 10)
	for s in (-1, 1):
		box("Banner bracket", (s * (wide / 2 + 0.6), 1.8, 0), (0.7, 4, 0.7), DARK, f)

	def cloth(phase, bias):
		out = []
		for j in range(NZ + 1):
			for i in range(NX + 1):
				u, d = i / NX, j / NZ
				a = d * 7.5 + u * 2.2 + phase
				swell = d ** 0.8 * 1.5
				out.append(V(((u - 0.5) * wide + swell * 0.35 * math.cos(a), -(math.sin(a) * swell + bias * d * 2.6), -d * tall * 0.97)))
		return out
	rest = [V(((i / NX - 0.5) * wide, -j / NZ * 2.6, -j / NZ * tall * 0.97)) for j in range(NZ + 1) for i in range(NX + 1)]
	quads = [(k, k + 1, k + NX + 2, k + NX + 1) for j in range(NZ) for i in range(NX) for k in (j * (NX + 1) + i,)]
	ob = add("Banner", rest, quads, CLOTH, f)
	ob.data.materials.append(BRASS)
	for k, p in enumerate(ob.data.polygons):
		p.use_smooth = True
		p.material_index = int(k % NX in (0, NX - 1) or k // NX in (0, NZ - 1, NZ - 2))
	ob.shape_key_add(name="Basis")
	for name, phase in (("Wave", 0), ("Wave quarter", math.pi / 2)):
		key = ob.shape_key_add(name=name)
		key.slider_min = -1
		for p, co in zip(key.data, cloth(phase, 1)):
			p.co = co
		for t in range(1, 3 * LOOP + 2):  # as long as the door's film
			w = (t - 1) / LOOP * math.tau - x * 0.15  # not all in step
			key.value = math.cos(w) if phase == 0 else -math.sin(w)  # sin(a - w), so the wave runs down
			key.keyframe_insert("value", frame=t)


def swing(t):  # the door at t, 0 shut to 1 open, as VaultDoor.client.luau: how far its wheel has turned, its pins are in, it stands open
	ease = lambda v: (lambda c: c * c * (3 - 2 * c))(min(max(v, 0), 1))
	return ease(t / 0.35) * math.tau, ease((t - 0.1) / 0.25) * PIN_IN, ease((t - 0.35) / 0.65) * math.radians(OPEN)


OPEN, PIN_IN = 105, 1.3  # degrees; studs
DOOR_KEYS = [(1, 0), (13, 0), (85, 1), (109, 1), (145, 0)]  # the film's: frame, t


def lamp(at, size, reach):  # a glowing strip; reach: how far its light goes, in studs
	box("Lamp", at, size, GLOW, bevel=0)
	inside[-1]["kids"][-1]["light"] = reach
	light = bpy.data.objects.new("Lamp light", bpy.data.lights.new("Lamp light", "POINT"))
	light.data.energy, light.data.color, light.data.shadow_soft_size = reach * reach * 9, (1, 0.8, 0.55), 1
	light.location = AT @ (V(at) - V((0, 0, 0.8)))
	scene.collection.objects.link(light)


def ramp(name, a, b, wide, mat, thick=0.8):  # a floor from a up to b; no mat: unseen
	a, b = V(a), V(b)
	way = (b - a).normalized()
	side = way.cross(V((0, 0, 1))).normalized()
	f = Matrix.Translation((a + b) / 2) @ Matrix((side, way, side.cross(way))).transposed().to_4x4()
	if not mat:
		roblox(name, f @ Matrix.Translation((0, 0, -thick / 2)), (wide, thick, (b - a).length), DARK, solid="FortRoom")["clear"] = 1
		return
	box(name, (0, 0, -thick / 2), (wide, (b - a).length, thick), mat, f, 0, "FortRoom")
	for s in (-1, 1):
		box("Ramp rail", (s * (wide / 2 - 0.15), 0, 1.1), (0.3, (b - a).length, 2.2), DARK, f, 0, "FortRoom")
	for i in range(int((b - a).length // 2.5)):
		box("Ramp cleat", (0, i * 2.5 + 1.2 - (b - a).length / 2, 0.05), (wide - 0.6, 0.35, 0.1), GUN, f, 0)


def rail(x0, y0, x1, y1, z):  # along the edge of a stairwell
	along = 1 if y0 == y1 else -1  # at a corner the one along X goes through, the other stops at it
	at, size = V(((x0 + x1) / 2, (y0 + y1) / 2, z)), V((abs(x1 - x0) + 0.3, abs(y1 - y0) + 0.3 * along, 0))
	box("Rail", at + V((0, 0, 1.2)), size + V((0, 0, 2.4)), DARK, bevel=0, solid="FortRoom")
	box("Rail top", at + V((0, 0, 2.5)), size + V((0.2, 0.2 * along, 0.2)), BRASS, bevel=0)


def interior():
	for x in (-19, 19):  # the great hall and its gallery
		for y in (-13, 13):
			box("Column", (x, y, 20.1), (2.6, 2.6, 35), PALE, solid="FortRoom")
			for z in (3.4, 18.2, 21, 36.8):
				box("Column band", (x, y, z), (3.4, 3.4, 1.6), DARK)
	box("Carpet", (0, 0, FLOOR + 0.05), (6, 38.4, 0.1), CLOTH, bevel=0)
	for s in (-1, 1):
		box("Carpet edge", (s * 3.3, 0, FLOOR + 0.05), (0.6, 38.4, 0.12), BRASS, bevel=0)
	rail(-15, -9, 15, -9, 20.2), rail(-15, 9, 15, 9, 20.2), rail(-15, -9, -15, 9, 20.2), rail(15, -9, 15, 9, 20.2)
	ramp("Ramp", (31, -15, FLOOR), (31, 14, 20.2), 6.6, STEEL)
	rail(27.5, -15, 27.5, 14, 20.2), rail(27.5, -15, 34.5, -15, 20.2)
	ramp("Ramp", (-29.5, 15, 20.2), (-29.5, -13, 39), 6.6, STEEL)
	rail(-26, -13, -26, 16, 39), rail(-33, 16, -26, 16, 39)
	box("War table", (4, -7, 40.6), (14, 7, 3.2), DARK, solid="FortRoom")  # the war room
	box("War map", (4, -7, 42.3), (12.6, 5.6, 0.2), CLOTH, bevel=0)
	box("War map edge", (4, -7, 42.25), (13.4, 6.4, 0.15), BRASS, bevel=0)
	ramp("Ramp", (16, 8.9, 39), (-18, 8.9, 61), 6, STEEL)
	rail(-18, 5.8, 16, 5.8, 61), rail(16, 5.8, 16, 12, 61)
	ramp("Ramp", (-8, -9, 61), (8, -9, 73.75), 5.4, STEEL)  # the upper hall: two flights, to the keep
	box("Landing", (11.2, -6.1, 73.35), (6.4, 11.4, 0.8), STEEL, bevel=0, solid="FortRoom")
	rail(14.3, -11.7, 14.3, -0.5, 73.75), rail(8, -0.5, 14.3, -0.5, 73.75), rail(8, -11.7, 14.3, -11.7, 73.75)
	box("Landing post", (11.2, -6.1, 67), (1.6, 1.6, 12), DARK, solid="FortRoom")
	ramp("Ramp", (8, -3.2, 73.75), (-8, -3.2, 86.5), 5.4, STEEL)
	rail(-8, -0.3, 3, -0.3, 86.5)
	ramp("Ramp", (-9, 3.15, 86.5), (-1.5, 3.15, 95), 5.4, STEEL)  # the keep: two flights, to its roof
	box("Landing", (0.75, 0, 94.6), (4.5, 12, 0.8), STEEL, bevel=0, solid="FortRoom")
	ramp("Ramp", (-1.5, -3.2, 95), (-13, -3.2, 108), 5.4, STEEL)
	rail(-13, -0.3, -1.5, -0.3, 108), rail(-13, -6, -1.5, -6, 108), rail(-1.5, -6, -1.5, -0.3, 108)
	for x in (-22, 22):
		for y in (-15.5, 15.5):
			lamp((x, y, 18.8), (4, 1, 0.4), 34)
	for at, reach in (((-22, 0, 37.4), 45), ((22, 0, 37.4), 45), ((-12, -8, 59.4), 45), ((20, -4, 59.4), 45), ((-14, 5, 84.9), 45), ((12, 5, 84.9), 45), ((-5, 2, 106.3), 40)):
		lamp(at, (4, 1, 0.4), reach)


def vault(y):  # a round cogged door on a hinge, in a square steel frame, over a round tunnel
	f = Matrix.Translation((0, y, 7.6))
	flat = f @ Matrix.Rotation(math.pi / 2, 4, "X")  # its Z looks out of the wall
	roblox("Gate", Matrix.Translation((0, y + 9, 10)), (24, 20, 18), PALE, solid="FortMass")["clear"] = 1
	for s in (-1, 1):
		box("Gate side", (s * 10.15, y + 9, 10), (3.7, 18, 20), PALE, bevel=0, solid="FortRoom")
	box("Gate top", (0, y + 9, 17.75), (16.6, 18, 4.5), PALE, bevel=0, solid="FortRoom")
	box("Gate rim", (0, y + 9, 18.85), (25.4, 19.4, 2.4), DARK)
	for s in (-1, 1):
		box("Door frame", (s * 8.9, 0, 0), (1.2, 1.6, 16.4), DARK, f)
		box("Door frame", (0, 0, s * 7.75), (19, 1.6, 0.9), DARK, f)
		for z in (0.5, -26):  # a plate at each end of the tunnel, and its corners round it
			box("Door plate", (s * 7.75, 0, z), (1.1, 14.6, 1.6), STEEL, flat, 0)
			for t in (-1, 1):
				for x0, x1, y0, y1 in ((4.1, 7.2, 4.1, 7.3), (1.9, 4.1, 6.2, 7.3), (6.2, 7.2, 1.9, 4.1)):
					box("Door plate", (s * (x0 + x1) / 2, t * (y0 + y1) / 2, z), (x1 - x0, y1 - y0, 1.6), STEEL, flat, 0)
	for i in range(12):
		box("Tunnel", (0, 6.425, -12.75), (3.92, 1.65, 27.9 - i % 2 * 0.2), STEEL, flat @ Matrix.Rotation(i * math.tau / 12, 4, "Z"), 0, "FortRoom")
	box("Walkway", (0, y + 12.9, FLOOR - 0.15), (5, 26.2, 0.3), DARK, bevel=0, solid="FortRoom")
	for i in range(3):
		lamp((0, y + 4 + i * 8, 13), (3, 0.7, 0.3), 14)
	ramp("Step", (0, y - 9, 0), (0, y - 0.5, FLOOR), 8, None)  # unseen: feet glide up from the sill, under the door's swing
	turned("Hinge", [(0.65, -4.2), (0.65, 4.2)], GUN, f @ Matrix.Translation((-8.6, -1.9, 0)), 12)
	before = set(scene.objects)
	with within("Vault Door", tags="VaultDoor"):  # VaultDoor.client.luau swings it about its Pivot
		roblox("Pivot", f @ Matrix.Translation((-8.6, -1.9, 0)), (0.5, 0.5, 0.5), GUN)["clear"] = 1
		turned("Door", [(5.3, -1), (5.3, 1), (6.1, 1.35), (6.1, 2.3), (5.5, 2.7)], DARK, flat, 32)
		turned("Door face", [(4.7, 2.6), (4.7, 3.0), (4.3, 3.2)], STEEL, flat, 32)
		for i in range(12):
			box("Cog", (0, 6.2, 1.85), (1.5, 1.3, 1), DARK, flat @ Matrix.Rotation(i * math.tau / 12, 4, "Z"))
		for i in range(8):
			turned("Door bolt", [(0.3, 2.9), (0.3, 3.3)], BRASS, flat @ Matrix.Rotation(i * math.tau / 8, 4, "Z") @ Matrix.Translation((4.0, 0, 0)), 8)
		for t in (-2.6, 2.6):
			box("Hinge arm", (-6.5, t, 2.5), (4.4, 1, 0.8), GUN, flat)
		shut = set(scene.objects)
		with within("Pins"):
			for i in range(8):
				turned("Pin", [(0.36, 4.8), (0.36, 7.6)], BRASS, flat @ Matrix.Rotation((i + 0.5) * math.tau / 8, 4, "Z") @ Matrix.Translation((0, 0, 2.75)) @ Matrix.Rotation(math.pi / 2, 4, "Y"), 10)
		pins = set(scene.objects) - shut
		with within("Wheel"):
			bpy.ops.mesh.primitive_torus_add(major_radius=2.5, minor_radius=0.28, major_segments=24, minor_segments=8)
			wheel = bpy.context.object
			wheel.name, wheel.matrix_world = "Door wheel", AT @ flat @ Matrix.Translation((0, 0, 4.1))
			wheel.data.materials.append(BRASS)
			for i in range(12):
				roblox("Door wheel", flat @ Matrix.Translation((0, 0, 4.1)) @ Matrix.Rotation(i * math.tau / 12, 4, "Z") @ Matrix.Translation((2.5, 0, 0)), (0.56, 1.45, 0.56), BRASS, turn=Matrix())
			for i in range(3):
				box("Door spoke", (0, 0, 4.1), (5, 0.4, 0.4), BRASS, flat @ Matrix.Rotation(i * math.pi / 3, 4, "Z"))
			turned("Hub", [(0.9, 3), (0.9, 4.5)], BRASS, flat, 12)
		wheels = set(scene.objects) - shut - pins
	bpy.context.view_layer.update()
	moving = {o: o.matrix_world.copy() for o in set(scene.objects) - before}
	pivot, hub = AT @ f @ Matrix.Translation((-8.6, -1.9, 0)), AT @ flat
	for (k0, t0), (k1, t1) in zip(DOOR_KEYS, DOOR_KEYS[1:]):
		for k in range(k0, k1 + 1):
			turn, back, open_ = swing(t0 + (t1 - t0) * (k - k0) / (k1 - k0))
			door = pivot @ Matrix.Rotation(-open_, 4, "Z") @ pivot.inverted()
			spun = hub @ Matrix.Rotation(turn, 4, "Z") @ hub.inverted()
			for o, rest in moving.items():
				at = door @ (spun @ rest if o in wheels else rest @ Matrix.Translation((0, 0, -back)) if o in pins else rest)
				o.rotation_mode = "QUATERNION"
				o.location, o.rotation_quaternion = at.translation, at.to_quaternion()
				o.keyframe_insert("location", frame=k), o.keyframe_insert("rotation_quaternion", frame=k)
	for s in (-1, 1):
		box("Gate lamp", (s * 10.7, -0.3, 13), (0.9, 0.9, 2), GLOW, f @ Matrix.Translation((0, 0, -7.6)), 0)
	prism("Door sill", 0, (-10, 10, y - 7, y), 0.6, (-9.4, 9.4, y - 6, y), DARK)


def facade():  # all that the front and the back share: the vault, two banners, two batteries and the round casemate
	vault(-46)
	with within("Breakable Bastion"):  # Structures.luau: these can be knocked down, what the upper floors stand on can't
		left = block("Left bastion", 0, (-55, -15, -46, -23), 31, (-45, -18, -41, -23))
		ribs(left, "front", (0.04, 0.96))
		banner(-34, -46.6, 30, 15.5, 19)
	butt = block("Casemate stand", 0, (-34, -12.5, -43, -22), 43, (-32, -15, -37, -22), PALE)
	turret(-23.5, -29.5, 43, 7.4, drum=0.45, guns=1, name="Casemate")
	with within("Breakable Battery"):
		battery(-39, -17, -60, -50, 9)
	with within("Breakable Battery"):
		battery(20, 42, -58, -48, 9)
	with within("Breakable Bastion"):
		block("Right bastion", 0, (16, 46, -44, -22), 19, (18, 44.5, -42, -22))
		turret(39, -33, 19, 3.2, name="Bastion turret")
	banner(25, -32, 37.8, 15.5, 18)


# --- the .rbxmx
MATTE = {CLOTH: 1312, GLOW: 288}  # Roblox materials: Fabric, Neon; the rest is Concrete. SmoothPlastic and Metal shine, CorrodedMetal is too rusty


def xml(it):
	name = f'<Properties><string name="Name">{it["name"]}</string>'
	if "kids" in it:
		tags = f'<BinaryString name="Tags">{base64.b64encode(it["tags"].encode()).decode()}</BinaryString>' if "tags" in it else ""
		return f'<Item class="Model">{name}{tags}</Properties>' + "".join(map(xml, it["kids"])) + "</Item>\n"
	cf, solid, (c, _) = it["cf"], str(it["solid"]).lower(), colors[it["mat"]]
	frame = "".join(f"<{t}>{cf[i][3]:.5f}</{t}>" for i, t in enumerate("XYZ")) + "".join(f"<R{i}{j}>{cf[i][j]:.7f}</R{i}{j}>" for i in range(3) for j in range(3))
	size = "".join(f"<{t}>{v:.5f}</{t}>" for t, v in zip("XYZ", it["size"]))
	corner = it["kind"] in ("Wedge", "CornerWedge")
	shape = "" if corner else f'<token name="shape">{("Ball", "Block", "Cylinder").index(it["kind"])}</token>'
	light = f'<Item class="PointLight"><Properties><string name="Name">Light</string><float name="Range">{it["light"]}</float><float name="Brightness">1.5</float><Color3 name="Color"><R>1</R><G>0.8</G><B>0.55</B></Color3></Properties></Item>' if "light" in it else ""
	return (f'<Item class="{it["kind"] + "Part" if corner else "Part"}">{name}<bool name="Anchored">true</bool>'
		f'<bool name="CanCollide">{solid}</bool><bool name="CanQuery">{solid}</bool><bool name="CanTouch">false</bool><CoordinateFrame name="CFrame">{frame}</CoordinateFrame>'
		f'<Color3uint8 name="Color3uint8">{0xFF000000 | c[0] << 16 | c[1] << 8 | c[2]}</Color3uint8><token name="Material">{MATTE.get(it["mat"], 816)}</token>'
		f'<token name="TopSurface">0</token><token name="BottomSurface">0</token>{shape}<Vector3 name="size">{size}</Vector3><float name="Transparency">{it.get("clear", 0)}</float></Properties>{light}</Item>\n')


def write(it, path):
	os.makedirs(os.path.dirname(path), exist_ok=True)
	with open(path, "w", encoding="utf8") as f:
		f.write('<roblox version="4">\n' + xml(it) + "</roblox>\n")


# --- the pictures
def studio(bees):  # Bees for scale at (x, y, turn), the ground, the light and the camera
	global sun, cam
	with bpy.data.libraries.load(os.path.join(ROOT, "assets", "models", "bee", "Bee.blend")) as (src, dst):
		dst.objects = src.objects
	bee = [o for o in dst.objects if o and o.type == "MESH"]
	for o in bee:
		scene.collection.objects.link(o)
	bpy.context.view_layer.update()  # they have no matrix_world till then
	for x, y, turn in bees:
		for o in bee:
			c = o.copy()
			c.name = "Scale bee"
			scene.collection.objects.link(c)
			c.matrix_world = Matrix.Translation((x, y, 0)) @ Matrix.Rotation(turn, 4, "Z") @ o.matrix_world
	for o in bee:
		scene.collection.objects.unlink(o)
	for m in {s.material for o in bee for s in o.material_slots if s.material}:
		n = next((n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None) if m.node_tree else None
		if n and not n.inputs["Base Color"].is_linked:
			n.inputs["Base Color"].default_value = m.diffuse_color
	g = 1500
	add("Ground", [(-g, -g, 0), (g, -g, 0), (g, g, 0), (-g, g, 0)], [(0, 1, 2, 3)], paint("Ground", (150, 140, 112), rough=1))
	sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
	sun.data.energy, sun.data.angle, sun.data.color = 3.6, 0.03, (1, 0.93, 0.82)
	scene.collection.objects.link(sun)
	scene.world = bpy.data.worlds.new("World")
	scene.world.use_nodes = True
	sky = next(n for n in scene.world.node_tree.nodes if n.type == "BACKGROUND")
	sky.inputs[0].default_value, sky.inputs[1].default_value = (0.5, 0.6, 0.72, 1), 0.75
	scene.render.engine = "BLENDER_EEVEE"
	scene.eevee.use_raytracing = True  # soft shade in the corners
	scene.view_settings.view_transform = "AgX"
	scene.render.fps, scene.frame_start, scene.frame_end = 24, 1, LOOP
	cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
	cam.data.clip_end, cam.data.lens = 3000, 60
	scene.collection.objects.link(cam)
	scene.camera = cam
	scene.render.resolution_x, scene.render.resolution_y = 1280, 1120


def look(at, to=(0, 0, 48), light=(-0.6, -1, 1.1)):
	cam.location = at
	cam.rotation_euler = (V(to) - V(at)).to_track_quat("-Z", "Y").to_euler()
	sun.rotation_euler = (-V(light)).to_track_quat("-Z", "Y").to_euler()


# --- the perimeter walls: a corner, a segment, a segment with a blast door, and the tower that can stand in the corner's place
WH, FLAT, RUN = 20, 54, 30  # studs: how high they stand, the flat top's depth (a block ten lines deep and its parapet), the ramp's run
LEAN = 4  # studs the outer face leans out at its foot
SEG, GATE, DOOR, TALL = 108, 64, 28, 14  # a segment's length, a gate segment's; its doorway's width and height


def parapet(x0, x1):  # along the outer edge: solid to heroes only, so bugs climb over
	box("Wall trim", ((x0 + x1) / 2, 0.9, WH - 0.55), (x1 - x0, 3.2, 1.3), DARK, bevel=0)
	n = round((x1 - x0) / 9)
	for i in range(n):
		box("Merlon", (x0 + (x1 - x0) * (i + 0.5) / n, 1.3, WH + 1.7), (5.4, 2.2, 3.4), PALE, solid="FortRoom")


def outside(b, rib, slit):  # what dresses a wall's outer face
	z0, low, _, _ = b
	box("Wall foot", ((low[0] + low[1]) / 2, low[2] + 0.6, 1), (low[1] - low[0], 2.4, 2), DARK, bevel=0)
	ribs(b, "front", rib), slits(b, "front", 13, slit, (3, 1))


def slope(x0, x1):  # the ramp up to the flat, from inside
	a, b = V(((x0 + x1) / 2, FLAT + RUN, 0)), V(((x0 + x1) / 2, FLAT, WH))
	way, side = (b - a).normalized(), V((-1, 0, 0))
	f = Matrix.Translation((a + b) / 2) @ Matrix((side, way, side.cross(way))).transposed().to_4x4()
	long, thick = (b - a).length, WH * RUN / math.hypot(WH, RUN)  # as thick as fills it down to the wall's foot: its ends show no gap
	roblox("Wall ramp", f @ Matrix.Translation((0, 0, -thick / 2)), (x1 - x0, thick, long), WALL, solid=True, turn=UPRIGHT)
	draw(inside[-1]["kids"][-1])
	for i in range(int(long // 4)):
		box("Ramp cleat", (0, i * 4 + 2.4 - long / 2, 0.05), (x1 - x0 - 1, 0.5, 0.1), GUN, f, 0)


def segment():
	b = block("Wall", 0, (-SEG / 2, SEG / 2, -LEAN, FLAT), WH, (-SEG / 2, SEG / 2, 0, FLAT), lip=0)
	outside(b, (0.02, 0.26, 0.5, 0.74, 0.98), (0.14, 0.38, 0.62, 0.86))
	parapet(-SEG / 2, SEG / 2), slope(-SEG / 2, SEG / 2)


def corner():  # its outer corner at the origin, one wall running to +X, the other to +Y
	global AT
	end, keep = FLAT + RUN, AT
	block("Wall", 0, (-LEAN, FLAT, -LEAN, FLAT), WH, (0, FLAT, 0, FLAT), lip=0)
	block("Wall", 0, (FLAT, end, -LEAN, FLAT), WH, (FLAT, end, 0, FLAT), lip=0)
	block("Wall", 0, (-LEAN, FLAT, FLAT, end), WH, (0, FLAT, FLAT, end), lip=0)
	for turned_ in (False, True):
		if turned_:  # the other wall is the first seen in a mirror; its pieces are all symmetrical, so a turn does
			AT = keep @ Matrix.Rotation(-math.pi / 2, 4, "Z")
		x0, x1 = (-end, 0) if turned_ else (0, end)
		s = -1 if turned_ else 1
		b = (0, (x0, x1, -LEAN, FLAT), WH, (x0, x1, 0, FLAT))
		outside(b, tuple(u if s > 0 else 1 - u for u in (0.04, 0.35, 0.66, 0.97)), tuple(u if s > 0 else 1 - u for u in (0.2, 0.5, 0.81)))
		parapet(x0, x1), slope(*sorted((s * FLAT, s * end)))
	AT = keep


def gate():  # no ramp: troops come along the wall from the segments beside it
	half = GATE / 2
	for x0, x1 in ((-half, -DOOR / 2), (DOOR / 2, half)):
		b = block("Wall", 0, (x0, x1, -LEAN, FLAT), WH, (x0, x1, 0, FLAT), lip=0)
		slits(b, "front", 13, (0.5,), (3, 1))
		m = (x0 + x1) / 2
		prism("Gate buttress", 0, (m - 6.5, m + 6.5, -8, 2), WH + 5, (m - 4.5, m + 4.5, -2.5, 2), PALE)
		box("Gate buttress rim", (m, -0.3, WH + 5), (10.2, 5.6, 1), DARK)
		box("Gate lamp", (m, -6.2, 11), (1.2, 1.2, 3), GLOW, bevel=0)
	at = LEAN * (1 - TALL / WH)
	block("Lintel", TALL, (-DOOR / 2, DOOR / 2, -at, FLAT), WH, (-DOOR / 2, DOOR / 2, 0, FLAT), lip=0)  # Nav.luau: bugs walk under it
	parapet(-half, half)
	for y in (-LEAN - 0.2, FLAT):  # a steel frame round each end of the passage
		for s in (-1, 1):
			box("Door frame", (s * (DOOR / 2 + 0.9), y, TALL / 2 + 0.6), (2.2, 1.8, TALL + 1.2), DARK)
		box("Door frame", (0, y, TALL + 1), (DOOR + 4, 1.8, 2.2), DARK)
	box("Hood", (0, -3, TALL + 2.6), (DOOR + 4, 6.4, 1.2), STEEL)
	box("Door track", (0, 3.6, 0.1), (DOOR, 4.6, 0.3), GUN, bevel=0)
	for y in (12, 27, 42):
		lamp((0, y, TALL - 0.2), (6, 1, 0.4), 26)
	with within("Blast Door", tags="BlastDoor"):  # BlastDoor.client.luau slides its two leaves into the walls beside it
		for s, name in ((-1, "Left"), (1, "Right")):
			with within(name):
				m, w = s * DOOR / 4, DOOR / 2
				box("Leaf", (m, 3.6, TALL / 2), (w, 2.6, TALL), STEEL, bevel=0)
				for z in (1.2, TALL / 2, TALL - 1.2):
					box("Leaf rib", (m, 3.6, z), (w - 0.6, 3.6, 1.5), DARK)
				for x in (0.9, w - 0.9):
					box("Leaf rib", (s * x, 3.6, TALL / 2), (1.3, 3.4, TALL - 0.4), DARK)
				for z in (TALL * 0.3, TALL * 0.7):  # brass chevrons, pointing the way it slides
					for t in (-1, 1):
						box("Chevron", (m, 3.6, z + t * 1.0), (5, 2.9, 0.7), BRASS, Matrix.Translation((m, 0, z)) @ Matrix.Rotation(s * t * 0.4, 4, "Y") @ Matrix.Translation((-m, 0, -z)), 0)


def corner_tower():  # in a corner's place: the segments beside it end against its foot, and their ramps meet behind it
	foot = block("Tower foot", 0, (-LEAN, FLAT, -LEAN, FLAT), WH + 10, (0, FLAT, 0, FLAT))
	ribs(foot, "front", (0.06, 0.35, 0.65, 0.94)), ribs(foot, "left", (0.06, 0.35, 0.65, 0.94))
	slits(foot, "front", 15, (0.2, 0.5, 0.8), (3, 1)), slits(foot, "left", 15, (0.2, 0.5, 0.8), (3, 1))
	spire = block("Corner tower", WH + 10, (3, FLAT - 3, 3, FLAT - 3), 78, (12, FLAT - 16, 12, FLAT - 16), PALE)
	for side in ("front", "right", "back", "left"):
		slits(spire, side, 62, (0.35, 0.65), (1.6, 3.4)), slits(spire, side, 45, (0.5,), (1.6, 3.4)), ribs(spire, side, (0.06, 0.94))
	turret(25, 25, 78, 10, Matrix.Rotation(-math.pi / 4, 4, "Z"), 0.6, 2, "Watchtower turret")


if "walls" in sys.argv:  # only them: assets/models/walls/, a .rbxmx each (tools/place-walls.mjs puts them round the fortress) and walls.png
	AIR.clear()
	out = os.path.join(ROOT, "assets", "models", "walls")
	for name, build, x, y in (("Segment", segment, 0, 0), ("Segment with blast door", gate, 105, 0), ("Corner", corner, 170, 0), ("Corner tower", corner_tower, 300, 0)):
		piece = {"name": name, "kids": []}
		inside[:] = [piece]
		AT = Matrix()
		first = set(scene.objects)
		build()
		write(piece, os.path.join(out, name + ".rbxmx"))
		bpy.context.view_layer.update()
		for o in set(scene.objects) - first:
			o.matrix_world = Matrix.Translation((x, y, 0)) @ o.matrix_world
	if "parts" not in sys.argv:
		studio([(x, y, 0) for x in (92, 105, 118) for y in (-20, -26)] + [(-40 + i * 10, 30, 0) for i in range(8)])
		cam.data.lens = 40
		for view, at, to in (("outside", (40, -330, 110), (150, 10, 20)), ("inside", (260, 360, 150), (140, 30, 15)), ("door", (105, -95, 24), (105, 0, 11))):
			look(at, to, (-0.5, -1, 1) if view != "inside" else (0.6, 1, 1))
			scene.render.filepath = os.path.join(out, view + ".png")
			bpy.ops.render.render(write_still=True)
	sys.exit()


facade()
AT = Matrix.Rotation(math.pi, 4, "Z")
facade()
AT = Matrix()

base = block("Base", 0, (-44, 44, -31, 31), 39, (-40, 40, -27, 27))
mid = block("Middle", 39, (-37, 39, -24, 24), 61, (-36, 38, -22, 22))
west = block("West tower", 31, (-41, -15, -28, 12), 61, (-38, -15, -26, 12), PALE)
east = block("East shoulder", 39, (17, 40.5, -21, 21), 65, (17, 39, -20, 20))
over = block("Overhang", 39, (-6, 28, -33, -20), 61, (-6, 28, -33, -20), PALE)
prism("Overhang foot", 35.5, (-4, 26, -28, -20.3), 39, (-6, 28, -33, -20.3), DARK)
rear = block("Rear overhang", 41, (-26, 12, 20, 31), 61, (-26, 12, 20, 31), PALE)
prism("Rear overhang foot", 37.5, (-24, 10, 20.3, 27), 41, (-26, 12, 20.3, 31), DARK)
high = block("Upper", 61, (-32, 27, -17, 17), 86.5, (-29, 26, -15, 15))
step = block("Upper step", 61, (-22, -3, -21, -14), 70, (-22, -3, -21, -14), PALE)
keep = block("Keep", 86.5, (-20, 6.4, -11, 11), 108, (-17, 5, -9, 9), PALE, 1.8)
box("Keep annex", (10, 0, 88), (8, 10, 4), DARK)


def watchtower():
	spire = block("Watchtower", 0, (-61, -42, -21, -2), 66, (-51.5, -44, -15.2, -7.8), PALE)
	slits(spire, "front", 48, (0.5,), (1.2, 2.6)), slits(spire, "left", 48, (0.5,), (1.2, 2.6)), slits(spire, "front", 32, (0.5,), (1.2, 2.6))
	slits(spire, "back", 48, (0.5,), (1.2, 2.6)), slits(spire, "back", 32, (0.5,), (1.2, 2.6))
	turret(-47.75, -11.5, 66, 3.3, LEFT, 0.6, 1, "Watchtower turret")


watchtower()
interior()

ribs(keep, "front", (0.08, 0.92)), ribs(keep, "back", (0.08, 0.92))
ribs(high, "front", (0.03, 0.97)), ribs(high, "back", (0.03, 0.35, 0.65, 0.97))
for side in ("left", "right"):
	ribs(high, side, (0.06, 0.94)), ribs(base, side, (0.3, 0.5, 0.7)), ribs(keep, side, (0.12, 0.88))
slits(keep, "front", 100, (0.3, 0.5, 0.7)), slits(keep, "back", 100, (0.3, 0.5, 0.7)), slits(keep, "left", 100, (0.35, 0.65)), slits(keep, "right", 100, (0.35, 0.65))
slits(high, "front", 77, (0.14, 0.25, 0.36, 0.7, 0.8, 0.9)), slits(high, "back", 77, (0.12, 0.23, 0.45, 0.55, 0.77, 0.88))
slits(over, "front", 53, (0.14, 0.32, 0.5, 0.68, 0.86), (3.4, 1.1)), slits(rear, "back", 51, (0.14, 0.32, 0.5, 0.68, 0.86), (3.4, 1.1))
slits(over, "front", 45, (0.32, 0.5, 0.68)), slits(west, "left", 52, (0.2, 0.8)), slits(east, "right", 47, (0.15, 0.85))

turret(2, -24, 61, 3.8, drum=3.2, name="Tall turret")
turret(21, -8, 86.5, 3.2, RIGHT, 1.9)
turret(-24, 8, 86.5, 3, BACK, 1.3)
turret(34, -14, 65, 3.4, RIGHT, 1.2)
turret(33, 14, 65, 3.4, BACK, 1.2)
turret(-32, 5, 61, 3.2, LEFT, 1.2)
turret(0, 26, 61, 3.4, BACK, 1.0)
turned("Corner drum", [(4, 0), (4, 39)], WALL, Matrix.Translation((37, -26, 0)), solid=True)
turret(37, -26, 39, 4, drum=1.0)
turned("Mast", [(0.35, 61), (0.15, 76)], GUN, Matrix.Translation((-36, -23, 0)), 8)

sponson(high, "left", 0.5, 78), sponson(east, "right", 0.3, 57), sponson(east, "right", 0.7, 57)
sponson(west, "left", 0.2, 44), sponson(high, "right", 0.5, 78, 0.9), sponson(high, "back", 0.5, 69)
sponson(base, "left", 0.4, 26, 1.2), sponson(base, "right", 0.4, 26, 1.2), sponson(base, "right", 0.6, 26, 1.2)

names = [o.name.split(".")[0] for o in scene.objects]
assert names.count("Banner") == 4 and names.count("Door wheel") == 2 and names.count("Machine gun dome") == 12, "what the sketch asks for"
deps = bpy.context.evaluated_depsgraph_get()
tris, low, top = 0, V((1e9,) * 3), V((-1e9,) * 3)
for o in [o for o in scene.objects if o.type == "MESH"]:
	me = o.evaluated_get(deps).to_mesh()
	tris += sum(len(p.vertices) - 2 for p in me.polygons)
	for c in o.bound_box:
		p = o.matrix_world @ V(c)
		low, top = V(map(min, low, p)), V(map(max, top, p))
assert low.z > -3.5, "under the ground, but for the feet of the leaning slabs"
print("fortress:", len(names), "pieces,", tris, "triangles, size", [round(v) for v in top - low])


write(model, os.path.join(OUT, "Fortress.rbxmx"))
if "parts" in sys.argv:
	sys.exit()

studio(((5, -58, 0.4), (-6, -66, -0.3), (12, -72, 0.1)))


def film(name, last, percent):
	scene.frame_end, scene.render.resolution_percentage = last, percent
	scene.render.filepath = os.path.join(bpy.app.tempdir, "f")
	bpy.ops.render.render(animation=True)
	loops = f"loop=2:{last}" if name == "wind" else "null"
	subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-framerate", "24", "-start_number", "1", "-i", os.path.join(bpy.app.tempdir, "f%04d.png"), "-vf", loops, "-pix_fmt", "yuv420p", os.path.join(OUT, name + ".mp4")], check=True)


if "door" in sys.argv:
	look((24, -104, 21), (-3, -46, 9), (0.35, -1, 1.0))
	film("vault", DOOR_KEYS[-1][0], 60)
	sys.exit()
for name, at, light in (("front", (0, -300, 42), (-0.6, -1, 1.1)), ("back", (150, 235, 105), (0.9, 0.7, 1.1)), ("side", (300, -20, 60), (1, -0.6, 1.1)), ("angle", (-165, -230, 95), (0.35, -1, 1.0))):  # angle last: the .blend and the film keep it
	look(at, light=light)
	scene.render.filepath = os.path.join(OUT, name + ".png")
	bpy.ops.render.render(write_still=True)
for name, at, to in (("hall", (-31, -17, 27), (12, 6, 9)), ("hall-floor", (-4, -19, 9), (14, 14, 14)), ("war-room", (31, -16, 53), (-12, 6, 41)), ("upper-hall", (-23, 10, 74), (8, -8, 71)), ("keep", (2, 5, 101), (-10, -4, 87))):  # inside
	cam.data.lens = 18
	look(at, to)
	scene.render.filepath = os.path.join(OUT, "inside-" + name + ".png")
	bpy.ops.render.render(write_still=True)
cam.data.lens = 60
look((-165, -230, 95), light=(0.35, -1, 1.0))
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "Fortress.blend"), compress=True)
if "film" in sys.argv:
	film("wind", LOOP, 75)

# --- the watchtower alone, its foot's middle at the origin
AIR.clear()
for o in scene.objects:
	o.hide_render = o.type == "MESH" and not o.name.startswith(("Ground", "Scale bee"))
AT = Matrix.Translation((51.5, 11.5, 0))
alone = {"name": "Watchtower", "kids": []}
inside[:] = [alone]
watchtower()
write(alone, os.path.join(os.path.dirname(OUT), "watchtower", "Watchtower.rbxmx"))
for o in scene.objects:
	if o.name.startswith("Scale bee"):
		o.location += V((6, 40, 0))
look((-75, -150, 45), (0, 0, 36), (-0.5, -1, 1))
scene.render.resolution_percentage, scene.render.filepath = 100, os.path.join(os.path.dirname(OUT), "watchtower", "tower.png")
bpy.ops.render.render(write_still=True)
