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
-- tuck (optional): radians its arms are drawn in to its sides as it walks, from where they rest.
-- rock (optional, the walk's and the run's): radians its back rocks forward and back, once a cycle.
-- ripple (optional): how far, in cycles, each pair of arms swings behind the pair above it.
-- sway (optional): how far a robe's skirt swings with the legs under it, as a share of theirs.
-- chew (optional): radians its mandibles part, now and then, from before its mouth.
-- leap (optional): it can leap (Moves.lord), these the seconds it's down, in the air and held where it lands: whatever moves it goes by them.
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

-- The Stickbug (tools/build-stickbug.py), after its side sketch, which shows it mid-stride: knees always bent, the two legs on a side together,
-- the long arms swinging as a person's, nearly straight (Rafa). The leg angles were worked out from the path of a foot, to keep a planted one still, so they are right for its legs only.
Walk.gaits.stickbug = {
	stride = 3.7, top = 12, reach = 1, lean = -0.03, twist = 0.05, roll = 0.02, look = 1, tuck = 0.25,
	leg = {
		{ 0.0000, 37, 32, 12 }, { 0.0500, 37, 39, 3 }, { 0.1000, 36, 44, 0 }, { 0.1500, 33, 47, -1 }, { 0.2000, 29, 47, -1 }, { 0.2500, 25, 47, 0 }, { 0.3000, 20, 46, 1 }, { 0.3500, 16, 45, 1 },
		{ 0.4000, 11, 44, 0 }, { 0.4500, 7, 44, -4 }, { 0.5000, 4, 45, -12 }, { 0.5500, 1, 46, -23 }, { 0.6000, -2, 46, -36 }, { 0.6500, 9, 65, -61 }, { 0.7000, 23, 80, -62 }, { 0.7500, 39, 90, -45 },
		{ 0.8000, 50, 86, -26 }, { 0.8500, 54, 74, -9 }, { 0.9000, 50, 55, 4 }, { 0.9500, 43, 41, 11 },
	},
	arm = {
		{ 0.000, 36, 21 }, { 0.083, 32, 21 }, { 0.167, 21, 19 }, { 0.250, 5, 16 }, { 0.333, -10, 13 }, { 0.417, -22, 9 }, { 0.500, -26, 7 }, { 0.583, -22, 7 },
		{ 0.667, -11, 9 }, { 0.750, 5, 12 }, { 0.833, 21, 15 }, { 0.917, 32, 19 },
	},
	run = {
		from = 8, to = 11, stride = 7.2, top = 18, lean = -0.1, twist = 0.08, roll = 0.015,
		leg = {
			{ 0.0000, 43, 39, 6 }, { 0.0417, 44, 52, 0 }, { 0.0833, 43, 62, 0 }, { 0.1250, 38, 68, 1 }, { 0.1667, 32, 69, 1 }, { 0.2083, 23, 66, -1 }, { 0.2500, 14, 62, -9 }, { 0.2917, 7, 58, -24 },
			{ 0.3333, 0, 54, -45 }, { 0.3750, -2, 54, -57 }, { 0.4167, -2, 59, -66 }, { 0.4583, 8, 74, -66 }, { 0.5000, 20, 89, -63 }, { 0.5417, 32, 100, -58 }, { 0.5833, 44, 106, -51 }, { 0.6250, 56, 109, -42 },
			{ 0.6667, 66, 107, -33 }, { 0.7083, 71, 102, -24 }, { 0.7500, 74, 93, -14 }, { 0.7917, 73, 83, -5 }, { 0.8333, 69, 70, 2 }, { 0.8750, 60, 55, 6 }, { 0.9167, 50, 39, 8 }, { 0.9583, 46, 36, 8 },
		},
		arm = {
			{ 0.000, 50, 90 }, { 0.083, 44, 84 }, { 0.167, 27, 68 }, { 0.250, 4, 48 }, { 0.333, -19, 32 }, { 0.417, -36, 22 }, { 0.500, -42, 20 }, { 0.583, -36, 22 },
			{ 0.667, -19, 32 }, { 0.750, 4, 48 }, { 0.833, 27, 68 }, { 0.917, 44, 84 },
		},
		hop = { { 0.0000, 0 }, { 0.0625, 0 }, { 0.1250, 0 }, { 0.1875, 0 }, { 0.2500, 0 }, { 0.3125, 0 }, { 0.3750, 0 }, { 0.4375, 0 }, { 0.5000, 0 }, { 0.5625, 0 }, { 0.6250, 0 }, { 0.6875, 1 }, { 0.7500, 8 }, { 0.8125, 16 }, { 0.8750, 18 }, { 0.9375, 9 } },
	},
}

-- Stickbug 2 (tools/build-stickbug-2.py): the same, its legs being as long, but its upright rocks on its hips as a rider on a horse (Rafa).
Walk.gaits.stickbug2 = table.clone(Walk.gaits.stickbug)
Walk.gaits.stickbug2.run = table.clone(Walk.gaits.stickbug.run)
Walk.gaits.stickbug2.rock, Walk.gaits.stickbug2.run.rock = 0.05, 0.07

-- The Roach (tools/build-roach.py), after its side sketch, mid-stride: a low shamble on bent legs, its long arms dangling, both on a side swinging together;
-- it runs bent further over. Its leg angles too were worked out from the path of a foot, for its legs only.
Walk.gaits.roach = {
	stride = 3, top = 12, reach = 1, lean = -0.06, twist = 0.1, roll = 0.035, look = 0.5,
	leg = {
		{ 0.0000, 48, 44, 11 }, { 0.0500, 48, 49, 3 }, { 0.1000, 47, 53, 0 }, { 0.1500, 44, 56, -1 }, { 0.2000, 40, 56, 0 }, { 0.2500, 35, 55, 0 }, { 0.3000, 31, 55, 1 }, { 0.3500, 26, 55, 1 },
		{ 0.4000, 22, 54, 0 }, { 0.4500, 19, 56, -4 }, { 0.5000, 17, 60, -12 }, { 0.5500, 15, 62, -22 }, { 0.6000, 13, 63, -34 }, { 0.6500, 18, 72, -54 }, { 0.7000, 31, 83, -55 }, { 0.7500, 48, 92, -40 },
		{ 0.8000, 60, 88, -23 }, { 0.8500, 63, 77, -7 }, { 0.9000, 59, 60, 5 }, { 0.9500, 53, 49, 10 },
	},
	arm = {
		{ 0.000, 34, 25 }, { 0.083, 29, 25 }, { 0.167, 17, 23 }, { 0.250, 0, 19 }, { 0.333, -17, 14 }, { 0.417, -29, 10 }, { 0.500, -34, 7 }, { 0.583, -29, 7 },
		{ 0.667, -17, 9 }, { 0.750, 0, 13 }, { 0.833, 17, 18 }, { 0.917, 29, 22 },
	},
	run = {
		from = 8, to = 11, stride = 5.6, top = 18, lean = -0.28, twist = 0.12, roll = 0.02,
		leg = {
			{ 0.0000, 52, 48, 6 }, { 0.0417, 53, 59, 0 }, { 0.0833, 52, 68, 0 }, { 0.1250, 48, 73, 1 }, { 0.1667, 42, 74, 1 }, { 0.2083, 33, 72, -1 }, { 0.2500, 25, 69, -9 }, { 0.2917, 19, 68, -23 },
			{ 0.3333, 15, 68, -43 }, { 0.3750, 9, 64, -55 }, { 0.4167, 6, 63, -64 }, { 0.4583, 17, 77, -64 }, { 0.5000, 32, 93, -61 }, { 0.5417, 47, 104, -56 }, { 0.5833, 61, 110, -49 }, { 0.6250, 73, 113, -40 },
			{ 0.6667, 82, 111, -31 }, { 0.7083, 86, 105, -22 }, { 0.7500, 86, 96, -13 }, { 0.7917, 83, 84, -5 }, { 0.8333, 77, 72, 2 }, { 0.8750, 68, 59, 6 }, { 0.9167, 58, 47, 8 }, { 0.9583, 54, 45, 8 },
		},
		arm = {
			{ 0.000, 54, 75 }, { 0.083, 48, 75 }, { 0.167, 31, 69 }, { 0.250, 8, 57 }, { 0.333, -15, 42 }, { 0.417, -32, 29 }, { 0.500, -38, 21 }, { 0.583, -32, 21 },
			{ 0.667, -15, 27 }, { 0.750, 8, 39 }, { 0.833, 31, 54 }, { 0.917, 48, 67 },
		},
		hop = { { 0.0000, 0 }, { 0.0625, 0 }, { 0.1250, 0 }, { 0.1875, 0 }, { 0.2500, 0 }, { 0.3125, 0 }, { 0.3750, 0 }, { 0.4375, 0 }, { 0.5000, 0 }, { 0.5625, 0 }, { 0.6250, 0 }, { 0.6875, 0 }, { 0.7500, 1 }, { 0.8125, 4 }, { 0.8750, 8 }, { 0.9375, 7 } },
	},
}

-- The Spider Lord (Rafa, 2026-12-28): slow, long, level steps under his robe, as if he glides, his head and back straight; his three pairs of arms
-- swing one after another, as his eyes blink. Worked out from the lengths of his legs, so his feet stay where they're set down. He runs in long bounds,
-- bent forward, his robe thrown out by his knees; it was worked out the same way, for his legs only.
Walk.gaits.spiderLord = {
	stride = 6, top = 12, reach = 1, lean = 0, twist = 0.07, roll = 0.02, look = 0.5, ripple = 0.1, sway = 0.6, chew = 0, -- (0: they part only as he bites)
	leap = { crouch = 0.5, time = 1.2, land = 0.5 },
	leg = {
		{ 0.0000, 32, 21, 9 }, { 0.0500, 32, 27, 3 }, { 0.1000, 31, 33, 0 }, { 0.1500, 30, 38, 0 }, { 0.2000, 28, 41, 0 }, { 0.2500, 25, 43, 0 }, { 0.3000, 22, 43, 0 }, { 0.3500, 18, 43, 0 },
		{ 0.4000, 13, 41, 0 }, { 0.4500, 8, 38, 0 }, { 0.5000, 6, 42, -3 }, { 0.5500, 2, 41, -6 }, { 0.6000, 0, 45, -10 }, { 0.6500, 0, 47, -11 }, { 0.7000, 9, 57, -12 }, { 0.7500, 21, 64, -10 },
		{ 0.8000, 30, 60, -6 }, { 0.8500, 35, 50, -3 }, { 0.9000, 35, 33, 5 }, { 0.9500, 31, 19, 7 },
	},
	arm = {
		{ 0.0000, 13, 34 }, { 0.1250, 10, 32 }, { 0.2500, 1, 25 }, { 0.3750, -9, 19 }, { 0.5000, -14, 16 }, { 0.6250, -11, 17 }, { 0.7500, -1, 23 }, { 0.8750, 9, 30 },
	},
	run = {
		from = 10, to = 14, stride = 11, top = 24, lean = -0.28, twist = 0.1, roll = 0.015,
		leg = {
			{ 0.0000, 37, 32, 6 }, { 0.0417, 38, 44, 1 }, { 0.0833, 38, 54, 0 }, { 0.1250, 35, 60, 0 }, { 0.1667, 31, 64, -1 }, { 0.2083, 26, 65, -4 }, { 0.2500, 19, 64, -7 }, { 0.2917, 14, 63, -12 },
			{ 0.3333, 10, 65, -20 }, { 0.3750, 5, 63, -26 }, { 0.4167, 5, 67, -29 }, { 0.4583, 12, 76, -30 }, { 0.5000, 21, 86, -30 }, { 0.5417, 33, 95, -28 }, { 0.5833, 48, 99, -26 }, { 0.6250, 59, 98, -23 },
			{ 0.6667, 66, 92, -19 }, { 0.7083, 68, 83, -15 }, { 0.7500, 66, 70, -11 }, { 0.7917, 62, 58, -7 }, { 0.8333, 56, 46, -3 }, { 0.8750, 50, 36, 2 }, { 0.9167, 44, 29, 6 }, { 0.9583, 41, 29, 7 },
		},
		arm = {
			{ 0.0000, 38, 78 }, { 0.1250, 29, 74 }, { 0.2500, 4, 58 }, { 0.3750, -24, 40 }, { 0.5000, -38, 32 }, { 0.6250, -29, 36 }, { 0.7500, -4, 52 }, { 0.8750, 24, 70 },
		},
		hop = { { 0.0000, 0 }, { 0.0625, 0 }, { 0.1250, 0 }, { 0.1875, 0 }, { 0.2500, 0 }, { 0.3125, 0 }, { 0.3750, 0 }, { 0.4375, 0 }, { 0.5000, 0 }, { 0.5625, 0 }, { 0.6250, 0 }, { 0.6875, 0 }, { 0.7500, 1 }, { 0.8125, 5 }, { 0.8750, 11 }, { 0.9375, 16 } },
	},
}

-- The Spider (tools/build-spider.py): a prowl that never rises out of its crouch, level and quick, its two pairs of arms swinging one after the other as a
-- spider's legs do; it runs bent right over, low, its arms reaching. Its leg angles too were worked out from the path of a foot, for its legs only.
Walk.gaits.spider = {
	stride = 2.3, top = 10, reach = 1, lean = -0.05, twist = 0.09, roll = 0.03, look = 0.7, ripple = 0.22, chew = 0.4,
	leg = {
		{ 0.0000, 80, 68, 12 }, { 0.0500, 80, 76, 4 }, { 0.1000, 79, 83, 0 }, { 0.1500, 76, 89, 0 }, { 0.2000, 71, 92, 0 }, { 0.2500, 64, 94, 0 }, { 0.3000, 57, 95, 0 }, { 0.3500, 49, 95, 0 },
		{ 0.4000, 40, 94, 0 }, { 0.4500, 34, 95, -5 }, { 0.5000, 30, 100, -17 }, { 0.5500, 26, 102, -29 }, { 0.6000, 17, 96, -34 }, { 0.6500, 16, 96, -36 }, { 0.7000, 29, 109, -38 }, { 0.7500, 54, 124, -30 },
		{ 0.8000, 83, 128, -15 }, { 0.8500, 95, 116, -4 }, { 0.9000, 91, 93, 3 }, { 0.9500, 83, 73, 10 },
	},
	arm = {
		{ 0.000, 6, 57 }, { 0.083, 3, 58 }, { 0.167, -4, 56 }, { 0.250, -14, 53 }, { 0.333, -24, 49 }, { 0.417, -31, 45 }, { 0.500, -34, 43 }, { 0.583, -31, 42 },
		{ 0.667, -24, 44 }, { 0.750, -14, 47 }, { 0.833, -4, 51 }, { 0.917, 3, 55 },
	},
	run = {
		from = 6, to = 9, stride = 4.6, top = 16, lean = -0.26, twist = 0.14, roll = 0.025,
		leg = {
			{ 0.0000, 83, 78, 6 }, { 0.0417, 84, 94, 1 }, { 0.0833, 82, 108, 0 }, { 0.1250, 71, 115, 0 }, { 0.1667, 55, 114, 0 }, { 0.2083, 36, 108, -3 }, { 0.2500, 21, 102, -15 }, { 0.2917, 10, 95, -31 },
			{ 0.3333, -4, 82, -43 }, { 0.3750, -21, 59, -46 }, { 0.4167, -32, 46, -51 }, { 0.4583, -32, 49, -57 }, { 0.5000, -24, 66, -60 }, { 0.5417, -14, 86, -57 }, { 0.5833, 0, 107, -50 }, { 0.6250, 18, 128, -40 },
			{ 0.6667, 47, 146, -30 }, { 0.7083, 90, 155, -23 }, { 0.7500, 114, 148, -20 }, { 0.7917, 112, 130, -15 }, { 0.8333, 103, 110, -6 }, { 0.8750, 93, 91, 2 }, { 0.9167, 85, 76, 4 }, { 0.9583, 81, 71, 5 },
		},
		arm = {
			{ 0.000, 16, 63 }, { 0.083, 12, 64 }, { 0.167, 1, 61 }, { 0.250, -14, 56 }, { 0.333, -29, 50 }, { 0.417, -40, 45 }, { 0.500, -44, 41 }, { 0.583, -40, 40 },
			{ 0.667, -29, 43 }, { 0.750, -14, 48 }, { 0.833, 1, 54 }, { 0.917, 12, 59 },
		},
		hop = { { 0.0000, 0 }, { 0.0625, 0 }, { 0.1250, 0 }, { 0.1875, 0 }, { 0.2500, 0 }, { 0.3125, 0 }, { 0.3750, 0 }, { 0.4375, 0 }, { 0.5000, 0 }, { 0.5625, 0 }, { 0.6250, 0 }, { 0.6875, 2 }, { 0.7500, 6 }, { 0.8125, 9 }, { 0.8750, 8 }, { 0.9375, 4 } },
	},
}

-- The Pillbug (tools/build-pillbug.py): a brisk waddle on short, bent legs, its ball of a shell rocking from foot to foot, so it hardly leans or turns;
-- its arms swing outside the shell. Its leg angles too were worked out from the path of a foot, for its legs only.
Walk.gaits.pillbug = {
	stride = 2.5, top = 10, reach = 1, lean = 0, twist = 0.05, roll = 0.045, look = 0.4,
	leg = {
		{ 0.0000, 44, 42, 12 }, { 0.0500, 41, 45, 3 }, { 0.1000, 39, 49, 0 }, { 0.1500, 35, 51, -1 }, { 0.2000, 30, 50, -1 }, { 0.2500, 23, 47, 0 }, { 0.3000, 17, 45, 1 }, { 0.3500, 12, 42, 1 },
		{ 0.4000, 5, 39, 0 }, { 0.4500, 3, 44, -4 }, { 0.5000, 2, 51, -12 }, { 0.5500, 1, 58, -22 }, { 0.6000, 0, 62, -32 }, { 0.6500, 15, 82, -41 }, { 0.7000, 30, 94, -39 }, { 0.7500, 45, 98, -28 },
		{ 0.8000, 57, 93, -16 }, { 0.8500, 60, 80, -4 }, { 0.9000, 56, 61, 7 }, { 0.9500, 50, 48, 12 },
	},
	arm = {
		{ 0.000, 22, 45 }, { 0.083, 18, 46 }, { 0.167, 7, 43 }, { 0.250, -8, 38 }, { 0.333, -23, 32 }, { 0.417, -34, 26 }, { 0.500, -38, 23 }, { 0.583, -34, 22 },
		{ 0.667, -23, 25 }, { 0.750, -8, 30 }, { 0.833, 7, 36 }, { 0.917, 18, 42 },
	},
	run = {
		from = 8, to = 11, stride = 4.6, top = 15, lean = -0.12, twist = 0.07, roll = 0.03,
		leg = {
			{ 0.0000, 41, 35, 6 }, { 0.0417, 42, 49, 0 }, { 0.0833, 41, 61, 0 }, { 0.1250, 37, 67, 1 }, { 0.1667, 29, 67, 1 }, { 0.2083, 20, 64, -4 }, { 0.2500, 13, 65, -14 }, { 0.2917, 9, 68, -29 },
			{ 0.3333, 7, 70, -43 }, { 0.3750, 4, 69, -53 }, { 0.4167, 6, 74, -58 }, { 0.4583, 15, 90, -57 }, { 0.5000, 27, 106, -54 }, { 0.5417, 40, 115, -49 }, { 0.5833, 54, 121, -43 }, { 0.6250, 68, 124, -36 },
			{ 0.6667, 78, 120, -28 }, { 0.7083, 82, 112, -21 }, { 0.7500, 81, 100, -12 }, { 0.7917, 76, 85, -5 }, { 0.8333, 69, 69, 2 }, { 0.8750, 56, 47, 6 }, { 0.9167, 44, 26, 8 }, { 0.9583, 41, 27, 8 },
		},
		arm = {
			{ 0.000, 38, 69 }, { 0.083, 33, 70 }, { 0.167, 18, 65 }, { 0.250, -2, 56 }, { 0.333, -22, 46 }, { 0.417, -37, 37 }, { 0.500, -42, 31 }, { 0.583, -37, 30 },
			{ 0.667, -22, 35 }, { 0.750, -2, 44 }, { 0.833, 18, 54 }, { 0.917, 33, 63 },
		},
		hop = { { 0.0000, 0 }, { 0.0625, 0 }, { 0.1250, 0 }, { 0.1875, 0 }, { 0.2500, 0 }, { 0.3125, 0 }, { 0.3750, 0 }, { 0.4375, 0 }, { 0.5000, 0 }, { 0.5625, 0 }, { 0.6250, 0 }, { 0.6875, 2 }, { 0.7500, 5 }, { 0.8125, 9 }, { 0.8750, 12 }, { 0.9375, 8 } },
	},
}

-- The rodents (tools/build-rodents.py): quick little steps on short legs, leaning into a run. The leg angles were worked out from the path of a foot, as the
-- Stickbug's, for the Mouse Guard's and Ranger's legs; the others' are nearly the same shape, so they step the same at their own stride.
Walk.gaits.mouse = {
	stride = 1.2, top = 8, reach = 1, lean = 0, twist = 0.08, roll = 0.05, look = 0.7,
	leg = {
		{ 0.0000, 45, 43, 14 }, { 0.0500, 43, 44, 4 }, { 0.1000, 41, 48, -1 }, { 0.1500, 37, 51, -1 }, { 0.2000, 31, 50, 0 }, { 0.2500, 25, 48, 1 }, { 0.3000, 18, 46, 1 }, { 0.3500, 12, 43, 1 },
		{ 0.4000, 7, 44, -2 }, { 0.4500, 10, 57, -10 }, { 0.5000, 13, 69, -20 }, { 0.5500, 16, 78, -32 }, { 0.6000, 20, 85, -45 }, { 0.6500, 16, 86, -49 }, { 0.7000, 23, 92, -45 }, { 0.7500, 42, 99, -31 },
		{ 0.8000, 56, 94, -18 }, { 0.8500, 61, 80, -4 }, { 0.9000, 57, 58, 7 }, { 0.9500, 49, 41, 13 },
	},
	arm = {
		{ 0.000, 29, 43 }, { 0.083, 26, 43 }, { 0.167, 18, 41 }, { 0.250, 7, 37 }, { 0.333, -4, 32 }, { 0.417, -12, 28 }, { 0.500, -15, 25 }, { 0.583, -12, 25 },
		{ 0.667, -4, 27 }, { 0.750, 7, 31 }, { 0.833, 18, 36 }, { 0.917, 26, 40 },
	},
	run = {
		from = 5, to = 8, stride = 2.5, top = 13, lean = -0.18, twist = 0.09, roll = 0.03,
		leg = {
			{ 0.0000, 39, 28, 4 }, { 0.0417, 43, 50, 0 }, { 0.0833, 42, 65, 1 }, { 0.1250, 35, 72, 2 }, { 0.1667, 27, 73, -3 }, { 0.2083, 23, 80, -15 }, { 0.2500, 21, 83, -29 }, { 0.2917, 20, 84, -47 },
			{ 0.3333, 8, 83, -58 }, { 0.3750, -8, 75, -67 }, { 0.4167, -11, 77, -70 }, { 0.4583, -1, 92, -68 }, { 0.5000, 14, 109, -63 }, { 0.5417, 30, 121, -56 }, { 0.5833, 51, 129, -48 }, { 0.6250, 71, 130, -38 },
			{ 0.6667, 84, 123, -29 }, { 0.7083, 87, 111, -20 }, { 0.7500, 84, 96, -12 }, { 0.7917, 77, 79, -4 }, { 0.8333, 68, 61, 2 }, { 0.8750, 54, 41, 5 }, { 0.9167, 41, 22, 6 }, { 0.9583, 38, 22, 6 },
		},
		arm = {
			{ 0.000, 44, 87 }, { 0.083, 39, 88 }, { 0.167, 24, 83 }, { 0.250, 4, 76 }, { 0.333, -16, 66 }, { 0.417, -31, 58 }, { 0.500, -36, 53 }, { 0.583, -31, 52 },
			{ 0.667, -16, 57 }, { 0.750, 4, 64 }, { 0.833, 24, 74 }, { 0.917, 39, 82 },
		},
		hop = { { 0.0000, 0 }, { 0.0625, 0 }, { 0.1250, 0 }, { 0.1875, 0 }, { 0.2500, 0 }, { 0.3125, 0 }, { 0.3750, 0 }, { 0.4375, 0 }, { 0.5000, 0 }, { 0.5625, 0 }, { 0.6250, 2 }, { 0.6875, 8 }, { 0.7500, 12 }, { 0.8125, 8 }, { 0.8750, 6 }, { 0.9375, 3 } },
	},
}
local function small(walk: { [string]: number }, run: { [string]: number }, hop: number) -- the Mouse's, with these numbers of its own; hop: how high, times the Mouse's
	local g: any = table.clone(Walk.gaits.mouse)
	g.run = table.clone(g.run)
	for k, v in walk do
		g[k] = v
	end
	for k, v in run do
		g.run[k] = v
	end
	g.run.hop = {}
	for i, r in Walk.gaits.mouse.run.hop do
		g.run.hop[i] = { r[1], r[2] * hop }
	end
	return g
end
Walk.gaits.scout = small({ stride = 1.36, roll = 0.04, look = 1 }, { stride = 2.71, lean = -0.14 }, 1.15) -- longer legs, more upright
Walk.gaits.courier = small({ stride = 1.02, twist = 0.1, look = 1 }, { stride = 2.02, lean = -0.25 }, 1) -- bent low
Walk.gaits.bruiser = small({ stride = 0.97, twist = 0.1, roll = 0.09, look = 0.5 }, { stride = 1.87, top = 11, lean = -0.12, twist = 0.13, roll = 0.07 }, 0.8) -- it waddles

-- Axe Mouse (tools/build-axe-mouse.py printed the rows, off the walk and run of tools/rig-mouse-warrior.py): short, bent legs in heavy boots. His feet cover
-- 0.86 studs a cycle walking and 1.46 running; past that they slide, as the ant's do. His wings are his cloak.
Walk.gaits.axeMouse = {
	stride = 1.3, top = 5, reach = 1, lean = -0.05, twist = 0.1, roll = 0.04, look = 0.7,
	leg = {
		{ 0.0000, 43, 69, 13 }, { 0.0500, 39, 63, 8 }, { 0.1000, 34, 53, 3 }, { 0.1500, 29, 45, 0 }, { 0.2000, 26, 44, 0 }, { 0.2500, 24, 46, 0 }, { 0.3000, 23, 50, 0 }, { 0.3500, 23, 56, 0 },
		{ 0.4000, 24, 69, -4 }, { 0.4500, 28, 85, -11 }, { 0.5000, 31, 99, -19 }, { 0.5500, 32, 108, -26 }, { 0.6000, 30, 110, -31 }, { 0.6500, 25, 109, -30 }, { 0.7000, 23, 107, -22 }, { 0.7500, 24, 100, -12 },
		{ 0.8000, 30, 90, -4 }, { 0.8500, 37, 83, 1 }, { 0.9000, 45, 81, 6 }, { 0.9500, 46, 75, 10 },
	},
	arm = {
		{ 0.000, 27, 23 }, { 0.083, 24, 22 }, { 0.167, 15, 19 }, { 0.250, 3, 14 }, { 0.333, -9, 13 }, { 0.417, -18, 13 }, { 0.500, -21, 13 }, { 0.583, -18, 13 },
		{ 0.667, -9, 13 }, { 0.750, 3, 14 }, { 0.833, 15, 19 }, { 0.917, 24, 22 },
	},
	run = {
		from = 4, to = 7, stride = 2.2, top = 9, lean = -0.1, twist = 0.17, roll = 0.04,
		leg = {
			{ 0.0000, 35, 47, 9 }, { 0.0417, 35, 55, 5 }, { 0.0833, 36, 69, 0 }, { 0.1250, 35, 81, -1 }, { 0.1667, 32, 86, 0 }, { 0.2083, 28, 88, -1 }, { 0.2500, 31, 102, -9 }, { 0.2917, 38, 118, -26 },
			{ 0.3333, 43, 122, -40 }, { 0.3750, 43, 124, -43 }, { 0.4167, 37, 124, -41 }, { 0.4583, 32, 126, -35 }, { 0.5000, 31, 128, -30 }, { 0.5417, 31, 131, -23 }, { 0.5833, 32, 132, -17 }, { 0.6250, 36, 129, -11 },
			{ 0.6667, 42, 125, -4 }, { 0.7083, 47, 112, -2 }, { 0.7500, 50, 97, 3 }, { 0.7917, 51, 86, 2 }, { 0.8333, 48, 69, 3 }, { 0.8750, 43, 50, 6 }, { 0.9167, 37, 35, 8 }, { 0.9583, 35, 38, 8 },
		},
		arm = {
			{ 0.000, 37, 81 }, { 0.083, 31, 78 }, { 0.167, 16, 72 }, { 0.250, -6, 66 }, { 0.333, -27, 66 }, { 0.417, -43, 66 }, { 0.500, -49, 66 }, { 0.583, -43, 66 },
			{ 0.667, -27, 66 }, { 0.750, -6, 66 }, { 0.833, 16, 72 }, { 0.917, 31, 78 },
		},
		hop = { { 0.0000, 0 }, { 0.0625, 0 }, { 0.1250, 0 }, { 0.1875, 0 }, { 0.2500, 0 }, { 0.3125, 0 }, { 0.3750, 0 }, { 0.4375, 0 }, { 0.5000, 0 }, { 0.5625, 0 }, { 0.6250, 0 }, { 0.6875, 0 }, { 0.7500, 1 }, { 0.8125, 3 }, { 0.8750, 4 }, { 0.9375, 2 } },
	},
}
Walk.gaits.axeMouse.wings = { 0.04, 0.18 }

-- The three rabbits (tools/build-rabbits.py printed the rows, off their rigs): as the Axe Mouse. The Mauler's wings are his cloak.
Walk.gaits.rabbitBerserker = {
	stride = 1.3, top = 5, reach = 1, lean = -0.05, twist = 0.1, roll = 0.04, look = 0.7,
	leg = {
		{ 0.0000, 44, 87, 13 }, { 0.0500, 40, 81, 8 }, { 0.1000, 36, 72, 3 }, { 0.1500, 31, 65, 0 }, { 0.2000, 27, 64, 0 }, { 0.2500, 24, 64, 0 }, { 0.3000, 21, 66, 0 }, { 0.3500, 18, 68, 0 },
		{ 0.4000, 20, 79, -4 }, { 0.4500, 25, 95, -11 }, { 0.5000, 31, 109, -19 }, { 0.5500, 36, 117, -27 }, { 0.6000, 35, 117, -31 }, { 0.6500, 28, 113, -30 }, { 0.7000, 22, 108, -23 }, { 0.7500, 21, 102, -12 },
		{ 0.8000, 27, 97, -4 }, { 0.8500, 37, 96, 1 }, { 0.9000, 47, 97, 6 }, { 0.9500, 48, 93, 10 },
	},
	arm = {
		{ 0.000, 27, 23 }, { 0.083, 24, 22 }, { 0.167, 15, 19 }, { 0.250, 3, 14 }, { 0.333, -9, 13 }, { 0.417, -18, 13 }, { 0.500, -21, 13 }, { 0.583, -18, 13 },
		{ 0.667, -9, 13 }, { 0.750, 3, 14 }, { 0.833, 15, 19 }, { 0.917, 24, 22 },
	},
	run = {
		from = 4, to = 7, stride = 2.2, top = 9, lean = -0.14, twist = 0.17, roll = 0.04,
		leg = {
			{ 0.0000, 37, 62, 9 }, { 0.0417, 37, 70, 5 }, { 0.0833, 36, 82, 0 }, { 0.1250, 33, 93, -1 }, { 0.1667, 28, 95, 1 }, { 0.2083, 23, 94, -1 }, { 0.2500, 27, 109, -12 }, { 0.2917, 42, 129, -25 },
			{ 0.3333, 54, 135, -39 }, { 0.3750, 54, 135, -42 }, { 0.4167, 46, 133, -40 }, { 0.4583, 40, 131, -39 }, { 0.5000, 37, 131, -30 }, { 0.5417, 36, 131, -25 }, { 0.5833, 37, 132, -16 }, { 0.6250, 40, 134, -10 },
			{ 0.6667, 45, 129, -4 }, { 0.7083, 49, 125, -1 }, { 0.7500, 53, 116, 1 }, { 0.7917, 54, 103, 2 }, { 0.8333, 52, 87, 4 }, { 0.8750, 47, 69, 6 }, { 0.9167, 43, 56, 8 }, { 0.9583, 39, 57, 7 },
		},
		arm = {
			{ 0.000, 37, 81 }, { 0.083, 31, 78 }, { 0.167, 16, 72 }, { 0.250, -6, 66 }, { 0.333, -27, 66 }, { 0.417, -43, 66 }, { 0.500, -49, 66 }, { 0.583, -43, 66 },
			{ 0.667, -27, 66 }, { 0.750, -6, 66 }, { 0.833, 16, 72 }, { 0.917, 31, 78 },
		},
		hop = { { 0.0000, 0 }, { 0.0625, 0 }, { 0.1250, 0 }, { 0.1875, 0 }, { 0.2500, 0 }, { 0.3125, 0 }, { 0.3750, 0 }, { 0.4375, 0 }, { 0.5000, 0 }, { 0.5625, 0 }, { 0.6250, 0 }, { 0.6875, 0 }, { 0.7500, 1 }, { 0.8125, 4 }, { 0.8750, 4 }, { 0.9375, 2 } },
	},
}
Walk.gaits.rabbitSwordsman = {
	stride = 1.1, top = 5, reach = 1, lean = -0.05, twist = 0.1, roll = 0.04, look = 0.7,
	leg = {
		{ 0.0000, 42, 65, 13 }, { 0.0500, 39, 62, 8 }, { 0.1000, 36, 57, 3 }, { 0.1500, 33, 58, 0 }, { 0.2000, 31, 59, 0 }, { 0.2500, 28, 61, 0 }, { 0.3000, 26, 66, 0 }, { 0.3500, 24, 70, 0 },
		{ 0.4000, 24, 80, -4 }, { 0.4500, 28, 96, -10 }, { 0.5000, 33, 113, -19 }, { 0.5500, 36, 121, -27 }, { 0.6000, 35, 123, -31 }, { 0.6500, 28, 120, -30 }, { 0.7000, 24, 116, -23 }, { 0.7500, 25, 108, -12 },
		{ 0.8000, 31, 98, -3 }, { 0.8500, 40, 93, 1 }, { 0.9000, 45, 83, 6 }, { 0.9500, 46, 72, 10 },
	},
	arm = {
		{ 0.000, 27, 23 }, { 0.083, 24, 22 }, { 0.167, 15, 19 }, { 0.250, 3, 14 }, { 0.333, -9, 13 }, { 0.417, -18, 13 }, { 0.500, -21, 13 }, { 0.583, -18, 13 },
		{ 0.667, -9, 13 }, { 0.750, 3, 14 }, { 0.833, 15, 19 }, { 0.917, 24, 22 },
	},
	run = {
		from = 4, to = 7, stride = 1.8, top = 9, lean = -0.1, twist = 0.17, roll = 0.04,
		leg = {
			{ 0.0000, 31, 34, 9 }, { 0.0417, 35, 55, 5 }, { 0.0833, 37, 80, 0 }, { 0.1250, 36, 94, 0 }, { 0.1667, 33, 98, 0 }, { 0.2083, 29, 99, -1 }, { 0.2500, 32, 113, -12 }, { 0.2917, 44, 134, -25 },
			{ 0.3333, 55, 137, -38 }, { 0.3750, 56, 138, -43 }, { 0.4167, 49, 139, -41 }, { 0.4583, 43, 141, -35 }, { 0.5000, 40, 142, -30 }, { 0.5417, 39, 143, -24 }, { 0.5833, 40, 141, -16 }, { 0.6250, 43, 137, -8 },
			{ 0.6667, 47, 134, -7 }, { 0.7083, 50, 125, -1 }, { 0.7500, 52, 112, 1 }, { 0.7917, 51, 95, 2 }, { 0.8333, 48, 72, 4 }, { 0.8750, 39, 39, 6 }, { 0.9167, 30, 10, 7 }, { 0.9583, 30, 16, 8 },
		},
		arm = {
			{ 0.000, 37, 81 }, { 0.083, 31, 78 }, { 0.167, 16, 72 }, { 0.250, -6, 66 }, { 0.333, -27, 66 }, { 0.417, -43, 66 }, { 0.500, -49, 66 }, { 0.583, -43, 66 },
			{ 0.667, -27, 66 }, { 0.750, -6, 66 }, { 0.833, 16, 72 }, { 0.917, 31, 78 },
		},
		hop = { { 0.0000, 0 }, { 0.0625, 1 }, { 0.1250, 1 }, { 0.1875, 0 }, { 0.2500, 0 }, { 0.3125, 0 }, { 0.3750, 0 }, { 0.4375, 0 }, { 0.5000, 0 }, { 0.5625, 0 }, { 0.6250, 3 }, { 0.6875, 0 }, { 0.7500, 1 }, { 0.8125, 2 }, { 0.8750, 4 }, { 0.9375, 2 } },
	},
}
Walk.gaits.rabbitMauler = {
	stride = 1, top = 4.5, reach = 1, lean = -0.05, twist = 0.1, roll = 0.04, look = 0.7,
	leg = {
		{ 0.0000, 72, 71, 13 }, { 0.0500, 65, 65, 8 }, { 0.1000, 60, 60, 3 }, { 0.1500, 63, 66, 0 }, { 0.2000, 61, 66, 0 }, { 0.2500, 59, 68, 0 }, { 0.3000, 59, 71, 0 }, { 0.3500, 59, 76, 0 },
		{ 0.4000, 70, 91, -4 }, { 0.4500, 87, 109, -11 }, { 0.5000, 104, 123, -19 }, { 0.5500, 116, 129, -27 }, { 0.6000, 117, 132, -31 }, { 0.6500, 113, 137, -30 }, { 0.7000, 103, 135, -23 }, { 0.7500, 91, 125, -12 },
		{ 0.8000, 84, 110, -4 }, { 0.8500, 81, 93, 1 }, { 0.9000, 80, 82, 6 }, { 0.9500, 79, 76, 10 },
	},
	arm = {
		{ 0.000, 27, 23 }, { 0.083, 24, 22 }, { 0.167, 15, 19 }, { 0.250, 3, 14 }, { 0.333, -9, 13 }, { 0.417, -18, 13 }, { 0.500, -21, 13 }, { 0.583, -18, 13 },
		{ 0.667, -9, 13 }, { 0.750, 3, 14 }, { 0.833, 15, 19 }, { 0.917, 24, 22 },
	},
	run = {
		from = 4, to = 7, stride = 1.5, top = 7.5, lean = -0.08, twist = 0.17, roll = 0.04,
		leg = {
			{ 0.0000, 45, 46, 9 }, { 0.0417, 57, 62, 4 }, { 0.0833, 73, 85, 0 }, { 0.1250, 81, 97, 0 }, { 0.1667, 82, 102, 0 }, { 0.2083, 82, 105, -1 }, { 0.2500, 93, 112, -14 }, { 0.2917, 132, 124, -27 },
			{ 0.3333, 130, 103, -41 }, { 0.3750, 130, 99, -43 }, { 0.4167, 131, 106, -41 }, { 0.4583, 134, 115, -35 }, { 0.5000, 136, 122, -30 }, { 0.5417, 136, 129, -25 }, { 0.5833, 136, 132, -15 }, { 0.6250, 130, 131, -9 },
			{ 0.6667, 121, 127, -5 }, { 0.7083, 112, 117, -1 }, { 0.7500, 102, 102, 3 }, { 0.7917, 89, 92, 1 }, { 0.8333, 69, 42, -3 }, { 0.8750, 62, 56, 7 }, { 0.9167, 47, 39, 8 }, { 0.9583, 45, 40, 8 },
		},
		arm = {
			{ 0.000, 37, 81 }, { 0.083, 31, 78 }, { 0.167, 16, 72 }, { 0.250, -6, 66 }, { 0.333, -27, 66 }, { 0.417, -43, 66 }, { 0.500, -49, 66 }, { 0.583, -43, 66 },
			{ 0.667, -27, 66 }, { 0.750, -6, 66 }, { 0.833, 16, 72 }, { 0.917, 31, 78 },
		},
		hop = { { 0.0000, 0 }, { 0.0625, 1 }, { 0.1250, 1 }, { 0.1875, 0 }, { 0.2500, 0 }, { 0.3125, 0 }, { 0.3750, 1 }, { 0.4375, 0 }, { 0.5000, 0 }, { 0.5625, 1 }, { 0.6250, 0 }, { 0.6875, 0 }, { 0.7500, 1 }, { 0.8125, 2 }, { 0.8750, 3 }, { 0.9375, 1 } },
	},
}
Walk.gaits.rabbitMauler.wings = { 0.04, 0.18 }
-- The Mauler on his new body (tools/build-rabbits.py, mauler-refit), the rodents' standard rabbit: baked animations (Clips.luau), at their own strides.
Walk.gaits.mauler = table.clone(Walk.gaits.rabbitMauler)
Walk.gaits.mauler.clips, Walk.gaits.mauler.stride, Walk.gaits.mauler.top = "RabbitMauler", 0.8, 1.6
Walk.gaits.mauler.run = table.clone(Walk.gaits.rabbitMauler.run)
Walk.gaits.mauler.run.from, Walk.gaits.mauler.run.to, Walk.gaits.mauler.run.stride, Walk.gaits.mauler.run.top = 2.5, 5, 1.67, 5
-- The Hare: the same, with his own animations (tools/hare_anims.py) and strides.
Walk.gaits.hare = table.clone(Walk.gaits.mauler)
Walk.gaits.hare.clips, Walk.gaits.hare.stride, Walk.gaits.hare.top, Walk.gaits.hare.wings = "Hare", 1.61, 3.2, nil
Walk.gaits.hare.run = table.clone(Walk.gaits.mauler.run)
Walk.gaits.hare.run.from, Walk.gaits.hare.run.to, Walk.gaits.hare.run.stride, Walk.gaits.hare.run.top = 4.5, 8, 3.16, 7

-- Row j's phase and column k, carrying on past either end of the cycle (n rows).
local function row(rows: { { number } }, k: number, n: number, j: number): (number, number)
	local w = (j - 1) // n
	local r = rows[j - w * n]
	return r[1] + w, r[k]
end

-- Gait and mace rows are immutable during playback. Share each cubic across
-- rigs and frames, keeping the original arithmetic order and wraparound.
local curves = setmetatable({}, { __mode = "k" })
local function compile(rows, k)
	local columns = curves[rows] or {}
	curves[rows] = columns
	local n = #rows
	local data = table.create(n * 6)
	for i = 1, n do
		local p0, a0 = row(rows, k, n, i - 1)
		local p1, a1 = row(rows, k, n, i)
		local p2, a2 = row(rows, k, n, i + 1)
		local p3, a3 = row(rows, k, n, i + 2)
		local d = p2 - p1
		local m1, m2 = (a2 - a0) / (p2 - p0) * d, (a3 - a1) / (p3 - p1) * d
		local j = i * 6
		data[j-5], data[j-4], data[j-3], data[j-2] = p1, d, a1, m1
		data[j-1], data[j] = 3 * (a2 - a1) - 2 * m1 - m2, m1 + m2 - 2 * (a2 - a1)
	end
	columns[k] = data
	return data
end

function Walk.at(rows: { { number } }, k: number, phase: number): number
	local columns = curves[rows]
	local data = (columns and columns[k]) or compile(rows, k)
	local p = phase % 1
	local i = #data - 5
	while data[i] > p do
		i -= 6
	end
	local u = (p - data[i]) / data[i+1]
	return math.rad(data[i+2] + u * (data[i+3] + u * (data[i+4] + u * data[i+5])))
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
	local g, s, r, p, m, x = Walk.gaits.generic, Walk.gaits.stickbug, Walk.gaits.roach, Walk.gaits.pillbug, Walk.gaits.mouse, Walk.gaits.axeMouse
	local sp = Walk.gaits.spider
	local b, w, k = Walk.gaits.rabbitBerserker, Walk.gaits.rabbitSwordsman, Walk.gaits.rabbitMauler
	assert(Walk.mix(g.arm, g.run.arm, 2, 0, 0.5) == (Walk.at(g.arm, 2, 0) + Walk.at(g.run.arm, 2, 0)) / 2, "Walk.mix halfway")
	assert(Walk.gaits.scout.run.leg == m.run.leg and Walk.gaits.scout.run.stride ~= m.run.stride and m.run.hop ~= Walk.gaits.scout.run.hop, "small keeps the Mouse's own numbers")
	for _, rows in { Walk.leg, Walk.arm, sp.leg, sp.arm, sp.run.leg, sp.run.arm, g.leg, g.arm, g.run.leg, g.run.arm, Walk.gaits.antMajor.leg, s.leg, s.arm, s.run.leg, s.run.arm, r.leg, r.arm, r.run.leg, r.run.arm, p.leg, p.arm, p.run.leg, p.run.arm, m.leg, m.arm, m.run.leg, m.run.arm, x.leg, x.arm, x.run.leg, x.run.arm, b.leg, b.arm, b.run.leg, b.run.arm, w.leg, w.arm, w.run.leg, w.run.arm, k.leg, k.arm, k.run.leg, k.run.arm, Walk.gaits.spiderLord.leg, Walk.gaits.spiderLord.arm, Walk.gaits.spiderLord.run.leg, Walk.gaits.spiderLord.run.arm } do
		assert(rows[1][1] == 0, "a walk's first row is phase 0")
		for _, r in rows do
			assert(math.abs(Walk.at(rows, 2, r[1]) - math.rad(r[2])) < 1e-6 and math.abs(Walk.at(rows, 3, r[1] - 3) - math.rad(r[3])) < 1e-4, "Walk.at rows")
		end
		assert(math.abs(Walk.at(rows, 2, 0.9999) - Walk.at(rows, 2, 0)) < 0.01, "Walk.at wraps round")
	end
end

return Walk
