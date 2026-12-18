-- Telhi Onslaught prototype: heroes and their creeps defend the food stash from a 10-wave siege.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

require(script.Parent.Session) -- first, so CharacterAutoLoads is off before anyone joins
local General = require(script.Parent.General)
local Wing = require(script.Parent.Wing)
local AiHeroes = require(script.Parent.AiHeroes)
local Config = require(ReplicatedStorage.Shared.Config)
local Rules = require(ReplicatedStorage.Shared.Rules)
local PoseSwing = require(ReplicatedStorage.Shared.PoseSwing)
local World = require(script.Parent.World)
local Bugs = require(script.Parent.Bugs)
local HeroBody = require(script.Parent.HeroBody)
local ProvingGrounds = require(script.Parent.ProvingGrounds)
local Director = require(script.Parent.Director)
local Cities = require(script.Parent.Cities)
local Campaign = require(script.Parent.Campaign)
local Abilities = require(script.Parent.Abilities)
local Armory = require(script.Parent.Armory)
local CampaignRules = require(ReplicatedStorage.Shared.CampaignRules)

Rules.selfTest()
CampaignRules.selfTest()
require(ReplicatedStorage.Shared.BugNet).selfTest()
require(script.Parent.Stress)
require(script.Parent.Blocks) -- the band plan's server side: bands, the live cap, numbers' fights, regiments
if Cities.isReserved then
	Cities.waitKind() -- a city server plays its own city's maps, so it waits for the first arrival to say which city
end
local stashPart = World.build(ReplicatedStorage:GetAttribute("CityId"))
Bugs.stash = { pos = Vector3.new(stashPart.Position.X, 0, stashPart.Position.Z), radius = Config.Stash.radius }

local remote = require(script.Parent.Remote)
local strike, order, command = remote("Strike"), remote("Order"), remote("Command")
local status = Instance.new("StringValue")
status.Name = "Status"
status.Parent = ReplicatedStorage

local function rootAndHum(plr: Player)
	local char = plr.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if hum and root and hum.Health > 0 then
		return root :: BasePart, hum
	end
	return nil, nil
end

-- Hero basic attack: a frontal sweep from root, or for a ranged hero a shot at `aim` (straight ahead without one).
-- owner (a Player or an AI hero) keys a gun's clip. plr (optional) sees damage numbers in Proving Grounds. AI heroes
-- use it too.
local REACH_UP = 3 -- studs above or below a hero's weapon (or past its root's height) a bug can still be struck
local function heroStrike(owner: any, root: BasePart, hero, aim: Vector3?, plr: Player?)
	if hero.gun then
		Abilities.shoot(owner, root, hero, aim or root.Position + root.CFrame.LookVector * hero.gun.range)
		return
	end
	HeroBody.swing(root.Parent :: Model)
	Bugs.awaken(root.Position.X, root.Position.Z, 30) -- block members kept as numbers here become bugs it can hit
	local h = Config.Hero
	local showHits = plr and plr:GetAttribute("Mode") == "ProvingGrounds" -- damage numbers only where players test heroes
	local model = (root.Parent :: Model):FindFirstChild("HeroBody")
	local weapon = model and model:FindFirstChild("Weapon", true) :: BasePart?
	if hero.poses and model and weapon then
		-- Keyframed swing (Kett): the weapon itself is the hitbox. From mid to finish, a few times, it's placed as
		-- the swing has it (PoseSwing, the same poses every client plays) and hits each bug within reach of its
		-- length, once a swing.
		local body = model:FindFirstChild("Body") :: BasePart
		local row: PoseSwing.Row? = nil
		for _, r in PoseSwing.rows(hero.poses, model:GetScale()) do
			if r.name == "Weapon" then
				row = r
			end
		end
		assert(row, "hero poses have no Weapon part: " .. hero.id)
		local half, reach = weapon.Size.X / 2, math.min(weapon.Size.Y, weapon.Size.Z) / 2 -- along its length (X); its thickness
		local struck = {}
		local SAMPLES = 4
		for k = 0, SAMPLES - 1 do
			local at = hero.poses.mid + (hero.poses.finish - hero.poses.mid) * k / (SAMPLES - 1)
			task.delay(at, function()
				if not body.Parent then
					return
				end
				local cf = body.CFrame * PoseSwing.at(row, at, hero.poses, row.idle)
				local a, b = cf * Vector3.new(-half, 0, 0), cf * Vector3.new(half, 0, 0)
				local hits = 0
				for _, bug in Bugs.list do
					if bug.hp > 0 and bug.faction ~= Config.AllyFaction and not struck[bug] then
						local size = bug.size
						local p = Bugs.posOf(bug)
						-- and within REACH_UP studs of the blade's height: a bug high on a wall is out of reach (mobility plan section 6)
						local gap = math.max(0, math.min(a.Y, b.Y) - p.Y, p.Y - math.max(a.Y, b.Y))
						if gap <= REACH_UP and PoseSwing.flatDistance(p, a, b) <= reach + math.max(size.X, size.Z) / 2 then
							struck[bug] = true
							hits += 1
							local dealt = Bugs.hit(bug, hero.damage, hero.ap, root.Position, hero.heft)
							if showHits then
								ProvingGrounds.hitFx:FireClient(plr :: Player, Bugs.posOf(bug), dealt)
							end
						end
					end
				end
				Abilities.landed(owner, root, hits)
			end)
		end
		return
	end
	local hits = 0
	local struck = {}
	for _, b in Bugs.list do
		if b.hp > 0 and b.faction ~= Config.AllyFaction then
			-- in the hero's own frame, so a hero on a wall sweeps along it; height is reach too (mobility plan section 6)
			local d = root.CFrame:VectorToObjectSpace(Bugs.posOf(b) - root.Position)
			local flat = Vector3.new(d.X, 0, d.Z)
			if d.Y >= -(HeroBody.ROOT_Y + REACH_UP) and d.Y <= REACH_UP and flat.Magnitude <= h.range and (flat.Magnitude < 2 or flat.Unit:Dot(-Vector3.zAxis) > 0.3) then
				hits += 1
				struck[b] = Bugs.posOf(b)
				local dealt = Bugs.hit(b, hero.damage, hero.ap, root.Position, hero.heft)
				if showHits then
					ProvingGrounds.hitFx:FireClient(plr :: Player, Bugs.posOf(b), dealt)
				end
			end
		end
	end
	-- Brawler (Kleet): every enemy struck also hits those within splash studs of it.
	local splash = 0
	for _, p in hero.passives or {} do
		splash = p.splash or splash
	end
	if splash > 0 and next(struck) then
		for _, b in Bugs.list do
			if b.hp > 0 and b.faction ~= Config.AllyFaction and not struck[b] then
				local p = Bugs.posOf(b)
				for _, at in struck do
					if (p - at).Magnitude <= splash then
						hits += 1
						Bugs.hit(b, hero.damage, hero.ap, at, hero.heft)
						break
					end
				end
			end
		end
	end
	Abilities.landed(owner, root, hits)
end

-- Server checks cooldown, range and arc; the client only says "I swung", and for a ranged hero where it points.
local lastStrike: { [Player]: number } = {}
strike.OnServerEvent:Connect(function(plr, aim)
	local now = os.clock()
	local hero = Armory.hero(plr)
	if now - (lastStrike[plr] or 0) < (if hero.gun then hero.gun.rate else Config.Hero.cooldown) then
		return
	end
	lastStrike[plr] = now
	local root = rootAndHum(plr)
	if root then
		-- written this way so NaN and infinity fail too
		local ok = typeof(aim) == "Vector3" and aim == aim and (aim - root.Position).Magnitude < 1000
		heroStrike(plr, root, hero, if ok then aim else nil, plr)
	end
end)

local forming = {} -- owner -> its forming block (Platoons, below); declared here so the orders below see it

-- Strategic View may order anywhere within this of your hero or the stash.
local function inReach(plr: Player, pos: Vector3): boolean
	local root = rootAndHum(plr)
	-- written this way so NaN fails too
	return (root ~= nil and (pos - root.Position).Magnitude < 900) or (pos - Bugs.stash.pos).Magnitude < 900
end

-- Creep orders: "rally" sends your creeps to a spot to hold it, "follow" brings them back to you, and "flag"
-- (Strategic View's R) plants the rally flag that new platoons head to, leaving the creeps already out where they are.
-- A rally point shows as a flag, like the Ant Captain's.
local rallyOf: { [Player]: Vector3? } = {}
local flagOf: { [Player]: Model } = {}
order.OnServerEvent:Connect(function(plr, kind, pos)
	if kind == "follow" then
		rallyOf[plr] = nil
	elseif (kind == "rally" or kind == "flag") and typeof(pos) == "Vector3" then
		local root = rootAndHum(plr)
		if kind == "rally" and not (root and (pos - root.Position).Magnitude < 300) or not inReach(plr, pos) then
			return
		end
		rallyOf[plr] = Vector3.new(pos.X, 0, pos.Z)
	else
		return
	end
	if flagOf[plr] then
		flagOf[plr]:Destroy()
		flagOf[plr] = nil
	end
	local at = rallyOf[plr]
	if at then
		flagOf[plr] = Abilities.plantFlag(at, 0)
	end
	if kind ~= "flag" then
		Bugs.order(plr, at)
		Wing.order(plr, at) -- a royal army (the Ant King's): Rally overrides its general, Follow hands it back
	elseif forming[plr] then
		for _, m in forming[plr].members do
			m.rally, m.exact = at, false -- the platoon mustering now goes there too
		end
	end
end)

-- Strategic View: move the picked creeps (their snapshot ids) into a formation, `files` across a front line centred
-- on pos, facing (fx, fz), the ranks behind it (the same slots Strategic.client previews). kind: "move" (default),
-- "hold" (stand there, never chase), "patrol" (walk between there and where each is now), or "attack" (go for the
-- enemy block or bug `target`). They keep the order until the next one, rally or follow.
local SPACING = Config.Platoon.spacing
command.OnServerEvent:Connect(function(plr, ids, pos, opts)
	if typeof(ids) ~= "table" or typeof(pos) ~= "Vector3" or not inReach(plr, pos) then
		return
	end
	opts = if typeof(opts) == "table" then opts else {}
	local kind = opts.kind
	local foe = nil
	if kind == "attack" then
		local id = tonumber(opts.target)
		foe = id and (if opts.block then Bugs.blockById[id] else Bugs.byId[id])
		if not foe or foe.faction == Config.AllyFaction or foe.gone or (foe.hp and foe.hp <= 0) then
			return
		end
	end
	local fx, fz = tonumber(opts.fx) or 0, tonumber(opts.fz) or -1
	local len = math.sqrt(fx * fx + fz * fz)
	if not (len > 0.01 and len < 1e6) then -- NaN and infinity fail too
		fx, fz, len = 0, -1, 1
	end
	fx, fz = fx / len, fz / len
	local mine = {}
	for k, id in ids do
		local b = Bugs.byId[id]
		if b and b.owner == plr and b.hp > 0 then
			table.insert(mine, b)
		end
		if #mine >= 200 or k == 400 then -- k: don't walk a junk-padded list forever
			break
		end
	end
	local f = tonumber(opts.files)
	local files = math.min(if f and f >= 1 and f <= 400 then math.floor(f) else math.ceil(math.sqrt(#mine)), math.max(1, #mine))
	for k, b in mine do
		local right = ((k - 1) % files - (files - 1) / 2) * SPACING
		local back = ((k - 1) // files) * SPACING
		-- at the clicked height: a climber heads up a wall to a goal on its roof (Climb.step)
		b.rally = Vector3.new(pos.X - fz * right - fx * back, pos.Y, pos.Z + fx * right - fz * back)
		b.exact = true
		b.hold = kind == "hold" or nil
		b.patrol = if kind == "patrol" then Bugs.posOf(b) else nil -- the other end of its beat
		b.attackT = foe -- Field.target sends it after this
	end
end)

Players.PlayerRemoving:Connect(function(plr)
	Bugs.removeOwner(plr)
	if forming[plr] then
		forming[plr].forming = nil -- its creeps just died, so Bugs.step drops it
		forming[plr] = nil
	end
	lastStrike[plr] = nil
	rallyOf[plr] = nil
	if flagOf[plr] then
		flagOf[plr]:Destroy()
		flagOf[plr] = nil
	end
end)

-- Allied creep waves: every few seconds each living hero gets one more creep, up to what it commands, and the
-- stash's General gets max(2, ceil(heroes / 2)). Each is a random unit from the ally = true part of the enemy
-- roster, moving at creep speed so it keeps up with its hero.
local allyPool = {}
for _, e in Config.Enemies do
	if e.ally then
		local s = table.clone(e)
		s.minWave, s.speed, s.leash = 1, Config.Creep.speed, Config.Creep.leash
		table.insert(allyPool, s)
	end
end
assert(#allyPool > 0, "Config.Enemies needs at least one ally = true unit for creeps")
local meleePool, rangedPool = {}, {}
for _, s in allyPool do
	table.insert(if s.ranged then rangedPool else meleePool, s)
end
local rng = Random.new()

-- Platoons: a hero's stash creeps form a block by the stash (forming[owner]); once full it deploys to the hero, and
-- a player gets a card for it (a Configuration in their Platoons folder: Alive, Total, Order) while any are alive.
local PL = Config.Platoon
local cards = {} -- card -> its members
local cardCount = 0
local function platoonFolder(plr: Player)
	local f = Instance.new("Folder")
	f.Name = "Platoons"
	f.Parent = plr
end
Players.PlayerAdded:Connect(platoonFolder)
for _, plr in Players:GetPlayers() do
	platoonFolder(plr)
end
local function musterBlock(owner)
	local k = forming[owner]
	if k and not k.gone then
		return k
	end
	local a = rng:NextNumber(0, 2 * math.pi)
	local f = Vector3.new(math.cos(a), 0, math.sin(a))
	k = Bugs.newBlock(Config.AllyFaction, Bugs.stash.pos + f * (Config.Stash.radius + PL.muster), f.X, f.Z, true)
	forming[owner] = k
	return k
end
-- The living members' bug ids, comma-separated, so clicking the card can select them on the client.
local function livingIds(members): (number, string)
	local ids = {}
	for _, m in members do
		if m.hp > 0 then
			ids[#ids + 1] = m.id
		end
	end
	return #ids, table.concat(ids, ",")
end
local function deploy(owner, k)
	forming[owner] = nil
	k.forming = nil -- empty after this, so Bugs.step drops it
	local members = k.members
	for _, m in members do
		m.block = nil -- back to following its hero by slot
	end
	local folder = typeof(owner) == "Instance" and owner:FindFirstChild("Platoons")
	if folder then
		cardCount += 1
		local card = Instance.new("Configuration")
		card.Name = PL.name
		card:SetAttribute("Total", #members)
		card:SetAttribute("Alive", #members)
		card:SetAttribute("Order", cardCount)
		card:SetAttribute("Ids", select(2, livingIds(members)))
		card.Parent = folder
		cards[card] = members
	end
end
local function updateCards()
	for card, members in cards do
		local alive, ids = livingIds(members)
		if alive == 0 or not card.Parent then
			cards[card] = nil
			card:Destroy()
		else
			card:SetAttribute("Alive", alive)
			card:SetAttribute("Ids", ids)
		end
	end
end

-- limited: in a siege each creep comes out of the defenders' pool (Director.takeCreep).
-- platoon: muster them in the owner's platoon block instead of sending them straight out.
local function spawnCreeps(owner, n: number, cap: number, from: Vector3, rally: Vector3?, limited: boolean, platoon: boolean?)
	local used = Bugs.usedSlots(owner)
	local slot = 1
	for _ = 1, n do
		while used[slot] do
			slot += 1
		end
		if slot > cap or (limited and not Director.takeCreep()) then
			local k = platoon and forming[owner]
			if k and #k.members > 0 then
				deploy(owner, k) -- it can't fill up, so send out what it has
			end
			return
		end
		used[slot] = true
		local a = rng:NextNumber(0, 2 * math.pi)
		local edge = from + Vector3.new(math.cos(a), 0, math.sin(a)) * (Config.Stash.radius + 3)
		if not platoon then
			Bugs.spawn(Config.AllyFaction, Rules.pick(allyPool, 1, rng:NextNumber()), edge, owner, slot, rally)
			continue
		end
		local k = musterBlock(owner)
		local pool = if #k.members % 2 == 1 and #rangedPool > 0 then rangedPool else meleePool -- half melee, half ranged
		Bugs.join(k, Bugs.spawn(Config.AllyFaction, Rules.pick(pool, 1, rng:NextNumber()), edge, owner, slot, rally))
		if #k.members >= PL.size then
			deploy(owner, k)
		end
	end
end
task.spawn(function()
	while true do
		task.wait(Config.Creep.every)
		local inBattle = 0
		local heroes, living = Bugs.heroes(), {}
		for _, h in heroes do
			living[h.owner] = true
		end
		for owner, k in forming do -- an AI hero that left the match leaves an empty muster point behind
			if #k.members == 0 and not living[owner] then
				k.forming, forming[owner] = nil, nil
			end
		end
		for _, h in heroes do
			-- Creeps come from the stash, except in Proving Grounds, where it's too far away.
			local pg = h.mode == "ProvingGrounds"
			if not pg then
				inBattle += 1
			end
			if h.hero.army then
				-- A royal army (the Ant King's): his creeps join his wing, mustering on the stash's edge toward him.
				local from = if pg then h.root.Position else Bugs.stash.pos
				local d = Vector3.new(h.root.Position.X - from.X, 0, h.root.Position.Z - from.Z)
				local f = if d.Magnitude > 1 then d.Unit else Vector3.new(0, 0, -1)
				local edge = from + f * (if pg then 6 else Config.Stash.radius + 3)
				if pg or Director.takeCreep() then
					Wing.raise(h.owner, h.hero, Rules.pick(allyPool, 1, rng:NextNumber()), edge, edge + f * 10, f.X, f.Z)
				end
			else
				spawnCreeps(h.owner, 1, h.hero.command, if pg then h.root.Position else Bugs.stash.pos, rallyOf[h.owner], not pg, not pg)
			end
		end
		updateCards()
		if Director.running() then
			General.ensure()
			spawnCreeps(General.owner, math.max(2, math.ceil(inBattle / 2)), Config.General.cap, Bugs.stash.pos, Bugs.stash.pos, true)
		end
	end
end)

-- Lobby and city servers run endless Onslaught. Campaign servers start battles on demand (Campaign.luau).
Director.init(stashPart, status)
Campaign.init(status)
task.spawn(function()
	local kind = Cities.waitKind()
	if kind ~= "campaign" then
		Director.start({})
		AiHeroes.run(heroStrike) -- Onslaught (lobby and city): fill the empty hero seats with AI
		Armory.run(Director.wave, Director.running)
	end
end)

-- Fixed 10 Hz simulation tick.
local TICK = 0.1
local acc = 0

RunService.Heartbeat:Connect(function(dt)
	acc += dt
	if acc < TICK then
		return
	end
	local step = acc
	acc = 0
	Bugs.step(step, os.clock())
	HeroBody.falls(Bugs.heroes()) -- fall damage (mobility plan section 9)
	Director.tick()
end)
