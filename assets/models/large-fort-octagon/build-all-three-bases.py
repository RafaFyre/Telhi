# Kept from 2026-12-30: the script that made the square, octagon and first star forts. To run it, copy it into tools/.
# A draft of the Large fort: Rafa's 2026-12-30 reference (a mountain of towers with battleship guns) in the style of the fortress (build-fortress.py):
# leaning rectangular blocks, its turrets propped up on round towers. assets/models/large-fort/LargeFort.blend, reference-view.png, front.png,
# angle.png, back.png, top.png and LargeFort.rbxmx (the same in plain Roblox parts: nothing to upload).
# The first version, all round towers, is kept in assets/models/large-fort-round/.
# It fills the box MegaMap.luau keeps for it: 460 x 360 x 460 studs. The front follows the reference; the sides and the back are laid out by a
# seeded dice. A solid shell for now: no gate, no rooms.
# Run from the Telhi root: blender -b --factory-startup --python-exit-code 1 -P tools/build-large-fort.py [-- octagon | star] [quick | parts]
# octagon, star: its forks on another base, in assets/models/large-fort-octagon/ and -star/. quick: only the reference view. parts: only the .rbxmx
import os, random
SRC = os.path.join(os.path.dirname(os.path.abspath(__file__)), "build-fortress.py")
exec(open(SRC, encoding="utf8").read().split('if "walls" in sys.argv:')[0])  # its helpers, none of its fortress

BASE = next((b for b in ("octagon", "star") if b in sys.argv), "square")
OUT = os.path.join(ROOT, "assets", "models", "large-fort" + ("" if BASE == "square" else "-" + BASE))
os.makedirs(OUT, exist_ok=True)
AIR.clear()
model["name"] = "Large Fort"
rnd = random.Random(7)
STONE, STONE2, SEAM = PALE, WALL, paint("Seam", (98, 98, 98))  # the fortress's own colours
HOLE = paint("Hole", (34, 35, 38))
W, D, H = 460, 460, 360


def drum(name, x, y, z0, z1, r, mat, foot=None):
	turned(name, [(foot or r, z0), (r, z1)], mat, Matrix.Translation((x, y, 0)), 48 if r > 14 else 28 if r > 5 else 14, name == "Tower")


def around(x, y, a, r, z):  # on a round wall, looking out of it at angle a (0: the front, turning to the right)
	return Matrix.Translation((x, y, z)) @ Matrix.Rotation(a, 4, "Z") @ Matrix.Translation((0, -r, 0))


def beam(name, a, b, w, mat=GUN):
	a, b = V(a), V(b)
	f = Matrix.Translation((a + b) / 2) @ (b - a).to_track_quat("Z", "Y").to_matrix().to_4x4()
	box(name, (0, 0, 0), (w, w, (b - a).length), mat, f, 0)


# --- what stands on the roofs. a: the way it points, 0 the front, turning to the right; up: how high the barrels point, in degrees
def heavy(x, y, z, s, a=0.0, guns=2, up=20):  # a battleship's turret; s: half its width
	f = Matrix.Translation((x, y, z)) @ Matrix.Rotation(a, 4, "Z")
	with within("Heavy turret"):
		turned("Barbette", [(s * 1.05, 0), (s * 1.05, s * 0.3)], DARK, f, 32)
		with within("Head"):
			prism("Gunhouse", s * 0.3, (-s, s, -s * 1.05, s * 1.15), s * 1.05, (-s * 0.85, s * 0.85, -s * 0.6, s * 1.05), STEEL, f, 0.3)
			box("Gunhouse roof", (0, s * 0.25, s * 1.08), (s * 1.3, s * 1.3, s * 0.14), DARK, f)
			box("Rangefinder", (0, s * 0.75, s * 1.2), (s * 2.3, s * 0.3, s * 0.28), DARK, f)
			for i in range(guns):
				g = f @ Matrix.Translation(((i - (guns - 1) / 2) * s * (0.62 if guns > 2 else 0.8), -s * 0.7, s * 0.68)) @ Matrix.Rotation(-math.radians(up + (i % 2) * 5), 4, "X")
				box("Mantlet", (0, -s * 0.15, 0), (s * 0.42, s * 0.6, s * 0.42), DARK, g)
				barrel("Heavy gun", (0, 0, 0), s * 1.3, s * 0.17, g)
				barrel("Heavy gun", (0, 0, 0), s * 2.9, s * 0.115, g)


def flak(x, y, z, s=3.0, a=0.0, up=50, guns=2):
	f = Matrix.Translation((x, y, z)) @ Matrix.Rotation(a, 4, "Z")
	with within("Flak"):
		turned("Flak mount", [(s, 0), (s * 0.8, s * 0.5)], DARK, f, 14)
		with within("Head"):
			box("Flak body", (0, s * 0.25, s * 0.95), (s * 1.3, s * 1.3, s * 0.9), STEEL, f)
			for e in (-1, 1):
				box("Flak shield", (e * s * 0.8, -s * 0.3, s * 1.1), (s * 0.5, s * 0.25, s * 1.4), DARK, f)
			for i in range(guns):
				g = f @ Matrix.Translation(((i - (guns - 1) / 2) * s * 0.5, 0, s * 1.2)) @ Matrix.Rotation(-math.radians(up), 4, "X")
				barrel("Flak gun", (0, 0, 0), s * 3, s * 0.12, g)


def crane(x, y, z, s, a=0.0, up=40):  # s: its cab's width; the jib is seven of them long
	f = Matrix.Translation((x, y, z)) @ Matrix.Rotation(a, 4, "Z")
	turned("Crane post", [(s * 0.6, 0), (s * 0.5, s)], DARK, f, 12)
	box("Crane cab", (0, s * 0.4, s * 1.5), (s, s * 1.7, s), STEEL, f)
	c, n = math.cos(math.radians(up)), math.sin(math.radians(up))
	at = lambda t, side, lift: f @ V((side * s * 0.35 * (1 - t * 0.7), -s * (0.3 + 7 * t * c) - n * lift, s * (1.4 + 7 * t * n) + c * lift))
	for side in (-1, 1):
		for lift in (0, 1):
			beam("Jib", at(0, side, lift * s * 0.6), at(1, side, lift * s * 0.15), s * 0.12)
		for i in range(7):
			beam("Jib brace", at(i / 7, side, 0), at((i + 1) / 7, side, s * (0.6 - 0.45 * (i + 1) / 7)), s * 0.08)
	tip = at(1, 0, 0)
	beam("Crane stay", f @ V((0, s * 1.1, s * 2.6)), tip, s * 0.06)
	beam("Crane rope", tip, tip - V((0, 0, s * 3)), s * 0.06)
	box("Hook", tuple(tip - V((0, 0, s * 3.2))), (s * 0.3, s * 0.3, s * 0.5), GUN)


def mast(x, y, z, h, w):  # a lattice mast with a lookout and yards
	at = lambda i, t: V((x, y, z + t * h * 0.8)) + V(((-1, 1, 1, -1)[i % 4], (-1, -1, 1, 1)[i % 4], 0)) * (w / 2 * (1 - 0.6 * t))
	n = 5
	for i in range(4):
		beam("Mast leg", at(i, 0), at(i, 1), w * 0.09)
		for k in range(n):
			beam("Mast brace", at(i + k % 2, k / n), at(i + 1 - k % 2, (k + 1) / n), w * 0.05)
			beam("Mast ring", at(i, (k + 1) / n), at(i + 1, (k + 1) / n), w * 0.05)
	box("Lookout", (x, y, z + h * 0.8), (w * 0.95, w * 0.95, h * 0.05), DARK)
	box("Lookout hut", (x, y, z + h * 0.86), (w * 0.55, w * 0.55, h * 0.08), STEEL)
	for t, long in ((0.55, 2.4), (0.72, 1.8), (0.94, 1.1)):
		beam("Yard", (x - w * long / 2, y, z + h * t), (x + w * long / 2, y, z + h * t), w * 0.07)
	for e in (-0.25, 0, 0.25):
		beam("Aerial", (x + e * w, y, z + h * 0.88), (x + e * w, y, z + h * (1 if e == 0 else 0.96)), w * 0.05)


# --- the towers
def tower(x, y, top, r, z0=0.0, crown=None, a=0.0, slots=None, juts=False):  # a: the way it faces; juts: hung on a wall at z0 instead of standing on it
	crown = crown or rnd.choice(("corbel", "band", "band", "lip"))
	mat = rnd.choice((STONE, STONE, STONE2))
	h = top - z0
	wide = lambda z: r * (1 if juts else 1 + 0.05 * (top - z) / h)  # its wall leans in a little
	drum("Tower", x, y, z0, top, r, mat, None if juts else r * 1.05)
	if juts:
		for i in range(3):
			drum("Jut", x, y, z0 - (i + 1) * r * 0.45, z0 - i * r * 0.45, r * (0.86 - i * 0.24), STONE2 if i % 2 else SEAM)
	below = top
	if crown == "corbel":  # a wider head on brackets
		tall = min(r * 0.8, 13)
		drum("Crown", x, y, top - tall, top + 0.4, r * 1.13, mat)
		drum("Crown band", x, y, top - tall * 0.42, top - tall * 0.42 + 0.7, r * 1.15, SEAM)
		n = max(10, int(r * 1.3))
		for i in range(n):
			box("Bracket", (0, 0.1, 0), (r * 2.2 / n, r * 0.16, tall * 0.45), SEAM, around(x, y, i * math.tau / n, r * 1.05, top - tall - tall * 0.2), 0)
		below = top - tall - r * 0.25
		r2 = r * 1.13
	elif crown == "band":
		for d in (0.28, 0.46):
			drum("Band", x, y, top - r * d - 0.8, top - r * d, r * 1.045, SEAM)
		below, r2 = top - r * 0.55, r
	else:
		below, r2 = top - 1.5, r
	drum("Lip", x, y, top - 0.6, top + 0.9, r2 * 1.03, DARK)
	drum("Roof", x, y, top, top + 1.0, r2 * 0.97, SEAM)
	for i in range(1, int((below - z0) / 24) + 1):  # courses
		drum("Course", x, y, below - i * 24, below - i * 24 + 0.5, wide(below - i * 24) + 0.25, SEAM)
	if slots is None:
		slots = rnd.random() < 0.35 and r > 10
	if slots:  # a row of tall recesses under the head
		tall, n = min(r * 0.9, h * 0.3), 7
		for i in range(n):
			box("Recess", (0, 0, 0), (r * 0.13, 0.9, tall), HOLE if i % 2 else SEAM, around(x, y, a + (i - (n - 1) / 2) * 0.24, wide(below - tall * 1.12) + 0.1, below - tall * 0.62), 0)
	for turn in (-0.55, 0.55) if r > 12 else (0,):  # lit slits, as on the fortress's watchtower
		for z in (below - r * (1.4 if slots else 0.5) - 5, below - r * (1.4 if slots else 0.5) - 23):
			if z > z0 + 5:
				f = around(x, y, a + turn, wide(z), z)
				box("Slit frame", (0, 0, 0), (2.5, 0.9, 4.5), DARK, f, 0)
				box("Slit", (0, -0.2, 0), (1.6, 0.9, 3.6), GLOW, f, 0)
	return top + 1.0


# --- the blocks
STOREYS = [(190, 62), (150, 108), (112, 156), (76, 204)]  # half its width at the foot, its roof
FLOORS = [0, 62, 108, 156]
STAND = [(20, 26), (17, 26), (14, 28), (11, 26)]  # the round towers on its corners: how wide, how far over its roof


def slab(u0, u1, y, back, z0, top, mat=None, lean=0.07, rows=None):  # a leaning block out of a wall, its front at y, on the side AT is turned to
	e = lean * (top - z0)
	b = block("Bastion", z0, (u0 - e, u1 + e, y - e, back), top, (u0, u1, y, back), mat or rnd.choice((WALL, PALE)), 1.6)
	wide = u1 - u0
	if wide > 14:
		ribs(b, "front", (0.05, 0.95), 2.4, 1.2)
	n = max(1, int(wide / 8))
	us = [(i + 1) / (n + 1) for i in range(n)]
	for z in rows or ([top - 11] if top - z0 < 45 else [top - 11, top - 21] if rnd.random() < 0.5 else [top - 14]):
		slits(b, "front", z, us, (3.6, 1.3))
	if back - y > 14:
		for side in ("left", "right"):
			slits(b, side, top - 11, (0.35,) if side == "right" else (0.65,), (3, 1.3))
	return b


def hung(u0, u1, y, back, z0, top):  # a box hanging out of a wall on a slanted foot
	b = block("Bastion", z0, (u0, u1, y, back), top, (u0, u1, y, back), PALE, 1.4)
	prism("Bastion foot", z0 - 5, (u0 + 2, u1 - 2, y + 6, back), z0, (u0, u1, y, back), DARK)
	n = max(2, int((u1 - u0) / 7))
	slits(b, "front", (z0 + top) / 2, [(i + 1) / (n + 1) for i in range(n)], (3.4, 1.2))


def machine_guns(u0, u1, y, z, r=2.8):  # three of the fortress's on a roof's edge
	for i in range(3):
		turret(u0 + (u1 - u0) * (i + 0.5) / 3, y, z, r, drum=0.7, name="Machine gun")


def stand(x, y, top, r, z0=0.0, gun="dome", turn=0.0, up=25, guns=2, crown=None, slots=False, juts=False):  # a turret propped up on a round tower
	z = tower(x, y, top, r, z0, crown or rnd.choice(("corbel", "band")), turn, slots, juts)
	if gun == "heavy":
		heavy(x, y, z, r * 0.7, turn, guns, up)
	else:
		turret(x, y, z, r * 0.78, Matrix.Rotation(turn, 4, "Z"), 0.55, guns)


def dress(level, half, roof, reach, n):  # blocks along a storey's side, a round tower with its turret where two of them meet
	z0, small, u = FLOORS[level], (1, 0.88, 0.75, 0.6)[level], -reach
	end = -u
	while end - u > 14 * small:
		wide = min(rnd.uniform(30, 58) * small, end - u)
		if end - u - wide < 34 * small:
			wide = end - u
		y, top = -half - rnd.uniform(4, 18) * small, roof + rnd.uniform(-10, 20) * small
		slab(u, u + wide, y, -half + 12, z0, top)
		mid = u + wide / 2
		kind = n % 5
		if kind in (0, 3) and wide > 22:
			machine_guns(u + 2, u + wide - 2, y + 5, top)
		elif kind == 1:
			stand(mid, y + 9 * small, top + 16 * small, 11 * small, top - 1, "heavy", rnd.uniform(-0.3, 0.3), rnd.uniform(15, 32), rnd.choice((1, 2, 3)))
		elif kind == 2:
			crane(mid, y + 9 * small, top, 5.5, rnd.uniform(-0.8, 0.8), 42)
		else:
			mast(mid + 5, y + 10 * small, top, 28, 7), flak(mid - 5, y + 7 * small, top, 4, rnd.uniform(-0.4, 0.4))
		if n % 3 == 1 and wide > 24 and top - z0 > 40:
			hung(mid - wide * 0.3, mid + wide * 0.3, y - 6 * small, y + 6, z0 + 14, z0 + 26)
		u += wide
		if u < end:
			r = rnd.uniform(9, 14) * small
			stand(u + r, -half - 5 * small, max(top, roof) + rnd.uniform(10, 24) * small, r, z0, "heavy" if n % 2 else "dome", rnd.uniform(-0.3, 0.3), rnd.uniform(15, 35))
			u += 2 * r
		n += 1


def octagon(level, half, roof):  # a storey with eight sides, a round tower on each corner. half: from its middle to a side
	global AT
	z0, top, side = FLOORS[level], half - 6, math.tan(math.pi / 8)
	r, over = STAND[level]
	for i in range(4):  # four slabs through the middle fill it
		AT = Matrix.Rotation(i * math.pi / 4, 4, "Z")
		block("Storey", max(z0 - 1, 0), (-half * side, half * side, -half, half), roof, (-half * side, half * side, -top, top), WALL, 2)
	AT = Matrix()
	for i in range(8):
		out = (i + 0.5) * math.pi / 4  # 0: the front's right corner
		far = (half - 2) / math.cos(math.pi / 8)
		tall, wide, gun, turn, up, guns = {(0, 7): (84, r, "heavy", -0.5, 26, 2), (2, 7): (170, 17, "heavy", -1.25, 12, 1), (2, 1): (216, 15, "heavy", 0.95, 32, 2), (3, 6): (238, 12, "heavy", -0.7, 45, 2)}.get(
			(level, i), (roof + over * (0.55 + 0.25 * ((i + level) % 3)), r, "heavy" if (i + level) % 2 else "dome", out, 30, 2))
		stand(far * math.sin(out), -far * math.cos(out), tall, wide, z0, gun, turn, up, guns, "corbel")
	for i in range(1, 8):  # the front is laid out by hand
		AT = Matrix.Rotation(i * math.pi / 4, 4, "Z")
		dress(level, half, roof, half * side - r * 0.8, i + level)
	AT = Matrix()


def octagon_fronts(h2, h3, h4):  # what the reference shows of the upper storeys, on their narrower fronts
	z2 = FLOORS[1]
	slab(-46, 14, -h2 - 16, -h2 + 12, z2, 122, PALE, rows=[110, 98]), machine_guns(-44, 12, -h2 - 10, 122, 3.2)
	stand(33, -h2 - 9, 142, 12, z2, "heavy", 0.75, 22, crown="corbel")
	slab(-32, 8, -h3 - 15, -h3 + 12, 108, 172, WALL, rows=[158, 146]), flak(-22, -h3 - 7, 172, 4, -0.5), flak(-2, -h3 - 7, 172, 4, 0.4)
	stand(24, -h3 - 8, 186, 10, 108, "dome", 0.4)
	slab(-26, 24, -h4 - 11, -h4 + 12, 156, 196, PALE), machine_guns(-24, 22, -h4 - 5, 196, 3)


def tri(corner_, a, b, z1):  # an upright three-sided block, square at its first corner; from the ground to z1
	c, a, b = (V((*p, 0)) for p in (corner_, a, b))
	u, v = a - c, b - c
	assert abs(u.normalized().dot(v.normalized())) < 1e-6, "not square"
	y, z = v.normalized(), -u.normalized()
	f = Matrix.Translation((a + b) / 2 + V((0, 0, z1 / 2))) @ Matrix((y.cross(z), y, z)).transposed().to_4x4()
	draw(roblox("Bastion", f, (z1, v.length, u.length), DARK, "Wedge", True, Matrix()))


def facet(p, q, z1, trim=0, flag=False):  # the leaning wall from p to q, seen with p on the left
	global AT
	p, q = V((*p, 0)), V((*q, 0))
	way, keep_ = q - p, AT
	AT = keep_ @ Matrix.Translation((p + q) / 2) @ Matrix.Rotation(math.atan2(way.y, way.x), 4, "Z")
	w = way.length / 2 - trim
	b = block("Bastion", 0, (-w, w, -0.08 * z1, 6), z1 + 0.1, (-w, w, 0, 6), WALL, 1.8)
	n = max(1, int(w / 5))
	slits(b, "front", z1 - 10, [(i + 1) / (n + 1) for i in range(n)], (3.6, 1.3))
	if w > 20:
		ribs(b, "front", (0.2, 0.5, 0.8) if not flag else (0.12, 0.88), 2.4, 1.2)
	if flag:
		banner(0, -4.6, z1 - 14, 15, 22)
	AT = keep_


def star(half, roof):  # a star fortress: a square with an arrowhead on each corner and a lower point before each side
	global AT
	far, out, in_, low = 213, 196, 104, 42  # an arrowhead's tip and its shoulders; how high the points stand
	block("Storey", 0, (-half, half, -half, half), roof, (-half, half, -half, half), WALL, 0)
	box("Storey roof", (0, 0, roof), (2 * half, 2 * half, 0.4), DARK, bevel=0)
	for i in range(4):
		AT = Matrix.Rotation(i * math.pi / 2, 4, "Z")
		tip, s1, s2, mid = (far, -far), (in_, -out), (out, -in_), ((in_ + out) / 2, -(in_ + out) / 2)  # the corner to the right of this side
		tri(mid, tip, s1, roof), tri(mid, tip, s2, roof), tri((in_, -in_), s1, s2, roof)
		facet(s1, tip, roof, 3), facet(tip, s2, roof, 3), facet((in_, -half), s1, roof), facet(s2, (half, -in_), roof)
		q = math.pi / 4
		stand(far - 1, 1 - far, roof + 15, 9.5, 0, "dome", q, crown="corbel")
		stand(*s1, roof + 11, 8, 0, "dome", 0.1, crown="band"), stand(*s2, roof + 11, 8, 0, "dome", 2 * q - 0.1, crown="band")
		stand(162, -162, roof + 24, 18, roof - 1, "heavy", q + (0.15, -0.2, 0.1, -0.15)[i], 26, (2, 3, 2, 3)[i], "corbel")
		for x, y in ((128, -184), (184, -128)):
			flak(x, y, roof, 4.5, 0.2 if x < 150 else 1.4)
		foot, point = 54, 217
		for s in (-1, 1):
			tri((0, -half), (s * foot, -half), (0, -point), low)
			a, b = (s * foot, -half), (0, -point)
			facet(*((a, b) if s < 0 else (b, a)), low, 3, i == 0)
			facet(*(((-in_, -half), (-foot, -half)) if s < 0 else ((foot, -half), (in_, -half))), roof)
			stand(s * foot, -half - 1, roof + 13, 8.5, 0, "dome", s * 0.3, crown="band")
		stand(0, 1 - point, low + 14, 9, 0, "dome", 0, crown="corbel")
		stand(0, -half - 20, low + 30, 15, low - 1, "heavy", 0.3 if i == 0 else 0, 34, 4 if i == 0 else 2, "band", True)
	AT = Matrix()


# --- the keep, the same on every base: the great block with the triple turret, the slab beside it with its gun tower, the mast behind
def the_keep():
	keep = block("Keep", 203, (-62, 24, -56, 44), 272, (-56, 20, -50, 38), WALL, 2.4)
	ribs(keep, "front", (0.03, 0.34, 0.66, 0.97), 3, 1.6), ribs(keep, "left", (0.04, 0.35, 0.65, 0.96), 3, 1.6)
	slits(keep, "front", 258, (0.12, 0.19, 0.26, 0.42, 0.5, 0.58, 0.74, 0.81, 0.88), (3.4, 1.4)), slits(keep, "left", 258, (0.12, 0.2, 0.27, 0.42, 0.5, 0.58, 0.73, 0.8, 0.88), (3.4, 1.4))
	hung(-36, 0, -61, -45, 226, 246); machine_guns(-34, -2, -56, 246, 2.6)
	stand(-14, -26, 312, 24, 271, "heavy", -0.55, 36, 3, "corbel")
	crown_ = block("Keep", 271, (-46, 14, -14, 32), 300, (-43, 11, -12, 29), PALE, 1.8)
	slits(crown_, "left", 290, (0.25, 0.5, 0.75)), slits(crown_, "back", 290, (0.2, 0.4, 0.6, 0.8))
	mast(2, 14, 300, H - 300, 15); crane(-38, 6, 300, 6, -1.0, 45)
	bow = block("Keep", 203, (22, 66, -48, 58), 284, (24, 61, -43, 53), PALE, 2)
	ribs(bow, "right", (0.04, 0.35, 0.65, 0.96), 3, 1.4), slits(bow, "right", 270, (0.12, 0.2, 0.28, 0.43, 0.5, 0.57, 0.72, 0.8, 0.88), (3.4, 1.4))
	stand(44, -50, 300, 16, 203, "heavy", 0.5, 42, 2, "band", True); crane(48, -18, 284, 6.5, 1.3, 38)
	stand(-58, 40, 282, 11, 203, "dome", -2.4), stand(62, 56, 292, 12, 203, "heavy", 2.5, 30)
	slits(keep, "back", 258, (0.3, 0.45, 0.6, 0.75), (3.4, 1.4)), slits(bow, "back", 268, (0.45, 0.65), (3.4, 1.4))
	stand(-14, 44, 268, 14, 203, "heavy", math.pi, 28)


def square():
	global AT
	for level, (half, roof) in enumerate(STOREYS):
		z0, top = FLOORS[level], half - 6
		b = block("Storey", max(z0 - 1, 0), (-half, half, -half, half), roof, (-top, top, -top, top), WALL, 2)
		r, over = STAND[level]
		for i, (sx, sy) in enumerate(((-1, -1), (1, -1), (1, 1), (-1, 1))):
			tall = {(3, 0): 236, (2, 1): 214}.get((level, i), roof + over * (0.6 + 0.3 * ((i + level) % 3)))
			out = math.atan2(sx, -sy)
			stand(sx * (half - 3), sy * (half - 3), tall, r, z0, "heavy" if (i + level) % 2 == 0 or level > 1 and i < 2 else "dome", out + (0.15 if sx > 0 else -0.05), 30, crown="corbel")

	# --- the front, as in the reference: from its foot up
	stand(-86, -203, 80, 20, 0, "heavy", -0.5, 26, crown="corbel")
	stand(-40, -204, 90, 10, 0, "dome", -0.1)
	stand(33, -205, 86, 18, 0, "heavy", 0.3, 38, 4, "band", True)
	stand(100, -203, 74, 13, 0, "dome", 0.5)
	slab(-158, -112, -208, -180, 0, 74); mast(-146, -196, 74, 40, 9); flak(-122, -200, 74, 4, -0.5)
	slab(-66, -51, -206, -180, 0, 66); mast(-58, -198, 66, 20, 5)
	slab(-28, 12, -200, -180, 0, 58, WALL, rows=[50])
	slab(54, 86, -212, -180, 0, 70, PALE, rows=[62]); crane(70, -200, 70, 6, 0.9, 42)
	slab(116, 162, -206, -180, 0, 80); machine_guns(118, 160, -200, 80)

	stand(30, -162, 140, 12, 62, "heavy", 0.75, 22, crown="corbel")
	stand(-66, -164, 124, 11, 62, "dome", -0.4)
	stand(94, -162, 126, 12, 62, "dome", 0.5)
	slab(-48, 16, -168, -140, 62, 122, PALE, rows=[110, 98]); machine_guns(-46, 14, -162, 122, 3.2)
	slab(-120, -80, -166, -140, 62, 112); flak(-108, -158, 112, 4.5, -0.6); flak(-92, -158, 112, 4.5, -0.3)
	slab(46, 80, -166, -140, 62, 116); crane(64, -154, 116, 5, 0.8, 45)
	slab(110, 126, -160, -140, 62, 104); flak(118, -152, 104, 4, 0.7)

	stand(-62, -122, 170, 17, 108, "heavy", -1.25, 12, 1, "corbel")
	stand(26, -122, 184, 10, 108, "dome", 0.4)
	slab(-42, 12, -130, -100, 108, 172, WALL, rows=[158, 146]); flak(-32, -122, 172, 4, -0.5); flak(2, -122, 172, 4, 0.4)
	slab(40, 76, -128, -100, 108, 168, PALE); machine_guns(42, 74, -122, 168)
	slab(-94, -80, -120, -100, 108, 146); flak(-87, -112, 146, 3.6, -0.7)
	block("Bastion", 150, (74, 112, -100, -16), 200, (76, 110, -98, -18), PALE, 1.6)

	stand(8, -84, 214, 8, 156, "dome", 0.2)
	stand(62, -82, 220, 9, 156, "dome", 0.5)
	slab(-60, -4, -90, -66, 156, 196, PALE); machine_guns(-54, -8, -84, 196, 3)
	slab(20, 52, -90, -66, 156, 208); flak(28, -82, 208, 4, 0.1); flak(44, -82, 208, 4, 0.5)
	the_keep()  # here, or the dice fall otherwise and its sides change
	for side, turned_ in enumerate((RIGHT, BACK, LEFT)):
		AT = turned_
		for level, (half, roof) in enumerate(STOREYS):
			dress(level, half, roof, half - STAND[level][0] - 6, side)
	AT = Matrix()
	for x, y in ((-34, -214.5), (72, -221)):  # as the fortress's
		banner(x + 26 if x < 0 else x, y + 8 if x < 0 else y, 44 if x < 0 else 56, 20, 32)


# --- the base and the storeys on it
if BASE == "square":
	square()
else:
	STOREYS[:] = [(196, 62), (155, 108), (120, 156), (92, 204)]
	if BASE == "star":
		STOREYS[:2] = [(158, 54), (140, 108)]
		FLOORS[1] = 54
		star(*STOREYS[0])
	else:
		slab(-34, 10, -208, -180, 0, 58, WALL, rows=[50]), banner(-12, -213.5, 43, 20, 32)
		stand(-46, -205, 90, 11, 0, "dome", -0.1), stand(30, -206, 86, 18, 0, "heavy", 0.3, 38, 4, "band", True)
		slab(48, 64, -206, -180, 0, 68, PALE)
	for level, storey in enumerate(STOREYS):
		if level or BASE == "octagon":
			octagon(level, *storey)
	octagon_fronts(*(half for half, _ in STOREYS[1:]))
	the_keep()

# --- its size, its parts, its pictures
bpy.context.view_layer.update()
shell = [o.matrix_world @ V(c) for o in scene.objects if o.type == "MESH" and o.name.split(".")[0] in ("Tower", "Crown", "Storey", "Bastion", "Keep", "Lip", "Aerial") for c in (v.co for v in o.data.vertices)]
low, top = V([min(p[i] for p in shell) for i in range(3)]), V([max(p[i] for p in shell) for i in range(3)])
count = lambda it: sum(map(count, it["kids"])) if "kids" in it else 1
names = [o.name.split(".")[0] for o in scene.objects]
print("large fort:", count(model), "Roblox parts,", names.count("Tower"), "towers,", names.count("Gunhouse"), "heavy turrets,", names.count("Turret dome"), "domed turrets, size", [round(v) for v in top - low])
assert max(-low.x, top.x) <= W / 2 + 1 and max(-low.y, top.y) <= D / 2 + 1 and top.z <= H + 1, "out of its box on the mega map"
write(model, os.path.join(OUT, "LargeFort.rbxmx"))
if "parts" in sys.argv:
	sys.exit()

studio([(x, y, 0) for x, y in ((-20, -250), (-8, -256), (6, -248), (16, -260))])
cam.data.clip_start, cam.data.clip_end = 10, 5000  # nearer, the roofs flicker through their rims
VIEWS = [("reference-view", (-30, -600, 14), (0, 0, 186), (-0.75, -1, 1.0), 47, 1000, 1196)]
if "quick" not in sys.argv:
	VIEWS += [("front", (0, -1150, 150), (0, 0, 165), (-0.6, -1, 1.1), 72, 1280, 1120), ("back", (560, 900, 330), (0, 0, 150), (0.9, 0.7, 1.1), 65, 1280, 1120),
		("top", (-420, -620, 800), (0, 0, 120), (-0.6, -1, 1.1), 65, 1280, 1120), ("plan", (0, -2, 1500), (0, 0, 0), (-0.6, -1, 1.1), 80, 1120, 1120), ("angle", (-620, -860, 300), (0, 0, 150), (0.35, -1, 1.0), 65, 1280, 1120)]
for name, at, to, light, lens, w, h in VIEWS:
	cam.data.lens, scene.render.resolution_x, scene.render.resolution_y = lens, w, h
	look(at, to, light)
	scene.render.filepath = os.path.join(OUT, name + ".png")
	bpy.ops.render.render(write_still=True)
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "LargeFort.blend"), compress=True)
