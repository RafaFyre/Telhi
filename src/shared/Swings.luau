-- How each weapon moves, in a hero's hands or a creep's, and what it hits in a hero's. One row does both: BugAnim plays the move and draws its trail,
-- Main.server hits what's in its reach at the moment it connects, so what you see is what you hit.
--
-- To fit a new weapon: a row in Swings.list, by its name in Gear.stats.
--   hit      seconds into the swing it connects
--   reach    studs it hits past the hero's own body (AI heroes close to within it too)
--   arc      degrees it sweeps in front of the hero; or
--   lane     studs it hits to the sides of the hero's body, straight ahead (a punch, a thrust)
--   moves    the arm's moves (below), taken by turns. Without: it has keyframes (hero.poses), the mace (hero.mace), or a
--            bug's own punch (BugAnim's PUNCH, which lands at Config.AttackWindup)
--   arms     "turn": right and left strike by turns; "both": together. Without: the hand that holds it
--   pad      a keyframed weapon hits where it is (arc and lane don't count): studs around it that still count as a hit
local Config = require(script.Parent.Config)
local Gear = require(script.Parent.Gear)
local Mace = require(script.Parent.Mace)
require(script.Parent.SpiderLord) -- (adds his weapons to Gear)

local Swings = {}

export type Move = { time: number, cock: number, back: number, side: number, rows: { { number } }, down: boolean? }
export type Swing = { hit: number, reach: number, arc: number?, lane: number?, moves: { Move }?, arms: string?, pad: number? }

-- A move, for a right hand (a left one mirrors it). Rows, as Mace's: { seconds, torso's turn (+ to his left), torso's lean
-- (+ back), hand from shoulder: turn (+ left), rise (+ up), distance (1: the arm's full length), weapon from hand: turn, rise
-- (past 90 it tips back over his head), and, if he lunges into it, how far his front thigh goes (+ the left leg in front) }.
-- side: which way it sweeps, 1 to his left, -1 to his right. down: it comes straight down, and its streak spreads both ways.
--
-- Several moves are a combo: swinging again before `time` is up plays the next one, out of wherever this one had got to;
-- after a rest it starts over. So a move holds its end pose until `back`, about when the next swing can come, and outlasts
-- the cooldown. The timing is the user's references' (2026-12-27): a held windup, the whole arc in two or three frames of
-- film (0.09 s), then a long hold; the body coils, then drops into it. Heavy ones wind up deeper and longer.
local function move(time: number, cock: number, back: number, side: number, rows: { { number } }): Move
	for _, r in rows do
		r[1] /= time
		r[9], r[10] = 0, r[9] or 0 -- (Mace's ninth is how far the grip slides: not at all)
	end
	return { time = time, cock = cock, back = back, side = side, rows = rows }
end
Swings.move = move -- (Executions.luau's too)

-- Light weapons' quick cuts.
local slash = move(0.55, 0.07, 0.32, 1, {
	{ 0, 0, 0, -30, -50, 0.85, 0, 60 },
	{ 0.08, -35, 3, -95, 10, 0.9, -125, 25 },
	{ 0.15, 5, -6, 0, -15, 1, 0, -8 },
	{ 0.21, 35, -4, 45, -15, 0.95, 70, -5 },
	{ 0.3, 38, 0, 55, -5, 0.9, 105, 10 },
})
local backslash = move(0.55, 0.07, 0.32, -1, {
	{ 0, 0, 0, -30, -50, 0.85, 0, 60 },
	{ 0.08, 35, 2, 55, 10, 0.85, 110, 25 },
	{ 0.15, -5, -6, 0, -15, 1, 0, -8 },
	{ 0.21, -32, -4, -55, -10, 1, -70, 0 },
	{ 0.3, -38, 0, -85, 5, 0.95, -110, 15 },
})
-- Medium: down across from over his right shoulder; back up across from his left hip; then overhead.
local cut = move(0.9, 0.08, 0.56, 1, {
	{ 0, 0, 0, -30, -50, 0.85, 0, 60, 0 },
	{ 0.08, -42, 7, -85, 48, 0.85, -150, 50, -11 },
	{ 0.13, -46, 8, -92, 52, 0.85, -160, 40, -13 },
	{ 0.18, 4, -10, 0, -6, 1, 0, -5, 24 },
	{ 0.22, 44, -16, 52, -38, 0.97, 80, -30, 35 },
	{ 0.28, 50, -17, 60, -42, 0.92, 112, -28, 38 },
	{ 0.56, 47, -14, 58, -40, 0.9, 116, -24, 35 },
})
local recut = move(0.9, 0.08, 0.56, -1, {
	{ 0, 0, 0, -30, -50, 0.85, 0, 60, 0 },
	{ 0.08, 46, -4, 62, -20, 0.85, 118, -5, 14 },
	{ 0.13, 50, -4, 66, -16, 0.85, 125, 0, 11 },
	{ 0.18, -4, -9, 0, -4, 1, 0, -2, -24 },
	{ 0.22, -42, -3, -66, 12, 1, -82, 14, -35 },
	{ 0.28, -48, 1, -84, 20, 0.97, -112, 24, -36 },
	{ 0.56, -45, 1, -82, 18, 0.95, -116, 26, -34 },
})
local chop = move(0.9, 0.08, 0.56, 1, {
	{ 0, 0, 0, -30, -50, 0.85, 0, 60, 0 },
	{ 0.08, -22, 12, -35, 72, 0.9, 0, 145, -16 },
	{ 0.13, -25, 15, -32, 80, 0.92, 0, 160, -19 },
	{ 0.18, 4, -14, -2, 0, 1, 0, 4, 32 },
	{ 0.22, 12, -26, 6, -34, 1, 4, 2, 46 },
	{ 0.28, 13, -28, 8, -38, 0.97, 6, 6, 49 },
	{ 0.56, 12, -25, 8, -36, 0.95, 6, 8, 46 },
})
chop.down = true
-- Heavy: hauled round from far behind him; swung back up from the ground; then overhead into the ground, where it sticks.
local heave = move(1.1, 0.12, 0.58, 1, {
	{ 0, 0, 0, -30, -50, 0.85, 0, 60, 0 },
	{ 0.14, -48, 8, -100, 8, 0.9, -140, 5, -13 },
	{ 0.27, -58, 12, -118, 26, 0.92, -165, 28, -22 },
	{ 0.34, 2, -12, 0, -16, 1, 0, -10, 27 },
	{ 0.39, 46, -20, 50, -34, 0.97, 74, -28, 43 },
	{ 0.45, 54, -21, 62, -36, 0.92, 108, -28, 47 },
	{ 0.58, 55, -20, 64, -36, 0.9, 114, -26, 47 },
})
local upheave = move(1.1, 0.12, 0.58, -1, {
	{ 0, 0, 0, -30, -50, 0.85, 0, 60, 0 },
	{ 0.14, 54, -16, 62, -36, 0.88, 118, -30, 35 },
	{ 0.27, 62, -20, 70, -42, 0.88, 135, -34, 41 },
	{ 0.34, 0, -4, 0, -6, 1, 0, 0, -19 },
	{ 0.39, -44, 8, -62, 34, 1, -70, 42, -30 },
	{ 0.45, -52, 12, -82, 50, 0.97, -95, 66, -30 },
	{ 0.58, -50, 12, -84, 52, 0.92, -100, 80, -27 },
})
local slam = move(1.1, 0.12, 0.58, 1, {
	{ 0, 0, 0, -30, -50, 0.85, 0, 60, 0 },
	{ 0.14, -24, 14, -55, 66, 0.9, 0, 130, -13 },
	{ 0.27, -28, 20, -34, 84, 0.95, 0, 190, -24 },
	{ 0.34, 2, -20, -2, -2, 1, 0, 0, 38 },
	{ 0.37, 8, -34, 2, -26, 1, 0, 14, 57 },
	{ 0.4, 8, -35, 2, -27, 1, 0, 14, 58 }, -- (as good as the row before: it stops dead on the ground)
	{ 0.58, 8, -33, 2, -28, 0.98, 0, 16, 57 },
})
slam.down = true
local rake = move(0.45, 0.05, 0.2, 1, { -- down across the front from over the shoulder
	{ 0, 0, 0, -30, -50, 0.85, 0, 0 },
	{ 0.06, -20, 5, -45, 55, 0.85, 0, 0 },
	{ 0.12, 10, -8, 0, 0, 1, 0, 0 },
	{ 0.17, 22, -8, 30, -40, 0.95, 0, 0 },
	{ 0.24, 18, -4, 28, -50, 0.9, 0, 0 },
})
local scissor = move(0.9, 0.08, 0.56, 1, { -- in from the side, past the middle, timed as the medium cuts
	{ 0, 0, 0, -30, -50, 0.85, 0, 0, 0 },
	{ 0.08, 0, 8, -95, 28, 0.95, 0, 0, -11 },
	{ 0.13, 0, 10, -108, 32, 0.95, 0, 0, -13 },
	{ 0.18, 0, -10, 0, -8, 1, 0, 0, 24 },
	{ 0.22, 0, -17, 42, -20, 0.95, 0, 0, 38 },
	{ 0.28, 0, -18, 50, -24, 0.9, 0, 0, 41 },
	{ 0.56, 0, -15, 48, -22, 0.9, 0, 0, 38 },
})
local punch = move(0.5, 0.08, 0.27, 1, {
	{ 0, 0, 0, -30, -50, 0.85, 0, 0 },
	{ 0.11, -25, 3, -60, -45, 0.45, 0, 0 },
	{ 0.2, 28, -8, 8, 0, 1, 0, 0 },
	{ 0.25, 28, -8, 8, 0, 1, 0, 0 },
})
local cast = move(0.42, 0.04, 0.16, 1, { -- the palm out at once: the shot leaves as you click
	{ 0, 0, 0, -30, -50, 0.85, 0, 0 },
	{ 0.05, 14, -4, 5, 8, 1, 0, 0 },
	{ 0.15, 14, -4, 5, 10, 0.97, 0, 0 },
})

-- A parry, out of the guard (Swings.guards): the weapon, or a bare forearm, beats the blow aside, from across him out past his own side.
Swings.parry = move(0.6, 0.05, 0.34, -1, {
	{ 0, 0, 0, 15, -20, 0.7, 60, 45, 0 },
	{ 0.05, 18, 2, 24, -14, 0.9, 80, 30, 6 },
	{ 0.11, -6, -7, 4, 6, 1, 12, 28, 20 },
	{ 0.16, -36, -2, -48, 24, 1, -62, 38, 25 },
	{ 0.22, -44, 2, -62, 30, 0.95, -92, 40, 25 },
	{ 0.34, -42, 2, -60, 28, 0.93, -95, 42, 23 },
})
-- And a shield's: punched out into it and swept aside. Its "weapon" is the way the shield faces.
Swings.bash = move(0.6, 0.05, 0.34, -1, {
	{ 0, 0, 0, 45, -5, 0.75, 0, 0, 0 },
	{ 0.05, 26, 3, 62, -8, 0.7, 10, 0, 5 },
	{ 0.11, 0, -10, 40, 4, 0.88, 0, 4, 22 },
	{ 0.16, -36, -6, 26, 8, 0.86, -15, 6, 27 },
	{ 0.22, -44, -4, 20, 8, 0.84, -22, 6, 27 },
	{ 0.34, -42, -4, 22, 6, 0.83, -20, 5, 25 },
})

-- Blocking (Humanoid's Guarding attribute, server/Defense.luau), as BugAnim's guardOf picks it. at: where the hand goes, in arm's
-- lengths from between his shoulders; dir: which way the weapon points, or the shield faces; bend: where the elbow does. +X is
-- out to the hand's own side. face: as high as his face, and in front of it, if he has a Head.
Swings.guards = {
	shield = { lead = { at = Vector3.new(-0.35, -0.05, -0.52), dir = Vector3.new(0, 0, -1), bend = Vector3.new(1, 0, -1) } }, -- held across in front of him
	raised = { lead = { at = Vector3.new(-0.3, 0.02, -0.95), dir = Vector3.new(0, 0, -1), bend = Vector3.new(1, -1, -0.2) } }, -- the same, gripped in a short arm that has to reach round a belly
	slant = { -- the other hand takes the weapon further up
		lead = { at = Vector3.new(0.3, -0.42, -0.68), dir = Vector3.new(-0.7, 0.68, -0.12), bend = Vector3.new(1, -0.8, 0.2) },
		off = { bend = Vector3.new(1, -0.6, 0.1) },
	},
	cross = { -- bare fists, or a blade in each: the forearms in an X before his face, one just behind the other
		lead = { at = Vector3.new(-0.24, 0.3, -0.72), face = true, dir = Vector3.new(-0.5, 0.85, -0.1), bend = Vector3.new(1, -1, -0.2) },
		off = { at = Vector3.new(-0.24, 0.3, -0.58), face = true, dir = Vector3.new(-0.5, 0.85, -0.1), bend = Vector3.new(1, -1, -0.2) },
	},
} :: { [string]: { [string]: { at: Vector3?, dir: Vector3?, bend: Vector3, face: boolean? } } }

local MEDIUM, HEAVY = { cut, recut, chop }, { heave, upheave, slam }

-- A long hammer in both hands (a hold with support): never so far out to the side that the other hand has to let go. Overhead, then across.
local smash = move(1.1, 0.12, 0.58, 1, {
	{ 0, 0, 0, -30, -50, 0.85, 0, 60, 0 },
	{ 0.14, -8, 10, 40, 24, 0.62, 10, 100, -13 },
	{ 0.27, -12, 15, 40, 36, 0.6, 18, 108, -20 },
	{ 0.34, 4, -14, 34, 0, 0.72, 5, 20, 30 },
	{ 0.38, 8, -26, 32, -26, 0.72, 5, -12, 46 },
	{ 0.58, 8, -25, 32, -25, 0.72, 5, -10, 45 },
})
smash.down = true
local haul = move(1.1, 0.12, 0.58, 1, {
	{ 0, 0, 0, -30, -50, 0.85, 0, 60, 0 },
	{ 0.14, -42, 6, 34, -4, 0.62, -20, 70, -13 },
	{ 0.27, -52, 9, 34, 4, 0.62, -30, 80, -20 },
	{ 0.34, 2, -10, 34, -10, 0.72, 5, 10, 26 },
	{ 0.4, 44, -16, 36, -24, 0.72, 25, -10, 40 },
	{ 0.58, 46, -16, 36, -24, 0.72, 28, -8, 40 },
})
Swings.twoHanded = { smash, haul }

Swings.list = {
	Claws = { hit = 0.12, reach = 4.5, arc = 110, moves = { rake }, arms = "turn" },
	Sword = { hit = 0.18, reach = 6, arc = 140, moves = MEDIUM },
	Blades = { hit = 0.18, reach = 6, arc = 180, moves = { scissor }, arms = "both" },
	Fists = { hit = Config.AttackWindup, reach = 4.5, lane = 1, moves = { punch }, arms = "turn" },
	Hammer = { hit = 0.34, reach = 4.5, arc = 140, moves = HEAVY },
	Masher = { hit = 0.34, reach = 4.5, arc = 140, moves = HEAVY }, -- as the Hammer
	Fork = { hit = 0.2, reach = 5.5, lane = 1, moves = { punch } }, -- a thrust
	Knife = { hit = 0.15, reach = 5, arc = 120, moves = { slash, backslash } },
	["Razor Dagger"] = { hit = 0.2, reach = 5, lane = 1, moves = { punch } }, -- a thrust
	Miter = { hit = 0.18, reach = 5, arc = 120, moves = MEDIUM },
	["Straight Hammer"] = { hit = 0.18, reach = 5.5, arc = 120, moves = MEDIUM },
	Razor = { hit = 0.18, reach = 6, arc = 140, moves = MEDIUM },
	["Razor Sword"] = { hit = 0.18, reach = 6.5, arc = 150, moves = MEDIUM },
	Kanabo = { hit = 0.34, reach = 6, arc = 140, moves = HEAVY },
	["Sledge Hammer"] = { hit = 0.34, reach = 5.5, arc = 140, moves = HEAVY },
	["Storm Axe"] = { hit = 0.34, reach = 5.5, arc = 140, moves = HEAVY },
	["Great Kanabo"] = { hit = 0.34, reach = 7, arc = 150, moves = HEAVY },
	["Jishin Kanabo"] = { hit = 0.34, reach = 7, arc = 150, moves = HEAVY },
	["Super Masher"] = { hit = 0.34, reach = 6, arc = 150, moves = HEAVY },
	Axe = { hit = 0.34, reach = 6, arc = 140, moves = HEAVY },
	["Rabbit Axe"] = { hit = 0.18, reach = 6, arc = 180, moves = { scissor }, arms = "both" }, -- one in each hand
	["Rabbit Sword"] = { hit = 0.18, reach = 6, arc = 140, moves = MEDIUM },
	["Rabbit Mace"] = { hit = 0.34, reach = 6, arc = 140, moves = HEAVY },
	Scythe = { hit = 0.18, reach = 7, arc = 160, moves = MEDIUM }, -- Zil's (SpiderLord.luau)
	["Butcher Knife"] = { hit = 0.34, reach = 8, arc = 150, moves = HEAVY },
	["Long Sword"] = { hit = 0.18, reach = 8, arc = 160, moves = MEDIUM },
	-- Only creeps carry these (their reach and damage are Units.luau's).
	Spear = { hit = 0.2, reach = 5.5, lane = 1, moves = { punch } }, -- a thrust
	Club = { hit = 0.18, reach = 5, arc = 120, moves = MEDIUM },
	["Great Axe"] = { hit = 0.34, reach = 6, arc = 140, moves = HEAVY },
	Branch = { hit = 0.32, reach = 9, arc = 90, pad = 0 }, -- the Beetle's
	Scepter = { hit = Mace.HIT, reach = 11, arc = 200 }, -- Mereum's sweeps (Mace.luau)
	Fireball = { hit = 0, reach = 0, arc = 0, moves = { cast } }, -- a shot: only how it's thrown
} :: { [string]: Swing }
Swings.list["Light Fists"] = Swings.list.Fists -- the same punch

-- How a gun jumps in the hand as it fires: back, as a fraction of the Body's height, and its muzzle up (radians).
Swings.kick = {
	Pistol = { back = 0.1, flip = 0.45 },
	["Rapid Gun"] = { back = 0.12, flip = 0.05 },
	Gun = { back = 0.2, flip = 0.1 },
	["Long Gun"] = { back = 0.3, flip = 0.12 },
	["Piercing Gun"] = { back = 0.35, flip = 0.05 },
	Mortar = { back = 0.5, flip = 0.25 },
	["Heavy MG"] = { back = 0.3, flip = 0 },
	["Elephant Gun"] = { back = 0.8, flip = 0.35 },
} :: { [string]: { back: number, flip: number } }

-- How far into `move` one is `t` seconds after starting it, if its hit lands at `lands` instead of `hit`, as a creep's does: the
-- windup takes all the extra time, and the blow comes as fast as ever.
function Swings.drawn(move: Move, hit: number, lands: number, t: number): number
	local wound = 0 -- when it's wound up: its last key before the hit
	for _, r in move.rows do
		local at = r[1] * move.time
		wound = if at < hit - 1e-6 then math.max(wound, at) else wound
	end
	local from = lands - (hit - wound)
	return if t < from then wound * t / from else t - lands + hit
end

-- Studs from the middle of a hero (Heroes.luau, with its upgrades) with this root box that its melee weapon out hits.
function Swings.reach(hero, root: BasePart): number
	return (Swings.list[hero.weapon].reach + root.Size.Z / 2) * (hero.reach or 1)
end

-- Whether the swing `s` hits a body of `radius` at `d` from the hero, in the hero's own space (it faces -Z). reach:
-- Swings.reach; width: across the hero's body.
function Swings.lands(s: Swing, reach: number, width: number, d: Vector3, radius: number): boolean
	local distance2 = d.X ^ 2 + d.Z ^ 2
	if distance2 < 4 then
		return true -- right on top of it
	elseif s.lane then
		return -d.Z > 0 and -d.Z <= reach + radius and math.abs(d.X) <= width / 2 + s.lane + radius
	end
	local away = math.sqrt(distance2)
	if away > reach + radius then return false end
	local off = math.abs(math.atan2(d.X, -d.Z)) - math.asin(math.min(1, radius / away)) -- to its near edge
	return off <= math.rad(s.arc :: number) / 2
end

for name, stats in Gear.stats :: { [string]: any } do
	if stats.gun and stats.gun.kick then -- a modelled gun's (Guns.luau)
		Swings.kick[name] = stats.gun.kick
	end
	assert(if stats.gun then Swings.kick[name] or Swings.list[name] else Swings.list[name], name .. " needs a row in Swings.list (or, a gun, in Swings.kick)")
end

do -- self-check
	for name, s in Swings.list do
		assert((s.arc == nil) ~= (s.lane == nil), name .. " needs an arc or a lane")
		for _, m in s.moves or {} do
			assert(s.hit < m.back and m.back < m.time and (m.time <= Config.Hero.cooldown or s.arms ~= "turn"), name .. " must connect, then settle; the other arm can't take over a swing that hasn't ended")
			if s.reach > 0 then
				local hand = Mace.at(m, s.hit).hand
				assert(-hand.Z > 0.95 * hand.Magnitude and hand.Magnitude > 0.95, name .. ": the arm is out straight ahead as it connects")
			end
			if s.arc and s.reach > 0 then
				local before, after = Mace.at(m, s.hit - 0.04).hand, Mace.at(m, s.hit + 0.04).hand
				assert((before.X - after.X) * m.side > 0, name .. ": the arm sweeps the way its trail does")
			end
		end
	end
	assert(math.abs(Swings.drawn(slam, 0.34, 1, 1) - 0.34) < 1e-9 and math.abs(Swings.drawn(slam, 0.34, 1, 0.93) - 0.27) < 1e-9 and Swings.drawn(slam, 0.34, 1, 0) == 0 and math.abs(Swings.drawn(slam, 0.34, 1, 1.2) - 0.54) < 1e-9, "a creep's blow is wound up slowly and lands on time")
	local sword, fists = Swings.list.Sword, Swings.list.Fists
	assert(Swings.lands(sword, 6, 1, Vector3.new(0, 0, -6.9), 1) and not Swings.lands(sword, 6, 1, Vector3.new(0, 0, -7.1), 1), "a body's near edge counts")
	assert(Swings.lands(sword, 6, 1, Vector3.new(4, 0, -2), 0) and not Swings.lands(sword, 6, 1, Vector3.new(4, 0, 3), 1), "a sword hits to the side, not behind")
	assert(not Swings.lands(fists, 6, 1, Vector3.new(4, 0, -2), 0) and Swings.lands(fists, 6, 1, Vector3.new(1, 0, -5), 0), "fists hit straight ahead")
end

return Swings
