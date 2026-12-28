-- Keyed moves of the whole body (Mereum's): his leap (crouch, legs straight as he takes off, arms up, down on one knee and his left fist),
-- the staff raised for Comrades, and tapped twice for Ant Hole. An ability names its move in Heroes.luau (`move`), the
-- server starts it (HeroBody.move) and BugAnim plays it over whatever the limbs were doing.
local smooth = require(script.Parent.PoseSwing).smooth

local Moves = {}

-- Where a limb's end goes from its hip or shoulder, and which way its knee or elbow points. In studs, upright, facing
-- -Z; +X is outward, on either side (for the staff arm, his right).
export type Reach = { at: Vector3, bend: Vector3 }
export type Leg = { at: Vector3, bend: Vector3, toes: number, point: number } -- radians: the foot turned out, and tipped (- toes down)
-- A limb a pose leaves out carries on as it was. lean (+ back), roll (+ to his left) and wings (+ raised behind):
-- radians. fist: 1 closes his left hand. down: 1 cocks his head at the ground, eyes on it (BugAnim). ground: 1 sets his lower foot on the ground, 0 leaves his hips at standing height.
export type Pose = {
	lean: number, roll: number, wings: number, fist: number, down: number,
	legs: { left: Leg, right: Leg, ground: number }?,
	hand: Reach?, -- his upper left arm
	low: { left: Reach, right: Reach }?, -- his lower arms
	staff: { at: Vector3, bend: Vector3, dir: Vector3, slide: number }, -- dir: which way it points; slide: how far down it he grips it
}
export type Keys = { { any } } -- rows of { seconds, pose, curve in from the row before (or smooth) }; no pose is what he'd be doing anyway

local v = Vector3.new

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
local function sine(k: number): number -- how a leap goes from pose to pose: quick off the mark
	return math.sin(k * math.pi / 2)
end
local function cosine(k: number): number -- and into the landing: slow off it, then a dead stop
	return 1 - math.cos(k * math.pi / 2)
end

-- A leap's, timed as the server moves him: `crouch` seconds down, `time` in the air, `land` held where he lands.
function Moves.leap(a: { crouch: number, time: number, land: number }): Keys
	local off, down = a.crouch, a.crouch + a.time
	return {
		{ 0 }, { a.crouch * 0.6, CROUCH, sine }, { off - DRIVE, CROUCH }, { off, PUSH, sine },
		{ off + SNAP, RISE, sine }, { off + SNAP + TUCK, AIR, sine }, { down, AIR },
		{ down + KNEEL, LAND, cosine }, { down + a.land, LAND }, { down + a.land + 0.35, nil, sine },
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
	assert(Moves.at(keys, 4) == nil and select(2, Moves.at(keys, 0)) == 0, "a move starts and ends at rest")
end

return Moves
