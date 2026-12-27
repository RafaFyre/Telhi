# The Mouse Axeman, after Rafa's picture (docs/img/rodents/mouse-axeman.png). A method of its own, not build-rodents.py's (Rafa, 2026-12-26):
# a smooth high-detail sculpt with real materials (clay run together by voxel remesh, armor bent off the body's own surface), baked onto a light mesh with color, normal, roughness and metalness maps.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --python-exit-code 1 -P tools/sculpt-mouse-axeman.py -- look|game [closed]
#   look: the sculpt's pictures, hero.png and sheet.png. game: the light mesh: game.png, game-sheet.png, Mouse Axeman.blend and .glb (Body, Axe, Shield) and their maps, in assets/models/mouse-axeman/
#   closed: his other self, fat and with his mouth shut, in assets/models/mouse-axeman-closed/
#   parts: for the game, as the Axe Rat: the light mesh cut where he bends, the axe back over his shoulder, clear of his head as he chops. In parts/ there: a mesh each, the maps, parts.json (what tools/axe-rat.py makes the model from) and parts.blend
# Blender's space: up is +Z, he faces -Y, his right is -X. 1 unit = 100 px of the picture; the .glb is scaled to studs.
import json, math, os, random, sys
import bmesh, bpy, numpy as np
from mathutils import Matrix, Vector as V
from mathutils.bvhtree import BVHTree
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from obj_names import named

WHAT = sys.argv[sys.argv.index("--") + 1:]
PARTS, CLOSED = "parts" in WHAT, "closed" in WHAT
GAME = PARTS or "game" in WHAT
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "models", "mouse-axeman" + ("-closed" if CLOSED else ""), "parts" if PARTS else "")
os.makedirs(OUT, exist_ok=True)
NAME = "Axe Rat Fat" if CLOSED else "Axe Rat"  # in the game (Rafa, 2026-12-26)
STUDS = 3.3 / 2.9  # his head's top is 3.3 studs up, as the Mouse Guard's
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
rng = random.Random(4)
pieces = {"Body": [], "Axe": [], "Shield": []}


# --- materials
def material(name, color, rough, metal=0.0, bump=0.0, scale=8.0, vary=0.15, stretch=(1, 1, 1), skin=0.0):
	m = bpy.data.materials.new(name)
	m.use_nodes = True
	n, l = m.node_tree.nodes, m.node_tree.links
	b = next(x for x in n if x.type == "BSDF_PRINCIPLED")
	c = [(v / 255) ** 2.2 for v in color]
	m.diffuse_color = (*c, 1)
	b.inputs["Roughness"].default_value, b.inputs["Metallic"].default_value = rough, metal
	b.inputs["Subsurface Weight"].default_value, b.inputs["Subsurface Scale"].default_value = skin, 0.08
	geo, mapping, noise, ramp = (n.new("ShaderNode" + k) for k in ("NewGeometry", "Mapping", "TexNoise", "ValToRGB"))
	mapping.inputs["Scale"].default_value = stretch
	noise.inputs["Scale"].default_value, noise.inputs["Detail"].default_value = scale, 6
	l.new(geo.outputs["Position"], mapping.inputs[0])
	l.new(mapping.outputs[0], noise.inputs["Vector"])
	l.new(noise.outputs[0], ramp.inputs[0])
	ramp.color_ramp.elements[0].position, ramp.color_ramp.elements[1].position = 0.3, 0.7
	ramp.color_ramp.elements[0].color = (*[v * (1 - vary) for v in c], 1)
	ramp.color_ramp.elements[1].color = (*[min(v * (1 + vary), 1) for v in c], 1)
	l.new(ramp.outputs[0], b.inputs["Base Color"])
	if bump:
		bu = n.new("ShaderNodeBump")
		bu.inputs["Strength"].default_value, bu.inputs["Distance"].default_value = bump, 0.02
		l.new(noise.outputs[0], bu.inputs["Height"])
		l.new(bu.outputs[0], b.inputs["Normal"])
	return m


FUR = material("Fur", (172, 173, 178), 0.55, vary=0.08, scale=3, skin=0.15)
PEACH = material("Peach", (232, 150, 112), 0.5, vary=0.08, scale=3, skin=0.2)
STEEL = material("Steel", (104, 105, 110), 0.48, 0.45, 0.12, 7, 0.14)
BLADE = material("Blade", (158, 163, 170), 0.42, 0.4, 0.1, 6, 0.1)
LEATHER = material("Leather", (112, 60, 38), 0.55, bump=0.25, scale=14, vary=0.2)
DARK = material("Dark leather", (72, 40, 28), 0.6, bump=0.25, scale=14, vary=0.2)
CLOTH = material("Cloth", (100, 56, 42), 0.85, bump=0.2, scale=30, vary=0.12)
HAIR = material("Hair", (104, 52, 34), 0.75, vary=0.25, scale=6)
WOOD = material("Wood", (122, 70, 42), 0.6, bump=0.4, scale=9, vary=0.3, stretch=(0.5, 3, 3))
ORANGE = material("Orange paint", (236, 112, 36), 0.45, bump=0.1, vary=0.08)
YELLOW = material("Yellow paint", (242, 196, 44), 0.45, bump=0.1, vary=0.08)
BLACK = material("Black", (16, 13, 14), 0.3, vary=0)
WHITE = material("White", (246, 243, 236), 0.18, vary=0)
MOUTH = material("Mouth", (62, 52, 58) if CLOSED else (92, 22, 24), 0.5, vary=0)
TONGUE = material("Tongue", (206, 92, 88), 0.4, vary=0, skin=0.2)

HEAD = FUR.copy()  # his fur, but for what the head's own points say: the inside of his mouth, and freckles
HEAD.name = "Head"
n, l = HEAD.node_tree.nodes, HEAD.node_tree.links
b = next(x for x in n if x.type == "BSDF_PRINCIPLED")
for name, color in (("freckle", LEATHER), ("mouth", MOUTH)):
	mark, mix = n.new("ShaderNodeAttribute"), n.new("ShaderNodeMix")
	mark.attribute_name, mix.data_type = name, "RGBA"
	l.new(mark.outputs["Fac"], mix.inputs[0])
	l.new(b.inputs["Base Color"].links[0].from_socket, mix.inputs[6])
	mix.inputs[7].default_value = color.diffuse_color
	l.new(mix.outputs[2], b.inputs["Base Color"])
COAT = HEAD.copy()  # a lock of fur: paler toward its point
COAT.name = "Coat"
n, l = COAT.node_tree.nodes, COAT.node_tree.links
b = next(x for x in n if x.type == "BSDF_PRINCIPLED")
b.inputs["Roughness"].default_value = 0.75
mark, mix = n.new("ShaderNodeAttribute"), n.new("ShaderNodeMix")
mark.attribute_name, mix.data_type = "pale", "RGBA"
l.new(mark.outputs["Fac"], mix.inputs[0])
l.new(b.inputs["Base Color"].links[0].from_socket, mix.inputs[6])
mix.inputs[7].default_value = (0.78, 0.78, 0.81, 1)
l.new(mix.outputs[2], b.inputs["Base Color"])


# --- shapes: each is (verts, faces)
def spline(pts, n, closed=False):  # n points along a smooth curve through pts
	p = np.array(pts, float)
	k = len(p)
	out = []
	for u in np.linspace(0, k if closed else k - 1, n, endpoint=not closed):
		i = min(int(u), k - 1 if closed else k - 2)
		t = u - i
		a, b, c, d = (p[(i + j) % k] if closed else (p[i + j] if 0 <= i + j < k else 2 * p[i] - p[i + 1] if i + j < 0 else 2 * p[k - 1] - p[k - 2]) for j in (-1, 0, 1, 2))
		out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
	return np.array(out)


def egg(at, r, rot=None, seg=48):  # its poles along its own Y
	r = (r,) * 3 if isinstance(r, (int, float)) else r
	return lathe([(math.sin(a), -math.cos(a)) for a in np.linspace(0, math.pi, seg // 2 + 1)], Matrix.Translation(V(at)) @ (rot or Matrix()) @ Matrix.Diagonal((*r, 1)), seg)


def lathe(profile, frame=Matrix(), seg=64):  # profile: (radius, along Y), end to end, both ends on the axis
	verts, faces = [], []
	inner = profile[1:-1]
	for r, y in inner:
		verts += [frame @ V((r * math.cos(i * math.tau / seg), y, r * math.sin(i * math.tau / seg))) for i in range(seg)]
	n = len(verts)
	verts += [frame @ V((0, profile[0][1], 0)), frame @ V((0, profile[-1][1], 0))]
	for i in range(seg):
		j = (i + 1) % seg
		faces.append((n, i, j))
		faces += [(k * seg + i, (k + 1) * seg + i, (k + 1) * seg + j, k * seg + j) for k in range(len(inner) - 1)]
		faces.append((n + 1, n - seg + j, n - seg + i))
	return verts, faces


def tube(pts, radii, n=32, closed=False, seg=20, flat=1.0, side=(0.2, 0.1, 1)):  # a rod along a smooth curve, its ends round. side: the way it is widest; flat: its thickness across that
	p = spline(pts, n, closed)
	r = spline([(x,) for x in radii], n, closed)[:, 0]
	verts, faces, side = [], [], V(side)
	rings = []
	for i in range(n):
		a, b = (p[i - 1], p[(i + 1) % n]) if closed else (p[max(i - 1, 0)], p[min(i + 1, n - 1)])
		way = V(b - a).normalized()
		side = (side - way * side.dot(way)).normalized()
		rings.append((V(p[i]), way, side, r[i]))
	if not closed:
		cap = [math.pi / 2 * k / 5 for k in range(1, 5)]
		a, b = rings[0], rings[-1]
		rings = [(a[0] - a[1] * a[3] * math.sin(t), a[1], a[2], a[3] * math.cos(t)) for t in cap[::-1]] + rings + [(b[0] + b[1] * b[3] * math.sin(t), b[1], b[2], b[3] * math.cos(t)) for t in cap]
	for at, way, s, rad in rings:
		o = way.cross(s)
		verts += [at + s * rad * math.cos(k * math.tau / seg) + o * rad * flat * math.sin(k * math.tau / seg) for k in range(seg)]
	m = len(rings)
	for i in range(m if closed else m - 1):
		j = (i + 1) % m
		faces += [(i * seg + k, i * seg + (k + 1) % seg, j * seg + (k + 1) % seg, j * seg + k) for k in range(seg)]
	if not closed:
		faces += [tuple(range(seg)), tuple(range((m - 1) * seg, m * seg))]
	return verts, faces


def join(shapes):
	verts, faces = [], []
	for v, f in shapes:
		faces += [tuple(i + len(verts) for i in x) for x in f]
		verts += v
	return verts, faces


def add(name, shape, mat, mods=(), to="Body", turned=True):  # mods: (type, {settings}) each, applied at once. turned: its faces are turned outward here, which open ones like locks of fur can't be
	me = bpy.data.meshes.new(name)
	me.from_pydata([tuple(v) for v in shape[0]], [], shape[1])
	if turned:
		bm = bmesh.new()
		bm.from_mesh(me)
		bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
		bm.to_mesh(me)
		bm.free()
	ob = bpy.data.objects.new(name, me)
	scene.collection.objects.link(ob)
	for kind, how in mods:
		m = ob.modifiers.new(kind, kind)
		for k, v in how.items():
			setattr(m, k, v)
	if mods:
		done = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
		ob.modifiers.clear()
		ob.data = done
	assert len(ob.data.polygons), (name, "is empty")
	ob.data.shade_smooth()
	ob.data.materials.clear()
	for m in mat if isinstance(mat, (list, tuple)) else [mat]:
		ob.data.materials.append(m)
	if to:
		pieces[to].append(ob)
	return ob


def clay(name, shapes, mat, voxel=0.016, smooth=6, to="Body"):  # shapes run together
	return add(name, join(shapes), mat, [("REMESH", {"mode": "VOXEL", "voxel_size": voxel}), ("SMOOTH", {"factor": 0.5, "iterations": smooth})], to)


def paint(ob, which):  # a material index for each face, by its middle
	for f in ob.data.polygons:
		f.material_index = which(f.center)


HARD = lambda thick, bevel=0.012: [("SOLIDIFY", {"thickness": thick, "offset": 0}), ("BEVEL", {"width": bevel, "segments": 3, "limit_method": "ANGLE", "angle_limit": 0.7})]


# --- his body, and armor bent off its surface
# Fit, not fat (Rafa, 2026-12-26): a broad chest over a narrow waist. Only his head is round. The closed-mouthed one has the first try's barrel of a body again (Rafa, the same day: "bring back the fat body for the alt")
FAT = CLOSED
SHAPE = spline([(0.42, 0.42, 0.38), (0.55, 0.62, 0.56), (0.75, 0.76, 0.7), (1.0, 0.82, 0.77), (1.25, 0.8, 0.75), (1.5, 0.74, 0.66), (1.75, 0.6, 0.54), (2.0, 0.4, 0.38)] if FAT else [(0.56, 0.3, 0.27), (0.66, 0.41, 0.36), (0.8, 0.44, 0.38), (1.0, 0.45, 0.38), (1.2, 0.53, 0.42), (1.45, 0.67, 0.48), (1.65, 0.7, 0.47), (1.82, 0.56, 0.42), (2.0, 0.36, 0.34)], 80)


def skin(t, z, off=0.0):  # a point of him: t radians round from the front (toward his left), z up, off out from him
	rx, ry = (np.interp(z, SHAPE[:, 0], SHAPE[:, k]) + off for k in (1, 2))
	return V((rx * math.sin(t), -ry * math.cos(t), z))


def fall(t, z, off):  # as skin(), but below his hips it hangs straight down
	p = skin(t, max(z, 0.78), off)
	return V((p.x, p.y, z))


def plate(name, t0, t1, low, high, off, mat=STEEL, thick=0.045, across=64, down=14):  # low(s), high(s): its edges, s from -1 to 1 across it; off(v): how far out, v from 0 at the top to 1
	ring = t1 - t0 > 6.28
	n = across if ring else across + 1
	verts = []
	for i in range(down + 1):
		for j in range(n):
			s = 2 * j / across - 1
			a, b = high(s), low(s)
			verts.append(fall(t0 + (t1 - t0) * j / across, a + (b - a) * i / down, off(i / down)))
	faces = [(i * n + j, i * n + (j + 1) % n, (i + 1) * n + (j + 1) % n, (i + 1) * n + j) for i in range(down) for j in range(across)]
	return add(name, (verts, faces), mat, HARD(thick))


def rivet(t, z, off, r=0.035, mat=STEEL):
	at = skin(t, z, off)
	add("Rivet", egg(at, r, seg=16), mat)


add("Torso", lathe([(0, 0.44 if FAT else 0.52)] + [(1, z) for z in np.linspace(0.48 if FAT else 0.56, 2.0, 40)] + [(0, 2.0)]), FUR)
torso = pieces["Body"][-1]
for v in torso.data.vertices:  # the lathe turns about Y; stand it up on his outline
	x, z, y = v.co
	v.co = skin(math.atan2(x, -y), z) if x or y else V((0, 0, z))
torso.data.update()

ALL = (-math.pi, math.pi)
plate("Chest", *ALL, lambda s: 1.2, lambda s: 1.9, lambda v: 0.06)
plate("Yoke", -1.25, 1.25, lambda s: 1.5 - 0.09 * math.cos(s * 3.1), lambda s: 1.88, lambda v: 0.1 + 0.02 * v, across=48)
plate("Placket", -0.42, 0.42, lambda s: 1.24, lambda s: 1.6, lambda v: 0.095 + 0.02 * math.sin(v * 3.1), across=24)
plate("Band", *ALL, lambda s: 1.11, lambda s: 1.26, lambda v: 0.105)
for i, z in enumerate((1.13, 0.99, 0.85)):
	plate("Lame", *ALL, lambda s: z - 0.17, lambda s: z, lambda v: 0.05 + 0.045 * v + 0.01 * i)
for t in (-1.15, -0.75, 0.75, 1.15):
	rivet(t, 1.185, 0.13, 0.042)
	rivet(t, 1.72, 0.125)
for side in (1, -1):
	mid, wide, top, off = side * 1.14, 0.72, 0.94, lambda v: 0.1 + 0.07 * v ** 0.8
	low = lambda s: 0.76 - 0.26 * max(1 - abs(s) ** 2.6, 0) ** 0.5
	plate("Tasset", mid - wide, mid + wide, low, lambda s: top, off, across=56)
	add("Tasset rim", tube([fall(mid + wide * s, low(s) + 0.02, off(1)) for s in np.sin(np.linspace(-1.5, 1.5, 24))], [0.032] * 24, 72, seg=10), STEEL)
	for t in (-0.45, 0.45):
		rivet(mid + t, top - 0.09, 0.14, 0.042)
plate("Clasp", -0.2, 0.2, lambda s: 0.74 + 0.05 * s * s, lambda s: 0.88 - 0.05 * s * s, lambda v: 0.15 + 0.03 * math.sin(v * 3.1), thick=0.07, across=16)


def locks(name, spots, mat=HAIR):  # shaggy fur: (root, way, length, width) each
	shapes = []
	for at, way, long, wide in spots:
		at, way = V(at), V(way).normalized()
		sway = V((rng.uniform(-1, 1), rng.uniform(-1, 1), 0)) * long * 0.15
		shapes.append(tube([at, at + way * long * 0.35 + sway * 0.4, at + way * long * 0.7 + sway, at + way * long + sway * 0.5], [wide * 0.8, wide, wide * 0.5, wide * 0.04], 18, seg=12, flat=0.45, side=way.cross(V((at.x, at.y, 0)))))
	add(name, join(shapes), mat)


locks("Loincloth", [(skin(t + rng.uniform(-0.03, 0.03), 0.74, o), (t * 0.4, -0.05, -1), rng.uniform(0.38, 0.48) - abs(t) * 0.4, 0.07) for o in (0.05, 0.1, 0.14) for t in np.linspace(-0.4, 0.4, 7) + (o == 0.1) * 0.06])
for side in (1, -1):
	locks("Hip fur", [(skin(side * t, 0.95 - 0.1 * o, 0.05 + 0.06 * o), (side * 0.12, 0.1, -1), rng.uniform(0.45, 0.62), 0.075) for o in (0, 1) for t in np.linspace(1.55, 2.5, 7)])
	locks("Shoulder fur", [(skin(side * t, z, 0.13), (side * 0.75, 0.5, -0.45), rng.uniform(0.3, 0.42), 0.07) for z in (1.58, 1.66) for t in np.linspace(1.85, 2.5, 6)])


def cloak(u, v):
	t = math.pi + (u * 2 - 1) * (1.45 - 0.1 * v)
	rag = 0.16 * abs((u * 11) % 1 * 2 - 1) + 0.06 * math.sin(u * 37)
	return skin(t, 1.85 - (1.4 - rag) * v, 0.0) * 1 + V((math.sin(t), -math.cos(t), 0)) * (0.13 + 0.06 * v + 0.04 * v * math.sin(u * 26) + max(0, 0.9 - (1.85 - 1.4 * v)) * (0.5 if FAT else 0.25))


w, d = 110, 40
add("Cloak", ([cloak(i / w, j / d) for j in range(d + 1) for i in range(w + 1)], [(j * (w + 1) + i, j * (w + 1) + i + 1, (j + 1) * (w + 1) + i + 1, (j + 1) * (w + 1) + i) for j in range(d) for i in range(w)]), CLOTH, HARD(0.05, 0.015))


def ring(z, r, thick, sag, wave):  # a fold of the scarf round his neck
	return tube([(r * math.sin(t), -r * 0.86 * math.cos(t), z - sag * max(math.cos(t), 0) ** 2 + 0.025 * math.sin(t * 3 + wave)) for t in np.linspace(0, math.tau, 24, endpoint=False)], [thick * (1 + 0.18 * math.sin(k * 1.9 + wave)) for k in range(24)], 96, True, 16)


clay("Scarf", [ring(2.02, 0.56, 0.09, 0.05, 0), ring(1.95, 0.63, 0.095, 0.09, 2)], CLOTH, 0.012, 3)

# --- legs, boots, tail
for s in (1, -1):
	hip, knee, ankle = LEG = [V((s * x, y, z)) for x, y, z in (((0.36, 0, 0.76), (0.41, -0.03, 0.49), (0.42, 0.02, 0.14)) if FAT else ((0.24, 0, 0.78), (0.3, -0.03, 0.5), (0.33, 0.02, 0.14)))]
	clay("Leg", [tube([hip, knee], [0.27, 0.2] if FAT else [0.22, 0.18])], FUR)
	down = ankle - knee  # square at its ends: the game finds his knee and ankle there
	add("Shin", lathe([(0, 0), (0.15, 0), (0.14, down.length), (0, down.length)], Matrix.Translation(knee) @ down.to_track_quat("Y", "Z").to_matrix().to_4x4()), FUR)
	turn = Matrix.Translation(V((ankle.x, 0, 0))) @ Matrix.Rotation(s * 0.28, 4, "Z")
	top = clay("Boot top", [tube([(0, 0.02, 0.33), (0, 0.02, 0.24), (0, 0.02, 0.17)], [0.21, 0.195, 0.18])], LEATHER)  # it goes with his shin
	boot = clay("Boot", [egg((0, 0.02, 0.17), 0.185), egg((0, -0.24, 0.115), (0.215, 0.27, 0.15)), egg((0, 0.04, 0.12), (0.18, 0.2, 0.13)), egg((0, -0.12, 0.17), (0.17, 0.24, 0.14))], LEATHER)
	sole = clay("Sole", [egg((0, -0.24, 0.05), (0.23, 0.285, 0.05)), egg((0, 0.04, 0.05), (0.19, 0.21, 0.05)), egg((0, -0.1, 0.05), (0.18, 0.25, 0.05))], DARK, smooth=3)
	cuff = add("Cuff", tube([(0.22 * math.cos(a), 0.02 + 0.22 * math.sin(a), 0.36) for a in np.linspace(0, math.tau, 12, endpoint=False)], [0.05] * 12, 48, True, 14, 1.0), DARK)
	for ob in (top, boot, sole, cuff):
		ob.data.transform(turn)
add("Tail", tube([(0, 0.6 if FAT else 0.34, 0.68), (0.35, 1.0 if FAT else 0.9, 0.42), (0.95, 1.15, 0.62), (1.42, 0.95, 1.2), (1.55, 0.75, 1.75), (1.72, 0.7, 2.12)], [0.09, 0.08, 0.07, 0.06, 0.05, 0.022], 60), PEACH)

# --- his head
JAW = 0.1 if CLOSED else 0  # how far his chin comes up when his mouth shuts (Rafa: it was as low as when open)
head = clay("Head", [egg((0, 0.02, 2.5), (0.56, 0.54, 0.44)), egg((0, 0, 2.27), (0.66, 0.58, 0.46)), egg((0, 0.05, 2.4), (0.62, 0.57, 0.47)), egg((0, -0.4, 2.27 + JAW * 0.4), (0.36, 0.37, 0.25 - JAW * 0.4)),
	tube([(0, -0.35, 2.42), (0, -0.76, 2.4)], [0.22, 0.1]), egg((0.09, -0.66, 2.29), (0.14, 0.17, 0.11)), egg((-0.09, -0.66, 2.29), (0.14, 0.17, 0.11)), egg((0, -0.53 + JAW * 0.3, 2.04 + JAW * 0.8), (0.22, 0.24, 0.13 - JAW * 0.2))], FUR, 0.024, 14, None)
print(f"chin at {min(v.co.z for v in head.data.vertices if abs(v.co.x) < 0.05 and v.co.y < -0.6):.3f}")
GAPE, WIDE = V((0, -0.74, 2.18)), V((0.165, 0.3, 0.2))  # his open mouth: flat on top, its corners up


def gape(p, more=0.0):  # below 1 inside it
	x, y, z = ((c - g) / (r + more) for c, g, r in zip(p, GAPE, WIDE))
	z -= 0.35 * x * x
	return math.sqrt(x * x + y * y + (z * (4 if z > 0 else 1)) ** 2)


if CLOSED:  # a fold carved between his lip pads and chin, its corners up in a smirk; the teeth come out over it
	face = BVHTree.FromPolygons([v.co for v in head.data.vertices], [tuple(f.vertices) for f in head.data.polygons])
	on = lambda x, z: face.ray_cast(V((x, -3, z)), V((0, 1, 0)))[0]
	LIPS = [on(x, 2.165 + 0.03 * math.exp(-(x / 0.05) ** 2) + 0.9 * x * x + 0.12 * max(x, 0) ** 2) for x in np.linspace(-0.26, 0.26, 41)]
	cutter = add("Gape", tube(LIPS, [0.008] + [0.022] * 4 + [0.008], 60, seg=12), FUR, to=None)
	shut = lambda p: min((p - q).length for q in LIPS) if p.y < -0.3 and 2 < p.z < 2.4 else 9
else:
	v, f = egg((0, 0, 0), 1.0)
	cutter = add("Gape", ([GAPE + V((p.x * WIDE.x, p.y * WIDE.y, ((p.z / 4 if p.z > 0 else p.z) + 0.35 * p.x * p.x) * WIDE.z)) for p in v], f), FUR, to=None)
m = head.modifiers.new("Mouth", "BOOLEAN")
m.object, m.operation, m.solver = cutter, "DIFFERENCE", "EXACT"
for kind, how in (("REMESH", {"mode": "VOXEL", "voxel_size": 0.01}), ("SMOOTH", {"factor": 0.5, "iterations": 5})):
	m = head.modifiers.new(kind, kind)
	for k, x in how.items():
		setattr(m, k, x)
head.data = bpy.data.meshes.new_from_object(head.evaluated_get(bpy.context.evaluated_depsgraph_get()))
head.modifiers.clear()
bpy.data.objects.remove(cutter)
head.data.materials.clear()
head.data.materials.append(HEAD)
FRECKLES = [V((s * x, -1, z)) for s in (1, -1) for x, z in ((0.3, 2.25), (0.36, 2.2), (0.27, 2.17))]
for name, how in (("mouth", lambda p: np.clip((0.027 - shut(p)) / 0.017, 0, 1) if CLOSED else np.clip((1.07 - gape(p)) / 0.06, 0, 1)), ("freckle", lambda p: 0.75 * max(np.clip((0.021 - math.hypot(p.x - f.x, p.z - f.z)) / 0.009, 0, 1) for f in FRECKLES) if p.y < 0 else 0)):
	head.data.attributes.new(name, "FLOAT", "POINT").data.foreach_set("value", [float(how(v.co)) for v in head.data.vertices])
head.data.shade_smooth()
pieces["Body"].append(head)
if CLOSED:
	for s in (1, -1):
		top, end = on(s * 0.041, 2.2) + V((0, 0.012, 0)), on(s * 0.041, 2.1) + V((0, -0.012, 0))
		clay("Tooth", [tube([top, end], [0.038, 0.039], 8, flat=0.6)], WHITE, 0.008, 2)
else:
	clay("Tongue", [egg((0, -0.62, 2.03), (0.12, 0.17, 0.05), Matrix.Rotation(-0.2, 4, "X"))], TONGUE)
	for s in (1, -1):
		clay("Tooth", [tube([(s * 0.041, -0.785, 2.22), (s * 0.041, -0.795, 2.15)], [0.038, 0.04], 8, flat=0.6), egg((s * 0.041, -0.795, 2.14), (0.039, 0.024, 0.035))], WHITE, 0.008, 2)
clay("Nose", [egg((0, -0.86, 2.44), (0.075, 0.055, 0.048)), egg((0, -0.86, 2.415), (0.04, 0.045, 0.045))], BLACK, 0.008, 4)

GAZE, EYE = V((0.24, -1, 0.2)).normalized(), 0.275

eared = lambda s: Matrix.Translation(V((s * 0.6, 0.12, 3.0))) @ Matrix.Rotation(s * 0.3, 4, "Z") @ Matrix.Rotation(s * 0.25, 4, "Y") @ Matrix.Diagonal((0.94, 1, 1.04, 1))  # where an ear stands


def behind(p):  # is it the back of an ear: grey and furry, where the front is pink (Rafa, 2026-12-26)
	s = 1 if p.x > 0 else -1
	q = eared(s).inverted() @ p
	r = math.hypot(q.x, q.z)
	return r < 0.57 and q.y > 0.07 - 0.08 * (r / 0.54) ** 2  # midway through its thickness


for s in (1, -1):
	at = V((s * 0.262, -0.36, 2.56))
	look = Matrix.Rotation(math.atan2(GAZE.x, -GAZE.y), 4, "Z") @ Matrix.Rotation(-math.asin(GAZE.z), 4, "X")
	eye = add("Eye", egg(at, EYE, look, 72), [WHITE, BLACK])  # solid black pupils, no brown (Rafa, 2026-12-26). A pole looks out, so they end on a ring of the mesh
	paint(eye, lambda p: int((p - at).normalized().angle(GAZE) < 0.52))
	add("Glint", egg(at + (GAZE + V((-0.16, 0, 0.24))).normalized() * EYE, 0.032, seg=16), WHITE)
	for up, (tip, high) in (("Upper lid", (V((s * -0.2, 0.42, 1)), 0.12)), ("Lower lid", (V((s * 0.05, 0.25, -1)), 0.2))):
		bm = bmesh.new()
		tip = tip.normalized()
		v, f = egg((0, 0, 0), EYE + 0.022, tip.to_track_quat("Y", "Z").to_matrix().to_4x4(), 64)  # its poles along tip, so its edge is a ring
		vs = [bm.verts.new(p) for p in v]
		for x in f:
			bm.faces.new([vs[i] for i in x])
		bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=tip * high, plane_no=tip, clear_inner=True)
		bm.verts.index_update()
		shape = [at + p.co for p in bm.verts], [tuple(p.index for p in x.verts) for x in bm.faces]
		bm.free()
		add(up, shape, FUR, HARD(0.034, 0.015))
	add("Brow", tube([(s * 0.45, -0.49, 2.885), (s * 0.28, -0.61, 2.87), (s * 0.09, -0.65, 2.75)], [0.016, 0.04, 0.034], 24, flat=0.7), BLACK)
	bowl = spline([(0, 0.05), (0.2, 0.035), (0.37, -0.01), (0.47, -0.045), (0.525, -0.035), (0.54, -0.01), (0.515, 0.02), (0.37, 0.045), (0.2, 0.085), (0, 0.095)], 50)  # thin (Rafa, 2026-12-26)
	bowl[:, 0] = np.maximum(bowl[:, 0], 0)
	ear = add("Ear", lathe([tuple(p) for p in bowl], seg=80), [PEACH, FUR])
	ear.data.transform(eared(s))
	paint(ear, lambda p: int(behind(p)))

# --- the axe over his shoulder, and the arm that holds it
GRIP = V((-1.22, 0.02, 1.98))
WAY = V((0.25, 0.86, 0.45) if PARTS else (1, 0.5, 0.21)).normalized()  # clear of the back of his head
along = lambda t: GRIP + WAY * t
SHAFT = 0.075
add("Shaft", tube([along(-0.8), along(1), along(3.5)], [SHAFT] * 3, 40), WOOD, to="Axe")
for a, b, r, m in ((-0.8, -0.68, 0.1, DARK), (2.15, 2.8, 0.092, LEATHER), (2.12, 2.17, 0.11, DARK), (2.78, 2.85, 0.115, DARK)):
	add("Wrap", tube([along(a), along((a + b) / 2), along(b)], [r] * 3, 12), m, to="Axe")
for t in np.linspace(2.22, 2.73, 6):
	add("Cord", tube([along(t + 0.015 * math.sin(a)) + (WAY.cross(V((0, 0, 1))).normalized() * math.cos(a) + WAY.cross(WAY.cross(V((0, 0, 1)))).normalized() * math.sin(a)) * 0.095 for a in np.linspace(0, math.tau, 12, endpoint=False)], [0.014] * 12, 36, True, 8), DARK, to="Axe")
# the blade rises off the shaft's end: a = along the shaft, b = up from it, thick = there
curve = lambda pts, n: [tuple(p) for p in spline(pts, n)]
OUTLINE = curve([(-0.62, 0.9), (-0.4, 1.02), (-0.09, 1.09)], 10) + [(-0.03, 0.98)] + curve([(0.04, 1.1), (0.25, 1.09), (0.5, 1.02)], 8) + curve([(0.47, 0.6), (0.38, 0.2), (0.34, -0.17)], 8) + [(-0.04, -0.17)] + curve([(-0.04, 0.1), (-0.09, 0.42), (-0.26, 0.6), (-0.5, 0.66)], 12)
UP = (V((0, 0, 1)) - WAY * WAY.z).normalized()
OUTWARD = WAY.cross(UP)
bm = bmesh.new()
front, back = ([bm.verts.new((a, b, s * (0.012 if b > 0.88 else 0.055 if b > 0.15 else 0.1))) for a, b in OUTLINE] for s in (1, -1))
bm.faces.new(front), bm.faces.new(back[::-1])
for i in range(len(front)):
	j = (i + 1) % len(front)
	bm.faces.new((front[j], front[i], back[i], back[j]))
bmesh.ops.triangulate(bm, faces=[x for x in bm.faces if len(x.verts) > 4])
bm.verts.index_update()
AT = Matrix.Translation(along(2.95)) @ Matrix((WAY, UP, OUTWARD)).transposed().to_4x4() @ Matrix.Scale(1.25, 4)
add("Axe head", ([AT @ p.co for p in bm.verts], [tuple(p.index for p in x.verts) for x in bm.faces]), BLADE, [("BEVEL", {"width": 0.02, "segments": 3, "limit_method": "ANGLE", "angle_limit": 0.6})], "Axe")
bm.free()
for a in (0.05, 0.27):
	for s in (1, -1):
		add("Pin", egg(AT @ V((a, 0, s * 0.1)), 0.035, seg=16), STEEL, to="Axe")


def fist(name, at, way, front, wrist, r):  # three bent fingers and a thumb over a shaft r thick, going way; front: the side the knuckles show. Small: about as wide as his wrist guards (Rafa, 2026-12-26)
	way = way.normalized()
	front = (front - way * front.dot(way)).normalized()
	up = way.cross(front)
	if up.z < 0:
		up = -up
	around = lambda a, k, out: at + way * k + (front * math.cos(a) + up * math.sin(a)) * (r + out)
	s = -1 if at.x > 0 else 1  # his thumbs are toward his middle

	def digit(name, joints, radii):  # straight bones between its joints, a knuckle at each: made one by one, so a crease stays between them
		bones = [tube([a, b], [p, q * 0.93], 12) for a, b, p, q in zip(joints, joints[1:], radii, radii[1:])]
		clay(name, bones + [egg(j, q * 1.07, seg=24) for j, q in zip(joints[1:-1], radii[1:-1])], PEACH, 0.005, 3)

	knuckles = []
	for k, F, bends in ((0.092 * s, 0.045, (2.35, 0.95, -0.15, -0.75)), (0, 0.049, (2.25, 0.85, -0.3, -0.95)), (-0.09 * s, 0.042, (2.4, 1.05, 0.0, -0.6))):  # first, middle, last
		joints = [around(a, k * w, F * out) for a, w, out in zip(bends, (1.08, 1.04, 1, 0.94), (1.2, 1.4, 1.3, 1.0))]
		digit(name + " finger", joints, [F, F * 1.05, F * 0.98, F * 0.86])
		knuckles.append(joints[0])
	digit(name + " thumb", [around(3.5, 0.1 * s, 0.05), around(4.55, 0.155 * s, 0.085), around(5.55, 0.07 * s, 0.12)], [0.056, 0.05, 0.043])
	heel = around(3.6, 0, 0.055)
	clay(name, [tube([heel + (j - at - (front * front.dot(j - at) + up * up.dot(j - at))) * 0.8, j], [0.062, 0.05], 12) for j in knuckles] + [tube([heel - way * 0.05, heel + way * 0.05], [0.075] * 2, 12), tube([heel, V(wrist)], [0.08, 0.105], 12)], PEACH, 0.007, 5)


fist("Right hand", GRIP, WAY, V((1, 0, 0) if PARTS else (-0.25, -1, 0.1)), (-1.2, 0.06, 1.72), SHAFT)
clay("Right arm", [tube([(-0.68, 0.04, 1.64), (-0.93, 0.02, 1.44), (-1.12, 0.0, 1.24)], [0.25, 0.2, 0.18])], FUR)
clay("Right forearm", [tube([(-1.12, 0.0, 1.24), (-1.17, 0.02, 1.43), (-1.19, 0.05, 1.6)], [0.18, 0.17, 0.13])], FUR)


def bracer(name, a, b, ra, rb):
	a, b = V(a), V(b)
	d = b - a
	turn = Matrix.Translation(a) @ d.to_track_quat("Y", "Z").to_matrix().to_4x4()
	L = d.length
	add(name, lathe([(0, 0), (ra - 0.03, 0), (ra, 0.03), (ra * 0.55 + rb * 0.45, L * 0.5), (rb, L - 0.03), (rb - 0.03, L), (0, L)], turn), LEATHER, [("BEVEL", {"width": 0.012, "segments": 2, "limit_method": "ANGLE", "angle_limit": 0.6})])
	for t, r in ((0.02, ra + 0.012), (L - 0.03, rb + 0.012)):
		add(name + " rim", tube([turn @ V((r * math.cos(k), t, r * math.sin(k))) for k in np.linspace(0, math.tau, 16, endpoint=False)], [0.028] * 16, 48, True, 10), DARK)


bracer("Right bracer", (-1.145, 0.01, 1.36), (-1.2, 0.06, 1.77), 0.205, 0.14)

# --- the shield, and the arm behind it
HUB, OUT_WAY = V((1.3, -0.42, 1.36)), V((0.62, -0.8, 0.06)).normalized()
R = 0.88
face = Matrix.Translation(HUB) @ (-OUT_WAY).to_track_quat("Y", "Z").to_matrix().to_4x4() @ Matrix.Rotation(0.1, 4, "Y")  # its -Y looks out
boards = add("Boards", lathe([(0, -0.1)] + [(r, -0.1 + 0.08 * (r / R) ** 2) for r in np.linspace(0.05, R - 0.03, 14)] + [(r, -0.03 + 0.08 * (r / R) ** 2) for r in np.linspace(R - 0.03, 0.05, 14)] + [(0, -0.03)], seg=96), [ORANGE, YELLOW, WOOD], to="Shield")
paint(boards, lambda p: int(p.x * p.z > 0))
add("Rim", tube([((R - 0.01) * math.cos(a), -0.01, (R - 0.01) * math.sin(a)) for a in np.linspace(0, math.tau, 32, endpoint=False)], [0.062] * 32, 128, True, 14), STEEL, to="Shield")
add("Boss", lathe([(0, -0.3), (0.08, -0.29), (0.15, -0.25), (0.2, -0.18), (0.22, -0.12), (0.28, -0.115), (0.29, -0.09), (0.0, -0.06)], seg=64), STEEL, to="Shield")
for a in range(4):  # a dark seam between the quarters
	x, z = math.cos(a * math.pi / 2), math.sin(a * math.pi / 2)
	add("Seam", tube([(x * r, -0.1 + 0.08 * (r / R) ** 2, z * r) for r in (0.25, 0.55, R - 0.05)], [0.011] * 3, 12, seg=8), DARK, to="Shield")
add("Handle", tube([(-0.3, 0.0, 0), (-0.2, 0.12, 0), (0.2, 0.12, 0), (0.3, 0.0, 0)], [0.04] * 4, 24), DARK, to="Shield")
for ob in pieces["Shield"]:
	ob.data.transform(face)
	ob.data.update()
grip = face @ V((0, 0.12, 0))
elbow = V((1.1 if FAT else 0.98, 0.12, 1.2))
wrist = grip + (elbow - grip).normalized() * 0.22
fist("Left hand", grip, face.to_3x3() @ V((1, 0, 0)), face.to_3x3() @ V((0, -1, 0)), wrist, 0.03)
clay("Left arm", [tube([(0.68, 0.04, 1.64), (0.88, 0.08, 1.44), elbow], [0.25, 0.2, 0.18])], FUR)
clay("Left forearm", [tube([elbow, elbow.lerp(wrist, 0.7)], [0.18, 0.13])], FUR)
bracer("Left bracer", elbow.lerp(wrist, 0.3), elbow.lerp(wrist, 1.0), 0.2, 0.135)


# --- fur (Rafa, 2026-12-26): short soft locks lying along his skin. The game's mesh has them only in its maps, but for the tufts that break his outline
coats = {}  # a part's name -> its locks, baked with it
ARMS = [((-0.68, 0.04, 1.64), (-1.12, 0, 1.24)), ((-1.12, 0, 1.24), (-1.2, 0.06, 1.75)), ((0.68, 0.04, 1.64), elbow), (elbow, wrist)]


def comb(p):  # which way the fur lies: back from his nose, along his arms, down his legs
	if p.z > 1.8 and abs(p.x) < 0.8:
		return p - V((0, -0.95, 2.42)) + V((0, 0.35, -0.12))
	if p.z > 1:
		a, b = min(((V(a), V(b)) for a, b in ARMS), key=lambda s: (p - s[0] - (s[1] - s[0]) * min(max((p - s[0]).dot(s[1] - s[0]) / (s[1] - s[0]).length_squared, 0), 1)).length)
		return b - a
	return V((0, 0, -1))


def full(p):  # how grown the fur is, 0 to 1: it thins out toward his eyes, mouth and nose, and there's none under the bracers
	if p.z < 1.8 or abs(p.x) > 0.8:
		hidden = p.z > 1.36 if p.x < -1.0 else p.x > 0.8 and (p - elbow).dot(wrist - elbow) > 0.3 * (wrist - elbow).length_squared
		return 0 if hidden else 1
	eye = min((p - V((s * 0.262, -0.36, 2.56))).length for s in (1, -1)) - EYE - 0.05
	return min(max(min(eye / 0.12, (p.y + 0.72) / 0.35, (shut(p) - 0.05) / 0.15 if CLOSED else (gape(p) - 1.3) / 1.2), 0), 1)


def roots(ob, apart, where, most):  # points all over it, this far apart: (point, the way out)
	me = ob.data
	me.calc_loop_triangles()
	tris = [([me.vertices[i].co.copy() for i in t.vertices], t.normal.copy()) for t in me.loop_triangles if where(me.vertices[t.vertices[0]].co)]
	got, near = [], {}
	for (a, b, c), out in rng.choices(tris, [(b - a).cross(c - a).length for (a, b, c), _ in tris], k=most):
		u, v = sorted((rng.random(), rng.random()))
		p = a * u + b * (v - u) + c * (1 - v)
		cell = tuple(int(x // apart) for x in p)
		if any((p - q).length < apart for i in (-1, 0, 1) for j in (-1, 0, 1) for k in (-1, 0, 1) for q in near.get((cell[0] + i, cell[1] + j, cell[2] + k), ())):
			continue
		near.setdefault(cell, []).append(p)
		got.append((p, out))
	return got


def lying(p, out, sway, comb=comb):  # a lock's way along the skin
	way = comb(p).normalized()
	way = (way - out * way.dot(out)).normalized()
	return (way + out.cross(way) * rng.uniform(-sway, sway)).normalized()


def grow(ob, where=lambda p: True, comb=comb, full=full):
	tree = BVHTree.FromPolygons([v.co for v in ob.data.vertices], [tuple(f.vertices) for f in ob.data.polygons])
	verts, faces, pale, spots = [], [], [], []  # spots: which locks are freckles
	for p, out in roots(ob, 0.025, lambda p: where(p) and full(p) > 0, 40000):
		way, k = lying(p, out, 0.22, comb), 0.3 + 0.7 * full(p)
		long = rng.uniform(0.12, 0.17) * k
		spot = p.z > 1.8 and p.y < 0 and any(math.hypot(p.x - f.x, p.z - f.z) < 0.013 for f in FRECKLES)
		if spot:
			long = 0.06
		if not full(p + way * long):
			continue
		side, n, tone = out.cross(way), len(verts), rng.uniform(0.0, 0.3)
		for u, w in ((0, 0.6), (0.35, 1), (0.7, 0.7), (1, 0)):
			skin_at, up, _, _ = tree.find_nearest(p + way * long * u)
			lift = (0.001 + 0.015 * u) * k
			row = [skin_at + up * (lift + 0.006 * k)] if w == 0 else [skin_at + side * 0.017 * w * e + up * (lift + 0.008 * k * (e == 0)) for e in (-1, 0, 1)]
			verts += row
			pale += [0 if spot else tone * (0.3 + u)] * len(row)
			spots += [0.8 * spot] * len(row)
		faces += [(n + j * 3 + k, n + j * 3 + k + 1, n + j * 3 + k + 4, n + j * 3 + k + 3) for j in (0, 1) for k in (0, 1)] + [(n + 6, n + 7, n + 9), (n + 7, n + 8, n + 9)]
	fur = add(ob.name + " coat", (verts, [f[::-1] for f in faces]), COAT, to=None, turned=False)
	assert sum(f.normal.dot(tree.find_nearest(f.center)[1]) > 0 for f in fur.data.polygons) > 0.98 * len(faces), "locks face out, or they bake black"
	fur.data.attributes.new("pale", "FLOAT", "POINT").data.foreach_set("value", pale)
	fur.data.attributes.new("freckle", "FLOAT", "POINT").data.foreach_set("value", spots)
	coats[ob.name] = fur
	print("locks on", ob.name, len(faces) // 6)


def tufts(spots):  # real ones, 9 triangles each: (part, where, how far apart, how long)
	verts, faces, pale = [], [], []
	for ob, where, apart, long in spots:
		for p, out in roots(ob, apart, where, 1500):
			way, r, n = lying(p, out, 0.25), apart * 0.5, len(verts)
			side, size = out.cross(way), long * rng.uniform(0.8, 1.2)
			for at, w in ((p - out * 0.03 - way * 0.02, 1), (p + way * size * 0.5 + out * size * 0.1, 0.8)):
				verts += [at - side * r * w, at + side * r * w, at + out * r * 0.7 * w]
			verts.append(p + way * size + out * size * 0.17)
			pale += [0.05] * 3 + [0.12] * 3 + [0.25]
			for i in range(3):
				j = (i + 1) % 3
				faces += [(n + i, n + j, n + 3 + j), (n + i, n + 3 + j, n + 3 + i), (n + 3 + i, n + 3 + j, n + 6)]
	ob = add("Tufts", (verts, faces), COAT, turned=False)
	ob.data.attributes.new("pale", "FLOAT", "POINT").data.foreach_set("value", pale)
	print("tufts", len(faces) // 9)


named = {ob.name: ob for ob in pieces["Body"]}
for name in ("Head", "Right arm", "Right forearm", "Left arm", "Left forearm", "Leg", "Leg.001"):
	grow(named[name])
grow(named["Torso"], lambda p: p.z < 0.85)
for name in ("Ear", "Ear.001"):  # out from its root, and shorter than on his head
	grow(named[name], comb=lambda p: p - V((math.copysign(0.4, p.x), 0.2, 2.5)), full=lambda p: 0.45 * behind(p))
tufts([(named["Head"], lambda p: abs(p.x) > 0.52 and 2.06 < p.z < 2.4 and p.y > -0.32, 0.085, 0.19),  # cheeks
	(named["Head"], lambda p: abs(p.x) < 0.17 and p.z > 2.8 and p.y > -0.25, 0.08, 0.2),  # crown
	(named["Head"], lambda p: p.y > 0.42 and 2.05 < p.z < 2.3, 0.12, 0.2),  # nape
	(named["Right arm"], lambda p: p.z < 1.25 and p.x < -0.95, 0.1, 0.16), (named["Left arm"], lambda p: p.z < 1.25 and p.y > 0.05 and full(p) > 0, 0.1, 0.16)])  # elbows

# --- the shawl: one cloth laid over his shoulders, on top of the armor (Rafa, 2026-12-26: it isn't to end in the chest)
def shawl():
	under = [(ob.data.vertices, ob.data.polygons) for ob in pieces["Body"] if ob.name.split(".")[0] in ("Torso", "Chest", "Yoke", "Placket", "Cloak", "Rivet")]
	under = [([v.co for v in vs], [tuple(f.vertices) for f in fs]) for vs, fs in under]
	under += [tube([(s * 0.4, 0.04, 1.66), (s * 0.68, 0.04, 1.64), (s * 0.93, 0.05, 1.44)], [0.25, 0.25, 0.2]) for s in (1, -1)]  # his upper arms alone: his raised forearm would catch it
	trees = [BVHTree.FromPolygons(v, f) for v, f in under]
	ACROSS, DOWN, MIDDLE = 144, 30, V((0, 0, 1.4))
	turn = [i * math.tau / ACROSS for i in range(ACROSS)]
	hem = [0.12 - 0.1 * max(math.cos(t - 0.12), 0) ** 3 + 0.02 * math.sin(5 * t + 1) for t in turn]  # how steeply up from MIDDLE it ends: lowest over his chest

	def way(i, j):
		t, up = turn[i], 1.0 + (hem[i] - 1.0) * j / DOWN
		return V((math.sin(t) * math.cos(up), -math.cos(t) * math.cos(up), math.sin(up)))
	far = np.array([[max(3 - hit[3] for tree in trees if (hit := tree.ray_cast(MIDDLE + way(i, j) * 3, -way(i, j)))[0]) for i in range(ACROSS)] for j in range(DOWN + 1)])
	loose = far.copy()
	for _ in range(40):  # it spans the hollows, and never sinks into what it lies on
		wide = np.pad(np.pad(loose, ((0, 0), (1, 1)), "wrap"), ((1, 1), (0, 0)), "edge")
		loose = np.maximum((wide[1:-1, :-2] + wide[1:-1, 2:] + wide[:-2, 1:-1] + wide[2:, 1:-1]) / 4, far)
	for _ in range(6):
		wide = np.pad(np.pad(loose, ((0, 0), (1, 1)), "wrap"), ((1, 1), (0, 0)), "edge")
		loose = (wide[1:-1, :-2] + wide[1:-1, 2:] + wide[:-2, 1:-1] + wide[2:, 1:-1]) / 4
	loose = np.maximum(loose, far) + 0.05
	for j in range(DOWN + 1):  # folds, hanging from shoulder to shoulder
		for i, t in enumerate(turn):
			v = j / DOWN
			loose[j, i] += 0.036 * v ** 0.5 * (1 + math.sin(v * 17 + 1.2 * math.sin(t) + 0.7 * math.sin(2 * t + 1))) + 0.012 * v * (1 + math.sin(t * 9 + v * 4))
	verts = [MIDDLE + way(i, j) * loose[j, i] for j in range(DOWN + 1) for i in range(ACROSS)]
	faces = [(j * ACROSS + i, j * ACROSS + (i + 1) % ACROSS, (j + 1) * ACROSS + (i + 1) % ACROSS, (j + 1) * ACROSS + i) for j in range(DOWN) for i in range(ACROSS)]
	add("Shawl", (verts, faces), CLOTH, HARD(0.055, 0.02))


shawl()
for ob in bpy.data.objects:
	ob.data.update()
wide = lambda low, high, skip=(): max(abs(v.co.x) for ob in pieces["Body"] if not ob.name.startswith(skip) for v in ob.data.vertices if low < v.co.z < high)
shoulders, hips = wide(1.5, 1.75, ("Left", "Right", "Tail", "Shoulder fur", "Shawl", "Tufts")), wide(0.4, 1.0, ("Left", "Right", "Tail", "Tufts"))  # armor and cloak and all, but not his arms, which make his shoulders wider still
print(f"shoulders {shoulders * 2:.2f} wide, hips {hips * 2:.2f}")
assert FAT or shoulders > hips * 1.1, "his shoulders are wider than his hips (Rafa)"


# --- pictures
def light(at, power, size, color, to=(0, 0, 1.7)):
	l = bpy.data.lights.new("Light", "AREA")
	l.energy, l.size, l.color = power, size, color
	ob = bpy.data.objects.new("Light", l)
	ob.location = at
	ob.rotation_euler = (V(to) - V(at)).to_track_quat("-Z", "Y").to_euler()
	scene.collection.objects.link(ob)
	stage.append(ob)


stage = []
light((3.2, -5, 6), 420, 2.2, (1, 0.93, 0.84))
light((-5, -4, 2.8), 130, 4, (0.72, 0.82, 1))
light((-3, 4.5, 5), 260, 2, (1, 0.86, 0.7))
light((4.5, 3, 3), 170, 2, (0.7, 0.8, 1))
scene.world = bpy.data.worlds.new("World")
scene.world.use_nodes = True
scene.world.node_tree.nodes["Background"].inputs[0].default_value = (0.03, 0.033, 0.04, 1)
scene.world.node_tree.nodes["Background"].inputs[1].default_value = 1.6
n, l = scene.world.node_tree.nodes, scene.world.node_tree.links  # green behind him (Rafa), but it doesn't light him green
green, seen, either = n.new("ShaderNodeBackground"), n.new("ShaderNodeLightPath"), n.new("ShaderNodeMixShader")
green.inputs[0].default_value = (0.045, 0.2, 0.06, 1)
l.new(seen.outputs["Is Camera Ray"], either.inputs[0])
l.new(n["Background"].outputs[0], either.inputs[1])
l.new(green.outputs[0], either.inputs[2])
l.new(either.outputs[0], next(x for x in n if x.type == "OUTPUT_WORLD").inputs[0])
ground = add("Floor", ([V((x, y, 0)) for x, y in ((-30, -30), (30, -30), (30, 30), (-30, 30))], [(0, 1, 2, 3)]), material("Floor", (52, 56, 64), 0.8, vary=0), to=None)
ground.is_shadow_catcher = True  # only his shadow shows on it, so the green runs on behind him
stage.append(ground)
scene.render.engine = "CYCLES"
prefs = bpy.context.preferences.addons["cycles"].preferences
for kind in ("OPTIX", "CUDA", "HIP", "ONEAPI"):
	try:
		prefs.compute_device_type = kind
	except TypeError:
		continue
	prefs.get_devices()
	if any(d.type == kind for d in prefs.devices):
		for d in prefs.devices:
			d.use = d.type == kind
		scene.cycles.device = "GPU"
		break
print("rendering on", scene.cycles.device)
scene.cycles.samples, scene.cycles.use_denoising = 48, True
scene.view_settings.view_transform = "Standard"
cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
scene.collection.objects.link(cam)
scene.camera = cam
stage.append(cam)


def shoot(file, yaw, size, lens, target=(0, 0, 1.75), far=11, high=0.35):  # yaw: how far the camera goes round him, toward his left
	at = V(target)
	cam.location = at + V((far * math.sin(yaw), -far * math.cos(yaw), high))
	cam.rotation_euler = (at - cam.location).to_track_quat("-Z", "Y").to_euler()
	cam.data.lens = lens
	scene.render.resolution_x, scene.render.resolution_y = size
	scene.render.filepath = file
	bpy.ops.render.render(write_still=True)


def pictures(hero, sheet):
	shoot(os.path.join(OUT, hero), -0.2, (1000, 1000), 92, (0.12, 0, 1.78))
	row = []
	for yaw in (0, math.pi / 2, math.pi, -math.pi / 2):
		file = os.path.join(bpy.app.tempdir, "view.png")
		shoot(file, yaw, (640, 720), 80, (0, 0.2, 1.75))
		img = bpy.data.images.load(file)
		row.append(np.array(img.pixels[:], dtype=np.float32).reshape(720, 640, 4))
		bpy.data.images.remove(img)
	img = bpy.data.images.new("Sheet", 640 * len(row), 720)
	img.pixels = np.concatenate(row, axis=1).ravel()
	img.filepath_raw, img.file_format = os.path.join(OUT, sheet), "PNG"
	img.save()


if not GAME:
	pictures("hero.png", "sheet.png")


# --- the game's: each piece's sculpt baked onto a light copy of itself
FINE = {"Eye": 2.4, "Head": 1.7, "Glint": 2, "Ear": 1.3, "Right arm": 1.3, "Left arm": 1.3, "Right forearm": 1.3, "Left forearm": 1.3, **{side + " hand" + part: 1.6 for side in ("Right", "Left") for part in ("", " finger", " thumb")}}  # these get this many times the map's detail, each way
PLENTY = {"Ear": 1.8, "Eye": 1.6, "Brow": 1.8, "Torso": 0.3, "Cloak": 0.7, "Shawl": 1.2, "Right hand finger": 1.3, "Left hand finger": 1.3}  # and these this share of the triangles


cast = {}  # Body, Axe or Shield -> its sculpt's parts, by number: name, and side (over 0: his left)


def bake(name, most, size, origin):
	# Every part is baked away from the others, set out in a row: where they overlap, one part's colors got onto the next
	sculpt = pieces[name]
	cast[name] = [(ob.name, sum((v.co for v in ob.data.vertices), V()).x) for ob in sculpt]
	area = [sum(f.area for f in ob.data.polygons) ** 0.5 * PLENTY.get(ob.name.split(".")[0], 1) for ob in sculpt]
	exact = [len(ob.data.polygons) if ob.name == "Tufts" else 0 for ob in sculpt]  # already as light as can be
	most -= sum(exact)
	area = [0 if n else a for a, n in zip(area, exact)]
	light, places, furs = [], [], []
	for i, (ob, a) in enumerate(zip(sculpt, area)):
		have = sum(len(f.vertices) - 2 for f in ob.data.polygons)
		low = ob.copy()
		low.data = ob.data.copy()
		scene.collection.objects.link(low)
		m = low.modifiers.new("Fewer", "DECIMATE")
		m.ratio = min(most * a / sum(area) / have, 1) if a else 1
		m.use_collapse_triangulate = True
		low.data = bpy.data.meshes.new_from_object(low.evaluated_get(bpy.context.evaluated_depsgraph_get()))
		low.modifiers.clear()
		k = FINE.get(ob.name.split(".")[0], 1)
		places.append((V((i * 12, 0, 0)), k))
		fur = [coats[ob.name]] if ob.name in coats else []
		furs += fur
		for it in [ob, low] + fur:
			it.data.transform(Matrix.Translation(places[-1][0]) @ Matrix.Scale(k, 4))
		low.data.attributes.new("part", "INT", "POINT").data.foreach_set("value", [i] * len(low.data.vertices))
		light.append(low)
	for group in (sculpt + furs, light):
		bpy.ops.object.select_all(action="DESELECT")
		for ob in group:
			ob.select_set(True)
		bpy.context.view_layer.objects.active = group[0]
		bpy.ops.object.join()
	high, low = sculpt[0], light[0]
	low.name = low.data.name = name
	low.data.materials.clear()
	low.data.validate()
	low.data.shade_smooth()
	have = len(low.data.polygons)
	assert have < 20000, (name, have, "is more than Roblox takes in one mesh")
	bpy.ops.object.select_all(action="DESELECT")
	low.select_set(True)
	bpy.context.view_layer.objects.active = low
	bpy.ops.object.mode_set(mode="EDIT")
	bpy.ops.mesh.select_all(action="SELECT")
	bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=0.002)
	bpy.ops.object.mode_set(mode="OBJECT")
	mat = bpy.data.materials.new(name)
	mat.use_nodes = True
	low.data.materials.append(mat)
	n, l = mat.node_tree.nodes, mat.node_tree.links
	b = next(x for x in n if x.type == "BSDF_PRINCIPLED")
	high.select_set(True)
	made = {}
	for kind, how in (("Color", "EMIT"), ("Metalness", "EMIT"), ("Roughness", "ROUGHNESS"), ("Normal", "NORMAL")):
		img = made[kind] = bpy.data.images.new(name + " " + kind, size, size)
		img.colorspace_settings.name = "sRGB" if kind == "Color" else "Non-Color"
		node = n.new("ShaderNodeTexImage")
		node.image, n.active = img, node
		if how == "EMIT":  # what it shines with is what is baked
			for m in high.data.materials:
				p = next(x for x in m.node_tree.nodes if x.type == "BSDF_PRINCIPLED")
				for x in list(p.inputs["Emission Color"].links):
					m.node_tree.links.remove(x)
				p.inputs["Emission Strength"].default_value = 1
				if kind == "Color":
					m.node_tree.links.new(p.inputs["Base Color"].links[0].from_socket, p.inputs["Emission Color"])
				else:
					p.inputs["Emission Color"].default_value = (*[p.inputs["Metallic"].default_value] * 3, 1)
		scene.cycles.samples = 4
		bpy.ops.object.bake(type=how, use_selected_to_active=True, cage_extrusion=0.045, max_ray_distance=0.2, margin=8)
		img.filepath_raw, img.file_format = os.path.join(OUT, f"{name} {kind}.png"), "PNG"
		img.save()
		img.pack()
	for kind, node in zip(made, [x for x in n if x.type == "TEX_IMAGE"]):
		if kind == "Normal":
			turn = n.new("ShaderNodeNormalMap")
			l.new(node.outputs[0], turn.inputs["Color"])
			l.new(turn.outputs[0], b.inputs["Normal"])
		else:
			l.new(node.outputs[0], b.inputs[{"Color": "Base Color", "Metalness": "Metallic"}.get(kind, kind)])
	bpy.data.objects.remove(high)
	part = low.data.attributes["part"]
	for v, p in zip(low.data.vertices, [x.value for x in part.data]):  # back where they belong
		v.co = (v.co - places[p][0]) / places[p][1] - V(origin)
	if not PARTS:
		low.data.attributes.remove(part)
	low.data.update()
	low.location = origin
	print("game", name, have, "triangles")
	return low


def split(made):  # cuts the light meshes into the game's parts (Roblox space: +X his right, he faces -Z, in studs)
	game = lambda p: V((-p[0], p[2], p[1])) * STUDS
	HEAD = ("Head", "Eye", "Glint", "Upper lid", "Lower lid", "Brow", "Ear", "Nose", "Tooth", "Tongue", "Gape")
	RIDES = {"Shin": "Shin", "Boot top": "BootTop", "Cuff": "BootTop", "Boot": "Foot", "Sole": "Foot", "Leg": "Leg"}

	def whose(name, x, at):  # which part of him a face is on
		plain, side = name.split(".")[0], "Left" if x > 0 else "Right"
		if name == "Tufts":
			return "Head" if at.z > 1.8 else ("Left" if at.x > 0 else "Right") + "Arm"
		if plain.startswith(("Right", "Left")):
			side, what = plain.split(" ")[:2]
			return side + ("Arm" if what == "arm" else "Forearm")
		return "Head" if plain in HEAD else "Tail" if plain == "Tail" else side + RIDES[plain] if plain in RIDES else "Body"

	bones = {"RightArm": ((-0.68, 0.04, 1.64), (-1.12, 0, 1.24)), "RightForearm": ((-1.12, 0, 1.24), (-1.2, 0.06, 1.98)), "LeftArm": ((0.68, 0.04, 1.64), elbow), "LeftForearm": (elbow, grip)}
	for s, side in ((1, "Left"), (-1, "Right")):  # LEG is the loop's last, his right
		a, b, c = ((-s * p.x, p.y, p.z) for p in LEG)
		bones |= {side + "Leg": (a, b), side + "Shin": (b, c)}
	out = []
	for whole in made:
		whole.name += " whole"  # its name goes to a part
		number = [x.value for x in whole.data.attributes["part"].data]
		if whole.name == "Body whole":
			owner = [whose(*cast["Body"][number[f.vertices[0]]], f.center) for f in whole.data.polygons]
		else:
			owner = [{"Axe whole": "Weapon", "Shield whole": "Shield"}[whole.name]] * len(whole.data.polygons)
		for piece in sorted(set(owner)):
			bm = bmesh.new()
			bm.from_mesh(whole.data)
			bm.faces.ensure_lookup_table()
			bmesh.ops.delete(bm, geom=[bm.faces[i] for i, o in enumerate(owner) if o != piece], context="FACES")
			at, turn = V(), Matrix.Identity(3)
			if piece in bones:  # its -Y goes down the bone
				at, end = map(game, bones[piece])
				y = (at - end).normalized()
				x = (V((1, 0, 0)) - y * y.x).normalized()
				turn = Matrix((x, y, x.cross(y))).transposed()
			for v in bm.verts:
				v.co = turn.transposed() @ (game(v.co + whole.location) - at)
			low, high = (V([f(v.co[i] for v in bm.verts) for i in range(3)]) for f in (min, max))
			mid = (low + high) / 2
			for v in bm.verts:
				v.co -= mid
			me = bpy.data.meshes.new(piece)
			bm.to_mesh(me)
			bm.free()
			me.materials.append(whole.data.materials[0])
			me.attributes.remove(me.attributes["part"])
			ob = bpy.data.objects.new(piece, me)
			scene.collection.objects.link(ob)
			row = {"piece": piece, "map": whole.name.split(" ")[0], "size": [*(high - low)], "at": [*(at + turn @ mid)], "turn": [[*r] for r in turn], "triangles": len(me.polygons)}
			if piece.endswith(("Arm", "Forearm", "Leg")):
				row["joint"] = [*-mid]
			out.append(row)
			# The 3D Importer turns an .obj half round: it's saved turned, to come in facing his front
			ob.matrix_world = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1))) @ Matrix.Rotation(math.pi, 4, "Y")
			bpy.ops.object.select_all(action="DESELECT")
			ob.select_set(True)
			bpy.ops.wm.obj_export(filepath=(file := os.path.join(OUT, f"{NAME}_{piece}.obj".replace(" ", "_"))), export_selected_objects=True, export_materials=False)
			named(file)
			ob.matrix_world = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1))) @ Matrix.Translation(row["at"]) @ turn.to_4x4()
		bpy.data.objects.remove(whole)
	assert len(out) == 17, [x["piece"] for x in out]
	for x in out:
		if x["piece"].endswith("Shin"):
			assert x["size"][1] > max(x["size"][0], x["size"][2]), "BugAnim finds a shin's ends along its longest side"
	aim = {"Weapon": (game(WAY), game(UP)), "Shield": (game(OUT_WAY), V((0, 1, 0)))}
	with open(os.path.join(OUT, "parts.json"), "w", encoding="utf8") as f:
		json.dump({"name": NAME, "parts": out, "aim": {k: [[*v.normalized()] for v in vs] for k, vs in aim.items()}}, f, indent="\t")
	bpy.ops.outliner.orphans_purge(do_recursive=True)
	bpy.context.preferences.filepaths.save_version = 0
	bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "parts.blend"), compress=True)
	print("parts", {x["piece"]: x["triangles"] for x in out})


if GAME:
	made = [bake("Body", 12500, 2048, (0, 0, 0)), bake("Axe", 1500, 1024, GRIP), bake("Shield", 1900, 1024, HUB)]
	total = sum(len(ob.data.polygons) for ob in made)
	assert total <= 15968, (total, "is more than the Bumblebee has (Rafa)")
	print("game total", total)
	scene.cycles.samples = 48
	pictures("game.png", "game-sheet.png")
	for ob in stage:
		bpy.data.objects.remove(ob)
	if PARTS:
		split(made)
		sys.exit()
	for ob in made:
		ob.data.transform(Matrix.Scale(STUDS, 4))
		ob.location *= STUDS
	bpy.ops.outliner.orphans_purge(do_recursive=True)
	bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "Mouse Axeman.glb"))
	bpy.context.preferences.filepaths.save_version = 0
	bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "Mouse Axeman.blend"), compress=True)
