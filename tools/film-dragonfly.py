# Films the Dragonfly as the game moves it (BugAnim and Dragonfly.luau, through film-hero.mjs), before its meshes are uploaded; saddled, with its three ants.
# Usage: node tools/film-hero.mjs --model "assets/models/dragonfly/<version>/film.rbxmx" 9 walk.json 7     (or 14 fly.json 0 "" fly)
#        blender -b "assets/models/dragonfly/<version>/film.blend" --python-exit-code 1 -P tools/film-dragonfly.py -- "assets/models/dragonfly/<version>/film.rbxmx" walk.json <folder for the frames> [first frame] [last] [every] [bare]
# Prints how deep the wings come into the ants, so it shows if a beat hits them.
import json, math, os, re, sys
import bpy
from mathutils import Matrix, Vector as V
from mathutils.bvhtree import BVHTree

args = sys.argv[sys.argv.index("--") + 1:]
bare = "bare" in args
model, moves, out, *span = [a for a in args if a != "bare"]
first, last, every = [int(n) for n in span] + [0, 10**6, 1][len(span):]
film = json.load(open(moves))
to_blender = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
frame_of = lambda n: Matrix(((*n[3:6], n[0]), (*n[6:9], n[1]), (*n[9:12], n[2]), (0, 0, 0, 1)))
nums = lambda text: [float(n) for n in re.findall(r">([-\d.e]+)<", text)]
free, rig = [o for o in bpy.data.objects if o.type == "MESH"], []
for item in re.split(r'<Item class="MeshPart">', open(model, encoding="utf8").read())[1:]:  # each part of the game's model, in its order, to the object that draws it
	rest = to_blender @ frame_of(nums(re.search(r'<CoordinateFrame name="CFrame">.*?</CoordinateFrame>', item)[0]))
	piece = re.search(r'name="MeshId"><url>(.*?)<', item)[1]
	ob = min((o for o in free if re.sub(r"\.\d+$", "", o.data.name) == piece), key=lambda o: (o.matrix_world.translation - rest.translation).length)
	assert (ob.matrix_world.translation - rest.translation).length < 0.01, piece
	free.remove(ob)
	rig.append((ob, rest.inverted() @ ob.matrix_world))
assert len(rig) == len(film["names"])
body = film["names"].index("Body")
home = to_blender @ frame_of(film["frames"][0][body])
start = rig[body][0].matrix_world @ rig[body][1].inverted()  # where his Body rests
worn = [(ob, start.inverted() @ ob.matrix_world) for ob in free]  # the saddle and the ants: they go with it
for ob, _ in worn:
	ob.hide_render = bare
ants = [(ob, at) for ob, at in worn if ob.name.startswith("Rider")]
wings = [(ob, at) for ob, at in rig if ob.name.startswith(("Wing", "Veins"))]

scene, cam = bpy.context.scene, bpy.context.scene.camera
scene.render.resolution_x, scene.render.resolution_y = 640, 400
scene.display.render_aa = "8"
scene.render.film_transparent = False
scene.world = scene.world or bpy.data.worlds.new("World")
scene.world.color = (0.42, 0.52, 0.6)
os.makedirs(out, exist_ok=True)
spots = [(to_blender @ frame_of(f[body])).translation for f in film["frames"]]
lo, hi = [[pick(p[i] for p in spots) for i in (0, 1)] for pick in (min, max)]
bpy.ops.mesh.primitive_cube_add(size=1, location=((lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, -0.55))
ground = bpy.context.object
ground.scale = (hi[0] - lo[0] + 160, hi[1] - lo[1] + 160, 1)
ground.color = (0.2, 0.27, 0.13, 1)
paint = lambda ob: (ob.data.materials.append(bpy.data.materials.new("Ground")), setattr(ob.active_material, "diffuse_color", ob.color))
paint(ground)
tile = bpy.data.meshes.new("Tile")  # a checked floor, to see him move over it
squares = [(4 * i, 4 * j) for i in range(int(lo[0] / 4) - 10, int(hi[0] / 4) + 11) for j in range(int(lo[1] / 4) - 10, int(hi[1] / 4) + 11) if (i + j) % 2]
tile.from_pydata([(x + dx, y + dy, -0.04) for x, y in squares for dx, dy in ((0, 0), (4, 0), (4, 4), (0, 4))], [], [[4 * i + k for k in range(4)] for i in range(len(squares))])
tiles = bpy.data.objects.new("Tiles", tile)
tiles.color = (0.25, 0.33, 0.16, 1)
scene.collection.objects.link(tiles)
paint(tiles)

def tree(pairs):
	verts, faces = [], []
	for ob in pairs:
		n = len(verts)
		verts += [ob.matrix_world @ v.co for v in ob.data.vertices]
		faces += [[n + i for i in p.vertices] for p in ob.data.polygons]
	return BVHTree.FromPolygons(verts, faces)
hits = {}
for n in range(first, min(last, len(film["frames"])), every):
	rows = film["frames"][n]
	for (ob, on), row in zip(rig, rows):
		ob.matrix_world = to_blender @ frame_of(row) @ on
	at = to_blender @ frame_of(rows[body])
	for ob, on in worn:
		ob.matrix_world = at @ on
	bpy.context.view_layer.update()
	touching = len(tree([ob for ob, _ in wings]).overlap(tree([ob for ob, _ in ants])))
	if touching:
		hits[n] = touching
	if out == "-":
		continue
	forward = at.to_3x3() @ V((0, 0, -1))
	heading = math.atan2(-forward.x, forward.y) + 0  # the camera goes round with him, a little behind
	if n == first:
		facing = heading
	facing += (heading - facing) * min(1, 0.06 * every)
	for name, yaw, down, wide in (("quarter", 0.65, 0.3, 25), ("side", math.pi / 2, 0.08, 25), ("top", 0.65 + math.pi, 0.75, 27)):
		cam.data.ortho_scale = wide
		way = Matrix.Rotation(facing, 3, "Z") @ V((math.sin(yaw) * math.cos(down), math.cos(yaw) * math.cos(down), math.sin(down)))
		mid = at.translation + Matrix.Rotation(facing, 3, "Z") @ V((0, -3, 0.8))
		cam.matrix_world = Matrix.Translation(mid + way * 70) @ way.to_track_quat("Z", "Y").to_matrix().to_4x4()
		scene.render.filepath = os.path.join(out, f"{name}{n:04d}.png")
		bpy.ops.render.render(write_still=True)
print("wings in the ants on", len(hits), "frames", dict(list(hits.items())[:12]))
