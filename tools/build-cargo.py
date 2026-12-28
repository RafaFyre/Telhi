# Military supply cases and fuel drums (named Crate and Barrel) for the fetch quests: sizes 1, 2 and 3 (half an ant tall, one ant, two), and for sizes 1 and 2 an empty pallet,
# loaded pallets, tidy stacks, and toppled piles of 3, 5 and 8. Only Roblox blocks, wedges and cylinders: nothing to upload.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --python-exit-code 1 -P tools/build-cargo.py
#   ->  src/shared/Models/Cargo.rbxmx (a Model of each, its pivot on the ground under its middle), and pictures and Cargo.blend in assets/models/cargo/
# The parts nobody can see in a pallet, stack or pile are left out: take one crate away and the next may lack a detail there.
# Roblox space: y up. A pile is what Blender's physics leaves of a drop.
import math, os, random, sys
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
from mathutils import Matrix, Vector as V
from mathutils.bvhtree import BVHTree
import walkrig

OUT = os.path.join(walkrig.MODELS, "cargo")
ANT = 3.6  # studs, as in build-military-base.py
SIZES = {1: ANT / 2, 2: ANT, 3: ANT * 2}
# Which drops make the piles, one for each size: the ones with the most leaning, out of some hundreds tried. Change drop() and they need picking again.
PILES = {("Crate", 3): (18, 1093), ("Crate", 5): (49, 1014), ("Crate", 8): (4010, 5013), ("Barrel", 3): (2, 1060), ("Barrel", 5): (2, 1021), ("Barrel", 8): (3011, 4019)}
OLIVE, DEEP, STEEL, DARK = (98, 104, 70), (68, 74, 51), (56, 60, 67), (30, 32, 36)
YELLOW, PALE, GREY = (222, 172, 44), (208, 204, 184), (84, 89, 96)
C = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))  # Roblox (x, y, z) -> Blender (x, -z, y)
move = lambda x, y, z: Matrix.Translation((x, y, z))
turned = lambda degrees, axis="Y": Matrix.Rotation(math.radians(degrees), 4, axis)
UP = turned(90, "Z")  # a cylinder's length, its X, upright


def part(name, at, size, color, turn=None, kind="block", solid=False):
	return {"name": name, "kind": kind, "cf": move(*at) @ (turn or Matrix()), "size": V(size), "color": color, "solid": solid}


def placed(parts, at, shade=1.0):  # a copy of them there, a little lighter or darker
	return [p | {"cf": at @ p["cf"], "size": p["size"].copy(), "color": tuple(min(255, round(c * shade)) for c in p["color"])} for p in parts]


# --- one of each, its middle at the origin, drawn 1 stud tall
def crate(size):
	# Few pieces: a steel core, with slabs pushed right through it that leave only its corners showing. A slab shows on two sides, or all four.
	# Where two overlap, each has a depth of its own, or they'd flicker.
	out = [part("Core", (0, 0, 0), (0.94,) * 3, STEEL, solid=True)]
	if size < 3:  # steel up the four corners
		out += [part("Panel", (0, 0, 0), (0.955, 0.955, 0.76), OLIVE), part("Panel", (0, 0, 0), (0.76, 0.965, 0.965), OLIVE)]
	else:  # steel on the eight corners only
		out += [part("Panel", (0, 0, 0), at, OLIVE) for at in ((0.955, 0.955, 0.64), (0.96, 0.64, 0.96), (0.64, 0.965, 0.965))]
	out += [part("Top", (0, 0, 0), (0.68, 1, 0.68), DEEP), part("Seal", (0, 0.27, 0), (0.98, 0.035, 0.98), DARK),
		part("Stencil", (0, 0.03, 0), (0.34, 0.07, 0.993), PALE), part("Stencil", (0, -0.12, 0), (0.34, 0.06, 0.993), YELLOW)]
	out += [part("Latch", (x, 0.26, 0), (0.1, 0.15, 1), STEEL) for x in (0.25, -0.25)]
	if size > 1:
		out += [part("Handle", (0, 0.1, 0), (1, 0.07, 0.3), DARK), part("Plate", (0, -0.05, 0), (0.46, 0.34, 0.98), DEEP)]
	if size == 3:
		out += [p for at in (0.27, -0.27) for p in (part("Rib", (at, -0.1, 0), (0.05, 0.6, 0.976), DEEP), part("Rib", (0, -0.1, at), (0.976, 0.6, 0.05), DEEP))]
		out.append(part("Hazard", (0, 0.41, 0), (0.64, 0.09, 0.98), YELLOW))
		out += [part("Hazard", (x * 0.2, 0.41, 0), (0.1, 0.09, 0.993), DARK) for x in (-1, 0, 1)]
	return out


BELLY, END, WAIST = 0.74, 0.74, 0.17  # a drum's width over its rolling ribs and its rims, and how far from its middle the ribs are


def barrel(size):
	tube = lambda name, y, long, wide, color, solid=False: part(name, (0, y, 0), (long, wide, wide), color, UP, "cylinder", solid)
	skin = BELLY - 0.05
	out = [tube("Drum", 0, 0.96, skin, OLIVE, True), tube("Band", 0, 0.12, skin + 0.008, YELLOW)]
	for a in (1, -1):
		out += [tube("Rib", a * WAIST, 0.045, BELLY, DEEP), tube("Rim", a * 0.48, 0.034, END, STEEL)]
	if size > 1:
		out.append(tube("Lid", 0, 1, END - 0.08, DEEP))  # right through: both ends
		for wide, color, deep in (0.17, YELLOW, 0), (0.1, DARK, 0.008):  # a hazard diamond, right through: front and back
			out.append(part("Placard", (0, 0.325, 0), (wide, wide, skin + 0.016 + deep), color, turned(45, "Z")))
	if size == 3:
		out.append(tube("Band", -0.325, 0.06, skin + 0.008, PALE))
	return out


KINDS = {"Crate": crate, "Barrel": barrel}
goods = {}
for kind, make in KINDS.items():
	for size, tall in SIZES.items():
		goods[kind, size] = make(size)
		for p in goods[kind, size]:
			p["cf"].translation *= tall
			p["size"] *= tall
shade = lambda i: 1 + 0.07 * math.sin(i * 2.4)
models = {f"{kind}{size}": placed(parts, move(0, SIZES[size] / 2, 0)) for (kind, size), parts in goods.items()}


# --- pallets: goods two by two and two high, strapped down
DECK = 0.2  # a pallet's height, to its goods' size


def pallet(s):
	long = 2.12 * s
	return [part("Bearer", (i * long * 0.44, 0.075 * s, 0), (0.12 * long, 0.15 * s, long), STEEL) for i in (-1, 0, 1)] + [
		part("Deck", (0, 0.175 * s, (i - 1.5) * long * 0.2585), (long, 0.05 * s, 0.2245 * long), GREY, solid=True) for i in range(4)]


def straps(s, wide, deep, low, top, places, through):  # over the load and down both sides. through: one slab right through it, where that can't be seen
	t, out = 0.03 * s, []
	for x in places:
		if through:
			out.append(part("Strap", (x, (low + top + t) / 2, 0), (wide, top + t - low, deep + 2 * t), DARK))
		else:
			out += [part("Strap", (x, (low + top) / 2, f * (deep / 2 + t / 2)), (wide, top - low, t), DARK) for f in (1, -1)]
			out.append(part("Strap", (x, top + t / 2, 0), (wide, t, deep + 2 * t), DARK))
		out.append(part("Buckle", (x, low + (top - low) * 0.3, -deep / 2 - t), (wide * 1.4, wide * 1.4, t), STEEL))
	return out


for size in (1, 2):
	s = SIZES[size]
	models[f"Pallet{size}"] = pallet(s)
	load, step = pallet(s), 1.02 * s
	for i in range(8):
		x, y, z = i % 2 - 0.5, i // 4, i // 2 % 2 - 0.5
		load += placed(goods["Crate", size], move(x * step, (DECK + 0.5 + y) * s, z * step), shade(i))
	models[f"CratePallet{size}"] = load + straps(s, 0.12 * s, step + s, 0.15 * s, (DECK + 2) * s, (-step / 2, step / 2), True)
	load, sheet = pallet(s), 0.05 * s
	for i in range(8):
		x, y, z = i % 2 - 0.5, i // 4, i // 2 % 2 - 0.5
		load += placed(goods["Barrel", size], move(x * s, (DECK + 0.5) * s + y * (s + sheet), z * s) @ turned(17 * i), shade(i))
	for y in (DECK * s + s, DECK * s + 2 * s + sheet):  # a board over each layer
		load.append(part("Sheet", (0, y + sheet / 2, 0), (1.9 * s, sheet, 1.9 * s), GREY, solid=True))
	models[f"BarrelPallet{size}"] = load + straps(s, 0.12 * s, 1.9 * s, 0.15 * s, (DECK + 2) * s + 2 * sheet, (-0.5 * s, 0.5 * s), False)

	# --- tidy stacks: three, two, one. The barrels lie on their sides, held by chocks
	for kind, wide, high, turn in ("Crate", 1.02, 1, Matrix()), ("Barrel", BELLY, BELLY * math.sqrt(3) / 2, turned(90, "X")):
		rows = [(row, k) for row in range(3) for k in range(3 - row)]
		first = 0.5 if kind == "Crate" else BELLY / 2
		stack = []
		for i, (row, k) in enumerate(rows):
			stack += placed(goods[kind, size], move((k - (2 - row) / 2) * wide * s, (first + row * high) * s, 0) @ turn, shade(i))
		if kind == "Barrel":
			for a in (1, -1):
				for z in (WAIST, -WAIST):  # a wedge under each hoop, its tall end outward
					stack.append(part("Chock", (a * (wide + 0.33) * s, 0.09 * s, z * s), (0.1 * s, 0.18 * s, 0.3 * s), YELLOW, turned(90 * a), "wedge"))
		models[f"{kind}Stack{size}"] = stack


# --- piles
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


def lean(kind, m):  # degrees off lying flat or standing straight
	ups = [abs(m[1][i]) for i in ((0, 1, 2) if kind == "Crate" else (1,))]
	off = math.degrees(math.acos(min(1, max(ups))))
	return min(off, 90 - off) if kind == "Barrel" else off


def corners(kind):  # what the physics feels of one, 1 stud tall
	if kind == "Crate":
		return [V((x, y, z)) for x in (-0.5, 0.5) for y in (-0.5, 0.5) for z in (-0.5, 0.5)]
	return [V((w / 2 * math.cos(a * math.pi / 12), y, w / 2 * math.sin(a * math.pi / 12))) for y, w in ((-0.5, END), (-WAIST, BELLY), (WAIST, BELLY), (0.5, END)) for a in range(24)]


def drop(kind, n, seed, frames=300):  # n of them, 1 stud tall, dropped in a heap: where each comes to rest, or None if they're still moving
	rng, hull = random.Random(seed), corners(kind)
	for ob in list(bpy.data.objects):
		bpy.data.objects.remove(ob)
	if scene.rigidbody_world:
		bpy.ops.rigidbody.world_remove()
	bpy.ops.rigidbody.world_add()
	world = scene.rigidbody_world
	world.substeps_per_frame, world.solver_iterations = 20, 40
	world.point_cache.frame_end = frames

	def body(name, verts, faces, matrix, kind_, shape):
		me = bpy.data.meshes.new(name)
		me.from_pydata([C @ v for v in verts], [], faces)
		ob = bpy.data.objects.new(name, me)
		scene.collection.objects.link(ob)
		ob.matrix_world = matrix
		bpy.context.view_layer.objects.active = ob
		bpy.ops.object.select_all(action="DESELECT")
		ob.select_set(True)
		bpy.ops.rigidbody.object_add(type=kind_)
		r = ob.rigid_body
		r.collision_shape, r.friction, r.restitution, r.use_margin, r.collision_margin = shape, 1.5, 0, True, 0.0
		r.linear_damping, r.angular_damping = 0.9, 0.9  # slow falls, and barrels that soon stop rolling
		return ob

	cube = [V((x, y, z)) for x in (-20, 20) for y in (-1, 1) for z in (-20, 20)]
	body("Floor", cube, [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)], move(0, 0, -1), "PASSIVE", "BOX")
	obs = []
	base = max(1, n // 4)
	for i in range(n):
		if i < base:  # some stand in the middle
			a = math.tau * i / base + rng.uniform(-0.3, 0.3)
			at = turned(math.degrees(a)) @ move(0 if base == 1 else 0.55, 0.51, 0) @ turned(rng.uniform(-20, 20))
		elif i < 2 * base:  # as many are tipped against them
			a = math.tau * (i + 0.5) / base + rng.uniform(-0.5, 0.5)
			at = turned(math.degrees(a)) @ move(rng.uniform(1, 1.35) + (0 if base == 1 else 0.3), 0, 0) @ turned(rng.uniform(15, 45), "Z") @ turned(rng.uniform(-30, 30))
			at = move(0, 0.02 - min((at @ v).y for v in hull), 0) @ at
		else:  # and the rest drop on top
			a, r = rng.uniform(0, math.tau), rng.uniform(0.1, 0.6)
			at = move(r * math.cos(a), 1.9 + 1.2 * (i - 2 * base), r * math.sin(a)) @ turned(rng.uniform(0, 360)) @ turned(rng.uniform(10, 40) + (60 if kind == "Barrel" and rng.random() < 0.5 else 0), "X")
		obs.append(body("Item", hull, [], C @ at @ C.inverted(), "ACTIVE", "CONVEX_HULL"))
	rest = {}
	for f in range(1, frames + 1):
		scene.frame_set(f)
		if f in (frames - 25, frames):
			deps = bpy.context.evaluated_depsgraph_get()
			rest[f] = [C.inverted() @ o.evaluated_get(deps).matrix_world @ C for o in obs]
	was, now = rest[frames - 25], rest[frames]
	return now if all((a.translation - b.translation).length < 0.01 for a, b in zip(was, now)) else None


for (kind, n), seeds in PILES.items():
	for size, seed in zip((1, 2), seeds):
		rest = drop(kind, n, seed)
		assert rest, (kind, n, seed, "still moving")
		leaning = sum(lean(kind, m) > 7 for m in rest)
		assert leaning >= max(1, n // 4), (kind, n, seed, "nothing leans")
		mid, low = sum((m.translation for m in rest), V()) / n, min((m @ v).y for m in rest for v in corners(kind))
		heap = []
		for i, m in enumerate(rest):
			at = m.to_quaternion().to_matrix().to_4x4()
			at.translation = (m.translation - V((mid.x, low, mid.z))) * SIZES[size]
			heap += placed(goods[kind, size], at, shade(i))
		models[f"{kind}Pile{size}_{n}"] = heap
		print(f"{kind}Pile{size}_{n}:", leaning, "leaning")

# --- what can't be seen from outside goes, but for what's solid
h, ROUND = 0.5, 24
ring = lambda x: [(x, h * math.cos(math.tau * i / ROUND), h * math.sin(math.tau * i / ROUND)) for i in range(ROUND)]
SHAPES = {
	"block": ([(x, y, z) for x in (-h, h) for y in (-h, h) for z in (-h, h)], [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]),
	"wedge": ([(-h, -h, -h), (h, -h, -h), (-h, -h, h), (h, -h, h), (-h, h, h), (h, h, h)], [(0, 1, 3, 2), (2, 3, 5, 4), (0, 4, 5, 1), (0, 2, 4), (1, 5, 3)]),  # upright at +Z, as Roblox's
	"cylinder": (ring(-h) + ring(h), [tuple(range(ROUND))[::-1], tuple(range(ROUND, 2 * ROUND))] + [(i, (i + 1) % ROUND, ROUND + (i + 1) % ROUND, ROUND + i) for i in range(ROUND)]),
}


def seen(own):  # how many rays from all round, a little from below to straight down, land on each part first
	verts, faces, whose = [], [], []
	for i, p in enumerate(own):
		at, (vs, fs) = p["cf"] @ Matrix.Diagonal((*p["size"], 1)), SHAPES[p["kind"]]
		faces += [[k + len(verts) for k in f] for f in fs]
		whose += [i] * len(fs)
		verts += [at @ V(v) for v in vs]
	tree, hits = BVHTree.FromPolygons(verts, faces), [0] * len(own)
	low, high = (V([g(v[k] for v in verts) for k in range(3)]) for g in (min, max))
	mid, r = (low + high) / 2, (high - low).length / 2
	for d in range(48):  # directions, spread evenly
		y = -0.1 + 1.09 * (d + 0.5) / 48
		way = V((math.sqrt(1 - y * y) * math.cos(d * 2.39996), y, math.sqrt(1 - y * y) * math.sin(d * 2.39996)))
		a = way.orthogonal().normalized()
		b = way.cross(a)
		for u in range(RAYS):
			for v in range(RAYS):
				hit = tree.ray_cast(mid + way * (r + 1) + (a * (u + 0.5 - RAYS / 2) + b * (v + 0.5 - RAYS / 2)) * (2 * r / RAYS), -way)[2]
				if hit is not None:
					hits[whose[hit]] += 1
	return hits


RAYS = 44
for name, own in models.items():
	if name[:-1] not in KINDS:
		models[name] = [p for p, n in zip(own, seen(own)) if p["solid"] or n > 2]

# --- checks
def reach(p):  # how far up and down it goes from its middle
	up, half = [abs(v) for v in p["cf"][1][:3]], p["size"] / 2
	return up[0] * half.x + (half.y * math.sqrt(max(0, 1 - up[0] ** 2)) if p["kind"] == "cylinder" else up[1] * half.y + up[2] * half.z)


for name, own in models.items():
	low, high = (g(p["cf"][1][3] + k * reach(p) for p in own) for g, k in ((min, -1), (max, 1)))
	assert all(abs(p["cf"].to_3x3().determinant() - 1) < 1e-3 for p in own), (name, "a rotation, never mirrored")
	assert abs(low) < 0.1, (name, "off the ground", low)
	if name[:-1] in KINDS:
		assert abs(high - SIZES[int(name[-1])]) < 0.03, (name, "tall", high)
	print(f"{name}: {len(own)} parts, {high:.1f} studs tall")

# --- the .rbxmx
numbers = lambda m: "".join(f"<{t}>{m[i][3]:.5f}</{t}>" for i, t in enumerate("XYZ")) + "".join(f"<R{i}{j}>{m[i][j]:.7f}</R{i}{j}>" for i in range(3) for j in range(3))


def xml(p):
	c, solid, wedge = p["color"], str(p["solid"]).lower(), p["kind"] == "wedge"
	size = "".join(f"<{t}>{v:.5f}</{t}>" for t, v in zip("XYZ", p["size"]))
	shape = "" if wedge else f'<token name="shape">{2 if p["kind"] == "cylinder" else 1}</token>'
	return (f'<Item class="{"WedgePart" if wedge else "Part"}"><Properties><string name="Name">{p["name"]}</string><bool name="Anchored">true</bool>'
		f'<bool name="CanCollide">{solid}</bool><bool name="CanQuery">{solid}</bool><bool name="CanTouch">false</bool><bool name="CastShadow">{solid}</bool><CoordinateFrame name="CFrame">{numbers(p["cf"])}</CoordinateFrame>'
		f'<Color3uint8 name="Color3uint8">{0xFF000000 | c[0] << 16 | c[1] << 8 | c[2]}</Color3uint8><token name="Material">816</token>'  # Concrete: SmoothPlastic and Metal shine, CorrodedMetal is too rusty
		f'<token name="TopSurface">0</token><token name="BottomSurface">0</token>{shape}<Vector3 name="size">{size}</Vector3></Properties></Item>\n')


pivot = f'<OptionalCoordinateFrame name="WorldPivotData"><CFrame>{numbers(Matrix())}</CFrame></OptionalCoordinateFrame>'
with open(os.path.join(walkrig.ROOT, "src", "shared", "Models", "Cargo.rbxmx"), "w", encoding="utf8") as f:
	f.write('<roblox version="4">\n<Item class="Folder"><Properties><string name="Name">Cargo</string></Properties>\n'
		+ "".join(f'<Item class="Model"><Properties><string name="Name">{name}</string>{pivot}</Properties>\n' + "".join(map(xml, own)) + "</Item>\n" for name, own in models.items())
		+ "</Item>\n</roblox>\n")

# --- the pictures, with an ant for size
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
linear = lambda c: tuple(v / 255 / 12.92 if v <= 10 else ((v / 255 + 0.055) / 1.055) ** 2.4 for v in c)


def material(color):
	m = bpy.data.materials.get(str(color))
	if not m:
		m = bpy.data.materials.new(str(color))
		m.use_nodes = True
		n = m.node_tree.nodes["Principled BSDF"].inputs
		n["Base Color"].default_value, n["Roughness"].default_value = (*linear(color), 1), 0.8
	return m


bpy.ops.mesh.primitive_uv_sphere_add(radius=0.5, segments=16, ring_count=8)
sphere = bpy.context.active_object
SHAPES["ball"] = ([tuple(v.co) for v in sphere.data.vertices], [tuple(p.vertices) for p in sphere.data.polygons])
bpy.data.objects.remove(sphere)
ant = walkrig.Rig(os.path.join(walkrig.ROOT, "src", "shared", "Models", "Bugs", "Ant.rbxmx")).parts
bottom = lambda p, k: p["cf"][1][3] + k * sum(abs(p["cf"][1][j]) * p["size"][j] / 2 for j in range(3))
floor = min(bottom(p, -1) for p in ant)
print("the ant's head top:", round(max(bottom(p, 1) for p in ant if p["name"] == "Head") - floor, 2), "studs, all of it:", round(max(bottom(p, 1) for p in ant) - floor, 2))
models["Ant"] = placed(ant, move(0, -floor, 0) @ turned(20))


def show(name, x, z):
	obs = []
	for p in models[name]:
		verts, faces = walkrig.load_obj(p["mesh"]) if p["kind"] == "mesh" else SHAPES[p["kind"]]
		me = bpy.data.meshes.new(name)
		me.from_pydata(verts, [], faces)
		if p["kind"] not in ("block", "wedge"):
			me.shade_smooth()
			me.set_sharp_from_angle(angle=0.9)
		me.materials.append(material(p["color"]))
		ob = bpy.data.objects.new(name, me)
		scene.collection.objects.link(ob)
		ob.matrix_world = C @ move(x, 0, z) @ p["cf"] @ Matrix.Diagonal((*p["size"], 1))
		obs.append(ob)
	return obs


PICTURES = {  # name: (model, x, z), each seen from in front (-Z), left to right
	"sizes": [("Crate1", 14, 0), ("Crate2", 10, 0), ("Crate3", 3.5, 0), ("Ant", -2.5, 0), ("Barrel3", -8, 0), ("Barrel2", -13.5, 0), ("Barrel1", -17, 0)],
	"pallets-stacks-1": [("Pallet1", 14, 0), ("CratePallet1", 9, 0), ("BarrelPallet1", 4, 0), ("Ant", 0, 0), ("CrateStack1", -5, 0), ("BarrelStack1", -11.5, 0)],
	"pallets-stacks-2": [("Pallet2", 28, 0), ("CratePallet2", 18, 0), ("BarrelPallet2", 8, 0), ("Ant", 1, 0), ("CrateStack2", -8, 0), ("BarrelStack2", -20, 0)],
	"piles-1": [("CratePile1_3", 9, -4), ("CratePile1_5", 0, -4), ("CratePile1_8", -9, -4), ("Ant", 4.5, -4), ("BarrelPile1_3", 9, 5), ("BarrelPile1_5", 0, 5), ("BarrelPile1_8", -9, 5)],
	"piles-2": [("CratePile2_3", 18, -8), ("CratePile2_5", 0, -8), ("CratePile2_8", -18, -8), ("Ant", 9, -8), ("BarrelPile2_3", 18, 10), ("BarrelPile2_5", 0, 10), ("BarrelPile2_8", -18, 10)],
}
shown = {pic: [ob for row in rows for ob in show(*row)] for pic, rows in PICTURES.items()}
me = bpy.data.meshes.new("Ground")
me.from_pydata([(-400, -400, 0), (400, -400, 0), (400, 400, 0), (-400, 400, 0)], [], [(0, 1, 2, 3)])
me.materials.append(material((150, 142, 122)))
scene.collection.objects.link(bpy.data.objects.new("Ground", me))
scene.render.engine = "CYCLES"
scene.cycles.samples, scene.cycles.use_denoising = 16, True
scene.view_settings.view_transform = "Standard"
scene.world = bpy.data.worlds.new("Sky")
scene.world.use_nodes = True
scene.world.node_tree.nodes["Background"].inputs[0].default_value = (0.5, 0.58, 0.68, 1)
sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
sun.data.energy, sun.data.angle = 2.6, 0.03
cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
cam.data.lens, cam.data.clip_end = 60, 1000
for ob in (sun, cam):
	scene.collection.objects.link(ob)
scene.camera = cam
scene.render.resolution_x, scene.render.resolution_y = 1400, 700
look = lambda ob, way: setattr(ob, "rotation_euler", way.to_track_quat("-Z", "Y").to_euler())
look(sun, C.to_3x3() @ V((-0.5, -1, 0.7)))
os.makedirs(OUT, exist_ok=True)
for pic, rows in PICTURES.items():
	for of, obs in shown.items():
		for ob in obs:
			ob.hide_render = ob.hide_viewport = of != pic
	xs = [x for _, x, _ in rows]
	mid, wide = V(((max(xs) + min(xs)) / 2, 1.5, 0)), (max(xs) - min(xs)) + (8 if pic.endswith("1") or pic == "sizes" else 14)
	eye = mid + V((0, 0.62, -1)).normalized() * wide * (2.0 if "piles" in pic else 1.75)
	cam.location = C @ eye
	look(cam, C.to_3x3() @ (mid - eye))
	scene.render.filepath = os.path.join(OUT, pic + ".png")
	bpy.ops.render.render(write_still=True)
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "Cargo.blend"), compress=True)
print("built the cargo ->", OUT)
