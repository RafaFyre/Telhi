# Paints the three rabbits (Rafa, 2026-12-28: "give them textures"): tools/build-rabbits.py calls dress() once a rabbit is built. One picture to a rabbit, every triangle with its own place on it.
# First, small pieces that move together are made one mesh (his clothes, his face), as the picture can hold many colors: fewer to upload.
import math, os
import bmesh, bpy, bugparts, numpy as np
from mathutils import Matrix, Vector as V

SIZE = 1024
PLAIN = {"RightEye", "LeftEye", "RightPupil", "LeftPupil", "Hammer", "Gun"}  # as they were: BugFace turns the eyes, and all are uploaded already
FUR = {"Head", "BareHead", "Ear", "BrowSkin", "UpperLid", "LowerLid", "Muzzle", "Tail"}
KINDS = {  # what the rest is made of
	"berserker": {"fur": "Hand Foot", "cloth": "Body Hem Hips Scarf Thigh Shin UpperArm Forearm Cuff", "leather": "Band", "steel": "Axe", "wood": "Haft"},
	"swordsman": {"fur": "Forearm", "cloth": "Body Hips Mantle Scarf Skirt Thigh UpperArm Trim", "leather": "Belt Strap Shin Foot Hand Cuff", "steel": "Scales Blade Rim", "gold": "Buckle Hilt", "wood": "Shield"},
	"hare": {"fur": "Hand UpperArm Forearm Body Thigh Shin Foot", "cloth": "Vest Stitch Scarf Pad Seam Cuff Wrap"},
	"gunner": {"fur": "Hand", "cloth": "Body Hips Vest Stitch Mail Thigh UpperArm", "leather": "Belt Strap Pouch Forearm Shin Foot", "steel": "Plate Pad Hat", "wood": "Flask"},
	"mauler": {"fur": "Hand UpperArm", "pelt": "Loincloth Fringe", "cloth": "Body Hips Collar Cloak Thigh Pauldron", "leather": "Belt Skirt Forearm Shin Foot", "steel": "Mace", "gold": "Patch", "wood": "Haft"},
}


# --- (points, normals, base color 0..1) -> rgb 0..1
def noise(p, scale, seed=0):  # smooth, 0..1
	p = np.asarray(p) * scale + 1000 + seed * 17.3
	i = np.floor(p).astype(np.int64)
	f = p - i
	f = f * f * (3 - 2 * f)
	out = 0
	for c in np.ndindex(2, 2, 2):
		h = (i + c) @ np.array([374761, 668265, 104729]) & 0xFFFFFF
		h = (h ^ (h >> 11)) * 1274126177 & 0xFFFFFFFF
		h = (h ^ (h >> 15)) & 0xFFFF
		out = out + h / 65535 * np.prod(np.where(np.array(c), f, 1 - f), axis=-1)
	return out


rough = lambda p, scale, seed=0: 0.5 * noise(p, scale, seed) + 0.3 * noise(p, scale * 2.1, seed + 1) + 0.2 * noise(p, scale * 4.3, seed + 2)
step = lambda a, b, x: np.clip((x - a) / (b - a), 0, 1)
mix = lambda a, b, t: a * (1 - t[:, None]) + np.asarray(b) * t[:, None]
line = lambda p, scale, wide, seed: step(wide, 0, abs(noise(p, scale, seed) - 0.5))  # thin wandering lines


def strands(p, n, long, fine, seed):  # hair lying down and back along the skin: noise smeared the way it grows
	way = np.array([0, -1, 0.45]) + 0.5 * np.stack([noise(p, 3, seed + k) - 0.5 for k in range(3)], -1)
	way = way - n * (way * n).sum(1, keepdims=True)
	way /= np.maximum(np.linalg.norm(way, axis=1, keepdims=True), 1e-6)
	return sum(noise(p + way * long * k, fine, seed) for k in np.linspace(-0.5, 0.5, 9)) / 9


def fur(p, n, c, long=0.16, much=1.0):
	hair, lock = strands(p, n, long, 42, 3), strands(p, n, long * 1.6, 13, 8)
	much *= 1 - 0.6 * step(0.6, 0.85, c.mean())  # white fur looks dirty sooner
	k = 1 + much * (1.5 * (hair - 0.5) + 0.75 * (lock - 0.5)) + 0.16 * (rough(p, 2.2, 5) - 0.5)
	return c * k[:, None]


def pelt(p, n, c):
	return fur(p, n, c, 0.3, 1.5)


def cloth(p, n, c):  # woven, faded where it's rubbed, dirty at the bottom
	axis = np.abs(n).argmax(1)
	u, v = (np.take_along_axis(p, ((axis + k) % 3)[:, None], 1)[:, 0] * 15 for k in (1, 2))
	over = (np.floor(u) + np.floor(v)) % 2
	weave = np.where(over, np.abs(np.sin(math.pi * u)), np.abs(np.sin(math.pi * v)))
	k = 0.93 + 0.1 * weave + 0.34 * (rough(p, 4, 21) - 0.5) + 0.12 * (noise(p, 60, 4) - 0.5)
	out = c * k[:, None]
	out = mix(out, out * 0.75 + 0.2, 0.55 * step(0.6, 0.78, rough(p, 5.5, 33)))
	return mix(out, out * np.array([0.62, 0.55, 0.46]), 0.6 * step(0.9, 0.2, p[:, 1] + 0.5 * (rough(p, 5, 41) - 0.5)))


def leather(p, n, c):  # mottled, creased, scuffed
	out = c * (0.72 + 0.6 * rough(p, 6, 11) + 0.2 * (noise(p, 38, 12) - 0.5))[:, None]
	out = out * (1 - 0.45 * line(p, 8, 0.028, 14) * step(0.35, 0.6, rough(p, 3, 15)))[:, None]
	return mix(out, out * 0.8 + np.array([0.24, 0.17, 0.1]), 0.6 * step(0.6, 0.75, rough(p, 7, 17)))


def steel(p, n, c):  # brushed and scratched, never rusty nor shiny (Rafa)
	out = c * (0.86 + 0.34 * (rough(p, 3.5, 51) - 0.5) + 0.3 * noise(p * np.array([1, 0.12, 1]), 40, 52))[:, None]
	out = mix(out, out * 0.62, 0.5 * step(0.58, 0.75, rough(p, 5, 53)))
	return mix(out, np.minimum(out * 1.45 + 0.05, 1), 0.7 * np.maximum(line(p * np.array([1, 0.3, 0.8]), 9, 0.012, 54), line(p * np.array([0.35, 1, 0.8]), 8, 0.01, 57)))


def wood(p, n, c):  # its grain along y, which grained() turns the way each piece runs
	q = p * np.array([1, 0.07, 1]) + 0.06 * rough(p, 2.5, 61)[:, None]
	rings = np.abs(np.sin(26 * q[:, 0] + 19 * q[:, 2] + 5 * rough(q, 5, 62)))
	out = c * (0.7 + 0.28 * rings + 0.4 * noise(q, 46, 63))[:, None]
	return mix(out, out * 0.5, 0.6 * line(q, 12, 0.02, 64))


def soft(p, n, c):  # bare skin and teeth
	return c * (0.93 + 0.2 * rough(p, 5, 71) + 0.08 * (noise(p, 40, 72) - 0.5))[:, None]


def hair(p, n, c):  # brows and lashes
	return c + 0.09 * (strands(p, n, 0.12, 40, 81) - 0.35)[:, None]


PAINTS = {"fur": fur, "pelt": pelt, "cloth": cloth, "leather": leather, "steel": steel, "gold": steel, "wood": wood}
bare = lambda n: n.removeprefix("Right").removeprefix("Left")


def kind(who, name):
	n = bare(name)
	if n in FUR:
		return fur
	if n in ("Brow", "Lash"):
		return hair
	if n in ("EarInner", "Nose", "Teeth"):
		return soft
	return PAINTS[next(k for k, of in KINDS[who].items() if n in of.split())]


def shown(p):  # a part's mold to where the part is
	return p["cf"] @ Matrix.Diagonal((*[a / b for a, b in zip(p["size"], bugparts.molds[p["piece"]][3])], 1))


def join(name, parts, kids, made_of, called=None):  # these parts, all kids of the same one, as one
	first = parts[0]
	back, verts, faces, of = first["cf"].inverted(), [], [], []
	for p in parts:
		vs, fs = bugparts.molds[p["piece"]][:2]
		m, n = back @ shown(p), len(verts)
		verts += [m @ v for v in vs]
		faces += [[n + i for i in f] for f in fs]
		of += [(p["piece"], p["color"])] * len(fs)
		assert not p["kids"] and not {"joint", "roll", "tip"} & {*p}, p["name"]
	for p in parts:
		del bugparts.molds[p["piece"]]
		for them in (kids, bugparts.parts):
			them[:] = [q for q in them if q is not p]
	bugparts.keep(name, verts, faces)
	made_of[name] = of
	new = first | {"name": called or name, "piece": name, "cf": first["cf"] @ Matrix.Translation(bugparts.molds[name][2]), "size": bugparts.molds[name][3]}
	kids.append(new)
	bugparts.parts.append(new)


def dress(mouse, who, gear, picture_id):  # merges, lays out and paints; leaves each mesh's place on the picture in mouse.UVS
	root, made_of = bugparts.root, {}
	head = next(p for p in root["kids"] if p["name"] == "Head")
	for kids in (root["kids"], head["kids"]):  # what nobody shows
		for p in [p for p in kids if p.get("piece") == "Dark"]:
			kids.remove(p)
			bugparts.parts[:] = [q for q in bugparts.parts if q is not p]
	bugparts.molds.pop("Dark", None)
	limbs = {"Body", "Head", "Leg", "Shin", "Foot", "Arm", "WeaponArm", "Forearm", "WeaponForearm", "Tail", "Neck"}
	join("Clothes", [p for p in root["kids"] if p["kind"] == "mesh" and p["name"] not in limbs], root["kids"], made_of)
	join("Face", [p for p in head["kids"] if p["name"] in ("Muzzle", "Nose", "Teeth", "BrowSkin", "Lash") or p["name"] == "EarInner" and who not in ("mauler", "hare", "gunner")], head["kids"], made_of)  # (the Mauler's ears swing)
	for p in root["kids"]:
		extra = [k for k in p.get("kids", []) if p["name"] in ("Arm", "WeaponArm") and k["name"] != "Hand"]
		if len(extra) > 1:
			join(("Right" if p["name"] == "WeaponArm" else "Left") + "Sleeve", extra, p["kids"], made_of)

	verts, tris, owners, pieces, hidden = [], [], [], [], []
	at = {}
	for k, p in enumerate(q for q in bugparts.parts if q["piece"] not in PLAIN and q["piece"] not in ("Ball", "Rod")):
		name = p["piece"]
		if name in at:  # the lids are shown twice
			continue
		m, n = shown(p), len(verts)
		vs, fs = bugparts.molds[name][:2]
		fs = [(f[0], f[i], f[i + 1]) for f in fs for i in range(1, len(f) - 1)]
		of = made_of.get(name)
		of = [o for o, f in zip(of, bugparts.molds[name][1]) for _ in range(len(f) - 2)] if of else [(name, p["color"])] * len(fs)
		bugparts.molds[name] = (vs, [list(f) for f in fs], *bugparts.molds[name][2:])
		at[name] = len(tris), len(tris) + len(fs)
		verts += [m @ v for v in vs]
		tris += [[n + i for i in f] for f in fs]
		owners += of
		pieces += [name] * len(fs)
		hidden += [30.0 + 8 * k if p["name"] == "Weapon" or "Eyelid" in p["name"] or p["name"] == "Brow" or who == "hare" and p["name"] in ("Forearm", "WeaponForearm", "Hand", "Shin") or who == "gunner" and p["name"] in ("Arm", "WeaponArm", "Forearm", "WeaponForearm", "Hand") else 0.0] * len(vs)  # shaded away from him: these move (the Hare's elbows and knees are bare, and showed it as they bent; his fists left theirs on his thighs)
	names = list(dict.fromkeys(owners))
	owner, P, T = np.array([names.index(o) for o in owners]), np.array(verts), np.array(tris)

	scene = bpy.context.scene
	for o in list(scene.objects):
		o.hide_render = True
	me = bpy.data.meshes.new("All")
	me.from_pydata(verts, [], tris)
	me.shade_smooth()
	me.set_sharp_from_angle(angle=math.radians(40))
	whole = bpy.data.objects.new("All", me)
	scene.collection.objects.link(whole)
	bpy.ops.object.select_all(action="DESELECT")
	bpy.context.view_layer.objects.active = whole
	whole.select_set(True)
	me.uv_layers.new(name="UVMap")
	bpy.ops.object.mode_set(mode="EDIT")
	bpy.ops.mesh.select_all(action="SELECT")
	bpy.ops.uv.smart_project(angle_limit=math.radians(75), island_margin=0.002)
	bpy.ops.uv.pack_islands(rotate=True, margin=0.0015, shape_method="CONVEX")
	bpy.ops.object.mode_set(mode="OBJECT")
	uvs = np.array([l.uv[:] for l in me.uv_layers[0].data]).reshape(-1, 3, 2)
	assert len(uvs) == len(T) and uvs.min() >= 0 and uvs.max() <= 1
	N = np.array([c.vector[:] for c in me.corner_normals]).reshape(-1, 3, 3)

	# the soft dark where things meet
	scene.render.engine = "CYCLES"
	scene.cycles.samples = 16
	scene.world = scene.world or bpy.data.worlds.new("World")
	scene.world.light_settings.distance = 0.3
	shade = bpy.data.images.new("shade", SIZE, SIZE, float_buffer=True)
	mat = bpy.data.materials.new("shade")
	mat.use_nodes = True
	node = mat.node_tree.nodes.new("ShaderNodeTexImage")
	node.image = shade
	mat.node_tree.nodes.active = node
	me.materials.append(mat)
	for v, off in zip(me.vertices, hidden):
		v.co.x += off
	bpy.ops.object.bake(type="AO", margin=3)
	dark = np.array(shade.pixels[:]).reshape(SIZE, SIZE, 4)[..., 0]
	bpy.data.objects.remove(whole)

	which, where = np.full((SIZE, SIZE), -1), np.zeros((SIZE, SIZE, 3))
	for t, corners in enumerate(uvs * SIZE - 0.5):
		low, high = np.maximum(np.floor(corners.min(0)).astype(int), 0), np.minimum(np.ceil(corners.max(0)).astype(int), SIZE - 1)
		x, y = np.meshgrid(np.arange(low[0], high[0] + 1), np.arange(low[1], high[1] + 1))
		(ax, ay), (bx, by), (cx, cy) = corners
		area = (bx - ax) * (cy - ay) - (cx - ax) * (by - ay)
		if abs(area) < 1e-9:
			continue
		b, c = ((x - ax) * (cy - ay) - (cx - ax) * (y - ay)) / area, ((bx - ax) * (y - ay) - (x - ax) * (by - ay)) / area
		inside = (b >= -0.01) & (c >= -0.01) & (b + c <= 1.01)
		which[y[inside], x[inside]] = t
		where[y[inside], x[inside]] = np.stack([1 - b - c, b, c], -1)[inside]
	picture = np.zeros((SIZE, SIZE, 3))
	for k, (name, color) in enumerate(names):
		ys, xs = np.nonzero((which >= 0) & (owner[which] == k))
		if not len(ys):
			continue
		t, w = which[ys, xs], where[ys, xs][..., None]
		p, n = (P[T[t]] * w).sum(1), (N[t] * w).sum(1)
		n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-6)
		paint = kind(who, name)
		mine = np.unique(T[owner == k])
		if paint in (wood, steel):  # its long way is y
			axes = np.linalg.eigh(np.cov(P[mine].T))[1]
			p = (p - P[mine].mean(0)) @ axes[:, [0, 2, 1]]
			if bare(name) == "Shield":
				p = p[:, [0, 2, 1]] if np.ptp(p[:, 0]) > np.ptp(p[:, 2]) else p
		c = paint(p, n, np.array(color) / 255)
		if paint is steel:  # paler along its edges
			c = np.minimum(c, 1)
			bm = bmesh.new()
			vs = {i: bm.verts.new(P[i]) for i in mine}
			for f in T[owner == k]:
				if len({*f}) == 3 and not bm.faces.get([vs[i] for i in f]):
					bm.faces.new([vs[i] for i in f])
			bm.normal_update()
			q, near = (P[T[t]] * w).sum(1), np.full(len(p), 9.0)
			for a, b in [(np.array(e.verts[0].co), np.array(e.verts[1].co)) for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle_signed(0) > 0.6]:
				s = np.clip((q - a) @ (b - a) / max((b - a) @ (b - a), 1e-9), 0, 1)
				near = np.minimum(near, np.linalg.norm(q - a - s[:, None] * (b - a), axis=1))
			bm.free()
			c = mix(c, np.minimum(c * 1.35 + 0.06, 1), 0.8 * step(0.03, 0.005, near + 0.03 * (rough(q, 14, 58) - 0.5)))
		picture[ys, xs] = c * (1 - (0.6 if np.mean(color) < 170 else 0.42) * (1 - np.clip(dark[ys, xs], 0, 1)))[:, None]
	done = which >= 0
	print("the picture is", round(done.mean() * 100), "% used,", len(T), "triangles")
	picture[~done] = picture[done].mean(0)
	for _ in range(16):  # run well over its edges, so none shows as a line, nor from afar, when the game shrinks it
		total, count = np.zeros_like(picture), np.zeros((SIZE, SIZE, 1))
		for axis in (0, 1):
			for way in (1, -1):
				total += np.roll(picture * done[..., None], way, axis)
				count += np.roll(done, way, axis)[..., None]
		new = ~done & (count[..., 0] > 0)
		picture[new] = (total / np.maximum(count, 1))[new]
		done |= new
	img = bpy.data.images.new("Colors", SIZE, SIZE)
	img.pixels = np.dstack([np.clip(picture, 0, 1), np.ones((SIZE, SIZE))]).astype(np.float32).ravel()
	os.makedirs(os.path.join(mouse.OUT, "meshes"), exist_ok=True)
	img.filepath_raw, img.file_format = mouse.PICTURE, "PNG"
	img.save()
	for name, (a, b) in at.items():
		mouse.UVS[name] = uvs[a:b]
		bugparts.painted[name] = None, None, picture_id
