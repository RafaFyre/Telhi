# Cuts a one-piece model (an .stl of shapes merged together) into closed parts along its creases: what tools/cut-mouse-warrior.py and tools/cut-rabbits.py share.
import bmesh, bpy, collections, heapq, math, os
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

DEBUG = os.environ.get('CUTS')
CREASE = 14  # degrees an edge must fold in to hold a part back


def camera(view):  # turn, tilt, middle, width
	az, el, c, s = view
	d = Vector((math.sin(az) * math.cos(el), -math.cos(az) * math.cos(el), math.sin(el)))
	return d, d.to_track_quat("Z", "Y"), Vector(c), s


def read(path):  # its verts, triangles, and edges: the two triangles, the two verts and how it folds (below 0: in)
	bpy.ops.wm.read_factory_settings(use_empty=True)
	bpy.ops.wm.stl_import(filepath=path)
	bm = bmesh.new()
	bm.from_mesh(bpy.context.object.data)
	assert all(len(e.link_faces) == 2 for e in bm.edges), "the .stl isn't closed"
	return (np.array([v.co for v in bm.verts]), np.array([[v.index for v in f.verts] for f in bm.faces]),
		[(e.link_faces[0].index, e.link_faces[1].index, e.verts[0].index, e.verts[1].index, math.degrees(e.calc_face_angle_signed(0))) for e in bm.edges])


def share_out(V, F, E, seed, views):  # each triangle's part: the one with the easiest way to it from its points
	C, tree = V[F].mean(1), BVHTree.FromPolygons(V.tolist(), F.tolist())
	near, part, queue, bad = np.full(len(F), np.inf), np.full(len(F), -1), [], []
	for k, (name, points) in enumerate(seed.items()):
		t = points.split()
		for v, x, y in zip(t[::3], t[1::3], t[2::3]):
			d, q, c, s = camera(views[v])
			i = tree.ray_cast(c + q @ Vector(((float(x) - 450) / 900 * s, (450 - float(y)) / 900 * s, 0)) + d * 500, -d)[2]
			if i is None or part[i] not in (-1, k):
				bad.append((name, v, x, y))
				continue
			near[i], part[i] = 0, k
			heapq.heappush(queue, (0.0, i))
	assert not bad, (bad, "miss him, or are another part's")
	beside = [[] for _ in F]
	for a, b, _, _, fold in E:
		cost = 0.15 * np.linalg.norm(C[a] - C[b]) + max(0, -CREASE - fold)
		beside[a].append((b, cost))
		beside[b].append((a, cost))
	done = set()
	while queue:
		d, i = heapq.heappop(queue)
		if i in done:
			continue
		done.add(i)
		for j, c in beside[i]:
			if d + c < near[j]:
				near[j], part[j] = d + c, part[i]
				heapq.heappush(queue, (d + c, j))
	return part


def settle(part, E):  # takes the teeth off the borders: a triangle with two neighbors of one other part joins it
	near = [[] for _ in part]
	for a, b, *_ in E:
		near[a].append(b)
		near[b].append(a)
	for _ in range(8):
		new = part.copy()
		for i, ns in enumerate(near):
			for n in ns:
				if part[n] != part[i] and sum(part[m] == part[n] for m in ns) >= 2:
					new[i] = part[n]
		if (new == part).all():
			break
		part = new
	return part


def smooth_cuts(V, F, E, part):  # evens the cut lines where no crease guides them
	beside, soft = collections.defaultdict(set), set()
	for a, b, u, v, fold in E:
		if part[a] != part[b]:
			beside[u].add(v)
			beside[v].add(u)
			if fold > -CREASE:
				soft |= {u, v}
	for _ in range(12):
		V = V.copy() if _ == 0 else V
		new = {v: V[v] * 0.5 + np.mean([V[u] for u in beside[v]], axis=0) * 0.5 for v in soft if len(beside[v]) == 2}
		for v, at in new.items():
			V[v] = at
	return V


def piece(name, V, F, part, names, whole, bulges, kind, lip=(), root={}):  # one part's own closed mesh, and where it was cut: neighbor -> the cut's middle, its way out and its radius. lip: neighbors that never move against it: there it's left open, its edge only turned in. root: neighbor -> which way and how far that edge runs on into it instead
	k = names.index(name)
	own = np.flatnonzero(part == k)
	verts, faces, at = [], [], {}
	around = collections.defaultdict(list)
	for f in own:
		for v in F[f]:
			around[v].append(f)
	edges = {(int(F[f][i]), int(F[f][(i + 1) % 3])): f for f in own for i in range(3)}
	for v, fs in around.items():  # a vert where two bits of the part only touch becomes two
		left = set(fs)
		while left:
			fan, new = [left.pop()], len(verts)
			verts.append(V[v])
			while fan:
				f = fan.pop()
				at[f, int(v)] = new
				for i in range(3):
					e = (int(F[f][i]), int(F[f][(i + 1) % 3]))
					g = edges.get(e[::-1]) if v in e else None
					if g in left:
						left.discard(g)
						fan.append(g)
	follow, across = {}, {}
	for f in own:
		faces.append([at[f, int(v)] for v in F[f]])
		for i in range(3):
			a, b = int(F[f][i]), int(F[f][(i + 1) % 3])
			if (b, a) not in edges:
				follow[at[f, b]] = at[f, a]  # the way round that closes it
				across[at[f, b]] = names[part[whole[b, a]]]
	cuts = collections.defaultdict(list)
	while follow:
		loop = [next(iter(follow))]
		while (n := follow.pop(loop[-1])) != loop[0]:
			loop.append(n)
		P = np.array([verts[i] for i in loop])
		mid = P.mean(0)
		out = np.cross(P - mid, np.roll(P, -1, 0) - mid).sum(0)
		out /= max(np.linalg.norm(out), 1e-9)
		wide = np.linalg.norm(P - mid, axis=1).mean()
		to = collections.Counter(across[i] for i in loop).most_common(1)[0][0]
		if DEBUG and len(loop) > 12:
			print(name, len(loop), 'round', mid.round(1), 'out', out.round(2), 'wide', wide.round(1), dict(collections.Counter(across[i] for i in loop)))
		cuts[to].append((len(loop), Vector(mid), Vector(out), wide))
		if to in lip:
			inward = {i: np.zeros(3) for i in loop}
			for f in faces[:len(own)]:
				n = np.cross(verts[f[1]] - verts[f[0]], verts[f[2]] - verts[f[0]])
				for i in f:
					if i in inward:
						inward[i] -= n
			ring = list(range(len(verts), len(verts) + len(loop)))
			verts.extend(verts[i] + (root[across[i]] if across[i] in root else inward[i] / max(np.linalg.norm(inward[i]), 1e-9)) for i in loop)
			for j in range(len(loop)):
				m = (j + 1) % len(loop)
				faces += [[loop[j], loop[m], ring[m]], [loop[j], ring[m], ring[j]]]
			continue
		bulge = bulges.get((kind(name), kind(to)), 0) if len(loop) > 12 else 0
		rings, last = (4 if bulge else 2), loop
		for i in range(1, rings):
			t = i / rings * math.pi / 2
			shrink, off = (math.cos(t) * 0.88, math.sin(t) * bulge * wide) if bulge else (1 - i / rings, 0)
			ring = list(range(len(verts), len(verts) + len(loop)))
			verts.extend(mid + (P - mid) * shrink + out * off)
			for j in range(len(loop)):
				m = (j + 1) % len(loop)
				faces += [[last[j], last[m], ring[m]], [last[j], ring[m], ring[j]]]
			last = ring
		verts.append(mid + out * bulge * wide)
		faces += [[last[j], last[(j + 1) % len(loop)], len(verts) - 1] for j in range(len(loop))]
	return verts, faces, {n: max(c)[1:] if len(c) == 1 else max(c, key=lambda x: x[0])[1:] for n, c in cuts.items()}


def tube(path, radii, around=16, ways=None):  # a closed rod along the points. ways: how each ring faces, else as the points run
	verts, faces = [], []
	for i, (p, w) in enumerate(zip(path, radii)):
		d = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
		q = d.to_track_quat("Z", "Y")
		if ways:  # no twist from ring to ring
			x = (Vector((0, 1, 0)) - ways[i] * ways[i].y).normalized()
			q = Matrix((x, ways[i].cross(x), ways[i])).transposed().to_quaternion()
		verts += [p + q @ Vector((math.cos(j * math.tau / around) * w, math.sin(j * math.tau / around) * w, 0)) for j in range(around)]
	for i in range(len(path) - 1):
		for j in range(around):
			a, b = i * around + j, i * around + (j + 1) % around
			faces += [[a, b, b + around], [a, b + around, a + around]]
	n = len(verts)
	verts += [path[0], path[-1]]
	faces += [[n, (j + 1) % around, j] for j in range(around)] + [[n + 1, n - around + j, n - around + (j + 1) % around] for j in range(around)]
	return verts, faces


def add(mesh, more):
	n = len(mesh[0])
	mesh[0].extend(more[0])
	mesh[1].extend([[i + n for i in f] for f in more[1]])


def ball_fit(P):  # the middle and radius of the ball the points lie on
	x = np.linalg.lstsq(np.c_[2 * P, np.ones(len(P))], (P ** 2).sum(1), rcond=None)[0]
	return x[:3], math.sqrt(x[3] + x[:3] @ x[:3])


def ball(mid, radius, around=24, along=14):
	path = [Vector(mid) + Vector((0, 0, -radius * math.cos(i * math.pi / along))) for i in range(1, along)]
	v, f = tube(path, [radius * math.sin(i * math.pi / along) for i in range(1, along)], around)
	v[-2], v[-1] = Vector(mid) - Vector((0, 0, radius)), Vector(mid) + Vector((0, 0, radius))
	return v, f
