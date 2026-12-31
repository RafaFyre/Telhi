-- Executions: a staggered enemy (server/Defense.luau) finished off by hand, for health. The server picks one that suits the
-- weapon and times its blows (server/Execute.luau); BugAnim plays the hero's part, client/Execution.luau the enemy's and the camera's.
--   move    the hero's, as Swings.luau's; he can act again at its `back`
--   beats   seconds into it a blow lands; the last kills
--   victim  the enemy's: rows of { seconds, studs further out and up (in hero's heights), tipped back (degrees), down on the ground (0 to 1) }
--   throw   studs the last blow throws the body
--   shots   the beats are shots, from the gun in his hands
--   gore    what the last blow leaves of it, if the weapon has none of its own (Gear.stats)
local Swings = require(script.Parent.Swings)
local Walk = require(script.Parent.Walk)
local move = Swings.move

local Executions = {}

Executions.REACH = 5 -- studs between the two bodies from which it can start
Executions.GAP = 0.2 -- and between them once it has

export type Execution = { move: Swings.Move, beats: { number }, gore: string, victim: { { number } }, throw: number?, shots: boolean?, both: boolean? }

local REST = { 0, 0, 0, -30, -50, 0.85, 0, 60, 0 }
Executions.list = {
	-- Run through, held up on the blade, thrown off it.
	impale = {
		beats = { 0.34, 1.42 }, throw = 16, gore = "cleave",
		move = move(2.2, 0.12, 1.8, 1, {
			REST,
			{ 0.16, -40, 4, -80, -20, 0.6, 0, 0, -10 },
			{ 0.27, -46, 6, -88, -18, 0.55, 0, 0, -14 },
			{ 0.34, 28, -14, 6, -4, 1, 0, 2, 38 },
			{ 0.55, 30, -15, 6, -6, 0.98, 0, 4, 40 },
			{ 0.85, 8, 6, 0, 24, 1, 0, 34, 14 },
			{ 1.0, 6, 8, 0, 28, 1, 0, 40, 12 },
			{ 1.3, 2, 11, -2, 32, 0.97, 0, 44, 10 },
			{ 1.42, 36, -18, 34, -6, 1, 40, -10, 38 },
			{ 1.5, 46, -20, 54, -26, 0.96, 80, -24, 42 },
			{ 1.8, 44, -17, 54, -28, 0.93, 86, -22, 38 },
		}),
		victim = { { 0, 0, 0, -12, 0 }, { 0.3, 0, 0, -8, 0 }, { 0.38, 0.05, 0.02, -28, 0 }, { 0.55, 0.05, 0.03, -24, 0 }, { 0.85, 0.05, 0.3, 14, 0 }, { 1.3, 0.05, 0.38, 24, 0 }, { 1.42, 0.1, 0.24, 50, 0 }, { 2.2, 0.1, 0.24, 50, 0 } },
	},
	-- Cut to its knees, then overhead.
	reap = {
		beats = { 0.28, 1.16 }, gore = "cleave",
		move = move(1.9, 0.1, 1.5, 1, {
			REST,
			{ 0.14, -44, 6, -92, 10, 0.85, -150, 0, -14 },
			{ 0.2, -48, 7, -98, 8, 0.85, -158, -4, -16 },
			{ 0.28, 6, -14, 0, -30, 1, 0, -16, 30 },
			{ 0.34, 48, -18, 56, -30, 0.95, 85, -14, 38 },
			{ 0.55, 50, -16, 60, -24, 0.9, 108, -6, 34 },
			{ 0.8, -14, 14, -25, 74, 0.92, 0, 140, -10 },
			{ 1.02, -20, 18, -28, 82, 0.95, 0, 170, -18 },
			{ 1.1, 4, -20, -2, -14, 1, 0, -8, 42 },
			{ 1.16, 10, -30, 4, -40, 0.98, 4, -24, 52 },
			{ 1.5, 9, -27, 4, -40, 0.96, 4, -22, 48 },
		}),
		victim = { { 0, 0, 0, -12, 0 }, { 0.24, 0, 0, 0, 0 }, { 0.36, 0.08, 0, -38, 0.1 }, { 0.6, 0.08, 0, -46, 0.15 }, { 1.12, 0.08, 0, -40, 0.15 }, { 1.24, 0.1, 0, 90, 1 }, { 1.9, 0.1, 0, 90, 1 } },
	},
	-- Swung up off its feet, and hammered into the ground where it falls.
	crush = {
		beats = { 0.4, 1.45 }, gore = "smash",
		move = move(2.3, 0.14, 1.85, 1, {
			REST,
			{ 0.18, 50, -18, 62, -40, 0.88, 120, -34, 34 },
			{ 0.32, 60, -22, 70, -46, 0.88, 138, -38, 42 },
			{ 0.4, 0, -10, 0, -30, 1, 0, -22, -22 },
			{ 0.47, -44, 10, -62, 40, 1, -66, 52, -30 },
			{ 0.7, -48, 14, -70, 58, 0.95, -70, 84, -26 },
			{ 1.0, -26, 18, -40, 80, 0.95, 0, 160, -20 },
			{ 1.3, -30, 22, -34, 86, 0.97, 0, 195, -26 },
			{ 1.4, 4, -24, 0, -14, 1, 0, -6, 44 },
			{ 1.45, 8, -35, 2, -34, 1, 0, -4, 58 },
			{ 1.85, 8, -32, 2, -34, 0.98, 0, -2, 56 },
		}),
		victim = { { 0, 0, 0, -12, 0 }, { 0.36, 0, 0, -8, 0 }, { 0.6, 0.16, 0.5, 60, 0 }, { 0.72, 0.2, 0.5, 76, 0 }, { 0.98, 0.24, 0, 90, 1 }, { 1.06, 0.24, 0.05, 86, 1 }, { 1.16, 0.24, 0, 90, 1 }, { 2.3, 0.24, 0, 90, 1 } },
	},
	-- Doubled over by a short one, then sent flying.
	batter = {
		beats = { 0.32, 1.2 }, throw = 30, gore = "smash",
		move = move(2.1, 0.12, 1.65, 1, {
			REST,
			{ 0.2, -26, 6, -60, -20, 0.5, 0, 10, -8 },
			{ 0.32, 24, -14, 4, -22, 1, 0, -10, 34 },
			{ 0.5, 26, -13, 6, -22, 0.96, 4, -8, 34 },
			{ 0.82, -48, 8, -104, 4, 0.92, -140, 0, -14 },
			{ 1.1, -60, 12, -120, 12, 0.92, -168, 10, -24 },
			{ 1.2, 2, -12, 0, -18, 1, 0, -10, 32 },
			{ 1.27, 50, -12, 58, 14, 0.98, 80, 20, 44 },
			{ 1.65, 58, -8, 72, 22, 0.92, 116, 30, 42 },
		}),
		victim = { { 0, 0, 0, -12, 0 }, { 0.3, 0, 0, -4, 0 }, { 0.38, 0.05, 0.03, -34, 0 }, { 1.12, 0.05, 0, -26, 0.15 }, { 1.22, 0.2, 0.15, 45, 0 }, { 2.1, 0.2, 0.15, 45, 0 } },
	},
	-- A blade in each hand: both in, up, and torn out to the sides.
	rip = {
		beats = { 0.32, 1.3 }, throw = 12, both = true, gore = "cleave",
		move = move(2, 0.12, 1.65, 1, {
			REST,
			{ 0.18, 0, 8, -70, -10, 0.55, 0, 0, -10 },
			{ 0.26, 0, 9, -74, -8, 0.5, 0, 0, -13 },
			{ 0.32, 0, -14, 2, -4, 1, 0, 2, 36 },
			{ 0.5, 0, -14, 2, -4, 0.98, 0, 4, 36 },
			{ 0.85, 0, 12, 2, 36, 1, 4, 40, 6 },
			{ 1.2, 0, 14, 4, 40, 0.92, 8, 46, 4 },
			{ 1.3, 0, -8, -40, 14, 1, -36, 20, 22 },
			{ 1.36, 0, -14, -84, 0, 1, -92, 6, 30 },
			{ 1.65, 0, -11, -88, -6, 0.97, -98, 2, 28 },
		}),
		victim = { { 0, 0, 0, -12, 0 }, { 0.28, 0, 0, -6, 0 }, { 0.36, 0.04, 0.02, -26, 0 }, { 0.5, 0.04, 0.02, -22, 0 }, { 0.85, 0, 0.36, 14, 0 }, { 1.2, -0.02, 0.42, 22, 0 }, { 1.32, 0.12, 0.3, 50, 0 }, { 2, 0.12, 0.3, 50, 0 } },
	},
	-- Bare hands: both fists to the belly, up under the chin, and down.
	pummel = {
		beats = { 0.26, 0.68, 1.36 }, both = true, gore = "smash",
		move = move(2.1, 0.1, 1.7, 1, {
			REST,
			{ 0.16, 0, 6, -60, -40, 0.5, -10, 0, -10 },
			{ 0.26, 0, -14, 6, -14, 1, 0, -10, 34 },
			{ 0.38, 0, -14, 6, -16, 0.95, 0, -10, 34 },
			{ 0.56, 0, -20, -10, -62, 0.8, 0, -20, 30 },
			{ 0.68, 0, 4, 6, 20, 0.98, 0, 40, 8 },
			{ 0.76, 0, 14, 6, 58, 1, 0, 70, -10 },
			{ 1.0, 0, 18, 6, 84, 1, 0, 110, -20 },
			{ 1.22, 0, 22, 6, 92, 1, 0, 120, -24 },
			{ 1.3, 0, -20, 8, -8, 1, 0, -20, 42 },
			{ 1.36, 0, -34, 8, -44, 1, 0, -50, 56 },
			{ 1.7, 0, -31, 8, -44, 0.98, 0, -50, 54 },
		}),
		victim = { { 0, 0, 0, -12, 0 }, { 0.24, 0, 0, -4, 0 }, { 0.32, 0.04, 0.02, -34, 0 }, { 0.62, 0.02, 0, -26, 0.1 }, { 0.8, 0.1, 0.4, 50, 0 }, { 0.9, 0.12, 0.42, 66, 0 }, { 1.12, 0.14, 0, 90, 1 }, { 1.28, 0.14, 0, 90, 1 }, { 2.1, 0.14, 0, 90, 1 } },
	},
	-- Clubbed down with the gun, then shot where it lies.
	pointblank = {
		beats = { 0.3, 1.1, 1.26, 1.42 }, shots = true, gore = "smash",
		move = move(2.1, 0.1, 1.7, 1, {
			REST,
			{ 0.15, -36, 6, -80, 18, 0.7, -60, 30, -10 },
			{ 0.22, -42, 7, -88, 20, 0.7, -70, 32, -13 },
			{ 0.3, 12, -12, 6, 4, 1, 10, 0, 32 },
			{ 0.38, 34, -14, 34, -6, 0.9, 50, -5, 36 },
			{ 0.6, 22, -6, 16, -8, 0.75, 20, -10, 22 },
			{ 0.9, 4, -14, 2, -20, 0.92, 0, -40, 24 },
			{ 1.08, 4, -14, 2, -20, 0.92, 0, -40, 24 },
			{ 1.13, 2, -10, 0, -14, 0.84, 0, -30, 23 },
			{ 1.24, 4, -14, 2, -20, 0.92, 0, -40, 24 },
			{ 1.29, 2, -10, 0, -14, 0.84, 0, -30, 23 },
			{ 1.4, 4, -14, 2, -20, 0.92, 0, -40, 24 },
			{ 1.45, 2, -8, 0, -10, 0.82, 0, -24, 23 },
			{ 1.7, 4, -12, 2, -20, 0.9, 0, -38, 23 },
		}),
		victim = { { 0, 0, 0, -12, 0 }, { 0.28, 0, 0, -6, 0 }, { 0.6, 0.24, 0.05, 80, 0.8 }, { 0.72, 0.26, 0, 90, 1 }, { 1.1, 0.26, 0, 90, 1 }, { 1.14, 0.26, 0.04, 84, 1 }, { 1.24, 0.26, 0, 90, 1 }, { 1.3, 0.26, 0.04, 84, 1 }, { 1.4, 0.26, 0, 90, 1 }, { 2.1, 0.26, 0, 90, 1 } },
	},
} :: { [string]: Execution }

-- The names of those that suit what `hero` has in its hands.
function Executions.of(hero): { string }
	local swing = Swings.list[hero.weapon]
	if hero.gun and hero.weapon ~= "Fireball" then
		return { "pointblank" }
	elseif hero.gun or not swing or swing.arms == "turn" then
		return { "pummel" }
	elseif swing.arms == "both" then
		return { "rip" }
	elseif swing.lane then -- made to thrust
		return { "impale" }
	end
	return if swing.hit >= 0.3 then { "crush", "batter" } else { "impale", "reap" }
end

-- The enemy `t` seconds into `ex`: how far out and up, its tilt (radians, + back) and how far down on the ground.
function Executions.victim(ex: Execution, t: number): (number, number, number, number)
	local rows = ex.victim
	for i = 2, #rows do
		local a, b = rows[i - 1], rows[i]
		if t < b[1] then
			local k = math.max(0, (t - a[1]) / (b[1] - a[1]))
			k = k * k * (3 - 2 * k)
			return a[2] + (b[2] - a[2]) * k, a[3] + (b[3] - a[3]) * k, math.rad(a[4] + (b[4] - a[4]) * k), a[5] + (b[5] - a[5]) * k
		end
	end
	local z = rows[#rows]
	return z[2], z[3], math.rad(z[4]), z[5]
end

-- A downed hero (HeroBody.hurt) `t` seconds into `state`, the same way: falling, bent over and swaying, in an execution, or toppling dead.
function Executions.fallen(state: string, t: number): (number, number, number, number)
	local ex = Executions.list[state]
	if ex then
		-- (a creep's corpse is thrown on from the last blow: he drops flat there)
		local k = math.clamp((t - ex.beats[#ex.beats] - 0.15) / 0.4, 0, 1) ^ 2
		local out, up, tip, low = Executions.victim(ex, t)
		return out, up * (1 - k), tip + (math.pi / 2 - tip) * k, low + (1 - low) * k
	elseif state == "Dead" then
		local k = math.min(1, t / 0.5) ^ 2
		return 0, 0, -0.3 + (math.pi / 2 + 0.3) * k, k
	end
	return 0, 0, if state == "Falling" then 0.4 else -0.3 + 0.08 * math.sin(t * 5), 0
end

do -- self-check: its last blow lands before he's free, and the arm is out as each one does
	for name, ex in Executions.list do
		assert(ex.beats[#ex.beats] < ex.move.back and ex.move.back < ex.move.time and ex.victim[#ex.victim][1] == ex.move.time, name .. " must kill, then settle")
		for _, at in ex.beats do
			assert(math.deg(Walk.at(ex.move.rows, 6, at / ex.move.time)) > 0.8, name .. ": the arm is out as it lands")
		end
	end
	for _, name in { "Sword", "Hammer", "Blades", "Fists", "Branch", "Spear", "Claws" } do
		for _, n in Executions.of({ weapon = name }) do
			assert(Executions.list[n], "no such execution: " .. n)
		end
	end
end

return Executions
