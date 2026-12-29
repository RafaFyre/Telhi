-- Keyed moves of the whole body (Mereum's): his leap (crouch, legs straight as he takes off, arms up, down on one knee and his left fist),
-- the Spider Lord's, after it, on six arms; the staff raised for Comrades, and tapped twice for Ant Hole. An ability names its move in Heroes.luau (`move`), the
-- server starts it (HeroBody.move) and BugAnim plays it over whatever the limbs were doing.
local smooth = require(script.Parent.PoseSwing).smooth

local Moves = {}

-- Where a limb's end goes from its hip or shoulder, and which way its knee or elbow points. In studs, upright, facing
-- -Z; +X is outward, on either side (for the staff arm, his right).
-- palm (optional): which way the hand's palm turns.
export type Reach = { at: Vector3, bend: Vector3, palm: Vector3? }
export type Leg = { at: Vector3, bend: Vector3, toes: number, point: number } -- radians: the foot turned out, and tipped (- toes down)
-- A limb a pose leaves out carries on as it was. lean (+ back), roll (+ to his left) and wings (+ raised behind):
-- radians. fist: 1 closes his left hand. down: 1 cocks his head at the ground, eyes on it (BugAnim). ground: 1 sets his lower foot on the ground, 0 leaves his hips at standing height.
export type Pose = {
	lean: number, roll: number, wings: number, fist: number, down: number,
	legs: { left: Leg, right: Leg, ground: number }?,
	hand: Reach?, -- his upper left arm
	low: { left: Reach, right: Reach }?, -- his lower arms
	arms: { { left: Reach?, right: Reach? } }?, -- the Spider Lord's, by pairs from the top, in place of hand, low and staff
	grab: number?, jaw: number?, -- his bite's: arms with weapons reach too, and how far his mandibles are open
	aim: number?, -- his web shot's: 1 points the arm at what he shoots (BugAnim: the Body's WebAt), as far out as `at` is
	staff: { at: Vector3, bend: Vector3, dir: Vector3, slide: number }?, -- dir: which way it points; slide: how far down it he grips it
}
export type Keys = { { any } } -- rows of { seconds, pose, curve in from the row before (or smooth) }; no pose is what he'd be doing anyway

local v = Vector3.new

local function sine(k: number): number -- how a leap goes from pose to pose: quick off the mark
	return math.sin(k * math.pi / 2)
end
local function reach(at: Vector3, bend: Vector3): Reach
	return { at = at, bend = bend }
end
local function leg(at: Vector3, bend: Vector3, toes: number, point: number): Leg
	return { at = at, bend = bend, toes = toes, point = point }
end

local squat, tuck = leg(v(0.35, -1.8, -0.45), v(0.85, 0.35, -0.5), 0.6, 0), leg(v(-0.15, -2.4, -0.5), v(0.85, 0.2, -0.6), 0.2, -0.9)
local spread, up = reach(v(2.6, -1.5, -0.5), v(0.4, 0.8, 0.6)), reach(v(2.9, 1.6, -0.6), v(0.6, -1, 0.2))

local CROUCH: Pose = {
	lean = -0.6, roll = 0, wings = 0.5, fist = 0, down = 0,
	legs = { left = squat, right = squat, ground = 1 },
	hand = reach(v(3, -1.3, -0.3), v(0.3, 1, 0.4)),
	low = { left = spread, right = spread },
	staff = { at = v(2.9, -1, -0.9), bend = v(0.5, 1, 0.4), dir = v(0, 1, 0), slide = 1.2 },
}
local long = leg(v(0.05, -4.65, 0.9), v(0.3, 0.1, -1), 0.1, -0.9) -- straight out behind him, on his toes
local PUSH: Pose = { -- off the ground: his arms halfway up
	lean = -0.3, roll = 0, wings = 0.25, fist = 0, down = 0.5,
	legs = { left = long, right = long, ground = 1 },
	hand = reach(v(2.35, 1.15, -0.4), v(0.65, 0.35, 0.15)),
	low = { left = reach(v(2.75, 0.05, -0.55), v(0.5, -0.1, 0.4)), right = reach(v(2.75, 0.05, -0.55), v(0.5, -0.1, 0.4)) },
	staff = { at = v(2.4, 1.25, -0.7), bend = v(0.75, 0.35, 0.15), dir = v(-0.15, 1, -0.05), slide = 0.6 },
}
local AIR: Pose = {
	lean = -0.15, roll = 0, wings = 0, fist = 0, down = 1,
	legs = { left = tuck, right = tuck, ground = 0 },
	hand = reach(v(1.7, 3.6, -0.5), v(1, -0.3, -0.1)),
	low = { left = up, right = up },
	staff = { at = v(1.9, 3.5, -0.5), bend = v(1, -0.3, -0.1), dir = v(-0.3, 1, -0.1), slide = 0 },
}
local RISE: Pose = table.clone(AIR) -- hanging already, his legs still trailing
RISE.legs = { left = long, right = long, ground = 0 }
local LAND: Pose = {
	lean = -0.8, roll = 0.25, wings = 0.45, fist = 1, down = 0,
	legs = {
		left = leg(v(0.62, -1.56, 1.95), v(1, -1.87, -0.6), 0, -0.5), -- kneeling
		right = leg(v(1.1, -1.8, -1), v(0.5, 1, -0.7), 0.35, 0),
		ground = 1,
	},
	hand = reach(v(0.6, -4.28, -0.3), v(1, 0.2, 0.5)), -- his fist on the ground
	low = { left = reach(v(1.6, -2.4, 0.4), v(1, 0.5, 0.6)), right = reach(v(1.2, -1.2, 0.2), v(1, 0.5, 0.8)) },
	-- The elbow swings round behind him on the way down: one pointing up here flips over halfway.
	staff = { at = v(3.6, -0.6, 0.8), bend = v(0.2, -0.2, 1), dir = v(0.2, 0.95, 0), slide = 1 },
}
local KING = { crouch = CROUCH, push = PUSH, rise = RISE, air = AIR, land = LAND }

-- The Spider Lord's, for his own legs and arms: his arms low and crooked as a spider's legs, thrown open like a fan, then down on one knee and
-- two of his left fists, a right one flung up behind. His knees stay forward, under his robe.
local function pairs3(top: Reach, mid: Reach, low: Reach): { { left: Reach, right: Reach } }
	return { { left = top, right = top }, { left = mid, right = mid }, { left = low, right = low } }
end
local crouched, trailing, drawn = leg(v(0.3, -2.3, -0.3), v(0.12, 0.3, -1), 0.3, 0), leg(v(0.05, -4.85, 0.9), v(0.2, 0.1, -1), 0.1, -0.9), leg(v(0, -2.9, -0.4), v(0.08, 0.2, -1), 0.15, -0.8)
local opened = pairs3(reach(v(2.6, 5.4, -0.6), v(1, -0.3, -0.1)), reach(v(4.6, 2.6, -0.6), v(0.6, -1, 0.2)), reach(v(3.6, 0.4, -0.9), v(0.3, -1, 0.3)))
Moves.lord = {
	crouch = {
		lean = -0.6, roll = 0, wings = 0, fist = 0, down = 0, legs = { left = crouched, right = crouched, ground = 1 },
		arms = pairs3(reach(v(4.6, -2.4, 1.2), v(0.4, 1, 0.4)), reach(v(4.4, -2.4, -0.4), v(0.4, 1, 0.3)), reach(v(2.9, -2.2, -1.6), v(0.6, 1, 0.1))),
	},
	push = {
		lean = -0.3, roll = 0, wings = 0, fist = 0, down = 0.5, legs = { left = trailing, right = trailing, ground = 1 },
		arms = pairs3(reach(v(4.3, 3, -0.5), v(0.7, 0.2, 0.5)), reach(v(4.7, 0.1, -0.5), v(0.5, -0.1, 0.8)), reach(v(3.4, -1.2, -0.8), v(0.5, 0.2, 0.8))),
	},
	rise = { lean = -0.15, roll = 0, wings = 0, fist = 0, down = 1, legs = { left = trailing, right = trailing, ground = 0 }, arms = opened },
	air = { lean = -0.15, roll = 0, wings = 0, fist = 0, down = 1, legs = { left = drawn, right = drawn, ground = 0 }, arms = opened },
	land = {
		lean = -0.8, roll = 0.25, wings = 0, fist = 0, down = 0,
		legs = { left = leg(v(0.4, -1.65, 2.05), v(0.5, -1.87, -0.6), 0, -0.5), right = leg(v(0.8, -1.95, -1.1), v(0.4, 1, -0.8), 0.25, 0), ground = 1 },
		arms = {
			{ left = reach(v(0.7, -4.2, -1), v(1, 0.2, 0.5)), right = reach(v(4.6, 2.2, 3), v(1, -0.2, -0.5)) },
			{ left = reach(v(2.6, -3.7, -0.6), v(1, 0.6, 0.3)), right = reach(v(4.6, -0.6, 2.2), v(0.5, 0.8, 0)) },
			{ left = reach(v(2.4, -1.6, 0.9), v(1, 0.5, 0.6)), right = reach(v(1.6, -1.6, -1.2), v(1, 0.5, 0.8)) },
		},
	},
}

-- His web shot, timed off the clip in Web.luau: his hand drawn to his hip, then snapped out at what he shoots, his palm turning up; the web leaves WEB
-- seconds in, his arm gives a little, and he holds it there a moment. Any of his hands can (Rafa), or all at once.
Moves.WEB = 0.3
local ARMS = { 1, 0.85, 0.64 } -- how long each pair's are, of the top one's (tools/build-spider-lord.py)
local function web(sides: { string }, pairs: { number }): Keys
	local function pose(lean: number, aim: number, at: Vector3, palm: Vector3, bend: Vector3): any
		local arms = {}
		for _, pair in pairs do
			arms[pair] = {}
			for _, side in sides do
				arms[pair][side] = { at = at * ARMS[pair], bend = bend, palm = palm }
			end
		end
		return { lean = lean, roll = 0, wings = 0, fist = 0, down = 0, aim = aim, arms = arms }
	end
	local drawn = pose(0.05, 0, v(1, -2.8, -1.8), v(-1, -0.3, 0), v(0.6, 0.1, 1))
	local out = pose(-0.12, 1, v(0, 0, -6.4), v(-0.25, 1, 0), v(0.7, -1, 0.2))
	local kicked = pose(-0.06, 1, v(0, 0, -5.7), v(-0.25, 1, 0), v(0.7, -1, 0.2))
	return { { 0 }, { 0.09, drawn }, { 0.21, out, sine }, { Moves.WEB, out }, { Moves.WEB + 0.05, kicked, sine }, { 0.5, out }, { 0.7, out }, { 1 } }
end
Moves.webs = {
	webRight = web({ "right" }, { 1 }), webLeft = web({ "left" }, { 1 }),
	webRightMid = web({ "right" }, { 2 }), webLeftMid = web({ "left" }, { 2 }),
	webRightLow = web({ "right" }, { 3 }), webLeftLow = web({ "left" }, { 3 }),
	webAll = web({ "right", "left" }, { 1, 2, 3 }),
}

-- Zil's bite: his four upper arms thrown wide and shut round what he seizes, then his head down on it, BITE seconds in. jaw: how far his mandibles are open.
Moves.BITE = 0.55
do
	local function pose(lean: number, down: number, jaw: number, top: Vector3, mid: Vector3): any
		local bend = v(1, 0.1, 0.3)
		return { lean = lean, roll = 0, wings = 0, fist = 0, down = down, grab = 1, jaw = jaw,
			arms = { { left = reach(top, bend), right = reach(top, bend) }, { left = reach(mid, bend), right = reach(mid, bend) } } }
	end
	local wide = pose(0.12, 0, 1, v(2.6, 0.6, -4.2), v(2.2, 0.4, -3.6))
	local shut = pose(-0.12, 0, 1, v(-0.9, -1.4, -4.2), v(-0.7, -0.4, -3.4))
	local bitten = pose(-0.6, 0.35, 0, v(-0.9, -0.6, -3.6), v(-0.7, 0.2, -2.9))
	Moves.bite = { { 0 }, { 0.14, wide, sine }, { 0.32, shut, sine }, { Moves.BITE - 0.08, shut }, { Moves.BITE, bitten, sine }, { 0.85, bitten }, { 1.15 } } :: Keys
end

local RAISE: Pose = {
	lean = 0.06, roll = 0, wings = 0.12, fist = 0, down = 0,
	hand = reach(v(2.5, -1.3, -1.7), v(0.6, -1, 0.5)),
	staff = { at = v(1.5, 3.6, -1.2), bend = v(1, -0.3, -0.3), dir = v(-0.3, 0.95, -0.1), slide = -1.9 },
}
local LIFT: Pose = {
	lean = 0.03, roll = 0, wings = 0, fist = 0, down = 0,
	staff = { at = v(1.25, -2.1, -2.1), bend = v(0.6, -0.6, 0.5), dir = v(0, 1, 0), slide = 0 },
}
local TAP: Pose = {
	lean = -0.05, roll = 0, wings = 0, fist = 0, down = 0,
	staff = { at = v(1.2, -3.4, -1.9), bend = v(0.6, -0.6, 0.5), dir = v(0, 1, 0), slide = 0 },
}

Moves.TAPPED = 0.72 -- seconds into `tap` at which the staff hits the ground the second time: Ant Hole opens (Abilities)
Moves.raise = { { 0 }, { 0.4, RAISE }, { 1.4, RAISE }, { 1.9 } } :: Keys
Moves.tap = { { 0 }, { 0.2, LIFT }, { 0.34, TAP }, { 0.4, TAP }, { 0.58, LIFT }, { Moves.TAPPED, TAP }, { 0.85, TAP }, { 1.1 } } :: Keys

local DRIVE, SNAP, TUCK, KNEEL = 0.1, 0.12, 0.25, 0.06 -- seconds a leap takes to straighten his legs, snap into the hang, draw his legs up after, and snap into the landing
local function cosine(k: number): number -- and into the landing: slow off it, then a dead stop
	return 1 - math.cos(k * math.pi / 2)
end

-- A leap's, timed as the server moves him: `crouch` seconds down, `time` in the air, `land` held where he lands. by: whose poses (Mereum's unless given).
function Moves.leap(a: { crouch: number, time: number, land: number }, by: typeof(KING)?): Keys
	local p = by or KING
	local off, down = a.crouch, a.crouch + a.time
	return {
		{ 0 }, { a.crouch * 0.6, p.crouch, sine }, { off - DRIVE, p.crouch }, { off, p.push, sine },
		{ off + SNAP, p.rise, sine }, { off + SNAP + TUCK, p.air, sine }, { down, p.air },
		{ down + KNEEL, p.land, cosine }, { down + a.land, p.land }, { down + a.land + 0.35, nil, sine },
	}
end

local function mix(a: any, b: any, k: number): any
	if typeof(a) ~= "table" then
		return a + (b - a) * k
	end
	local out = {}
	for name, x in a do
		out[name] = mix(x, b[name], k)
	end
	return out
end

-- The pose t seconds into a move, and how far he's in it (0..1); nil once it's over.
function Moves.at(keys: Keys, t: number): (Pose?, number)
	for i = 2, #keys do
		local from, to = keys[i - 1], keys[i]
		if t < to[1] then
			local k = (to[3] or smooth)((t - from[1]) / (to[1] - from[1]))
			local p, q = from[2], to[2]
			if p and q then
				return if p == q then p else mix(p, q, k), 1
			elseif q then
				return q, k
			end
			return p, 1 - k
		end
	end
	return nil, 0
end

do -- self-check: crouched, legs straight at takeoff, hanging until he lands, kneeling at once, then over
	local keys = Moves.leap({ crouch = 0.5, time = 2.5, land = 0.5 })
	for t, want in { [0.39] = CROUCH, [0.5] = PUSH, [0.88] = AIR, [2.99] = AIR, [3.07] = LAND } do
		local p, k = Moves.at(keys, t)
		assert(p and k == 1 and (p.staff.at - want.staff.at).Magnitude < 1e-3, "Moves.leap poses")
	end
	assert(Moves.at(Moves.leap({ crouch = 0.5, time = 1.2, land = 0.5 }, Moves.lord :: any), 0.6), "the Spider Lord's poses blend")
	assert(Moves.at(keys, 4) == nil and select(2, Moves.at(keys, 0)) == 0, "a move starts and ends at rest")
end

return Moves
