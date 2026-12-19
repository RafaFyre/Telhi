-- Onslaught's Clash (Config.Clash): a ticket battle. Both sides fight over the Onslaught match's POIs as capture points, the
-- side holding fewer bleeds tickets, and missions (Missions.luau) cost the Swarm tickets when done. The Swarm's own
-- enemy heroes roam to defend the mission and the points. Started, stopped and shown by Director, which hands it the
-- Onslaught match's camps and POIs.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Rules = require(ReplicatedStorage.Shared.Rules)
local Sides = require(ReplicatedStorage.Shared.Sides)
local Bugs = require(script.Parent.Bugs)
local Field = require(script.Parent.Field)
local Missions = require(script.Parent.Missions)
local Standing = require(script.Parent.Standing)
local Turtles = require(script.Parent.Turtles)

local C = Config.Clash
local M = C.missions
local ALLY = Config.AllyFaction
local rng = Random.new()
local flatDist2, ring = Missions.flatDist2, Missions.ring
local NEUTRAL, TELHI, SWARM = Color3.fromRGB(150, 150, 150), Config.Flags.ally, Config.Flags.enemy

local MISSION_IDS = {}
Missions.check(M, "Config.Clash.missions")
for id in M do
	table.insert(MISSION_IDS, id)
end

local Clash = {}
-- The running clash, else nil. A Missions host too: { folder, camps, pois, used, arrows, heroes, champions } plus
-- { dragons, onEnd, telhi, swarm, points, armies, mission, nextMission, startAt, endAt, news, newsUntil }.
-- heroes: { { bug, diedAt } }, the Swarm's enemy heroes.
local match = nil

local function news(text: string)
	match.news, match.newsUntil = text, os.clock() + 6
end

local function stepMission(now: number, dt: number)
	local ms = match.mission
	if not ms then
		if now >= match.nextMission then
			local id = MISSION_IDS[rng:NextInteger(1, #MISSION_IDS)]
			ms = Missions.start(id, match)
			ms.id, ms.ends = id, now + M[id].last
			match.mission = ms
		end
		return
	end
	local result = ms.step(dt)
	local k = M[ms.id]
	if result == "done" then
		match.swarm -= k.reward
		Standing.mission(ms.id)
		news(string.format("Mission complete! %d tickets off the %s", k.reward, Sides.theirs.name))
	elseif result == "failed" then
		match.telhi -= k.penalty or 0
		news(if k.penalty then string.format("Mission failed! We lose %d tickets", k.penalty) else "Mission failed")
	elseif now < ms.ends then
		return
	else
		news("Mission over: out of time")
	end
	ms.cleanup()
	match.mission = nil
	match.nextMission = now + C.every
end

-- A side alone on a point for C.capture seconds takes it; one there with the other side contests it.
local function stepPoints(dt: number)
	local r2 = C.radius * C.radius
	local heroes = Missions.heroSpots()
	for _, pt in match.points do
		local at = pt.part.Position
		local telhi, swarm = 0, 0
		for _, p in heroes do
			if flatDist2(p, at) < r2 then
				telhi += 1
			end
		end
		for _, b in Bugs.list do
			if b.hp > 0 then
				local dx, dz = b.x - at.X, b.z - at.Z
				if dx * dx + dz * dz < r2 then
					if b.faction == ALLY then
						telhi += 1
					elseif b.faction == "Enemy" then
						swarm += 1
					end
				end
			end
		end
		if telhi > 0 and swarm == 0 then
			pt.cap = math.min(C.capture, pt.cap + dt)
		elseif swarm > 0 and telhi == 0 then
			pt.cap = math.max(-C.capture, pt.cap - dt)
		end
		if pt.cap >= C.capture then
			pt.owner = ALLY
		elseif pt.cap <= -C.capture then
			pt.owner = "Enemy"
		elseif (pt.owner == ALLY and pt.cap <= 0) or (pt.owner == "Enemy" and pt.cap >= 0) then
			pt.owner = nil
		end
		pt.part.Color = NEUTRAL:Lerp(if pt.cap > 0 then TELHI else SWARM, math.abs(pt.cap) / C.capture)
	end
end

local function held(): (number, number)
	local t, s = 0, 0
	for _, pt in match.points do
		t += if pt.owner == ALLY then 1 else 0
		s += if pt.owner == "Enemy" then 1 else 0
	end
	return t, s
end

-- Each camp's army marches on the nearest point the Swarm doesn't hold, else on the stash.
local function aimArmies()
	for i, army in match.armies do
		local camp, best = match.camps[i], nil
		for _, pt in match.points do
			if pt.owner ~= "Enemy" and (not best or flatDist2(pt.part.Position, camp) < flatDist2(best, camp)) then
				best = pt.part.Position
			end
		end
		army.wings[1].goal = best or (Bugs.stash :: any).pos
	end
end

-- The Swarm's enemy heroes: the fallen come back at their camp after C.heroRespawn; half go to the running mission,
-- the rest spread over the points (a hero's slot picks which), each to its own spot round it.
local function stepHeroes(now: number)
	local camps, ms = match.camps, match.mission
	local half = if ms then math.ceil(#match.heroes / 2) else 0
	for i, s in match.heroes do
		if not (s.bug and s.bug.hp > 0) then
			s.diedAt = s.diedAt or now
			if now - s.diedAt < C.heroRespawn and s.bug then
				continue
			end
			s.bug, s.diedAt = Bugs.spawn("Enemy", Missions.HERO, ring(camps[i % #camps + 1], i, #match.heroes, 8)), nil
		end
		local at = if i <= half then ms.where() else match.points[(i - half - 1) % #match.points + 1].part.Position
		s.bug.march = ring(Vector3.new(at.X, 0, at.Z), i, #match.heroes, 10) -- march: Swarm bugs otherwise head for the stash
	end
end

local function deploy()
	local n = math.max(0, math.min(C.burst * #match.armies, C.fieldCap - Bugs.count("Enemy")))
	for _ = 1, n do
		local i = rng:NextInteger(1, #match.armies)
		local army, camp = match.armies[i], match.camps[i]
		Turtles.pour(match.dragons[i], Rules.pick(Sides.theirs.line, C.tier, rng:NextNumber()), function(b)
			if army.routed then
				b.retreat = camp -- the battle was won while it was on the ramp
			else
				Field.enlist(army, 1, b)
			end
		end)
	end
end

local function finish(won: boolean)
	local onEnd, armies = match.onEnd, match.armies
	Clash.stop()
	if won then
		for _, a in armies do
			Field.rout(a) -- the Swarm breaks and flees
		end
	end
	onEnd(won)
end

local function run(me)
	task.wait(C.firstDelay)
	local lastBleed = os.clock()
	while match == me do
		local now = os.clock()
		deploy()
		stepPoints(C.spawnEvery)
		aimArmies()
		stepMission(now, C.spawnEvery)
		stepHeroes(now)
		Bugs.objectives = { if match.mission then match.mission.where() else nil }
		for _, pt in match.points do
			if pt.owner ~= ALLY then
				table.insert(Bugs.objectives, pt.part.Position)
			end
		end
		if now - lastBleed >= C.bleedEvery then
			lastBleed = now
			local t, s = held()
			if t > s then
				match.swarm -= t - s
			else
				match.telhi -= s - t
			end
		end
		if match.telhi <= 0 or match.swarm <= 0 or now >= match.endAt then
			finish(match.swarm < match.telhi) -- out of time: whoever has more
			return
		end
		task.wait(C.spawnEvery)
	end
end

-- ctx: { camps: { Vector3 }, dragons (the turtle at each: Turtles.pour), pois: { BasePart }, onEnd: (won: boolean) -> () }
function Clash.start(ctx)
	Clash.stop()
	local folder = Instance.new("Folder")
	folder.Name = "Clash"
	folder.Parent = workspace
	local now = os.clock()
	match = {
		folder = folder, camps = ctx.camps, dragons = ctx.dragons, pois = ctx.pois, used = {}, arrows = {}, heroes = {}, champions = {},
		onEnd = ctx.onEnd, telhi = C.tickets, swarm = C.tickets, points = {}, armies = {},
		nextMission = now + C.firstDelay + C.every, startAt = now + C.firstDelay, endAt = now + C.firstDelay + C.maxTime,
	}
	for i = 1, C.heroes do
		match.heroes[i] = { bug = nil, diedAt = nil } -- spawned on the first stepHeroes
	end
	for _, p in ctx.pois do
		table.insert(match.points, { part = p, cap = 0, owner = nil, color = p.Color, material = p.Material })
		p.Color, p.Material = NEUTRAL, Enum.Material.Neon
	end
	local stash = (Bugs.stash :: any).pos
	for _, camp in ctx.camps do
		local f = Vector3.new(stash.X - camp.X, 0, stash.Z - camp.Z).Unit
		table.insert(match.armies, Field.army("Enemy", nil, f.X, f.Z, { { at = camp, goal = stash, files = C.campFiles } }))
	end
	task.spawn(run, match)
end

function Clash.stop()
	if not match then
		return
	end
	if match.mission then
		match.mission.cleanup()
	end
	for _, pt in match.points do
		pt.part.Color, pt.part.Material = pt.color, pt.material
	end
	match.folder:Destroy()
	match = nil
	Bugs.objectives = {}
end

function Clash.running(): boolean
	return match ~= nil
end

-- The running mission, if any.
function Clash.mission()
	return match and match.mission
end

-- The Telhi can't fight on without their food.
function Clash.stashLost()
	if match then
		match.telhi = 0
	end
end

-- Called every simulation tick.
function Clash.tick()
	if match then
		Missions.tick(match)
	end
end

function Clash.status(label: string): string
	local now = os.clock()
	local t, s = held()
	local head = string.format("%s  |  CLASH  |  %s %d  -  %d %s  |  points %d - %d", label, Sides.ours.name, math.max(0, match.telhi), math.max(0, match.swarm), Sides.theirs.name, t, s)
	if now < match.startAt then
		return string.format("%s  |  battle in %ds", head, math.ceil(match.startAt - now))
	end
	if match.news and now < match.newsUntil then
		return head .. "  |  " .. match.news
	end
	if match.mission then
		return head -- the battle map lists it (Director)
	end
	return string.format("%s  |  next mission in %ds", head, math.max(0, math.ceil(match.nextMission - now)))
end

return Clash
