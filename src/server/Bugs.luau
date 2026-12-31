--!native
--!optimize 2
-- Server-side bugs (allied creeps and enemy waves), kept as data: the server never makes or replicates a bug model.
-- A live bug's position is plain numbers (x, z, and y from its template); Bugs.posOf builds a Vector3 for callers
-- that want one. Nothing replicates. After each tick the bugs go out as packed snapshots (BugNet) and each client
-- draws them in render tiers (src/client/BugView.luau). Hit flashes and health bars are drawn there too.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local RunService = game:GetService("RunService")
local Rules = require(ReplicatedStorage.Shared.Rules)
local Config = require(ReplicatedStorage.Shared.Config)
local Heroes = require(ReplicatedStorage.Shared.Heroes)
local BugNet = require(ReplicatedStorage.Shared.BugNet)
local Units = require(ReplicatedStorage.Shared.Units)
local Traits = require(ReplicatedStorage.Shared.Traits)
local Fx = require(script.Parent.Fx)
local Nav = require(script.Parent.Nav)
local Mounds = require(script.Parent.Mounds)
local CorpseBake = require(script.Parent.CorpseBake)
local Surfaces = require(ReplicatedStorage.Shared.Surfaces)
local Climb = require(ReplicatedStorage.Shared.Climb)
local Scale = require(ReplicatedStorage.Shared.Scale)
local Scaling = require(script.Parent.Scaling)
local Routes = require(script.Parent.Routes)
local Armory = require(script.Parent.Armory)
local Score = require(script.Parent.Score)
local HeroBody = require(script.Parent.HeroBody)
local HERO_FEET = HeroBody.ROOT_Y -- a hero's root centre above its feet

local Flight = require(script.Parent.Flight)
local ALLY = Config.AllyFaction
local F = Config.Field

local Bugs = {}
Bugs.list = {} :: { any }
Bugs.stash = nil :: { pos: Vector3, radius: number }?
-- The base's middle and radius, the fortress included: what guards stand round (Structures.luau). The stash without one.
Bugs.home = nil :: { pos: Vector3, radius: number }?
-- The fortress, if the map has one: its solid boxes, and the box round them all (world x0..x1, z0..z1).
Bugs.walls = nil :: any -- the perimeter walls' bounds, { x0, x1, z0, z1 }, on a map with some (Structures.luau)
Bugs.fort = nil :: any
Bugs.front = nil :: Vector3? -- where AI heroes hold instead of the stash (set by Director during Carnage)
Bugs.onStashHit = function(_damage: number) end
Bugs.byId = {} :: { [number]: any } -- Strategic View orders name bugs by their snapshot id
-- AI heroes (AiHeroes.luau): { Character: Model?, hero, Name }. They own creeps like players do; anything with a
-- Character can be an owner, and owners with none (the General) just never have creeps follow them.
Bugs.aiHeroes = {} :: { any }
Bugs.foeHeroes = {} :: { any } -- the other team's, in PVP; not in Bugs.heroes, which is our side's
Bugs.HIGH = 5000 -- studs up: anyone higher is on the mega map: in the battle only while it's fought up there (Surfaces.aloft, MegaArmy.luau)
-- Blocks (formations) that generals move (Field.luau, General.luau): { faction, members, cx, cz (its front rank's
-- centre), tx, tz (where it's going), fx, fz (its facing), started (bugs when it took the field), speed, forming }.
-- Each tick here they move, and their bugs walk to their places in the ranks.
-- The band plan (docs/band-plan.md): a block member is either live (in Bugs.list, stepped one by one, `live` true)
-- or numbers (only in its block's members, no position and no id, standing at its place in the ranks; `live` false).
-- Blocks.luau decides which, and runs the numbers' fights. Each block has a u16 `id` for the network, `target`
-- (the enemy block its general ordered it at, Field.luau), `band` (2-6) and `vx, vz` (its velocity this tick).
local FormationIndex = require(script.Parent.FormationIndex)
local Follow = require(script.Parent.Follow)
local Dogfight = require(script.Parent.Dogfight)
local DragonflyCrew = require(ReplicatedStorage.Shared.DragonflyCrew)
function Bugs.indexClash(enabled)
	Bugs.shellOrders = nil
	Bugs.spatial = if enabled then FormationIndex.new(Bugs.blocks) else nil
end
Bugs.blocks = {} :: { any }
Bugs.blockById = {} :: { [number]: any }
-- Regiments (band 6, Blocks.luau): a whole wing far from every hero, its members kept here as numbers.
Bugs.regiments = {} :: { any }
-- Volleys this second, { from, at, shells, kind }, sent to players near them (Blocks.luau fills it).
Bugs.volleys = {} :: { any }
-- The live objective's spot during an Onslaught wave (Director sets it), which generals fight over (Tactics.luau).
Bugs.objective = nil :: Vector3?
-- The war beast a hero at a point is up on, if any (WarTurtle.luau sets it).
function Bugs.beastAt(_at: Vector3): any
	return nil
end

-- Every spot worth fighting over now, most important first: where the General deploys its War Turtles (WarTurtle.luau).
-- The Onslaught match's missions (Director), or Clash's mission and the points the Telhi don't hold (Clash).
Bugs.objectives = {} :: { Vector3 }
-- Blocks on surfaces (docs/mobility-plan.md section 5): a block's `s` is the surface its front rank's centre stands
-- on, `u, v` that spot there and `ufx, ufz` its facing along it; `cx, cz` stay its world x, z, so generals and bands
-- read it as before. `ts` (optional): the surface its general sent it to (tx, tz the world x, z over it). A block of
-- climbers with a goal on a surface, or already on one, follows a route over the surfaces (Routes.steer).

-- Empty on the server: each client puts the bug models it draws up close in here (BugView), and BugAnim animates them.
local folder = Instance.new("Folder")
folder.Name = "Bugs"
folder.Parent = workspace

require(ReplicatedStorage.Shared.StandIns).makeTemplates() -- the War Turtles' models, before the check below
local templates = ReplicatedStorage.Shared.Models.Bugs
local bodies = {} -- a unit's name -> its model's Body, for its size, height and color
-- Every unit needs a character model (src/shared/Models/Bugs/<model>.rbxmx) with a part named Body.
for _, stats in BugNet.kinds do
	local m = templates:FindFirstChild(stats.model)
	assert(m and m:FindFirstChild("Body"), "missing bug model with a Body part: " .. stats.model)
	bodies[stats.name] = Units.build(stats).Body
	assert(stats.mass and (stats.heft or stats.shell), "bug needs a mass and a heft or shell (Units.luau): " .. stats.name)
end

-- Snapshots name a player's creeps by a small index (bit 7 of the record's owner byte is taken), 1-127.
local ownerIndex = {} :: { [Player]: number }
local function claimIndex(plr: Player)
	local used = {}
	for _, i in ownerIndex do
		used[i] = true
	end
	local i = 1
	while used[i] do
		i += 1
	end
	assert(i < 128, "more than 127 players")
	ownerIndex[plr] = i
	plr:SetAttribute("BugOwner", i) -- BugView reads it to find your own creeps
end
Players.PlayerAdded:Connect(claimIndex)
for _, plr in Players:GetPlayers() do
	claimIndex(plr)
end

local snapshot = Instance.new("RemoteEvent")
snapshot.Name = "BugSnapshot"
snapshot.Parent = ReplicatedStorage
-- Each client reports where its camera looks, twice a second; bugs near it get the 10 Hz stream.
local focusRemote = Instance.new("UnreliableRemoteEvent")
focusRemote.Name = "BugFocus"
focusRemote.Parent = ReplicatedStorage
local focusOf = {} :: { [Player]: Vector3 }
Fx.focusOf = focusOf -- Fx sends each player only the effects near their focus
-- Heavy shells landing: (position, shell weight) to every client, which shakes its camera if close (ImpactShake).
local impactRemote = Instance.new("RemoteEvent")
impactRemote.Name = "Impact"
impactRemote.Parent = ReplicatedStorage
focusRemote.OnServerEvent:Connect(function(plr, pos)
	if typeof(pos) == "Vector3" and pos == pos then -- pos == pos fails for NaN
		focusOf[plr] = pos
	end
end)
-- Each client's "Nearby detail" setting (Settings.client.luau): how many bugs it wants on 10 Hz records.
local D = Config.Bands.detail
local detailRemote = Instance.new("RemoteEvent")
detailRemote.Name = "BugDetail"
detailRemote.Parent = ReplicatedStorage
local detailOf = {} :: { [Player]: number }
detailRemote.OnServerEvent:Connect(function(plr, n)
	if typeof(n) == "number" and n == n then
		detailOf[plr] = math.clamp(math.floor(n), D.min, D.max)
	end
end)
local sentTo = {} :: { [Player]: any } -- per player: what blocks and regiments it was last sent (Bugs.send)
Players.PlayerRemoving:Connect(function(plr)
	ownerIndex[plr], focusOf[plr], detailOf[plr], sentTo[plr] = nil, nil, nil, nil
end)

local nextId = 0
-- Bugs killed by a hit that threw them: out of Bugs.list, so dead to the whole battle (no targeting, blocking,
-- bowling, counting), but still in snapshots, flying their arc for the eye. Each puffs and goes once it lands; its id
-- stays taken in Bugs.byId till then, so no new bug borrows it mid-flight.
local corpses = {} :: { any }

-- Marching: a block that's moving carries a looped march sound (Sounds/Marching cuts) at its front rank's centre.
-- Paste the asset IDs from Studio's Asset Manager; each block picks one, so neighbours don't march in lockstep.
local AntAudio = require(script.Parent.AntAudio)
local MARCH = {
	"rbxassetid://119212460805797", -- march_loop_1
	"rbxassetid://132287812455731", -- march_loop_2
	"rbxassetid://126197648365138", -- march_loop_3
	"rbxassetid://93074455384829", -- march_loop_4
	"rbxassetid://122380218513848", -- march_loop_5
	"rbxassetid://80242697393473", -- march_loop_6
}
local marchFolder = Instance.new("Folder")
marchFolder.Name = "BlockSounds"
marchFolder.Parent = workspace
local stepCount = 0
-- Preserve creation order within each snapshot bucket. Retired blocks
-- are pruned on the next sound pass for their bucket, even without players.
Bugs.buckets = { [0] = {}, {}, {}, {}, {} }
-- Only blocks within MARCH_NEAR studs of some player's camera focus get a sound. Inverse rolloff from 15 studs puts a
-- block at 150+ studs at under a tenth of full volume (very faint), tapering to nothing at MARCH_NEAR.
local MARCH_NEAR = 300

local MARCH_FADE = TweenInfo.new(0.5, Enum.EasingStyle.Linear)
local MARCH_VOLUME = 0.25

-- Fades the block's march sound to silence over MARCH_FADE, then frees it.
local function fadeOutMarch(k)
	local s = k.sound
	k.sound = nil
	TweenService:Create(s, MARCH_FADE, { Volume = 0 }):Play()
	Debris:AddItem(s.Parent, MARCH_FADE.Time)
end

-- Refresh one fifth of the sounds per tick, including starts and stops.
local function updateMarch(now: number)
	local list = Bugs.buckets[stepCount % 5]
	-- Bin listeners once per refresh. A marching block only tests cameras
	-- whose audible square overlaps its current coarse cell.
	local listeners
	if Bugs.spatial and #list >= 256 then
		listeners = {}
		for _,f in focusOf do
			for gx=(f.X-MARCH_NEAR)//160,(f.X+MARCH_NEAR)//160 do
				for gz=(f.Z-MARCH_NEAR)//160,(f.Z+MARCH_NEAR)//160 do
					local region = gx*100003+gz
					local bucket = listeners[region]
					if not bucket then bucket={}; listeners[region]=bucket end
					bucket[#bucket+1]=f
				end
			end
		end
	end
	local kept = 0
	for i, k in list do
		if k.gone then continue end
		kept += 1
		if kept~=i then list[kept] = k end
		local s = k.sound
		if not s and not k.marching then continue end
		local near = false
		local cameras = if listeners and k.region then listeners[k.region] else focusOf
		if cameras and k.marching and not k.flies then
			for _, f in cameras do
				local dx, dz = f.X - k.cx, f.Z - k.cz
				if dx * dx + dz * dz < MARCH_NEAR * MARCH_NEAR then
					near = true
					break
				end
			end
		end
		if s and not near then
			fadeOutMarch(k) -- stopped or far: free it, so a big battle holds only the sounds someone can hear
			s = nil
		end
		if near and not s then
			local p = Instance.new("Part")
			p.Position = Vector3.new(k.cx, Surfaces.ground(k.cx, k.cz) + 1, k.cz) -- placed now, not at the next 2 Hz update
			p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
			p.Transparency, p.Size = 1, Vector3.one
			s = Instance.new("Sound")
			AntAudio.march(s, k.members, MARCH)
			s.Looped, s.Volume = true, 0
			s.RollOffMode = Enum.RollOffMode.InverseTapered -- inverse up close, fading to silence at MARCH_NEAR
			s.RollOffMinDistance, s.RollOffMaxDistance = 15, MARCH_NEAR
			s.TimePosition = math.random() * 4
			s.Parent = p
			p.Parent = marchFolder
			k.sound = s
			s:Play()
			TweenService:Create(s, MARCH_FADE, { Volume = MARCH_VOLUME }):Play()
		end
		if s and near then
			s.Parent.Position = Vector3.new(k.cx, Surfaces.ground(k.cx, k.cz) + 1, k.cz)
		end
	end
	for i = #list, kept + 1, -1 do list[i] = nil end
end

local function claimId(): number
	repeat
		nextId = nextId % 65535 + 1 -- ids are 16 bits in a snapshot; skip any still alive
	until not Bugs.byId[nextId]
	return nextId
end

-- A bug's table without its position, id or place in Bugs.list: what a numbers member is (Bugs.spawnNumber).
local function newBug(faction: string, stats, owner: any?, slot: number?, rally: Vector3?)
	if not BugNet.kindOf[stats.name] then -- (not assert: it'd build the message for every bug spawned)
		error("bug isn't General or in Config.Enemies, so snapshots can't name it: " .. stats.name, 2)
	end
	local body = bodies[stats.name] :: BasePart
	if not stats.static then -- (the Proving Grounds' dummies are one of every kind: baking them all froze the server's start)
		CorpseBake.want(BugNet.kindOf[stats.name]) -- its body, for when it falls
	end
	return {
		id = 0,
		live = false,
		kind = BugNet.kindOf[stats.name],
		ownerIndex = if typeof(owner) == "Instance" then ownerIndex[owner] or 0 else 0,
		x = 0, z = 0, -- where it stands while live (y is `y`): world x, z, wherever it is
		s = 0, -- its surface (Surfaces.luau), 0 the ground; off the ground, u, v are its spot there (Climb.luau)
		size = body.Size, -- its template Body's
		color = body.Color,
		radius = math.max(body.Size.X, body.Size.Z) / 2 + F.hitboxPad, -- its hitbox, against enemy bugs
		y = body.Position.Y, -- its middle over the ground it's on: the template stands on y = 0 at the origin
		faction = faction,
		stats = stats,
		hp = stats.hp,
		owner = owner,
		slot = slot,
		rally = rally,
		lastAttack = 0,
		attacks = 0, -- counts attacks; clients start a swing each time it changes
		exact = false, -- true: go to `rally` itself, not to this bug's slot around it
		phase = #Bugs.list % 2, -- which tick it scans for targets on (Bugs.step)
		near = nil, -- nearest hostile bug from its last scan
		-- Set by hero abilities (Abilities.luau): dmgMul and rangeMul (We Hold Here), rush (Charge, Rules.rush).
		dmgMul = nil :: number?, rangeMul = nil :: number?, rush = nil :: any,
	}
end

-- Only numerical members have a fallback representation. Leave one wake batch
-- available for actions between band passes and free a slot for a direct spawn.
local cap = Config.Bands.liveCap
local reserve = math.min(cap // 10, math.ceil(Config.Bands.wakeRate / 4))
-- A summons spawns a hundred in one go: one look over the list lines up who leaves, for all of them.
local leavers, linedUp = {}, -math.huge -- who may go back to numbers, the furthest from every hero last; and when they were lined up
local function canLeave(b): boolean
	local k = b.block
	return k and not k.owned and not b.air and not b.retreat and b.hp > 0 and not b.stun
end
local function makeRoom()
	if #Bugs.list < cap then return end
	local fresh = os.clock() - linedUp >= 0.1 -- (a tick: they move, and wake)
	while true do
		if fresh then
			local at, distances = {}, {}
			for _, b in Bugs.list do
				if canLeave(b) then
					local d = if b.sleep then math.huge else b.block.heroD or 0
					if not at[d] then
						at[d] = {}
						table.insert(distances, d)
					end
					table.insert(at[d], b)
				end
			end
			table.sort(distances)
			table.clear(leavers)
			for _, d in distances do
				for i = #at[d], 1, -1 do -- (of those as far, the first in the list goes first)
					table.insert(leavers, at[d][i])
				end
			end
			linedUp = os.clock()
		end
		local b = table.remove(leavers)
		while b and not (b.live and canLeave(b)) do -- changed since
			b = table.remove(leavers)
		end
		if b then
			Bugs.sleepNow(b)
			return
		elseif fresh then
			return -- no one can leave
		end
		fresh = true
	end
end

local function goLive(bug, x: number, z: number)
	bug.x, bug.z = x, z
	bug.groundTurn, bug.goalTurn = nil, nil -- (a mound may have risen since it was last live)
	bug.id = claimId()
	bug.live = true
	bug.phase = #Bugs.list % 2
	table.insert(Bugs.list, bug)
	Bugs.byId[bug.id] = bug
	if bug.stats.flight and not bug.stats.static then -- a dragonfly comes in flying
		bug.hover = bug.stats.traits.fly
	end
	if (bug.stats.with or bug.stats.flank) and not bug.stats.static then
		Bugs.accompany(bug)
	end
end

-- A new bug standing at position, facing -Z like its model. owner: a Player, an AI hero or the General's table.
function Bugs.spawn(faction: string, stats, position: Vector3, owner: any?, slot: number?, rally: Vector3?)
	local bug = newBug(faction, stats, owner, slot, rally)
	makeRoom()
	goLive(bug, position.X, position.Z)
	return bug
end

-- A new numbers member of `block` (docs/band-plan.md): no position or id until Blocks wakes it. For armies spawned far
-- from every hero, so a battle of 100,000 never puts them all in Bugs.list.
function Bugs.spawnNumber(faction: string, stats, block, owner: any?)
	-- Clash ranks share immutable defaults. Each soldier owns its HP,
	-- block and rank. Waking writes live state to that same soldier.
	local army = block.army
	if army and army.clash and army.blockSize and owner == nil then
		local defaults = army.memberDefaults
		if not defaults then defaults = {}; army.memberDefaults = defaults end
		-- Full HP and initial rank are immutable defaults until this soldier
		-- takes damage or changes slots. Each member remains a distinct table.
		local ranks = defaults[stats]
		if not ranks then ranks = {}; defaults[stats] = ranks end
		local rank = #block.members+1
		local mt = ranks[rank]
		if not mt then
			local template = newBug(faction, stats, nil, nil, nil)
			template.army, template.muster = army, army.muster
			template.hp, template.rank = stats.hp, rank
			table.freeze(template)
			-- A prefix loss moves every surviving cold rank by the same
			-- amount. Explicit rank writes still win after a join or split.
			-- A cold soldier needs just one array slot. Keep block reads and
			-- writes (including detachment) behind the existing named field.
			mt = { __index = function(member, key)
				if key == "block" then return rawget(member, 1) end
				if key == "rank" then
					local k = rawget(member, 1)
					if k and k.rankOffset then
						return (rawget(member,"seatRank") or rank) - k.rankOffset
					end
					return rank
				end
				return template[key]
			end, __newindex = function(member, key, value)
				rawset(member, if key == "block" then 1 else key, value)
			end }
			ranks[rank] = mt
		end
		local member = setmetatable({block}, mt)
		table.insert(block.members, member)
		if Bugs.spatial and rank == 1 then Bugs.spatial.changed(block) end
		block.dirty = true
		return member
	end
	-- Unowned numerical ranks outside Clash also share initial values.
	-- Mutable membership fields remain explicit so clearing them stays nil.
	local bug
	if owner == nil then
		local mt = block.numberDefaults
		if not mt or mt.__index.stats ~= stats or mt.__index.faction ~= faction or mt.__index.phase ~= #Bugs.list%2 then
			mt = { __index = table.freeze(newBug(faction, stats, nil, nil, nil)) }
			block.numberDefaults = mt
		end
		bug = setmetatable({block=block, rank=#block.members+1}, mt)
	else
		bug = newBug(faction, stats, owner, nil, nil)
	end
	Bugs.join(block, bug)
	return bug
end

-- Clash creates whole ranks at a time. Compile a roster once per army,
-- troop type and banner variant, then allocate only the individual soldiers.
function Bugs.muster(block, stats, banner, size)
	local army = block.army
	local cache = army.rosters
	if not cache then cache = {}; army.rosters = cache end
	local variants = cache[stats]
	if not variants then variants = {}; cache[stats] = variants end
	local key = banner or false
	local plan = variants[key]
	local list = table.create(size)
	block.members = list
	if not plan or #plan ~= size then
		plan = table.create(size)
		local slot = F.files // 2
		for i = 1, size do
			local unit = if i == slot and banner then banner else stats
			local member = Bugs.spawnNumber(block.faction,unit,block)
			plan[i] = getmetatable(member)
		end
		variants[key] = plan
		local other = banner or stats
		plan.kind = list[1].kind
		plan.lineHP,plan.flagHP = list[1].hp,list[slot].hp
		plan.lineSpeed, plan.lineClimbs = stats.speed*0.9, Climb.climbs(stats)
		plan.lineWinged, plan.lineBombs = stats.traits.fly~=nil, stats.traits.bomber==true
		plan.flagSpeed, plan.flagClimbs = other.speed*0.9, Climb.climbs(other)
		plan.flagWinged, plan.flagBombs = other.traits.fly~=nil, other.traits.bomber==true
		plan.speed = math.min(stats.speed,other.speed)*0.9
		plan.climbs = Climb.climbs(stats) and Climb.climbs(other)
		plan.winged = stats.traits.fly ~= nil and other.traits.fly ~= nil
		plan.bombs = stats.traits.bomber == true and other.traits.bomber == true
		if banner and BugNet.bears[list[slot].kind] then plan.flag = slot end
		plan.rebuild = BugNet.bears[list[1].kind] or (banner and not plan.flag)
	else
		for i = 1, size do
			list[i] = setmetatable({block},plan[i])
		end
		if Bugs.spatial then Bugs.spatial.changed(block) end
	end
	-- Only a newly created, fully healthy formation can use the summary.
	-- Nonstandard banner placement goes through normal compaction.
	block.dirty = plan.rebuild or (plan.flag and block.seat and block.seat ~= plan.flag) or false
	block.speed, block.climbs = plan.speed, plan.climbs
	block.winged, block.bombs = plan.winged, plan.bombs
	block.hasLive, block.uniform = false, not banner
	if not block.dirty then
		block.rankOffset,block.uniformKind,block.lineHP = 0,plan.kind,plan.lineHP
		if banner then block.flagPlan = plan end
	end
	if plan.flag then block.bearer = list[plan.flag] end
end

local nextBlockId = 0
local goneBlocks = {} -- blocks that emptied this tick: their ids go out in the next packet (Bugs.send)
Bugs.goneRegiments = {} :: { number } -- the same for regiments (Blocks.luau)
-- A new, empty block at `at`, facing (fx, fz). A forming block stays even while empty (a muster point).
function Bugs.newBlock(faction: string, at: Vector3, fx: number, fz: number, forming: boolean?)
	repeat
		nextBlockId = nextBlockId % 65535 + 1 -- u16 on the network, skipping any still standing
	until not Bugs.blockById[nextBlockId]
	local block = {
		id = nextBlockId, faction = faction, members = {}, cx = at.X, cz = at.Z, tx = at.X, tz = at.Z, fx = fx, fz = fz,
		started = 0, speed = 0, forming = forming, since = os.clock(), band = 2, vx = 0, vz = 0,
		target = nil, dirty = true, owned = false,
		s = 0, -- the surface its front rank stands on (Surfaces.luau; 0 the ground); off it, u, v and ufx, ufz too
		u = nil :: number?, v = nil :: number?, ufx = fx, ufz = fz, ts = nil :: number?,
	}
	table.insert(Bugs.blocks, block)
	table.insert(Bugs.buckets[block.id % 5], block)
	Bugs.blockById[block.id] = block
	if Bugs.spatial then Bugs.spatial.update(block) end
	return block
end

-- A hero's own creeps (a player's or an AI hero's guard, Config.Creep) stay live: Strategic View and platoon cards name them
-- by id. The rest of its creeps belong to its army table (Wing.luau), which isn't a hero, so they can be numbers.
local function heroOwned(owner): boolean
	return owner ~= nil and (typeof(owner) == "Instance" or owner.hero ~= nil)
end

function Bugs.setFort(boxes)
	local f = { boxes = boxes, x0 = math.huge, x1 = -math.huge, z0 = math.huge, z1 = -math.huge }
	for _, b in boxes do
		local cf, h = b.cf, b.size / 2
		local ex = math.abs(cf.RightVector.X) * h.X + math.abs(cf.UpVector.X) * h.Y + math.abs(cf.LookVector.X) * h.Z
		local ez = math.abs(cf.RightVector.Z) * h.X + math.abs(cf.UpVector.Z) * h.Y + math.abs(cf.LookVector.Z) * h.Z
		f.x0, f.x1 = math.min(f.x0, cf.X - ex), math.max(f.x1, cf.X + ex)
		f.z0, f.z1 = math.min(f.z0, cf.Z - ez), math.max(f.z1, cf.Z + ez)
		local ey = math.abs(cf.RightVector.Y) * h.X + math.abs(cf.UpVector.Y) * h.Y + math.abs(cf.LookVector.Y) * h.Z
		b.x0, b.x1, b.y0, b.y1, b.z0, b.z1 = cf.X - ex, cf.X + ex, cf.Y - ey, cf.Y + ey, cf.Z - ez, cf.Z + ez
	end
	Bugs.fort = f
end

-- The fortress's nearest point to (x, y, z) if it's closer than `within`, and how far; math.huge, nil if not.
-- b (optional): the bug that asks each tick. It keeps the answer, so it only measures again once it has moved far enough to matter.
local FORT_SLACK, HAIR = 8, 0.01 -- studs past `within` it looks, so a march needs few looks; and more than rounding can be off by
function Bugs.nearFort(x: number, y: number, z: number, within: number, b: any?): (number, Vector3?)
	local f = Bugs.fort
	if not f or x < f.x0 - within or x > f.x1 + within or z < f.z0 - within or z > f.z1 + within then
		return math.huge, nil -- most bugs, most ticks
	end
	if b and b.fortOf == f then
		local dx, dy, dz = x - b.fortX, y - b.fortY, z - b.fortZ
		local moved = math.sqrt(dx * dx + dy * dy + dz * dz)
		if moved == 0 and (b.fortAt or b.fortD >= within) then
			if b.fortD < within then
				return b.fortD, b.fortAt
			end
			return math.huge, nil
		elseif b.fortD - moved > within + HAIR then
			return math.huge, nil -- it can't have come nearer than it has walked
		end
	end
	local reach = if b then within + FORT_SLACK else within
	local p, best, at = Vector3.new(x, y, z), reach, nil
	for _, box in f.boxes do
		local dx, dy, dz = math.max(0, box.x0 - x, x - box.x1), math.max(0, box.y0 - y, y - box.y1), math.max(0, box.z0 - z, z - box.z1)
		if dx * dx + dy * dy + dz * dz > (best + HAIR) ^ 2 then
			continue -- even the upright box round it is further off
		end
		local l, h = box.cf:PointToObjectSpace(p), box.size / 2
		local q = Vector3.new(math.clamp(l.X, -h.X, h.X), math.clamp(l.Y, -h.Y, h.Y), math.clamp(l.Z, -h.Z, h.Z))
		local d = (l - q).Magnitude
		if d < best then
			best, at = d, box.cf:PointToWorldSpace(q)
		end
	end
	if b then
		b.fortOf, b.fortX, b.fortY, b.fortZ, b.fortD, b.fortAt = f, x, y, z, best, at
	end
	if at and best < within then
		return best, at
	end
	return math.huge, nil
end
do
	Bugs.setFort({ { cf = CFrame.new(10, 5, 0), size = Vector3.new(10, 10, 10) } })
	local d, at = Bugs.nearFort(0, 0, 0, 20)
	assert(d == 5 and at == Vector3.new(5, 0, 0), "nearFort: the wall's nearest point")
	assert(Bugs.nearFort(0, 0, 0, 4) == math.huge and Bugs.nearFort(10, 5, 0, 4) == 0, "nearFort: too far, and inside")
	local b = {}
	for x = -30, 2 do
		local far, spot = Bugs.nearFort(x, 0, 0, 20)
		local kept, there = Bugs.nearFort(x, 0, 0, 20, b)
		assert(far == kept and spot == there and Bugs.nearFort(x, 0, 0, 20, b) == far, "nearFort: the same from memory")
	end
	Bugs.fort = nil
end

-- Puts a bug in the block's last place (leaving any block it was in).
-- Where a block's flagbearer stands in it (Bugs.step keeps him there): its middle, or, with more blocks beside it, the edge
-- that's the middle of its big block, as those are two blocks across. col: its place from the left in `across`.
function Bugs.seat(k, col: number, across: number)
	local slot = if col % 2 == 0 then F.files + 1 elseif col < across then F.files else F.files // 2
	if k.seat ~= slot then
		k.seat = slot
		if k.rankOffset and not k.hasLive and k.dirty~=true then
			if k.bearer then k.dirty = k.dirty or 0 end
		else
			k.dirty = true
		end
	end
end

function Bugs.join(block, bug)
	if bug.stats and bug.stats.flank and not block.retinue and not heroOwned(bug.owner) and not (bug.owner and bug.owner.king) then
		Bugs.retinue(block, bug.stats, bug) -- a miniboss never stands in the ranks
		return
	end
	if bug.block and bug.block ~= block then
		if Bugs.spatial then Bugs.spatial.wake(bug.block) end
		bug.block.dirty = true -- so the block it left drops it next tick, numbers or not
	end
	table.insert(block.members, bug)
	if Bugs.spatial and #block.members == 1 then Bugs.spatial.changed(block) end
	bug.block, bug.rank = block, #block.members
	block.dirty = true
	if Bugs.spatial then Bugs.spatial.wake(block) end
	if bug.owner then block.hasOwner = true end
	if heroOwned(bug.owner) then
		block.owned = true
	end
end

-- A miniboss's own block of three, him between his two flagbearers (Units.luau's flank), so that it's told and drawn as any block is, however far
-- off. It keeps between the first two ranks of the block it came with (host), so that one's front takes the blows first, or the regiment or nearest block that has taken that one's place. boss: him, if he's here already.
local retinues = {}
local AHEAD, ABREAST = -F.spacing / 2, 60 -- studs in front of its host (behind its first rank), and how wide those with the same host spread over a block's front
local function besideHost(k): (number, number)
	local h = k.host
	local army = h.army
	local fx, fz = h.fx or army.fx, h.fz or army.fz
	local x, z, wide = h.cx, h.cz, ABREAST
	if not x then
		x, z, wide = (h.x1 + h.x2) / 2, (h.z1 + h.z2) / 2, math.max(ABREAST, math.abs(h.x2 - h.x1) + math.abs(h.z2 - h.z1))
	end
	local across = (k.id * 0.618 % 1 - 0.5) * wide
	k.fx, k.fz = fx, fz
	return x + fx * AHEAD - fz * across, z + fz * AHEAD + fx * across
end
function Bugs.retinue(host, stats, boss: any?)
	local k = Bugs.newBlock(host.faction, Vector3.new(host.cx, 0, host.cz), host.fx, host.fz)
	k.retinue, k.host, k.follows, k.files = true, host, host.army, BugNet.RETINUE
	Traits.mark(k, "melee")
	local flank, owner = boss and boss.flank or {}, boss and boss.owner
	for i = 1, BugNet.RETINUE do
		local bearer = flank[if i == 1 then 1 else 2]
		if i == 2 then
			if boss then
				boss.flank = nil
				Bugs.join(k, boss)
			else
				boss = Bugs.spawnNumber(k.faction, stats, k)
			end
		elseif bearer and bearer.hp > 0 then
			bearer.lead, bearer.side = nil, nil
			Bugs.join(k, bearer)
		else
			Bugs.spawnNumber(k.faction, Units.byName[stats.flank], k, owner)
		end
	end
	k.boss, k.started = boss, #k.members
	k.cx, k.cz = besideHost(k)
	k.tx, k.tz = k.cx, k.cz
	if Bugs.spatial then
		Bugs.spatial.update(k)
	end
	table.insert(retinues, k)
	return k
end

local function standing(h): boolean -- a block or a regiment still on the field
	return not h.gone and (h.forming or h.x1 ~= nil or #h.members > 0)
end
-- Orders for the minibosses' blocks, each every eighth tick.
local function leadRetinues()
	for i = #retinues, 1, -1 do
		local k = retinues[i]
		if k.gone then
			retinues[i] = retinues[#retinues]
			retinues[#retinues] = nil
			continue
		elseif (stepCount + k.id) % 8 ~= 0 then
			continue
		end
		if k.boss.hp <= 0 then -- their flags fall with him
			for _, m in k.members do
				if m.hp > 0 then
					m.hp, m.killed = 0, k.boss.killed
				end
			end
			k.dirty = true
			continue
		end
		local army = k.follows
		if army and army.routed and not k.retreat then
			for _, m in k.members do
				m.retreat = m.retreat or army.wings[1].at
			end
			k.dirty = true
		end
		if k.retreat then
			continue
		end
		if not standing(k.host) and os.clock() >= (k.seekAt or 0) then
			k.seekAt = os.clock() + 5
			local best = math.huge
			for _, list in { Bugs.blocks, Bugs.regiments } do
				for _, h in list do
					if h.faction == k.faction and h.army == army and not h.retinue and not h.reserve and standing(h) then
						local d = ((h.cx or (h.x1 + h.x2) / 2) - k.cx) ^ 2 + ((h.cz or (h.z1 + h.z2) / 2) - k.cz) ^ 2
						if d < best then
							k.host, best = h, d
						end
					end
				end
			end
		end
		local own = k.boss.stats.speed * 0.9
		if not standing(k.host) then -- the last of them: on to the stash alone, or he holds his ground
			k.speed = own
			if k.faction ~= ALLY and not Bugs.openBattle and Bugs.stash then
				k.tx, k.tz = Bugs.stash.pos.X, Bugs.stash.pos.Z
			end
			continue
		end
		local x, z = besideHost(k)
		local vx, vz = k.host.vx or 0, k.host.vz or 0
		local v = math.sqrt(vx * vx + vz * vz)
		if v > 0.1 then -- at its host's pace, for a spot always ahead, so that it marches evenly
			local lag = ((x - k.cx) * vx + (z - k.cz) * vz) / v
			k.speed = v * (if lag > 10 then 1.5 elseif lag < -10 then 0.5 else 1)
			x, z = x + vx * 3, z + vz * 3
		else
			k.speed = own
		end
		k.tx, k.tz = x, z
	end
end

-- Where a block's rank-th place is (files across from the front rank back, wrapped over edges; Surfaces.place, the
-- same on every client): its surface (0 the ground) and u, v there (world x, z on the ground).
-- Cached per block until it moves or turns: every enemy scanning a block asks for the same members' spots each tick.
function Bugs.spot(k, rank: number): (number, number, number)
	local c = k.spots
	if not c or c.list ~= Surfaces.list or c.s ~= k.s or c.cx ~= k.cx or c.cz ~= k.cz or c.fx ~= k.fx or c.fz ~= k.fz
		or c.u ~= k.u or c.v ~= k.v or c.ufx ~= k.ufx or c.ufz ~= k.ufz or c.flies ~= k.flies then
		c = c or {}
		table.clear(c) -- a marching block comes here every tick: the same table again, not a new one
		c.list, c.s, c.cx, c.cz, c.fx, c.fz = Surfaces.list, k.s, k.cx, k.cz, k.fx, k.fz
		c.u, c.v, c.ufx, c.ufz = k.u, k.v, k.ufx, k.ufz
		c.flies = k.flies
		k.spots = c
	end
	local i = rank * 3
	local s = c[i - 2]
	if s == nil then
		local u, v
		if k.s == 0 then
			s, u, v = Surfaces.place(0, k.cx, k.cz, k.fx, k.fz, rank, k.files or F.files, F.spacing)
		else
			s, u, v = Surfaces.place(k.s, k.u, k.v, k.ufx, k.ufz, rank, k.files or F.files, F.spacing)
		end
		if s == 0 and k.flies then -- a swarm, not ranks (BugView's spotOf does the same)
			local dx, _, dz = Traits.drift(k.id * F.size + rank)
			u, v = u + dx, v + dz
		end
		c[i - 2], c[i - 1], c[i] = s, u, v
		return s, u, v
	end
	return s, c[i - 1], c[i]
end

-- Where a block's rank-th place is, world x, z.
function Bugs.place(k, rank: number): (number, number)
	local s, u, v = Bugs.spot(k, rank)
	if s == 0 then
		return u, v
	end
	local p = Surfaces.frame(s, u, v, 0).Position
	return p.X, p.Z
end

-- Every regiment member keeps a physical slot relative to the moving line.
-- A translation moves the whole regiment without touching the individual ranks.
local function regimentSlot(r, rank)
	local army, files = r.army, r.files
	local size = army.blockSize or F.size
	local chunk, slot = (rank-1)//size, (rank-1)%size
	local a = (chunk%files)/math.max(1,files-1)
	local back = (chunk//files)*math.max(F.lineGap,army.rowDepth or 0) + (slot//F.files)*F.spacing
	local across = (slot%F.files-(F.files-1)/2)*F.spacing
	return r.x1+(r.x2-r.x1)*a-army.fx*back-army.fz*across,
		r.z1+(r.z2-r.z1)*a-army.fz*back+army.fx*across
end

Bugs.regimentSlot = regimentSlot

function Bugs.posOf(b): Vector3
	if b.live then
		return if b.s == 0 then Vector3.new(b.x, Surfaces.ground(b.x, b.z) + b.y + (if b.mount or b.sky then b.hover else 0), b.z) else Surfaces.frame(b.s, b.u, b.v, b.y).Position
	elseif b.block then
		local s, u, v = Bugs.spot(b.block, b.rank)
		return if s == 0 then Vector3.new(u, Surfaces.ground(u, v) + b.y, v) else Surfaces.frame(s, u, v, b.y).Position
	elseif b.regiment then
		local r = b.regiment
		local x, z = regimentSlot(r,b.rank)
		return Vector3.new(x, Surfaces.ground(x, z) + b.y, z)
	end
	return Vector3.zero
end

-- The same, as high as it's flying: where shots leave from and go to. (Blows and blasts go by posOf, so a hero on the
-- ground still reaches a flyer over their head.)
function Bugs.aimOf(b): Vector3
	return Bugs.posOf(b) + Vector3.yAxis * math.max(0, b.live and not b.mount and not b.sky and b.hover or 0) -- (posOf has one on a beast or in the air battle up there)
end

-- Every living bug: live ones, block members kept as numbers, and regiments' members. Builds a list: for once-a-
-- second passes (Director, General, Field), not per tick.
function Bugs.all(): { any }
	-- table.move can grow the destination by exactly one block at a time.
	-- Reserve an upper bound once, including dirty and partially live blocks.
	local size = #Bugs.list
	for _, k in Bugs.blocks do size += #k.members end
	for _, r in Bugs.regiments do size += #r.members end
	local out = table.create(size)
	table.move(Bugs.list, 1, #Bugs.list, 1, out)
	for _, k in Bugs.blocks do
		if not k.dirty and not k.hasLive then
			table.move(k.members, 1, #k.members, #out + 1, out)
			continue
		end
		for _, m in k.members do
			if not m.live and m.hp > 0 then
				out[#out + 1] = m
			end
		end
	end
	for _, r in Bugs.regiments do
		for _, m in r.members do
			if m.hp > 0 then
				out[#out + 1] = m
			end
		end
	end
	return out
end

-- Living creeps per owner, numbers included. Walks our side only and builds no list, unlike Bugs.all.
function Bugs.countOwned(): { [any]: number }
	local counts = {}
	local function add(m)
		if m.owner and m.hp > 0 then
			counts[m.owner] = (counts[m.owner] or 0) + 1
		end
	end
	for _, b in Bugs.list do
		add(b)
	end
	for _, k in Bugs.blocks do
		if k.faction == ALLY and k.hasOwner then
			for _, m in k.members do
				if not m.live then
					add(m)
				end
			end
		end
	end
	for _, r in Bugs.regiments do
		if r.faction == ALLY then
			for _, m in r.members do
				add(m)
			end
		end
	end
	return counts
end

function Bugs.canWake(owned: boolean?): boolean
	return #Bugs.list < (if owned then cap else cap - reserve)
end

-- Numbers member -> live bug at its place.
function Bugs.wake(m, action: boolean?): boolean
	if m.live or m.hp <= 0 or not m.block or not Bugs.canWake(action or m.block.owned) then
		return false
	end
	local k = m.block
	local s, u, v = Bugs.spot(k, m.rank)
	if s == 0 then
		goLive(m, u, v)
		m.s, m.u, m.v = 0, nil, nil
	else
		local p = Surfaces.frame(s, u, v, 0).Position
		goLive(m, p.X, p.Z)
		m.s, m.u, m.v = s, u, v
	end
	local t = m.stats.traits
	if t.fly and not t.soars then -- already up, where the clients drew it (BugView), or on foot
		m.hover = if k.flies then t.fly + select(2, Traits.drift(k.id * F.size + m.rank)) else nil
	end
	m.near, m.lastAttack = nil, 0
	-- Combat can run before the next movement pass rebuilds the live flags.
	k.hasLive, k.dirty = true, true
	if Bugs.spatial then Bugs.spatial.wake(k) end
	return true
end

-- Live bug -> numbers at the end of the next tick (Bugs.step frees its id and tells the clients). Not while it's
-- flying or out of its block.
function Bugs.sleep(b)
	if b.live and b.block and not b.air and not b.retreat and b.hp > 0 then
		b.sleep = true
	end
end

-- Live bug -> numbers right now, out of Bugs.list (not mid-tick: from once-a-second passes). For a block joining a
-- regiment (Blocks.luau). Its id goes out as dead in the next packet.
local sleptIds = {} :: { number }
function Bugs.sleepNow(b, index: number?)
	if not b.live then
		return
	end
	local i = index or table.find(Bugs.list, b)
	if i then
		Bugs.list[i] = Bugs.list[#Bugs.list]
		Bugs.list[#Bugs.list] = nil
	end
	Bugs.byId[b.id] = nil
	table.insert(sleptIds, b.id)
	b.live, b.sleep, b.id, b.near, b.stun, b.air = false, nil, 0, nil, nil, nil
	if b.mount then b.mount, b.hover = nil, nil end
end

-- Wakes every numbers member within r of (x, z): a hero's swing or ability is about to hit there (Main, Abilities).
-- Use reserved slots first. At capacity trade distant detail for local attack targets.
function Bugs.awaken(x: number, z: number, r: number)
	local swap = #Bugs.list
	local function exchange()
		-- Never demote a target inside this attack. Walk the list once per cast.
		while swap > 0 do
			local b = Bugs.list[swap]
			swap -= 1
			if b.block and not b.block.owned and not b.air and not b.retreat and not b.stun and b.hp > 0
				and (b.x - x)^2 + (b.z - z)^2 > (r + 10)^2 then
				Bugs.sleepNow(b, swap + 1)
				return true
			end
		end
		return false
	end
	local reach = r + F.files * F.spacing -- a block's front centre can be half its width from its farthest member
	local nearby = Bugs.blocks
	if Bugs.spatial then
		nearby = Bugs.spatial.query(x,z,reach,{})
		table.sort(nearby,function(a,b) return a.gridSerial < b.gridSerial end)
	end
	for _, k in nearby do
		local dx, dz = k.cx - x, k.cz - z
		if dx * dx + dz * dz < reach * reach then
			for _, m in k.members do
				if not m.live and m.hp > 0 then
					local mx, mz = Bugs.place(k, m.rank)
					if (mx - x) ^ 2 + (mz - z) ^ 2 < r * r then
						if #Bugs.list >= cap and not exchange() then return end
						Bugs.wake(m, true)
					end
				end
			end
		end
	end
end

-- from (optional): where the hit came from. heft (optional): how heavy the weapon or shell; past the bug's mass it
-- knocks the bug back, away from `from` (Rules.knockback). gore (optional): what it leaves of a bug it kills (Gear.stats);
-- finished: by an execution, so twice as much of it. Returns what it dealt, and whether a hero parried it.
function Bugs.hit(bug, damage: number, ap: number, from: Vector3?, heft: number?, gore: string?, finished: boolean?): (number, boolean?)
	if Bugs.combatPaused or os.clock() < (bug.spared or 0) then return 0 end -- spared: just staggered, or being executed (Defense.open)
	if bug.guise then return Bugs.hurt(bug, damage, ap) end
	local dealt = Rules.damage(damage, ap, bug.stats.light, bug.stats.heavy)
	if bug.regiment and dealt >= bug.hp then bug.regiment.dirty = true end
	if bug.training then
		local p=bug.training
		p:SetAttribute("DrillDamage",(p:GetAttribute("DrillDamage") or 0)+dealt)
		return dealt
	end
	bug.hp -= dealt -- removed at the end of step()
	if not bug.live then -- numbers: its block drops it next tick; nothing to throw
		if bug.block then
			bug.block.dirty = true
			if Bugs.spatial then Bugs.spatial.wake(bug.block) end
		end
		return dealt
	end
	if from and heft then
		Bugs.knock(bug, from, Rules.knockback(heft, bug.stats.mass)) -- a killing hit still throws it (as a corpse)
	end
	if bug.hp <= 0 then
		if not bug.killed then -- (what killed it, not what hits the body)
			bug.gore, bug.finished = gore, finished
			local dx, dz = bug.x - (if from then from.X else bug.x), bug.z - (if from then from.Z else bug.z)
			local d = math.sqrt(dx * dx + dz * dz)
			bug.way = if d > 0.01 and bug.s == 0 then Vector3.new(dx / d, 0, dz / d) else nil -- which way its body falls
		end
		bug.killed = true -- leaves a body (Fx.die); bugs removed by a reset just vanish
	end
	return dealt
end

-- The match's score: a hit by a creep of `owner`'s (a player, or the army table of his that it's in, Wing.luau) dealt `dealt` to `bug`.
-- It counts if that killed it; owners who aren't players (the General, AI heroes) have no score.
function Bugs.credit(owner: any, bug, dealt: number)
	owner = if type(owner) == "table" then owner.king else owner
	if typeof(owner) == "Instance" and dealt > 0 and bug.guise and bug.hp > 0 then
		HeroBody.credit(bug.guise.hum, function() -- a hero dies later (HeroBody.hurt)
			Score.kill(owner, bug)
		end)
	elseif typeof(owner) == "Instance" and dealt > 0 and bug.hp <= 0 and bug.hp + dealt > 0 then
		Score.kill(owner, bug)
	end
end

-- Shot `s` with whose kills it makes on it (master); `s` itself when no player's.
function Bugs.owned(s, owner: any)
	owner = if type(owner) == "table" then owner.king else owner
	if typeof(owner) ~= "Instance" then
		return s
	end
	s = table.clone(s)
	s.master = owner
	return s
end

-- Knockback: the bug is thrown `dist` studs away from `from` in an arc (Bugs.step flies it), bowling over the bugs
-- it passes through low. A bug in the air doesn't walk, fight or block anyone.
-- time (optional): seconds in the air, for a jump (Leap) rather than a blow: it lands softly.
local GRAVITY = 80 -- studs/s², for arcs only: bugs aren't physics
function Bugs.knock(bug, from: Vector3, dist: number, time: number?)
	if dist < 0.1 or bug.stats.static or bug.guise or not bug.live then
		return
	end
	local h0 = 0
	if bug.s ~= 0 then -- knocked off a wall or roof: it falls (Climb.off), thrown out from a wall
		local out
		h0, out = Climb.off(bug)
		if out.X * out.X + out.Z * out.Z > 0.25 then
			from = Vector3.new(bug.x - out.X, 0, bug.z - out.Z)
		end
	elseif bug.mount then -- off a beast's side; on its back it keeps its feet, unless that killed it
		if bug.hp > 0 and bug.mount.n.Y >= Scale.TOP then
			return
		end
		h0, bug.mount, bug.hover = bug.hover, nil, nil
	elseif bug.stats.traits.fly and not bug.air then -- knocked out of the sky: it takes off again once it lands
		h0, bug.hover = bug.hover or 0, nil
	end
	local dx, dz = bug.x - from.X, bug.z - from.Z
	local d = math.sqrt(dx * dx + dz * dz)
	if d < 0.01 then -- hit from right on top of it: out any way
		local a = math.random() * 2 * math.pi
		dx, dz, d = math.cos(a), math.sin(a), 1
	end
	local t = time or math.clamp(0.25 + dist * 0.025, 0.3, 0.9) -- seconds in the air: longer throws fly longer
	local air = bug.air
	bug.air = {
		vx = dx / d * dist / t, vz = dz / d * dist / t, vy = GRAVITY * t / 2,
		h = if air then air.h else h0, bowled = if air then air.bowled else {}, -- bowled: bugs it already hit
		top = if air then air.top else h0, -- the highest it's been, for fall damage
		soft = time ~= nil, -- no fall damage
	}
end

-- A live bug sent straight up (vy > 0) or down (vy < 0) from wherever it is in the air, landing as a knocked bug does
-- (fall damage from its highest point). Flying Thunder God (Abilities) keeps its target in the air with it.
function Bugs.lift(bug, vy: number)
	if not bug.live or bug.stats.static or bug.guise then
		return
	end
	local air, h0 = bug.air, 0
	if (bug.mount or bug.stats.traits.fly) and not air then
		h0, bug.mount, bug.hover = bug.hover or 0, nil, nil
	end
	bug.air = { vx = 0, vz = 0, vy = vy, h = if air then air.h else h0, bowled = if air then air.bowled else {}, top = if air then air.top else h0 }
end

-- Counter (Kleet, Abilities): by Humanoid, until when the next melee hit is struck back at `mul` its damage. Shots
-- in that time fly back (impact, below).
Bugs.counters = setmetatable({}, { __mode = "k" }) :: { [Humanoid]: { untilT: number, mul: number } } -- weak: dead heroes drop out
function Bugs.countered(target, attacker, dmg: number, s): boolean
	local c = Bugs.counters[target.hum]
	if not (c and os.clock() < c.untilT) then
		return false
	end
	Bugs.counters[target.hum] = nil
	local dealt = Bugs.hit(attacker, dmg * c.mul, s.ap, target.root.Position, (s.heft or 1) + 10)
	Bugs.credit(Players:GetPlayerFromCharacter(target.hum.Parent), attacker, dealt)
	Fx.ring(target.root.Position, 4, Color3.fromRGB(255, 230, 120))
	return true
end

-- A hero stopped in its tracks for t seconds. WalkSpeed set here reaches a player's own client too.
local function stagger(hum: Humanoid, t: number)
	if t <= 0 or hum:GetAttribute("Downed") then
		return
	end
	local base = hum:GetAttribute("BaseWalk") or hum.WalkSpeed
	local stop = math.max(hum:GetAttribute("StunUntil") or 0, os.clock() + t)
	hum:SetAttribute("BaseWalk", base)
	hum:SetAttribute("StunUntil", stop)
	hum.WalkSpeed = 0
	task.delay(stop - os.clock(), function()
		if os.clock() >= (hum:GetAttribute("StunUntil") or 0) - 0.01 then -- not staggered again since
			hum.WalkSpeed = hum:GetAttribute("BaseWalk") or base -- Charge (Abilities) may have changed it meanwhile
		end
	end)
end

Bugs.stagger = stagger

function Bugs.order(owner: any, rally: Vector3?)
	for _, b in Bugs.list do
		if b.owner == owner then
			b.rally = rally
			b.exact = false
			b.hold, b.patrol, b.attackT = nil, nil, nil -- Strategic View's orders end
		end
	end
end

-- Living bugs of a faction, numbers and regiments included.
function Bugs.count(faction: string): number
	local n = 0
	for _, b in Bugs.list do
		if b.faction == faction and b.hp > 0 and not b.raised then -- (an outpost's gun is no troop: a wave ends with it standing)
			n += 1
		end
	end
	for _, k in Bugs.blocks do
		if k.faction == faction then
			if not k.dirty and not k.hasLive then
				n += #k.members
				continue
			end
			for _, m in k.members do
				if not m.live and m.hp > 0 then
					n += 1
				end
			end
		end
	end
	for _, r in Bugs.regiments do
		if r.faction == faction then
			n += r.count
		end
	end
	return n
end

function Bugs.usedSlots(owner: any): { [number]: boolean }
	local used = {}
	for _, b in Bugs.list do
		if b.owner == owner and b.hp > 0 then
			used[b.slot] = true
		end
	end
	return used
end

function Bugs.removeOwner(owner: any)
	-- Its own, and those in its blocks (Wing.luau). A king's army outlives him.
	local function its(b): boolean
		local o = b.owner
		return o ~= nil and (o == owner or (type(o) == "table" and o.escort == true and o.king == owner))
	end
	for _, b in Bugs.list do
		if its(b) then
			b.hp = 0
		end
	end
	for _, k in Bugs.blocks do
		if k.hasOwner then
			for _, m in k.members do
				if not m.live and its(m) then
					m.hp = 0
					k.dirty = true
				end
			end
			if k.dirty and Bugs.spatial then Bugs.spatial.wake(k) end
		end
	end
end

function Bugs.clear(keepPractice: boolean?)
	folder:SetAttribute("Cleared", (folder:GetAttribute("Cleared") or 0) + 1) -- clients clear the bodies away
	Mounds.clear()
	Fx.bury()
	Flight.clear()
	for _, b in Bugs.list do
		if keepPractice and typeof(b.owner)=="Instance" and b.owner:GetAttribute("Mode")=="ProvingGrounds" then continue end
		b.hp = 0
	end
	for _, k in Bugs.blocks do
		for _, m in k.members do
			m.hp = 0
		end
		k.dirty = true
		if Bugs.spatial then Bugs.spatial.wake(k) end
	end
	for _, r in Bugs.regiments do
		r.gone = true -- Blocks drops it and tells the clients
	end
end

local function rootOf(owner: any?): (BasePart?, Humanoid?)
	local char = owner and owner.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum and hum.Health > 0 then
		return char:FindFirstChild("HumanoidRootPart") :: BasePart?, hum
	end
	return nil,nil
end

-- Kingswrath's cost (Abilities), by Humanoid: until when its hero's light and heavy armor are multiplied by these, and
-- the keywords it has meanwhile.
Bugs.tired = setmetatable({}, { __mode = "k" }) :: { [Humanoid]: { untilT: number, light: number, heavy: number, keywords: { string } } }
local function asTired(hum: Humanoid?, hero)
	local w = hum and Bugs.tired[hum]
	if not w or os.clock() >= w.untilT then
		return hero
	end
	local h = table.clone(hero)
	h.lightArmor, h.heavyArmor, h.keywords = hero.lightArmor * w.light, hero.heavyArmor * w.heavy, w.keywords
	return h
end

-- Every living hero, players' and AI: { owner, root, hum, hero, mode }. want (optional): only those whose hero passes.
-- Passive movement checks need the humanoid only. Avoid allocating full
-- combat records or cloning tired stats every heartbeat.
function Bugs.visitHumanoids(want,visit,now)
	for _,plr in Players:GetPlayers() do
		if not plr:GetAttribute("InHub") and want(Armory.hero(plr)) then
			local root,hum=rootOf(plr)
			if root then visit(plr,hum,now) end
		end
	end
	for _,ai in Bugs.aiHeroes do
		if want(ai.hero) then
			local root,hum=rootOf(ai)
			if root then visit(ai,hum,now) end
		end
	end
	for _,ai in Bugs.foeHeroes do
		if want(ai.hero) then
			local root,hum=rootOf(ai)
			if root then visit(ai,hum,now) end
		end
	end
end

function Bugs.heroes(want: ((any) -> boolean)?): { any }
	local out = {}
	for _, plr in Players:GetPlayers() do
		if plr:GetAttribute("InHub") or plr:GetAttribute("Riding") or plr:GetAttribute("Revelation") == "defend" then continue end -- (those stand in Bugs.list, Rivals.luau; riding: Transport.luau)
		local hero = Armory.hero(plr)
		if want and not want(hero) then continue end
		local root,hum = rootOf(plr)
		if root and (root.Position.Y >= Bugs.HIGH) == Surfaces.aloft then
			table.insert(out, { owner = plr, root = root, hum = hum, hero = asTired(hum, hero), mode = plr:GetAttribute("Mode") })
		end
	end
	for _, ai in Bugs.aiHeroes do
		if want and not want(ai.hero) then continue end
		local root,hum = rootOf(ai)
		if root then
			table.insert(out, { owner = ai, root = root, hum = hum, hero = asTired(hum, ai.hero), mode = "Onslaught" })
		end
	end
	return out
end

-- Rows of ten (a hero commands up to 100), used around a rally point (creeps with their hero: Follow.luau).
-- Past 100 (the Ant Captain's platoons, up to 2,000), rows of 40 behind those, so his army isn't 700 studs long.
local function slotOffset(slot: number): Vector3
	if slot > 100 then
		local k = slot - 101
		return Vector3.new((k % 40 - 19.5) * 3.5, 0, 5 + (10 + k // 40) * 3.5)
	end
	local col, row = (slot - 1) % 10, (slot - 1) // 10
	return Vector3.new((col - 4.5) * 3.5, 0, 5 + row * 3.5)
end

local function cellKey(cx: number, cz: number): number
	return cx * 100003 + cz -- unique while |cz| < 50,000 cells, far past any map
end

-- Hitboxes: every bug and hero keeps out of every other, either side. A fine grid of all bugs (HIT studs a cell)
-- keeps each check to the few bugs around.
-- shortcut: 3x3 cells of HIT only see 4+ studs around, so two War Snails (or a hero and a snail) can overlap a little;
-- widen HIT if big bugs start stacking.
local HIT = 4
-- How far (dx, dz) (x, z) and (ox, oz) must move apart, all told, to stand `sep` apart; 0, 0 if they already do.
-- Each side takes its share by mass (Rules.share), so heavy bodies shove light ones aside.
local function overlap(x: number, z: number, ox: number, oz: number, sep: number): (number, number)
	local dx, dz = x - ox, z - oz
	local d2 = dx * dx + dz * dz
	if d2 >= sep * sep or d2 < 1e-6 then
		return 0, 0
	end
	local d = math.sqrt(d2)
	local f = (sep - d) / d
	return dx * f, dz * f
end
do
	local dx, dz = overlap(1, 0, 0, 0, 3)
	assert(dx == 2 and dz == 0 and overlap(5, 0, 0, 0, 3) == 0, "overlap")
end

-- A block can be targeted by hundreds of live attackers in one tick.
-- Keep contiguous rank groups so equal distances still favor the first member.
local GROUP_SIZE = 16
local function extendSearch(o)
	local k = o.block
	if not k or k.searchTick ~= stepCount then return end
	if not o.rank or k.members[o.rank] ~= o then
		k.searchTick = nil
		return
	end
	local bounds = k.searchBounds
	local i = (o.rank-1)//GROUP_SIZE*4
	bounds[i+1] = math.min(bounds[i+1],o.px)
	bounds[i+2] = math.max(bounds[i+2],o.px)
	bounds[i+3] = math.min(bounds[i+3],o.pz)
	bounds[i+4] = math.max(bounds[i+4],o.pz)
	local at = k.searchAt
	at[o.rank*3-2],at[o.rank*3] = o.px,o.pz
end

-- Moves a grounded bug by (dx, dz) where another body shoved it.
local function shove(o, dx: number, dz: number)
	if Nav.blocked(o.x + dx, o.z + dz) and not Nav.blocked(o.x, o.z) then
		return -- not into a wall
	end
	o.px += dx
	o.pz += dz
	extendSearch(o)
	o.x += dx
	o.z += dz
end

-- One tick of a knocked-back bug's arc. While low it bowls over each grounded bug it passes through: throws it on
-- (lighter ones further, heavier ones barely) and loses some of its own speed.
local BOWL_HEIGHT = 3 -- studs: higher than this it sails over heads
local BOWL_TIME = 0.25 -- a bowled bug of equal mass is thrown as far as the flier goes in this long
local FALL = 10 -- studs fallen for each point of fall damage (docs/mobility-plan.md section 2)
local function fly(b, dt: number, hits)
	local a = b.air
	local nx, nz = b.x + a.vx * dt, b.z + a.vz * dt
	local groundY = Surfaces.ground(nx, nz) -- (a.h is over the ground under it, so over hills it flies with their rise)
	local y = groundY + a.h + 0.5
	-- Into a wall (with surfaces made, any solid at its height; it can sail over a low one): drops down beside it.
	local into = if Surfaces.list[1] then Surfaces.solidAt(Vector3.new(nx, y, nz)) and not Surfaces.solidAt(Vector3.new(b.x, y, b.z))
		else Nav.blocked(nx, nz) and not Nav.blocked(b.x, b.z)
	if into then
		a.vx, a.vz, nx, nz = 0, 0, b.x, b.z
	end
	local was = a.h
	a.h += a.vy * dt
	a.vy -= GRAVITY * dt
	a.top = math.max(a.top, a.h)
	-- Lands on the first roof under it (one it was above last tick and has come down to), else the ground.
	local roof, ru, rv, ry = nil, 0, 0, 0
	if a.vy < 0 and Surfaces.list[1] then
		roof, ru, rv, ry = Surfaces.below(nx, groundY + was + 0.1, nz)
		if roof and groundY + a.h > ry then
			roof = nil
		end
	end
	if roof or a.h <= 0 then
		b.air = nil -- landed
		local floor = if roof then ry - groundY else 0
		if roof then
			b.s, b.u, b.v = roof.id, ru, rv
		end
		if hits and not a.soft and a.top - floor >= FALL and b.hp > 0 then
			Bugs.hit(b, (a.top - floor) // FALL, math.huge) -- 1 damage a FALL studs, through any armor
		end
	end
	b.x, b.z = nx, nz
	b.px, b.pz = nx, nz
	if hits then extendSearch(b) end
	if not hits or a.h > BOWL_HEIGHT then -- no hits grid: a corpse, which bowls no one
		return
	end
	local m = b.stats.mass
	local hx, hz = nx // HIT, nz // HIT
	for gx = hx - 1, hx + 1 do
		for gz = hz - 1, hz + 1 do
			local cell = hits[cellKey(gx, gz)]
			if cell then
				for _, o in cell do
					if o ~= b and not o.isHero and o.hp > 0 and not o.air and not a.bowled[o] then
						local dx, dz = o.px - nx, o.pz - nz
						local sep = b.radius + o.radius
						if dx * dx + dz * dz < sep * sep then
							a.bowled[o] = true
							local om = o.stats.mass
							local speed = math.sqrt(a.vx * a.vx + a.vz * a.vz)
							Bugs.knock(o, Vector3.new(nx, 0, nz), speed * BOWL_TIME * 2 * Rules.share(om, m))
							if o.air then
								o.air.bowled[b] = true -- so it can't bowl its bowler straight back
							end
							local keep = 1 - 0.5 * Rules.share(m, om)
							a.vx *= keep
							a.vz *= keep
						end
					end
				end
			end
		end
	end
end

-- A live bug's position this tick (its feet), or a numbers member's place in its block; nil for one with neither.
local function xyzOf(o): (number?, number?, number?)
	if o.live then
		return o.px, o.py, o.pz
	elseif o.block then
		-- Several attackers can query the same numerical target in a tick.
		-- Its block has already moved and won't move again during targeting.
		if o.measured ~= stepCount then
			local s, u, v = Bugs.spot(o.block, o.rank)
			if s == 0 then
				o.px, o.py, o.pz = u, Surfaces.ground(u, v), v
			else
				local p = Surfaces.frame(s, u, v, 0).Position
				o.px, o.py, o.pz = p.X, p.Y, p.Z
			end
			o.measured = stepCount
		end
		return o.px, o.py, o.pz
	end
	return nil, nil, nil
end

-- Build lazily on a repeated search. Dead members can only make a box
-- looser. Knockback and shoves expand it before the next lookup.
-- hint (optional): who the asker found last time, else whoever the last asker found: nobody further than that one needs a look.
local function nearestMember(t, px, py, pz, limit, hint)
	local list = t.members
	local count = #list
	local bounds,at -- at: x, y, z of each member in turn, so a search reads no member it doesn't pick
	if count >= 64 then
		if t.searchTick == stepCount and t.searchList == list and t.searchCount == count then
			bounds,at = t.searchBounds,t.searchAt
		elseif t.queried and t.queried >= stepCount - 2 then -- searched already, this tick or lately: it will be again
			t.queried = stepCount
			bounds,at = t.searchBounds or {}, t.searchAt or {}
			t.searchBounds, t.searchAt, t.searchTick, t.searchList, t.searchCount = bounds, at, stepCount, list, count
			local most = t.searchHp or {} -- of each group, the most HP any has to its name (toughest)
			t.searchHp = most
			local i = 0
			for first = 1, count, GROUP_SIZE do
				local x0,x1,z0,z1 = math.huge,-math.huge,math.huge,-math.huge
				local hp = 0
				for j = first, math.min(first+GROUP_SIZE-1,count) do
					local m = list[j]
					local x,y,z
					if m.hp > 0 then
						if m.live then x,y,z = m.px,m.py,m.pz else x,y,z = xyzOf(m) end
					end
					at[j*3-2],at[j*3-1],at[j*3] = x or math.huge,y or 0,z or 0 -- nobody's nearest, if it's dead or nowhere
					if x then
						hp = math.max(hp,m.stats.hp)
						if x < x0 then x0 = x end
						if x > x1 then x1 = x end
						if z < z0 then z0 = z end
						if z > z1 then z1 = z end
					end
				end
				bounds[i+1],bounds[i+2],bounds[i+3],bounds[i+4] = x0,x1,z0,z1
				most[i//4+1] = hp
				i += 4
			end
		else
			t.queried = stepCount
		end
	end
	local best
	local known = -1 -- the hint's distance; the first in rank as near as that still wins
	if bounds then
		if not hint or list[hint.rank] ~= hint or hint.hp <= 0 then hint = t.found end
		if hint and list[hint.rank] == hint and hint.hp > 0 then
			local dx,dy,dz = px-hint.px,py-hint.py,pz-hint.pz
			local d = dx*dx + dy*dy + dz*dz
			if d < limit then known,limit = d,d end
		end
	end
	local stride = if bounds then GROUP_SIZE else math.max(1,count)
	local i = 0
	for first = 1, count, stride do
		if bounds then
			i += 4
			local dz = bounds[i-1]-pz
			if dz < 0 then dz = math.max(0,pz-bounds[i]) end
			local d = dz*dz
			if d >= limit and (best or d > known) then continue end -- most rows
			local dx = bounds[i-3]-px
			if dx < 0 then dx = math.max(0,px-bounds[i-2]) end
			d += dx*dx
			if d >= limit and (best or d > known) then continue end
			local a = first*3-2
			for j = first, math.min(first+GROUP_SIZE-1,count) do
				local dx,dy,dz = px-at[a],py-at[a+1],pz-at[a+2]
				a += 3
				local d = dx*dx + dy*dy + dz*dz
				if (d < limit or (d == known and not best)) and list[j].hp > 0 then best,limit = list[j],d end
			end
			continue
		end
		for j = first, math.min(first+stride-1,count) do
			local m = list[j]
			if m.hp <= 0 then continue end
			local x,y,z = m.px,m.py,m.pz
			if not m.live then
				if not m.block then continue end
				x,y,z = xyzOf(m)
			end
			if x then
				local dx,dy,dz = px-x,py-y,pz-z
				local d = dx*dx + dy*dy + dz*dz
				if d < limit or (d == known and not best) then best,limit = m,d end
			end
		end
	end
	if best then t.found = best end
	return best,limit
end

-- A sniper's pick (Traits.focus): of the members within reach (r2, squared) of (px, py, pz), the one with the most HP to
-- its name, the nearest of equals; `near`, at near2, if none is.
local function toughest(t, px: number, py: number, pz: number, r2: number, near, near2: number): (any, number)
	local members = t.members
	local best, best2, most = near, near2, 0
	if t.searchTick == stepCount and t.searchList == members and t.searchCount == #members then -- nearestMember has just been over them
		local bounds, at, hps = t.searchBounds, t.searchAt, t.searchHp
		for g = 1, (#members - 1) // GROUP_SIZE + 1 do
			local hp, i = hps[g], g * 4
			local dx, dz = math.max(0, bounds[i - 3] - px, px - bounds[i - 2]), math.max(0, bounds[i - 1] - pz, pz - bounds[i])
			local d2 = dx * dx + dz * dz
			if hp < most or d2 > r2 or (hp == most and d2 >= best2) then
				continue
			end
			for j = (g - 1) * GROUP_SIZE + 1, math.min(g * GROUP_SIZE, #members) do
				d2 = (px - at[j * 3 - 2]) ^ 2 + (py - at[j * 3 - 1]) ^ 2 + (pz - at[j * 3]) ^ 2
				if d2 <= r2 then
					local m = members[j]
					hp = m.stats.hp
					if m.hp > 0 and (hp > most or (hp == most and d2 < best2)) then
						best, best2, most = m, d2, hp
					end
				end
			end
		end
		return best, best2
	end
	for _, m in members do
		local mx, my, mz
		if m.hp > 0 and m.stats.hp >= most then
			if m.live then
				mx, my, mz = m.px, m.py, m.pz
			else
				mx, my, mz = xyzOf(m)
			end
		end
		if mx then
			local d2 = (px - mx) ^ 2 + (py - (my :: number)) ^ 2 + (pz - (mz :: number)) ^ 2
			if d2 <= r2 and (m.stats.hp > most or d2 < best2) then
				best, best2, most = m, d2, m.stats.hp
			end
		end
	end
	return best, best2
end

-- How high a live bug flies now (its Traits.fly), or nil for one on foot: as its block does (k.flies), but for one that soars. On its own, only it, a
-- bomber and an escort of a hero in the air (b.aloft, Abilities) fly.
local function wingsOf(b): number?
	local t = b.stats.traits
	if not t.fly or t.soars or (b.aloft or 0) > 0 then
		return t.fly
	end
	local up
	if b.block then
		up = b.block.flies
	else
		up = t.bomber
	end
	return if up then t.fly else nil
end

local CLEAR = 3 -- studs up from which a flyer bumps nobody on the ground, and is Vulnerable
-- Whether a bug, live or numbers, is in the air on its wings, and so Vulnerable (Traits.exposed).
function Bugs.aloft(o): boolean
	if not o.stats.traits.fly then
		return false
	elseif o.live then
		return (o.hover or 0) >= CLEAR
	end
	return o.block ~= nil and o.block.flies == true
end

local function inSight(b, target, isBug: boolean): boolean
	local to = if isBug then Bugs.aimOf(target) elseif target.root then target.root.Position else target.pos
	return Surfaces.clear(Bugs.aimOf(b), to)
end

-- Whether b can land a hit on target from where it stands (section 6): a shot needs a clear line to it, a bite the two
-- on the same surface or on two linked across an edge.
local function canHit(b, target, isBug: boolean): boolean
	if b.stats.ranged then
		return inSight(b, target, isBug)
	elseif isBug and not wingsOf(b) then
		return Surfaces.touching(b.s, if target.live then target.s elseif target.block then (Bugs.spot(target.block, target.rank)) else 0)
	end
	return true -- a hero or the stash, or on the wing: 3D reach is enough
end

local Defense = require(script.Parent.Defense)
local Web, Moves = require(ReplicatedStorage.Shared.Web), require(ReplicatedStorage.Shared.Moves)
-- A web from b's next hand at what it's fighting (s.web: the Spider Lord). Whoever it reaches is stuck for Web.STUN seconds, unless a
-- wall is in the way by then, or a hero blocks, parries or dodges it.
local WRISTS = { "webRight", "webLeft", "webRightMid", "webLeftMid", "webRightLow", "webLeftLow" }
Bugs.WRISTS = WRISTS -- (a hero's too: Abilities)
function Bugs.web(b, target, isBug: boolean)
	b.wrist = (b.wrist or 0) % #WRISTS + 1
	local from, to = Bugs.aimOf(b), if isBug then Bugs.aimOf(target) else target.root.Position
	Fx.web(from, to, b.id, WRISTS[b.wrist], if isBug then target.id else target.root.Parent)
	local time = Moves.WEB + (to - from).Magnitude / Web.SPEED
	if not isBug then
		Defense.projectile(target.hum, time)
	end
	task.delay(time, function()
		local now = os.clock()
		if Bugs.combatPaused or b.hp <= 0 or not b.live or (b.stun and now < b.stun) then
			return
		elseif isBug then
			if target.hp > 0 and target.live and canHit(b, target, true) then
				target.stun = math.max(target.stun or 0, now + Web.STUN)
			end
		elseif target.root.Parent and target.hum.Health > 0 and canHit(b, target, false) and not Defense.absorb(target.hum, 1, stagger, 0) then
			stagger(target.hum, Web.STUN)
		end
	end)
end

-- PVP. A hero one of the other side can strike is a bug with a guise, { hum, root, hero }: the body it stands for, which takes its hits. The enemy's AI
-- heroes stand in Bugs.list as these (AiHeroes.luau moves them), so our troops, guns and heroes fight them as any bug. Ours are made into them for one
-- blow (Bugs.targets).
-- Bugs.truce: heroes can't hurt each other (a Revelation with PVP off), though both sides' soldiers still can.
Bugs.truce = false
function Bugs.sideOf(owner: any): string
	if typeof(owner) == "Instance" then
		return if owner:GetAttribute("Revelation") == "defend" then "Enemy" else ALLY
	end
	return owner and owner.faction or ALLY
end
-- The bug standing where the hero does, its middle his.
function Bugs.embody(b)
	local root = b.guise.root
	local p = root.Position
	local ground = Surfaces.ground(p.X, p.Z)
	local up = p.Y - HERO_FEET - ground
	b.x, b.z, b.size, b.radius = p.X, p.Z, root.Size, math.max(root.Size.X, root.Size.Z) / 2
	b.y = HERO_FEET
	b.hover = if up > 1 then up else nil
end
-- listed: it takes the field, in Bugs.list, till its hp is gone.
function Bugs.guise(faction: string, hum: Humanoid, root: BasePart, hero, listed: boolean?)
	local s = table.clone(Units.byName["Enemy Hero"])
	s.hp, s.light, s.heavy, s.mass, s.speed, s.keywords = hero.hp, hero.lightArmor, hero.heavyArmor, hero.mass, hero.speed, hero.keywords
	local p = root.Position
	local b = if listed then Bugs.spawn(faction, s, p) else newBug(faction, s)
	b.guise, b.live, b.worn = { hum = hum, root = root, hero = hero }, true, true -- worn: no execution, whose prompt needs a bug the clients know
	b.hp = hum.Health
	b.seen = b.hp
	Bugs.embody(b)
	return b
end
-- Every bug `owner`'s blows may reach, his own side's still among them.
local guises = setmetatable({}, { __mode = "k" }) -- Humanoid -> its guise, the same one every time, so a blow that looks twice knows whom it has struck
function Bugs.targets(owner: any): { any }
	local ours = Bugs.sideOf(owner) == ALLY
	if ours and not Bugs.truce then
		return Bugs.list
	end
	local out = {}
	for _, b in Bugs.list do
		if not (b.guise and Bugs.truce) then
			table.insert(out, b)
		end
	end
	for _, h in if ours or Bugs.truce then {} else Bugs.heroes() do
		if h.mode ~= "ProvingGrounds" and h.mode ~= "Tutorial" then
			local b = guises[h.hum]
			if b then
				b.hp, b.guise.hero = h.hum.Health, h.hero
				Bugs.embody(b)
			else
				b = Bugs.guise(ALLY, h.hum, h.root, h.hero)
				guises[h.hum] = b
			end
			table.insert(out, b)
		end
	end
	return out
end
function Bugs.hurt(b, damage: number, ap: number): (number, boolean?)
	local hum = b.guise.hum
	local hero = if b.id == 0 then b.guise.hero else asTired(hum, b.guise.hero) -- (Bugs.heroes has seen to our own)
	local dealt = Rules.damage(damage, ap, hero.lightArmor, hero.heavyArmor) * hero.toughness
	if hum.Health <= 0 then
		return 0
	end
	local absorbed, parried = Defense.absorb(hum, dealt, stagger)
	if absorbed then
		return 0, parried
	end
	dealt = HeroBody.hurt(hum, dealt)
	b.hp = hum.Health
	b.seen = b.hp
	return dealt
end
-- Where a shell aimed at p goes off: on the ground there; the mega map's isn't in Surfaces, so up there at p itself.
function Bugs.floorAt(p: Vector3): Vector3
	return Vector3.new(p.X, Surfaces.ground(p.X, p.Z) + 0.3, p.Z)
end

-- Each delay has its own FIFO so shots never wait behind melee.
local shots, blows = {head=1,tail=0}, {head=1,tail=0}

local function land(w)
	if Bugs.combatPaused then return end
	local b, s, target, dmg = w.b, w.s, w.target, w.dmg
	if b.hp <= 0 or not b.live then
		return -- killed mid-swing, or back to numbers (nowhere to swing from)
	elseif os.clock() < math.max(b.open or 0, b.spared or 0) then
		return -- staggered mid-swing (Defense.open)
	end
	if s.ranged then
		Bugs.fire(b, target, w.isBug)
		return
	elseif os.clock() < (b.noMelee or 0) then
		return -- just parried
	end
	if w.isBug then
		if target.guise and HeroBody.pounce(target.guise.hum) then
			return
		end
		if target.hp > 0 then
			local dealt = Bugs.hit(target, dmg, s.ap, Bugs.posOf(b), s.heft, s.gore)
			if b.owner then
				Bugs.credit(b.owner, target, dealt)
			end
		end
	elseif target.hum then
		if target.hum.Health > 0 then
			if not target.root.Parent or (target.root.Position-Bugs.posOf(b)).Magnitude > s.range*(b.rangeMul or 1)+1 or HeroBody.pounce(target.hum) then return end
			local absorbed, parried = Defense.absorb(target.hum,Rules.damage(dmg,s.ap,target.hero.lightArmor,target.hero.heavyArmor)*target.hero.toughness,stagger)
			if parried and s.hp < Defense.TOUGH and not s.girth then
				Defense.open(b)
			elseif parried then
				b.noMelee = os.clock() + Defense.LOCK -- too tough to stagger
			end
			if absorbed then return end
			if Bugs.countered(target, b, dmg, s) then
				return
			end
			HeroBody.hurt(target.hum, Rules.damage(dmg, s.ap, target.hero.lightArmor, target.hero.heavyArmor) * target.hero.toughness)
		end
	elseif target.stash then
		Bugs.onStashHit(dmg)
	end
end

local function drain(swings,now)
	local swingHead,swingTail=swings.head,swings.tail
	while swingHead <= swingTail and swings[swingHead].at <= now do
		local w = swings[swingHead]
		swings[swingHead] = nil
		swingHead += 1
		-- One swing's error mustn't stop the rest landing (each had its own thread before): report it and go on.
		local ok, err = pcall(land, w)
		if not ok then
			task.spawn(error, err, 0)
		end
	end
	if swingHead > swingTail then
		swingHead, swingTail = 1, 0
	end
	swings.head,swings.tail=swingHead,swingTail
end
RunService.Heartbeat:Connect(function()
	local now=os.clock()
	drain(shots,now)
	drain(blows,now)
end)

-- Flyers (Traits.fly).
local CLIMB = 24 -- studs a second they rise and drop
local DIVE = 8 -- studs along the ground to its enemy from which one without a gun comes down to fight
local DART = 2.5 -- times its pace a flyer dodges at
local BREAK = 3 -- times as hard as it usually can a dragonfly turns to dodge
local LOOK = 8 -- studs ahead it looks for a roof to rise over
local function topAt(x: number, z: number): number -- world height of the highest roof there, or the ground
	local _, _, _, y = Surfaces.below(x, 1000, z)
	return math.max(Surfaces.ground(x, z), y)
end

-- Runs at 10 Hz over every bug, so it's kept lean: no bug scans for targets (its general hands it one, Field.target),
-- distances are compared squared (no Vector2s), and each owner's hero is looked up once per tick, not once per creep.
local UPSTAIRS = 5 -- studs over the ground a goal must be for a bug to climb to it rather than walk round

local planes = {} -- every dragonfly in the air this tick
local airTurn = {} -- faction -> whether its last block of winged shooters was one that flies: they take turns
local stepMs = 0 -- smoothed cost of a tick, shown by the stress-test readout

-- Scratch tables kept from tick to tick and cleared, not rebuilt, so a big battle makes less garbage. Each is used
-- only within the tick (snapshots are packed into a new buffer before they go), so nothing sees one reused.
-- Grids: cell key -> list; their emptied lists wait in a pool for the next tick's cells.
local function cellIn(grid, pool, key)
	local cell = grid[key]
	if not cell then
		local n = #pool
		cell = pool[n] or {}
		pool[n] = nil
		grid[key] = cell
	end
	return cell
end
local function emptyGrid(grid, pool)
	for _, cell in grid do
		table.clear(cell)
		pool[#pool + 1] = cell
	end
	table.clear(grid)
end
local SNARED = 0.4 -- of its pace a bug, a block or a hero in a web on the ground keeps (Bugs.snag)
local hits, hitPool = {}, {} -- HIT cell key -> bugs (and heroes), every faction
local roots = {} -- owner -> root part, or false
local turnOf = {} -- the live bugs as the tick began, in the order they take their turns
local dead = {} -- reused only after the last snapshot has drained
local groundOf, drillAt, moundsAt, groundTurn = nil, nil, 0, 0 -- the ground b.gy and b.goalY were read off (World.luau swaps the whole list for a new map)

local function moveFormations(dt: number, splitMotion: boolean)
	-- Blocks: drop the fallen (in order, so the back rank steps up into the gaps), then move each toward where its
	-- general sent it, as fast as its slowest bug.
	local moveStart = os.clock()
	local revision = Nav.revision()
	-- Field.target can yield mid-scan. Keep its old array intact on removals.
	local blocks = nil
	local phase = ((Bugs.movePhase or 0) + 1) % 3
	Bugs.movePhase = phase
	local spatial, kept, removed = Bugs.spatial, 0, false
	if spatial and (spatial.navRevision ~= revision or (spatial.paused and not Bugs.combatPaused)) then
		spatial.navRevision = revision
		for k in spatial.parked do spatial.wake(k) end
	end
	if spatial then
		spatial.paused = Bugs.combatPaused
		spatial.advanceMotion(phase,dt,Bugs.combatPaused)
	end
	local motion = if spatial then spatial.motion else Bugs.blocks
	local obstacles = spatial and Nav.shortObstacles and Nav.shortObstacles()
	local moved = spatial and spatial.moved
	local parked = spatial and spatial.parked
	local paused = Bugs.combatPaused
	-- Keep the same dt for both batches. Leave room for snapshot capture
	-- and live movement on the second heartbeat.
	local splitAt = if splitMotion and spatial and #motion >= 4096 then math.floor(#motion * (spatial.motionShare or 0.56)) else 0
	local count = #motion
	for index = 1, count do
		local k = motion[index]
		if index == splitAt then
			if _G.profAdd then _G.profAdd("Bugs.formations", os.clock() - moveStart) end
			coroutine.yield(true)
			moveStart = os.clock()
			paused = Bugs.combatPaused
			revision = Nav.revision()
			obstacles = Nav.shortObstacles()
		end
		if spatial then
			kept += 1
			if index ~= kept then motion[kept] = k end
			-- An unobstructed ground rank needs no surface, route, or flight work.
			-- Preserve the existing distant marching cadence and arrival velocity.
			if not k.dirty and not k.hasLive and not k.winged and not k.retreat and not k.nav
				and k.s == 0 and not k.ts and not k.flies and not paused and #k.members > 0 then
				local x,z,tx,tz = k.cx,k.cz,k.tx,k.tz
				local delay = k.marchDelay
				local elapsed = dt+(delay or 0)
				-- Both the direct and routed ground paths stagger these ranks.
				-- Check the deadline before looking up terrain or computing a vector.
				local band = k.band or 0
				if band>=5 and k.marching and not k.fighting and (k.heroD or 0)>400
					and k.id%3~=phase and elapsed<0.25 and (x~=tx or z~=tz) then
					k.marchDelay=elapsed
					continue
				end
				local dx,dz = tx-x,tz-z
				local d2 = dx*dx+dz*dz
				-- Short moves outside the padded obstacle cells require no
				-- route allocation or repeated per-formation terrain probes.
				local clear = obstacles and d2<=1600 and not obstacles[k.fineCell]
				if clear and x==tx and z==tz and k.army and k.army.clash and not k.owned and not k.forming then
					k.route,k.marchDelay,k.flies,k.marching,k.vx,k.vz=nil,nil,false,false,0,0
					parked[k]=true
					kept-=1
					continue
				end
				-- Longer segments can reuse a clear rectangle until an order,
				-- displacement or terrain revision invalidates it.
				local route
				if not clear and d2>0.0001 then
					route = k.clearSegment
					clear = route and route.rev==revision and route.x==x and route.z==z and route.tx==tx and route.tz==tz
					if not clear and Nav.open(x,z,tx,tz) then
						clear = true
						if d2 > (k.speed * 0.5)^2 and k.band == 6 then
							route = route or {}
							route.rev,route.tx,route.tz = revision,tx,tz
							k.clearSegment = route
						else
							route = nil
						end
					end
				end
				if clear and d2>0.0001 then
					if delay then k.marchDelay=nil end
					local speed = (if k.orderSpeed and not k.retreat and not k.owned then (if k.hurry then k.orderSpeed else math.min(k.speed, k.orderSpeed)) else k.speed) * (if k.snared and now < k.snared then SNARED else 1)
					local d,dist=math.sqrt(d2),speed*elapsed
					if dx == 0 then
						if d>dist then tz=z+dz/d*dist end
						k.cz,k.vz=tz,(tz-z)/elapsed
						if k.vx ~= 0 then k.vx=0 end
					else
						if d>dist then tx,tz=x+dx/d*dist,z+dz/d*dist end
						k.vx,k.vz=(tx-x)/elapsed,(tz-z)/elapsed
						k.cx,k.cz=tx,tz
					end
					k.marching=true
					if route then route.x,route.z=tx,tz end
					moved(k,tx,tz)
					if band==6 and d > dist+k.speed*0.3 and k.id%3==phase and not k.fighting and not k.target and not k.owned
						and not k.forming and not spatial.coverage[k.region] then
						spatial.defer(k,phase)
						kept -= 1
					end
					continue
				end
			end
		end
		-- A settled ground block needs no simulation until a move,
		-- terrain edit, promotion or casualty invalidates its resting state.
		if not spatial and k.resting == revision and not k.dirty and not k.hasLive and not k.retreat
			and k.openX == k.cx and k.openZ == k.cz
			and k.cx == k.tx and k.cz == k.tz and not k.ts and #k.members>0 then
			if blocks then blocks[#blocks+1] = k end
			continue
		end
		if not spatial and k.resting then k.resting = nil end
		-- A live member can die or retreat outside Bugs.hit. Check those
		-- changes without rebuilding every unchanged rank and trait.
		if k.hasLive and not k.dirty then
			local any = false
			for _, m in k.members do
				if m.hp <= 0 or m.block ~= k or (m.live and m.retreat) then
					k.dirty = true
					break
				end
				any = any or m.live
			end
			if not any then k.dirty = true end
		end
		-- A block of numbers whose members haven't changed keeps its ranks and speed: no pass over them.
		-- Blocks can report just the number lost at the front. The remaining
		-- ranks share one stat table, so speed, traits and network kinds stand.
		if k.dirty and type(k.dirty) == "number" and not k.hasLive then
			local list, lost = k.members, k.dirty
			local n = #list
			table.move(list, lost + 1, n, 1)
			for i = n - lost + 1, n do list[i] = nil end
			if k.rankOffset then
				k.rankOffset += lost
				local plan, bearer = k.flagPlan, k.bearer
				if plan then
					if k.winged and spatial then spatial.changed(k) end
					if bearer.hp <= 0 then
						k.flagPlan, k.bearer, k.uniform = nil, nil, true
						k.speed, k.climbs = plan.lineSpeed, plan.lineClimbs
						k.winged, k.bombs = plan.lineWinged, plan.lineBombs
					else
						-- Trade only the two seats affected by a banner move.
						local from, to = bearer.rank, math.min(k.seat or F.files//2,#list)
						if from ~= to then
							local other = list[to]
							list[from], list[to] = other, bearer
							other.seatRank, bearer.seatRank = from+k.rankOffset, to+k.rankOffset
						end
						if #list==1 then
							k.speed, k.climbs = plan.flagSpeed, plan.flagClimbs
							k.winged, k.bombs = plan.flagWinged, plan.flagBombs
						end
					end
				end
			else
				for i = 1, n - lost do list[i].rank = i end
			end
			k.dirty = false
		elseif k.dirty then
			-- Mixed edits invalidate the shared displacement. Rebuild
			-- individual ranks below before the block can be queried again.
			k.rankOffset, k.uniformKind, k.flagPlan, k.lineHP = nil, nil, nil, nil
			if spatial and (k.winged or k.flies or k.forming) then spatial.changed(k) end
			k.dirty = false
			local live, slowest, any, climbs, flies, bombs = {}, math.huge, false, true, true, true
			local bearer, common = nil, nil
			for _, m in k.members do
				if m.hp > 0 and m.block == k and (not m.retreat or not m.live) then
					if m.retreat then
						k.retreat = m.retreat -- numbers called back: the whole block marches off (below)
					end
					if #live == 0 then
						common = m.stats
					elseif m.stats ~= common or m.kind ~= live[1].kind then
						common = nil
					end
					live[#live + 1] = m
					if m.rank ~= #live then m.rank = #live end
					if not bearer and BugNet.bears[m.kind] then
						bearer = m
					end
					slowest = math.min(slowest, m.stats.speed)
					any = any or m.live
					climbs = climbs and Climb.climbs(m.stats)
					flies = flies and m.stats.traits.fly ~= nil
					bombs = bombs and m.stats.traits.bomber == true
				end
			end
			if #live > 1 and live[1].stats.flight then -- a block shoots, as far and as hard, as its first member does: never a dragonfly
				for i = 2, #live do
					if not live[i].stats.flight then
						live[1], live[i] = live[i], live[1]
						live[1].rank, live[i].rank = 1, i
						break
					end
				end
			end
			if bearer then -- trades places with whoever has his
				local from, to = bearer.rank, math.min(k.seat or F.files // 2, #live)
				local other = live[to]
				live[from], other.rank = other, from
				live[to], bearer.rank = bearer, to
			end
			k.bearer = bearer
			k.uniform = common ~= nil and not bearer and not any
			k.members = live
			k.searchList = nil -- release the previous roster after casualty compaction
			k.hasLive = any
			k.winged, k.bombs = flies, bombs -- every member can fly; every one is a bomber
			k.climbs = climbs -- every member climbs: it may take routes over surfaces (Routes.steer)
			if #live > 0 then
				k.speed = slowest * 0.9 -- a little slower, so stragglers catch up
			end
		end
		local live = k.members
		if Bugs.combatPaused and #live > 0 and k.army then
			-- Clash owns the movement and snapshot velocity during withdrawal.
			if not k.returningHome then k.vx,k.vz,k.marching = 0,0,false end
			k.fighting = false
			if spatial and k.army.clash and not k.hasLive and not k.owned and not k.forming then
				parked[k] = true
				kept -= 1
			end
			if blocks then blocks[#blocks+1]=k end
			continue
		end
		-- A stationary formation stays on clear ground until construction
		-- changes the grid or its centre moves. Never cache a blocked result.
		if k.cx == k.tx and k.cz == k.tz and #live > 0 and k.s == 0 and not k.ts and not k.retreat
			and not k.winged and not k.flies then
			local known = k.openRevision == revision and k.openX == k.cx and k.openZ == k.cz
			local openCell = obstacles and not obstacles[k.fineCell]
			if known or openCell or not Nav.blocked(k.cx, k.cz) then
				if not known and not openCell then
					k.openRevision, k.openX, k.openZ = revision, k.cx, k.cz
				end
				if k.marchDelay then k.marchDelay = nil end
				if k.marching ~= false or k.flies ~= false or k.route or k.vx ~= 0 or k.vz ~= 0 then
					k.route, k.flies, k.marching, k.vx, k.vz = nil, false, false, 0, 0
				end
				if not spatial then k.resting = revision end
				if spatial and k.army and k.army.clash and not k.hasLive and not k.owned and not k.forming then
					parked[k] = true
					kept -= 1
				end
				if blocks then blocks[#blocks + 1] = k end
				continue
			end
		end
		-- Only stagger distant ground marches. Finish pending time immediately
		-- on contact, promotion or a long frame. Never bank time while idle.
		local oldX,oldZ = k.cx,k.cz
		local elapsed = dt + (k.marchDelay or 0)
		if k.marching and not k.hasLive and not k.fighting and not k.retreat
			and k.band and k.band >= 5 and (k.heroD or 0) > 400 and k.s == 0 and not k.ts
			and not k.winged and #live > 0 and not (k.nav and k.nav.waiting)
			and (k.cx ~= k.tx or k.cz ~= k.tz) and k.id % 3 ~= phase and elapsed < 0.25 then
			k.marchDelay = elapsed
			if blocks then blocks[#blocks + 1] = k end
			continue
		end
		if k.marchDelay then k.marchDelay = nil end
		local dt = elapsed
		-- In the air or on foot (Traits): in the air it goes straight, over whatever is in the way.
		local up = false
		if k.winged and #live > 0 then
			if k.ranged and not k.bombs and k.air == nil then
				airTurn[k.faction] = not airTurn[k.faction]
				k.air = airTurn[k.faction]
			end
			up = k.bombs or (k.ranged and k.air) or (k.leap and not k.retreat) or false
		end
		if k.flies and not up and k.s == 0 then -- landing: in its ranks, on open ground
			k.cx, k.cz = Nav.free(k.cx, k.cz)
			k.nav = nil
		end
		k.flies = up
		k.marching, k.vx, k.vz = false, 0, 0
		if #live > 0 then
			if k.retreat then
				k.tx, k.tz, k.ts = k.retreat.X, k.retreat.Z, nil
			end
			-- Over surfaces (a block of climbers sent onto one, or on one): Routes moves it and says if it marched.
			local over = nil
			local speed = (if k.orderSpeed and not k.retreat and not k.owned then (if k.hurry then k.orderSpeed else math.min(k.speed, k.orderSpeed)) else k.speed) * (if k.snared and now < k.snared then SNARED else 1)
			if k.s ~= 0 or (k.ts or 0) ~= 0 then
				over = Routes.steer(k, speed * dt, dt)
			else
				k.route = nil
			end
			if over ~= nil then
				k.marching = over
			else
				local tx, tz = k.tx, k.tz
				if k.ts and k.foot then -- sent up onto a wall: by its ramp
					tx, tz = k.foot.X, k.foot.Z
				end
				local open = not k.flies and not k.nav and Nav.open(k.cx, k.cz, tx, tz)
				if not open and not k.flies and Nav.blocked(tx, tz) then
					tx, tz = Nav.free(tx, tz) -- sent into a wall: to the open ground beside it, so it can arrive
					if not k.ts then -- (sent onto a roof: it keeps that goal, and walks to beside it first)
						k.tx, k.tz = tx, tz
					end
				end
				local dx, dz = tx - k.cx, tz - k.cz
				local d2 = dx * dx + dz * dz
				k.marching = d2 > 0.0001
				if k.marching then
					local nx, nz
					if open then
						local d, dist = math.sqrt(d2), speed * dt
						if d > dist then
							nx, nz = k.cx + dx / d * dist, k.cz + dz / d * dist
						else
							nx, nz = tx, tz
						end
					elseif k.flies then
						local a = math.min(1, speed * dt / math.sqrt(d2))
						nx, nz = k.cx + dx * a, k.cz + dz * a
					else
						k.nav = k.nav or {}
						nx, nz = Nav.along(k.nav, k.cx, k.cz, tx, tz, speed * dt, k)
						k.marching = nx ~= k.cx or nz ~= k.cz
					end
					k.vx, k.vz = (nx - k.cx) / dt, (nz - k.cz) / dt
					k.cx, k.cz = nx, nz
				elseif k.retreat then
					for _, m in live do
						if not m.live then
							m.hp = 0 -- back at camp: numbers leave the field (no puff, they weren't killed)
						end
					end
					k.dirty = true
				end
			end
		end
		if #live > 0 or k.forming then
			if Bugs.spatial and (k.cx ~= oldX or k.cz ~= oldZ) then Bugs.spatial.update(k) end
			if blocks then blocks[#blocks + 1] = k end
		else
			if spatial then
				kept -= 1
				removed = true
			elseif not blocks then
				blocks = table.create(#Bugs.blocks)
				table.move(Bugs.blocks, 1, index - 1, 1, blocks)
			end
			k.gone = true
			if Bugs.spatial then Bugs.spatial.drop(k) end
			Bugs.blockById[k.id] = nil
			goneBlocks[#goneBlocks + 1] = k
			if k.sound then
				fadeOutMarch(k)
			end
		end
	end
	if spatial then
		-- Orders can wake a parked rank between batches. Carry new entries
		-- over to the next tick without giving them time before their order.
		if #motion > count then
			table.move(motion,count+1,#motion,kept+1)
			kept += #motion-count
		end
		for i=kept+1,#motion do motion[i]=nil end
		if removed then
			blocks = table.create(#Bugs.blocks)
			for _, k in Bugs.blocks do
				if not k.gone then blocks[#blocks+1]=k end
			end
		end
	end
	if blocks then Bugs.blocks = blocks end
	if _G.profAdd then _G.profAdd("Bugs.formations", os.clock() - moveStart) end
	-- End formation movement
end

-- The tick's start: where every bug, hero and the stash is, and the hit grid. Returns the heroes and the stash, the heroes by root part, and the stash's entry.
local function placeAll()
	emptyGrid(hits, hitPool)
	table.clear(roots)
	table.clear(dead)
	table.clear(planes)
	for _, b in Bugs.list do
		if b.hp > 0 then
			b.px, b.pz = b.x, b.z
			-- its feet's world height, for 3D reach (docs/mobility-plan.md section 6)
			local y
			if b.s ~= 0 then
				y = Surfaces.frame(b.s, b.u, b.v, 0).Y
			elseif b.gx == b.x and b.gz == b.z and b.groundTurn == groundTurn then
				y = b.gy
			else
				y = Surfaces.ground(b.x, b.z)
				b.gx, b.gz, b.gy, b.groundTurn = b.x, b.z, y, groundTurn
			end
			b.py = y + (if b.air then b.air.h else b.hover or 0)
			if b.s == 0 and not b.mount and not (b.stats.traits.fly and (b.hover or 0) >= CLEAR) then -- bugs off the ground bump no one yet (Climb.luau)
				local key = b.x // HIT * 100003 + b.z // HIT -- (cellKey written out)
				local h = hits[key] or cellIn(hits, hitPool, key)
				h[#h + 1] = b
			end
			if b.stats.traits.soars and (b.hover or 0) >= CLEAR then
				planes[#planes + 1] = b
			end
		end
	end
	-- Heroes and the stash are few and always checked. hit: a hero's hitbox radius (its root box's footprint).
	local fixed = {}
	for _, h in Bugs.heroes() do
		local p = h.root.Position
		table.insert(fixed, {
			pos = p, px = p.X, py = p.Y - HERO_FEET, pz = p.Z, faction = ALLY, radius = 0, hum = h.hum, hero = h.hero,
			root = h.root, ai = typeof(h.owner) ~= "Instance", hit = math.max(h.root.Size.X, h.root.Size.Z) / 2,
			mass = h.hero.mass,
			aloft = typeof(h.owner) ~= "Instance" and h.hum ~= nil and h.hum:GetAttribute("Flying"), -- an AI hero in the air bumps no one
		})
	end
	local stash = Bugs.stash
	if stash and not Bugs.openBattle then
		table.insert(fixed, { pos = stash.pos, px = stash.pos.X, py = Surfaces.ground(stash.pos.X, stash.pos.Z), pz = stash.pos.Z, faction = ALLY, radius = stash.radius, stash = true })
	end
	local heroAt, stashT = {}, nil -- hero root part -> its entry; the stash entry
	for _, t in fixed do
		if t.root then
			heroAt[t.root] = t
		elseif t.stash then
			stashT = t
		end
	end
	-- Heroes go in the hit grid too, so a bug's hitbox check finds them with the bugs around it.
	for _, t in fixed do
		if t.hum and not t.aloft then
			local hk = cellKey(t.px // HIT, t.pz // HIT)
			local h = cellIn(hits, hitPool, hk)
			h[#h + 1] = { px = t.px, pz = t.pz, radius = t.hit, faction = ALLY, isHero = true, mass = t.mass }
		end
	end
	return fixed, heroAt, stashT
end

-- Squared distance to t's edge: none for one on the beast it's fighting.
local function edge2(b, d2: number, t): number
	return if b.mount and b.mount.t == t.beast then 0 else Rules.edge2(d2, t.stats)
end

-- The hostile bug nearest to b, if it's in sight, and how far that is, squared. k: its block.
local function nearestHostile(b, s, k, px: number, py: number, pz: number)
	-- Staggered: half the bugs pick their nearest hostile from their ordered target each tick and remember it; on the
	-- other tick they only re-measure that one. It's their target if they're free to fight, and their hitbox check below.
	local near, near2 = b.near, s.aggro * s.aggro
	if Bugs.combatPaused or s.stashOnly or b.retreat or (k and k.broken) then -- stash-only bugs ignore other bugs
		near = nil
	elseif (b.phase + stepCount) % 2 == 0 then
		near = nil -- (b.near is still the last one, a head start for nearestMember)
		-- Ordered (docs/band-plan.md section 5): its general (Field.target, once a second) gave its block a target,
		-- or the bug itself if it is loose. A block: the nearest living member, live or numbers.
		-- A bug: that one. No bug scans the area. Distances are 3D (docs/mobility-plan.md section 6).
		local t = if k and not s.flight then k.target or k.foe else b.foe
		if t and not t.gone then
			local far = Traits.exposed(s, if t.members then t.flies else Bugs.aloft(t)) -- a Vulnerable one: seen and shot from further off
			near2 *= far * far
			if t.members then
				near, near2 = nearestMember(t, px, py, pz, near2, b.near)
				if s.traits.focus and near then
					near, near2 = toughest(t, px, py, pz, (s.range * far) ^ 2, near, near2)
				end
			elseif t.hp > 0 then
				local mx, my, mz = xyzOf(t)
				if mx then
					local dx, dy, dz = px - mx, py - my, pz - mz
					local d2 = edge2(b, dx * dx + dy * dy + dz * dz, t)
					if d2 < near2 then
						near, near2 = t, d2
					end
				end
			end
		end
		if s.flight == "runs" then -- a Fighter goes for the enemy's dragonflies before anyone on the ground
			local most = (s.aggro * Traits.VULNERABLE) ^ 2
			for _, o in planes do
				local d2 = (px - o.px) ^ 2 + (py - o.py) ^ 2 + (pz - o.pz) ^ 2
				if o.faction ~= b.faction and o.hp > 0 and d2 < most then
					near, near2, most = o, d2, d2
				end
			end
		end
		b.near = near
	elseif near then
		local mx, my, mz = nil, nil, nil
		if near.hp > 0 then
			if near.live then
				mx, my, mz = near.px, near.py, near.pz
			else
				mx, my, mz = xyzOf(near)
			end
		end
		if mx then
			local dx, dy, dz = px - mx, py - my, pz - mz
			near2 = dx * dx + dy * dy + dz * dz
			if near.stats.girth then near2 = edge2(b, near2, near) end
		else
			near, b.near = nil, nil -- died since; the next scan finds another
		end
	end
	return near, near2
end

-- Moves a flyer up or down toward the height it wants. Returns its throttle: a dragonfly's, slower climbing and landing, faster diving; else 1.
local function flyAt(b, s, k, wings: number, goal: Vector3?, best, bestIsBug: boolean, high: number?, dart: boolean, plane, px: number, py: number, pz: number, dt: number): number
	local throttle = 1
	-- Its height: well over whatever is under it and just ahead; near its enemy, down at that one's level.
	if b.sky then
		b.top = b.sky -- (AirFight.luau)
	elseif not b.top or (b.phase + stepCount) % 2 == 0 then
		b.top = topAt(b.x, b.z)
		if goal then
			local dx, dz = goal.X - b.x, goal.Z - b.z
			local d = math.sqrt(dx * dx + dz * dz)
			if d > 1 then
				local a = math.min(d, LOOK) / d
				b.top = math.max(b.top, topAt(b.x + dx * a, b.z + dz * a))
			end
		end
	end
	local _, rise = Traits.drift(if k then k.id * F.size + b.rank else b.id) -- its own height in the swarm
	local want = b.top + (high or math.max(wings, b.aloft or 0) + rise) + (if dart then b.dodge.up else 0)
	if best and not s.ranged then -- (shooters stay up, over their own line)
		local tx, ty, tz
		if bestIsBug then
			tx, ty, tz = xyzOf(best)
			local t = best.stats.traits
			if t.fly and not t.bomber then
				ty = (py + (ty or py)) / 2 - Traits.LOW -- they meet halfway, so swarms fight in the air
			end
		else
			tx, ty, tz = best.pos.X, best.py, best.pos.Z
		end
		if tx and (tx - px) ^ 2 + ((tz :: number) - pz) ^ 2 < DIVE * DIVE then
			want = math.max(b.top, ty or b.top) + Traits.LOW
		end
	end
	local up = b.hover or 0
	local climb = if plane then Dogfight.CLIMB else CLIMB
	local sink = if plane and high == 0 then Dogfight.SINK else climb
	b.hover = math.max(0, up + math.clamp(want - Surfaces.ground(b.x, b.z) - up, -sink * dt, climb * dt))
	if plane then
		throttle = Dogfight.throttle((b.hover - up) / dt, if high == 0 then b.hover else nil)
	end
	return throttle
end

-- Hitbox: never step inside another bug or a hero, of either side, so forces meet and push rather
-- than walk through each other, and crowds don't stack. The two split the overlap by mass: a heavy
-- bug shoves light ones out of its way, a light one slides round a heavy one. A hero's share of it
-- is moved in the hero pass below. Checked every other tick (opposite the target scan), which is
-- enough at a bug's pace to keep them apart.
local function pushApart(b, s, nx: number, nz: number): (number, number)
	local hx, hz = nx // HIT, nz // HIT
	local radius = b.radius
	for gx = hx - 1, hx + 1 do
		local column = gx * 100003 -- (cellKey written out)
		for gz = hz - 1, hz + 1 do
			local cell = hits[column + gz]
			if cell then
				for _, o in cell do
					local rx, rz = nx - o.px, nz - o.pz
					local r2, sep = rx * rx + rz * rz, radius + o.radius
					if r2 >= sep * sep then
						continue -- most of them
					end
					if o ~= b and not o.air then
						if o.faction ~= b.faction then
							sep = math.min(sep, s.range * 0.8) -- so a melee bug can still hit what it bumps
						end
						if r2 < sep * sep and r2 >= 1e-6 then -- (as overlap)
							local d = math.sqrt(r2)
							local f = (sep - d) / d
							local ox, oz = rx * f, rz * f
							-- A hero's mass counts half against enemies.
							local om = if not o.isHero then o.stats.mass elseif b.faction == ALLY then o.mass else o.mass / 2
							local share = if not o.isHero and o.stats.static then 1 else Rules.share(s.mass, om)
							nx += ox * share
							nz += oz * share
							if not o.isHero and share < 1 then
								shove(o, -ox * (1 - share), -oz * (1 - share))
							end
						end
					end
				end
			end
		end
	end
	return nx, nz
end

local function bumpHeroes(fixed)
	-- Hero hitboxes: a hero and a bug it overlaps split the overlap by mass, the hero's halved against enemies, so
	-- heroes shove troops aside. The bug's share is moved here for every hero; the hero's share here for AI heroes
	-- (the server walks them), and by its own client for a player's (BugView, the same way).
	for _, t in fixed do
		if t.hum and not t.aloft then
			local x, z = t.px, t.pz
			local hx, hz = x // HIT, z // HIT
			for gx = hx - 1, hx + 1 do
				for gz = hz - 1, hz + 1 do
					local cell = hits[cellKey(gx, gz)]
					if cell then
						for _, o in cell do
							if not o.isHero and o.hp > 0 and not o.air then -- heroes bump each other by physics
								local ox, oz = overlap(x, z, o.px, o.pz, t.hit + o.radius)
								if ox ~= 0 or oz ~= 0 then
									local hm = if o.faction == ALLY then t.mass else t.mass / 2
									local share = if o.stats.static then 1 else Rules.share(hm, o.stats.mass)
									if t.ai then
										x += ox * share
										z += oz * share
									end
									if share < 1 then
										shove(o, -ox * (1 - share), -oz * (1 - share))
									end
								end
							end
						end
					end
				end
			end
			if t.ai and (x ~= t.px or z ~= t.pz) then
				t.root.CFrame += Vector3.new(x - t.px, 0, z - t.pz)
			end
		end
	end
end

local function flyCorpses(dt: number)
	-- Corpses fly on; each that lands is the clients' from then on.
	local flying = 0
	for i = 1, #corpses do
		local c = corpses[i]
		fly(c, dt, nil)
		if c.air then
			flying += 1
			corpses[flying] = c
		else
			Fx.die(c, Bugs.posOf(c))
			Mounds.add(c, Bugs.posOf(c))
			Bugs.byId[c.id] = nil
			table.insert(dead, c.id)
		end
	end
	for i = flying + 1, #corpses do corpses[i] = nil end
end

local function clearDead()
	-- Remove the dead (swap-remove, order doesn't matter). One killed mid-throw becomes a corpse instead.
	local i = 1
	while i <= #Bugs.list do
		local b = Bugs.list[i]
		if b.hp <= 0 or b.sleep then
			if b.hp > 0 then
				-- Back to numbers (Bugs.sleep): it stays in its block; clients draw it at its place from now on.
				Bugs.byId[b.id] = nil
				table.insert(dead, b.id)
				b.live, b.sleep, b.id, b.near, b.stun = false, nil, 0, nil, nil
				if b.mount then b.mount, b.hover = nil, nil end
				if b.block then
					b.block.dirty = true
				end
			elseif b.killed and b.air and not b.gore then -- (one cut or smashed comes apart where it's hit)
				corpses[#corpses + 1] = b
			else
				if b.killed then
					Fx.die(b, Bugs.aimOf(b))
					Mounds.add(b, Bugs.posOf(b))
				end
				Bugs.byId[b.id] = nil
				table.insert(dead, b.id)
			end
			Bugs.list[i] = Bugs.list[#Bugs.list]
			Bugs.list[#Bugs.list] = nil
		else
			i += 1
		end
	end
end

-- Build the hit grid only after all formation batches have finished. No
-- suspended worker holds a half-built network snapshot; the grid itself lasts until the next tick (blasts read it).
-- pause (optional): in a coroutine, it yields true once, about half way by the clock; the rest is for the next frame (Bugs.step).
local function finishStep(dt: number, now: number, started: number, pause: boolean?)
	Mounds.step(now)
	if groundOf ~= Surfaces.list or drillAt ~= Surfaces.drillOrigin or Surfaces.moundTurn > moundsAt + 1 then
		groundTurn += 1
	elseif moundsAt ~= Surfaces.moundTurn then -- only those by the mounds that changed read the ground again
		for _, b in Bugs.list do
			local x, z, gx, gz = b.gx, b.gz, b.goalX, b.goalZ
			if x and Surfaces.moundMoved(x, z) then
				b.groundTurn = nil
			end
			if gx and Surfaces.moundMoved(gx, gz) then
				b.goalTurn = nil
			end
		end
	end
	groundOf, drillAt, moundsAt = Surfaces.list, Surfaces.drillOrigin, Surfaces.moundTurn
	local fixed, heroAt, stashT = placeAll()
	updateMarch(now)
	local activeStart = os.clock()

	local function ownerRootOf(owner): BasePart?
		if not owner then
			return nil
		end
		local r = roots[owner]
		if r == nil then
			r = rootOf(owner) or false
			roots[owner] = r
		end
		return r or nil
	end

	local under = {} -- hero root -> the beast he's up on, or false
	local function beastUnder(root: BasePart)
		local t = under[root]
		if t == nil then
			t = Bugs.beastAt(root.Position) or false
			under[root] = t
		end
		return t or nil
	end
	-- The beast b, which climbs, should be on now, and where to on it (nil: its own spot on the back). with: its place by its hero.
	local function beastFor(b, best, bestIsBug: boolean, with: Vector3?, ownerRoot: BasePart?): (any, Vector3?)
		local bites = best and not b.stats.ranged and not b.hold
		if with and ownerRoot and (b.mount or not best) then -- up with him, and it stays there with him
			local t = beastUnder(ownerRoot)
			if t then
				local after = bites and bestIsBug and best.mount and best.mount.t == t
				return t, if after then Bugs.posOf(best) else Vector3.new(with.X, ownerRoot.Position.Y, with.Z)
			end
		end
		if not bites then
			return nil, nil
		elseif not bestIsBug then
			local t = best.root and beastUnder(best.root) -- after a hero
			return t or nil, if t then best.pos else nil
		elseif best.mount then
			return best.mount.t, Bugs.posOf(best)
		end
		return if best.beast and best.beast.geometry then best.beast else nil, nil
	end

	local led = {} -- owner -> its creeps' formation, moved on this tick
	local function formationOf(owner, root: BasePart)
		local g = led[owner]
		if not g then
			g = Follow.lead(owner, root)
			led[owner] = g
		end
		return g
	end

	Bugs.snag(now)
	table.clear(turnOf) -- (Bugs.list itself changes meanwhile, as bugs wake, sleep and drop off their dragonflies)
	table.move(Bugs.list, 1, #Bugs.list, 1, turnOf)
	local half = math.max(0.004, stepMs / 2000)
	for n, b in turnOf do
		if pause and n % 32 == 0 and os.clock() - started >= half then
			pause = false
			local at = os.clock()
			coroutine.yield(true)
			at = os.clock() - at
			started += at
			activeStart += at
		end
		if b.hp <= 0 or not b.live or b.stats.static or b.guise or (Bugs.combatPaused and (b.army or (b.block and b.block.army))) then -- static: Proving Grounds dummies
			continue
		end
		if b.air then -- knocked back: flying, nothing else
			fly(b, dt, hits)
			continue
		end
		if b.mount then
			Scaling.carry(b)
			if b.air then
				continue -- its beast is dead
			end
		end
		if b.stun and now < b.stun then -- staggered by a shell: stands still, pushed about by anyone
			if b.open and not b.mount and (b.hover or 0) > 0 then -- open to an execution: out of the air, within reach
				b.hover = math.max(0, b.hover - 40 * dt)
			end
			continue
		end
		local s = b.stats
		local wings = s.traits.fly and wingsOf(b)
		local px, py, pz = b.px, b.py, b.pz
		local ownerRoot = b.owner and ownerRootOf(b.owner)
		-- Its place in its block's ranks: `files` across, from the front rank back, on the block's surface.
		local slot: Vector3? = nil
		local over = false -- its way goes up the walls in its path, not round them
		local k = b.block
		if k and not b.retreat then
			local ss, su, sv
			local spots, i = k.spots, b.rank * 3
			if k.spotted == stepCount and spots[i] then -- blocks have moved already this tick: checking its cache once does for all its members
				ss, su, sv = spots[i - 2], spots[i - 1], spots[i]
			else
				ss, su, sv = Bugs.spot(k, b.rank)
				k.spotted = stepCount
			end
			slot = if ss == 0 then Vector3.new(su, 0, sv) else Surfaces.frame(ss, su, sv, 0).Position
			over = ss ~= 0
		end
		local with: Vector3? = nil -- its place in its hero's formation
		if ownerRoot and Follow.follows(b) then
			local p, size = ownerRoot.Position, ownerRoot.Size
			local x, z = Follow.spot(formationOf(b.owner, ownerRoot), b, p.X, p.Z, math.max(size.X, size.Z) / 2 + b.radius + 1)
			with = Vector3.new(x, 0, z)
		end
		if b.lead then
			Bugs.follow(b) -- may send it home, or off the field
			if b.hp <= 0 then
				continue
			end
		end
		local anchor = slot or b.post or b.rally or with
		local leash = if slot and not s.flight then F.leash else s.leash or Config.Creep.leash -- Config.Enemies units (mission engineers) carry none

		-- Nearest hostile, unless a creep has strayed too far from its place with its hero or its rally point.
		local best, bestDist, bestIsBug = nil, s.aggro, false
		local free = not b.retreat -- a called-back attacker ignores everything on its way to camp
		if b.retreat then
			local dx, dz = px - b.retreat.X, pz - b.retreat.Z
			if dx * dx + dz * dz < (if s.flight then 8100 else 16) then -- (a dragonfly can't turn tight enough to hit the spot)
				b.hp = 0 -- back at camp: leaves the field (no puff, it wasn't killed)
				continue
			end
		elseif anchor then
			local ax, az = px - anchor.X, pz - anchor.Z
			free = b.mount ~= nil and slot ~= nil or ax * ax + az * az < leash * leash -- (a beast it is on carries it out of its ranks)
		end
		if s.flight and (b.running or k and k.forming) then -- off a turtle, or its block not all there yet: to its place first
			free = false
		end
		local near, near2 = nearestHostile(b, s, k, px, py, pz)
		local far = if near and s.ranged then Traits.exposed(s, Bugs.aloft(near)) else 1
		if free and not Bugs.combatPaused then
			-- The hero its general sent it at, if any, and the stash (one point): checked every tick.
			local ht = heroAt[if k and not s.flight then k.heroT else b.foeHero]
			if ht and not s.stashOnly then
				local dx, dy, dz = px - ht.px, py - ht.py, pz - ht.pz
				local d = math.sqrt(dx * dx + dy * dy + dz * dz)
				if d < bestDist then
					best, bestDist = ht, d
				end
			end
			if stashT and b.faction ~= ALLY then
				local dx, dy, dz = px - stashT.px, py - stashT.py, pz - stashT.pz
				local d = math.sqrt(dx * dx + dy * dy + dz * dz) - stashT.radius
				if d < bestDist then
					best, bestDist = stashT, d
				end
			end
			-- (one with an enemy in reach and nothing else to go for takes that one, below, whatever the walls)
			if b.faction ~= ALLY and (best or not near or near2 > s.range * s.range or near2 >= (s.aggro * far) ^ 2) then
				local d, at = Bugs.nearFort(px, py, pz, bestDist, b)
				if at then
					best, bestDist = { stash = true, fort = true, pos = at, py = at.Y }, d -- costs the same HP as the stash
				end
			end
			-- (a wall is always near to a bug on it: an enemy within reach comes before it)
			if near and ((bestDist > 0 and near2 < bestDist * bestDist) or (best and best.fort and near2 <= s.range * s.range)
				or (not best and near2 < (s.aggro * far) ^ 2)) then
				best, bestDist, bestIsBug = near, math.sqrt(near2), true
			end
		end

		-- Its other weapon (Units.luau's swap), once no blow with this one is still to land.
		local swap = s.swap
		if swap and best and now >= (b.swapAt or 0) and now - b.lastAttack >= 1.2 and (if swap.beyond then bestDist > swap.beyond else bestDist < swap.within) then
			local other = swap.stats or Units.byName[swap.to]
			b.stats, b.kind, b.swapAt = other, BugNet.kindOf[swap.to], now + Units.SWAP
			b.lastAttack = now + 0.8 - other.attackCooldown -- until it's in hand
			if b.block then
				b.block.dirty = true
				b.block.searchTick = nil -- (its searchHp may be another)
			end
			s = other
		end

		local goal: Vector3? = nil
		local dmg = s.damage * (b.dmgMul or 1)
		local reach = s.range * (b.rangeMul or 1)
		if best and s.ranged and not wings then
			-- High ground: shooting down reaches further, up to half again from 20 studs above (section 6).
			local ty = if bestIsBug then select(2, xyzOf(best)) else best.py
			reach *= 1 + 0.5 * math.min(1, math.max(0, py - (ty or py)) / 20)
		end
		if bestIsBug then
			reach *= far
		end
		-- No line to it (a wall between, or on a surface its bite can't reach): close in instead, for a second.
		local cool = s.attackCooldown * (if s.alone and b.ship and b.ship.hp <= 0 then s.alone else 1) -- (a machinegunner who has lost his loader)
		local key = if not best or bestIsBug then best elseif best.root then best.root elseif best.fort then "fort" else "stash" -- (hero entries are new each tick)
		local blocked = best ~= nil and b.noHit == key and now < (b.noHitUntil or 0)
		if best and bestDist <= reach and not blocked and now - b.lastAttack >= (if s.ranged then cool else math.max(1,cool)) and not canHit(b, best, bestIsBug) then
			b.noHit, b.noHitUntil, blocked = key, now + 1, true
		end
		if s.web and best and not blocked and bestDist <= s.web.range and now >= (b.webAt or 0) and canHit(b, best, bestIsBug)
			and (if bestIsBug then best.live and not best.stats.static and not best.stats.girth and now >= (best.stun or 0) else best.hum ~= nil) then
			b.webAt = now + s.web.every
			b.lastAttack = now + 1 - s.attackCooldown -- his guns wait while his arm is out
			Bugs.web(b, best, bestIsBug)
		end
		if s.sidearm and best and bestDist <= s.sidearm.range and now >= (b.sideAt or 0) and inSight(b, best, bestIsBug) then -- (as it closes in, and between blows)
			b.sideAt = now + s.sidearm.every
			Bugs.shoot(if b.owner then Bugs.owned(s.sidearm, b.owner) else s.sidearm, b.faction, Bugs.aimOf(b), if bestIsBug then Bugs.aimOf(best) else best.pos, best, bestIsBug, -b.id)
		end
		local bx, bz = 0, 0 -- to its enemy, for who flies by it
		if best and s.flight then
			local p = if bestIsBug then Bugs.posOf(best) else best.pos
			bx, bz = p.X - b.x, p.Z - b.z
			if s.tail and now >= (b.tailAt or 0) and bestDist <= s.tail.range and Dogfight.behind(b, bx, bz) and canHit(b, best, bestIsBug) then
				b.tailAt = now + s.tail.every
				-- shortcut: the rear gunner has no eyes of his own, he takes over the pilot's enemy; give him a scan if he should pick his own.
				Bugs.shoot(if b.owner then Bugs.owned(s.tail, b.owner) else s.tail, b.faction, Bugs.aimOf(b), if bestIsBug then Bugs.aimOf(best) else p, best, bestIsBug, -b.id)
			end
		end
		if best and bestDist <= reach and not blocked then
			if (s.ranged or now >= (b.noMelee or 0)) and now - b.lastAttack >= (if s.ranged then cool else math.max(1,cool)) and (not s.flight or Dogfight.bears(b, s, bx, bz)) then
				-- A gun's shots are timed from when the last was due: a tick that comes a moment early or late doesn't slow it.
				b.lastAttack = if s.ranged then math.max(b.lastAttack + cool, now - 0.1) else now
				-- BugAnim stretches melee windups to one second.
				b.attacks += 1 -- goes out in the next snapshot
				-- A shocktroop's first blow on each new target (Traits.charge).
				-- shortcut: only while it's a live bug; far blocks fight by their numbers alone (Blocks.luau).
				if s.traits.charge and b.charged ~= key then
					b.charged = key
					dmg *= s.traits.charge
				end
				local queue = if s.ranged then shots else blows
				local at = os.clock() + (if s.ranged then Config.AttackWindup else 1)
				if not s.ranged and not bestIsBug and best.hum then Defense.warn(best.hum,at) end
				queue.tail += 1
				queue[queue.tail] = { at = at, b = b, s = s, target = best, isBug = bestIsBug, dmg = dmg }
			end
		elseif best and not b.hold then -- holding (Strategic View): fights from its spot, never chases
			goal = if bestIsBug then Bugs.posOf(best) else best.pos
			over = not bestIsBug and best.fort == true
		elseif b.retreat then
			goal = b.retreat
		elseif slot then
			goal = slot -- in the ranks
		elseif b.post then
			goal = b.post -- a general, where it commands from
		elseif b.march then
			goal = b.march -- Carnage armies advance on the enemy's line
		elseif b.running or (b.faction ~= ALLY and not Bugs.openBattle) then
			-- Waves march on the stash (and creeps off a turtle run to it, Turtles.luau), round clumps, or over them when climbers save time that way (Routes).
			local climb = Climb.climbs(s) and Routes.toStash(b)
			over = climb ~= nil and climb ~= false
			goal = stash and (if wings then stash.pos else climb or Nav.toStash(b, stash.pos))
		elseif b.rally then
			goal = if b.exact then b.rally else b.rally + slotOffset(b.slot)
		elseif with then
			goal = Surfaces.over(with, ownerRoot.Position)
		end

		local d = b.dodge
		if d and now >= d.from and (d.air or not wings) and b.s == 0 then -- out from under a shell (Bugs.scatter), shooting as it goes; then back to the above
			if now < d.till then
				goal, over = Vector3.new(d.x, 0, d.z), false
			else
				b.dodge = nil
			end
		end
		local dart = b.dodge ~= nil and b.dodge.air and now >= b.dodge.from -- a flyer's jump aside (Bugs.sidestep)
		local high = b.high -- how far over what's under it it flies, if not as always (its dive; its landing, Bugs.follow)
		if b.lead and not dart and (b.lead.ship == b or b.side or not best) then
			goal = b.leadGoal
		end
		local plane = s.flight and wings -- it only flies forward (Dogfight): on past what it's after, and round where others would stop
		if plane then
			local gx, gz
			if dart and goal then -- a hard turn out of the shot's way
				gx, gz = Dogfight.fly(b, s, goal.X, goal.Z, dt * BREAK)
			elseif high == 0 then -- in to land, straight on till it's down on open ground
				if (b.hover or 0) >= 1 or Nav.blocked(b.x, b.z) then
					gx, gz = Dogfight.fly(b, s, b.x + (b.hx or 0) * 40, b.z + (b.hz or -1) * 40, dt)
				end
			elseif best and not b.hold and s.range > 0 then
				local ty = if bestIsBug and Bugs.aloft(best) then select(2, xyzOf(best)) else nil
				gx, gz, high = Dogfight.step(b, s, b.x + bx, b.z + bz, dt, ty and b.top and ty - b.top)
			elseif b.retreat then
				gx, gz = Dogfight.fly(b, s, b.retreat.X, b.retreat.Z, dt)
			elseif b.running and goal then -- off a turtle: straight to where its troop gathers
				gx, gz = Dogfight.fly(b, s, goal.X, goal.Z, dt)
			else -- with nobody to fight, round over its place
				gx, gz = Dogfight.circle(b, s, if goal then goal.X else b.ringX or b.x, if goal then goal.Z else b.ringZ or b.z, dt)
			end
			goal = if gx then Vector3.new(gx, 0, gz) else nil
		end

		if best and s.traits.bomber and not b.hold then
			-- A bomber never stops over its enemy: on with its block, or round and round above it on its own.
			local a = now * 1.5 + b.id
			goal = slot or (if bestIsBug then Bugs.posOf(best) else best.pos) + Vector3.new(math.cos(a), 0, math.sin(a)) * 10
		end
		local throttle = 1
		if wings then
			throttle = flyAt(b, s, k, wings, goal, best, bestIsBug, high, dart, plane, px, py, pz, dt)
		elseif s.traits.fly and (b.hover or 0) > 0 then -- landing
			b.hover = math.max(0, b.hover - CLIMB * dt)
		end

		if slot and goal == slot and not wings and not over and b.s == 0 and not b.roundUntil and not Climb.climbs(s)
			and (goal.X - b.x) ^ 2 + (goal.Z - b.z) ^ 2 <= 1 and not Nav.blocked(b.x, b.z) then
			goal = nil -- in its place already, as most of a block is: none of the below would move it
		end
		local shut = goal ~= nil and b.s == 0 and not wings and Nav.blocked(b.x, b.z) -- it doesn't move before the wall rule below asks again
		if goal and shut then
			-- Inside a home (set down there, or shoved in): out to open ground first. The wall rule below only stops
			-- steps from open ground in, so a bug already inside would walk on through.
			local fx, fz = Nav.free(b.x, b.z)
			goal = Vector3.new(fx, 0, fz)
		end
		local pace = (if k and k.hurry and not k.owned then math.max(s.speed, k.orderSpeed * 1.15) else s.speed) * (if b.rush then Rules.rush(b.rush, now) else 1) * (b.speedMul or 1) * (if b.running and not s.flight then Config.Turtle.run else 1) * (if dart then DART else 1) * (if b.snared and now < b.snared then SNARED else 1) * throttle * dt
		if (b.mount or best or with) and Climb.climbs(s) and (b.mount or not b.dodge) then
			local beast, spot = beastFor(b, best, bestIsBug, with, ownerRoot)
			if beast and not b.retreat and not b.mount and b.s == 0 then
				goal, over = Scaling.board(b, beast), false -- to its nearest foot, or on it already
			end
			if b.mount then
				if beast ~= b.mount.t or b.retreat then
					Scaling.drop(b)
				else
					Scaling.step(b, spot, pace)
				end
				continue
			end
		end
		if goal then
			local y
			if b.goalX == goal.X and b.goalZ == goal.Z and b.goalTurn == groundTurn then -- a place in ranks that stand still, mostly
				y = b.goalY
			else
				y = Surfaces.ground(goal.X, goal.Z)
				b.goalX, b.goalZ, b.goalY, b.goalTurn = goal.X, goal.Z, y, groundTurn
			end
			over = over or goal.Y - y > UPSTAIRS
			if goal.Y < y then -- a spot given at y = 0, under a hill: on it
				goal = Vector3.new(goal.X, y, goal.Z)
			end
		end
		if goal and b.s == 0 and b.roundUntil and not over then
			-- It ran into a wall on its way to a spot on the ground: round it, corner by corner, till that's in sight.
			local gx, gz = Nav.free(goal.X, goal.Z)
			if now > b.roundUntil then
				b.roundUntil = if Nav.clear(b.x, b.z, gx, gz) then nil else now + 1
			end
			if b.roundUntil then
				local wx, wz = Nav.corner(b.round, b.x, b.z, gx, gz)
				goal = Vector3.new(wx, 0, wz)
			end
		end
		if goal and b.s ~= 0 then
			Climb.step(b, goal, pace) -- on a wall, roof, underside or wire
		elseif goal and Climb.climbs(s) and Climb.board(b, goal) then
			-- onto a wire, at the pole's foot its route led it to (Climb.step moves it from next tick)
		elseif goal then
			local toX, toZ = goal.X - b.x, goal.Z - b.z
			local dist = math.sqrt(toX * toX + toZ * toZ)
			if dist > 1 then
				local stride = math.min(dist, pace) / dist
				local nx, nz = b.x + toX * stride, b.z + toZ * stride
				if (b.phase + stepCount) % 2 == 1 and not (wings and b.hover >= CLEAR) then
					nx, nz = pushApart(b, s, nx, nz)
				end
				-- Never from open ground into a wall: a climber whose way is up there (or who finds no way round)
				-- climbs it, anyone else slides along it on whichever axis is still open, and walks round from now on.
				if not shut and not wings and Nav.blocked(nx, nz) then
					if not over and not b.roundUntil then
						b.round, b.roundUntil = {}, now + 1
					end
					if (over or b.round.failed) and Climb.climbs(s) and Climb.onto(b, nx - b.x, nz - b.z) then
						nx, nz = b.x, b.z -- onto the wall (Climb put it there)
					elseif not Nav.blocked(nx, b.z) then
						nz = b.z
					elseif not Nav.blocked(b.x, nz) then
						nx = b.x
					else
						nx, nz = b.x, b.z
					end
				end
				b.x, b.z = nx, nz
			end
		end
	end

	bumpHeroes(fixed)
	flyCorpses(dt)

	if _G.profAdd then _G.profAdd("Bugs.active", os.clock() - activeStart) end
	clearDead()
	table.move(sleptIds, 1, #sleptIds, #dead + 1, dead)
	table.clear(sleptIds)
	Bugs.capture(dead)
	stepMs += ((os.clock() - started) * 1000 - stepMs) * 0.1
	if stepCount % 10 == 0 then
		ReplicatedStorage:SetAttribute("BugStepMs", math.round(stepMs * 10) / 10)
	end
end

function Bugs.step(dt: number, now: number, split: boolean?)
	local started = os.clock()
	stepCount += 1
	Nav.tick()
	Routes.tick()
	Climb.tick()
	leadRetinues()
	local owner = Bugs.spatial
	if split and owner and #owner.motion >= 4096 then
		local resume = coroutine.wrap(moveFormations)
		if resume(dt, true) then
			local suspended = os.clock()
			local first = suspended - started
			return function()
				if Bugs.spatial ~= owner then return false end
				local secondStart = os.clock()
				started += secondStart - suspended
				resume()
				finishStep(dt, now, started)
				-- Balance the next two batches using measured CPU work,
				-- including live combat and capture but excluding suspension.
				local second = os.clock() - secondStart
				if first + second > 0.001 then
					local shift = math.clamp((second-first)/(first+second)*0.15,-0.04,0.04)
					owner.motionShare = math.clamp((owner.motionShare or 0.56)+shift,0.40,0.72)
				end
				return true
			end
		end
	else
		moveFormations(dt, false)
		-- Close combat can saturate the live cap with relatively few formations: the live bugs
		-- take their turns over two frames. The same pending tick contract as large marches: Main
		-- resumes us before combat or another tick, retaining the original simulation time.
		if split and #Bugs.list >= 600 then
			local resume = coroutine.wrap(finishStep)
			if not resume(dt, now, started, true) then return nil end -- quick enough for one
			return function()
				if Bugs.spatial ~= owner then return false end
				resume()
				return true
			end
		end
	end
	finishStep(dt, now, started)
	return nil
end

-- Shots (Config.Enemies' shell, shellSpeed, splash, lob): a shot flies to where its target stood when it was fired
-- and lands after its flight; a hero who has moved off that spot by then dodges it. Its shell knocks back and
-- staggers what it hits, by weight (Rules.knockback, Rules.stagger); heavy ones shake screens and leave craters.
-- miss (optional): what goes off on the ground when the shot hits nothing, a shell as these; bugs dodge such a shot as heroes do.
local SHAKE_SHELL, CRATER_SHELL = 5, 8
local SHAKE_REACH = 300
local DODGE = 0.5 -- studs of slack around a hero a direct shot was aimed at
local DIRT = Color3.fromRGB(90, 70, 50)
local BLAST = Color3.fromRGB(255, 140, 40)

-- Visit only rank intervals that overlap a blast or a moving hull.
function Bugs.regimentRows(faction,x,z,extent,visit)
	for _,reg in Bugs.regiments do
		if reg.faction~=faction and not reg.gone and reg.count>0 then
			local army = reg.army
			local size = army.blockSize or F.size
			local gap = math.max(F.lineGap,army.rowDepth or 0)
			local stride = reg.files*size
			-- Bound the depth interval separately for each file, including slanted fronts.
			for file=0,reg.files-1 do
				local a = file/math.max(1,reg.files-1)
				local dx = x-reg.x1-(reg.x2-reg.x1)*a
				local dz = z-reg.z1-(reg.z2-reg.z1)*a
				if math.abs(dx*army.fz-dz*army.fx)>extent then continue end
				local depth = -dx*army.fx-dz*army.fz
				local first = math.max(0,math.ceil((depth-extent)/gap))
				local last = math.min((#reg.members-1)//stride,math.floor((depth+extent)/gap))
				for row=first,last do
					local base = row*stride+file*size
					visit(reg,base+1,math.min(base+size,#reg.members))
				end
			end
		end
	end
end

-- Whether `who` (a bug, or a hero's Humanoid) can be webbed to the spot now (stick: the Spider Web Snipers). Once it has been, not again for a while: a few of
-- them could otherwise hold someone for good.
local unstuck = setmetatable({}, { __mode = "k" }) :: { [any]: number }
function Bugs.stick(who, now: number): boolean
	if now < (unstuck[who] or 0) then
		return false
	end
	unstuck[who] = now + Web.STUN * 3
	return true
end

-- The webs on the ground (snare: the Spider Webbers), each { x, y, z, r, faction, till }. Whoever isn't of its faction is slowed in one, until a moment after
-- he's out; so is a whole block whose front is in it. Not who flies over, or walks a wall.
-- shortcut: only where a webber fights as a live bug; soldiers far from every hero fight by their numbers alone (Blocks.luau).
local snares, mired = {}, {} :: { [Humanoid]: number }
local LINGER = 0.3
function Bugs.snag(now: number)
	for i = #snares, 1, -1 do
		local w = snares[i]
		if now >= w.till then
			snares[i] = snares[#snares]
			snares[#snares] = nil
			continue
		end
		for gx = (w.x - w.r) // HIT, (w.x + w.r) // HIT do
			for gz = (w.z - w.r) // HIT, (w.z + w.r) // HIT do
				for _, o in hits[cellKey(gx, gz)] or {} do
					if not o.isHero and o.faction ~= w.faction and o.s == 0 and (o.hover or 0) < CLEAR and (o.px - w.x) ^ 2 + (o.pz - w.z) ^ 2 <= w.r * w.r then
						o.snared = now + LINGER
					end
				end
			end
		end
		for _, k in if Bugs.spatial then Bugs.spatial.query(w.x, w.z, w.r, {}) else Bugs.blocks do
			if k.faction ~= w.faction and not k.flies and (k.cx - w.x) ^ 2 + (k.cz - w.z) ^ 2 <= w.r * w.r then
				k.snared = now + LINGER
			end
		end
		if w.faction ~= ALLY then
			for _, h in Bugs.heroes() do
				local p = h.root.Position
				if (p.X - w.x) ^ 2 + (p.Z - w.z) ^ 2 <= w.r * w.r and math.abs(p.Y - w.y) < 8 then
					mired[h.hum] = now + LINGER
				end
			end
		end
	end
	for hum, till in mired do -- (each tick, as his abilities and staggers set his pace too: BaseWalk is what it would be)
		local out = now >= till
		if now >= (hum:GetAttribute("StunUntil") or 0) then
			hum.WalkSpeed = (hum:GetAttribute("BaseWalk") or hum.WalkSpeed) * (if out then 1 else SNARED)
		end
		if out then
			mired[hum] = nil
		end
	end
end

local function impact(s, faction: string, from: Vector3, aim: Vector3, target, isBug: boolean, swept: boolean?, later: boolean?)
	if Bugs.combatPaused then return end
	local splash = s.splash or 0
	local now, missed = os.clock(), false
	local truce = Bugs.truce and s.shooter ~= nil
	local function hitBug(o)
		if truce and o.guise then return end
		if o.training then o.training:SetAttribute("DrillHits",bit32.bor(o.training:GetAttribute("DrillHits"),2)) end
		local dealt = Defense.strike(Bugs.hit,s.shooter,o,s.damage,s.ap, if splash > 0 then aim else from, s.shell)
		if s.master then
			Bugs.credit(s.master, o, dealt)
		end
		local t = Rules.stagger(s.shell, o.stats.mass) * Defense.bullet(s)
		if t > 0 and o.hp > 0 and not o.stats.static then
			o.stun = math.max(o.stun or 0, now + t)
		end
		if s.stick and o.hp > 0 and not o.stats.static and not o.stats.girth and Bugs.stick(o, now) then
			o.stun = math.max(o.stun or 0, now + Web.STUN)
			Fx.net(from, Bugs.aimOf(o))
		end
	end
	local function hitHero(hum: Humanoid, hero)
		if truce then return end
		if Defense.absorb(hum,Rules.damage(s.damage,s.ap,hero.lightArmor,hero.heavyArmor)*hero.toughness,stagger,Defense.bullet(s)) then return end
		local c = Bugs.counters[hum]
		if c and now < c.untilT and faction ~= ALLY then
			-- Counter: the shot flies back at whoever stood where it came from, harder.
			local root = (hum.Parent :: Model).PrimaryPart :: BasePart
			local back, best = nil, 9
			for _, o in Bugs.list do
				if o.hp > 0 and o.live and o.faction == faction then
					local dx, dz = o.x - from.X, o.z - from.Z
					if dx * dx + dz * dz < best then
						back, best = o, dx * dx + dz * dz
					end
				end
			end
			local r = table.clone(s)
			r.damage *= c.mul
			r.master = Players:GetPlayerFromCharacter(hum.Parent)
			Bugs.shoot(r, ALLY, root.Position, if back then Bugs.posOf(back) else from, back, back ~= nil)
			return
		end
		if not HeroBody.out(hum) then
			local dealt = Rules.damage(s.damage, s.ap, hero.lightArmor, hero.heavyArmor) * hero.toughness -- heroes wear armor too
			dealt = HeroBody.hurt(hum, dealt)
			if s.shooter then
				Defense.mark(s.shooter, { hp = hum.Health, guise = { hum = hum }, stats = Units.byName["Enemy Hero"] }, dealt) -- (a player's shot at a hero: in a Revelation)
			end
			stagger(hum, Rules.stagger(s.shell, hero.mass))
			if s.stick and Bugs.stick(hum, now) then
				stagger(hum, Web.STUN)
				Fx.net(from, ((hum.Parent :: Model).PrimaryPart :: BasePart).Position)
			end
		end
	end
	local function near(p: Vector3, r: number): boolean
		local dx, dz = p.X - aim.X, p.Z - aim.Z
		return dx * dx + dz * dz <= r * r
	end
	if splash > 0 then
		-- Live units are capped. Query sleeping infantry separately in the spatial index.
		for _, o in Bugs.list do
			if o.hp > 0 and o.faction ~= faction then
				local x, z = o.x, o.z -- what posOf gives on the ground, without working out its height
				if o.s ~= 0 then
					local p = Bugs.posOf(o)
					x, z = p.X, p.Z
				end
				local dx, dz, r = x - aim.X, z - aim.Z, splash + o.radius
				local up = (o.mount or o.stats.traits.fly) and (o.hover or 0) or 0
				if dx * dx + dz * dz <= r * r and (up < CLEAR or math.abs(Bugs.aimOf(o).Y - aim.Y) <= r) then -- (a blast on the ground doesn't reach a flyer high over it)
					hitBug(o)
				end
			end
		end
		-- Numeric infantry are still soldiers, including beyond the live-detail radius.
		local extent = splash + F.files*F.spacing + 16
		local candidates = if Bugs.spatial then Bugs.spatial.query(aim.X,aim.Z,extent,{}) else Bugs.blocks
		for _,k in candidates do
			if k.faction~=faction and #k.members>0 and (k.cx-aim.X)^2+(k.cz-aim.Z)^2<extent^2 then
				for _,m in k.members do
					if not m.live and m.hp>0 and near(Bugs.posOf(m),splash+m.radius) then hitBug(m) end
				end
			end
		end
		Bugs.regimentRows(faction,aim.X,aim.Z,extent,function(reg,first,last)
			for i=first,last do
				local m = reg.members[i]
				if m.hp>0 and near(Bugs.posOf(m),splash+m.radius) then hitBug(m) end
			end
		end)
		if faction ~= ALLY then
			for _, h in Bugs.heroes() do
				if near(h.root.Position, splash + math.max(h.root.Size.X, h.root.Size.Z) / 2) then
					hitHero(h.hum, h.hero)
				end
			end
			local st = Bugs.stash
			if not Bugs.openBattle and ((st and near(st.pos, splash + st.radius)) or select(2, Bugs.nearFort(aim.X, aim.Y, aim.Z, splash))) then
				Bugs.onStashHit(s.damage)
			end
		end
		if s.snare then
			table.insert(snares, { x = aim.X, y = aim.Y, z = aim.Z, r = splash, faction = faction, till = now + s.snare })
		end
		Fx.puff(aim, s.color or DIRT)
	elseif isBug then
		-- Swept hits already passed the moving-body test. Check spell endpoints separately.
		if target.hp > 0 and (swept or (Bugs.aimOf(target)-aim).Magnitude<=target.radius+DODGE) then
			hitBug(target)
		else
			missed = true
		end
	elseif not target then
		missed = true -- a hero's shot at empty ground
	elseif target.hum then
		if target.root.Parent and (swept or (target.root.Position-aim).Magnitude<=target.hit+DODGE) then
			hitHero(target.hum, target.hero)
		else
			missed = true
		end
	elseif target.stash then
		Bugs.onStashHit(s.damage)
	end
	if missed and s.miss then
		impact(if s.master then Bugs.owned(s.miss, s.master) else s.miss, faction, from, Bugs.floorAt(aim), nil, false)
	end
	if later then return end -- a round that has gone through someone already (pierces): one shake and crater a shot
	if s.shell >= SHAKE_SHELL then
		for _, plr in Players:GetPlayers() do -- those near enough to feel it (ImpactShake reaches 150; a focus can be half a second old)
			local f = focusOf[plr]
			if not f or (f - aim).Magnitude < SHAKE_REACH then
				impactRemote:FireClient(plr, aim, s.shell)
			end
		end
	end
	if s.blast and not s.lob then -- a lobbed shell explodes on the client as it lands (FxView)
		Fx.explode(aim, splash, BLAST)
	end
	if s.shell >= CRATER_SHELL then
		Fx.crater(aim, if splash > 0 then splash * 0.6 else 1.5)
	elseif s.blast then -- a light explosive (Pillbug's HE): a small scorch, no screen shake
		Fx.crater(aim, splash * 0.35)
	end
end

-- A lobbed shell is on its way to (x, z), landing in `time`: the bugs it would hit run straight out of its splash. Worked out once
-- a shell, from the step's own grid, so a bug under none pays nothing. They take REACT to notice, so ones near the middle still get hit.
-- shortcut: live bugs only (soldiers kept as numbers hold their ranks), and one shell at a time each.
local REACT = 0.3
function Bugs.scatter(x: number, z: number, splash: number, faction: string, time: number)
	local now = os.clock()
	for gx = (x - splash) // HIT, (x + splash) // HIT do
		for gz = (z - splash) // HIT, (z + splash) // HIT do
			for _, o in hits[cellKey(gx, gz)] or {} do
				if not o.isHero and o.faction ~= faction and not (o.dodge and now < o.dodge.till) then
					local dx, dz = o.px - x, o.pz - z
					local d, out = math.sqrt(dx * dx + dz * dz), splash + o.radius + 1
					if d < 0.1 then -- dead centre: any way out
						dx, dz, d = math.cos(o.id), math.sin(o.id), 1
					end
					if d < out then
						o.dodge = { x = x + dx / d * out, z = z + dz / d * out, from = now + REACT, till = now + time }
					end
				end
			end
		end
	end
end

-- A shot of `s` (shell, shellSpeed, splash, lob, damage, ap, flash: a turret's muzzle flash, studs wide) by `faction` from `from` to `aim`. target (optional):
-- The original target is an aim hint. Direct fire can hit a different body along the way. by (optional): whose gun it's drawn from (Fx.tracer); it still flies from `from`.
-- round (optional): which of a machine gun's shots this is, from 0. One in BURST is seen, as real ones load tracers: each costs every player near it a message and a moving part. All of them hit.
Bugs.BURST = 3
function Bugs.shoot(s, faction: string, from: Vector3, aim: Vector3, target, isBug: boolean, by: (Model | number)?, round: number?)
	if Bugs.combatPaused then return end
	local tracer
	if isBug and target and target.stats.dodges then Bugs.sidestep(target, from, aim) end
	local distance = (aim-from).Magnitude
	local time = distance/s.shellSpeed
	if target and not isBug and target.hum then Defense.projectile(target.hum,time) end
	-- Misses keep flying to weapon range. Explosives detonate at the selected point.
	if distance>0.01 and not (s.lob or s.bolt or s.miss or (s.splash or 0)>0 or (target and target.stash)) and (s.range or 0)>distance then
		aim=from+(aim-from)*(s.range/distance)
		time=s.range/s.shellSpeed
	end
	if s.lob then
		local ground = Bugs.floorAt(aim)
		Fx.lob(from, ground, time, s.color or DIRT, s.splash or 1, s.flash or 0, by, s.drop, s.snare)
		if s.splash then Bugs.scatter(aim.X, aim.Z, s.splash, faction, time) end
	elseif s.bolt then
		Fx.bolt(from, aim, s.color, nil, by) -- lightning
	else
		local color = s.color or Color3.fromRGB(255, 220, 120)
		tracer=if not round then Fx.tracer(from, aim, color, s.shellSpeed, s.flash or 0, by)
			elseif round % Bugs.BURST == 0 then Fx.burst(from, aim, color, s.shellSpeed, s.flash or 0, Bugs.BURST, by)
			else nil -- color: Dalgo's fireballs
	end
	Flight.launch(s,faction,from,aim,target,isBug,time,tracer,Fx.stopTracer)
end

RunService.Heartbeat:Connect(function()
	Flight.step(os.clock(),Bugs,impact,Surfaces.projectileCover,ALLY)
end)

-- A shot is on its way to a flyer that dodges (s.dodges: the Gunship), once every so many seconds: it breaks hard out of the way, to either
-- side, up or down (Dogfight.fly).
-- shortcut: only from shots aimed at it, and it sees the first of a burst; not from blasts.
function Bugs.sidestep(b, from: Vector3, aim: Vector3)
	local now = os.clock()
	local dx, dz = aim.X - from.X, aim.Z - from.Z
	local d = math.sqrt(dx * dx + dz * dz)
	local up = (b.hover or 0) >= CLEAR
	if now < (b.dodgeAt or 0) or not up and (b.stats.flight or b.s ~= 0) or d < 0.1 then
		return
	end
	b.dodgeAt = now + b.stats.dodges
	if not up then -- on his feet (the Flea Blademaster): a step to one side
		local side = if math.random() < 0.5 then 7 else -7
		b.dodge = { x = b.x - dz / d * side, z = b.z + dx / d * side, from = now, till = now + 0.35 }
		return
	end
	local a = math.random() * 2 * math.pi
	local side = math.cos(a) * 9
	b.dodge = { x = b.x - dz / d * side, z = b.z + dx / d * side, up = math.sin(a) * 6, from = now + 0.1, till = now + 0.6, air = true }
end

-- A Gunship's Dropship, or a machinegunner's loader (s.with), which comes and goes with it: spawned as it goes live, gone when it's kept as numbers again. The same one each time:
-- shot down, it's gone for good, and once it has set its troops down its benches stay empty (attacks: the client goes by it).
function Bugs.accompany(b)
	if b.stats.flank and not (b.block and b.block.retinue) then -- a miniboss on his own, or a player's: his two flagbearers, likewise; they leave the field, or fall, with him
		b.flank = b.flank or {}
		for i, side in { -1, 1 } do
			local was = b.flank[i]
			if was and (was.killed or was.hp > 0) then
				continue
			end
			local f = Bugs.spawn(b.faction, Units.byName[b.stats.flank], Vector3.new(b.x + side * 5, 0, b.z))
			f.lead, f.side, f.hover = b, side, b.hover
			f.hp = was and was.left or f.hp
			b.flank[i] = f
		end
	end
	if not b.stats.with then
		return
	end
	local old = b.ship
	if old and old.killed then
		return
	end
	b.ship = Bugs.spawn(b.faction, Units.byName[b.stats.with], Vector3.new(b.x, 0, b.z))
	b.ship.lead, b.ship.hover = b, b.hover
	if old then
		b.ship.hp, b.ship.attacks = old.left or old.hp, old.attacks -- (left: what it had as it went)
	end
end

-- Where a Dropship goes: round over the same spot as its Gunship. Once that fights, back out of it, where it lands along open ground, away from the
-- enemy, lets its troops off, and takes off again. They fight on where the Gunship circles as long as it lives. A Dropship that has lost its own flies home.
local BEHIND, UNLOAD = 135, 1.5
local STRIP, PATIENCE = 45, 10 -- studs of open ground it wants ahead to land; after so many seconds without, it comes down on the first open spot
function Bugs.follow(b)
	local lead = b.lead
	if b.side then
		if lead.hp <= 0 or not lead.live then
			b.left, b.hp, b.killed = b.hp, 0, lead.killed
		else -- shortcut: east and west of him whichever way he faces, as armies march north and south
			b.leadGoal = Vector3.new(lead.x + b.side * (lead.radius + b.radius + 1), 0, lead.z)
		end
		return
	end
	local ship = b.stats.riders ~= nil
	local own = lead.ship == b -- not one of the troops a Dropship set down
	if lead.hp <= 0 or not lead.live then
		b.lead = nil
		if own and lead.hp > 0 then
			b.left, b.hp = b.hp, 0 -- (no puff: it wasn't killed)
		elseif ship then
			b.home = b.home or Vector3.new(b.x, 0, b.z)
			b.high, b.retreat = nil, b.home
		end
		return
	end
	local now = os.clock()
	local lx, lz = lead.ringX or lead.x, lead.ringZ or lead.z -- (what a Gunship circles)
	if not ship then
		local a = b.id * 2.4
		local r = if own then lead.radius + b.radius + 1 else 8
		b.leadGoal = Vector3.new(lx + math.cos(a) * r, 0, lz + math.sin(a) * r)
		return
	end
	b.home = b.home or Vector3.new(b.x, 0, b.z)
	b.leadGoal, b.high = Vector3.new(lx, 0, lz), nil
	if lead.near and now - lead.lastAttack < 3 then
		local ex, _, ez = xyzOf(lead.near)
		if ex then
			local dx, dz = b.home.X - ex, b.home.Z - ez
			local d = math.sqrt(dx * dx + dz * dz)
			if d < 0.1 then
				dx, dz, d = 0, 1, 1
			end
			b.leadGoal = Vector3.new(ex + dx / d * BEHIND, 0, ez + dz / d * BEHIND)
			b.seek = b.seek or now
			local hx, hz = b.hx or 0, b.hz or 0
			b.high = if b.attacks == 0 then Dogfight.LOW else nil -- first down low, circling
			b.landing = b.landing or (b.hover or 0) < Dogfight.LOW + 6 and (now - b.seek > PATIENCE
				or hx * (ex - b.x) + hz * (ez - b.z) <= 0 and not Nav.blocked(b.x, b.z) and Nav.clear(b.x, b.z, b.x + hx * STRIP, b.z + hz * STRIP))
		end
	end
	if b.attacks == 0 and b.landing then
		b.high, b.leadGoal = 0, nil
		if (b.hover or 0) < 1 and not Nav.blocked(b.x, b.z) then
			b.attacks, b.leaveAt = 1, now + UNLOAD
			for i, seat in DragonflyCrew.of[b.stats.model].seats do
				if seat.at then
					local side = math.sign(seat.at.X)
					local x, z = Nav.free(b.x + side * 5, b.z + seat.at.Z * 3)
					Bugs.spawn(b.faction, Units.byName[b.stats.riders[i]], Vector3.new(x, 0, z)).lead = lead
				end
			end
		end
	elseif now < (b.leaveAt or 0) then
		b.high, b.leadGoal = 0, nil
	end
end

-- A bug's shot at what it's fighting.
function Bugs.fire(b, target, isBug: boolean)
	local aim = if isBug then Bugs.aimOf(target) elseif target.root then target.root.Position else target.pos
	local s = if b.owner then Bugs.owned(b.stats, b.owner) else b.stats
	if b.dmgMul then -- We Hold Here
		s = table.clone(s)
		s.damage *= b.dmgMul
	end
	if s.racks then -- bombs, one after the other in a row along its way, right and left by turns
		local on, across = Vector3.new(b.hx or 0, 0, b.hz or 1), Vector3.new(-(b.hz or 1), 0, b.hx or 0)
		for i = 1, s.racks do
			task.delay((i - 1) * 0.1, function()
				if b.hp > 0 and b.live then
					local side = across * (if i % 2 == 1 then 1 else -1)
					local spot = aim + on * ((i - (s.racks + 1) / 2) * 2.5) + side * 3
					Bugs.shoot(s, b.faction, Bugs.aimOf(b) + side * 1.9, spot, nil, false)
				end
			end)
		end
		return
	end
	local from=Bugs.aimOf(b)
	-- Partial lead at release only. Changing direction still defeats the shot.
	if not (s.lob or s.bolt) then
		local v
		if isBug and target.block then
			v=Vector3.new(target.block.vx or 0,0,target.block.vz or 0)
		elseif not isBug and target.root then
			local velocity=target.root.AssemblyLinearVelocity
			v=Vector3.new(velocity.X,0,velocity.Z)
		end
		if v and v.Magnitude<=30 then
			aim+=v*math.min(0.5,(aim-from).Magnitude/s.shellSpeed)*(s.lead or 0.45)
		end
	end
	Bugs.shoot(s, b.faction, from, aim, target, isBug, b.id)
end

-- The band 2 budget (10 Hz records), shared out once a second: each player gets min(their Nearby detail, an even
-- share), and what one leaves unused goes to the others (docs/band-plan.md section 3).
local budgetOf = {} :: { [Player]: number }
local function shareBudget()
	local plrs = Players:GetPlayers()
	table.sort(plrs, function(a, b)
		return (detailOf[a] or D.pc) < (detailOf[b] or D.pc)
	end)
	local left = D.budget
	for i, plr in plrs do
		local give = math.min(detailOf[plr] or D.pc, left / (#plrs - i + 1))
		budgetOf[plr] = math.floor(give)
		left -= give
	end
end

local LIVE_NEAR = Config.Bands.edges[2][1] -- band 3's edge: live bugs past it go out only as their block's layout
local BLOCK_NEAR = Config.Bands.edges[3][2] -- band 4's: past it, block records only on new orders and in steps
local BLOCKS_PER_TICK = 300 -- most block records in one packet; the rest go on the next pass
local STATE = BugNet.STATE

local function blockState(k): number
	if k.forming then
		return STATE.forming
	elseif k.retreat then
		return STATE.routed
	elseif k.fighting then
		return STATE.fighting
	elseif k.marching then
		return STATE.marching
	end
	return STATE.holding
end

-- A block's record (BugNet), plus what's compared to decide whether to send it again.
-- Its kinds are kept until its members list is replaced or grows (Bugs.step rebuilds it; joins append), not walked
-- for every record.
local blockPool = {}
local function blockRecord(k, index)
	local kind, kind2 = 0, 0
	if k.flagPlan and not k.dirty then
		kind2 = k.bearer.kind
		kind = if #k.members==1 then kind2 else k.uniformKind
	elseif k.uniform and not k.dirty then
		kind = k.uniformKind or k.members[1].kind
		if BugNet.bears[kind] then kind2 = kind end
	elseif k.kinds and k.kinds.list == k.members and k.kinds.n == #k.members then
		kind, kind2 = k.kinds.kind, k.kinds.kind2
	else
		for _, m in k.members do
			if kind == 0 then
				kind = m.kind
			elseif m.kind ~= kind then
				if BugNet.bears[kind] then
					kind, kind2 = m.kind, kind
				elseif kind2 == 0 or BugNet.bears[m.kind] then
					kind2 = m.kind
				end
				if BugNet.bears[kind2] then -- clients draw one of him, with the flag
					break
				end
			end
		end
		if kind2 == 0 and BugNet.bears[kind] then -- he's the last of it
			kind2 = kind
		end
		k.kinds = { list = k.members, n = #k.members, kind = kind, kind2 = kind2 }
	end
	local bearer = k.bearer
	-- off the ground: its spot and facing on its surface, as live bugs' records (BugNet); vx, vz are along it then too
	local on = k.s ~= 0
	local state = blockState(k)
	local flag = if bearer and bearer.hp > 0 and bearer.block == k then bearer.rank else 0
	-- Keep an immutable capture for stationary distant formations. Delivery
	-- clones the record before adding recipient-specific refresh timestamps.
	local stable = not on and k.band == 6 and not k.fighting and k.vx == 0 and k.vz == 0 and Bugs.spatial and Bugs.spatial.parked[k]
	local saved = k.stationaryRecord
	if stable and saved and saved.cx==k.cx and saved.cz==k.cz and saved.fx==k.fx and saved.fz==k.fz
		and saved.alive==#k.members and saved.kind==kind and saved.kind2==kind2 and saved.flag==flag
		and saved.ally==(k.faction==ALLY) and saved.aloft==(k.flies==true) and saved.state==state then
		return saved
	end
	local r = if stable then saved or {} else blockPool[index]
	if not r then
		r = {}
		blockPool[index] = r
	end
	r.id, r.cx, r.cz, r.ally = k.id, k.cx, k.cz, k.faction == ALLY
	r.alive, r.kind, r.kind2 = #k.members, kind, kind2
	r.flag = flag
	r.s, r.x, r.z = k.s, if on then k.u else k.cx, if on then k.v else k.cz
	r.vx, r.vz, r.state, r.aloft = k.vx, k.vz, state, k.flies == true
	r.fx, r.fz, r.facing = if on then k.ufx else k.fx, if on then k.ufz else k.fz, nil
	if stable then
		k.stationaryRecord = r
	elseif saved then
		k.stationaryRecord = nil
	end
	return r
end

local function regimentRecord(r)
	return {
		id = r.id, ally = r.faction == ALLY, count = r.count, x1 = r.x1, z1 = r.z1, x2 = r.x2, z2 = r.z2,
		vx = r.vx, vz = r.vz, state = if r.routed then STATE.routed elseif r.fighting then STATE.fighting else STATE.marching,
		qvx = math.round(r.vx * 4), qvz = math.round(r.vz * 4),
	}
end

-- Snapshots after each tick, one packet per player (BugNet, docs/band-plan.md section 6):
--   live bugs within LIVE_NEAR of their camera focus: the nearest (their band 2 budget) every tick, the rest every
--   fifth (2 Hz); loose bugs (no block) further out once a second,
--   block records: within BLOCK_NEAR every 2 s and whenever one changes, further out on new orders, on its count
--   crossing a step of 4 (at most every 5 s), and every 30 s; each block is looked at twice a second,
--   regiments on change and every 30 s, volleys near them, and every id that died or went back to numbers.
-- Capture tick data before combat, new orders, or removals can change it.
-- Only packet selection, encoding and delivery are deferred. The next movement
-- tick drains remaining recipients before any scratch or dead IDs are reused.
local cells, cellPool, liveRecords, loose, near, d2Of = {}, {}, {}, {}, {}, {}
local regiments, regRecords = {}, {}
local lookAt = {} -- player -> their focus as the tick was captured
-- Large salvos are usually concentrated on a few fronts. Index once, then
-- retrieve only nearby cells. Sort original indices to preserve event order.
local volleyCells, volleyPool, volleyIds = {}, {}, {}
local function selectVolleys(out, volleys, indexed, fx, fz)
	local limit = BLOCK_NEAR * BLOCK_NEAR
	if not indexed then
		for _, v in volleys do
			local dx, dz = v.x - fx, v.z - fz
			if dx * dx + dz * dz < limit then out[#out+1] = v end
		end
		return
	end
	table.clear(volleyIds)
	local cx, cz = fx // BLOCK_NEAR, fz // BLOCK_NEAR
	local matches = 0
	for gx = cx-1, cx+1 do
		for gz = cz-1, cz+1 do
			local cell = volleyCells[cellKey(gx, gz)]
			if not cell then continue end
			-- A packed front can put most shots in just two cells. Avoid
			-- sorting a large fraction of the packet in that case.
			if matches > 0 and #volleyIds + #cell > #volleys / 3 then
				return selectVolleys(out, volleys, false, fx, fz)
			end
			matches += 1
			for _, i in cell do
				local v = volleys[i]
				local dx, dz = v.x - fx, v.z - fz
				if dx * dx + dz * dz < limit then volleyIds[#volleyIds+1] = i end
			end
		end
	end
	if matches > 1 then table.sort(volleyIds) end
	for j,i in volleyIds do out[j] = volleys[i] end
end
local pending = nil
local dueBlocks, unchanged, nearOnly = {}, {}, {}
local captured = {} -- block IDs ever offered to recipients, cleared on removal
local packet = { live = {}, blocks = {}, moved = {}, volleys = {}, regiments = {}, onto = {}, ontoB = {} }
-- A live record into packet p, with its surface alongside if it's off the ground.
-- shortcut: the surface goes with every record off the ground, not only on change (plan section 7), so a client never
-- has to remember it; track what each player was told if walls fill up and onto costs show in the stress readout.
local function addLive(p, r)
	p.live[#p.live + 1] = r
	if r.s ~= 0 then
		p.onto[#p.onto + 1] = { id = r.id, s = r.s }
	end
end
function Bugs.capture(dead: { number })
	if stepCount % 10 == 1 then
		shareBudget()
	end
	local now = os.clock()
	local gone = goneBlocks
	goneBlocks = {}
	local goneB = table.create(#gone)
	for i, k in gone do
		goneB[i] = k.id
		captured[k.id] = nil
	end
	local goneR = Bugs.goneRegiments
	Bugs.goneRegiments = {}
	local volleys = Bugs.volleys
	Bugs.volleys = {}
	local players = Players:GetPlayers()
	if #players == 0 then return end
	table.clear(regiments)
	table.clear(regRecords)
	for i, r in Bugs.regiments do
		regiments[i], regRecords[i] = r, regimentRecord(r)
	end
	local band3, slow, bucket = stepCount % 5 == 0, stepCount % 10 == 0, stepCount % 5
	local time = workspace:GetServerTimeNow()
	-- Live bugs and corpses, bucketed once a tick in cells of LIVE_NEAR, so each player reads only the 3x3 cells
	-- around its focus. order: each one's place in Bugs.list then corpses, which is the order its record goes out in
	-- (the client caps ouch sounds per packet, so the order picks which bugs get one). loose: the ones in no block,
	-- in that order, which go to every player on slow ticks.
	-- Share the current bucket across recipients.
	table.clear(dueBlocks)
	table.clear(unchanged)
	table.clear(nearOnly)
	-- A never-captured ID forces a full record for every viewer. When all
	-- cursors agree, nobody can get past 300 such records in this packet.
	-- Keep the full bucket length so cursors still wrap at the same place.
	-- (On the mega map a packet passes over those far from its player, and so gets past them: all are captured.)
	local start, aligned = nil, not Surfaces.aloft
	local groups = if #players>1 and not Surfaces.aloft then {} else nil
	if groups then
		for _,viewer in players do
			local state=sentTo[viewer]
			local key=state and state.tokens[bucket] or false
			groups[key]=(groups[key] or 0)+1
		end
	end
	for _, plr in players do
		local st = sentTo[plr]
		local cursor = st and st.cursors[bucket] or 0
		if start and start ~= cursor then
			aligned = false
			break
		end
		start = cursor
	end
	-- On deployment most buckets have a long untouched suffix. Stop
	-- filtering once every viewer must fill a packet before wrapping.
	-- One extra live entry preserves the exact end-of-bucket cursor rule.
	local offset = start or 0
	local count, guaranteed = 0, 0
	for _, k in Bugs.buckets[bucket] do
		if #k.members == 0 then continue end
		count += 1
		dueBlocks[count] = k
		if aligned and count > offset then
			if guaranteed == BLOCKS_PER_TICK then break end
			if not captured[k.id] then guaranteed += 1 end
		end
	end
	local unseen = 0
	local fresh = aligned and #players > 1 and count > BLOCKS_PER_TICK
	local index = if aligned and count > 0 then (start or 0) % count else 0
	for _ = 1, count do
		index = if index == count then 1 else index + 1
		local k = dueBlocks[index]
		dueBlocks[index] = blockRecord(k, index)
		if not captured[k.id] then
			captured[k.id] = true
			unseen += 1
			if aligned and unseen == BLOCKS_PER_TICK then break end
		else
			fresh = false
		end
	end
	fresh = fresh and not Surfaces.aloft
	emptyGrid(cells, cellPool)
	local solo = #players == 1
	emptyGrid(volleyCells, volleyPool)
	local indexedVolleys = #players >= 4 and #volleys >= 128
	if indexedVolleys then
		for i, v in volleys do
			local cell = cellIn(volleyCells, volleyPool, cellKey(v.x // BLOCK_NEAR, v.z // BLOCK_NEAR))
			cell[#cell+1] = i
		end
	end
	table.clear(loose)
	local n = 0
	-- Where everyone looks now, x and z in turn; each player's packet is made from the same spot. Bugs out of everyone's reach
	-- need no record.
	table.clear(lookAt)
	local looks = {}
	for _, plr in players do
		local f = focusOf[plr]
		if not f then
			local root = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			f = root and root.Position
		end
		if f then
			lookAt[plr] = f
			looks[#looks + 1] = f.X
			looks[#looks + 1] = f.Z
		end
	end
	for _, list in { Bugs.list, corpses } do
		for _, b in list do
			if b.guise then continue end -- the clients see its hero
			if not (slow and not b.block) then
				local x, z, seen = b.x, b.z, false
				for i = 1, #looks, 2 do
					local dx, dz = x - looks[i], z - looks[i + 1]
					if dx * dx + dz * dz < LIVE_NEAR * LIVE_NEAR then
						seen = true
						break
					end
				end
				if not seen then continue end
			end
			n += 1
			local k = if b.block and not b.retreat then b.block else nil
			-- Reuse only after the previous delivery has drained. Overwrite optional fields too.
			local r = liveRecords[n]
			if not r then
				r = {order = n}
				liveRecords[n] = r
			end
			r.id, r.kind, r.owner, r.ally = b.id, b.kind, b.ownerIndex, b.faction == ALLY
			r.s, r.cx, r.cz = if b.mount then Scale.ID else b.s, b.x, b.z
			r.x = if b.s ~= 0 then b.u else b.x
			r.z = if b.s ~= 0 then b.v else b.z
			r.hp, r.attacks = b.hp / b.stats.hp, b.attacks
			r.h = if b.air then b.air.h else b.hover or b.raised or 0 -- raised: an outpost's gun, on its pillar (Structures.luau)
			r.block = if k then k.id else 0
			r.slot = if k then b.rank else 0
			if not solo then
				local cell = cellIn(cells, cellPool, cellKey(b.x // LIVE_NEAR, b.z // LIVE_NEAR))
				cell[#cell + 1] = r
			end
			if slow and not b.block then loose[#loose + 1] = r end
		end
	end
	local byOrder = function(a, b)
		return a.order < b.order
	end
	-- Shared only across deliveries of this immutable snapshot.
	local captureCache = if solo then nil else {}
	-- A complete batch of never-seen IDs has identical full records for
	-- all aligned viewers, regardless of focus. Retain only this capture.
	-- A full deployment packet with no personal records is identical for
	-- every aligned observer. Keep it only until this capture drains.
	local initialBatch, initialSurfaces, initialCursor, initialBuffer
	-- Equal bucket histories can share the entire decision stream, not just
	-- encoded records. Tokens carry no references to earlier snapshots.
	local wide = Surfaces.aloft -- the mega map: only what's near a player, and that's his alone (BugNet's middle)
	local plans = if not solo and not wide then {} else nil
	local deployed = {}
	local function matches(plan, fx, fz)
		for _, r in plan.inside do
			if (r.cx-fx)^2+(r.cz-fz)^2 >= BLOCK_NEAR*BLOCK_NEAR then return false end
		end
		for _, r in plan.outside do
			if (r.cx-fx)^2+(r.cz-fz)^2 < BLOCK_NEAR*BLOCK_NEAR then return false end
		end
		return true
	end
	local function deliver(plr)
		if not plr.Parent then return end
		local st = sentTo[plr]
		if not st then
			st = { blocks = {}, regs = {}, cursors = {}, tokens = {} }
			sentTo[plr] = st
		end
		for _, k in gone do
			st.blocks[k.id] = nil
		end
		local f = lookAt[plr]
		local blockPlan
		local p = packet
		p.time, p.dead, p.goneB, p.goneR = time, dead, goneB, goneR
		table.clear(p.live)
		table.clear(p.blocks)
		table.clear(p.moved)
		table.clear(p.volleys)
		table.clear(p.regiments)
		table.clear(p.onto)
		table.clear(p.ontoB)
		if f then
			local fx, fz = f.X, f.Z
			if n > 0 then
				table.clear(near)
				table.clear(d2Of)
				if solo then
					-- Records are already in packet order. Only read this tick's active prefix.
					for i = 1, n do
						local b = liveRecords[i]
						local dx, dz = b.cx - fx, b.cz - fz
						local d2 = dx * dx + dz * dz
						if d2 < LIVE_NEAR * LIVE_NEAR then
							near[#near + 1] = b
							d2Of[b.order] = d2
						end
					end
				else
					local cx, cz = fx // LIVE_NEAR, fz // LIVE_NEAR
					for gx = cx - 1, cx + 1 do
						for gz = cz - 1, cz + 1 do
							local cell = cells[cellKey(gx, gz)]
							if cell then
								for _, b in cell do
									local dx, dz = b.cx - fx, b.cz - fz
									local d2 = dx * dx + dz * dz
									if d2 < LIVE_NEAR * LIVE_NEAR then
										near[#near + 1] = b
										d2Of[b.order] = d2
									end
								end
							end
						end
					end
					-- Dense battles cost less to gather in original order than to
					-- comparator-sort hundreds of records for every viewer.
					if #near * 6 > n then
						local j = 0
						for i = 1, n do
							if d2Of[i] then
								j += 1
								near[j] = liveRecords[i]
							end
						end
					elseif #near > 1 then
						table.sort(near, byOrder)
					end
				end
				if slow then
					for _, b in loose do
						if not d2Of[b.order] and not (wide and (b.cx - fx) ^ 2 + (b.cz - fz) ^ 2 > BugNet.FAR ^ 2) then
							addLive(p, b)
						end
					end
				end
				local budget = budgetOf[plr] or D.pc
				if #near > budget then
					-- Nearest first: distance and order in one number each, as numbers sort several times faster than records.
					for i, b in near do
						near[i] = math.floor(d2Of[b.order] * 4194304) * 65536 + b.order
					end
					table.sort(near)
					for i = 1, if band3 then #near else budget do
						addLive(p, liveRecords[near[i] % 65536])
					end
				else
					for _, b in near do
						addLive(p, b)
					end
				end
			end

			-- Resume after a full packet so a constantly moving front cannot starve later blocks.
			local start = st.cursors[bucket] or 0
			local history, count = st.blocks, #dueBlocks
			local index = if count > 0 then start % count else 0
			local token = st.tokens[bucket] or false
			local plan = plans and plans[token]
			if plan and matches(plan,fx,fz) then
				blockPlan=plan
				table.move(plan.blocks,1,#plan.blocks,1,p.blocks)
				table.move(plan.moved,1,#plan.moved,1,p.moved)
				table.move(plan.surfaces,1,#plan.surfaces,1,p.ontoB)
				for _,r in plan.updates do history[r.id]=r end
				st.cursors[bucket],st.tokens[bucket]=plan.cursor,plan.token
			elseif initialBatch then
				st.tokens[bucket]=deployed[token] or {}
				table.move(initialBatch, 1, #initialBatch, 1, p.blocks)
				table.move(initialSurfaces, 1, #initialSurfaces, 1, p.ontoB)
				for _,r in initialBatch do history[r.id] = r end
				st.cursors[bucket] = initialCursor
			else
				local recording = groups and groups[token]>1 and not plan and not fresh
				local inside,outside
				if recording then inside,outside={},{} end
				local remaining = BLOCKS_PER_TICK
				for _ = 1, count do
					if index == count then index = 0 end
					if remaining == 0 then
						st.cursors[bucket] = index
						break
					end
					index += 1
					local k = dueBlocks[index]
					if wide and (k.cx - fx) ^ 2 + (k.cz - fz) ^ 2 > BugNet.FAR ^ 2 then continue end
					local last = history[k.id]
					-- A shared prior record implies the same decision except for camera distance.
					if last and unchanged[index] == last then continue end
					local near = last and nearOnly[index] == last
					if near then
						local dx, dz = k.cx - fx, k.cz - fz
						local skip = dx * dx + dz * dz >= BLOCK_NEAR * BLOCK_NEAR
						if recording then table.insert(if skip then outside else inside,k) end
						if skip then continue end
					end
					local r = k
					-- Most records in a saturated bucket are never reached. Quantize
					-- only when a recipient visits one, once across all recipients.
					if not r.facing then
						-- Reuse the last encoded direction only for identical inputs.
						if last and r.fx == last.fx and r.fz == last.fz then
							r.facing, r.qf = last.facing, last.qf
						else
							r.facing = math.atan2(r.fx, r.fz) % (2 * math.pi)
							r.qf = math.round(r.facing / (2 * math.pi) * 256) % 256
						end
						r.qvx, r.qvz = math.round(r.vx * 4), math.round(r.vz * 4)
					end
					if last and not near then
						local age = now - last.t
						local changed = r.qvx ~= last.qvx or r.qvz ~= last.qvz or r.qf ~= last.qf or r.state ~= last.state or r.aloft ~= last.aloft or r.kind ~= last.kind or r.kind2 ~= last.kind2 or r.flag ~= last.flag or r.s ~= last.s
						-- Keep a margin for a saturated cursor before the 35s client expiry.
						if not changed and age < 20 and r.qvx == 0 and r.qvz == 0
							and r.vx == 0 and r.vz == 0 and last.vx == 0 and last.vz == 0
							and r.x == last.x and r.z == last.z and r.alive == last.alive then
							unchanged[index] = last
							continue
						end
						if not changed and age < 30 and (age < 5 or r.alive // 4 == last.alive // 4) then
							if age < 2 and r.alive == last.alive then
								unchanged[index] = last
								continue
							end
							nearOnly[index] = last
							local dx, dz = k.cx - fx, k.cz - fz
							local skip = dx * dx + dz * dz >= BLOCK_NEAR * BLOCK_NEAR
							if recording then table.insert(if skip then outside else inside,k) end
							if skip then continue end
						end
					end
					remaining -= 1
					do
						-- Recipients of this tick's same record can share it permanently
						-- unless their last full refresh times differ.
						local full = now
						-- Short record if the client already has this block's facing, state and kinds; a full one at
						-- least every 30 s, so a client that missed one catches up.
						if last and r.s == last.s and r.qf == last.qf and r.state == last.state and r.aloft == last.aloft and r.kind == last.kind and r.kind2 == last.kind2 and r.flag == last.flag and now - last.full < 30 then
							p.moved[#p.moved + 1] = r
							full = last.full
						else
							p.blocks[#p.blocks + 1] = r
						end
						-- Never retain pooled scratch in a player's history.
						if not r.full then
							r = table.clone(r)
							r.t, r.full = now, full
							dueBlocks[index] = r
						elseif r.full ~= full then
							r = table.clone(r)
							r.full = full
						end
						history[k.id] = r
						if k.s ~= 0 then
							p.ontoB[#p.ontoB + 1] = { id = k.id, s = k.s }
						end
					end
				end
				local successor=if wide or next(st.tokens)==nil or token==false or (groups and groups[token]>1) then {} else token
				st.tokens[bucket]=successor
				if recording then
					local updates=table.create(#p.blocks+#p.moved)
					for _,r in p.blocks do updates[#updates+1]=history[r.id] end
					for _,r in p.moved do updates[#updates+1]=history[r.id] end
					plans[token]={token=successor,updates=updates,cursor=st.cursors[bucket],
						blocks=table.clone(p.blocks),moved=table.clone(p.moved),surfaces=table.clone(p.ontoB),
						inside=inside,outside=outside}
					blockPlan=plans[token]
				end
				if fresh and #p.blocks == BLOCKS_PER_TICK then
					deployed[token]=successor
					initialBatch, initialSurfaces = table.create(#p.blocks), table.clone(p.ontoB)
					initialCursor = st.cursors[bucket]
					-- Keep the immutable history clones, never pooled packet scratch.
					for i, record in p.blocks do
						initialBatch[i] = history[record.id]
					end
				end
			end

			for i, r in regiments do
				local rec = regRecords[i]
				if wide and (rec.x1 - fx) ^ 2 + (rec.z1 - fz) ^ 2 > BugNet.FAR ^ 2 then continue end
				local last = st.regs[r]
				if not last or now - last.t >= 30 or rec.count ~= last.count or rec.qvx ~= last.qvx or rec.qvz ~= last.qvz or rec.state ~= last.state then
					rec = table.clone(rec) -- this player's own, as for blocks
					p.regiments[#p.regiments + 1] = rec
					rec.t = now
					st.regs[r] = rec
				end
			end

			selectVolleys(p.volleys, volleys, indexedVolleys, fx, fz)
		end
		for r in st.regs do
			if r.gone then
				st.regs[r] = nil
			end
		end
		p.middle = nil
		if not BugNet.empty(p) then
			p.middle = if wide and f then { { x = f.X, z = f.Z } } else nil
			local shared = initialBatch and #p.blocks == BLOCKS_PER_TICK and #p.live==0
				and #p.regiments==0 and #p.volleys==0 and #p.moved==0 and #p.onto==0
			-- Shared death/removal lists are capture-wide. Only reuse bytes
			-- when the full set of personal sections is empty.
			local common=blockPlan and #p.live==0 and #p.onto==0 and #p.regiments==0 and #p.volleys==0
			local encoded = (common and blockPlan.buffer) or (shared and initialBuffer) or BugNet.pack(p, captureCache)
			if common then blockPlan.buffer=encoded end
			if shared then initialBuffer = encoded end
			snapshot:FireClient(plr, encoded)
		end
	end
	pending = {players = players, deliver = deliver, first = 1, slices = 0}
end

-- Slice delivery between simulation deadlines. A forced drain protects scratch reuse.
-- army's blocks and regiments have been put elsewhere: everyone is told anew where they are.
function Bugs.resend(army)
	for _, st in sentTo do
		for _, k in Bugs.blocks do
			if (k.army or k.follows) == army then
				st.blocks[k.id] = nil
			end
		end
		for r in st.regs do
			if r.army == army then
				st.regs[r] = nil
			end
		end
	end
end

function Bugs.send(force: boolean)
	local job = pending
	if not job then return end
	local start = os.clock()
	local count = #job.players
	job.slices += 1
	-- Always finish by the third available frame. Combat and band passes
	-- can occupy two of the five frames before the next 10 Hz tick.
	local quota = math.ceil((count-job.first+1)/math.max(1,4-job.slices))
	for i = job.first, count do
		job.deliver(job.players[i])
		if not force and i < count and i-job.first+1 >= quota and os.clock() - start >= 0.0015 then
			job.first = i + 1
			return
		end
	end
	pending = nil
end

return Bugs
