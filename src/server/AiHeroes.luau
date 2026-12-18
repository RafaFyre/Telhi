-- AI heroes: in Onslaught (city servers) they fill every hero seat players don't, so a match always fields
-- Config.Onslaught.heroes. Each picks a random hero, gets creeps like a player (Bugs.aiHeroes), and fights: guard a post
-- near the stash, go for the nearest enemy close to it or to the stash, strike in range, fall back to the stash when
-- hurt, and use its ability when it would pay off (Abilities.luau, same rules and cooldowns as players).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local Heroes = require(ReplicatedStorage.Shared.Heroes)
local Bugs = require(script.Parent.Bugs)
local HeroBody = require(script.Parent.HeroBody)
local Session = require(script.Parent.Session)
local Abilities = require(script.Parent.Abilities)
local Nav = require(script.Parent.Nav)

local ALLY = Config.AllyFaction
local list = Bugs.aiHeroes

local AiHeroes = {}

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function spawnBody(ai)
	local char, hum = HeroBody.build("AI " .. ai.hero.name, ai.hero, Session.padCFrame())
	char:SetAttribute("AiHero", true) -- BugAnim animates it
	char.HumanoidRootPart:SetNetworkOwner(nil) -- the server walks it
	ai.Character = char
	hum.Died:Connect(function()
		task.delay(Session.RESPAWN_DELAY, function()
			if ai.Character == char and table.find(list, ai) then
				char:Destroy()
				spawnBody(ai)
			end
		end)
	end)
end

local function add()
	local a = math.random() * 2 * math.pi
	local ai = {
		hero = Heroes.list[math.random(#Heroes.list)],
		post = Vector3.new(math.cos(a), 0, math.sin(a)) * 22, -- its guard spot, relative to the stash
		lastStrike = 0,
		goal = nil :: Vector3?, -- last MoveTo sent, and when
		goalAt = 0,
		Character = nil :: Model?,
	}
	ai.Name = "AI " .. ai.hero.name
	table.insert(list, ai)
	spawnBody(ai)
end

local function remove(ai)
	table.remove(list, table.find(list, ai))
	Bugs.removeOwner(ai)
	Abilities.forget(ai)
	if ai.Character then
		ai.Character:Destroy()
		ai.Character = nil
	end
end

-- Cheap for big matches: each tick, one pass over the bugs builds a grid of enemies and finds the one nearest the
-- stash; every AI hero then reads only the grid cells around itself. MoveTo is re-sent only when the goal moves.
local CELL = 30 -- grid cell size; a hero reads the 5x5 cells around it, which covers SIGHT
local SIGHT = 60 -- an AI hero goes for enemies this close to it...
local GUARD = 160 -- ...else for the enemy nearest the stash, if this close to it
local DISTS = {} -- think's scratch list, reused: heroes think one at a time

local function key(cx: number, cz: number): number
	return cx * 100003 + cz
end

-- Each cell is flat triples { b, x, z, b, x, z, ... }: posOf (a Surfaces frame for a bug on a wall) runs once per bug
-- per tick here, not once per bug per AI hero.
local function scanEnemies(stash: Vector3)
	local grid = {}
	local threat, threatD2 = nil, GUARD * GUARD
	for _, b in Bugs.list do
		if b.hp > 0 and b.faction ~= ALLY and not b.stats.static then
			local x, z = b.x, b.z -- what posOf gives a live bug on the ground, without the Vector3
			if not (b.live and b.s == 0) then
				local p = Bugs.posOf(b)
				x, z = p.X, p.Z
			end
			local k = key(x // CELL, z // CELL)
			local cell = grid[k]
			if not cell then
				cell = {}
				grid[k] = cell
			end
			local n = #cell
			cell[n + 1], cell[n + 2], cell[n + 3] = b, x, z
			local dx, dz = x - stash.X, z - stash.Z
			local d2 = dx * dx + dz * dz
			if d2 < threatD2 then
				threat, threatD2 = b, d2
			end
		end
	end
	return grid, threat
end

-- Re-sent anyway every few seconds: Humanoid:MoveTo gives up after 8.
-- Round clumps by the same grid generals path over (Nav, docs/mobility-plan.md section 9), not Roblox's
-- PathfindingService: when the straight way is blocked it walks to the next corner of a Nav path to the goal.
-- shortcut: AI heroes walk round clumps, never climb them (players' climbing heroes do, HeroClimb).
local function moveTo(ai, hum: Humanoid, goal: Vector3)
	local root = hum.RootPart
	if root and not Nav.clear(root.Position.X, root.Position.Z, goal.X, goal.Z) then
		local pos = root.Position
		local key = (goal.X // 4) * 100003 + goal.Z // 4
		if ai.pathKey ~= key or os.clock() - (ai.pathAt or 0) > 2 then
			-- (to the open ground by it: a goal on a wall is in the wall's cells)
			ai.path, ai.pathI, ai.pathKey, ai.pathAt = Nav.path(pos.X, pos.Z, Nav.free(goal.X, goal.Z)), 1, key, os.clock()
		end
		local p = ai.path
		while p and ai.pathI * 2 < #p and (p[ai.pathI * 2 - 1] - pos.X) ^ 2 + (p[ai.pathI * 2] - pos.Z) ^ 2 < 9 do
			ai.pathI += 1 -- reached this corner: on to the next
		end
		if p and ai.pathI * 2 <= #p then
			goal = Vector3.new(p[ai.pathI * 2 - 1], goal.Y, p[ai.pathI * 2])
		end
	end
	local now = os.clock()
	if not ai.goal or (ai.goal - goal).Magnitude > 2 or now - ai.goalAt > 4 then
		ai.goal, ai.goalAt = goal, now
		hum:MoveTo(goal)
	end
end

local function think(ai, strike: (any, BasePart, any, Vector3?) -> (), grid, threat)
	local char = ai.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not (hum and root and hum.Health > 0) then
		ai.goal = nil -- a respawned body needs its first MoveTo
		return
	end
	local stash = Bugs.front or (Bugs.stash :: any).pos -- Carnage: hold the front instead
	local home = stash + ai.post
	if hum.Health < hum.MaxHealth * 0.3 then
		moveTo(ai, hum, home) -- fall back and let the creeps and the General cover
		for i, a in ai.hero.abilities do
			if a.kind == "roll" then
				Abilities.use(ai, char, ai.hero, nil, i) -- Reposition: get out faster
			end
		end
		return
	end
	local pos = flat(root.Position)
	local dists = DISTS -- every enemy in the cells around me, for "how many would this hit"
	table.clear(dists)
	local best, bestDist = nil, SIGHT -- nearest enemy to me
	local px, pz = pos.X, pos.Z
	local cx, cz = px // CELL, pz // CELL
	for dx = -2, 2 do
		for dz = -2, 2 do
			local cell = grid[key(cx + dx, cz + dz)]
			if cell then
				for j = 1, #cell, 3 do
					local ex, ez = cell[j + 1] - px, cell[j + 2] - pz
					local d = math.sqrt(ex * ex + ez * ez)
					if d < bestDist then
						best, bestDist = cell[j], d
					end
					dists[#dists + 1] = d
				end
			end
		end
	end
	best = best or threat
	if not best then
		moveTo(ai, hum, home)
		return
	end
	local target = Bugs.posOf(best)
	local dist = (flat(target) - pos).Magnitude
	local function face()
		root.CFrame = CFrame.lookAt(root.Position, Vector3.new(target.X, root.Position.Y, target.Z))
	end
	local now = os.clock()
	local gun = ai.hero.gun
	local function around(r: number): number
		local n = 0
		for _, d in dists do
			n += if d <= r then 1 else 0
		end
		return n
	end
	-- Each ability when it would pay off; Abilities.use keeps every slot's cooldown, so a slot still cooling is a no-op.
	-- shortcut: AI never uses swap (only players carry AltWeapon) or hunker (a toggle it would have to undo).
	ai.waits = ai.waits or {} -- per slot: don't try before this (its cooldown, or a short retry after a dud)
	for i, a in ai.hero.abilities do
		local k = a.kind
		local worth = now >= (ai.waits[i] or 0) and ((k == "whirl" and around(a.radius) >= 3)
			or (k == "descent" and around(a.radius) >= 3)
			or (k == "will" and around(a.radius) >= 8) -- stuns our own creeps too: only for a big crowd
			or (k == "claim" and #dists >= 10)
			or (k == "flare" and math.abs(dist - a.distance) <= a.radius)
			or (k == "charge" and dist > 8 and dist <= a.distance)
			or (k == "leap" and dist > 8 and dist <= a.range)
			or ((k == "bomb" or k == "wall" or k == "hole") and dist <= a.range)
			or (k == "smash" and dist <= a.distance)
			or (k == "grab" and dist <= a.reach)
			or (k == "counter" and dist <= 6)
			or ((k == "summon" or k == "flag" or k == "rush") and dist <= 40)
			or (k == "barrage" and gun and dist <= gun.range)
			-- one load per clip's cooldown: firing the other clip right after would dump this one
			or (k == "clip" and gun and dist <= gun.range and now >= (ai.clipAt or 0)))
		if worth then
			face()
			-- a dud (every hole built, no one to grab) still swings: retry in a few seconds, not every tick
			ai.waits[i] = now + 3
			if Abilities.use(ai, char, ai.hero, nil, i, target) then
				ai.waits[i] = now + a.cooldown
				if k == "clip" then
					ai.clipAt = now + a.cooldown
				end
				break -- one ability a tick
			end
		end
	end
	if dist <= (if gun then gun.range else Config.Hero.range) * 0.7 then
		moveTo(ai, hum, root.Position) -- stand and fight
		face()
		if now - ai.lastStrike >= (if gun then gun.rate else Config.Hero.cooldown) then
			ai.lastStrike = now
			strike(ai, root, ai.hero, target)
		end
	else
		moveTo(ai, hum, target)
	end
end

-- Keeps the seat count right as players come and go, and runs every AI hero's brain. strike(owner, root, hero, aim)
-- is the hero basic attack (Main.server.luau).
function AiHeroes.run(strike: (any, BasePart, any, Vector3?) -> ())
	task.spawn(function()
		while true do
			task.wait(0.3)
			if #list > 0 and Bugs.stash then
				local p0 = os.clock() -- PROF
				local grid, threat = scanEnemies(Bugs.front or Bugs.stash.pos)
				for _, ai in list do
					think(ai, strike, grid, threat)
				end
				if _G.profAdd then _G.profAdd("AiHeroes.think", os.clock() - p0) end -- PROF
			end
		end
	end)
	while true do
		local want = math.max(0, Config.Onslaught.heroes - #Players:GetPlayers())
		while #list < want do
			add()
		end
		while #list > want do
			remove(list[#list])
		end
		task.wait(2)
	end
end

return AiHeroes
