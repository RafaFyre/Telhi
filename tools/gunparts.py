# What tools/build-guns.py and tools/build-gun-chart.py share: the pieces guns are made of, their black, the lights and the camera.
# Sizes are centimetres of a real gun (x ahead, z up, the top of the grip at 0), made chunky as each piece is built: LONG and WIDE.
import math

import bmesh
import bpy
from mathutils import Vector

LONG, WIDE = 0.7, 1.45  # chunky: how much shorter than a real gun, and how much wider its flat pieces (start sets them)
BARREL = 2  # times as thick as a real one: Rafa's call. Every barrel goes through it.
COLORS = {
	"steel": (0.055, 0.06, 0.07), "dark": (0.012, 0.012, 0.015), "bare": (0.30, 0.31, 0.33), "olive": (0.10, 0.115, 0.06),
	"brown": (0.085, 0.045, 0.025), "amber": (0.85, 0.36, 0.03), "brass": (0.72, 0.46, 0.13), "lens": (0.6, 0.05, 0.03),
	"sand": (0.33, 0.23, 0.11), "wood": (0.24, 0.095, 0.03), "slate": (0.10, 0.15, 0.20), "tape": (0.42, 0.40, 0.34), "rust": (0.27, 0.10, 0.045),
}
gun = None
DETAIL = 1000  # the most triangles a weapon may have (build-guns.py): at 500 and 250 edges stay sharp and round things have fewer sides
BEVELLED = False  # at 500, this one has room for its plates' bevels
cuts = ()


def at(x):
	"""Where a real gun's x lands on the chunky one. cuts: (x, how much body is let in there), ahead of the grip or behind it."""
	return x * LONG + sum(more for cut, more in cuts if x > cut > 0) - sum(more for cut, more in cuts if x < cut < 0)


def finish(ob, color, bevel):
	ob.data.materials.append(bpy.data.materials[color])
	ob.name = f"{gun.name} {color}"
	ob.parent = gun
	if bevel and (DETAIL == 1000 or BEVELLED and not ob.data.name.startswith("Cone")):
		m = ob.modifiers.new("Bevel", "BEVEL")
		m.width, m.segments, m.limit_method, m.angle_limit = bevel * 1.5, 1, "ANGLE", math.radians(35)
	return ob


def plate(points, wide, color, bevel=0.35, y=0.0):
	"""A side outline [(x, z)], `wide` across, its middle at y."""
	return _plate([(at(x), z) for x, z in points], wide * WIDE, color, bevel, y * WIDE)


def _plate(points, wide, color, bevel, y=0.0):  # as given, not made chunky
	area = sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(points, points[1:] + points[:1]))
	points = points if area > 0 else points[::-1]
	n = len(points)
	verts = [(x, y - wide / 2, z) for x, z in points] + [(x, y + wide / 2, z) for x, z in points]
	faces = [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))]
	faces += [(i, i + n, (i + 1) % n + n, (i + 1) % n) for i in range(n)]
	me = bpy.data.meshes.new("plate")
	me.from_pydata(verts, [], faces)
	ob = bpy.data.objects.new("plate", me)
	bpy.context.collection.objects.link(ob)
	return finish(ob, color, bevel)


def box(x0, x1, z0, z1, wide, color, bevel=0.25, y=0.0):
	return plate([(x0, z0), (x1, z0), (x1, z1), (x0, z1)], wide, color, bevel, y)


def rod(a, b, r, color, sides=20, bevel=0.2, tip=None):  # tip: how thick its far end is, if not the same
	if DETAIL < 1000:
		big = max(r, tip or 0) >= 5
		sides = min(sides, (8 if big else 6) if DETAIL == 500 else 6 if big else 5)
	a, b = (Vector((at(p[0]), p[1] * WIDE, p[2])) for p in (a, b))
	bpy.ops.mesh.primitive_cone_add(vertices=sides, radius1=r, radius2=r if tip is None else tip, depth=(b - a).length, location=(a + b) / 2)
	ob = bpy.context.object
	ob.rotation_euler = (b - a).to_track_quat("Z", "Y").to_euler()
	if sides > 8:
		for f in ob.data.polygons:
			f.use_smooth = len(f.vertices) == 4
	return finish(ob, color, bevel)


def bar(path, thick, wide, color, bevel=0.3, y=0.0):
	"""A strip `thick` across along a path in the side view: magazines, handles, trigger guards."""
	path = [(at(x), z) for x, z in path]
	left, right = [], []
	for i, p in enumerate(path):
		a, b = Vector(path[max(i - 1, 0)]), Vector(path[min(i + 1, len(path) - 1)])
		d = (b - a).normalized()
		off = Vector((-d.y, d.x)) * thick / 2
		left.append(tuple(Vector(p) + off))
		right.append(tuple(Vector(p) - off))
	return strip(left, right, wide * WIDE, color, bevel, y * WIDE)


def strip(left, right, wide, color, bevel=0.3, y=0.0):
	"""A band between two lines of as many points, (x, z) as given. Its sides are a quad for each step: one big face that bends
	round a hole gets filled in across it."""
	n = len(left)
	verts = [(x, side, z) for side in (y - wide / 2, y + wide / 2) for line in (left, right) for x, z in line]
	a, b, c, d = 0, n, 2 * n, 3 * n  # near left, near right, far left, far right
	faces = [(a, b, d, c), (b - 1, d - 1, 4 * n - 1, c - 1)]
	for i in range(n - 1):
		j = i + 1
		faces += [(a + i, a + j, b + j, b + i), (c + i, d + i, d + j, c + j), (a + i, c + i, c + j, a + j), (b + i, b + j, d + j, d + i)]
	faces[1] = (n - 1, 3 * n - 1, 4 * n - 1, 2 * n - 1)
	me = bpy.data.meshes.new("strip")
	me.from_pydata(verts, [], faces)
	bm = bmesh.new()
	bm.from_mesh(me)
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
	bm.to_mesh(me)
	bm.free()
	ob = bpy.data.objects.new("strip", me)
	bpy.context.collection.objects.link(ob)
	return finish(ob, color, bevel)


def top_handle(x0, z0, x1, z1, h, color):
	"""A carry handle from the body's top at x0 (z0 high there) to its top at x1. Its feet widen into the body."""
	a, b, top = at(x0), at(x1), max(z0, z1) + h
	outer = [(a - 3.4, z0 - 1.2), (a - 2, z0 + 0.3), (a - 0.4, z0 + 1.6), (a + 1.6, top - 1.2), (a + 3.4, top)]
	inner = [(a + 4.6, z0 - 1.2), (a + 3.4, z0 + 0.3), (a + 2.6, z0 + 1.6), (a + 3.7, top - 2.9), (a + 4.5, top - 2.3)]
	outer += [(b - 3.4, top), (b - 1.6, top - 1.2), (b + 0.4, z1 + 1.6), (b + 2, z1 + 0.3), (b + 3.4, z1 - 1.2)]
	inner += [(b - 4.5, top - 2.3), (b - 3.7, top - 2.9), (b - 2.6, z1 + 1.6), (b - 3.4, z1 + 0.3), (b - 4.6, z1 - 1.2)]
	return strip(outer, inner, 3.6, color, 0.4)


def barrel(x0, x1, z, real):
	"""A barrel `real` thick in life, bored out. No muzzle on the end: Rafa's call."""
	r = real / 2 * BARREL
	rod((x0, 0, z), (x1, 0, z), r, "bare", 24)
	rod((x1 - 0.5, 0, z), (x1 + 0.05, 0, z), r * 0.65, "dark", 24, 0)


def rail(x0, x1, z, wide=2.4):
	box(x0, x1, z - 0.2, z + 0.45, wide * 0.8, "steel", 0)
	a, b = at(x0), at(x1)
	n = round((b - a) / 3.1)
	for i in range(n):
		x = a + (b - a) * (i + 0.2) / n
		_plate([(x, z + 0.4), (x + 1.8, z + 0.4), (x + 1.8, z + 1.4), (x, z + 1.4)], wide * WIDE, "steel", 0)


def trigger(x0, x1, z):
	bar([(x0, z), (x0 + 0.6, z - 3.2), (x1 - 0.6, z - 3.2), (x1, z)], 1.1, 1.7, "steel", 0.15)
	bar([(x0 + 3, z), (x0 + 3.4, z - 1.2), (x0 + 4, z - 2.4)], 0.9, 0.9, "bare", 0.1)


def grip(color):
	_plate([(-7, 0.8), (0, 0.8), (-1, -4), (-3.6, -10.8), (-10, -9.8), (-7.8, -3.5)], 5, color, 0.8)


def start(name, *let_in, chunk=(0.7, 1.45)):
	"""let_in: its body is longer by these, a fifth of the whole gun together (Rafa's call)."""
	global gun, cuts, LONG, WIDE
	cuts, (LONG, WIDE) = let_in, chunk
	gun = bpy.data.objects.new(name, None)
	bpy.context.collection.objects.link(gun)


def camera(at, look, wide, path, size):  # path: the whole of it
	scene = bpy.context.scene
	cam = scene.camera
	cam.location = at
	cam.rotation_euler = (Vector(look) - Vector(at)).to_track_quat("-Z", "Y").to_euler()
	cam.data.ortho_scale = wide
	scene.render.resolution_x, scene.render.resolution_y = size
	scene.render.filepath = path
	bpy.ops.render.render(write_still=True)


def stage():
	"""An empty scene with the colors, lights and camera."""
	bpy.ops.wm.read_factory_settings(use_empty=True)
	for name, c in COLORS.items():
		c = [0.0005 if name == "dark" else 0.011 + 0.04 * sum(c) / 3] * 3  # all black (Rafa's call): holes and vents blackest, lighter colors a touch lighter, so the pieces still show
		m = bpy.data.materials.new(name)
		m.use_nodes = True
		b = m.node_tree.nodes["Principled BSDF"]
		b.inputs["Base Color"].default_value = (*c, 1)
		b.inputs["Roughness"].default_value = 0.9 if name == "dark" else 0.45
	scene = bpy.context.scene
	scene.render.engine = "BLENDER_EEVEE"
	scene.view_settings.view_transform = "Standard"
	scene.world = bpy.data.worlds.new("World")
	scene.world.use_nodes = True
	scene.world.node_tree.nodes["Background"].inputs[0].default_value = (0.36, 0.39, 0.44, 1)
	for rot, power in (((50, 0, 25), 2.6), ((60, 0, -130), 1.4), ((100, 0, 10), 0.5)):
		sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
		sun.data.energy = power
		sun.rotation_euler = [math.radians(a) for a in rot]
		scene.collection.objects.link(sun)
	cam = bpy.data.objects.new("Camera", bpy.data.cameras.new("Camera"))
	cam.data.type, cam.data.clip_end = "ORTHO", 2000
	scene.collection.objects.link(cam)
	scene.camera = cam
