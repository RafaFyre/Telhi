# The game's Large fort, from build-large-fort.py's plain parts (about 29,000, far too many): what is seen is fused into a few meshes, coloured by one small
# picture of its colours; what heroes bump into is unseen boxes; the crates and drums are one mesh a kind. Makes
#   assets/models/large-fort-star/upload/: LF_*.obj and LF_Palette.png, to upload (ids.txt there: name = rbxassetid://..., one a line)
#   src/server/LargeFort.rbxmx, once every one of them has its ID: Outside, always there, and Inside, which MegaMap.luau brings when a hero is near
# With huge after the --, the same for build-huge-fort.py's: HF_*, assets/models/huge-fort/upload/, HugeFort.rbxmx. Its elevators' cars and doors stay parts, to be moved.
# The guns' houses and barrels are meshes of their own, HF_* for both forts; src/shared/LargeGuns.luau and HugeGuns.luau say where each stands and how far it can turn
# (FortGuns.luau fires them).
# Run from the Telhi root: blender -b --factory-startup --python-exit-code 1 -P tools/export-large-fort.py -- parts [huge]
import collections, os, re, sys
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__))
FORT_, PRE = ("Huge", "HF_") if "huge" in sys.argv else ("Large", "LF_")
BUILD = os.path.join(HERE, f"build-{FORT_.lower()}-fort.py")
exec(open(BUILD, encoding="utf8").read().split('if "parts" in sys.argv:')[0].replace("__file__", repr(BUILD)))
sys.path.insert(0, HERE)
import matte

UP = os.path.join(OUT, "upload")
os.makedirs(UP, exist_ok=True)
MOST = 9500  # triangles a mesh
RED = tuple(map(int, re.search(r"enemy = Color3.fromRGB\((\d+), (\d+), (\d+)\)", open(os.path.join(ROOT, "src", "shared", "Config.luau"), encoding="utf8").read()).groups()))  # the defenders'
LARGE = {"Bastion", "Tower", "Storey", "Keep", "Floor", "Crown", "Roof", "Bastion foot", "Rib", "Front slab", "Great tower", "Gatehouse", "Deck", "Bridge deck", "Flute back", "Pillar"}  # drawn in full however far; the rest gets simpler with distance
big = lambda p: re.sub(r" \d+$", "", p["name"]) in LARGE

# --- the parts, sorted
drawn, hits, kept, moving, placed, goods_ = [], [], [], [], [], {}  # drawn: (part, inside?)
mounts = []  # the guns that turn


# --- the guns. A gun's frame: on the axis it turns about, as high as its barrels are hung, -z where they point. s: the size it was built to
MODELS = {"Heavy turret": ("Heavy", 0.7), "Turret": ("Turret", 0.0), "Flak": ("Flak", 0.0)}  # its kind, and how far before the axis its barrels are hung
AS = {"Heavy": 20.0, "Turret": 10.0, "Flak": 7.0}  # the size its meshes are made in
is_barrel = lambda p: re.search(r"gun( muzzle)?$|antlet$", p["name"]) is not None


def mount(it):
	kind, ahead = MODELS[it["name"]]
	parts = next(k for k in it["kids"] if k["name"] == "Head")["kids"]
	named = lambda n: next(p for p in parts if p["name"] == n)
	axis = next(k for k in it["kids"] if k["name"] != "Head")["cf"].translation
	if kind == "Heavy":
		s = named("Gunhouse roof")["size"].x / 1.3
		high = named("Gunhouse roof")["cf"].translation.y - 0.4 * s
	elif kind == "Turret":
		s, high = named("Turret mantlet")["size"].x / 1.15, named("Aim")["cf"].translation.y
	else:
		s = named("Flak body")["size"].x / 1.3
		high = named("Flak body")["cf"].translation.y + 0.25 * s
	muzzles = [p for p in parts if p["name"].endswith("muzzle")]
	first = max(muzzles, key=lambda p: (V((axis.x, high, axis.z)) - p["cf"].translation).length)
	out = sum((p["cf"].translation for p in muzzles), V()) / len(muzzles) - axis
	turn = math.atan2(-out.x, -out.z)
	bore = first["cf"].to_3x3() @ V((1, 0, 0))
	return {"kind": kind, "guns": len(muzzles) // (2 if kind == "Heavy" else 1), "s": s, "at": V((axis.x, high, axis.z)), "turn": turn, "up": math.asin(min(1, abs(bore.y))),
		"ahead": ahead, "parts": [p for p in parts if p["name"] != "Aim"], "own": [k for k in it["kids"] if k["name"] != "Head"]}


def sort(it, inside_):
	if "at" in it:
		placed.append((it["name"], it["at"]))
		goods_.setdefault(it["name"], (it["at"].inverted(), it["kids"]))
	elif it.get("tags") == "Elevator":  # what moves; its shaft is as any wall
		moving.append({**it, "kids": [k for k in it["kids"] if "kids" in k]})
		for k in it["kids"]:
			if "kids" not in k:
				sort(k, inside_)
	elif "tags" in it:
		kept.append(it)
	elif not inside_ and it["name"] in MODELS:  # those in the rooms are only to look at
		mounts.append(mount(it))
		for k in mounts[-1]["own"]:
			sort(k, inside_)
	elif "kids" in it:
		for k in it["kids"]:
			sort(k, inside_)
	elif it["solid"] == "FortMass" or it["name"] in ("FortMass", "Aim"):
		pass  # only for bugs, or for guns that fire
	else:
		if it["solid"] and it["name"] != "FortMass":
			hits.append((it, inside_))
		if it.get("clear", 0) < 1:
			drawn.append((it, inside_))
		if "light" in it:
			kept.append(it)


for i, k in enumerate(model["kids"]):
	sort(k, i >= OUTSIDE)


# --- a part's faces: rings of corners, counterclockwise from outside
def solid(kind, size):
	def turned_out(vs, fs):
		vs = [V(v) for v in vs]
		mid = sum(vs, V()) / len(vs)
		out = []
		for f in fs:
			n = (vs[f[1]] - vs[f[0]]).cross(vs[f[2]] - vs[f[0]])
			out.append([vs[i] for i in (f if n.dot(vs[f[0]] - mid) > 0 else f[::-1])])
		return out
	if kind in ("Block", "Wedge", "CornerWedge"):
		vs = [(-0.5, -0.5, -0.5), (0.5, -0.5, -0.5), (0.5, -0.5, 0.5), (-0.5, -0.5, 0.5)]
		if kind == "Block":
			vs += [(x, 0.5, z) for x, _, z in vs]
			fs = [(0, 1, 2, 3), (4, 5, 6, 7), *((i, (i + 1) % 4, (i + 1) % 4 + 4, i + 4) for i in range(4))]
		elif kind == "Wedge":
			vs, fs = [(x, y, z) for x in (-0.5, 0.5) for y, z in ((-0.5, -0.5), (-0.5, 0.5), (0.5, 0.5))], [(0, 1, 2), (3, 4, 5), *((i, (i + 1) % 3, (i + 1) % 3 + 3, i + 3) for i in range(3))]
		else:
			vs, fs = vs + [(0.5, 0.5, -0.5)], [(0, 1, 2, 3), *((i, (i + 1) % 4, 4) for i in range(4))]
	elif kind == "Cylinder":
		r = size[1] / 2
		n = 32 if r > 14 else 20 if r > 5 else 12 if r > 1.2 else 8 if r > 0.3 else 6
		ring_ = [(0.5 * math.cos(i * math.tau / n), 0.5 * math.sin(i * math.tau / n)) for i in range(n)]
		vs = [(a, *c) for a in (-0.5, 0.5) for c in ring_]
		fs = [tuple(range(n)), tuple(range(n, 2 * n)), *((i, (i + 1) % n, (i + 1) % n + n, i + n) for i in range(n))]
	else:  # a ball
		n, m = 14, 8
		vs = [(0, -0.5, 0)] + [(0.5 * math.sin(j * math.pi / m) * math.cos(i * math.tau / n), -0.5 * math.cos(j * math.pi / m), 0.5 * math.sin(j * math.pi / m) * math.sin(i * math.tau / n)) for j in range(1, m) for i in range(n)] + [(0, 0.5, 0)]
		fs = [(0, 1 + i, 1 + (i + 1) % n) for i in range(n)] + [(len(vs) - 1, len(vs) - 1 - n + i, len(vs) - 1 - n + (i + 1) % n) for i in range(n)]
		fs += [(1 + j * n + i, 1 + j * n + (i + 1) % n, 1 + (j + 1) * n + (i + 1) % n, 1 + (j + 1) * n + i) for j in range(m - 2) for i in range(n)]
	return turned_out(vs, fs)


class Cover:  # what can hide a face: is each of some points in one of these parts?
	def __init__(self, parts):
		self.parts = [p for p in parts if min(p["size"]) > 0.05]
		self.mat = np.array([np.array(p["cf"].inverted()) for p in self.parts])
		self.half = np.array([[v / 2 for v in p["size"]] for p in self.parts])
		reach = [[sum(abs(p["cf"][i][j]) * p["size"][j] / 2 for j in range(3)) for i in range(3)] for p in self.parts]
		mid = np.array([p["cf"].translation[:] for p in self.parts])
		self.low, self.high = mid - reach, mid + reach

	def hides(self, points):
		return (len(points) < 50 or self.hides_(points[::len(points) // 6])) and self.hides_(points)  # most of what shows does so at one of a few points

	def hides_(self, points):
		left = points
		for i in np.nonzero(((self.low <= points.max(0)) & (self.high >= points.min(0))).all(1))[0]:
			q = left @ self.mat[i][:3, :3].T + self.mat[i][:3, 3]
			h, kind = self.half[i], self.parts[i]["kind"]
			u = q / h
			if kind == "Block":
				ok = (np.abs(u) <= 1.0001).all(1)
			elif kind == "Cylinder":  # as it's drawn, with flat sides
				ok = (np.abs(u[:, 0]) <= 1.0001) & (u[:, 1] ** 2 + u[:, 2] ** 2 <= 0.93)
			elif kind == "Ball":
				ok = (u ** 2).sum(1) <= 0.9
			elif kind == "Wedge":
				ok = (np.abs(u) <= 1.0001).all(1) & (u[:, 1] <= u[:, 2])
			else:
				ok = (np.abs(u) <= 1.0001).all(1) & (u[:, 1] <= u[:, 0]) & (u[:, 1] <= -u[:, 2])
			left = left[~ok]
			if not len(left):
				return True
		return False


def rounded(p):  # a statue's piece, finer than solid()'s: [(corners, their normals or none)], a cylinder narrowing as its "cone" says
	x, r = p["size"].x, p["size"].y / 2
	n, m = 28, 14
	if p["kind"] == "Ball":
		rows = [(-r * math.cos(j * math.pi / m), r * math.sin(j * math.pi / m)) for j in range(m + 1)]
	else:
		a, b, *leans = p.get("cone", (1, 1, 0, 0))
		rows = [(-x / 2, r * a), (x / 2, r * b)]
	spot = lambda row, i: V((row[0], row[1] * math.cos(i * math.tau / n), row[1] * math.sin(i * math.tau / n)))
	out = []
	for low, high in zip(rows, rows[1:]):
		def normal(q, i):
			if p["kind"] == "Ball":
				return q.normalized()
			t = leans[q.x > 0]
			return V((math.sin(t), math.cos(t) * math.cos(i * math.tau / n), math.cos(t) * math.sin(i * math.tau / n)))
		for i in range(n):
			ring_ = [(spot(row, k), k) for row, k in ((low, i), (high, i), (high, i + 1), (low, i + 1)) if not (row[1] < 1e-6 and k > i)]
			out.append(([q for q, _ in ring_], [normal(q, k) for q, k in ring_]))
	if p["kind"] != "Ball":
		out += [([spot(rows[0], i) for i in range(n)], None), ([spot(rows[1], -i) for i in range(n)], None)]
	for ps, ns in out:  # counterclockwise from outside
		if (ps[1] - ps[0]).cross(ps[2] - ps[0]).dot(sum(ps, V()) / len(ps)) < 0:
			ps.reverse()
			if ns:
				ns.reverse()
	return out


def faces(parts, cover, ground=False):  # -> (corners, normal or one a corner, colour) of what can be seen of them
	out = []
	for p in parts:
		size, cf = p["size"], p["cf"]
		turn_ = cf.to_3x3()
		if p["name"].startswith("Statue"):
			pieces = [([cf @ q for q in ps], ns and [turn_ @ q for q in ns]) for ps, ns in rounded(p)]
		else:
			pieces = [([cf @ V([a * b for a, b in zip(v, size)]) for v in ring_], None) for ring_ in solid(p["kind"], size)]
		for ps, ns in pieces:
			n = (ps[1] - ps[0]).cross(ps[2] - ps[0])
			if n.length < 1e-7:
				continue
			n.normalize()
			if ground and max(q.y for q in ps) < 0.02:
				continue
			mid = sum(ps, V()) / len(ps)
			spots = [mid]
			for i, a in enumerate(ps):  # a fan of points over it, a stud and a half apart or less, out to its edges
				b = ps[(i + 1) % len(ps)]
				along, deep = min(60, max(2, math.ceil((b - a).length / 1.5))), min(40, max(2, math.ceil((a - mid).length / 1.5)))
				spots += [mid.lerp(a.lerp(b, s / along), min(t / deep, 0.995)) for s in range(along) for t in range(1, deep + 1)]
			if not cover.hides(np.array([q[:] for q in spots]) + np.array(n[:]) * 0.03):
				rgb, glow = colors[p["mat"]]
				out.append((ps, ns or n, RED if p["mat"] is CLOTH else rgb))
	return out


count_ = lambda fs: sum(len(f[0]) - 2 for f in fs)


def split(fs):  # by where they are, into lists of at most MOST triangles
	if count_(fs) <= MOST:
		return [fs]
	mids = np.array([sum(f[0], V())[:] for f in fs]) / np.array([[len(f[0])] for f in fs])
	order = np.argsort(mids[:, np.argmax(np.ptp(mids, 0))])
	return [part for half in (order[:len(fs) // 2], order[len(fs) // 2:]) for part in split([fs[i] for i in half])]


# --- how far each gun can turn: its barrels touch no wall and its shells fly clear of the fort, whether it points 6, 13 or 20 degrees up (FortGuns.luau keeps to that)
STEP = 10  # degrees
FAR = {"Heavy": 3.6, "Turret": 2.4, "Flak": 3.0}  # from the axis to the muzzles
if mounts:
	import time
	began = time.time()
	walls = [p for p, inside_ in drawn if not inside_ and p["kind"] in ("Block", "Cylinder", "Ball") and sorted(p["size"])[1] > 3]
	back_ = np.array([np.array(p["cf"].inverted()) for p in walls], np.float32)
	half_ = np.array([p["size"][:] for p in walls], np.float32) / 2

	middle_, reach_ = np.array([p["cf"].translation[:] for p in walls]), np.linalg.norm(half_, axis=1)
	tops = np.array([p["cf"].translation.y + sum(abs(p["cf"][1][j]) * p["size"][j] / 2 for j in range(3)) for p in walls])

	def struck(others, starts, ways, long):  # which of these rays hit a wall (its box) within `long`
		o = np.einsum("nij,kj->nki", back_[others, :3, :3], starts.astype(np.float32)) + back_[others, None, :3, 3]
		d = np.einsum("nij,kj->nki", back_[others, :3, :3], ways.astype(np.float32))
		d = np.where(np.abs(d) < 1e-9, 1e-9, d)
		a, b = (-half_[others, None] - o) / d, (half_[others, None] - o) / d
		near, far = np.minimum(a, b).max(2), np.maximum(a, b).min(2)
		return ((near <= far) & (far > 0) & (near < long)).any(0).reshape(360 // STEP, -1).any(1)

	still = []
	for m in mounts:
		mine = {id(k) for k in m["own"]}
		at = np.array(m["at"][:])
		others = np.nonzero((tops > at[1]) & np.array([id(p) not in mine for p in walls]))[0]  # they only shoot upward
		ways, side = [], []
		for i in range(360 // STEP):
			a = m["turn"] + math.radians(i * STEP)
			ways += [(-math.sin(a) * math.cos(e), math.sin(e), -math.cos(a) * math.cos(e)) for e in map(math.radians, (6, 13, 20))]
			side += [(math.cos(a), 0, -math.sin(a))] * 3
		ways, side = np.array(ways), np.array(side) * m["s"] * {"Heavy": 0.85, "Turret": 0.45, "Flak": 0.4}[m["kind"]]
		free = ~struck(others, at + side * 0, ways, 1600)
		others = others[np.linalg.norm(middle_[others] - at, axis=1) < reach_[others] + 5 * m["s"]]
		for e in (-1, 1):
			free &= ~struck(others, at + side * e, ways, FAR[m["kind"]] * m["s"])
		n = len(free)
		if not any(free):
			still.append(m)
			continue
		first = min((i for i in range(n) if free[i]), key=lambda i: min(i, n - i))  # it stands turned to there from the start
		lo = hi = 0
		while hi - lo < n and free[(first + hi + 1) % n]:
			hi += 1
		while hi - lo < n and free[(first + lo - 1) % n]:
			lo -= 1
		m["turn"] += math.radians(first * STEP)
		m["lo"], m["hi"] = (-180, 180) if hi - lo >= n - 1 else (lo * STEP, hi * STEP)
		m["lo"], m["hi"] = max(m["lo"], -350), min(m["hi"], 350)
	# by where they stand: the guns that would else fire through another turret or a ledge close above them, neither of which is among the walls here
	TRIM = {(112, -134): (-180, -10), (56, -132): (-210, -130), (-24, -128): (-130, 60), (22, -127): (-55, 90), (-81, -57): (-80, 25), (85, -90): (-70, 75)}
	for m in mounts:
		for (x, z), (lo, hi) in TRIM.items():
			if m not in still and abs(m["at"][0] - x) < 1 and abs(m["at"][2] - z) < 1:
				m["lo"], m["hi"] = max(m["lo"], lo), min(m["hi"], hi)
	for m in still:  # walled in: a part of the fort, as it was
		mounts.remove(m)
		drawn += [(p, False) for p in m["parts"]]
	print("guns:", len(mounts), "turn,", len(still), "never can;", round(time.time() - began), "s; degrees each turns:", sorted(int(m["hi"] - m["lo"]) for m in mounts))


def packed(fs, k=0):  # the same into as few as they need, each about as full
	k = k or math.ceil(count_(fs) * 1.04 / MOST)
	if k == 1:
		return [fs]
	mids = np.array([sum(f[0], V())[:] for f in fs]) / np.array([[len(f[0])] for f in fs])
	order = np.argsort(mids[:, np.argmax(np.ptp(mids, 0))])
	at = np.searchsorted(np.cumsum([len(fs[i][0]) - 2 for i in order]), count_(fs) * (k // 2) / k)
	return packed([fs[i] for i in order[:at]], k // 2) + packed([fs[i] for i in order[at:]], k - k // 2)


# --- the meshes
palette, meshes = {}, {}  # rgb -> its place; name -> {middle, size, ...}
if os.path.exists(os.path.join(UP, PRE + "Palette.png")):  # the colours keep their places, or every mesh uploaded would be out of date
	old = np.array(bpy.data.images.load(os.path.join(UP, PRE + "Palette.png")).pixels[:]).reshape(64, 64, 4)[4::8, 4::8, :3].reshape(-1, 3)
	old = [tuple(int(round(v * 255)) for v in c) for c in old]
	while old and old[-1] == (255, 255, 255):
		old.pop()
	palette = {c: i for i, c in enumerate(old)}
ids = dict(l.strip().split(" = ") for l in open(os.path.join(UP, "ids.txt"))) if os.path.exists(os.path.join(UP, "ids.txt")) else {}
if PRE != "HF_":  # its guns are the Huge fort's
	ids = {**dict(l.strip().split(" = ") for l in open(os.path.join(ROOT, "assets", "models", "huge-fort", "upload", "ids.txt"))), **ids}
gun_mesh = lambda key: ("HF_" if "HF_" + key in ids else PRE) + key  # a size only the Large fort has is its own
GRID = 8  # colours to a side of the picture, each 8 pixels wide


def mesh(name, fs, glow=False):
	if not name.startswith(PRE):  # the Huge fort's, uploaded: only its measures
		points = np.array([p[:] for f in fs for p in f[0]])
		meshes[name] = {"mid": (points.min(0) + points.max(0)) / 2, "size": np.ptp(points, 0), "triangles": count_(fs), "glow": False}
		return
	points = np.array([p[:] for f in fs for p in f[0]])
	low, high = points.min(0), points.max(0)
	mid = (low + high) / 2
	at, vs, vts, vns, lines = {}, [], {}, {}, []
	for ps, n, rgb in fs:
		c = palette.setdefault(rgb, len(palette))
		t = vts.setdefault(c, len(vts) + 1)
		ks = [vns.setdefault(tuple(round(v, 4) for v in q), len(vns) + 1) for q in (n if isinstance(n, list) else [n] * len(ps))]
		own = []
		for p in ps:
			key = tuple(round(a - b, 4) for a, b in zip(p, mid))
			if key not in at:
				vs.append(key)
				at[key] = len(vs)
			own.append(at[key])
		lines += [f"f {own[0]}/{t}/{ks[0]} {own[i]}/{t}/{ks[i]} {own[i + 1]}/{t}/{ks[i + 1]}\n" for i in range(1, len(own) - 1)]
	with open(os.path.join(UP, name + ".obj"), "w", newline="\n") as f:
		f.write(f"o {name}\n" + "".join("v %.4f %.4f %.4f\n" % v for v in vs) + "".join("vt %.5f %.5f\n" % ((c % GRID + 0.5) / GRID, (c // GRID + 0.5) / GRID) for c in vts)
			+ "".join("vn %.4f %.4f %.4f\n" % n for n in vns) + f"g {name}\n" + "".join(lines))
	meshes[name] = {"mid": mid, "size": high - low, "triangles": len(lines), "glow": glow}


for f in os.listdir(UP):
	if f.endswith(".obj"):
		os.remove(os.path.join(UP, f))
where = {"Outside": [], "Inside": []}
heads = [p for m in mounts for p in m["parts"]]  # they hide what's in them, however they turn
shell = Cover([p for p, inside_ in drawn if not inside_] + heads)
whole = Cover([p for p, _ in drawn] + heads)
for place, cover_ in (("Outside", shell), ("Inside", whole)):
	own = [p for p, inside_ in drawn if inside_ == (place == "Inside")]
	seen = lambda test: faces([p for p in own if test(p)], cover_, True)
	sets = {"Glow": seen(lambda p: colors[p["mat"]][1])}
	if place == "Outside":
		sets["Walls"] = seen(lambda p: not colors[p["mat"]][1] and big(p))
		sets["Fittings" if mounts else "Trim"] = seen(lambda p: not colors[p["mat"]][1] and not big(p))
	else:
		sets["Rooms"] = seen(lambda p: not colors[p["mat"]][1])
	for kind, fs in sets.items():
		for i, part in enumerate((packed if kind == "Fittings" else split)(fs)):
			name = f"{PRE}{place}{kind}{i + 1}"
			mesh(name, part, kind == "Glow")
			where[place].append(name)
for name, (back, parts) in goods_.items():
	parts = [{**p, "cf": back @ p["cf"]} for p in parts]
	mesh(PRE + name, faces(parts, Cover(parts)))

if mounts:  # the guns', one house a kind and one set of barrels a kind and number
	AT = Matrix()
	for kind, guns in sorted({(m["kind"], m["guns"]) for m in mounts}):
		n, S = len(model["kids"]), AS[kind]
		if kind == "Heavy":
			globals().get("heavy_", heavy)(0, 0, 0, S, 0, 1, 0)  # (the Huge fort's own wait for their walls)
		elif kind == "Turret":
			globals().get("turret_", turret)(0, 0, 0, S, FRONT, 0.6, guns, "Turret")
		else:
			globals().get("flak_", flak)(0, 0, 0, S, 0, 0, guns)
		m = mount(next(k for k in model["kids"][n:] if k["name"] in MODELS))
		del model["kids"][n:]
		assert abs(m["s"] - S) < 1e-3 and m["up"] < 1e-3, m
		back = (Matrix.Translation(m["at"]) @ Matrix.Rotation(m["turn"], 4, "Y")).inverted()
		parts = [{**p, "cf": back @ p["cf"]} for p in m["parts"]]
		house, barrels = [p for p in parts if not is_barrel(p)], [{**p, "cf": Matrix.Translation((0, 0, m["ahead"] * S)) @ p["cf"]} for p in parts if is_barrel(p)]
		if kind == "Heavy":  # each barrel hung by itself
			barrels = [{**p, "cf": Matrix.Translation(((i - (guns - 1) / 2) * S * (0.62 if guns > 2 else 0.8), 0, 0)) @ p["cf"]} for i in range(guns) for p in barrels]
		if gun_mesh(kind + "House") not in meshes:
			mesh(gun_mesh(kind + "House"), faces(house, Cover(house)))
		mesh(gun_mesh(f"{kind}Guns{guns}"), faces(barrels, Cover(barrels)))
	rows = "".join('\t{ kind = "%s", guns = %d, s = %.3f, at = Vector3.new(%.3f, %.3f, %.3f), turn = %.4f, up = %.4f, lo = %.4f, hi = %.4f },\n' % (m["kind"], m["guns"], m["s"], *m["at"], m["turn"], m["up"], math.radians(m["lo"]), math.radians(m["hi"])) for m in mounts)
	middles = "".join("\t%s = Vector3.new(%.4f, %.4f, %.4f),\n" % (n[3:], *(v / AS[re.match("[A-Z][a-z]+", n[3:])[0]] for v in meshes[n]["mid"])) for n in meshes if re.match("[HL]F_(Heavy|Turret|Flak)(House|Guns)", n))
	with open(os.path.join(ROOT, "src", "shared", f"{FORT_}Guns.luau"), "w", encoding="utf8", newline="\n") as f:
		f.write(f"-- Made by tools/export-large-fort.py: don't edit. The {FORT_} fort's guns, in the fort's own space: their size, where they stand, the way they point at rest, and how\n"
			"-- far they can turn from there, in radians. MIDDLES: of their meshes, for a gun of size 1. FortGuns.luau fires them.\n"
			"return {\n\tMOUNTS = {\n" + rows.replace("\t{", "\t\t{") + "\t},\n\tMIDDLES = {\n" + middles.replace("\t", "\t\t") + "\t},\n}\n")

assert len(palette) <= GRID * GRID
image = bpy.data.images.new("Palette", 64, 64)
pixels = np.ones((64, 64, 4), np.float32)
for rgb, c in palette.items():
	pixels[c // GRID * 8:c // GRID * 8 + 8, c % GRID * 8:c % GRID * 8 + 8, :3] = [v / 255 for v in rgb]
image.pixels.foreach_set(pixels.ravel())
image.filepath_raw, image.file_format = os.path.join(UP, PRE + "Palette.png"), "PNG"
image.save()

print(FORT_, "fort for the game:", len(meshes), "meshes,", {k: v["triangles"] for k, v in meshes.items()})
print(sum(meshes[n]["triangles"] for n in where["Outside"]), "triangles outside,", sum(meshes[n]["triangles"] for n in where["Inside"]), "in the rooms,",
	sum(meshes[PRE + n]["triangles"] for n, _ in placed), "of cargo in", len(placed), "models;", len(hits), "unseen boxes,", sum(i for _, i in hits), "of them inside;", len(kept), "kept as parts;", len(palette), "colours")
assert max(m["triangles"] for m in meshes.values()) <= MOST and max(max(m["size"]) for m in meshes.values()) < 2048
missing = [n for n in [*meshes, PRE + "Palette"] if n not in ids]


# --- the game's file
def seen_part(name, m, cf, collides=False, precise=False, shadow=True):
	frame = "".join(f"<{t}>{cf[i][3]:.4f}</{t}>" for i, t in enumerate("XYZ")) + "".join(f"<R{i}{j}>{cf[i][j]:.6f}</R{i}{j}>" for i in range(3) for j in range(3))
	size = "".join(f"<{t}>{v:.4f}</{t}>" for t, v in zip("XYZ", m["size"]))
	c = colors[GLOW][0] if m["glow"] else (255, 255, 255)
	pre = m["id"][:3]
	solid_, picture = str(collides).lower(), ids.get(pre + "Palette", pre + "Palette")
	return (f'<Item class="MeshPart"><Properties><string name="Name">{name}</string><bool name="Anchored">true</bool><bool name="CanCollide">{solid_}</bool><bool name="CanQuery">{solid_}</bool><bool name="CanTouch">false</bool>'
		f'<bool name="CastShadow">{str(shadow).lower()}</bool><CoordinateFrame name="CFrame">{frame}</CoordinateFrame><Color3uint8 name="Color3uint8">{0xFF000000 | c[0] << 16 | c[1] << 8 | c[2]}</Color3uint8>'
		f'<token name="CollisionFidelity">2</token><token name="RenderFidelity">{int(precise)}</token><token name="Material">{288 if m["glow"] else 816}</token><Content name="MeshId"><url>{ids.get(m["id"], m["id"])}</url></Content>'
		+ ("" if m["glow"] else f'<Content name="TextureID"><url>{picture}</url></Content>') + f'<Vector3 name="InitialSize">{size}</Vector3><Vector3 name="size">{size}</Vector3></Properties>{"" if m["glow"] else matte.paint(picture)}</Item>\n')


folder = lambda name, kids: f'<Item class="Model"><Properties><string name="Name">{name}</string></Properties>{"".join(kids)}</Item>\n'
unseen = lambda p: xml({**p, "name": "Hit", "clear": 1, "solid": True, "mat": DARK})
game = os.path.join(OUT, f"{FORT_}Fort-game.rbxmx") if missing else os.path.join(ROOT, "src", "server", f"{FORT_}Fort.rbxmx")  # the first is only to look at (tools/test-large-fort.mjs)
if missing:
	print("not in the game yet, no ID for:", ", ".join(missing))
for n, m in meshes.items():
	m["id"] = n
at_ = lambda m: Matrix.Translation(m["mid"])
outside = [seen_part(n, meshes[n], at_(meshes[n]), precise="Walls" in n) for n in where["Outside"]] + [xml(k) for k in kept if "tags" in k]
guns_ = []
for i, m in enumerate(mounts):  # HouseN and GunsN: its number in HugeGuns.luau or LargeGuns.luau
	base, k = Matrix.Translation(m["at"]) @ Matrix.Rotation(m["turn"], 4, "Y"), m["s"] / AS[m["kind"]]
	for name, key, f in (("House", m["kind"] + "House", base), ("Guns", f"{m['kind']}Guns{m['guns']}", base @ Matrix.Translation((0, 0, -m["ahead"] * m["s"])) @ Matrix.Rotation(m["up"], 4, "X"))):
		own = meshes[gun_mesh(key)]
		guns_.append(seen_part(f"{name}{i + 1}", {**own, "size": own["size"] * k}, f @ Matrix.Translation(V(own["mid"]) * k)))
if guns_:
	outside.append(folder("Guns", guns_))
inside_ = [unseen(p) for p, i in hits if not i] + [unseen(p) for p, i in hits if i]  # the floors first
inside_ += [seen_part(n, meshes[n], at_(meshes[n]), shadow=False) for n in where["Inside"]] + [xml({**k, "clear": 1}) for k in kept if "light" in k]
inside_ += map(xml, moving)
for name, at in placed:
	m = meshes[PRE + name]
	inside_.append(seen_part(name, m, at @ at_(m), True, shadow=False))
with open(game, "w", encoding="utf8", newline="\n") as f:
	f.write('<roblox version="4">\n' + folder(f"{FORT_}Fort", [folder("Outside", outside), folder("Inside", [folder(str(i // 150 + 1), inside_[i:i + 150]) for i in range(0, len(inside_), 150)])]) + "</roblox>\n")
print("wrote", game, len(outside), "and", len(inside_), "pieces")
