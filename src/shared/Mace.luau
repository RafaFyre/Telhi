-- Keyed mace swings (Mereum's, hero.mace), in place of BugAnim's chop: read off Sauron's in Sounds/LOTR The Fellowship
-- of the Ring - Opening Scene (2:56 the overhead blow, 3:02 the forehand, 3:04 the backhand). His whole torso winds up
-- and unwinds, the arm straight and low as the mace passes in front of him, then rising past the far shoulder, where the
-- next swing starts from. BugAnim plays them; Main.server lands a sweep's hits at Mace.HIT.
local Walk = require(script.Parent.Walk)

local Mace = {}

Mace.HIT = 0.3 -- seconds into a sweep at which the mace passes straight in front (the overhead's: Config.OverheadWindup)
Mace.AIR = 1.1 -- seconds what he strikes stays in the air: the same distance as any knockback, but high

-- Each row: { phase (of `time` seconds),
--   torso's turn (+ to his left), torso's lean (+ back),
--   hand from shoulder: turn (+ left), rise (+ up), distance (studs),
--   mace from hand: turn (+ left), rise (+ up; past 90 it tips back over his head), how far down its shaft he grips it (studs) }
-- Angles are degrees, in his torso's own space. Every swing starts and ends at rest, so it cycles as a walk does (Walk.at).
-- cock: by when he has left whatever pose he was in; back: when he starts to settle back into his walk.
Mace.forehand = {
	time = 1.15, cock = 0.17, back = 0.7,
	rows = {
		{ 0.000, 0, 0, -32, -57, 4.04, -60, 90, 0 },
		{ 0.148, -50, 4, -115, 5, 4.0, -150, 25, 4 },
		{ 0.261, 5, -8, -20, -38, 4.5, 0, -24, 4 },
		{ 0.348, 45, -4, 35, -12, 4.2, 60, 5, 4 },
		{ 0.487, 55, 3, 60, 12, 3.5, 115, 45, 4 },
		{ 0.626, 45, 3, 52, 8, 3.4, 120, 58, 4 },
	},
}
Mace.backhand = {
	time = 1.15, cock = 0.17, back = 0.7,
	rows = {
		{ 0.000, 0, 0, -32, -57, 4.04, -60, 90, 0 },
		{ 0.148, 55, 3, 62, 2, 3.5, 115, 30, 4 },
		{ 0.261, -5, -8, 0, -38, 4.5, 5, -24, 4 },
		{ 0.348, -40, -4, -70, -8, 4.5, -55, 8, 4 },
		{ 0.487, -52, 4, -105, 22, 4.0, -120, 55, 4 },
		{ 0.626, -42, 3, -98, 20, 3.8, -140, 62, 4 },
	},
}
Mace.overhead = {
	time = 1.7, cock = 0.25, back = 1.15,
	rows = {
		{ 0.000, 0, 0, -32, -57, 4.04, 0, 90, 0 },
		{ 0.160, -15, 4, -50, 20, 4.0, 0, 80, 3 },
		{ 0.300, -28, 9, -70, 62, 4.3, 0, 150, 4 },
		{ 0.390, -25, 12, -45, 74, 4.4, 0, 200, 4 },
		{ 0.471, 8, -26, -8, -20, 4.6, 0, -11, 4 }, -- two rows the same: it stops dead on the ground
		{ 0.490, 8, -26, -8, -20, 4.6, 0, -11, 4 },
		{ 0.660, 8, -23, -8, -22, 4.5, 0, -10, 4 },
	},
}

-- The sweep an Attack count plays: forehand and backhand by turns. The server and every client agree on it.
function Mace.sweep(count: number): (typeof(Mace.forehand), number)
	if count % 2 == 1 then
		return Mace.forehand, 1 -- what it hits flies off to his left
	end
	return Mace.backhand, -1
end

-- step: how far his front thigh goes forward in a lunge (radians; + the left one). pole: where the elbow pointed, once posed (BugAnim).
export type Pose = { yaw: number, lean: number, hand: Vector3, dir: Vector3, slide: number, step: number, pole: Vector3? }

local function toward(yaw: number, rise: number): Vector3 -- + yaw is his left; he faces -Z
	return Vector3.new(-math.sin(yaw) * math.cos(rise), math.sin(rise), -math.cos(yaw) * math.cos(rise))
end

-- The pose t seconds into `move`. hand: from the shoulder; dir: which way the mace points.
function Mace.at(move: typeof(Mace.forehand), t: number): Pose
	local p = math.clamp(t / move.time, 0, 0.9999)
	local function k(i: number): number
		return Walk.at(move.rows, i, p)
	end
	return {
		yaw = k(2), lean = k(3), hand = toward(k(4), k(5)) * math.deg(k(6)),
		dir = toward(k(7), k(8)), slide = math.max(0, math.deg(k(9))),
		step = if move.rows[1][10] then k(10) else 0, -- (only Swings.luau's moves lunge)
	}
end

function Mace.mix(a: Pose, b: Pose, k: number): Pose
	local dir = a.dir:Lerp(b.dir, k)
	return {
		yaw = a.yaw + (b.yaw - a.yaw) * k, lean = a.lean + (b.lean - a.lean) * k, hand = a.hand:Lerp(b.hand, k),
		dir = if dir.Magnitude > 0.05 then dir.Unit else b.dir, slide = a.slide + (b.slide - a.slide) * k,
		step = a.step + (b.step - a.step) * k,
	}
end

-- Where the elbow goes for a hand at `hand` from the shoulder: upper arm `l1`, forearm `l2`, bent toward `pole`. Also
-- returns the hand, brought within the arm's reach.
function Mace.elbow(hand: Vector3, l1: number, l2: number, pole: Vector3): (Vector3, Vector3)
	local d = math.clamp(hand.Magnitude, math.abs(l1 - l2) + 0.01, l1 + l2 - 0.01)
	local u = hand.Unit
	local side = pole - u * pole:Dot(u)
	side = if side.Magnitude > 1e-3 then side.Unit else u:Cross(Vector3.zAxis).Unit
	local along = (l1 * l1 - l2 * l2 + d * d) / (2 * d)
	return u * along + side * math.sqrt(math.max(0, l1 * l1 - along * along)), u * d
end

-- A lunge with the front thigh `a` forward over an upright shin (thigh `l1`, shin `l2`): how far the straight back leg goes
-- behind for both feet to stay on the ground, and how far the hips drop.
function Mace.lunge(a: number, l1: number, l2: number): (number, number)
	local drop = l1 * (1 - math.cos(a))
	return math.acos(1 - drop / (l1 + l2)), drop
end

do -- self-check: the sweeps pass dead ahead at HIT, low, going opposite ways; the elbow keeps the arm's lengths
	for count = 1, 2 do
		local move, side = Mace.sweep(count)
		local p = Mace.at(move, Mace.HIT)
		assert(math.abs(math.atan2(-p.dir.X, -p.dir.Z) + p.yaw) < 0.15 and p.dir.Y < 0, "a sweep must point ahead at HIT")
		assert((Mace.at(move, Mace.HIT + 0.05).yaw - Mace.at(move, Mace.HIT - 0.05).yaw) * side > 0, "a sweep's side")
	end
	local e, h = Mace.elbow(Vector3.new(1, -2, -3), 2.5, 2.3, Vector3.new(1, -1, 1))
	assert(math.abs(e.Magnitude - 2.5) < 1e-3 and math.abs((h - e).Magnitude - 2.3) < 1e-3, "Mace.elbow")
	local back, drop = Mace.lunge(0.6, 1, 1.2)
	assert(math.abs(2.2 * math.cos(back) - (2.2 - drop)) < 1e-9 and math.abs(math.cos(0.6) + 1.2 - (2.2 - drop)) < 1e-9, "both feet of a lunge are on the ground")
end

return Mace
