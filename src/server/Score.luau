-- The match's score: every player's creep kills, hero kills, deaths, objectives and pay since the match began, and the end screen
-- (client/MatchEnd.client.luau) once it's over. Creep kills are enemy creeps, hero kills enemy heroes and minibosses:
-- both what your hero killed and what your creeps did (Bugs.credit).
-- shortcut: players only. AI heroes aren't on the board; give them records too if it looks empty.
local Players = game:GetService("Players")

local remote = require(script.Parent.Remote)("MatchEnd")

local Score = {}

local MODES = { Onslaught = true, QuickMatch = true, Campaign = true, Incursion = true, Revelation = true }
local POINTS = { creeps = 10, heroes = 250, objectives = 100 } -- first guesses
Score.TIMES = { 5, 6, 9 } -- seconds the end screen gives VICTORY or DEFEAT, the score and rewards, and the leaderboard
Score.SHOW = 21 -- how long a finished match waits before the next: all of them and one more

local records: { [Player]: any } = {}

-- plr's record, or nil outside a match.
local function of(plr: Player)
	if not plr.Parent or not MODES[plr:GetAttribute("Mode")] then
		return nil
	end
	local r = records[plr]
	if not r then
		r = { creeps = 0, heroes = 0, objectives = 0, deaths = 0, coin = 0, prestige = 0 }
		records[plr] = r
	end
	return r
end

local function count(plr: Player, what: string, n: number)
	local r = of(plr)
	if r then
		r[what] += n
	end
end

-- plr's hero (Defense.mark) or one of his creeps (Bugs.credit) killed `bug`.
function Score.kill(plr: Player, bug)
	count(plr, if bug.stats.hero or table.find(bug.stats.keywords or {}, "Miniboss") then "heroes" else "creeps", 1)
end

function Score.death(plr: Player)
	count(plr, "deaths", 1)
end

-- A mission done, an order followed or a point taken.
function Score.objective(plr: Player)
	count(plr, "objectives", 1)
end

-- What the match pays (Progress.earn).
function Score.earn(plr: Player, coin: number, prestige: number)
	count(plr, "coin", math.max(0, coin))
	count(plr, "prestige", math.max(0, prestige))
end

function Score.forget(plr: Player)
	records[plr] = nil
end
Players.PlayerRemoving:Connect(Score.forget)

-- A new match for the Director's modes. (Revelation runs beside them and forgets each player who joins it.)
function Score.reset()
	for plr in table.clone(records) do
		if plr:GetAttribute("Mode") ~= "Revelation" then
			records[plr] = nil
		end
	end
end

-- The match is over, and paid. wonBy(plr): whether they won it, or nil if they weren't in it.
function Score.finish(wonBy: (Player) -> boolean?)
	local rows, mine = {}, {}
	for _, plr in Players:GetPlayers() do
		local won, r = wonBy(plr), of(plr)
		if won ~= nil and r then
			local score = r.creeps * POINTS.creeps + r.heroes * POINTS.heroes + r.objectives * POINTS.objectives
			table.insert(rows, { id = plr.UserId, name = plr.DisplayName, won = won, ck = r.creeps, hk = r.heroes, d = r.deaths, score = score })
			mine[plr] = {
				won = won, score = score, coin = r.coin, prestige = r.prestige,
				lines = {
					{ "Creep kills", r.creeps, r.creeps * POINTS.creeps },
					{ "Hero kills", r.heroes, r.heroes * POINTS.heroes },
					{ "Objectives", r.objectives, r.objectives * POINTS.objectives },
				},
			}
		end
	end
	table.sort(rows, function(a, b)
		if a.won ~= b.won then
			return a.won
		elseif a.score ~= b.score then
			return a.score > b.score
		end
		return a.d < b.d
	end)
	for plr, result in mine do
		result.rows, result.times = rows, Score.TIMES
		remote:FireClient(plr, result)
	end
end

-- finish, for the Director's modes: everyone in them is on one side.
function Score.battle(won: boolean)
	Score.finish(function(plr)
		return if plr:GetAttribute("Mode") ~= "Revelation" then won else nil -- (of leaves out those in no match)
	end)
end

return Score
