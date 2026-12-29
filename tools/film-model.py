# Films a bug's idle or walk as the game plays it, before its meshes are uploaded: the real BugAnim and BugFace move it (film-hero.mjs --model), Blender draws the real meshes.
# Usage: node tools/film-hero.mjs --model "assets/models/<bug>/film.rbxmx" 12 idle.json [studs a second, to walk] [loadout, to be armed] [leap]
#        blender -b "assets/models/<bug>/<Bug>.blend" --python-exit-code 1 -P tools/film-model.py -- "assets/models/<bug>/film.rbxmx" idle.json <folder for the frames> [first frame] [last] [every]
import json, math, os, re, sys
import bpy
from mathutils import Matrix, Vector as V

model, moves, out, *span = sys.argv[sys.argv.index("--") + 1:]
first, last, every = [int(n) for n in span] + [0, 10**6, 1][len(span):]
film = json.load(open(moves))
to_blender = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))


def frame_of(n):  # x, y, z, then the rotation by rows
	return Matrix(((*n[3:6], n[0]), (*n[6:9], n[1]), (*n[9:12], n[2]), (0, 0, 0, 1)))


# Each part of the game's model, in its order, to the object that draws it: the same mesh, where it rests
nums = lambda text: [float(n) for n in re.findall(r">([-\d.e]+)<", text)]
free, rig = [o for o in bpy.data.objects if o.type == "MESH"], []
for item in re.split(r'<Item class="MeshPart">', open(model, encoding="utf8").read())[1:]:
	rest = to_blender @ frame_of(nums(re.search(r'<CoordinateFrame name="CFrame">.*?</CoordinateFrame>', item)[0]))
	piece = re.search(r'name="MeshId"><url>(.*?)<', item)[1]
	ob = min((o for o in free if re.sub(r"\.\d+$", "", o.data.name) == piece), key=lambda o: (o.matrix_world.translation - rest.translation).length + sum((a - b).length for a, b in zip(o.matrix_world.to_3x3().normalized().col, rest.to_3x3().col)) * 0.01 * piece.startswith("Lid"))
	assert (ob.matrix_world.translation - rest.translation).length < 0.01, piece
	free.remove(ob)
	size = V(nums(re.search(r'name="size">.*?</Vector3>', item)[0]))
	rig.append((ob, rest.inverted() @ ob.matrix_world, size))  # (what the 3D Importer turns, and the mesh's own size)
armed = len(film["names"]) > len(rig)
assert not free
# Then his weapons: each as it was exported to be uploaded, with its picture; or a plain black part
UPLOAD = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "models", "big-bugs-upload")
uploaded = {}
for ids, folder in (("ids.txt", "weapons"), ("guns/ids.txt", "guns")):
	for line in open(os.path.join(UPLOAD, ids), encoding="utf8"):
		if " = " in line:
			name, mesh = line.strip().split(" = ")
			uploaded[mesh] = f"{folder}/{name}"
half_turn = Matrix.Rotation(math.pi, 4, "Y")
for mesh in film["ids"][len(rig):]:
	path = uploaded.get(mesh, mesh)
	material = bpy.data.materials.new("Weapon")
	material.diffuse_color = (0.012, 0.012, 0.014, 1)
	if "Cylinder" in path:  # a cylinder lies along its X in Roblox
		bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.5, depth=1)
		ob, turned = bpy.context.object, Matrix.Rotation(math.pi / 2, 4, "Y")
	elif "Block" in path:
		bpy.ops.mesh.primitive_cube_add(size=1)
		ob, turned = bpy.context.object, Matrix()
	else:
		bpy.ops.wm.obj_import(filepath=os.path.join(UPLOAD, path + ".obj"))
		ob, turned = bpy.context.object, half_turn @ to_blender.inverted()
		material.use_nodes = True
		node = material.node_tree.nodes.new("ShaderNodeTexImage")
		node.image = bpy.data.images.load(os.path.join(UPLOAD, path.split("/")[0], "BB_weapon_Colors.png" if "weapon_" in path else "BB_gun_Shades.png"), check_existing=True)
		material.node_tree.nodes.active = node
	ob.data.transform(turned @ ob.matrix_world)
	ob.data.materials.clear()
	ob.data.materials.append(material)
	ob.color = material.diffuse_color  # (where the .blend shows no pictures)
	low, high = (V([pick(v.co[i] for v in ob.data.vertices) for i in range(3)]) for pick in (min, max))
	rig.append((ob, Matrix(), high - low))
assert len(rig) == len(film["names"])
for ob, *_ in rig:  # what is clear at rest shows when the game shows it
	color = ob.active_material.diffuse_color
	color[3] = 1
	ob.color[3] = 1

scene = bpy.context.scene
scene.render.resolution_x = scene.render.resolution_y = 540
scene.display.render_aa = "8"
os.makedirs(out, exist_ok=True)
body = film["names"].index("Body")
start, end = (film["frames"][k][body] for k in (0, -1))
walks = start[2] - end[2] > 0.1
for k in range(int(start[2] - end[2]) // 2 + 14 if walks else 0):  # a striped floor to walk on, seen from his side too
	bpy.ops.mesh.primitive_cube_add(location=(0, 2 * k - 12, -0.1))
	stripe = bpy.context.object
	stripe.scale = (5, 0.5, 0.1)
	stripe.color = (0.45, 0.45, 0.45, 1)
rise = max(frame[body][1] for frame in film["frames"]) - start[1]  # a leap's: seen from further off
shoots = any(film["webs"])
if shoots:  # what he shoots at, an Ant Major facing him, and strands for his webs
	with bpy.data.libraries.load(os.path.join(os.path.dirname(UPLOAD), "ant-major", "Ant Major.blend")) as (there, here):
		here.objects = there.objects
	ants = [o for o in here.objects if o and o.type == "MESH"]
	for o in ants:
		scene.collection.objects.link(o)
	bpy.context.view_layer.update()
	for o in ants:
		o.matrix_world = Matrix.Translation((0, 28, 0)) @ Matrix.Rotation(math.pi, 4, "Z") @ o.matrix_world
	bpy.context.view_layer.update()
	spots = [o.matrix_world @ V(c) for o in ants for c in o.bound_box]
	print("the ant:", [[round(pick(p[i] for p in spots), 2) for i in range(3)] for pick in (min, max)])
	scene.render.film_transparent = False
	scene.world = scene.world or bpy.data.worlds.new("World")
	scene.world.color = (0.035, 0.04, 0.055)  # dark, or his white webs wouldn't show
	strands = []
	for k in range(max(map(len, film["webs"]))):
		bpy.ops.mesh.primitive_cube_add(size=1)
		strands.append(bpy.context.object)
		strands[-1].color = (1, 1, 1, 1)
	for k in range(22):
		bpy.ops.mesh.primitive_cube_add(location=(0, 2 * k - 8, -0.1))
		bpy.context.object.scale, bpy.context.object.color = (5, 0.5, 0.1), (0.3, 0.3, 0.3, 1)
	spinners = [i for i, name in enumerate(film["names"]) if name == "Spinneret"]  # his right wrists from the top, then his left
small = max(row[1] for row in film["frames"][0]) < 6  # an ordinary bug, not the Spider Lord: seen from nearer by
for n in range(first, min(last, len(film["frames"])), every):
	for (ob, turned, size), row in zip(rig, film["frames"][n]):
		ob.hide_render = row[15] >= 1
		grown = Matrix.Diagonal((*[a / b for a, b in zip(row[12:15], size)], 1))
		ob.matrix_world = to_blender @ frame_of(row) @ grown @ turned
	if shoots:
		for k, ob in enumerate(strands):
			row = film["webs"][n][k] if k < len(film["webs"][n]) else None
			ob.hide_render = not row or row[15] > 0.6
			if row:
				ob.matrix_world = to_blender @ frame_of(row) @ Matrix.Diagonal((*row[12:15], 1))
		hand = film["hands"][n]  # the one that shoots: right, left, the next pair's right and so on; 6: all of them
		wrist = (to_blender @ frame_of(film["frames"][n][spinners[hand // 2 + 3 * (hand % 2)]])).translation if hand < 6 else V((0, 1.2, 7))
		for name, at, yaw, pitch, wide in (("side", V((0, 12, 6.5)), math.pi / 2, -0.05, 38), ("wrist", wrist + V((0, 0.8, 0)), 0.75 if hand % 2 else -0.75, -0.5 if hand < 6 else -0.1, 6 if hand < 6 else 15), ("hit", V((0, 26, 4)), math.pi - 0.75, -0.15, 13)):
			scene.camera.data.ortho_scale = wide
			scene.camera.matrix_world = Matrix.Translation(at) @ Matrix.Rotation(yaw + math.pi, 4, "Z") @ Matrix.Rotation(pitch, 4, "X") @ Matrix.Translation((0, -50, 0)) @ Matrix.Rotation(math.pi / 2, 4, "X")
			scene.render.filepath = os.path.join(out, f"{name}{n:04d}.png")
			bpy.ops.render.render(write_still=True)
		continue
	along = Matrix.Translation(to_blender @ V((0, 0, film["frames"][n][body][2] - start[2]))) if walks else Matrix()  # the camera goes with him
	for name, yaw, wide, up in (("ahead", 0, 19, 7.6), ("front", 0.7, 19, 7.6), ("side", math.pi / 2, 19, 7.6)) if armed else (("front", 0.5, 13.6, 6.2), ("side", math.pi / 2, 13.6, 6.2), ("back", math.pi - 0.5, 13.6, 6.2)) if walks else (("face", 0.22, 3.3, 11.05), ("body", 0.45, 13.6, 6.4)):
		if small:
			wide, up = (3, 2.2) if name == "face" else (5.4, 1.9)
		if rise > 1:
			wide, up = wide + rise + 6, up + rise / 2 + 2
		scene.camera.data.ortho_scale = wide
		scene.camera.matrix_world = along @ Matrix.Translation((0, 2.5 * armed, up)) @ Matrix.Rotation(yaw + math.pi, 4, "Z") @ Matrix.Rotation(-0.12 * walks, 4, "X") @ Matrix.Translation((0, -50, 0)) @ Matrix.Rotation(math.pi / 2, 4, "X")
		scene.render.filepath = os.path.join(out, f"{name}{n:04d}.png")
		bpy.ops.render.render(write_still=True)
