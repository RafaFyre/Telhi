-- How each weapon moves and what it hits in a hero's hands. One row does both: BugAnim plays the move and draws its trail,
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

local Swings = {}

export type Move = { time: number, cock: number, back: number, side: number, rows: { { number } } }
export type Swing = { hit: number, reach: number, arc: number?, lane: number?, moves: { Move }?, arms: string?, pad: number? }

-- A move, for a right hand (a left one mirrors it). Rows, as Mace's: { seconds, torso's turn (+ to his left), torso's lean
-- (+ back), hand from shoulder: turn (+ left), rise (+ up), distance (1: the arm's full length), weapon from hand: turn, rise }.
-- side: which way it sweeps, 1 to his left, -1 to his right.
local function move(time: number, cock: number, back: number, side: number, rows: { { number } }): Move
	for _, r in rows do
		r[1] /= time
		r[9] = 0 -- its grip doesn't slide
	end
	return { time = time, cock = cock, back = back, side = side, rows = rows }
end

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
local heave = move(0.6, 0.12, 0.46, 1, { -- a heavy head, hauled round from far behind
	{ 0, 0, 0, -30, -50, 0.85, 0, 60 },
	{ 0.13, -45, 6, -105, 22, 0.9, -140, 35 },
	{ 0.25, 6, -9, 0, -18, 1, 0, -8 },
	{ 0.33, 42, -7, 48, -22, 0.95, 72, -8 },
	{ 0.44, 45, -2, 56, -14, 0.9, 105, 5 },
})
local rake = move(0.45, 0.05, 0.2, 1, { -- down across the front from over the shoulder
	{ 0, 0, 0, -30, -50, 0.85, 0, 0 },
	{ 0.06, -20, 5, -45, 55, 0.85, 0, 0 },
	{ 0.12, 10, -8, 0, 0, 1, 0, 0 },
	{ 0.17, 22, -8, 30, -40, 0.95, 0, 0 },
	{ 0.24, 18, -4, 28, -50, 0.9, 0, 0 },
})
local scissor = move(0.55, 0.07, 0.3, 1, { -- in from the side, past the middle
	{ 0, 0, 0, -30, -50, 0.85, 0, 0 },
	{ 0.08, 0, 6, -100, 20, 0.95, 0, 0 },
	{ 0.15, 0, -8, 0, -10, 1, 0, 0 },
	{ 0.2, 0, -8, 40, -18, 0.95, 0, 0 },
	{ 0.28, 0, -4, 48, -22, 0.9, 0, 0 },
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

Swings.list = {
	Claws = { hit = 0.12, reach = 4.5, arc = 110, moves = { rake }, arms = "turn" },
	Sword = { hit = 0.15, reach = 6, arc = 140, moves = { slash, backslash } },
	Blades = { hit = 0.15, reach = 6, arc = 180, moves = { scissor }, arms = "both" },
	Fists = { hit = Config.AttackWindup, reach = 4.5, lane = 1, moves = { punch }, arms = "turn" },
	Hammer = { hit = 0.25, reach = 4.5, arc = 140, moves = { heave }, pad = 3 }, -- (the Ant Captain swings it by his keyframes)
	Masher = { hit = 0.25, reach = 4.5, arc = 140, moves = { heave }, pad = 3 }, -- as the Hammer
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
} :: { [string]: { back: number, flip: number } }

-- Studs from the middle of a hero (Heroes.luau, with its upgrades) with this root box that its melee weapon out hits.
function Swings.reach(hero, root: BasePart): number
	return (Swings.list[hero.weapon].reach + root.Size.Z / 2) * (hero.reach or 1)
end

-- Whether the swing `s` hits a body of `radius` at `d` from the hero, in the hero's own space (it faces -Z). reach:
-- Swings.reach; width: across the hero's body.
function Swings.lands(s: Swing, reach: number, width: number, d: Vector3, radius: number): boolean
	local away = math.sqrt(d.X ^ 2 + d.Z ^ 2)
	if away < 2 then
		return true -- right on top of it
	elseif s.lane then
		return -d.Z > 0 and -d.Z <= reach + radius and math.abs(d.X) <= width / 2 + s.lane + radius
	end
	local off = math.abs(math.atan2(d.X, -d.Z)) - math.asin(math.min(1, radius / away)) -- to its near edge
	return away <= reach + radius and off <= math.rad(s.arc :: number) / 2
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
			assert(s.hit < m.back and m.back < m.time and m.time <= Config.Hero.cooldown, name .. " must connect, settle and end before the next swing")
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
	local sword, fists = Swings.list.Sword, Swings.list.Fists
	assert(Swings.lands(sword, 6, 1, Vector3.new(0, 0, -6.9), 1) and not Swings.lands(sword, 6, 1, Vector3.new(0, 0, -7.1), 1), "a body's near edge counts")
	assert(Swings.lands(sword, 6, 1, Vector3.new(4, 0, -2), 0) and not Swings.lands(sword, 6, 1, Vector3.new(4, 0, 3), 1), "a sword hits to the side, not behind")
	assert(not Swings.lands(fists, 6, 1, Vector3.new(4, 0, -2), 0) and Swings.lands(fists, 6, 1, Vector3.new(1, 0, -5), 0), "fists hit straight ahead")
end

return Swings
