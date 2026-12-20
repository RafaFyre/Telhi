-- Keyed walk cycles, in place of BugAnim's sine walk, read frame by frame off Sounds/100 Ways to Walk.mp4. Mereum's
-- (hero.walk) is Walk.leg and Walk.arm: upright and unhurried, the "Good Posture" walk (1:29.5 to 1:33, 29.5 frames a
-- cycle). Bugs' are in Walk.gaits: a bug model picks one by name with a StringValue in it called Walk, and heroes that
-- borrow the model walk that way too.
-- Each row is { phase, ... } with phase 0..1 through the cycle and angles in degrees; BugAnim poses the limbs by them.
local Walk = {}

-- phase (0: this foot's heel strikes), thigh (+ forward), knee (+ folded), foot (its own tilt to the ground, + toes up)
Walk.leg = {
	{ 0.00, 20, 4, 15 }, { 0.05, 20, 9, 6 }, { 0.12, 16, 12, 0 }, { 0.22, 7, 8, 0 }, { 0.34, -3, 5, 0 }, { 0.44, -10, 4, -4 },
	{ 0.51, -12, 10, -15 }, { 0.58, -9, 22, -32 }, { 0.64, 0, 34, -48 }, { 0.71, 8, 44, -45 }, { 0.78, 13, 34, -22 }, { 0.88, 19, 7, 8 },
}
-- phase (0: the arm is furthest forward, as the opposite heel strikes), shoulder (+ forward), elbow (+ folded)
Walk.arm = {
	{ 0.00, 22, 45 }, { 0.07, 20, 43 }, { 0.14, 10, 45 }, { 0.20, 3, 38 }, { 0.27, -2, 22 }, { 0.37, -10, 8 },
	{ 0.47, -21, 8 }, { 0.54, -21, 8 }, { 0.61, -15, 8 }, { 0.71, -4, 10 }, { 0.83, 6, 18 }, { 0.93, 19, 36 },
}

-- stride, reach: as hero.walk's in Heroes.luau (studs, at the model's own scale). lean: radians the back leans back.
-- top: the speed (studs a second) his steps quicken up to; faster than that, he slides.
-- twist, roll: radians the shoulders turn with the arms, and the body lists over each foot.
-- run (optional): the run it breaks into, blending from `from` to `to` studs a second; the same fields, its reach 1.
-- lowOut, lowArms, upOut (optional, a run's, all three or none): radians the lower arms are held out from the body, how far
-- they swing next to the upper ones, and radians those are held out. The pairs swing in step: closer in, they'd pass through each other.
-- hop: { phase of a step (half a cycle), hundredths of a stud he's off the ground }.
-- punch (optional): how far, in radians, the shoulders turn (+ the right one forward) and the back leans (+ back) with a
-- bare-handed punch, drawn back and at the hit; its fingers then close into a fist.
-- wings (optional): radians its wings swing back from where they hang, walking and running, clear of its heels.
-- look: how far his head turns when he looks around (1: as in BugAnim's BUG_LOOKS).
Walk.gaits = {
	-- The "Generic" walk (0:04 to 0:05.2, 29 frames a cycle): the arms hang loose, barely bending.
	-- From 0.48 on, the knee folds more and the toes drop less than his: the ant's short legs and long feet need it to
	-- keep the other foot on the ground. Its feet cover about 2.5 studs a cycle; past that they slide a little, as a
	-- stride that short would be a blur at a battle's pace.
	generic = {
		stride = 4, top = 12, reach = 1.4, lean = 0, twist = 0.08, roll = 0.03, look = 1,
		leg = {
			{ 0.00, 21, 5, 15 }, { 0.07, 18, 8, 4 }, { 0.14, 15, 8, 0 }, { 0.21, 10, 5, 0 }, { 0.28, 6, 3, 0 }, { 0.34, 1, 2, 0 }, { 0.41, -5, 4, 0 }, { 0.48, -12, 10, -6 },
			{ 0.55, -14, 19, -18 }, { 0.62, -11, 30, -34 }, { 0.69, 0, 53, -46 }, { 0.76, 11, 66, -40 }, { 0.83, 20, 56, -20 }, { 0.90, 23, 28, 0 }, { 0.96, 22, 9, 14 },
		},
		arm = {
			{ 0.00, 14, 28 }, { 0.10, 11, 25 }, { 0.17, 7, 20 }, { 0.24, 1, 15 }, { 0.31, -5, 13 }, { 0.38, -9, 12 }, { 0.48, -13, 12 },
			{ 0.55, -12, 11 }, { 0.62, -8, 11 }, { 0.69, -4, 12 }, { 0.76, 1, 16 }, { 0.83, 6, 20 }, { 0.93, 12, 26 },
		},
		-- The "Standard" animation form of the run cycle in youtube.com/shorts/nLWNa5R8nJ0 (the user's pick), 16 drawings a
		-- cycle: he lands on a straight leg, sinks into a crouch, kicks off and floats, both feet up for half of it.
		-- The crouch is a little deeper than drawn, for the ant's shorter shins.
		run = {
			from = 8, to = 11, stride = 7.6, top = 18, lean = -0.14, twist = 0.14, roll = 0.02,
			leg = {
				{ 0.0000, 45, 10, 8 }, { 0.0625, 57, 70, 0 }, { 0.1250, 42, 88, 0 }, { 0.1875, -11, 36, -12 }, { 0.2500, -34, 18, -72 }, { 0.3125, -39, 45, -113 },
				{ 0.3750, -44, 75, -150 }, { 0.4375, -40, 105, -172 }, { 0.5000, -27, 127, -180 }, { 0.5625, -3, 140, -170 }, { 0.6250, 23, 130, -135 }, { 0.6875, 44, 97, -50 },
				{ 0.7500, 52, 87, -12 }, { 0.8125, 55, 47, 0 }, { 0.8750, 57, 35, 0 }, { 0.9375, 53, 23, 4 },
			},
			arm = {
				{ 0.0000, 40, 128 }, { 0.0625, 35, 131 }, { 0.1250, -26, 128 }, { 0.1875, -47, 104 }, { 0.2500, -63, 94 }, { 0.3125, -69, 75 }, { 0.3750, -72, 63 }, { 0.4375, -68, 51 },
				{ 0.5000, -64, 40 }, { 0.5625, -62, 47 }, { 0.6250, -3, 37 }, { 0.6875, 21, 36 }, { 0.7500, 38, 42 }, { 0.8125, 46, 65 }, { 0.8750, 49, 88 }, { 0.9375, 45, 109 },
			},
			hop = { { 0.0000, 0 }, { 0.0625, 0 }, { 0.1250, 0 }, { 0.1875, 0 }, { 0.2500, 0 }, { 0.3125, 0 }, { 0.3750, 0 }, { 0.4375, 0 }, { 0.5000, 4 }, { 0.5625, 15 }, { 0.6250, 16 }, { 0.6875, 19 }, { 0.7500, 20 }, { 0.8125, 18 }, { 0.8750, 13 }, { 0.9375, 9 } },
		},
	},
}

-- The big bugs (docs/big-bugs-plan.md) walk and run as the ant does, on longer legs: longer strides and a higher hop, measured
-- on their models as the ant's were. toes: how far the toes drop in the walk, times the ant's: long feet would dig in.
-- Their heads are sunk in their chests, so they turn less.
local function like(stride: number, runStride: number, look: number, hop: { { number } }, toes: number)
	local g = table.clone(Walk.gaits.generic)
	g.stride, g.look, g.run, g.leg = stride, look, table.clone(g.run), {}
	g.run.stride, g.run.hop = runStride, hop
	for i, r in Walk.gaits.generic.leg do
		g.leg[i] = { r[1], r[2], r[3], if r[4] < 0 then r[4] * toes else r[4] }
	end
	return g
end
Walk.gaits.beetle = like(4.7, 8.9, 0.5, { { 0.0000, 0 }, { 0.0625, 0 }, { 0.1250, 0 }, { 0.1875, 0 }, { 0.2500, 0 }, { 0.3125, 0 }, { 0.3750, 0 }, { 0.4375, 0 }, { 0.5000, 12 }, { 0.5625, 24 }, { 0.6250, 27 }, { 0.6875, 29 }, { 0.7500, 30 }, { 0.8125, 26 }, { 0.8750, 20 }, { 0.9375, 11 } }, 1)
Walk.gaits.bumblebee = like(4.8, 9.1, 0.5, { { 0.0000, 0 }, { 0.0625, 0 }, { 0.1250, 0 }, { 0.1875, 0 }, { 0.2500, 0 }, { 0.3125, 0 }, { 0.3750, 0 }, { 0.4375, 0 }, { 0.5000, 5 }, { 0.5625, 30 }, { 0.6250, 32 }, { 0.6875, 34 }, { 0.7500, 33 }, { 0.8125, 29 }, { 0.8750, 21 }, { 0.9375, 12 } }, 0.75)
Walk.gaits.antMajor = like(6, 11.1, 0.5, { { 0.0000, 0 }, { 0.0625, 0 }, { 0.1250, 0 }, { 0.1875, 0 }, { 0.2500, 0 }, { 0.3125, 0 }, { 0.3750, 0 }, { 0.4375, 0 }, { 0.5000, 2 }, { 0.5625, 33 }, { 0.6250, 50 }, { 0.6875, 51 }, { 0.7500, 49 }, { 0.8125, 42 }, { 0.8750, 30 }, { 0.9375, 17 } }, 0.45)
Walk.gaits.antMajor.run.lowOut, Walk.gaits.antMajor.run.lowArms, Walk.gaits.antMajor.run.upOut = 0.45, 0.8, 0.4
-- The Bee (tools/build-bee.py): the ant's walk and run, its legs a little shorter.
Walk.gaits.bee = like(3.6, 6.9, 1, { { 0.0000, 0 }, { 0.0625, 0 }, { 0.1250, 0 }, { 0.1875, 0 }, { 0.2500, 0 }, { 0.3125, 0 }, { 0.3750, 0 }, { 0.4375, 0 }, { 0.5000, 4 }, { 0.5625, 14 }, { 0.6250, 16 }, { 0.6875, 18 }, { 0.7500, 19 }, { 0.8125, 16 }, { 0.8750, 11 }, { 0.9375, 6 } }, 1)
Walk.gaits.bee.wings = { 0.15, 0.85 }
Walk.gaits.bee.punch = { back = { -0.45, 0.06 }, hit = { 0.6, -0.16 } }

-- Row j's phase and column k, carrying on past either end of the cycle (n rows).
local function row(rows: { { number } }, k: number, n: number, j: number): (number, number)
	local w = (j - 1) // n
	local r = rows[j - w * n]
	return r[1] + w, r[k]
end

-- Column `k` of `rows` (2 is the first angle) at `phase`, any number, in radians: a smooth curve through the rows.
function Walk.at(rows: { { number } }, k: number, phase: number): number
	local n = #rows
	local p = phase % 1
	local i = n
	while rows[i][1] > p do
		i -= 1
	end
	local p0, a0 = row(rows, k, n, i - 1)
	local p1, a1 = row(rows, k, n, i)
	local p2, a2 = row(rows, k, n, i + 1)
	local p3, a3 = row(rows, k, n, i + 2)
	local d = p2 - p1
	local m1, m2 = (a2 - a0) / (p2 - p0) * d, (a3 - a1) / (p3 - p1) * d
	local u = (p - p1) / d
	return math.rad(a1 + u * (m1 + u * (3 * (a2 - a1) - 2 * m1 - m2 + u * (m1 + m2 - 2 * (a2 - a1)))))
end

-- The same, part way (`run`, 0 to 1) from one walk's rows to another's.
function Walk.mix(a: { { number } }, b: { { number } }?, k: number, phase: number, run: number): number
	if not b or run <= 0 then
		return Walk.at(a, k, phase)
	end
	local to = Walk.at(b, k, phase)
	return if run >= 1 then to else Walk.at(a, k, phase) * (1 - run) + to * run
end

do -- self-check: it passes through its rows, repeats, and has no jump where the cycle starts over
	local g = Walk.gaits.generic
	assert(Walk.mix(g.arm, g.run.arm, 2, 0, 0.5) == (Walk.at(g.arm, 2, 0) + Walk.at(g.run.arm, 2, 0)) / 2, "Walk.mix halfway")
	for _, rows in { Walk.leg, Walk.arm, g.leg, g.arm, g.run.leg, g.run.arm, Walk.gaits.antMajor.leg } do
		assert(rows[1][1] == 0, "a walk's first row is phase 0")
		for _, r in rows do
			assert(math.abs(Walk.at(rows, 2, r[1]) - math.rad(r[2])) < 1e-6 and math.abs(Walk.at(rows, 3, r[1] - 3) - math.rad(r[3])) < 1e-4, "Walk.at rows")
		end
		assert(math.abs(Walk.at(rows, 2, 0.9999) - Walk.at(rows, 2, 0)) < 0.01, "Walk.at wraps round")
	end
end

return Walk
