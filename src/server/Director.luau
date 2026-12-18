-- Wave director: sends waves at the food stash and tracks its HP.
-- Onslaught (lobby and city servers, no opts.targetWaves): a siege (Config.War). The attackers march from 3 camps,
-- call each wave back once it's spent, and come back bigger and more elite; the defenders' creeps come from a pool
-- that refills every wave, objectives at the POIs earn supplies, and supplies buy upgrades between waves. Hold every
-- wave to win; lose the stash and you lose. Either way it starts over, with the next of Config.Onslaught.battles:
-- the siege or Carnage (Config.Carnage), two 100,000-strong armies fighting until one side retreats.
-- Finite (campaign battles, opts.targetWaves): clear that many waves to win; lose the stash and you lose. Calls opts.onEnd(won).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Rules = require(ReplicatedStorage.Shared.Rules)
local Bugs = require(script.Parent.Bugs)
local Field = require(script.Parent.Field)
local Armory = require(script.Parent.Armory)

local Director = {}

local W = Config.Waves
local WAR = Config.War
local ALLY = Config.AllyFaction
local rng = Random.new()
local round, wave = 0, 0 -- a new start/stop bumps `round`, so loops from older rounds stop
local stashMax = Config.Stash.hp -- Fortify raises it during a siege
local stashHp = stashMax
local opts = nil -- nil while idle
-- Not in a part, so it has no position and the whole map hears it; played on the server, so every client does.
local horn = Instance.new("Sound")
horn.Name = "WaveHorn"
horn.SoundId = "rbxassetid://98178763992442" -- war_horn_wave_start
horn.Volume = 0.8
horn.Parent = workspace
local ending = false
local stashPart: BasePart, stashColor: Color3, status: StringValue
-- The siege while Onslaught runs, else nil:
-- { phase = "attack" | "retreat" | "break", deployed, spawned, reserve, defMax, supplies, breakEnd, obj }
local war = nil
local carnage = nil -- the Carnage battle while one runs (see runCarnage)
local camps, pois = {}, {} -- world positions; POI markers (parts)
local markers: Folder

Bugs.onStashHit = function(damage)
	stashHp = math.max(0, stashHp - damage)
end

local function marker(name: string, pos: Vector3, size: Vector3, color: Color3, turn: number): BasePart
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	p.Size, p.Color = size, color
	p.CFrame = CFrame.new(pos + Vector3.new(0, size.Y / 2, 0)) * CFrame.Angles(0, turn, 0)
	p.Parent = markers
	return p
end

local POI_GREEN, POI_LIT = Color3.fromRGB(40, 200, 90), Color3.fromRGB(250, 210, 50)

-- Clients read these to show the upgrade panel (Hero.client.luau).
local function syncAttributes()
	ReplicatedStorage:SetAttribute("Supplies", if war then war.supplies else nil)
	ReplicatedStorage:SetAttribute("UpgradeOpen", war ~= nil and war.phase == "break")
end

function Director.init(part: BasePart, statusValue: StringValue)
	stashPart, stashColor, status = part, part.Color, statusValue
	markers = Instance.new("Folder")
	markers.Name = "Siege" -- only in workspace while a siege runs
	local s = (Bugs.stash :: any).pos
	for _, c in WAR.camps do
		table.insert(camps, s + c)
		marker("Camp", s + c, Vector3.new(24, 4, 14), Config.Flags.enemy, 0)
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
					stashMax += u.stashHp
					stashHp = stashMax
				end
				syncAttributes()
				return
			end
		end
	end)
end

local function endObjective()
	if war and war.obj then
		pois[war.obj.i].Color, pois[war.obj.i].Material = POI_GREEN, Enum.Material.Plastic
		if war.obj.part then
			war.obj.part:Destroy() -- e.g. the food cache
		end
		war.obj = nil
	end
	Bugs.objective = nil
end

function Director.stop()
	round += 1
	opts = nil
	endObjective()
	war = nil
	carnage = nil
	Field.clear()
	Bugs.front = nil
	markers.Parent = nil
	syncAttributes()
end

-- Creeps that take the field in a siege come out of the defenders' pool. False when it's empty.
function Director.takeCreep(): boolean
	if not war then
		return true
	end
	if war.reserve <= 0 then
		return false
	end
	war.reserve -= 1
	return true
end

local function finish(won: boolean)
	local o = opts
	Director.stop()
	status.Value = if won then "Victory! The Swarm is driven out." else "Defeat. The stash has been eaten."
	task.delay(4, function() -- let players read the result
		Bugs.clear()
		o.onEnd(won)
	end)
end

local function runRound(myRound: number, o)
	task.wait(W.firstDelay)
	while round == myRound do
		wave += 1
		horn:Play()
		local n = Rules.waveSize(wave, #Players:GetPlayers() + #Bugs.aiHeroes, W)
		-- Spawn in bursts so even a wave of thousands is all on the field within ~W.spawnTime seconds.
		local perBurst = math.max(1, math.ceil(n * 0.15 / W.spawnTime))
		for i = 1, n do
			if round ~= myRound then
				return
			end
			local e = Rules.pick(Config.Enemies, wave, rng:NextNumber())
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
		task.wait(W.breakTime)
	end
end

local function flatDist2(a: Vector3, b: Vector3): number
	local dx, dz = a.X - b.X, a.Z - b.Z
	return dx * dx + dz * dz
end

-- Objectives handed out at the POIs during a wave (Config.War.objective). Each kind: start(obj) (optional) sets it
-- up, step(obj, dt) returns true once it's done, text(obj) for the status line. obj.part, if set, is removed when
-- the objective ends.
local function dropFood(obj, at: Vector3)
	local weld = obj.part:FindFirstChild("Carry")
	if weld then
		weld:Destroy()
	end
	obj.part.Anchored = true
	obj.part.CFrame = CFrame.new(at.X, 1.5, at.Z)
	obj.carrier = nil
end

local KINDS = {
	food = {
		start = function(obj)
			local p = Instance.new("Part")
			p.Name = "FoodCache"
			p.Shape = Enum.PartType.Ball
			p.Size = Vector3.new(3, 3, 3)
			p.Color = Color3.fromRGB(200, 150, 60)
			p.Material = Enum.Material.Neon
			p.CanCollide, p.CanQuery, p.CanTouch, p.Massless = false, false, false, true
			p.Parent = markers
			obj.part = p
			dropFood(obj, pois[obj.i].Position)
		end,
		text = function(obj)
			return if obj.carrier then "Bring the food to the stash" else "Fetch the food cache at the marked point"
		end,
		step = function(obj): boolean
			local heroes = Bugs.heroes() -- living heroes only
			if obj.carrier then
				for _, h in heroes do
					if h.owner == obj.carrier then
						obj.at = h.root.Position
						local stash = Bugs.stash :: any
						return flatDist2(h.root.Position, stash.pos) < (stash.radius + WAR.objective.pickup) ^ 2
					end
				end
				dropFood(obj, obj.at) -- the carrier fell (or left): drop it where they were last seen
			end
			for _, h in heroes do
				if flatDist2(h.root.Position, obj.part.Position) < WAR.objective.pickup ^ 2 then
					-- Carried over the hero's head, welded so it moves smoothly with them.
					obj.carrier, obj.at = h.owner, h.root.Position
					obj.part.Anchored = false
					obj.part.CFrame = h.root.CFrame * CFrame.new(0, 5, 0)
					local weld = Instance.new("WeldConstraint")
					weld.Name = "Carry"
					weld.Part0, weld.Part1 = h.root, obj.part
					weld.Parent = obj.part
					break
				end
			end
			return false
		end,
	},
	hold = {
		text = function(obj)
			return string.format("Hold the marked point (%d / %ds)", math.floor(obj.held),WAR.objective.hold)
		end,
		-- A hero at the point and no attacker there: the clock runs.
		step = function(obj, dt): boolean
			local at, r2 = pois[obj.i].Position, WAR.objective.radius ^ 2
			local hero = false
			for _, h in Bugs.heroes() do
				if flatDist2(h.root.Position, at) < r2 then
					hero = true
					break
				end
			end
			if not hero then
				return false
			end
			for _, b in Bugs.list do
				if b.faction == "Enemy" and b.hp > 0 and flatDist2(Bugs.posOf(b), at) < r2 then
					return false
				end
			end
			obj.held += dt
			return obj.held >= WAR.objective.hold
		end,
	},
}

local KIND_IDS = {}
for id in WAR.objective.kinds do
	assert(KINDS[id], "Config.War.objective.kinds names an objective Director.luau doesn't have: " .. id)
	table.insert(KIND_IDS, id)
end

local function stepObjective(now: number, dt: number)
	local obj = war.obj
	if not obj then
		if now >= war.nextObj then
			local i = rng:NextInteger(1, #pois)
			local id = KIND_IDS[rng:NextInteger(1, #KIND_IDS)]
			obj = { i = i, id = id, kind = KINDS[id], ends = now + WAR.objective.kinds[id].last, held = 0 }
			war.obj = obj
			Bugs.objective = pois[i].Position -- generals fight over it (Tactics.luau)
			pois[i].Color, pois[i].Material = POI_LIT, Enum.Material.Neon
			if obj.kind.start then
				obj.kind.start(obj)
			end
		end
		return
	end
	if obj.kind.step(obj, dt) then
		war.supplies += WAR.objective.kinds[obj.id].reward
		syncAttributes()
	elseif now < obj.ends then
		return
	end
	endObjective()
	war.nextObj = now + WAR.objective.every
end

-- Each camp's army for this wave: a general behind the camp and a line of WAR.campFiles blocks marching on the stash.
local function raiseCamps()
	Field.clear()
	war.armies = {}
	local stash = (Bugs.stash :: any).pos
	for _, camp in camps do
		local f = Vector3.new(stash.X - camp.X, 0, stash.Z - camp.Z).Unit
		local cmd = table.clone(Config.General)
		cmd.hp, cmd.speed = WAR.commanderHp, Config.Field.generalSpeed
		local general = Bugs.spawn("Enemy", cmd, camp - f * Config.Field.generalBack)
		table.insert(war.armies, Field.army("Enemy", general, f.X, f.Z, { { at = camp, goal = stash, files = WAR.campFiles } }))
	end
end

-- Spawns n attackers at random camps whose general still stands, spread out so they don't stack; each joins its
-- camp's blocks (stash-only bugs just run for the stash).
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
		local a, r = rng:NextNumber(0, 2 * math.pi), rng:NextNumber(0, 18)
		local b = Bugs.spawn("Enemy", Rules.pick(Config.Enemies, wave, rng:NextNumber()), camps[i] + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r))
		if not b.stats.stashOnly then
			Field.enlist(war.armies[i], 1, b)
		end
	end
	war.spawned += n
end

-- A camp whose general fell routs. True once every camp has.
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

local function runSiege(myRound: number)
	war.phase = "break"
	war.breakEnd = os.clock() + WAR.firstDelay
	syncAttributes()
	task.wait(WAR.firstDelay)
	for w = 1, WAR.waves do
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
		war.nextObj = os.clock() + WAR.objective.every
		syncAttributes()
		local started = os.clock()
		while round == myRound do
			local alive = Bugs.count("Enemy")
			local n = math.max(0, math.min(WAR.burst, WAR.fieldCap - alive, war.deployed - war.spawned))
			if n > 0 then
				deploy(n)
			end
			stepObjective(os.clock(), WAR.spawnEvery)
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
		if w == WAR.waves then
			ending = true
			status.Value = string.format("Victory! You held all %d waves. The siege is broken.", WAR.waves)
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
local SWARM_POOL, TELHI_POOL = {}, {}
for _, e in Config.Enemies do
	if not e.stashOnly then -- stash-only bugs would just march past everything
		table.insert(SWARM_POOL, e)
	end
	if e.ally then
		table.insert(TELHI_POOL, e)
	end
end

local function newSide(faction: string, name: string, pool, line: number, toward: number, back: number)
	local s = (Bugs.stash :: any).pos
	local perWing = math.ceil(CAR.armySize / (#CAR.armies * 3))
	local side = { faction = faction, name = name, pool = pool, left = CAR.armySize, armies = {} }
	local fz = math.sign(toward - line)
	for _, x in CAR.armies do
		local cmd = table.clone(Config.General)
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
		then "Defeat. The Telhi army sounds the retreat. The Swarm holds the field."
		else "Victory! The Swarm breaks and flees. The field is ours."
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
							local b = Bugs.spawn(side.faction, Rules.pick(side.pool, CAR.tier, rng:NextNumber()), w.at + Vector3.new(math.cos(ang) * r, 0, math.sin(ang) * r))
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
	return string.format("%s  |  stash %d / %d", head, math.ceil(stashHp), stashMax)
end

-- opts: { label: string?, targetWaves: number?, onEnd: ((won: boolean) -> ())? }
local battleIndex = 0 -- Onslaught takes turns at Config.Onslaught.battles
function Director.start(o)
	Armory.reset() -- a new match: armory upgrades and Coin last one match
	round += 1
	wave = 0
	stashMax = Config.Stash.hp
	stashHp = stashMax
	ending = false
	opts = o
	carnage, Bugs.front = nil, nil
	Field.clear() -- before newSide raises Carnage's armies
	endObjective()
	if o.targetWaves then
		war = nil
		markers.Parent = nil
		task.spawn(runRound, round, o)
		syncAttributes()
		return
	end
	local battles = Config.Onslaught.battles
	battleIndex = battleIndex % #battles + 1
	if battles[battleIndex] == "Carnage" then
		war = nil
		markers.Parent = nil
		local s = CAR.swarmLine - CAR.telhiLine
		carnage = { phase = "muster", startAt = 0, sides = {
			newSide(ALLY, "Telhi", TELHI_POOL, CAR.telhiLine, CAR.swarmLine, CAR.back * math.sign(-s)),
			newSide("Enemy", "Swarm", SWARM_POOL, CAR.swarmLine, CAR.telhiLine, CAR.back * math.sign(s)),
		} }
		-- shortcut: one front for every AI hero (the field's center); give each AI an army to fight with if they bunch up.
		Bugs.front = (Bugs.stash :: any).pos + Vector3.new(0, 0, (CAR.telhiLine + CAR.swarmLine) / 2)
		task.spawn(runCarnage, round)
	else
		war = { phase = "break", deployed = 0, spawned = 0, reserve = WAR.defenders, defMax = WAR.defenders, supplies = 0, nextObj = 0 }
		markers.Parent = workspace
		task.spawn(runSiege, round)
	end
	syncAttributes()
end

function Director.wave(): number
	return wave
end

function Director.running(): boolean
	return opts ~= nil
end

local function siegeStatus(label: string): string
	local stash = string.format("stash %d / %d", math.ceil(stashHp), stashMax) -- %d rejects fractional numbers
	local defenders = Bugs.count(ALLY) + war.reserve
	local head = string.format("%s  |  Wave %d / %d", label, wave, WAR.waves)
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
	local line = string.format("%s  |  attackers %d / %d  |  defenders %d  |  %s", head, left, war.deployed, defenders, stash)
	if war.obj then
		line ..= string.format("  |  %s, %ds left", war.obj.kind.text(war.obj), math.ceil(war.obj.ends - os.clock()))
	end
	return line
end

-- Called every simulation tick, after Bugs.step.
function Director.tick()
	if not opts then
		stashPart.Color = stashColor
		return
	end
	if stashHp <= 0 and not ending and carnage then
		endCarnage(carnage.sides[1]) -- the Telhi can't fight on without their food
	elseif stashHp <= 0 and not ending then
		ending = true
		if opts.targetWaves then
			finish(false)
			return
		end
		endObjective()
		status.Value = string.format("The stash has been eaten! You held out for %d waves.", math.max(0, wave - 1))
		local o, r = opts, round
		task.delay(8, function()
			if round == r then
				Bugs.clear()
				Director.start(o)
			end
		end)
	end
	stashPart.Color = stashColor:Lerp(Color3.new(0.2, 0.15, 0.1), 1 - stashHp / stashMax)

	if not ending then
		local label = opts.label or ReplicatedStorage:GetAttribute("CityName") or "Outskirts" -- lobby battles have no city
		if war then
			status.Value = siegeStatus(label)
			return
		end
		if carnage then
			status.Value = carnageStatus(label)
			return
		end
		status.Value = string.format(
			"%s  |  Wave %d / %d  |  enemies %d  |  stash %d / %d",
			label,
			wave,
			opts.targetWaves,
			Bugs.count("Enemy"),
			math.ceil(stashHp),
			stashMax
		)
	end
end

return Director
