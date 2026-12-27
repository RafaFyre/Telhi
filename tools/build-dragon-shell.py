# Builds the dragon turtles' shell (TurtleModel.dragonBase) as two meshes, after the lines drawn on its side view.
# The dome: the half sphere the plates lie on, widest at its edge, which runs inside the rim all the way round.
# The rim: level along the sides, where the troop ramps start, swept up into a collar over the neck and into points at the back.
# Usage: "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" -b --python-exit-code 1 -P tools/build-dragon-shell.py
#   ->  assets/models/dragon-shell/DragonRim.obj, DragonDome.obj and, once MESH_IDS is filled, src/shared/Models/DragonShell.rbxmx
# To fill MESH_IDS: import each .obj with Studio's 3D Importer, copy each MeshPart's MeshId here, run this again.
# Until then the game draws a ball and a rim of blocks. At s = 1, in TurtleModel's axes: +x forward, +z its right, feet at y = 0.
import collections, math, os, sys
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bmesh, bpy
from mathutils.bvhtree import BVHTree
from bugparts import MODELS, Matrix, V, keep, molded, molds, root, xml
from obj_names import named

MESH_IDS = {"DragonRim": "", "DragonDome": ""}
STRAIGHT = 13.6  # the sides are level, and at z = 15, this far each way: past the outermost ramp (12.6, half of it 0.44)
ENDS = {  # each point of the section at the very front and back: how far past STRAIGHT, how high; and its way up there (1 straight, more: late)
	1: (((0.9, 9.6), 1.5), ((4.6, 10.7), 2), ((6.8, 15.2), 1.5), ((4.6, 15.5), 1.5), ((1.7, 12), 1.5)),
	-1: (((0.9, 8.8), 1.5), ((4.8, 9.7), 1.5), ((6.4, 12.9), 1.3), ((4.8, 13.6), 1.3), ((1.7, 11.5), 1.3)),
}
SIDE = ((11.5, 6.8), (15, 6.8), (15, 9.2), (12.6, 9.3), (11.5, 9.2))  # the same points at the sides: z, y
OUTER = (1, 2)  # the ones you see the plates on
POINT = {1: (0.5, 0.5), -1: (2, 1.6)}  # how far each plate's middle sticks out past its corners, and up, at the very end
STEPS = ((0, -0.4), (0.04, 0), (0.15, 0.06), (0.3, 0.1), (0.5, 0.12), (0.7, 0.1), (0.85, 0.06), (0.96, 0))  # along a plate: where, how proud. A groove before each


def section(x, turn, end, at, proud):  # the five points at x on a side (turn its z's sign), or, if end, turn round that end
	out = []
	for k, (z, y) in enumerate(SIDE):
		off = proud if k in OUTER else 0
		if end:
			((reach, high), late) = ENDS[end][k]
			c, s = math.cos(turn), math.sin(turn)
			tip = (1 - abs(2 * at - 1)) * c if k == 2 else 0
			out.append(V((end * (STRAIGHT + (reach + off + tip * POINT[end][0]) * c), y + (high - y) * c ** late + tip * POINT[end][1], (z + off) * s)))
		else:
			out.append(V((x, y, turn * (z + off))))
	return out


def bends(n, end):  # n plates round an end, as long as each other: the turns they start at, from +z to -z
	turns = [math.pi / 2 - math.pi * i / 400 for i in range(401)]
	run = [0]
	for a, b in zip(turns, turns[1:]):
		run.append(run[-1] + math.hypot(5.7 * (math.cos(b) - math.cos(a)), 15 * (math.sin(b) - math.sin(a))))
	return [turns[min(range(401), key=lambda j: abs(run[j] - run[-1] * i / n))] for i in range(n + 1)]


rings = []
for end in (1, -1):  # along the right side and round the front, then back along the left and round the back
	for i in range(5):
		for at, proud in STEPS:
			rings.append(section(end * (2 * STRAIGHT * (i + at) / 5 - STRAIGHT), end, 0, at, proud))
	turns = bends(5, end)
	for a, b in zip(turns, turns[1:]):
		for at, proud in STEPS:
			t = a + (b - a) * at
			rings.append(section(0, t if end == 1 else -t, end, at, proud))
n = len(SIDE)
verts = [v for r in rings for v in r]
faces = [[i * n + k, i * n + (k + 1) % n, (i + 1) % len(rings) * n + (k + 1) % n, (i + 1) % len(rings) * n + k] for i in range(len(rings)) for k in range(n)]
bm = bmesh.new()
for v in verts:
	bm.verts.new(v)
bm.verts.ensure_lookup_table()
for f in faces:
	bm.faces.new([bm.verts[i] for i in f])
bmesh.ops.triangulate(bm, faces=bm.faces)
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
faces = [[v.index for v in f.verts] for f in bm.faces]
assert bm.calc_volume() > 0, "inside out"
bm.free()
edges = collections.Counter(frozenset(e) for f in faces for e in zip(f, f[1:] + f[:1]))
assert all(c == 2 for c in edges.values()), "isn't closed all round"
assert all(abs(abs(v.z) - 15) < 0.5 and v.y < 9.3 for r in rings for v in (r[1], r[2]) if abs(v.x) < 13.1), "the ramps start at z = 15, y = 7"
assert max(abs(a.z + b.z) for a in verts for b in [min(verts, key=lambda o: (o - V((a.x, a.y, -a.z))).length)]) < 0.01, "the same on both sides"
keep("DragonRim", verts, faces)
rim = BVHTree.FromPolygons(verts, faces)


def dome(turn, down):  # down: 0 the top, 90 degrees the edge. The same surface as TurtleModel's shellTop: change both
	c, s = math.cos(turn), math.sin(turn)
	k = (abs(c) ** 3 + abs(s) ** 3) ** (-1 / 3)  # a squarish oval, as the rim is
	edge = 8.2 + (7 if c > 0 else 5.1) * abs(c * k) ** 6
	return V((18.5 * c * k * math.sin(down), edge + (20 - edge) * math.cos(down), 13.8 * s * k * math.sin(down)))


ROUND, DOWN = 64, 14
verts = [V((0, 20, 0))] + [dome(2 * math.pi * i / ROUND, math.pi / 2 * j / DOWN) for j in range(1, DOWN + 1) for i in range(ROUND)] + [V((0, 8, 0))]
at = lambda i, j: 1 + (j - 1) * ROUND + i % ROUND
faces = [[0, at(i + 1, 1), at(i, 1)] for i in range(ROUND)] + [[len(verts) - 1, at(i, DOWN), at(i + 1, DOWN)] for i in range(ROUND)]
for j in range(1, DOWN):
	for i in range(ROUND):
		faces += [[at(i, j), at(i + 1, j), at(i + 1, j + 1)], [at(i, j), at(i + 1, j + 1), at(i, j + 1)]]
assert sum(verts[a].dot(verts[b].cross(verts[c])) for a, b, c in faces) > 0, "inside out"


def inside(p):  # in the rim: a ray out of it crosses an odd number of faces
	way, crossed = V((0.0123, -1, 0.0071)).normalized(), 0
	while True:
		hit = rim.ray_cast(p, way)[0]
		if hit is None:
			return crossed % 2 == 1
		p, crossed = hit + way * 1e-4, crossed + 1


gaps = [tuple(round(c, 1) for c in verts[at(i, DOWN)]) for i in range(ROUND) if not inside(verts[at(i, DOWN)])]
assert not gaps, ("the dome's edge shows here", gaps)
keep("DragonDome", verts, faces)

out = os.path.join(MODELS, "dragon-shell")
os.makedirs(out, exist_ok=True)
for name, (points, faces, middle, size) in molds.items():
	print(name, len(faces), "triangles, middle", middle[:], "size", size[:])
	me = bpy.data.meshes.new(name)
	me.from_pydata(points, [], faces)
	me.shade_smooth()
	me.set_sharp_from_angle(angle=0.6)
	ob = bpy.data.objects.new(name, me)
	bpy.context.scene.collection.objects.link(ob)
	ob.matrix_world = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))  # the exporter turns it back
	bpy.ops.object.select_all(action="DESELECT")
	ob.select_set(True)
	bpy.ops.wm.obj_export(filepath=(file := os.path.join(out, name + ".obj")), export_selected_objects=True, export_materials=False, export_triangulated_mesh=True)
	named(file)
if all(MESH_IDS.values()):
	root["name"] = "DragonShell"
	molded("Rim", "DragonRim", (43, 59, 29))
	molded("Dome", "DragonDome", (62, 84, 42))
	with open(os.path.join(os.path.dirname(os.path.dirname(MODELS)), "src", "shared", "Models", "DragonShell.rbxmx"), "w", encoding="utf8") as f:
		f.write('<roblox version="4">\n' + xml(root, MESH_IDS) + "</roblox>\n")
else:
	print("DragonShell.rbxmx not written: MESH_IDS isn't filled")
