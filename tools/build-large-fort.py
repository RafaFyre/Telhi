# A draft of the Large fort: Rafa's 2026-12-30 reference (a mountain of towers with battleship guns) in the style of the fortress (build-fortress.py):
# leaning rectangular blocks, its turrets propped up on round towers, on a star fortress's base (Rafa's pick of three; the square and the octagon are kept in
# assets/models/large-fort/ and large-fort-octagon/). Makes assets/models/large-fort-star/: LargeFort.blend, LargeFort.rbxmx (the same in plain
# Roblox parts: nothing to upload) and the pictures in VIEWS and INSIDE, and cut.png and cut-angle.png with all before CUT_AT taken away.
# It fills the box MegaMap.luau keeps for it: 460 x 360 x 460 studs. The front follows the reference; the sides and the back are laid out by a
# seeded dice. It is hollow: four halls one over another, the keep's two rooms, cover of the game's own cargo, a double ramp up through them all, a door from each onto the roof below.
# Run from the Telhi root: blender -b --factory-startup --python-exit-code 1 -P tools/build-large-fort.py [-- parts | cut front ...]
# parts: only the .rbxmx. Names of pictures: only those, and no .blend.
import os, random, xml.etree.ElementTree as ET
SRC = os.path.join(os.path.dirname(os.path.abspath(__file__)), "build-fortress.py")
exec(open(SRC, encoding="utf8").read().split('if "walls" in sys.argv:')[0])  # its helpers, none of its fortress

OUT = os.path.join(ROOT, "assets", "models", "large-fort-star")
os.makedirs(OUT, exist_ok=True)
AIR.clear()
model["name"] = "Large Fort"
rnd = random.Random(7)
STONE, STONE2, SEAM = PALE, WALL, paint("Seam", (98, 98, 98))  # the fortress's own colours
HOLE = paint("Hole", (34, 35, 38))
W, D, H = 460, 460, 360


def drum(name, x, y, z0, z1, r, mat, foot=None):
	turned(name, [(foot or r, z0), (r, z1)], mat, Matrix.Translation((x, y, 0)), 48 if r > 14 else 28 if r > 5 else 14, name == "Tower")


def hit(at, size, frame=None, kind="Block", turn=UPRIGHT):  # unseen: what heroes bump into, for the pieces that are only drawn
	roblox("Hit", (frame or Matrix()) @ Matrix.Translation(at), size, DARK, kind, True, turn)["clear"] = 1


bare = turret


def turret(x, y, z, r, turn=FRONT, drum=1.0, guns=2, name="Turret"):
	bare(x, y, z, r, turn, drum, guns, name)
	hit((x, y, z + r * (drum + 0.8) / 2), (r * (drum + 0.8), r * 2.1, r * 2.1), None, "Cylinder", ROUND)


def around(x, y, a, r, z):  # on a round wall, looking out of it at angle a (0: the front, turning to the right)
	return Matrix.Translation((x, y, z)) @ Matrix.Rotation(a, 4, "Z") @ Matrix.Translation((0, -r, 0))


def beam(name, a, b, w, mat=GUN):
	a, b = V(a), V(b)
	f = Matrix.Translation((a + b) / 2) @ (b - a).to_track_quat("Z", "Y").to_matrix().to_4x4()
	box(name, (0, 0, 0), (w, w, (b - a).length), mat, f, 0)


# --- what stands on the roofs. a: the way it points, 0 the front, turning to the right; up: how high the barrels point, in degrees
def heavy(x, y, z, s, a=0.0, guns=2, up=20):  # a battleship's turret; s: half its width
	f = Matrix.Translation((x, y, z)) @ Matrix.Rotation(a, 4, "Z")
	hit((0, 0, s * 0.68), (s * 2, s * 1.36, s * 2.2), f)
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
	hit((x, y, top - 1), (4, 2 * r2, 2 * r2), None, "Cylinder", ROUND)  # to the roof's top, and as wide as the head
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
STOREYS = [(158, 54), (140, 108), (120, 156), (92, 204)]  # half its width at the foot, its roof
FLOORS = [0, 54, 108, 156]
THICK = 14  # its walls
STAND = [(20, 26), (17, 26), (14, 28), (11, 26)]  # the round towers on its corners: how wide, how far over its roof


def fence(a, b, z):  # a rail along a roof's edge
	a, b = V((*a, z)), V((*b, z))
	long = (b - a).length
	if long < 3:
		return
	f = Matrix.Translation((a + b) / 2) @ Matrix.Rotation(math.atan2(b.y - a.y, b.x - a.x), 4, "Z")
	for h in (1.2, 2.2):  # an ant is 3.6 studs to the top of its head
		box("Rail", (0, 0, h), (long, 0.35, 0.3), STEEL, f, 0)
	hit((0, 0, 1.2), (long, 2.4, 0.4), f)
	n = max(1, round(long / 9))
	for i in range(n + 1):
		box("Rail post", (long * (i / n - 0.5), 0, 1.1), (0.45, 0.45, 2.2), STEEL, f, 0)


def slab(u0, u1, y, back, z0, top, mat=None, lean=0.07, rows=None):  # a leaning block out of a wall, its front at y, on the side AT is turned to
	e = lean * (top - z0)
	b = block("Bastion", z0, (u0 - e, u1 + e, y - e, back), top, (u0, u1, y, back), mat or rnd.choice((WALL, PALE)), 1.6)
	fence((u0 + 1, y + 1), (u1 - 1, y + 1), top)
	for u in (u0 + 1, u1 - 1):
		fence((u, y + 1), (u, back), top)
	half, roof = next((h, z) for h, z in STOREYS if back == 12 - h)  # the storey it stands against: whichever roof is the higher has a rail on that side
	if top > roof + 1:
		fence((u0 + 1, back - 1), (u1 - 1, back - 1), top)
	elif top < roof - 1:
		fence((u0, 7 - half), (u1, 7 - half), roof)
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
	fence((u0 + 0.6, y + 0.6), (u1 - 0.6, y + 0.6), top)
	n = max(2, int((u1 - u0) / 7))
	slits(b, "front", (z0 + top) / 2, [(i + 1) / (n + 1) for i in range(n)], (3.4, 1.2))


def machine_guns(u0, u1, y, z, r=2.8):  # three of the fortress's on a roof's edge
	for i in range(3):
		turret(u0 + (u1 - u0) * (i + 0.5) / 3, y, z, r, drum=0.7, name="Machine gun")


def stand(x, y, top, r, z0=0.0, gun="dome", turn=0.0, up=25, guns=2, crown=None, slots=False, juts=False):  # a turret propped up on a round tower
	z = tower(x, y, top, r, z0, crown or rnd.choice(("corbel", "band")), turn, slots, juts)
	if gun == "heavy":
		heavy(x, y, z, r * 0.7, turn, guns, up)
		if r >= 14 and crown == "corbel":  # room to walk round the gun
			ring_ = [(x + r * 1.08 * math.cos(i * math.pi / 8), y + r * 1.08 * math.sin(i * math.pi / 8)) for i in range(17)]
			for a, b in zip(ring_, ring_[1:]):
				fence(a, b, z)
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


def doorway(z0, low, z1, high, half, tall, lip=0):  # a wall facing the front with a door in its middle, open from side to side of it
	t = tall / (z1 - z0)
	at = tuple(a + (b - a) * t for a, b in zip(low, high))
	for x0, x1 in ((0, -half), (half, 1)):
		pick = lambda q: (q[0], -half, q[2], q[3]) if x0 == 0 else (half, q[1], q[2], q[3])
		block("Storey", z0, pick(low), z0 + tall, pick(at), WALL, 0)
	block("Storey", z0 + tall, at, z1, high, WALL, lip)
	for s in (-1, 1):
		box("Door frame", (s * (half + 0.6), low[2] - 0.2, z0 + tall / 2), (1.6, 2.4, tall), DARK)
	box("Door frame", (0, low[2] - 0.2, z0 + tall + 0.6), (2 * half + 3.4, 2.8, 1.6), DARK)


def octagon(level, half, roof):  # a storey with eight sides, a round tower on each corner. half: from its middle to a side
	global AT
	z0, top, side = FLOORS[level], half - 6, math.tan(math.pi / 8)
	r, over = STAND[level]
	low, high = (-half * side, half * side, -half, THICK - half), (-half * side, half * side, -top, THICK - half)
	for i in range(8):
		AT = Matrix.Rotation(i * math.pi / 4, 4, "Z")
		if i == 4:  # the way out onto the roof below
			doorway(z0, low, roof, high, 6, 16, 2)
		else:
			block("Storey", z0, low, roof, high, WALL, 2)
	AT = Matrix()
	plate(half - THICK + 1, roof - 3, roof - 0.4, WALL, [STAIRWELL]), plate(half - THICK + 1, roof - 0.4, roof, DARK, [STAIRWELL])
	for i in range(8):
		out = (i + 0.5) * math.pi / 4  # 0: the front's right corner
		far = (half - 2) / math.cos(math.pi / 8)
		tall, wide, gun, turn, up, guns = {(2, 7): (170, 17, "heavy", -1.25, 12, 1), (2, 1): (216, 15, "heavy", 0.95, 32, 2), (3, 6): (238, 12, "heavy", -0.7, 45, 2)}.get(
			(level, i), (roof + over * (0.55 + 0.25 * ((i + level) % 3)), r, "heavy" if (i + level) % 2 else "dome", out, 30, 2))
		stand(far * math.sin(out), -far * math.cos(out), tall, wide, z0, gun, turn, up, guns, "corbel")
	for i in range(1, 8):  # the front is laid out by hand
		AT = Matrix.Rotation(i * math.pi / 4, 4, "Z")
		reach = half * side - r * 0.8
		before, kids = set(scene.objects), len(model["kids"])
		dress(level, half, roof, reach, i + level)
		if i == 4:  # the dice still fall, so the other sides stay as they were picked, but here two blocks flank the door
			for o in set(scene.objects) - before:
				bpy.data.objects.remove(o)
			del model["kids"][kids:]
			dice = rnd.getstate()
			for u0, u1 in ((-reach, -10), (10, reach)):
				slab(u0, u1, -half - 10, 12 - half, z0, roof + 6, PALE)
			rnd.setstate(dice)
	AT = Matrix()


def octagon_fronts(h2, h3, h4):  # what the reference shows of the upper storeys, on their narrower fronts
	z2 = FLOORS[1]
	slab(-46, 14, -h2 - 16, -h2 + 12, z2, 122, PALE, rows=[110, 98]), machine_guns(-44, 12, -h2 - 10, 122, 3.2)
	stand(33, -h2 - 9, 142, 12, z2, "heavy", 0.75, 22, crown="corbel")
	slab(-32, 8, -h3 - 15, -h3 + 12, 108, 172, WALL, rows=[158, 146]), flak(-22, -h3 - 7, 172, 4, -0.5), flak(-2, -h3 - 7, 172, 4, 0.4)
	stand(24, -h3 - 8, 186, 10, 108, "dome", 0.4)
	slab(-26, 24, -h4 - 11, -h4 + 12, 156, 196, PALE), machine_guns(-24, 22, -h4 - 5, 196, 3)


def tri(corner_, a, b, z1, z0=0, mat=None):  # an upright three-sided block, square at its first corner
	c, a, b = (V((*p, 0)) for p in (corner_, a, b))
	u, v = a - c, b - c
	assert abs(u.normalized().dot(v.normalized())) < 1e-6, "not square"
	y, z = v.normalized(), -u.normalized()
	f = Matrix.Translation((a + b) / 2 + V((0, 0, (z0 + z1) / 2))) @ Matrix((y.cross(z), y, z)).transposed().to_4x4()
	draw(roblox("Bastion", f, (z1 - z0, v.length, u.length), mat or DARK, "Wedge", True, Matrix()))


def plate(a, z0, z1, mat, holes=(), square=False):  # a floor, a from its middle to its sides: eight, or four
	s = a if square else a * math.tan(math.pi / 8)
	for b in [(-a, a, -s, s)] + ([] if square else [(-s, s, -a, -s), (-s, s, s, a)]):
		for x0, x1, y0, y1, _, _ in cut((*b, z0, z1), less=holes):
			box("Floor", ((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), (x1 - x0, y1 - y0, z1 - z0), mat, bevel=0, solid=True)
	if not square:
		for x in (-1, 1):
			for y in (-1, 1):
				end = max((h[3] for h in holes if x > 0 and y > 0 and h[1] > s and h[3] > s), default=None)
				if end is None:
					tri((x * s, y * s), (x * a, y * s), (x * s, y * a), z1, z0, mat)
					continue
				far = a - (end - s)  # a hole reaches into this corner, up to y = end: a strip with the hole in it, and a corner on each side of that
				for x0, x1, y0, y1, _, _ in cut((s, far, s, end, z0, z1), less=holes):
					box("Floor", ((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), (x1 - x0, y1 - y0, z1 - z0), mat, bevel=0, solid=True)
				tri((far, s), (a, s), (far, end), z1, z0, mat), tri((s, end), (far, end), (s, a), z1, z0, mat)


def facet(p, q, z1, trim=0, flag=False, gate=False):  # the leaning wall from p to q, seen with p on the left
	global AT
	p, q = V((*p, 0)), V((*q, 0))
	way, keep_ = q - p, AT
	AT = keep_ @ Matrix.Translation((p + q) / 2) @ Matrix.Rotation(math.atan2(way.y, way.x), 4, "Z")
	w = way.length / 2 - trim
	b = 0, (-w, w, -0.08 * z1, 6), z1 + 0.1, (-w, w, 0, 6)
	if gate:  # the fortress's vault door, and the wall round it
		at = -0.08 * (z1 - 20)
		for x0, x1 in ((-w, -12), (12, w)):
			block("Bastion", 0, (x0, x1, -0.08 * z1, 6), 20, (x0, x1, at, 6), WALL, 0)
		block("Bastion", 20, (-w, w, at, 6), z1 + 0.1, (-w, w, 0, 6), WALL, 1.8)
		vault(-5)
	else:
		block("Bastion", *b, WALL, 1.8)
	fence((-w, 1.2), (w, 1.2), z1 + 0.1)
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
	plate(half, 0, FLOOR, STEEL, square=True)
	plate(half, roof - 3, roof - 0.4, WALL, [STAIRWELL], True), plate(half, roof - 0.4, roof, DARK, [STAIRWELL], True)
	for i in range(4):
		AT = Matrix.Rotation(i * math.pi / 2, 4, "Z")
		tip, s1, s2, mid = (far, -far), (in_, -out), (out, -in_), ((in_ + out) / 2, -(in_ + out) / 2)  # the corner to the right of this side
		for z0, z1, mat in ((0, FLOOR - 0.05, STEEL), (roof - 3, roof - 0.4, WALL), (roof - 0.4, roof, DARK)):
			tri(mid, tip, s1, z1, z0, mat), tri(mid, tip, s2, z1, z0, mat), tri((in_, -in_), s1, s2, z1 - 0.02, z0, mat)
		for b in cut((-in_, in_, -half, THICK - half, 0, roof - 0.5), less=[(x - 12, x + 12, -half - 1, 0, 0, 20) for x in (-79, 79)] if i == 0 else ()):
			box("Storey", *zip(*(((b[k] + b[k + 1]) / 2, b[k + 1] - b[k]) for k in (0, 2, 4))), WALL, bevel=0, solid=True)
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
			facet(*(((-in_, -half), (-foot, -half)) if s < 0 else ((foot, -half), (in_, -half))), roof, gate=i == 0)
			stand(s * foot, -half - 1, roof + 13, 8.5, 0, "dome", s * 0.3, crown="band")
		fence((-foot, 1.2 - half), (foot, 1.2 - half), roof)
		stand(0, 1 - point, low + 14, 9, 0, "dome", 0, crown="corbel")
		stand(0, -half - 20, low + 30, 15, low - 1, "heavy", 0.3 if i == 0 else 0, 34, 4 if i == 0 else 2, "band", True)
	AT = Matrix()


# --- the keep: the great block with the triple turret, the slab beside it with its gun tower, the mast behind
def the_keep():
	global AT
	low, high = (-62, 24, -56, 44), (-56, 20, -50, 38)
	keep = 203, low, 272, high
	block("Keep", 203, (-62, 24, -56, -43), 272, (-56, 20, -50, -43), WALL, 2.4), block("Keep", 203, (-62, 24, 31, 44), 272, (-56, 20, 31, 38), WALL, 2.4)
	AT = LEFT
	doorway(203, (-31, 43, -62, -49), 272, (-31, 43, -56, -49), 6, 17, 2.4)
	AT = Matrix()
	for z0, z1, mat in ((269, 271.6, WALL), (271.6, 272, DARK), (235.5, 238, STEEL)):
		box("Floor", (-17.5, -6, (z0 + z1) / 2), (63, 74, z1 - z0), mat, bevel=0, solid=True)
	doors = [(13, 30, 0, 12, 204, 218), (13, 30, -26, -16, 238, 251), (13, 30, 29, 37, 272, 282)]  # from the ramps: into both rooms and onto the roof
	for b in ((14, 24, -43, 31, 203, 271.5), (24, 29, -43, 53, 203, 284)):
		for c in cut(b, less=doors):
			box("Keep", *zip(*(((c[k] + c[k + 1]) / 2, c[k + 1] - c[k]) for k in (0, 2, 4))), PALE, bevel=0, solid=True)
	box("Floor", (19, -6, 271.75), (10, 74, 0.5), DARK, bevel=0)
	fence((-55, -49), (19, -49), 272), fence((-55, 37), (19, 37), 272), fence((-55, -49), (-55, 37), 272)
	ribs(keep, "front", (0.03, 0.34, 0.66, 0.97), 3, 1.6), ribs(keep, "left", (0.04, 0.35, 0.65, 0.96), 3, 1.6)
	slits(keep, "front", 258, (0.12, 0.19, 0.26, 0.42, 0.5, 0.58, 0.74, 0.81, 0.88), (3.4, 1.4)), slits(keep, "left", 258, (0.12, 0.2, 0.27, 0.42, 0.5, 0.58, 0.73, 0.8, 0.88), (3.4, 1.4))
	hung(-36, 0, -61, -45, 226, 246); machine_guns(-34, -2, -56, 246, 2.6)
	stand(-14, -26, 312, 24, 271, "heavy", -0.55, 36, 3, "corbel")
	crown_ = block("Keep", 271, (-46, 14, -14, 32), 300, (-43, 11, -12, 29), PALE, 1.8)
	slits(crown_, "left", 290, (0.25, 0.5, 0.75)), slits(crown_, "back", 290, (0.2, 0.4, 0.6, 0.8))
	fence((-42, 28), (10, 28), 300), fence((-42, -11), (-42, 28), 300), fence((10, -11), (10, 28), 300)
	mast(2, 14, 300, H - 300, 15); crane(-38, 6, 300, 6, -1.0, 45)
	bow = 203, (22, 66, -48, 58), 284, (24, 61, -43, 53)
	block("Keep", 203, (24, 66, -48, -36), 284, (24, 61, -43, -36), PALE, 2), block("Keep", 203, (24, 66, 47, 58), 284, (24, 61, 47, 53), PALE, 2)
	block("Keep", 203, (55, 66, -36, 47), 284, (55, 61, -36, 47), PALE, 2)
	for z0, z1, mat in ((281, 283.6, WALL), (283.6, 284, DARK)):
		box("Floor", (42, 5.5, (z0 + z1) / 2), (26, 83, z1 - z0), mat, bevel=0, solid=True)
	for a, b in (((25, -42), (60, -42)), ((60, -42), (60, 52)), ((25, 52), (60, 52)), ((25, -42), (25, 52))):
		fence(a, b, 284)
	ribs(bow, "right", (0.04, 0.35, 0.65, 0.96), 3, 1.4), slits(bow, "right", 270, (0.12, 0.2, 0.28, 0.43, 0.5, 0.57, 0.72, 0.8, 0.88), (3.4, 1.4))
	stand(44, -50, 300, 16, 203, "heavy", 0.5, 42, 2, "band", True); crane(48, -18, 284, 6.5, 1.3, 38)
	stand(-58, 40, 282, 11, 203, "dome", -2.4), stand(62, 56, 292, 12, 203, "heavy", 2.5, 30)
	slits(keep, "back", 258, (0.3, 0.45, 0.6, 0.75), (3.4, 1.4)), slits(bow, "back", 268, (0.45, 0.65), (3.4, 1.4))
	stand(-14, 50, 268, 14, 203, "heavy", math.pi, 28)


# --- the inside
STAIRWELL = (42.5, 53.5, -14, 40, -999, 999)
MIDS = [28, 81, 132, 180]  # where a storey's ramp turns: its gallery's height
TRUNK = (-14, -26)  # the shaft that feeds the triple turret from the magazine


def climb(z0, zm, z1, end=40, slim=0):  # two flights, one beside the other, and the landing between them. slim: how much room to leave beside the first
	ramp("Ramp", (36 + slim / 2, 40, z0), (36 + slim / 2, -16, zm), 10 - slim, STEEL), ramp("Ramp", (48, -16, zm), (48, end, z1), 10, STEEL)
	box("Landing", (42, -21, zm - 0.5), (22, 10, 1), STEEL, bevel=0, solid="FortRoom")
	fence((31.5, -25.5), (52.5, -25.5), zm)


BUSY = []  # what stands on the floors, as (x0, x1, y0, y1, z): the cover keeps clear of it


def busy(x, y, w, d, z):
	BUSY.append((x - w / 2, x + w / 2, y - d / 2, y + d / 2, z))


def gallery(sides, a, inner, z, wall=0):  # a floor along the walls, open in the middle (or walled off, up to the height wall), with a bridge to the ramps' landing
	global AT
	w = math.tan(math.pi / sides)
	for i in range(sides):
		AT = Matrix.Rotation(i * math.tau / sides, 4, "Z")
		box("Gallery", (0, -(a + inner) / 2, z - 0.8), (2 * a * w, a - inner, 1.6), WALL, bevel=0, solid="FortRoom")
		box("Gallery edge", (0, -inner + 0.2, z - 0.9), (2 * inner * w, 0.6, 2.2), DARK, bevel=0)
		edge = inner * w - 0.6
		for u0, u1 in ((-edge, -26), (-16, edge)) if i * 4 == sides else ((-edge, edge),):  # the right side's gap is the bridge
			if wall:
				box("Room wall", ((u0 + u1) / 2, -inner - 0.8, (z + wall) / 2), (u1 - u0 + (1.2 if u0 == -edge and u1 == edge else 0.6), 1.6, wall - z), PALE, bevel=0, solid="FortRoom")
			else:
				fence((u0, -inner - 0.6), (u1, -inner - 0.6), z)
		if wall and i * 4 == sides:
			box("Room wall", (-21, -inner - 0.8, (z + 13 + wall) / 2), (10, 1.6, wall - z - 13), PALE, bevel=0, solid="FortRoom")
			for u in (-26.4, -15.6):
				box("Door frame", (u, -inner - 0.8, z + 6.5), (1, 2.4, 13), DARK, bevel=0)
		for u in (-edge, 0) if sides == 8 else (-edge, -edge / 2, 0, edge / 2):
			if i * 4 != sides or u != 0:
				yield AT @ V((u, -inner - 2.5, 0))
	AT = Matrix()
	box("Bridge", ((53 + inner) / 2, -21, z - 0.5), (inner - 53, 10, 1), STEEL, bevel=0, solid="FortRoom")
	for y in (-25.6, -16.4):
		fence((53, y), (inner, y), z)


def columns(at, z0, z1):
	for p in at:
		busy(p.x, p.y, 3, 3, z0)
		box("Column", (p.x, p.y, (z0 + z1) / 2), (4, 4, z1 - z0), PALE, solid="FortRoom")
		for z in (z0 + 1, z1 - 1):
			box("Column band", (p.x, p.y, z), (5.2, 5.2, 2), DARK, bevel=0)


# --- the furniture, to the measure of the ant (Models/Bugs/Ant.rbxmx): 3.6 studs to the top of its head, 4.4 with its antennae, its knees at 0.95, its elbows at 1.6
def bunks(x0, x1, y, z, turn=0):  # three beds high, a row of them from x0 to x1; turn: 1 along Y instead, x and y swapped
	n = int((x1 - x0) / 4.6)
	way = Matrix.Rotation(math.pi / 2, 4, "Z") if turn else Matrix()
	c = V(((x0 + x1) / 2, y, 0)) if not turn else V((y, (x0 + x1) / 2, 0))
	busy(c.x, c.y, *((x1 - x0, 5) if not turn else (5, x1 - x0)), z)
	for i in range(n):
		f = Matrix.Translation((c.x, c.y, z)) @ way @ Matrix.Translation(((x1 - x0) * ((i + 0.5) / n - 0.5), 0, 0))
		hit((0, 0, 3.1), (1.9, 6.2, 4.9), f)
		for h in (0.6, 2.9, 5.2):
			box("Bunk", (0, 0, h), (1.9, 4.9, 0.25), DARK, f, 0), box("Blanket", (0, -0.5, h + 0.25), (1.8, 3.7, 0.25), CLOTH, f, 0)
		for e in (-2.45, 2.45):
			box("Bunk end", (0, e, 3.1), (1.9, 0.15, 6.2), STEEL, f, 0)


def shells(x0, x1, y, z, tall=3.2):  # rounds for the guns, standing in a rack: 6.5 for the great ones', whose bores they fit, 3.2 for the domed turrets'
	t = tall * 0.19
	n = int((x1 - x0) / (t * 3))
	busy((x0 + x1) / 2, y, x1 - x0, 3 * t, z)
	for i in range(n):
		at = Matrix.Translation((x0 + (x1 - x0) * (i + 0.5) / n, y, z))
		turned("Shell", [(t, 0), (t, tall * 0.65)], BRASS, at, 10)
		turned("Shell tip", [(t, tall * 0.65), (t * 0.7, tall * 0.85), (t * 0.15, tall)], GUN, at, 10)
	hit(((x0 + x1) / 2, y, z + tall / 2), (x1 - x0, tall, 2 * t))
	box("Rack", ((x0 + x1) / 2, y - t * 1.2, z + tall * 0.35), (x1 - x0, 0.25, 0.4), DARK, bevel=0)


def table(x, y, z, w, d, top=None):
	busy(x, y, w + 2, d + 2, z), hit((x, y, z + 0.8), (w, 1.6, d))
	box("Table", (x, y, z + 1.5), (w, d, 0.2), top or STEEL, bevel=0), box("Table foot", (x, y, z + 0.7), (w * 0.8, d * 0.4, 1.4), DARK, bevel=0)


def seat(x, y, z, back=1):  # back: which way along Y its back is
	box("Seat", (x, y, z + 0.5), (1.2, 1.2, 1), STEEL, bevel=0), box("Seat back", (x, y + back * 0.6, z + 1.3), (1.2, 0.2, 2), DARK, bevel=0)


def bench(x, y, z, long):  # a mess table with a bench on each side
	table(x, y, z, long, 2)
	for e in (-1.8, 1.8):
		box("Bench", (x, y + e, z + 0.85), (long, 0.8, 0.2), STEEL, bevel=0), box("Bench foot", (x, y + e, z + 0.38), (long * 0.8, 0.3, 0.75), DARK, bevel=0)


def workbench(x, y, z, long):  # along Y, with a vice and a tool box on it
	busy(x, y, 3.5, long + 1, z), hit((x, y, z + 0.86), (2.5, 1.72, long + 0.3))
	box("Workbench", (x, y, z + 0.8), (2.2, long, 1.6), STEEL, bevel=0), box("Workbench top", (x, y, z + 1.65), (2.5, long + 0.3, 0.15), BRASS, bevel=0)
	box("Tool box", (x, y + long * 0.3, z + 2), (0.8, 1.4, 0.6), DARK, bevel=0), box("Vice", (x, y - long * 0.3, z + 1.95), (0.7, 0.5, 0.5), GUN, bevel=0)


def drape(x, y, top, wide, tall):  # a banner hung flat on a wall inside
	box("Drape", (x, y, top - tall / 2), (wide, 0.4, tall), CLOTH, bevel=0), box("Drape edge", (x, y - 0.1, top - tall + 1), (wide, 0.5, 2), BRASS, bevel=0), box("Drape edge", (x, y - 0.1, top), (wide + 2, 0.8, 0.8), BRASS, bevel=0)


# --- the cover: the game's own crates and drums (build-cargo.py), half an ant tall, one ant and two, laid out as a shooter's map is
CARGO, goods = {}, {}  # name -> its parts; name -> its mesh
for m in ET.parse(os.path.join(ROOT, "src", "shared", "Models", "Cargo.rbxmx")).getroot().find("Item").findall("Item"):
	parts = CARGO[m.find("Properties/string[@name='Name']").text] = []
	for it in m.iter("Item"):
		q = it.find("Properties")
		size, cf = q.find("Vector3[@name='size']"), q.find("CoordinateFrame")
		if size is None:
			continue
		num = lambda e, k: float(e.find(k).text)
		c = int(q.find("Color3uint8").text)
		shape = q.find("token[@name='shape']")
		parts.append({"name": q.find("string[@name='Name']").text, "size": [num(size, k) for k in "XYZ"], "rgb": (c >> 16 & 255, c >> 8 & 255, c & 255),
			"cf": Matrix([[num(cf, f"R{i}{j}") for j in range(3)] + [num(cf, "XYZ"[i])] for i in range(3)] + [[0, 0, 0, 1]]),
			"kind": "Wedge" if it.get("class") == "WedgePart" else ("Ball", "Block", "Cylinder")[int(shape.text)], "solid": q.find("bool[@name='CanCollide']").text == "true"})
inks = {}  # rgb -> material


def cargo(name, x, y, z, turn=0.0):  # one of the models, on the floor at x, y
	f = Matrix.Translation((x, y, z)) @ Matrix.Rotation(turn, 4, "Z")
	verts, faces, slots = [], [], []
	with within(name, at=TO_ROBLOX @ AT @ f @ UPRIGHT):
		for p in CARGO[name]:
			mat = inks.get(p["rgb"]) or inks.setdefault(p["rgb"], paint("Cargo", p["rgb"]))
			roblox(p["name"], f, p["size"], mat, p["kind"], p["solid"], UPRIGHT @ p["cf"])
			if name in goods:
				continue
			if p["kind"] == "Wedge":
				vs, fs = [(a, b, c) for a in (-0.5, 0.5) for b, c in ((-0.5, -0.5), (-0.5, 0.5), (0.5, 0.5))], [(0, 1, 2), (3, 4, 5), *((i, (i + 1) % 3, (i + 1) % 3 + 3, i + 3) for i in range(3))]
			else:  # a cylinder lies along its X; a block is one of four sides
				n = 4 if p["kind"] == "Block" else 18
				ring_ = [(0.5 * math.cos(i * math.tau / n), 0.5 * math.sin(i * math.tau / n)) for i in range(n)] if n > 4 else [(-0.5, -0.5), (0.5, -0.5), (0.5, 0.5), (-0.5, 0.5)]
				vs = [(a, *c) for a in (-0.5, 0.5) for c in ring_]
				fs = [tuple(range(n)), tuple(range(n, 2 * n)), *((i, (i + 1) % n, (i + 1) % n + n, i + n) for i in range(n))]
			faces += [tuple(len(verts) + i for i in face_) for face_ in fs]
			slots += [mat] * len(fs)
			verts += [p["cf"] @ V([a * b for a, b in zip(v, p["size"])]) for v in vs]
	if name not in goods:
		o = add("Cargo", verts, faces, slots[0], f @ UPRIGHT)
		goods[name] = o.data
		used = list(dict.fromkeys(slots))
		for mat in used[1:]:
			o.data.materials.append(mat)
		for face_, mat in zip(o.data.polygons, slots):
			face_.material_index = used.index(mat)
	else:
		o = bpy.data.objects.new("Cargo", goods[name])
		scene.collection.objects.link(o)
		o.matrix_world = AT @ f @ UPRIGHT


# Each is some models at (x, y, how high, turned): its first is what blocks the view, the low ones beside it are to shoot over
TALL = [
	[("Crate3", 0, 0, 0, 0), ("Crate2", 5.6, 1.5, 0, 0), ("Barrel2", -5.1, -1.6, 0, 0), ("Crate1", 5.4, -1.4, 0, 0.3)],
	[("CrateStack2", 0, 0, 0, 0), ("Crate1", 7, -0.8, 0, 0.2), ("Barrel2", -7.2, 0.2, 0, 0)],
	[("Barrel3", 0, 0, 0, 0), ("Barrel3", 5.6, 0.6, 0, 0), ("Crate2", -4.9, 0.4, 0, 0.15), ("Crate1", -4.6, 3.2, 0, 0)],
	[("CratePallet2", 0, 0, 0, 0), ("Crate2", 6, -1.6, 0, 0), ("Crate1", 6, 1.3, 0, 0)],
]
LOW = [
	[("Crate2", 0, 0, 0, 0), ("Crate2", 3.8, 0, 0, 0), ("Crate1", 6.7, -0.8, 0, 0), ("Crate1", 0.4, 0.2, 3.6, 0.4)],
	[("Barrel2", 0, 0, 0, 0), ("Barrel2", 2.9, 0.3, 0, 0), ("Barrel2", 1.4, 2.8, 0, 0), ("Barrel1", -2.4, 0.4, 0, 0)],
	[("Crate1", -2, 0, 0, 0), ("Crate1", 0, 0, 0, 0), ("Crate1", 2, 0, 0, 0), ("Crate1", 4, 0, 0, 0), ("Crate2", -4.8, 0, 0, 0)],
	[("CrateStack1", 0, 0, 0, 0), ("Barrel2", 4.6, 0, 0, 0)],
	[("BarrelPile1_5", 0, 0, 0, 0), ("Crate2", 5, 0, 0, 0.1)],
	[("CratePallet1", 0, 0, 0, 0), ("Crate2", 0.2, 4.2, 0, 0), ("Barrel1", 3, 0.5, 0, 0)],
]
lay = random.Random(11)
ANTS = []  # where one stands, for scale: x, y, z, the way it faces


def heap(models, x, y, z, turn):
	at = Matrix.Rotation(turn, 3, "Z")
	for name, u, v, up, own in models:
		p = at @ V((u, v, 0))
		cargo(name, x + p.x, y + p.y, z + up, turn + own)


def cover(z, inside, step, half):  # rows of it, each row shifted by half a step, tall and low by turns: no long straight view, and always the next one within a dash
	n = 0
	for j in range(-20, 21):
		for i in range(-20, 21):
			x, y = (i + (j % 2) / 2) * step + lay.uniform(-2, 2), j * step * 0.8 + lay.uniform(-2, 2)
			if max(abs(x), abs(y)) > half or not inside(x, y):
				continue
			gap = min((max(a - x, x - b, c - y, y - d) for a, b, c, d, h in BUSY if h == z), default=99)
			if gap < 6:
				continue
			tall = (i + 2 * j) % 3 == 0 and gap > 9
			turn = lay.choice((0, 1, 2, 3)) * math.pi / 2 + lay.uniform(-0.12, 0.12)
			heap((TALL if tall else LOW)[n % (len(TALL) if tall else len(LOW))], x, y, z, turn)
			busy(x, y, 8, 8, z)
			if n % 2 == 0:
				back = turn + math.pi / 2  # behind it
				ANTS.append((x + 5.6 * math.cos(back), y + 5.6 * math.sin(back), z, turn + math.pi))
			n += 1
	return n


def eight(a):  # inside a hall of eight sides
	return lambda x, y: max(abs(x), abs(y), (abs(x) + abs(y)) / math.sqrt(2)) < a


def along(z, a, sides):  # low cover on a gallery, by turns against the wall and the rail, so there's always a way past
	for i in range(sides):
		turn = i * math.tau / sides
		w = a * math.tan(math.pi / sides) - 6
		n = max(2, int(2 * w / 17))
		for k in range(n):
			p = Matrix.Rotation(turn, 3, "Z") @ V((-w + 2 * w * (k + 0.5) / n, -(a - 6 if k % 2 else a - 22), 0))
			if min((max(x0 - p.x, p.x - x1, y0 - p.y, p.y - y1) for x0, x1, y0, y1, h in BUSY if h == z), default=99) > 4:
				heap(LOW[(k + i) % 4], p.x, p.y, z, turn)
				if k % 2:
					ANTS.append((p.x * 0.95, p.y * 0.95, z, turn + math.pi))


MAJOR = 8  # studs between two rows of benches: an Ant Major is 5.9 wide


def mess(z, inside):  # dining tables in rows from wall to wall, a way through between the rows and between the tables; here and there cargo in a table's place
	deep, long, n = 2.2, 16, 0  # half a row's depth, benches and all; a table's length
	pitch = 2 * deep + MAJOR + 0.6
	posts = [((a + b) / 2, (c + d) / 2) for a, b, c, d, h in BUSY if h == z and b - a < 4]
	rooms = [b for b in BUSY if b[4] == z and b[1] - b[0] >= 4]
	for row in range(-8, 9):
		y = row * pitch
		shut = [(a - 3, b + 3) for a, b, c, d, _ in rooms if c - deep - 3 < y < d + deep + 3]
		for px, py in posts:  # a post in the row takes the table's place; one in a way through is given room by the nearer row
			off = abs(py - y)
			if off < pitch / 2:
				shut.append((px - 3.2, px + 3.2) if off < 1.2 else (px - 2.6 - MAJOR, px + 2.6 + MAJOR))
		ok = lambda x: inside(x, y + deep) and inside(x, y - deep) and not any(a < x < b for a, b in shut)
		x = -125.0
		while x < 125:
			if not ok(x):
				x += 0.5
				continue
			end = x
			while end - x < long and ok(end + 0.5):
				end += 0.5
			if end - x >= 6:
				mid = (x + end) / 2
				n += 1
				if n % 7 == 3 and end - x > 14:
					heap((LOW[0], TALL[1], LOW[2], LOW[3])[n // 7 % 4], mid, y, z, 0)
					ANTS.append((mid, y + 4.5, z, math.pi))
				else:
					bench(mid, y, z, end - x)
					if n % 3 == 0:
						ANTS.append((mid + 3, y - 4.6, z, 0))
			x = end + (MAJOR if end - x >= 6 else 0.5)


def interior():
	global AT
	x, y = TRUNK
	turned("Trunk", [(10, FLOOR), (10, 269)], STEEL, Matrix.Translation((x, y, 0)), 28, "FortRoom")
	for z in range(10, 268, 12):
		turned("Trunk band", [(10.5, z), (10.5, z + 1.2)], DARK, Matrix.Translation((x, y, 0)), 28)
	floors = [FLOOR, 54, 108, 156, 204]
	for z in (*floors, 238):
		busy(x, y, 21, 21, z), busy(42, 12, 26, 80, z)
	for z0, zm, z1 in zip(floors, MIDS, floors[1:]):
		climb(z0, zm, z1)
		if z1 < 204:
			fence((54, -14), (54, 40), z1), fence((42.5, -14), (54, -14), z1)
	climb(204, 238, 272, 26, 3.5)  # past it to the commander's door
	box("Landing", (29.5, -21, 237.5), (3, 10, 1), STEEL, bevel=0, solid="FortRoom")  # to the fire control's
	box("Landing", (42, 36.5, 271.5), (26, 21, 1), STEEL, bevel=0, solid="FortRoom")
	for z, a in ((54, 126), (108, 106), (156, 78)):
		busy(0, a - 6, 12, 14, z)  # the back doors

	# the muster hall: bays under its gallery at the back for the men and the shells, stalls for beasts on the left
	z = FLOOR
	columns(list(gallery(4, 144, 96, MIDS[0])), z, 51)
	for u in (-96, -48, 0, 48, 96):
		box("Bay wall", (u, 121, (z + 26.4) / 2), (2.4, 46, 26.4 - z), PALE, bevel=0, solid="FortRoom"), busy(u, 121, 3, 46, z)
	for u in (-72, -24, 24, 72):
		box("Stall", (-121, u, z + 7), (46, 2, 14), PALE, bevel=0, solid="FortRoom"), box("Stall rail", (-121, u, z + 14.4), (46, 2.6, 0.8), DARK, bevel=0)
	busy(-121, 0, 50, 148, z)
	for u in (-48, 0, 48):
		box("Trough", (-140, u, z + 1), (3, 20, 2), DARK), box("Straw", (-122, u, z + 0.15), (34, 34, 0.3), BRASS, bevel=0)
	for u0 in (-94, -46):
		for v in (141, 128, 115):
			bunks(u0, u0 + 44, v, z)
	for x0, x1, z0 in ((-96, -77, z), (-67, -29, z), (-19, 0, z), (-77, -67, 15), (-29, -19, 15)):  # the bunks' own rooms, a door to each
		box("Room wall", ((x0 + x1) / 2, 97, (z0 + 26.4) / 2), (x1 - x0, 1.6, 26.4 - z0), PALE, bevel=0, solid="FortRoom")
	for x in (-77, -67, -29, -19):
		box("Door frame", (x, 97, 8.8), (1, 2.4, 12.4), DARK, bevel=0)
	busy(-48, 97, 96, 14, z)
	for u0 in (3, 51):
		for v in (141, 135, 125, 119):
			shells(u0, u0 + 42, v, z, 6.5)
	for s in (-1, 1):  # from the two gates to the ramps
		busy(s * 79, -120, 12, 56, z)
		box("Carpet", (s * 79, -92, z + 0.05), (12, 92, 0.1), CLOTH, bevel=0), box("Carpet", (s * 42.5, -52, z + 0.06), (85, 12, 0.1), CLOTH, bevel=0)
		for t in (-1, 1):
			turned("Bastion hoist", [(12, z), (12, 51)], STEEL, Matrix.Translation((s * 162, t * 162, 0)), 24, "FortRoom")
			busy(s * 162, t * 162, 24, 24, z)
			for h in (14, 30, 46):
				turned("Trunk band", [(12.6, h), (12.6, h + 1.2)], DARK, Matrix.Translation((s * 162, t * 162, 0)), 24)
			shells(s * 162 - 16, s * 162 + 16, t * 144, z, 6.5)

	def star_floor(x, y):  # the square hall and the rooms in the four points
		return max(abs(x), abs(y)) < 137 or min(abs(x), abs(y)) > 116 and max(abs(x), abs(y)) < 184
	cover(z, star_floor, 30, 184), along(MIDS[0], 144, 4)

	# the mess hall, and the bunk room walled off on the gallery over it
	z = 54
	plate(125, z, z + 0.2, PALE, [STAIRWELL])
	columns(list(gallery(8, 126, 88, MIDS[1], 105)), z, 105)
	mess(z, eight(121))
	for i in range(8):
		AT = Matrix.Rotation(i * math.pi / 4, 4, "Z")
		for v, w in ((-122.8, 46), (-104, 36)):
			for u0, u1 in ((-w, w),) if i != 2 or v < -110 else ((-10, w),):  # not before the door
				bunks(u0, u1, v, MIDS[1])
	AT = Matrix()

	# the armoury: a turret on the bench, racks of shells, workbenches
	z = 108
	plate(105, z, z + 0.2, PALE, [STAIRWELL])
	columns(list(gallery(8, 106, 72, MIDS[2])), z, 153)
	heavy(-46, 34, z + 1, 10, 0.5, 2, 8), box("Cradle", (-46, 34, z + 0.5), (26, 26, 1), DARK), busy(-46, 34, 28, 28, z)
	turret(8, 52, z + 0.2, 6, drum=0.5), busy(8, 52, 14, 14, z), crane(-12, 62, z, 5, -0.9, 50), busy(-12, 62, 7, 7, z)
	for u0, u1 in ((-41, -10), (10, 41)):
		for v in (102, 99, 94, 91):
			shells(u0, u1, v, z)
		shells(u0, u1, 102, MIDS[2])
	for v in (-32, -20, -8, 4, 16, 28):
		for s in (-1, 1):
			workbench(s * 100, v, z, 9), workbench(s * 92, v, z, 9)
	cover(z, eight(96), 22, 100), along(MIDS[2], 106, 8)

	# the war room
	z = 156
	plate(77, z, z + 0.2, PALE, [STAIRWELL])
	box("Dais", (-20, 28, z + 0.25), (34, 20, 0.5), DARK, solid="FortRoom"), busy(-20, 28, 36, 22, z)
	table(-20, 28, z + 0.5, 24, 9, BRASS), box("War map", (-20, 28, z + 2.15), (22.6, 7.8, 0.1), CLOTH, bevel=0)
	for i in range(16):  # what stands on it
		h = 0.4 + (i * 7 % 5) * 0.12
		box("Map piece", (-30 + i * 1.35, 28 + (i * 5 % 7 - 3) * 0.95, z + 2.2 + h / 2), (0.45, 0.45, h), DARK if i % 2 else BRASS, bevel=0)
	for i in range(9):
		for e in (-1, 1):
			seat(-30 + i * 2.5, 28 + e * 6, z + 0.5, e)
	for u in (-56, -48, -40):  # the staff's desks
		for v in (-16, -8, 0):
			table(u, v, z, 5, 2.2), seat(u, v + 2, z), box("Papers", (u + 0.8, v, z + 1.65), (1.4, 1, 0.1), PALE, bevel=0)
	for u in (-22, 22):
		drape(u, 77.4, 196, 14, 28)
	drape(0, 77.4, 200, 20, 20)
	columns([V((u, v, 0)) for u in (-52, 24) for v in (-40, 56)], z, 201)
	cover(z, eight(69), 18, 72)

	# the keep: the commander's room, and over it the fire control for the big guns
	z = 204
	box("Carpet", (-26, 16, z + 0.05), (30, 18, 0.1), CLOTH, bevel=0)
	table(-34, 20, z, 5.5, 2.4, BRASS), seat(-34, 22.4, z), seat(-35.5, 17.4, z, -1), seat(-32.5, 17.4, z, -1)
	table(-20, 16, z, 7, 3.4), [seat(-20 + u, 16 + e * 2.7, z, e) for u in (-2, 0, 2) for e in (-1, 1)]
	box("Bed", (6, 27, z + 0.4), (2.8, 5.2, 0.8), DARK), box("Blanket", (6, 26.4, z + 0.95), (2.6, 3.9, 0.3), CLOTH, bevel=0), box("Pillow", (6, 29, z + 0.95), (2, 0.9, 0.3), PALE, bevel=0), busy(6, 27, 5, 7, z)
	for u in (-4, -2, 0):
		box("Locker", (u, 30, z + 2.1), (1.8, 1.4, 4.2), STEEL)
	drape(-34, 30.6, 230, 10, 18), drape(-20, 30.6, 230, 10, 18)
	heap(LOW[0], -40, -4, z, 1.5), heap(LOW[1], 4, 4, z, 0)
	z = 238
	for i in range(14):
		u = -44 + i * 3.6
		box("Console", (u, 29.4, z + 1), (3, 1.6, 2), STEEL, bevel=0), box("Console back", (u, 30.2, z + 2.2), (3, 0.6, 1.6), DARK, bevel=0), box("Console screen", (u, 29.85, z + 2.3), (2.4, 0.15, 1), GLOW, bevel=0)
		if i % 2:
			seat(u, 27.2, z, -1)
	table(-22, 12, z, 9, 5, BRASS), box("Plot", (-22, 12, z + 1.65), (8, 4, 0.1), CLOTH, bevel=0)
	heap(LOW[3], -40, 2, z, 1.6), heap(LOW[2], 4, 12, z, 1.5), heap(LOW[1], -34, -34, z, 0)
	ANTS.extend([(-34, 25, 204, math.pi), (-26, 12, 204, 0), (-23, 8, 238, 0), (-19, 16, 238, math.pi), (-33.2, 25.5, 238, 0), (-11.6, 25.5, 238, 0), (6, 25.5, 238, 0),
		(-27, 36.5, 156.5, math.pi), (-15, 36.5, 156.5, math.pi), (-38, 28, 156, -1.5), (-54, -11, 156, 0.4), (-20, 18, 156, 0),
		(-10, 113, MIDS[1], 1.5), (14, 114, MIDS[1], -1.5), (-24, 112, MIDS[1], 1.2), (30, 113, MIDS[1], 0), (104, 10, 108, 1.6), (-96, -14, 108, -1.6), (-46, 17, 108, 0), (-30, 116, FLOOR, 0), (-70, 104, FLOOR, 2.6), (30, 112, FLOOR, 0),
		(79, -96, FLOOR, 0), (76, -110, FLOOR, 0), (82, -104, FLOOR, 0), (36, 12, 14.6, math.pi), (42, -20, MIDS[0], 1.5), (36, 8, 69, math.pi)])
	for u, v in ((66, -212), (79, -222), (92, -210), (84, -234), (74, -200)):
		ANTS.append((u, v, 0, 0))

	for z, reach, at in ((50.6, 75, [(u, v) for u in (-70, 0, 70) for v in (-60, 10, 72)]), (25.8, 38, [(-72, 121), (-24, 121), (24, 121), (72, 121), (-120, -48), (-120, 0), (-120, 48), (120, -60), (120, 0), (120, 60), (0, -120)]), (50.6, 50, [(-60, 124), (60, 124), (172, 128), (-172, 128), (172, -128), (-172, -128)]),
			(104.6, 75, [(-60, 0), (0, 60), (70, 40), (0, -70), (-60, 60)]), (79, 42, [(106 * math.sin(i * math.pi / 4), -106 * math.cos(i * math.pi / 4)) for i in range(8)]), (104.6, 32, [(108 * math.sin(i * math.pi / 4), -108 * math.cos(i * math.pi / 4)) for i in range(8)]),
			(152.6, 65, [(-50, 10), (0, 50), (66, 30), (0, -50)]), (130, 30, [(-26, 92), (26, 92), (-92, 0), (92, 0)]), (152.6, 34, [(-26, 92), (26, 92)]),
			(200.6, 60, [(-46, 10), (0, 50), (4, 0), (-20, -56)]), (235, 45, [(-34, 4), (2, 12)]), (268.6, 45, [(-34, 4), (2, 12)]), (280.6, 45, [(42, 10)])):
		for u, v in at:
			lamp((u, v, z), (6, 1.4, 0.5), reach)


# --- all of it
star(*STOREYS[0])
for level, storey in enumerate(STOREYS):
	if level:
		octagon(level, *storey)
octagon_fronts(*(half for half, _ in STOREYS[1:]))
the_keep()
OUTSIDE = len(model["kids"])  # what comes after these is in the rooms
interior()

# --- its size, its parts, its pictures
bpy.context.view_layer.update()
shell = [o.matrix_world @ V(c) for o in scene.objects if o.type == "MESH" and o.name.split(".")[0] in ("Tower", "Crown", "Storey", "Bastion", "Keep", "Lip", "Aerial") for c in (v.co for v in o.data.vertices)]
low, top = V([min(p[i] for p in shell) for i in range(3)]), V([max(p[i] for p in shell) for i in range(3)])
walk = lambda it: [it] + [w for k in it["kids"] if "kids" in k for w in walk(k)]
count = lambda it: sum(map(count, it["kids"])) if "kids" in it else 1
names = [o.name.split(".")[0] for o in scene.objects]
print("large fort:", count(model), "Roblox parts,", names.count("Tower"), "towers,", names.count("Gunhouse"), "heavy turrets,", names.count("Turret dome"), "domed turrets,", names.count("Cargo"), "cargo models,", sum(len(k["kids"]) for k in walk(model) if k["name"] in CARGO), "parts of it, size", [round(v) for v in top - low])
assert max(-low.x, top.x) <= W / 2 + 1 and max(-low.y, top.y) <= D / 2 + 1 and top.z <= H + 1, "out of its box on the mega map"
write(model, os.path.join(OUT, "LargeFort.rbxmx"))
if "parts" in sys.argv:
	sys.exit()

studio([])


def ants():  # the ant in two of its armor sets, at its size in the game, standing at each of ANTS
	with bpy.data.libraries.load(os.path.join(ROOT, "assets", "models", "ant-armor", "Ant Armor.blend")) as (src, dst):
		dst.objects = src.objects
	kinds, skins = [], {}
	for k in ("Set 1", "Set 3"):
		bm, mats = bmesh.new(), []
		for o in dst.objects:
			if o.type != "MESH" or not o.parent or o.parent.name != k:
				continue
			own = o.data.copy()
			own.transform(o.matrix_basis)
			if o.matrix_basis.determinant() < 0:
				own.flip_normals()
			rgb = tuple(round(max(v, 0) ** (1 / 2.2) * 255) for v in o.color[:3])  # the file keeps each piece's color on its object
			mat = skins.get(rgb) or skins.setdefault(rgb, paint("Ant", rgb))
			if mat not in mats:
				mats.append(mat)
			slots = [mats.index(mat)] * len(own.polygons)
			own.polygons.foreach_set("material_index", slots)
			bm.from_mesh(own)
		me = bpy.data.meshes.new("Scale ant")
		bm.to_mesh(me)
		bm.free()
		for mat in mats:
			me.materials.append(mat)
		high = max(v.co.z for v in me.vertices)
		assert 3.5 < high < 5.5 and abs(min(v.co.z for v in me.vertices)) < 0.2, f"not an ant's size: {high}"
		kinds.append(me)
	for i, (x, y, z, turn) in enumerate(ANTS):
		o = bpy.data.objects.new("Scale ant", kinds[i % 2])
		scene.collection.objects.link(o)
		o.matrix_world = Matrix.Translation((x, y, z + 0.2)) @ Matrix.Rotation(turn, 4, "Z")


ants()
cam.data.clip_end = 5000
VIEWS = [("low", (-30, -640, 14), (0, 0, 172), (-0.75, -1, 1.0), 45, 1000, 1196), ("front", (0, -1150, 150), (0, 0, 165), (-0.6, -1, 1.1), 72, 1280, 1120),
	("back", (560, 900, 330), (0, 0, 150), (0.9, 0.7, 1.1), 65, 1280, 1120), ("top", (-420, -620, 800), (0, 0, 120), (-0.6, -1, 1.1), 65, 1280, 1120),
	("rails", (-150, -330, 150), (-60, -120, 78), (-0.2, -1, 1.0), 40, 1280, 1120), ("angle", (-620, -860, 300), (0, 0, 150), (0.35, -1, 1.0), 65, 1280, 1120)]
INSIDE = [("inside-muster-hall", (-66, -88, 20), (20, 10, 4)), ("inside-muster-floor", (72, -84, 8), (-10, 40, 7)), ("inside-bastion", (118, -122, 14), (172, -176, 4)), ("inside-mess-hall", (-72, -46, 73), (10, 50, 54)), ("inside-mess-floor", (-88, 6.5, 59), (0, 8, 55)), ("inside-bunk-room", (-40, 113, 92), (24, 113, 82)),
	("inside-armoury", (30, -56, 124), (-40, 44, 110)), ("inside-war-room", (-2, 4, 168), (-26, 40, 157)), ("inside-commander", (4, 2, 212), (-26, 24, 205)), ("inside-fire-control", (2, 2, 246), (-26, 24, 239))]
PLANS = [("plan-1-muster-hall", 24, 440), ("plan-2-mess-hall", 77, 290), ("plan-3-bunk-room", 100, 290), ("plan-4-armoury", 128, 250), ("plan-5-war-room", 176, 190)]  # straight down, all above that height left out; how many studs across
CUT_AT = -28
only = set(sys.argv) & {n for n, *_ in VIEWS + INSIDE + PLANS} | set(sys.argv) & {"cut", "cut-angle"}


def shoot(name, at, to, light, lens, w, h, near=10):  # near: a far camera needs it, or the roofs flicker through their rims
	if only and name not in only:
		return
	cam.data.lens, cam.data.clip_start, scene.render.resolution_x, scene.render.resolution_y = lens, near, w, h
	look(at, to, light)
	for o in scene.objects:  # only the lamps it can see: all at once overflow the shadow buffer
		if o.name.startswith("Lamp light"):
			p = o.matrix_world.translation
			o.data.shadow_maximum_resolution, o.data.use_custom_distance = 0.3, True
			o.data.cutoff_distance = math.sqrt(o.data.energy) / 3 * 1.7
			o.hide_render = not (p.y > CUT_AT if name.startswith("cut") else near < 1 and (p - V(at)).length < 260 and abs(p.z - at[2]) < 48 or name.startswith("plan") and at[2] - near < p.z + 1 < at[2] - near + 34)
	scene.eevee.shadow_resolution_scale = 0.4 if near < 1 or name.startswith(("cut", "plan")) else 1
	scene.render.filepath = os.path.join(OUT, name + ".png")
	bpy.ops.render.render(write_still=True)


if not only:
	_, at, to, light, cam.data.lens, scene.render.resolution_x, scene.render.resolution_y = VIEWS[-1]
	look(at, to, light)
	bpy.context.preferences.filepaths.save_version = 0
	bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "LargeFort.blend"), compress=True)


def merge():  # for the pictures alone: the small still things in two meshes, before the cut and behind it, or each picture takes four times as long
	bpy.context.view_layer.update()
	heaps = [([], [], []), ([], [], [])]
	mats, gone = [], []
	for o in list(scene.objects):
		if o.type != "MESH" or o.modifiers or o.animation_data or o.data.shape_keys or o.data.users > 1 or o.name.startswith(("Scale", "Ground")) or len(o.data.materials) != 1:
			continue
		at = [tuple(o.matrix_world @ v.co) for v in o.data.vertices]
		ys = [p[1] for p in at]
		if min(ys) < CUT_AT + 0.05 and max(ys) > CUT_AT - 0.05:
			continue  # the cut goes through it
		verts, faces, slots = heaps[min(ys) > CUT_AT]
		mat = o.data.materials[0]
		if mat not in mats:
			mats.append(mat)
		n = len(verts)
		verts += at
		faces += [tuple(n + i for i in f.vertices) for f in o.data.polygons]
		slots += [mats.index(mat)] * len(o.data.polygons)
		gone.append(o)
	bpy.data.batch_remove(gone)
	for verts, faces, slots in heaps:
		me = bpy.data.meshes.new("Merged")
		me.from_pydata(verts, [], faces)
		for mat in mats:
			me.materials.append(mat)
		me.polygons.foreach_set("material_index", slots)
		scene.collection.objects.link(bpy.data.objects.new("Merged", me))


merge()
for view in VIEWS:
	shoot(*view)
for name, at, to in INSIDE:
	shoot(name, at, to, (-0.6, -1, 1.1), 20, 1280, 800, 0.5)
cam.data.type = "ORTHO"
for name, z, across in PLANS:
	cam.data.ortho_scale = across
	shoot(name, (0, -0.5, z + 500), (0, 0, z), (0, -0.05, 1), 50, 1200, 1200, 500)
cam.data.type = "PERSP"
if only and not only & {"cut", "cut-angle"}:
	sys.exit()

# --- the cut view: all that stands before the plane y = CUT_AT goes, and what it goes through is closed with a red face
RED, WHITE = paint("Cut", (176, 74, 52)), paint("Label", (255, 255, 255), glow=1.2)
bpy.context.view_layer.update()
for o in list(scene.objects):
	if o.type != "MESH" or o.name == "Ground":
		continue
	ys = [(o.matrix_world @ v.co).y for v in o.data.vertices]
	if max(ys) <= CUT_AT + 0.01:
		bpy.data.objects.remove(o)
	elif min(ys) < CUT_AT - 0.01 and not o.name.startswith("Scale ant"):
		if o.data.users > 1:
			o.data = o.data.copy()
		o.modifiers.clear()
		o.data.materials.append(RED)
		back = o.matrix_world.inverted()
		bm = bmesh.new()
		bm.from_mesh(o.data)
		got = bmesh.ops.bisect_plane(bm, geom=[*bm.verts, *bm.edges, *bm.faces], plane_co=back @ V((0, CUT_AT, 0)), plane_no=o.matrix_world.to_3x3().transposed() @ V((0, -1, 0)), clear_outer=True)
		for face_ in bmesh.ops.edgenet_fill(bm, edges=[e for e in got["geom_cut"] if isinstance(e, bmesh.types.BMEdge)])["faces"]:
			face_.material_index = len(o.data.materials) - 1
		bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
		bm.to_mesh(o.data)
		bm.free()
add("Shaft", [(x, CUT_AT - 0.3, z) for x, z in ((-21, 4), (-7, 4), (-7, 266), (-21, 266))], [(0, 1, 2, 3)], HOLE)  # the hoist is hollow; in the model it's a solid column
for z in range(10, 260, 16):
	for x in (-17.5, -10.5):
		turned("Shell", [(1.6, 0), (1.6, 6.5)], BRASS, Matrix.Translation((x, CUT_AT - 2, z)), 10), turned("Shell tip", [(1.6, 6.5), (1.1, 8.5), (0.2, 10)], GUN, Matrix.Translation((x, CUT_AT - 2, z)), 10)
	box("Hoist tray", (-14, CUT_AT - 2, z - 0.4), (13, 3, 0.8), STEEL, bevel=0)
for words, x, z in (("MUSTER HALL", -52, 44), ("BEAST STALLS", -120, 22), ("MESS HALL", -58, 74), ("BUNK ROOM", -106, 100), ("ARMOURY", -60, 148), ("WAR ROOM", -46, 195), ("COMMANDER", -44, 230), ("FIRE CONTROL", -47, 264), ("AMMO HOIST", -14, 80), ("RAMPS", 42, 66)):
	t = bpy.data.curves.new("Label", "FONT")
	t.body, t.size, t.align_x, t.align_y = words, 5, "CENTER", "CENTER"
	t.materials.append(WHITE)
	o = bpy.data.objects.new("Label", t)
	scene.collection.objects.link(o)
	o.matrix_world = Matrix.Translation((x, CUT_AT - 12, z)) @ Matrix.Rotation(math.pi / 2, 4, "X")
	add("Label plate", *(lambda w: ([(x - w, CUT_AT - 11.5, z - 3.4), (x + w, CUT_AT - 11.5, z - 3.4), (x + w, CUT_AT - 11.5, z + 3.4), (x - w, CUT_AT - 11.5, z + 3.4)], [(0, 1, 2, 3)]))(len(words) * 1.75 + 2), GUN).visible_shadow = False
shoot("cut", (0, -1000, 200), (0, 0, 172), (-0.35, -1, 0.7), 78, 1600, 1300)
shoot("cut-angle", (-430, -760, 330), (0, 20, 140), (-0.35, -1, 0.7), 62, 1600, 1300)
