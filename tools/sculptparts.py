# What the sculpt scripts share (sculpt-mouse-axeman.py, sculpt-spider-king.py): materials, shapes, and the studio their pictures are taken in.
# Call bpy.ops.wm.read_factory_settings before making anything with it.
import math
import bmesh, bpy, numpy as np
from mathutils import Matrix, Vector as V

pieces = {}  # what add() has made: {group: [objects]}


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
	bpy.context.scene.collection.objects.link(ob)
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
		pieces.setdefault(to, []).append(ob)
	return ob


def clay(name, shapes, mat, voxel=0.016, smooth=6, to="Body"):  # shapes run together
	return add(name, join(shapes), mat, [("REMESH", {"mode": "VOXEL", "voxel_size": voxel}), ("SMOOTH", {"factor": 0.5, "iterations": smooth})], to)


HARD = lambda thick, bevel=0.012: [("SOLIDIFY", {"thickness": thick, "offset": 0}), ("BEVEL", {"width": bevel, "segments": 3, "limit_method": "ANGLE", "angle_limit": 0.7})]


# --- pictures
def light(stage, at, power, size, color, to=(0, 0, 1.7)):
	l = bpy.data.lights.new("Light", "AREA")
	l.energy, l.size, l.color = power, size, color
	ob = bpy.data.objects.new("Light", l)
	ob.location = at
	ob.rotation_euler = (V(to) - V(at)).to_track_quat("-Z", "Y").to_euler()
	bpy.context.scene.collection.objects.link(ob)
	stage.append(ob)


def studio():  # lights, a green world, a floor and a camera, returned so they can be taken away again
	scene = bpy.context.scene
	stage = []
	light(stage, (3.2, -5, 6), 420, 2.2, (1, 0.93, 0.84))
	light(stage, (-5, -4, 2.8), 130, 4, (0.72, 0.82, 1))
	light(stage, (-3, 4.5, 5), 260, 2, (1, 0.86, 0.7))
	light(stage, (4.5, 3, 3), 170, 2, (0.7, 0.8, 1))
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
	return stage


def shoot(file, yaw, size, lens, target=(0, 0, 1.75), far=11, high=0.35):  # yaw: how far the camera goes round him, toward his left
	scene, cam = bpy.context.scene, bpy.context.scene.camera
	at = V(target)
	cam.location = at + V((far * math.sin(yaw), -far * math.cos(yaw), high))
	cam.rotation_euler = (at - cam.location).to_track_quat("-Z", "Y").to_euler()
	cam.data.lens = lens
	scene.render.resolution_x, scene.render.resolution_y = size
	scene.render.filepath = file
	bpy.ops.render.render(write_still=True)
