-- Wave director: sends waves at the food stash and tracks its HP.
-- Onslaught (lobby and city servers, no opts.targetWaves): an Onslaught match (Config.War). The attackers march from 3 camps,
-- pouring down the ramps of the dragon turtle that stands at each (Turtles.stand),
-- call each wave back once it's spent, and come back bigger and more elite; the defenders' creeps come from a pool
-- that refills every wave, objectives at the POIs earn supplies, and supplies buy upgrades between waves. Hold every
-- wave to win; lose the stash and you lose. Either way it starts over, with the next of Config.Onslaught.battles:
-- the Onslaught match or Carnage (Config.Carnage), two 100,000-strong armies fighting until one side retreats.
-- Finite (campaign battles, opts.targetWaves): clear that many waves to win; lose the stash and you lose. Calls opts.onEnd(won).
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Rules = require(ReplicatedStorage.Shared.Rules)
local Sides = require(ReplicatedStorage.Shared.Sides)
local Surfaces = require(ReplicatedStorage.Shared.Surfaces)
local WorldMap = require(ReplicatedStorage.Shared.OnslaughtAtlas)
local WorldWar = require(ReplicatedStorage.Shared.WorldWar)
local Bugs = require(script.Parent.Bugs)
local Field = require(script.Parent.Field)
local Armory = require(script.Parent.Armory)
local Clash = require(script.Parent.Clash)
local Incursion = require(script.Parent.Incursion)
local Zone = require(ReplicatedStorage.Shared.Incursion)
local Missions = require(script.Parent.Missions)
local Progress = require(script.Parent.Progress)
local Progression = require(ReplicatedStorage.Shared.Progression)
local Standing = require(script.Parent.Standing)
local Turtles = require(script.Parent.Turtles)
local World = require(script.Parent.World)
local Structures = require(script.Parent.Structures)

local Director = {}

local W = Config.Waves
local WAR = Config.War
local ALLY = Config.AllyFaction
local rng = Random.new()
local round, wave = 0, 0 -- a new start/stop bumps `round`, so loops from older rounds stop
local stashMax = Config.Stash.hp -- the base's HP: the stash's, or the fortress's on a map with one; Fortify raises it
local stashHp = stashMax
local opts = nil -- nil while idle
-- Not in a part, so it has no position and the whole map hears it; played on the server, so every client does.
local horn = Instance.new("Sound")
horn.Name = "WaveHorn"
horn.SoundId = "rbxassetid://98178763992442" -- war_horn_wave_start
horn.Volume = 0.8
horn.Parent = workspace

-- Use dedicated SoundService templates when present. Otherwise distinguish
-- signals by pitch, duration and number of blasts of the published wave horn.
local AntAudio = require(script.Parent.AntAudio)
local signals = {}
local function registerSignal(key, name, speed, duration, blasts)
	local clip = horn:Clone()
	local id = AntAudio.onslaughtHorn(name)
	clip.Name = name
	clip.SoundId = id or horn.SoundId
	clip.PlaybackSpeed = if id then 1 else speed
	clip.Parent = workspace
	signals[key] = {clip = clip, duration = if id then nil else duration, blasts = if id then 1 else blasts}
end
registerSignal("issued", "Horn_01", 1.12, 0.55, 2)
registerSignal("done", "Horn_02", 1.32, 1.65, 1)
registerSignal("failed", "Horn_03", 0.72, 1.9, 1)
registerSignal("retreat", "Horn_04", 0.88, 0.85, 3)

local pendingSignals = {}
local playing
local function stopSignals()
	table.clear(pendingSignals)
	if playing then playing.clip:Stop() end
	playing = nil
end
local function signal(key)
	if key == "retreat" then stopSignals() end
	table.insert(pendingSignals, signals[key])
	if playing then return end
	local token = {}
	playing = token
	task.spawn(function()
		while #pendingSignals > 0 do
			local call = table.remove(pendingSignals, 1)
			token.clip = call.clip
			for _ = 1, call.blasts do
				call.clip:Play()
				if call.duration then
					task.wait(call.duration)
				else
					local deadline = os.clock() + 5
					repeat
						task.wait(0.1)
					until playing ~= token or not call.clip.IsPlaying or os.clock() >= deadline
				end
				if playing ~= token then return end
				call.clip:Stop()
				task.wait(0.18)
				if playing ~= token then return end
			end
		end
		playing = nil
	end)
end
local ending = false
local stashPart: BasePart, stashColor: Color3, status: StringValue
-- The Onslaught match while one runs, else nil:
-- { phase = "attack" | "retreat" | "break", deployed, spawned, reserve, defMax, supplies, breakEnd, nextObj }
local war = nil
local carnage = nil -- the Carnage battle while one runs (see runCarnage)
local natives = {} -- { the dragon at each camp, its model, the camp's marker }: a side's beasts (Sides.luau) stand in for them
local camps, dragons, pois = {}, {}, {} -- world positions; the turtle at each (Turtles.pour); POI markers (parts)
local markers: Folder

Bugs.onStashHit = function(damage)
	if Bugs.openBattle then return end
	stashHp = math.max(0, stashHp - damage)
end

local function baseName(): string
	return if Bugs.fort then "fortress" else "stash"
end

local function marker(name: string, pos: Vector3, size: Vector3, color: Color3, turn: number): BasePart
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	p.Size, p.Color = size, color
	p.CFrame = CFrame.new(pos.X, Surfaces.ground(pos.X, pos.Z) + size.Y / 2, pos.Z) * CFrame.Angles(0, turn, 0)
	p.Parent = markers
	return p
end

local POI_GREEN = Color3.fromRGB(40, 200, 90)

-- Clients read these to show the upgrade panel (Hero.client.luau).
local function syncAttributes()
	ReplicatedStorage:SetAttribute("Supplies", if war then war.supplies else nil)
	if not Bugs.openBattle then ReplicatedStorage:SetAttribute("UpgradeOpen", war ~= nil and war.phase == "break") end
end

function Director.init(part: BasePart, statusValue: StringValue)
	stashPart, stashColor, status = part, part.Color, statusValue
	markers = Instance.new("Folder")
	markers.Name = "Onslaught" -- only in workspace while an Onslaught match runs
	local s = (Bugs.stash :: any).pos
	for _, c in WAR.camps do
		local dragon, camp, model = Turtles.stand(c.turtle, c.x)
		table.insert(dragons, dragon)
		table.insert(camps, camp)
		local m = marker("Camp", camp, Vector3.new(24, 4, 14), Config.Flags.enemy, 0) -- for the battle map; the turtle's what you see
		m.Transparency, m.CastShadow = 1, false
		model.Parent = m
		table.insert(natives, { dragon, model, m })
	end
	for i, p in WAR.pois do
		pois[i] = marker("Poi", s + p, Vector3.new(10, 1, 10), POI_GREEN, math.pi / 4)
	end

	local upgrade = Instance.new("RemoteEvent")
	upgrade.Name = "Upgrade"
	upgrade.Parent = ReplicatedStorage
	-- shortcut: supplies are shared and any player may spend them; add a vote or per-player share if that gets griefed.
	upgrade.OnServerEvent:Connect(function(_plr, id)
		if not (war and war.phase == "break") then
			return
		end
		for _, u in WAR.upgrades do
			if u.id == id and war.supplies >= u.cost then
				war.supplies -= u.cost
				war.defMax += u.defenders or 0
				if u.stashHp then
					stashMax += u.stashHp -- food convoys are the source of repairs
				end
				syncAttributes()
				return
			end
		end
	end)
end

-- The Onslaught match's missions (Missions.luau) as their host; missions: the running ones. folder: made with the wave's first.
local onslaught = { folder = nil :: Folder?, camps = camps, pois = pois, used = {}, arrows = {}, champions = {}, missions = {} }

-- Ends every running mission (the wave is called back, or the battle ends): no reward, no penalty.
local function endObjective()
	for _, ms in onslaught.missions do
		ms.cleanup()
	end
	table.clear(onslaught.missions)
	table.clear(onslaught.used)
	table.clear(onslaught.arrows)
	table.clear(onslaught.champions)
	if onslaught.folder then
		onslaught.folder:Destroy() -- arrows and outposts too
		onslaught.folder = nil
	end
	Bugs.objective, Bugs.objectives = nil, {}
end

function Director.stop()
	round += 1
	stopSignals()
	opts = nil
	endObjective()
	war = nil
	carnage = nil
	Clash.stop()
	Incursion.stop()
	Field.clear()
	Bugs.front, Bugs.openBattle = nil,false
	ReplicatedStorage:SetAttribute("BattleType",nil)
	Turtles.cancel()
	markers.Parent = nil
	syncAttributes()
end

-- Creeps that take the field in an Onslaught match come out of the defenders' pool. False when it's empty.
function Director.takeCreep(): boolean
	if Clash.running() or Bugs.openBattle then return false end
	if not war then
		return true
	end
	if war.reserve <= 0 then
		return false
	end
	war.reserve -= 1
	return true
end

-- Creeps left in the defenders' pool; only an Onslaught match has one.
function Director.reserve(): number
	return if Bugs.openBattle then 0 elseif war then war.reserve else math.huge
end

local function finish(won: boolean)
	local o = opts
	local pitched = Bugs.openBattle
	Director.stop()
	status.Value = if won then `Victory! We've driven out {Sides.theirs.the}.` elseif pitched then "Defeat. Our armies have fallen." elseif Bugs.fort then "Defeat. The fortress has fallen." else "Defeat. The stash has been eaten."
	task.delay(4, function() -- let players read the result
		Bugs.clear()
		o.onEnd(won)
	end)
end

local function runRound(myRound: number, o)
	task.wait(W.firstDelay)
	while round == myRound do
		ReplicatedStorage:SetAttribute("UpgradeOpen",false)
		wave += 1
		horn:Play()
		local n = Rules.waveSize(wave, #Players:GetPlayers() + #Bugs.aiHeroes, W)
		-- Spawn in bursts so even a wave of thousands is all on the field within ~W.spawnTime seconds.
		local perBurst = math.max(1, math.ceil(n * 0.15 / W.spawnTime))
		for i = 1, n do
			if round ~= myRound then
				return
			end
			local e = Sides.pick(Sides.theirs, Sides.theirs.pool, wave, rng:NextNumber())
			local a = rng:NextNumber(0, 2 * math.pi)
			Bugs.spawn("Enemy", e, Vector3.new(math.cos(a), 0, math.sin(a)) * W.spawnRadius)
			if i % perBurst == 0 then
				task.wait(0.15)
			end
		end
		repeat
			task.wait(1)
		until round ~= myRound or Bugs.count("Enemy") == 0
		if round ~= myRound then
			return
		end
		if o.targetWaves and wave >= o.targetWaves and not ending then
			ending = true
			finish(true)
			return
		end
		ReplicatedStorage:SetAttribute("UpgradeOpen",true)
		task.wait(W.breakTime)
	end
end

local function flatDist2(a: Vector3, b: Vector3): number
	local dx, dz = a.X - b.X, a.Z - b.Z
	return dx * dx + dz * dz
end

-- Missions during a wave (Config.War.objective, Missions.luau): at most O.max at once, O.retrieval of them stash
-- retrievals, the rest of the other kinds. Done pays supplies, failed costs them, out of time does neither.
local O = WAR.objective
local OTHER_IDS = {}
Missions.check(O.kinds, "Config.War.objective.kinds")
for id in O.kinds do
	if id ~= "stash" then
		table.insert(OTHER_IDS, id)
	end
end

local function stepObjective(now: number, dt: number)
	local stashes = 0
	for i = #onslaught.missions, 1, -1 do
		local ms = onslaught.missions[i]
		local result = ms.step(dt)
		if result or now >= ms.ends then
			signal(if result == "done" then "done" else "failed")
			local k = O.kinds[ms.id]
			if result == "done" then
				war.supplies += k.reward
				if ms.id=="stash" then stashHp=math.min(stashMax,stashHp+stashMax*.18) end
				Standing.mission(ms.id, k.coin)
			elseif result == "failed" then
				war.supplies = math.max(0, war.supplies - (k.penalty or 0))
			end
			ms.cleanup()
			table.remove(onslaught.missions, i)
			syncAttributes()
		elseif ms.id == "stash" then
			stashes += 1
		end
	end
	local others = #onslaught.missions - stashes
	if now >= war.nextObj and #onslaught.missions < O.max then
		war.nextObj = now + O.every
		-- Fill the retrievals first, about half the time, while the other kinds have room too.
		local roomStash, roomOther = stashes < O.retrieval, others < O.max - O.retrieval and #OTHER_IDS > 0
		local id = if roomStash and (stashHp<stashMax*.9 or not roomOther or rng:NextNumber() < 0.5) then "stash"
			elseif roomOther then OTHER_IDS[rng:NextInteger(1, #OTHER_IDS)]
			else nil
		if id and O.kinds[id] then
			if not onslaught.folder then
				onslaught.folder = Instance.new("Folder")
				onslaught.folder.Name = "Missions"
				onslaught.folder.Parent = workspace
			end
			local ms = Missions.start(id, onslaught)
			ms.id, ms.ends = id, now + O.kinds[id].last
			table.insert(onslaught.missions, ms)
			signal("issued")
		end
	end

	local first = onslaught.missions[1]
	for _,ms in onslaught.missions do if ms.id=="stash" then first=ms; break end end
	Bugs.objective = if first then first.where() else nil -- generals fight over it (Tactics.luau)
	Bugs.objectives = {}
	for _, ms in onslaught.missions do
		table.insert(Bugs.objectives, ms.where())
	end
end

-- Each camp's army for this wave: a general behind the camp and a line of WAR.campFiles blocks marching on the stash.
local function raiseCamps()
	Field.clear()
	war.armies = {}
	local stash = (Bugs.stash :: any).pos
	for _, camp in camps do
		local f = Vector3.new(stash.X - camp.X, 0, stash.Z - camp.Z).Unit
		local cmd = table.clone(Sides.theirs.general)
		cmd.hp, cmd.speed = WAR.commanderHp, Config.Field.generalSpeed
		local general = Bugs.spawn("Enemy", cmd, camp - f * Config.Field.generalBack)
		table.insert(war.armies, Field.army("Enemy", general, f.X, f.Z, { { at = camp, goal = stash, files = WAR.campFiles } }))
	end
end

-- Sends n attackers down the ramps at random camps whose general still stands; each joins its camp's blocks at the
-- bottom (stash-only bugs just run for the stash).
local function deploy(n: number)
	local standing = {}
	for i, a in war.armies do
		if not a.routed then
			table.insert(standing, i)
		end
	end
	if #standing == 0 then
		return
	end
	for _ = 1, n do
		local i = standing[rng:NextInteger(1, #standing)]
		local army = war.armies[i]
		Turtles.pour(dragons[i], Sides.pick(army, Sides.theirs.pool, wave, rng:NextNumber()), function(b)
			if army.routed then
				b.retreat = camps[i] -- its general fell while it was on the ramp
			elseif not (b.retreat or b.stats.stashOnly) then
				Field.enlist(army, 1, b)
			end
		end)
	end
	war.spawned += n
end

-- A camp whose general fell routs. True once every camp has.
-- Each attacking commander chooses a secondary objective. The centre keeps crushing the fortress,
-- while the wings take down guns and breaches/outposts, or intercept the General's food convoy.
local function assaultObjectives(dt)
	local food
	for _,ms in onslaught.missions do if ms.id=="stash" then food=ms; break end end
	local used={}
	for i,a in war.armies do
		if a.routed then continue end
		local at=Bugs.stash.pos
		local taskName="Destroy fortress"
		local target=a.siegeTarget
		if i==1 and food then
			at=food.where(); target=nil; taskName="Intercept food convoy"
		elseif i~=2 then
			if not target or target.hp<=0 or used[target] then
				target=nil
				local preferences=if i==1 then {"turret","outpost","wall"} else {"wall","outpost","turret"}
				-- Rotate priorities by wave and after each destroyed objective rather than
				-- exhausting every wall or gun before a commander will attack an outpost.
				local cursor=a.siegePriority or (wave-1)%#preferences+1
				if a.siegeTarget and a.siegeTarget.hp<=0 then cursor=cursor%#preferences+1 end
				a.siegePriority=cursor
				for offset=0,#preferences-1 do
					local kind=preferences[(cursor+offset-1)%#preferences+1]
					local best=math.huge
					for _,t in Structures.targets(kind) do
						local d=flatDist2(Bugs.posOf(a.general),t.at)
						if not used[t] and d<best then target,best=t,d end
					end
					if target then break end
				end
			end
			if target then
				used[target]=true; at=target.at; taskName="Destroy "..target.kind
				Structures.assault(a,target,dt)
			end
		end
		a.siegeTarget,a.siegeGoal=target,if i==2 or taskName=="Destroy fortress" then nil else at
		a.wings[1].goal=at
		a.objectiveName=taskName
	end
end
local function routCamps(): boolean
	local all = true
	for _, a in war.armies do
		if not a.routed and a.general.hp <= 0 then
			Field.rout(a)
		end
		all = all and a.routed
	end
	return all
end

local function nearestCamp(p: Vector3): Vector3
	local best = camps[1]
	for _, c in camps do
		if flatDist2(p, c) < flatDist2(p, best) then
			best = c
		end
	end
	return best
end

local function runOnslaught(myRound: number)
	war.phase = "break"
	war.breakEnd = os.clock() + WAR.firstDelay
	syncAttributes()
	for _, i in { 2, 5 } do -- one at a time, once the battle is up: each is solid to the whole map's paths
		task.wait(3) -- (past the AI heroes' coming)
		if round ~= myRound then
			return
		end
		Structures.outpost(pois[i].Position + Vector3.new(0, 0, 60)) -- our side of the POI, which missions need clear
	end
	task.wait(war.breakEnd - os.clock())
	local waves = opts.targetWaves or WAR.waves
	for w = 1, waves do
		if round ~= myRound then
			return
		end
		wave = w
		-- The defenders replenish their casualties; the attackers resupply and deploy.
		war.reserve = math.max(0, war.defMax - Bugs.count(ALLY))
		war.deployed = math.floor(Rules.attackers(w, WAR) * WAR.deploy)
		war.spawned = 0
		raiseCamps()
		war.phase = "attack"
		horn:Play()
		war.nextObj = os.clock() + 2
		syncAttributes()
		local started = os.clock()
		while round == myRound do
			local alive = Bugs.count("Enemy")
			local n = math.max(0, math.min(WAR.burst, WAR.fieldCap - alive, war.deployed - war.spawned))
			if n > 0 then
				deploy(n)
			end
			stepObjective(os.clock(), WAR.spawnEvery)
			assaultObjectives(WAR.spawnEvery)
			local left = alive + n + war.deployed - war.spawned
			if routCamps() or left <= war.deployed * WAR.retreatAt or os.clock() - started > WAR.maxWaveTime then
				break
			end
			task.wait(WAR.spawnEvery)
		end
		if round ~= myRound then
			return
		end

		-- The attackers call the wave back: survivors march to the nearest camp and leave the field.
		endObjective()
		war.phase = "retreat"
		signal("retreat")
		war.spawned = war.deployed
		for _, b in Bugs.all() do -- numbers too: their blocks march off whole (Bugs.step)
			if b.faction == "Enemy" and b.hp > 0 then
				b.retreat = nearestCamp(Bugs.posOf(b))
				if b.block then
					b.block.dirty = true
				end
			end
		end
		local calledBack = os.clock()
		repeat
			task.wait(1)
		until round ~= myRound or Bugs.count("Enemy") == 0 or os.clock() - calledBack > 30
		if round ~= myRound then
			return
		end
		for _, b in Bugs.all() do
			if b.retreat then
				b.hp = 0 -- stragglers (stuck or slow): gone
				if b.block then
					b.block.dirty = true
				end
			end
		end
		if w == waves then
			ending = true
			if opts.onEnd then finish(true); return end
			status.Value = string.format("We've held all %d waves, and they're pulling back. The onslaught is over.", waves)
			Standing.win()
			task.delay(10, function()
				if round == myRound then
					Bugs.clear()
					Director.start(opts)
				end
			end)
			return
		end
		war.supplies += WAR.supplyPerWave
		war.phase = "break"
		war.breakEnd = os.clock() + WAR.breakTime
		syncAttributes()
		task.wait(WAR.breakTime)
	end
end

-- Carnage (Config.Carnage): two whole armies, until one side retreats.
-- carnage = { phase = "muster" | "battle" | "over", startAt, sides = { side } }
-- side = { faction, name, pool, left, armies = { { commander, routed, wings = { { at, to, reserve, alive } } } } }
local CAR = Config.Carnage

local function newSide(faction: string, who, line: number, toward: number, back: number)
	local s = (Bugs.stash :: any).pos
	local perWing = math.ceil(CAR.armySize / (#CAR.armies * 3))
	local side = { faction = faction, name = who.name, pool = who.line, left = CAR.armySize, armies = {} }
	local fz = math.sign(toward - line)
	for _, x in CAR.armies do
		local cmd = table.clone(who.general)
		cmd.hp, cmd.speed = CAR.commanderHp, Config.Field.generalSpeed
		local army = { commander = Bugs.spawn(faction, cmd, s + Vector3.new(x, 0, line + back)), routed = false, wings = {} }
		local plan = {}
		for k = -1, 1 do
			local wx = x + k * CAR.wingGap
			local wing = { at = s + Vector3.new(wx, 0, line), to = s + Vector3.new(wx, 0, toward), reserve = perWing, alive = 0 }
			table.insert(army.wings, wing)
			table.insert(plan, { at = wing.at, goal = wing.to, files = Config.Field.filesPerWing })
		end
		army.field = Field.army(faction, army.commander, 0, fz, plan) -- the commander is its general
		table.insert(side.armies, army)
	end
	return side
end

-- The army stops reinforcing and every living bug of it falls back to where its wing formed (Bugs.step removes it there).
local function rout(army)
	army.routed = true
	Field.rout(army.field)
end

local function endCarnage(loser)
	ending = true
	carnage.phase = "over"
	for _, a in loser.armies do
		rout(a)
	end
	status.Value = if loser.faction == ALLY
		then `Defeat. Our army sounds the retreat. The field goes to {Sides.theirs.the}.`
		else `Victory! We've broken {Sides.theirs.the}. The field is ours.`
	if loser.faction ~= ALLY then
		Standing.win(Progression.COIN_WIN.Carnage)
	else
		Progress.lose(Progression.COIN_WIN.Carnage)
	end
	local o, r = opts, round
	task.delay(12, function()
		if round == r then
			Bugs.clear()
			Director.start(o)
		end
	end)
end

local function runCarnage(myRound: number)
	carnage.startAt = os.clock() + CAR.firstDelay
	task.wait(CAR.firstDelay)
	if round ~= myRound then
		return
	end
	carnage.phase = "battle"
	local began = os.clock()
	local perWingCap = CAR.fieldCap // (#CAR.armies * 3)
	while round == myRound and carnage.phase == "battle" do
		for _, side in carnage.sides do
			for _, a in side.armies do
				for _, w in a.wings do
					w.alive = 0
				end
			end
		end
		for _, b in Bugs.all() do -- numbers and regiments count too
			if b.wing and b.hp > 0 and not b.retreat then
				b.wing.alive += 1
			end
		end
		for _, side in carnage.sides do
			side.left = 0
			for _, a in side.armies do
				if not a.routed and a.commander.hp <= 0 then
					rout(a)
				end
				for wi, w in a.wings do
					if not a.routed then
						local n = math.max(0, math.min(CAR.burst, w.reserve, perWingCap - w.alive))
						for _ = 1, n do
							local ang, r = rng:NextNumber(0, 2 * math.pi), rng:NextNumber(0, 18)
							local b = Bugs.spawn(side.faction, Sides.pick(w, side.pool, CAR.tier, rng:NextNumber()), w.at + Vector3.new(math.cos(ang) * r, 0, math.sin(ang) * r))
							b.wing, b.march = w, w.to -- march: only if it ever leaves its block
							Field.enlist(a.field, wi, b)
						end
						w.reserve -= n
						side.left += w.alive + n + w.reserve
					end
				end
			end
		end
		local telhi, swarm = carnage.sides[1], carnage.sides[2]
		local breaks = CAR.armySize * CAR.retreatAt
		if telhi.left <= breaks or swarm.left <= breaks or os.clock() - began > CAR.maxTime then
			-- Both broken at once, or out of time: whoever has less left goes.
			endCarnage(if telhi.left / CAR.armySize <= swarm.left / CAR.armySize then telhi else swarm)
			return
		end
		task.wait(CAR.spawnEvery)
	end
end

local function carnageStatus(label: string): string
	local function side(s): string
		local standing = 0
		for _, a in s.armies do
			standing += if a.routed then 0 else 1
		end
		return string.format("%s %d (%d / 3 armies)", s.name, s.left, standing)
	end
	local head = string.format("%s  |  CARNAGE  |  %s  vs  %s", label, side(carnage.sides[1]), side(carnage.sides[2]))
	if carnage.phase == "muster" then
		return string.format("%s  |  armies forming, battle in %ds", head, math.max(0, math.ceil(carnage.startAt - os.clock())))
	end
	return string.format("%s  |  %s %d / %d", head, baseName(), math.ceil(stashHp), stashMax)
end

-- opts: { label: string?, cityId: string? (a campaign's target), targetWaves: number?, onEnd: ((won: boolean) -> ())? }
local battleIndex = 0 -- Onslaught takes turns at Config.Onslaught.battles
function Director.start(o)
	round += 1
	stopSignals()
	opts = nil
	Turtles.cancel()
	Armory.reset() -- a new match: armory upgrades and Requisition last one match
	wave = 0
	stashMax = if Bugs.fort then Config.Fortress.hp else Config.Stash.hp
	stashHp = stashMax
	ending = false
	opts = o
	war=nil
	carnage, Bugs.front = nil, nil
	Clash.stop()
	Incursion.stop()
	Field.clear() -- before newSide raises Carnage's armies
	endObjective()
	local city = WorldMap.byId[o.cityId or ReplicatedStorage:GetAttribute("CityId") or ""]
	-- For the general's speech (client/Arrival.client.luau) and the battle map.
	ReplicatedStorage:SetAttribute("BattlePlace", if city then city.name else "the outskirts")
	local now = workspace:GetServerTimeNow()
	Sides.draw(city, city and WorldWar.attacker(city, now), rng:NextNumber(), rng:NextNumber()) -- before anything spawns
	ReplicatedStorage:SetAttribute("BattleFaction", Sides.ours.id)
	ReplicatedStorage:SetAttribute("BattleEnemy", Sides.theirs.id)
	local fight = city and WorldWar.at(city.id, now) -- the battle the world map shows here
	local battles = if fight then { fight.type } else city and city.battles or Config.Onslaught.battles
	battleIndex = battleIndex % #battles + 1
	local battleType = o.battleType or battles[battleIndex]
	ReplicatedStorage:SetAttribute("BattleType", battleType)
	local clash = battleType == "Clash"
	Bugs.openBattle = clash or battleType == "Incursion"
	Bugs.indexClash(clash)
	if Bugs.openBattle then
		markers.Parent=nil
		ReplicatedStorage:SetAttribute("Missions","[]")
		status.Value=if clash then "Preparing armies" else "Fungal Incursion"
	end
	local grand = clash and city ~= nil and city.grandClash == true
	local loadingRound = round
	local district = if grand then "cinderveil"
		elseif city and city.id == "rustspires" and clash then "rustspires"
		elseif battleType == "Incursion" then Zone.ground(ReplicatedStorage:GetAttribute("IncursionTier") or 1)
		else nil
	World.setClashWidth(clash, grand, district)
	if round ~= loadingRound or opts ~= o then return end
	ReplicatedStorage:SetAttribute("CinderveilScenery", grand and city.id == "cinderveil")
	Structures.setClash(Bugs.openBattle)
	stashMax = if Bugs.fort then Config.Fortress.hp else Config.Stash.hp
	stashHp = stashMax

	if battleType == "Carnage" then
		war = nil
		markers.Parent = nil
		-- The Telhi line forms in front of the fortress, its commanders too, not inside it.
		local home = Bugs.home :: any
		local telhiLine = math.min(CAR.telhiLine, home.pos.Z - (home.reach or home.radius) - (Bugs.stash :: any).pos.Z - CAR.back)
		local s = CAR.swarmLine - telhiLine
		carnage = { phase = "muster", startAt = 0, sides = {
			newSide(ALLY, Sides.ours, telhiLine, CAR.swarmLine, CAR.back * math.sign(-s)),
			newSide("Enemy", Sides.theirs, CAR.swarmLine, telhiLine, CAR.back * math.sign(s)),
		} }
		-- shortcut: one front for every AI hero (the field's center); give each AI an army to fight with if they bunch up.
		Bugs.front = (Bugs.stash :: any).pos + Vector3.new(0, 0, (telhiLine + CAR.swarmLine) / 2)
		task.spawn(runCarnage, round)
	elseif battleType == "Incursion" then
		war = nil
		markers.Parent = nil
		local tier, kind = ReplicatedStorage:GetAttribute("IncursionTier") or 1, ReplicatedStorage:GetAttribute("IncursionKind") or "push"
		wave = tier -- what the Requisition payouts grow with (Armory.run)
		local r = round
		Incursion.start(tier, kind, function(result: string)
			ending = true
			status.Value = if result == "won" then "Victory! The last nest is down and the zone is clear."
				elseif result == "time" then "Defeat. Out of time: the fungus has taken the zone."
				else "Defeat. No lives left: the zone is lost."
			if result == "won" then
				Progress.win(Progression.COIN_WIN.Incursion * tier)
			else
				Progress.lose(Progression.COIN_WIN.Incursion * tier)
			end
			task.delay(12, function()
				if round == r then
					Bugs.clear()
					Director.start(o)
				end
			end)
		end)
	elseif clash then
		war = nil
		markers.Parent = nil
		Bugs.front = Vector3.zero
		local r = round
		Clash.start({ grand = grand, onEnd = function(won: boolean)
			ending = true
			status.Value = if won then `Victory! We defeated {Sides.theirs.the}.` else "Defeat. Our armies have fallen."
			if o.onEnd then finish(won); return end
			if won then
				Standing.win(Progression.COIN_WIN.Clash)
			else
				Progress.lose(Progression.COIN_WIN.Clash)
			end
			task.delay(12, function()
				if round == r then
					Bugs.clear()
					Director.start(o)
				end
			end)
		end })
	else
		war = { phase = "break", deployed = 0, spawned = 0, reserve = WAR.defenders, defMax = WAR.defenders, supplies = 0, nextObj = 0 }
		markers.Parent = workspace
		local beasts = Sides.theirs.beasts
		for i, n in natives do
			n[2].Parent = if beasts then nil else n[3]
			dragons[i] = if beasts then Turtles.standBeast(beasts[i % #beasts + 1], camps[i]) else n[1]
		end
		task.spawn(runOnslaught, round)
	end
	syncAttributes()
end

function Director.isClash(): boolean return Bugs.openBattle == true end -- (or an Incursion: no stash to hold, no turtles, no General)
function Director.isIncursion(): boolean return ReplicatedStorage:GetAttribute("BattleType") == "Incursion" end
function Director.arrivalReady(): boolean
	if Director.isIncursion() then
		return Incursion.ready()
	end
	return not Director.isClash() or Clash.ready()
end
function Director.clashArrival(plr) return Clash.arrival(plr) end

function Director.wave(): number
	return wave
end

-- Changes with every battle started (and stopped).
function Director.round(): number
	return round
end

function Director.running(): boolean
	return opts ~= nil
end

local function onslaughtStatus(label: string): string
	local stash = string.format("%s %d / %d", baseName(), math.ceil(stashHp), stashMax) -- %d rejects fractional numbers
	local defenders = Bugs.count(ALLY) + war.reserve
	local head = string.format("%s  |  Wave %d / %d", label, wave, opts.targetWaves or WAR.waves)
	if war.phase == "break" then
		return string.format(
			"%s  |  next wave in %ds  |  supplies %d  |  defenders %d  |  %s",
			head,
			math.max(0, math.ceil(war.breakEnd - os.clock())),
			war.supplies,
			war.defMax,
			stash
		)
	end
	if war.phase == "retreat" then
		return string.format("%s  |  The attackers are falling back!  |  %s", head, stash)
	end
	local left = Bugs.count("Enemy") + war.deployed - war.spawned
	return string.format("%s  |  attackers %d / %d  |  defenders %d  |  %s", head, left, war.deployed, defenders, stash)
end

-- The running missions, for the battle map (BattleMap.client.luau): { { text, x, z, ends (server time) } } as JSON.
local function syncMissions()
	if Bugs.openBattle then return end
	local list = {}
	for i, ms in onslaught.missions do
		local at = ms.where()
		ms.at = if at == Vector3.zero then ms.at or at else at -- zero: its bug just fell (Bugs.posOf); keep the last spot
		list[i] = {
			text = ms.text(), x = math.round(ms.at.X), z = math.round(ms.at.Z),
			ends = math.round(workspace:GetServerTimeNow() + ms.ends - os.clock()),
		}
	end
	if war and war.phase=="attack" then
		for i,a in war.armies do
			if not a.routed and a.objectiveName then
				local p=a.wings[1].goal
				table.insert(list,{text="Enemy army "..i..": "..a.objectiveName,x=math.round(p.X),z=math.round(p.Z),ends=math.round(workspace:GetServerTimeNow()+WAR.maxWaveTime)})
			end
		end
	end
	ReplicatedStorage:SetAttribute("Missions", HttpService:JSONEncode(list))
end

-- Called every simulation tick, after Bugs.step.
local statusAt = 0 -- when Director.tick next rebuilds the status line
local missionsAt = 0 -- and the battle map's missions
function Director.tick()
	if os.clock() >= missionsAt then
		missionsAt = os.clock() + 0.5
		syncMissions() -- idle too, so a battle that ended leaves none behind
	end
	if not opts then
		stashPart.Color = stashColor
		return
	end
	if Bugs.openBattle then
		if not ending and Clash.running() and os.clock() >= statusAt then
			statusAt=os.clock()+.5
			status.Value=Clash.status(ReplicatedStorage:GetAttribute("BattlePlace") or "Outskirts")
		elseif not ending and Incursion.running() and os.clock() >= statusAt then
			statusAt = os.clock() + 0.5
			status.Value = Incursion.status()
		end
		return
	end
	Missions.tick(onslaught) -- the Onslaught match's arrows
	if stashHp <= 0 and not ending and carnage then
		endCarnage(carnage.sides[1]) -- the Telhi can't fight on without their food
	elseif stashHp <= 0 and not ending then
		ending = true
		if opts.targetWaves then
			finish(false)
			return
		end
		endObjective()
		status.Value = string.format("%s You held out for %d waves.", if Bugs.fort then "The fortress has fallen!" else "The stash has been eaten!", math.max(0, wave - 1))
		local o, r = opts, round
		task.delay(8, function()
			if round == r then
				Bugs.clear()
				Director.start(o)
			end
		end)
	end
	stashPart.Color = stashColor:Lerp(Color3.new(0.2, 0.15, 0.1), 1 - stashHp / stashMax)

	-- The status line counts every bug (Bugs.count walks every block's members): twice a second is plenty for text.
	if not ending and os.clock() >= statusAt then
		statusAt = os.clock() + 0.5
		local label = opts.label or ReplicatedStorage:GetAttribute("CityName") or "Outskirts" -- lobby battles have no city
		if not carnage and not Clash.running() then -- (those two name the sides in their scores)
			label = string.format("%s  |  %s vs %s", label, Sides.ours.name, Sides.theirs.name)
		end
		if war then
			status.Value = onslaughtStatus(label)
			return
		end
		if carnage then
			status.Value = carnageStatus(label)
			return
		end
		status.Value = "Preparing battlefield"
	end
end

return Director
