-- Telhi Onslaught prototype: heroes and their creeps defend the food stash from a 10-wave onslaught.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Follow = require(script.Parent.Follow)
local Session = require(script.Parent.Session) -- first, so CharacterAutoLoads is off before anyone joins
local General = require(script.Parent.General)
local Wing = require(script.Parent.Wing)
local Turtles = require(script.Parent.Turtles)
local WarTurtle = require(script.Parent.WarTurtle)
local AiHeroes = require(script.Parent.AiHeroes)
local Config = require(ReplicatedStorage.Shared.Config)
local Rules = require(ReplicatedStorage.Shared.Rules)
local Sides = require(ReplicatedStorage.Shared.Sides)
local PoseSwing = require(ReplicatedStorage.Shared.PoseSwing)
local World = require(script.Parent.World)
local Structures = require(script.Parent.Structures)
local Nav = require(script.Parent.Nav)
local Bugs = require(script.Parent.Bugs)
local HeroBody = require(script.Parent.HeroBody)
local ProvingGrounds = require(script.Parent.ProvingGrounds)
local Director = require(script.Parent.Director)
local Cities = require(script.Parent.Cities)
local Campaign = require(script.Parent.Campaign)
local Abilities = require(script.Parent.Abilities)
local Armory = require(script.Parent.Armory)
local Warband = require(script.Parent.Warband)
local Arrival = require(script.Parent.Arrival)
local Arrivals = require(ReplicatedStorage.Shared.Arrival)
local CampaignRules = require(ReplicatedStorage.Shared.CampaignRules)
local Heroes = require(ReplicatedStorage.Shared.Heroes)
local Mace = require(ReplicatedStorage.Shared.Mace)
local Swings = require(ReplicatedStorage.Shared.Swings)
local Surfaces = require(ReplicatedStorage.Shared.Surfaces)
local MoundFloor = require(ReplicatedStorage.Shared.MoundFloor)

Rules.selfTest()
CampaignRules.selfTest()
require(ReplicatedStorage.Shared.Incursion).selfTest()
require(ReplicatedStorage.Shared.WorldWar).selfTest()
local TurtleRun = require(ReplicatedStorage.Shared.TurtleRun)
TurtleRun.selfTest()
require(ReplicatedStorage.Shared.BugNet).selfTest()
require(script.Parent.Stress)
require(script.Parent.MegaMap)
local MegaArmy = require(script.Parent.MegaArmy)
local Transport = require(script.Parent.Transport)
local Revelation = require(script.Parent.Revelation)
local BattleSound = require(script.Parent.BattleSound)
local Blocks = require(script.Parent.Blocks) -- the band plan's server side: bands, the live cap, numbers' fights, regiments
if Cities.isReserved then
	Cities.waitKind() -- a city server plays its own city's maps, so it waits for the first arrival to say which city
end
local stashPart = World.build(ReplicatedStorage:GetAttribute("CityId"))
Bugs.stash = { pos = Vector3.new(stashPart.Position.X, 0, stashPart.Position.Z), radius = Config.Stash.radius }
Structures.init(workspace:WaitForChild("Map")) -- the fortress, turrets, and what players build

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

-- Hero basic attack: a swing of the weapon it has out, hitting what that weapon reaches (Swings.luau), or for a ranged hero a shot at `aim` (straight ahead without one).
-- owner (a Player or an AI hero) keys a gun's clip. plr (optional) sees damage numbers in Proving Grounds. AI heroes
-- use it too.
local REACH_UP = 3 -- studs above or below a hero's weapon (or past its root's height) a bug can still be struck
local Defense=require(script.Parent.Defense)
require(script.Parent.Execute)

-- Splash (Kleet's Brawler, the Wide Swing upgrade): every enemy struck (enemy -> where it stood) also hits those near it.
-- Returns how many more.
local function spill(owner: any, root: BasePart, hero, struck: { [any]: Vector3 }, plr: Player?): number
	local splash = hero.splash or 0
	for _, p in hero.passives or {} do
		splash += p.splash or 0
	end
	if splash == 0 or not next(struck) then
		return 0
	end
	local hits, side = 0, Bugs.sideOf(owner)
	for _, b in Bugs.targets(owner) do
		if b.hp > 0 and b.faction ~= side and not struck[b] then
			local p = Bugs.posOf(b)
			for _, at in struck do
				if (p - at).Magnitude <= splash then
					hits += 1
					Defense.blow(root, Defense.mark(plr, b, Bugs.hit(b, hero.damage, hero.ap, at, hero.heft, hero.gore)))
					break
				end
			end
		end
	end
	return hits
end

local function heroStrike(owner: any, root: BasePart, hero, aim: Vector3?, plr: Player?)
	if Bugs.combatPaused then return end
	if hero.gun then
		Abilities.shoot(owner, root, hero, aim or root.Position + root.CFrame.LookVector * hero.gun.range)
		return
	end
	HeroBody.swing(root.Parent :: Model)
	Bugs.awaken(root.Position.X, root.Position.Z, 30) -- block members kept as numbers here become bugs it can hit
	local side = Bugs.sideOf(owner)
	local swing = Swings.list[hero.weapon]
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
		local half, reach = weapon.Size.X / 2, math.min(weapon.Size.Y, weapon.Size.Z) / 2 + swing.pad -- along its length (X); its thickness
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
				for _, bug in Bugs.targets(owner) do
					if bug.hp > 0 and bug.faction ~= side and not struck[bug] then
						local size = bug.size
						local p = Bugs.posOf(bug)
						-- and within REACH_UP studs of the blade's height: a bug high on a wall is out of reach (mobility plan section 6)
						local gap = math.max(0, math.min(a.Y, b.Y) - p.Y, p.Y - math.max(a.Y, b.Y))
						if gap <= REACH_UP and PoseSwing.flatDistance(p, a, b) <= reach + math.max(size.X, size.Z) / 2 then
							struck[bug] = p
							hits += 1
							if bug.training==plr and plr then plr:SetAttribute("DrillHits",bit32.bor(plr:GetAttribute("DrillHits"),1)) end
							local dealt = Defense.blow(root, Defense.strike(Bugs.hit,plr,bug, hero.damage, hero.ap, root.Position, hero.heft, hero.gore))
							if showHits then
								ProvingGrounds.hitFx:FireClient(plr :: Player, Bugs.posOf(bug), dealt)
							end
						end
					end
				end
				if k == SAMPLES - 1 then
					hits += spill(owner, root, hero, struck, plr) -- once the swing is through
				end
				Abilities.landed(owner, root, hits)
			end)
		end
		return
	end
	local from, air = root.Position, nil
	if hero.mace and model then
		-- What the mace strikes is thrown high, off to the side it's swung toward.
		local _, way = Mace.sweep((model:FindFirstChild("Body") :: BasePart):GetAttribute("Attack"))
		air = Mace.AIR
		task.wait(swing.hit)
		from = (root.CFrame * CFrame.new(way * 5, 0, 0)).Position
	else
		task.wait(swing.hit)
		from = root.Position
	end
	local hum = (root.Parent or workspace):FindFirstChildOfClass("Humanoid")
	if not hum or HeroBody.out(hum) or Bugs.combatPaused or Defense.disarmed(hum) then
		return -- it fell, or another blow of its was parried, before the swing connected
	end
	Bugs.awaken(root.Position.X, root.Position.Z, 30)
	local hits = 0
	local struck = {}
	local reach = Swings.reach(hero, root)
	for _, b in Bugs.targets(owner) do
		if b.hp > 0 and b.faction ~= side then
			-- in the hero's own frame, so a hero on a wall sweeps along it; height is reach too (mobility plan section 6)
			local d = root.CFrame:VectorToObjectSpace(Bugs.posOf(b) - root.Position)
			if d.Y >= -(HeroBody.ROOT_Y + REACH_UP) and d.Y <= REACH_UP and Swings.lands(swing, reach, root.Size.X, d, b.radius) then
				hits += 1
				struck[b] = Bugs.posOf(b)
				if b.training==plr and plr then plr:SetAttribute("DrillHits",bit32.bor(plr:GetAttribute("DrillHits"),1)) end
				local dealt = Defense.blow(root, Defense.strike(Bugs.hit,plr,b, hero.damage, hero.ap, from, hero.heft, hero.gore))
				if air then
					Bugs.knock(b, from, Rules.knockback(hero.heft, b.stats.mass), air)
				end
				if showHits then
					ProvingGrounds.hitFx:FireClient(plr :: Player, Bugs.posOf(b), dealt)
				end
			end
		end
	end
	hits += spill(owner, root, hero, struck, plr)
	Abilities.landed(owner, root, hits)
end

Abilities.strike = heroStrike

-- Server checks cooldown, range and arc; the client only says "I swung", and for a ranged hero where it points.
local lastStrike: { [Player]: number } = {}
strike.OnServerEvent:Connect(function(plr, aim)
	if Defense.stunned(plr) then return end
	local now = os.clock()
	local hero = Armory.hero(plr)
	local cooldown = if hero.gun then hero.gun.rate else Config.Hero.cooldown / (hero.haste or 1)
	local root, hum = rootAndHum(plr)
	if now - (lastStrike[plr] or 0) < cooldown or (hum and not hero.gun and Defense.disarmed(hum)) then
		return
	end
	-- A gun's shots are timed from when the last was due, up to 0.1 s back: one the network brings late doesn't cost the next its turn.
	lastStrike[plr] = if hero.gun then math.max((lastStrike[plr] or 0) + cooldown, now - 0.1) else now
	Armory.swinging[plr] = if hero.gun then nil else now + cooldown
	if root then
		-- written this way so NaN and infinity fail too
		local ok = typeof(aim) == "Vector3" and aim == aim and (aim - root.Position).Magnitude < 1000
		if plr:GetAttribute("Mode")=="Tutorial" and require(script.Parent.Drill).strike(plr,root,if typeof(aim)=="Vector3" and (aim-root.Position).Magnitude<1100 then aim else nil) then return end
		heroStrike(plr, root, hero, if ok then aim else nil, plr)
	end
end)

local cards = {} -- server-owned platoon membership, indexed by card
local forming = {} -- owner -> its forming block (Platoons, below); declared here so the orders below see it

-- Strategic View may order anywhere within this of your hero or the stash; in a Revelation, anywhere on the map.
local function inReach(plr: Player, pos: Vector3): boolean
	local root = rootAndHum(plr)
	-- written this way so NaN fails too
	return (root ~= nil and (pos - root.Position).Magnitude < (if plr:GetAttribute("Revelation") then 30000 else 900)) or (pos - Bugs.stash.pos).Magnitude < 900
end

-- Creep orders: "rally" sends your creeps to a spot to hold it, "follow" brings them back to you, and "flag"
-- (Strategic View's G) plants the rally flag that new platoons head to, leaving the creeps already out where they are.
-- A rally point shows as a flag, the banner bearers', on whatever was pointed at: a wall, a roof, a ceiling (`normal` is that
-- surface's; none: the ground there).
-- shortcut: the creeps still gather on the ground under it; give b.rally its height once formations fit on roofs.
-- "formation" (Strategic View's plate) sets how they follow you: pos is your place in them (Follow.places), files how many
-- stand across (0: as many as suits their number).
local TAKE = 300 -- studs from a hero that a block he takes command of may be
local wingOrder = require(script.Parent.Remote)("WingOrder")
local rallyOf: { [Player]: Vector3? } = {}
local flagOf: { [Player]: Model } = {}
order.OnServerEvent:Connect(function(plr, kind, pos, files)
	local spot, normal = nil :: Vector3?, nil :: Vector3?
	if kind == "formation" then
		if typeof(pos) == "string" and Follow.places[pos] and typeof(files) == "number" and files >= 0 and files <= 100 then -- (NaN fails too)
			plr:SetAttribute("FollowPlace", pos)
			plr:SetAttribute("FollowFiles", math.floor(files))
		end
		return
	elseif kind == "block" then -- a Revelation's: command of the nearest block that no player has (the G menu)
		local side, root = plr:GetAttribute("Revelation"), rootAndHum(plr)
		if side and root then
			local k = MegaArmy.take(side, root.Position, TAKE)
			if k then
				Wing.adopt(plr, k)
				Wing.hold(k)
			end
			wingOrder:FireClient(plr, if k then "THE BLOCK IS YOURS. ` OPENS STRATEGIC VIEW: IT HAS A CARD THERE" else "NO FREE BLOCK NEAR YOU")
		end
		return
	elseif kind == "follow" then
		rallyOf[plr] = nil
	elseif (kind == "rally" or kind == "flag") and typeof(pos) == "Vector3" then
		local root = rootAndHum(plr)
		if kind == "rally" and not (root and (pos - root.Position).Magnitude < 300) or not inReach(plr, pos) then
			return
		end
		rallyOf[plr] = Vector3.new(pos.X, 0, pos.Z)
		if typeof(files) == "Vector3" and math.abs(files.Magnitude - 1) < 0.01 then -- (NaN fails too)
			spot, normal = pos, files
		end
	else
		return
	end
	if flagOf[plr] then
		flagOf[plr]:Destroy()
		flagOf[plr] = nil
	end
	local at = rallyOf[plr]
	if at then
		flagOf[plr] = Abilities.plantFlag(spot or Vector3.new(at.X, Surfaces.ground(at.X, at.Z), at.Z), 0, normal)
	end
	Wing.flag(plr, at)
	if kind ~= "flag" then
		Bugs.order(plr, at)
		local root = rootAndHum(plr)
		local to = at or root and root.Position
		if to then
			local troops = {}
			for _, b in Bugs.list do
				if b.owner == plr then
					table.insert(troops, b)
				end
			end
			local royal = Wing.armies[plr]
			for _, k in if royal then royal.blocks else {} do
				table.move(k.members, 1, #k.members, #troops + 1, troops)
			end
			BattleSound.marchOff(troops, to, true)
		end
		Wing.order(plr, at) -- a royal army (the Ant King's): Rally overrides its general, Follow hands it back; an escort goes there, or back to its hero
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
-- unit: instead of creeps by id, one of the player's blocks, or a king's big or huge one (its card's Unit, Wing.luau), `files` blocks across.
local SPACING = Config.Platoon.spacing
local bears = require(ReplicatedStorage.Shared.BugNet).bears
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
		if not foe or foe.faction == Bugs.sideOf(plr) or foe.gone or (foe.hp and foe.hp <= 0) then
			return
		end
	end
	local fx, fz = tonumber(opts.fx) or 0, tonumber(opts.fz) or -1
	local len = math.sqrt(fx * fx + fz * fz)
	if not (len > 0.01 and len < 1e6) then -- NaN and infinity fail too
		fx, fz, len = 0, -1, 1
	end
	fx, fz = fx / len, fz / len
	if opts.unit ~= nil then
		Wing.command(plr, opts.unit, { pos = Vector3.new(pos.X, 0, pos.Z), fx = fx, fz = fz, foe = foe, patrol = kind == "patrol" }, tonumber(opts.files))
		return
	end
	local mine = {}
	if opts.platoon then
		local entry = cards[opts.platoon]
		if not entry or opts.platoon.Parent ~= plr:FindFirstChild("Platoons") then return end
		entry.ordered = true
		for _, b in entry.members do
			if b.owner == plr and b.hp > 0 then table.insert(mine, b) end
		end
	else
		for k, id in ids do
			local b = Bugs.byId[id]
			if b and b.owner == plr and b.hp > 0 then
				table.insert(mine, b)
			end
			if #mine >= Config.Field.huge or k == Config.Field.huge * 2 then -- k: don't walk a junk-padded list forever
				break
			end
		end
	end
	if #mine == 0 then return end
	BattleSound.marchOff(mine, pos)
	local f = tonumber(opts.files)
	local files = math.min(if f and f >= 1 and f <= 400 then math.floor(f) else math.ceil(math.sqrt(#mine)), math.max(1, #mine))
	local bearers, rows = {}, math.ceil(#mine / files)
	for _, b in mine do
		if bears[b.kind] then
			table.insert(bearers, b)
		end
	end
	for j, b in bearers do -- flagbearers down the middle of the formation: one is at its centre
		local from = table.find(mine, b) :: number
		local to = math.min(math.floor((j - 0.5) / #bearers * rows) * files + math.ceil(files / 2), #mine)
		mine[from], mine[to] = mine[to], b
	end
	for k, b in mine do
		local right = ((k - 1) % files - (files - 1) / 2) * SPACING
		local back = ((k - 1) // files) * SPACING
		-- at the clicked height: a climber heads up a wall to a goal on its roof (Climb.step)
		b.rally = Surfaces.over(Vector3.new(pos.X - fz * right - fx * back, 0, pos.Z + fx * right - fz * back), pos)
		b.exact = true
		b.hold = kind == "hold" or nil
		b.patrol = if kind == "patrol" then Bugs.posOf(b) else nil -- the other end of its beat
		b.attackT = foe -- Field.target sends it after this
	end
end)

Players.PlayerRemoving:Connect(function(plr)
	Wing.release(plr, MegaArmy.rejoin)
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

-- Creeps: war turtles (Turtles.luau) bring them for the heroes, up to what each commands, and for the stash's General.
-- Each is a random unit of the defending faction's (Sides.luau), moving at creep speed so it keeps up with its
-- hero. A player's equipped warband (Warband.luau) takes the place of as many of theirs.
-- all: the whole faction's; melee, ranged: its two halves; baby: the General's, once the armory's baby war turtles are
-- bought: all and the Baby War Turtle, last.
local babyTurtle = nil
for _, e in Config.Enemies do
	if e.name == "Baby War Turtle" then
		babyTurtle = table.clone(e)
		babyTurtle.minWave = 1
	end
end
assert(babyTurtle, "Config.Enemies needs a Baby War Turtle")
local poolsOf = {} -- faction id -> its pools
local function creepPools(house: string?) -- house: whose, if not the ones we defend with
	local id = house or Sides.ours.id
	local p = poolsOf[id]
	if not p then
		p = { all = {}, melee = {}, ranged = {}, baby = {} }
		for _, e in Sides.byId[id].line do
			local s = table.clone(e)
			s.minWave = 1
			if not s.flight then -- (a dragonfly flies its own way)
				s.speed, s.leash = Config.Creep.speed, Config.Creep.leash
			end
			table.insert(p.all, s)
			table.insert(p.baby, s)
			if s.per then -- either half may be the one that's asked when it's due (Sides.pick)
				table.insert(p.melee, s)
				table.insert(p.ranged, s)
			else
				table.insert(if s.ranged then p.ranged else p.melee, s)
			end
		end
		table.insert(p.baby, babyTurtle)
		poolsOf[id] = p
	end
	return p
end
local rng = Random.new()

-- Platoons: a hero's creeps off a turtle form a block by the stash (forming[owner]); once full it deploys to the hero, and
-- a player gets a card for it (a Configuration in their Platoons folder: Alive, Total, Order) while any are alive.
local PL = Config.Platoon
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
local function musterSpot(): (Vector3, Vector3) -- the spot, and which way out from the stash it is
	local s, f, at = Bugs.stash.pos, nil, nil
	for _ = 1, 8 do -- any side of the stash but through a wall (the fortress's)
		local a = rng:NextNumber(0, 2 * math.pi)
		f = Vector3.new(math.cos(a), 0, math.sin(a))
		at = s + f * (Config.Stash.radius + PL.muster)
		if Nav.clear(s.X, s.Z, at.X, at.Z) then
			break
		end
	end
	return at, f
end
local function musterBlock(owner)
	local k = forming[owner]
	if k and not k.gone then
		return k
	end
	local at, f = musterSpot()
	k = Bugs.newBlock(Config.AllyFaction, at, f.X, f.Z, true)
	forming[owner] = k
	return k
end
-- The members' bug ids, comma-separated, so clicking the card can select them on the client.
local function idList(members): string
	local ids = {}
	for i, m in members do
		ids[i] = m.id
	end
	return table.concat(ids, ",")
end
-- Turtle loads can be smaller than a platoon. Fill the last card across deliveries.
local filling = setmetatable({}, { __mode = "k" })
local function deploy(owner, k)
	forming[owner] = nil
	k.forming = nil -- empty after this, so Bugs.step drops it
	local members = k.members
	for _, m in members do
		m.block = nil -- back to following its hero by slot
	end
	local folder = typeof(owner) == "Instance" and owner:FindFirstChild("Platoons")
	if not folder then return end
	local i = 1
	while i <= #members do
		local card = filling[owner]
		local entry = cards[card]
		if not entry or card.Parent ~= folder or entry.ordered then
			cardCount += 1
			card = Instance.new("Configuration")
			card.Name = PL.name
			card:SetAttribute("Order", cardCount)
			entry = { members = {}, total = 0 }
			cards[card] = entry
		end
		local count = math.min(PL.size - entry.total, #members - i + 1)
		table.move(members, i, i + count - 1, #entry.members + 1, entry.members)
		i += count
		entry.total += count
		card:SetAttribute("Center", Bugs.posOf(entry.members[1]))
		card:SetAttribute("Total", entry.total)
		card:SetAttribute("Alive", #entry.members)
		card:SetAttribute("Ids", idList(entry.members))
		card.Parent = folder
		filling[owner] = if entry.total < PL.size then card else nil
	end
end
local function updateCards()
	for card, e in cards do
		local alive = {}
		for _, m in e.members do
			if m.hp > 0 then
				table.insert(alive, m)
			end
		end
		if #alive == 0 or not card.Parent then
			cards[card] = nil
			card:Destroy()
		else
			card:SetAttribute("Center", Bugs.posOf(alive[1]))
			if #alive ~= #e.members then
				e.members = alive
				card:SetAttribute("Alive", #alive)
				card:SetAttribute("Ids", idList(alive))
			end
		end
	end
end

-- Turtles land hundreds of creeps a second at a battle's start, and finding the used slots walks every live bug: one walk
-- serves an owner for SLOTS_FOR seconds. (A hero's summons meanwhile may share a slot: they just stand closer.)
local SLOTS_FOR = 0.5
local slotsOf = setmetatable({}, { __mode = "k" }) -- owner -> { used, at (when they were found), slot (the last given) }
local function freeSlot(owner): number
	local c, now = slotsOf[owner], os.clock()
	if not c or now - c.at > SLOTS_FOR then
		c = { used = Bugs.usedSlots(owner), at = now, slot = 1 }
		slotsOf[owner] = c
	end
	while c.used[c.slot] do
		c.slot += 1
	end
	c.used[c.slot] = true
	return c.slot
end

-- The first Baby War Turtle after it's bought is certain: the first creep off the next delivery. Later ones are luck.
local babyCame = false
local function babyOwed(): boolean
	local bought = Armory.hasBase("BaseBabyWarTurtle")
	babyCame = babyCame and bought -- a new match takes the purchase back
	return bought and not babyCame
end

-- plr's creeps within r of `from` are round him at `to`; those left behind hold where they are. Returns how many he has.
local function bring(plr: Player, from: Vector3, to: Vector3, r: number): number
	rallyOf[plr] = nil
	if flagOf[plr] then
		flagOf[plr]:Destroy()
		flagOf[plr] = nil
	end
	Wing.regroup(plr, to, from, r)
	local have = Wing.count(plr)
	for _, b in Bugs.list do
		if b.owner == plr and b.hp > 0 then
			have += 1
			local comes = (b.x - from.X) ^ 2 + (b.z - from.Z) ^ 2 <= r * r
			b.exact, b.hold, b.patrol, b.attackT = not comes, not comes or nil, nil, nil
			b.rally = if comes then nil else Bugs.posOf(b)
			if comes then
				local a, d = rng:NextNumber(0, 2 * math.pi), rng:NextNumber(6, 20)
				b.x, b.z, b.s = to.X + math.cos(a) * d, to.Z + math.sin(a) * d, 0
			end
		end
	end
	return have
end
Transport.bring = bring

-- No turtle flies to a Revelation: a hero steps out of his hive with all the creeps he commands, those left from his last life among them. His guard
-- is live, the rest come as blocks. Blocks of the army he took command of stay where they are.
Revelation.troops = function(plr: Player, side: string)
	local root = rootAndHum(plr)
	if not root then
		return
	end
	local hero, p, look = Heroes.active(plr), root.Position, root.CFrame.LookVector
	local cap = hero.army or Warband.cap(plr, hero.command)
	local spot = p - Vector3.new(look.X, 0, look.Z) * 30
	local have, guard = bring(plr, p, p, math.huge), {}
	local function round(): Vector3
		local a, r = rng:NextNumber(0, 2 * math.pi), rng:NextNumber(6, 20)
		return p + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
	end
	local pool = creepPools(MegaArmy.HOUSE[side])
	while have < cap and root:IsDescendantOf(workspace) and plr:GetAttribute("Mode") == "Revelation" do
		local own = Warband.next(plr, cap)
		local stats = own or Sides.pick(pool, pool.all, 1, rng:NextNumber())
		local slot = if hero.army then math.huge else freeSlot(plr)
		if not own and slot > Wing.guard() then
			local n = math.min(Config.Field.size, cap - have)
			Wing.field(plr, stats, n, spot, look.X, look.Z)
			have += n
			task.wait() -- (a king's are ten thousand)
			continue
		end
		local b = Wing.creep(plr, stats, round(), slot)
		if own then
			Warband.add(plr, b)
		end
		if b.owner == plr then
			table.insert(guard, b)
		else
			Wing.muster(b.owner, b, spot, look.X, look.Z)
		end
		have += 1
	end
	if #guard > 0 then
		deploy(plr, { members = guard }) -- a card to pick them by in Strategic View
	end
end

local broughtTo: { [Player]: number } = {} -- the battle (Director.round) each player's warband last came to
local function inBattle(plr: Player): boolean
	return plr.Parent ~= nil and plr:GetAttribute("Mode") ~= nil and broughtTo[plr] == Director.round()
end

-- Which way a royal army musters from the stash: toward its king (at).
local function faceTo(at: Vector3): Vector3
	local d = Vector3.new(at.X - Bugs.stash.pos.X, 0, at.Z - Bugs.stash.pos.Z)
	return if d.Magnitude > 1 then d.Unit else Vector3.new(0, 0, -1)
end

-- A royal army (the Ant King's) doesn't come by turtle: its creeps burrow up out of the ground, in groups of 1 to 3, each
-- size as likely, scattered round `muster`, where they fall in facing `face`. next(): the stats of the next one, or nil
-- if there's none left; came (optional) gets each as it spawns.
local function burrow(h, muster: Vector3, face: Vector3, next: () -> any?, came: ((any, any) -> ())?)
	local group = {}
	for _ = 1, rng:NextInteger(1, 3) do
		local stats = if Wing.armyOf(h.owner).count < h.hero.army then next() else nil
		if not stats then
			break
		end
		local a, r = rng:NextNumber(0, 2 * math.pi), rng:NextNumber(0, 6)
		local at = muster + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
		local b = Wing.raise(h.owner, h.hero, stats, at, muster, face.X, face.Z, true)
		table.insert(group, b)
		if came then
			came(b, stats)
		end
	end
	Abilities.digUp(group)
end

-- The stats of plr's next warband troop still to come, or nil if they're all out: with a royal army they burrow up too,
-- slot by slot (Warband.board), rather than riding a Warband Turtle.
local digging = setmetatable({}, { __mode = "k" }) -- player -> the slot coming up now
local function warbandTroop(plr: Player): any?
	local e = digging[plr] or Warband.board(1, function(p)
		return p == plr
	end)[1]
	local stats = e and Warband.unload(plr, e.due)
	digging[plr] = if stats and e.due.n > 0 then e else nil
	return stats
end

-- The next group of a king's army, by the stash on his side.
local function reinforce(h)
	local king, face = h.owner, faceTo(h.root.Position)
	local isPlr, fromBand = typeof(king) == "Instance", false
	burrow(h, Bugs.stash.pos + face * (Config.Stash.radius + 13), face, function()
		local stats = isPlr and inBattle(king) and warbandTroop(king) -- the player's own, so not out of the defenders' pool
		if not stats then
			if not Director.takeCreep() then
				return nil
			end
			stats = isPlr and Warband.next(king, h.hero.army)
		end
		fromBand = stats and true or false
		return stats or Sides.pick(creepPools(), creepPools().all, 1, rng:NextNumber())
	end, function(b)
		if fromBand then
			Warband.add(king, b)
		end
	end)
end

-- Everyone in battle a turtle brings creeps for: { owner, n (creeps they have), weight (their share), room }; not a
-- royal army (burrow, above). The General is last.
local function takers()
	local counts = Bugs.countOwned()
	local list = {}
	local function add(owner, cap: number, weight: number)
		local army = Wing.armies[owner]
		local n = (counts[owner] or 0) + (army and counts[army] or 0) -- its guard and its blocks
		table.insert(list, { owner = owner, n = n, weight = weight, room = math.max(0, cap - n) })
	end
	for _, h in Bugs.heroes() do
		if h.mode ~= "Tutorial" and h.mode ~= "ProvingGrounds" and not h.hero.army then
			add(h.owner, Warband.cap(h.owner, h.hero.command) - Warband.pending(h.owner), 1)
		end
	end
	add(General.owner, Config.General.cap, math.max(2, math.ceil(#list / 2)) + Structures.creeps)
	return list
end

-- A turtle's troops for the warband slots boarding it (Warband.board, Warband.muster): an entry each.
local function troopsOf(slots): { any }
	local out = {}
	for _, b in slots do
		local e = { owner = b.plr, band = b }
		for _ = 1, b.due.n do
			table.insert(out, e)
		end
	end
	return out
end

task.spawn(Turtles.run, {
	fortress = function(): boolean -- a War Turtle's slot is empty
		return Director.running() and not Director.isClash() and WarTurtle.count("War Turtle") < Armory.warTurtles()
	end,
	enter = WarTurtle.enter,
	board = function(n: number)
		return if Director.running() and not Director.isClash() then troopsOf(Warband.board(n, function(plr)
			return inBattle(plr) and not Heroes.active(plr).army -- a king's burrow up
		end)) else {}
	end,
	wanted = function(): number
		if not Director.running() or Director.isClash() or Director.reserve() <= 0 then
			return 0
		end
		local room = 0
		for _, e in takers() do
			room += e.room
		end
		if babyOwed() then
			room += 1 -- a delivery comes for it even when everyone is full
		end
		return math.min(room, Director.reserve())
	end,
	allot = function(n: number)
		local list = takers()
		local out = TurtleRun.allot(list, n, PL.size)
		if babyOwed() then
			out[1] = list[#list] -- the General's
		end
		return out
	end,
	raise = function(e, i: number, at: Vector3)
		local owner = e.owner
		if e.clash then
			if not Director.isClash() or not inBattle(owner) then return nil end
			return Wing.creep(owner,Sides.pick(creepPools(),creepPools().all,1,rng:NextNumber()),at,freeSlot(owner))
		end
		if e.band then -- a warband's, off its turtle or the player's: the player's own, so not out of the defenders' pool
			local plr = e.band.plr
			local stats = Director.running() and inBattle(plr) and Warband.unload(plr, e.band.due)
			if not stats then
				return nil
			end
			local b = Wing.creep(owner, stats, at, freeSlot(owner), rallyOf[owner])
			Warband.add(plr, b)
			return b
		end
		local left = typeof(owner) == "Instance" and not (owner.Parent and owner:GetAttribute("Mode")) -- quit since the ramp dropped
		if left or not Director.running() or not Director.takeCreep() then
			return nil
		end
		if owner == General.owner then
			local room = WarTurtle.count("Baby War Turtle") < Config.WarTurtle.sizes["Baby War Turtle"].most
			local pools = creepPools()
			local pool = if Armory.hasBase("BaseBabyWarTurtle") and room then pools.baby else pools.all
			local stats = if babyOwed() then babyTurtle else Sides.pick(pools, pool, 1, rng:NextNumber())
			local b = Bugs.spawn(Config.AllyFaction, stats, at, owner, freeSlot(owner), Bugs.stash.pos)
			if stats.name == "Baby War Turtle" then
				babyCame = true
				WarTurtle.add(b)
			end
			return b
		end
		local band = typeof(owner) == "Instance" and Warband.next(owner, Warband.cap(owner, Heroes.active(owner).command))
		local pools = creepPools()
		local pool = if i % 2 == 0 and #pools.ranged > 0 then pools.ranged else pools.melee -- half melee, half ranged
		local b = Wing.creep(owner, band or Sides.pick(pools, pool, 1, rng:NextNumber()), at, freeSlot(owner), rallyOf[owner])
		if band then
			Warband.add(owner, b)
		end
		return b
	end,
	arrive = function(e, b, more: boolean)
		local army = Wing.armies[e.owner]
		if army and b.owner == army then -- past its hero's guard: into its army's blocks
			if e.destination then
				Wing.muster(army, b, e.destination, 0, -1)
			else
				if not army.spot then
					army.spot, army.face = musterSpot()
				end
				Wing.muster(army, b, army.spot, army.face.X, army.face.Z)
			end
			Wing.flag(e.owner, rallyOf[e.owner])
			if not more and forming[e.owner] then
				deploy(e.owner, forming[e.owner]) -- the last of the load: its guard's platoon is complete too
			end
			return
		end
		if e.destination then
			b.rally,b.exact=nil,false
			return
		end
		if e.owner ~= General.owner then -- (the General picks his own up)
			if not b.exact then
				b.rally = rallyOf[e.owner] -- the flag may have moved since it spawned
			end
			local k = musterBlock(e.owner)
			Bugs.join(k, b)
			if #k.members >= PL.size or not more then
				deploy(e.owner, k)
			end
		end
	end,
})

-- A player new to this battle arrives in it, the first slots of their warband behind them (Config.Warband.withYou).
-- One a tick, so a full server's arrivals don't all land on the battle's first.
local function arrivals()
	if not Director.running() or not Director.arrivalReady() or World.loading then
		return
	end
	for _, plr in Players:GetPlayers() do
		if plr:GetAttribute("PendingMode") and World.readyFor(plr) then
			Session.arrive(plr)
			return
		end
		if Arrivals.MODES[plr:GetAttribute("Mode")] and broughtTo[plr] ~= Director.round() and Arrival.ready(plr) then
			local root, hum = rootAndHum(plr)
			if root and hum then
				broughtTo[plr] = Director.round()
				local hero = Heroes.active(plr)
				local clash=Director.isClash()
				local cap=hero.army or Warband.cap(plr,hero.command)
				local band = Warband.muster(plr, cap, clash)
				if hero.army and not clash then -- none rides in with a king: they burrow up after, like the rest (warbandTroop)
					for _, b in band do
						b.due.aboard = nil
					end
					band = {}
				end
				local troops=troopsOf(band)
				if clash then
					for _=#troops+1,cap do table.insert(troops,{owner=plr,clash=true}) end
				end
				Arrival.start(plr, hum, troops, if clash then Director.clashArrival(plr) else nil)
				return
			end
		end
	end
end

task.spawn(function()
	while true do
		task.wait(Config.Creep.every)
		for plr in broughtTo do
			if not plr.Parent or not plr:GetAttribute("Mode") then
				broughtTo[plr] = nil -- left the battle: it comes again if they're back
			end
		end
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
			if h.mode=="Tutorial" then continue end
			if h.mode ~= "ProvingGrounds" then
				if h.hero.army and Director.running() and not Director.isClash() then
					reinforce(h)
				end
				continue
			end
			-- The Proving Grounds are too far away for turtles: creeps just appear round the hero.
			local at, stats = h.root.Position, Sides.pick(creepPools(), creepPools().all, 1, rng:NextNumber())
			if h.hero.army then
				burrow(h, at + Vector3.new(0, 0, -16), Vector3.new(0, 0, -1), function()
					return Sides.pick(creepPools(), creepPools().all, 1, rng:NextNumber())
				end)
				continue
			end
			local slot = freeSlot(h.owner)
			if slot <= h.hero.command then
				local a = rng:NextNumber(0, 2 * math.pi)
				Bugs.spawn(Config.AllyFaction, stats, at + Vector3.new(math.cos(a), 0, math.sin(a)) * (Config.Stash.radius + 3), h.owner, slot, rallyOf[h.owner])
			end
		end
		updateCards()
		if Director.running() then
			General.ensure()
		end
	end
end)

-- Cities run continuously. A shared lobby only hosts a match while occupied.
Director.init(stashPart, status)
Campaign.init(status)
task.spawn(function()
	local kind = Cities.waitKind()
	if kind ~= "campaign" then
		if kind=="lobby" then
			local function refresh()
				local playing,incursion=false,false
				for _,p in Players:GetPlayers() do
					local mode=p:GetAttribute("Mode") or p:GetAttribute("PendingMode")
					if mode=="Campaign" then return end -- managed by Campaign
					if mode=="QuickMatch" or mode=="Onslaught" or mode=="Incursion" then playing=true end
					if mode=="Incursion" then incursion=true end -- (only Studio's lobby hosts one: Session.luau)
				end
				if playing and not Director.running() then
					local pvp = false -- as the first one in has it
					for _,p in Players:GetPlayers() do
						if (p:GetAttribute("Mode") or p:GetAttribute("PendingMode"))=="QuickMatch" then pvp=p:GetAttribute("Pvp")==true break end
					end
					ReplicatedStorage:SetAttribute("Pvp",pvp)
					Director.start(if incursion then {battleType="Incursion"} else {})
				elseif not playing and Director.running() then
					Director.stop()
					ReplicatedStorage:SetAttribute("Pvp",nil)
					Turtles.cancel()
					Bugs.clear(true)
					status.Value=""
				end
			end
			local function watch(p)
				p:GetAttributeChangedSignal("Mode"):Connect(function() task.defer(refresh) end)
				p:GetAttributeChangedSignal("PendingMode"):Connect(function() task.defer(refresh) end)
				task.defer(refresh)
			end
			Players.PlayerAdded:Connect(watch)
			Players.PlayerRemoving:Connect(function() task.defer(refresh) end)
			for _,p in Players:GetPlayers() do watch(p) end
		else
			Director.start(if kind=="incursion" then {battleType="Incursion"} else {})
		end
		Armory.run(Director.wave, Director.running)
		AiHeroes.run(function(...)
			task.spawn(heroStrike, ...) -- a hit waits for its swing: don't hold up the other heroes
		end, Director.running)
	end
end)

-- Fixed 10 Hz simulation tick.
local TICK = 0.1
local acc = 0

local pendingStep, pendingDt
local function finishTick(step)
	if Director.running() then
		for _,plr in Players:GetPlayers() do
			local personal=Armory.personal(plr)
			if personal and inBattle(plr) and not Director.isClash() then WarTurtle.personal(plr,personal) end
		end
	end
	WarTurtle.tick(step, os.clock())
	local heroes, walkers = Bugs.heroes(), {}
	if not Surfaces.aloft then HeroBody.falls(heroes) end -- fall damage (mobility plan section 9)
	for _, team in { Bugs.aiHeroes, Bugs.foeHeroes } do -- (a player's own client makes his)
		for _, ai in team do
			local root = ai.Character and ai.Character.PrimaryPart
			if root then
				table.insert(walkers, root.Position)
			end
		end
	end
	MoundFloor.step(walkers, 6)
	Director.tick()
end

RunService.Heartbeat:Connect(function(dt)
	acc += dt
	-- Complete last tick before combat, navigation or a new movement tick.
	if pendingStep then
		local resume = pendingStep
		pendingStep = nil
		if resume() then finishTick(pendingDt) end
	end
	local moving = acc >= TICK
	if moving then Bugs.send(true) end
	local busy = Blocks.advance(dt, moving)
	if not moving and not busy then Bugs.send(false) end
	if acc < TICK or dt >= TICK then
		Nav.processPending() -- also drain when every frame is a simulation tick
	end
	if acc < TICK then
		return
	end
	local step = acc
	acc = 0
	arrivals()
	Turtles.tick(os.clock())
	pendingStep = Bugs.step(step, os.clock(), dt < 0.04)
	if pendingStep then
		pendingDt = step
	else
		finishTick(step)
	end
end)
