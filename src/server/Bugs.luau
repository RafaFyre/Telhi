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
local Surfaces = require(ReplicatedStorage.Shared.Surfaces)
local Climb = require(ReplicatedStorage.Shared.Climb)
local Routes = require(script.Parent.Routes)
local Armory = require(script.Parent.Armory)
local HERO_FEET = require(script.Parent.HeroBody).ROOT_Y -- a hero's root centre above its feet

local ALLY = Config.AllyFaction
local F = Config.Field

local Bugs = {}
Bugs.list = {} :: { any }
Bugs.stash = nil :: { pos: Vector3, radius: number }?
-- The base's middle and radius, the fortress included: what guards stand round (Structures.luau). The stash without one.
Bugs.home = nil :: { pos: Vector3, radius: number }?
-- The fortress, if the map has one: its solid boxes, and the box round them all (world x0..x1, z0..z1).
Bugs.fort = nil :: any
Bugs.front = nil :: Vector3? -- where AI heroes hold instead of the stash (set by Director during Carnage)
Bugs.onStashHit = function(_damage: number) end
Bugs.byId = {} :: { [number]: any } -- Strategic View orders name bugs by their snapshot id
-- AI heroes (AiHeroes.luau): { Character: Model?, hero, Name }. They own creeps like players do; anything with a
-- Character can be an owner, and owners with none (the General) just never have creeps follow them.
Bugs.aiHeroes = {} :: { any }
-- Blocks (formations) that generals move (Field.luau, General.luau): { faction, members, cx, cz (its front rank's
-- centre), tx, tz (where it's going), fx, fz (its facing), started (bugs when it took the field), speed, forming }.
-- Each tick here they move, and their bugs walk to their places in the ranks.
-- The band plan (docs/band-plan.md): a block member is either live (in Bugs.list, stepped one by one, `live` true)
-- or numbers (only in its block's members, no position and no id, standing at its place in the ranks; `live` false).
-- Blocks.luau decides which, and runs the numbers' fights. Each block has a u16 `id` for the network, `target`
-- (the enemy block its general ordered it at, Field.luau), `band` (2-6) and `vx, vz` (its velocity this tick).
Bugs.blocks = {} :: { any }
Bugs.blockById = {} :: { [number]: any }
-- Regiments (band 6, Blocks.luau): a whole wing far from every hero, its members kept here as numbers.
Bugs.regiments = {} :: { any }
-- Volleys this second, { from, at, shells, kind }, sent to players near them (Blocks.luau fills it).
Bugs.volleys = {} :: { any }
-- The live objective's spot during an Onslaught wave (Director sets it), which generals fight over (Tactics.luau).
Bugs.objective = nil :: Vector3?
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
local nextMarch = 0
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

-- Runs every tick, so a sound starts and stops the moment its block does; only the position update is held to 2 Hz.
local function updateMarch(now: number)
	local move = now >= nextMarch
	if move then
		nextMarch = now + 0.5 -- 2 Hz is plenty for a sound's position, and keeps replication light
	end
	for _, k in Bugs.blocks do
		local near = false
		if k.marching and not k.flies then
			for _, f in focusOf do
				local dx, dz = f.X - k.cx, f.Z - k.cz
				if dx * dx + dz * dz < MARCH_NEAR * MARCH_NEAR then
					near = true
					break
				end
			end
		end
		local s = k.sound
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
			s.SoundId = MARCH[math.random(#MARCH)]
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
		if s and move then
			s.Parent.Position = Vector3.new(k.cx, Surfaces.ground(k.cx, k.cz) + 1, k.cz)
		end
	end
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

-- Makes a bug live: an id and a place in Bugs.list, standing at (x, z).
local function goLive(bug, x: number, z: number)
	bug.x, bug.z = x, z
	bug.id = claimId()
	bug.live = true
	bug.phase = #Bugs.list % 2
	table.insert(Bugs.list, bug)
	Bugs.byId[bug.id] = bug
end

-- A new bug standing at position, facing -Z like its model. owner: a Player, an AI hero or the General's table.
function Bugs.spawn(faction: string, stats, position: Vector3, owner: any?, slot: number?, rally: Vector3?)
	local bug = newBug(faction, stats, owner, slot, rally)
	goLive(bug, position.X, position.Z)
	return bug
end

-- A new numbers member of `block` (docs/band-plan.md): no position or id until Blocks wakes it. For armies spawned far
-- from every hero, so a battle of 100,000 never puts them all in Bugs.list.
function Bugs.spawnNumber(faction: string, stats, block, owner: any?)
	local bug = newBug(faction, stats, owner, nil, nil)
	Bugs.join(block, bug)
	return bug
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
	Bugs.blockById[block.id] = block
	return block
end

-- A hero's creeps (a player's or an AI hero's) stay live: Strategic View and platoon cards name them by id.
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
	end
	Bugs.fort = f
end

-- The fortress's nearest point to (x, y, z) if it's closer than `within`, and how far; math.huge, nil if not.
function Bugs.nearFort(x: number, y: number, z: number, within: number): (number, Vector3?)
	local f = Bugs.fort
	if not f or x < f.x0 - within or x > f.x1 + within or z < f.z0 - within or z > f.z1 + within then
		return math.huge, nil -- most bugs, most ticks
	end
	local p, best, at = Vector3.new(x, y, z), within, nil
	for _, b in f.boxes do
		local l, h = b.cf:PointToObjectSpace(p), b.size / 2
		local q = Vector3.new(math.clamp(l.X, -h.X, h.X), math.clamp(l.Y, -h.Y, h.Y), math.clamp(l.Z, -h.Z, h.Z))
		local d = (l - q).Magnitude
		if d < best then
			best, at = d, b.cf:PointToWorldSpace(q)
		end
	end
	return if at then best else math.huge, at
end
do
	Bugs.setFort({ { cf = CFrame.new(10, 5, 0), size = Vector3.new(10, 10, 10) } })
	local d, at = Bugs.nearFort(0, 0, 0, 20)
	assert(d == 5 and at == Vector3.new(5, 0, 0), "nearFort: the wall's nearest point")
	assert(Bugs.nearFort(0, 0, 0, 4) == math.huge and Bugs.nearFort(10, 5, 0, 4) == 0, "nearFort: too far, and inside")
	Bugs.fort = nil
end

-- Puts a bug in the block's last place (leaving any block it was in).
-- Where a block's flagbearer stands in it (Bugs.step keeps him there): its middle, or, with more blocks beside it, the edge
-- that's the middle of its big block, as those are two blocks across. col: its place from the left in `across`.
function Bugs.seat(k, col: number, across: number)
	local slot = if col % 2 == 0 then F.files + 1 elseif col < across then F.files else F.files // 2
	if k.seat ~= slot then
		k.seat, k.dirty = slot, true
	end
end

function Bugs.join(block, bug)
	if bug.block and bug.block ~= block then
		bug.block.dirty = true -- so the block it left drops it next tick, numbers or not
	end
	table.insert(block.members, bug)
	bug.block, bug.rank = block, #block.members
	block.dirty = true
	if heroOwned(bug.owner) then
		block.owned = true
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
			s, u, v = Surfaces.place(0, k.cx, k.cz, k.fx, k.fz, rank, F.files, F.spacing)
		else
			s, u, v = Surfaces.place(k.s, k.u, k.v, k.ufx, k.ufz, rank, F.files, F.spacing)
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

-- A bug's position: where it stands if live, else its place in its block (or its regiment's centre).
function Bugs.posOf(b): Vector3
	if b.live then
		return if b.s == 0 then Vector3.new(b.x, Surfaces.ground(b.x, b.z) + b.y, b.z) else Surfaces.frame(b.s, b.u, b.v, b.y).Position
	elseif b.block then
		local s, u, v = Bugs.spot(b.block, b.rank)
		return if s == 0 then Vector3.new(u, Surfaces.ground(u, v) + b.y, v) else Surfaces.frame(s, u, v, b.y).Position
	elseif b.regiment then
		local r = b.regiment
		local x, z = (r.x1 + r.x2) / 2, (r.z1 + r.z2) / 2
		return Vector3.new(x, Surfaces.ground(x, z) + b.y, z)
	end
	return Vector3.zero
end

-- The same, as high as it's flying: where shots leave from and go to. (Blows and blasts go by posOf, so a hero on the
-- ground still reaches a flyer over their head.)
function Bugs.aimOf(b): Vector3
	return Bugs.posOf(b) + Vector3.yAxis * math.max(0, b.live and b.hover or 0)
end

-- Every living bug: live ones, block members kept as numbers, and regiments' members. Builds a list: for once-a-
-- second passes (Director, General, Field), not per tick.
function Bugs.all(): { any }
	local out = table.clone(Bugs.list)
	for _, k in Bugs.blocks do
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
		if k.faction == ALLY then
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

-- Numbers member -> live bug at its place.
function Bugs.wake(m)
	if m.live or m.hp <= 0 or not m.block then
		return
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
	if t.fly then -- already up, where the clients drew it (BugView), or on foot
		m.hover = if k.flies then t.fly + select(2, Traits.drift(k.id * F.size + m.rank)) else nil
	end
	m.near, m.lastAttack = nil, 0
	k.dirty = true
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
function Bugs.sleepNow(b)
	if not b.live then
		return
	end
	local i = table.find(Bugs.list, b)
	if i then
		Bugs.list[i] = Bugs.list[#Bugs.list]
		Bugs.list[#Bugs.list] = nil
	end
	Bugs.byId[b.id] = nil
	table.insert(sleptIds, b.id)
	b.live, b.sleep, b.id, b.near, b.stun, b.air = false, nil, 0, nil, nil, nil
end

-- Wakes every numbers member within r of (x, z): a hero's swing or ability is about to hit there (Main, Abilities).
-- Ignores the live cap; Blocks puts the surplus back to sleep at its rate.
function Bugs.awaken(x: number, z: number, r: number)
	local reach = r + F.files * F.spacing -- a block's front centre can be half its width from its farthest member
	for _, k in Bugs.blocks do
		local dx, dz = k.cx - x, k.cz - z
		if dx * dx + dz * dz < reach * reach then
			for _, m in k.members do
				if not m.live and m.hp > 0 then
					local mx, mz = Bugs.place(k, m.rank)
					if (mx - x) ^ 2 + (mz - z) ^ 2 < r * r then
						Bugs.wake(m)
					end
				end
			end
		end
	end
end

-- from (optional): where the hit came from. heft (optional): how heavy the weapon or shell; past the bug's mass it
-- knocks the bug back, away from `from` (Rules.knockback).
function Bugs.hit(bug, damage: number, ap: number, from: Vector3?, heft: number?): number
	local dealt = Rules.damage(damage, ap, bug.stats.light, bug.stats.heavy)
	bug.hp -= dealt -- removed at the end of step()
	if not bug.live then -- numbers: its block drops it next tick; nothing to throw
		if bug.block then
			bug.block.dirty = true
		end
		return dealt
	end
	if from and heft then
		Bugs.knock(bug, from, Rules.knockback(heft, bug.stats.mass)) -- a killing hit still throws it (as a corpse)
	end
	if bug.hp <= 0 then
		bug.killed = true -- dies with a puff; bugs removed by a reset just vanish
	end
	return dealt
end

-- Knockback: the bug is thrown `dist` studs away from `from` in an arc (Bugs.step flies it), bowling over the bugs
-- it passes through low. A bug in the air doesn't walk, fight or block anyone.
-- time (optional): seconds in the air, for a jump (Leap) rather than a blow: it lands softly.
local GRAVITY = 80 -- studs/s², for arcs only: bugs aren't physics
function Bugs.knock(bug, from: Vector3, dist: number, time: number?)
	if dist < 0.1 or bug.stats.static or not bug.live then
		return
	end
	local h0 = 0
	if bug.s ~= 0 then -- knocked off a wall or roof: it falls (Climb.off), thrown out from a wall
		local out
		h0, out = Climb.off(bug)
		if out.X * out.X + out.Z * out.Z > 0.25 then
			from = Vector3.new(bug.x - out.X, 0, bug.z - out.Z)
		end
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
	if not bug.live or bug.stats.static then
		return
	end
	local air, h0 = bug.air, 0
	if bug.stats.traits.fly and not air then
		h0, bug.hover = bug.hover or 0, nil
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
	Bugs.hit(attacker, dmg * c.mul, s.ap, target.root.Position, (s.heft or 1) + 10)
	Fx.ring(target.root.Position, 4, Color3.fromRGB(255, 230, 120))
	return true
end

-- A hero stopped in its tracks for t seconds. WalkSpeed set here reaches a player's own client too.
local function stagger(hum: Humanoid, t: number)
	if t <= 0 then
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
		if b.faction == faction and b.hp > 0 then
			n += 1
		end
	end
	for _, k in Bugs.blocks do
		if k.faction == faction then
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
	for _, b in Bugs.list do
		if b.owner == owner then
			b.hp = 0
		end
	end
end

function Bugs.clear()
	for _, b in Bugs.list do
		b.hp = 0
	end
	for _, k in Bugs.blocks do
		for _, m in k.members do
			m.hp = 0
		end
		k.dirty = true
	end
	for _, r in Bugs.regiments do
		r.gone = true -- Blocks drops it and tells the clients
	end
end

local function rootOf(owner: any?): BasePart?
	local char = owner and owner.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum and hum.Health > 0 then
		return char:FindFirstChild("HumanoidRootPart") :: BasePart?
	end
	return nil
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
function Bugs.heroes(want: ((any) -> boolean)?): { any }
	local out = {}
	for _, plr in Players:GetPlayers() do
		if want and not want(Armory.hero(plr)) then
			continue
		end
		local root = if plr:GetAttribute("InHub") then nil else rootOf(plr) -- the hub isn't on the battle map
		if root then
			local hum = (root.Parent :: Model):FindFirstChildOfClass("Humanoid")
			table.insert(out, { owner = plr, root = root, hum = hum, hero = asTired(hum, Armory.hero(plr)), mode = plr:GetAttribute("Mode") })
		end
	end
	for _, ai in Bugs.aiHeroes do
		local root = if want and not want(ai.hero) then nil else rootOf(ai)
		if root then
			local hum = (root.Parent :: Model):FindFirstChildOfClass("Humanoid")
			table.insert(out, { owner = ai, root = root, hum = hum, hero = asTired(hum, ai.hero), mode = "Onslaught" })
		end
	end
	return out
end

-- Rows of ten (a hero commands up to 100), used behind the hero and around a rally point.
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

-- Moves a grounded bug by (dx, dz) where another body shoved it.
local function shove(o, dx: number, dz: number)
	if Nav.blocked(o.x + dx, o.z + dz) and not Nav.blocked(o.x, o.z) then
		return -- not into a wall
	end
	o.px += dx
	o.pz += dz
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
		local s, u, v = Bugs.spot(o.block, o.rank)
		if s == 0 then
			return u, Surfaces.ground(u, v), v
		end
		local p = Surfaces.frame(s, u, v, 0).Position
		return p.X, p.Y, p.Z
	end
	return nil, nil, nil
end

-- A sniper's pick (Traits.focus): of the members within reach (r2, squared) of (px, py, pz), the one with the most HP to
-- its name, the nearest of equals; `near`, at near2, if none is.
local function toughest(members, px: number, py: number, pz: number, r2: number, near, near2: number): (any, number)
	local best, best2, most = near, near2, 0
	for _, m in members do
		local mx, my, mz
		if m.hp > 0 and m.stats.hp >= most then
			mx, my, mz = xyzOf(m)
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

-- How high a live bug flies now (its Traits.fly), or nil for one on foot: as its block does (k.flies). On its own, only a
-- bomber and an escort of a hero in the air (b.aloft, Abilities) fly.
local function wingsOf(b): number?
	local t = b.stats.traits
	if not t.fly or (b.aloft or 0) > 0 then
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

-- Whether b can land a hit on target from where it stands (section 6): a shot needs a clear line to it, a bite the two
-- on the same surface or on two linked across an edge.
local function canHit(b, target, isBug: boolean): boolean
	if b.stats.ranged then
		local to = if isBug then Bugs.aimOf(target) elseif target.root then target.root.Position else target.pos
		return Surfaces.clear(Bugs.aimOf(b), to)
	elseif isBug and not wingsOf(b) then
		return Surfaces.touching(b.s, if target.live then target.s elseif target.block then (Bugs.spot(target.block, target.rank)) else 0)
	end
	return true -- a hero or the stash, or on the wing: 3D reach is enough
end

-- Swings landing: a bug's hit lands Config.AttackWindup after it starts its swing (when BugAnim's swing connects).
-- Every swing waits the same time, so a queue in the order they started is also the order they land: one list
-- drained each frame instead of a thread per swing. Entries: { at (os.clock), b, s (its stats), target, isBug, dmg }.
local swings, swingHead, swingTail = {}, 1, 0

local function land(w)
	local b, s, target, dmg = w.b, w.s, w.target, w.dmg
	if b.hp <= 0 or not b.live then
		return -- killed mid-swing, or back to numbers (nowhere to swing from)
	end
	if s.ranged then
		Bugs.fire(b, target, w.isBug)
		return
	end
	if w.isBug then
		if target.hp > 0 then
			Bugs.hit(target, dmg, s.ap, Bugs.posOf(b), s.heft)
		end
	elseif target.hum then
		if target.hum.Health > 0 then
			-- Heroes wear armor too.
			if Bugs.countered(target, b, dmg, s) then
				return
			end
			target.hum:TakeDamage(Rules.damage(dmg, s.ap, target.hero.lightArmor, target.hero.heavyArmor) * target.hero.toughness)
		end
	elseif target.stash then
		Bugs.onStashHit(dmg)
	end
end

RunService.Heartbeat:Connect(function()
	local now = os.clock()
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
		swingHead, swingTail = 1, 0 -- empty: start the indexes over
	end
end)

-- Flyers (Traits.fly).
local CLIMB = 24 -- studs a second they rise and drop
local DIVE = 8 -- studs along the ground to its enemy from which one without a gun comes down to fight
local LOOK = 8 -- studs ahead it looks for a roof to rise over
local function topAt(x: number, z: number): number -- world height of the highest roof there, or the ground
	local _, _, _, y = Surfaces.below(x, 1000, z)
	return math.max(Surfaces.ground(x, z), y)
end

-- Runs at 10 Hz over every bug, so it's kept lean: no bug scans for targets (its general hands it one, Field.target),
-- distances are compared squared (no Vector2s), and each owner's hero is looked up once per tick, not once per creep.
local UPSTAIRS = 5 -- studs over the ground a goal must be for a bug to climb to it rather than walk round
local stepCount = 0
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
local hits, hitPool = {}, {} -- HIT cell key -> bugs (and heroes), every faction
local roots = {} -- owner -> root part, or false
local dead = {} -- ids gone this tick, for the snapshot

function Bugs.step(dt: number, now: number)
	local started = os.clock()
	stepCount += 1
	Nav.tick()
	Routes.tick()
	Climb.tick()
	emptyGrid(hits, hitPool)
	table.clear(roots)
	table.clear(dead)
	for _, b in Bugs.list do
		if b.hp > 0 then
			b.px, b.pz = b.x, b.z
			-- its feet's world height, for 3D reach (docs/mobility-plan.md section 6)
			b.py = (if b.s == 0 then Surfaces.ground(b.x, b.z) else Surfaces.frame(b.s, b.u, b.v, 0).Y) + (if b.air then b.air.h else b.hover or 0)
			if b.s == 0 and not (b.stats.traits.fly and (b.hover or 0) >= CLEAR) then -- bugs off the ground bump no one yet (Climb.luau)
				local h = cellIn(hits, hitPool, cellKey(b.x // HIT, b.z // HIT))
				h[#h + 1] = b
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
	if stash then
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
	-- Blocks: drop the fallen (in order, so the back rank steps up into the gaps), then move each toward where its
	-- general sent it, as fast as its slowest bug.
	local blocks = {}
	for _, k in Bugs.blocks do
		-- A block of numbers whose members haven't changed keeps its ranks and speed: no pass over them.
		if k.dirty or k.hasLive then
			k.dirty = false
			local live, slowest, any, climbs, flies, bombs = {}, math.huge, false, true, true, true
			local bearer = nil
			for _, m in k.members do
				if m.hp > 0 and m.block == k and (not m.retreat or not m.live) then
					if m.retreat then
						k.retreat = m.retreat -- numbers called back: the whole block marches off (below)
					end
					live[#live + 1] = m
					m.rank = #live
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
			if bearer then -- trades places with whoever has his
				local from, to = bearer.rank, math.min(k.seat or F.files // 2, #live)
				local other = live[to]
				live[from], other.rank = other, from
				live[to], bearer.rank = bearer, to
			end
			k.bearer = bearer
			k.members = live
			k.hasLive = any
			k.winged, k.bombs = flies, bombs -- every member can fly; every one is a bomber
			k.climbs = climbs -- every member climbs: it may take routes over surfaces (Routes.steer)
			if #live > 0 then
				k.speed = slowest * 0.9 -- a little slower, so stragglers catch up
			end
		end
		local live = k.members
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
			local over = Routes.steer(k, k.speed * dt, dt)
			if over ~= nil then
				k.marching = over
			else
				local tx, tz = k.tx, k.tz
				if not k.flies and Nav.blocked(tx, tz) then
					tx, tz = Nav.free(tx, tz) -- sent into a wall: to the open ground beside it, so it can arrive
					if not k.ts then -- (sent onto a roof: it keeps that goal, and walks to beside it first)
						k.tx, k.tz = tx, tz
					end
				end
				local dx, dz = tx - k.cx, tz - k.cz
				local d = math.sqrt(dx * dx + dz * dz)
				k.marching = d > 0.01
				if d > 0.01 then
					local nx, nz
					if k.flies then
						local a = math.min(1, k.speed * dt / d)
						nx, nz = k.cx + dx * a, k.cz + dz * a
					else
						k.nav = k.nav or {}
						nx, nz = Nav.along(k.nav, k.cx, k.cz, tx, tz, k.speed * dt) -- round clumps in its way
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
			blocks[#blocks + 1] = k
		else
			k.gone = true
			Bugs.blockById[k.id] = nil
			goneBlocks[#goneBlocks + 1] = k
			if k.sound then
				fadeOutMarch(k)
			end
		end
	end
	Bugs.blocks = blocks
	updateMarch(now)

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

	for _, b in Bugs.list do
		if b.hp <= 0 or b.stats.static then -- static: Proving Grounds dummies
			continue
		end
		if b.air then -- knocked back: flying, nothing else
			fly(b, dt, hits)
			continue
		end
		if b.stun and now < b.stun then -- staggered by a shell: stands still, pushed about by anyone
			continue
		end
		local s = b.stats
		local wings = wingsOf(b)
		local px, py, pz = b.px, b.py, b.pz
		local ownerRoot = ownerRootOf(b.owner)
		-- Its place in its block's ranks: `files` across, from the front rank back, on the block's surface.
		local slot: Vector3? = nil
		local over = false -- its way goes up the walls in its path, not round them
		local k = b.block
		if k and not b.retreat then
			local ss, su, sv = Bugs.spot(k, b.rank)
			slot = if ss == 0 then Vector3.new(su, 0, sv) else Surfaces.frame(ss, su, sv, 0).Position
			over = ss ~= 0
		end
		local anchor = slot or b.post or b.rally or (ownerRoot and ownerRoot.Position)
		local leash = if slot then F.leash else s.leash or Config.Creep.leash -- Config.Enemies units (mission engineers) carry none

		-- Nearest hostile, unless a creep has strayed too far from its hero or rally point.
		local best, bestDist, bestIsBug = nil, s.aggro, false
		local free = not b.retreat -- a called-back attacker ignores everything on its way to camp
		if b.retreat then
			local dx, dz = px - b.retreat.X, pz - b.retreat.Z
			if dx * dx + dz * dz < 16 then
				b.hp = 0 -- back at camp: leaves the field (no puff, it wasn't killed)
				continue
			end
		elseif anchor then
			local ax, az = px - anchor.X, pz - anchor.Z
			free = ax * ax + az * az < leash * leash
		end
		-- Staggered: half the bugs pick their nearest hostile from their ordered target each tick and remember it; on the
		-- other tick they only re-measure that one. It's their target if they're free to fight, and their hitbox check below.
		local near, near2 = b.near, s.aggro * s.aggro
		if s.stashOnly or b.retreat then -- stash-only bugs ignore other bugs
			near = nil
		elseif (b.phase + stepCount) % 2 == 0 then
			near = nil
			-- Ordered (docs/band-plan.md section 5): its general (Field.target, once a second) gave its block a target,
			-- or the bug itself if it is loose. A block: the nearest living member, 20 at most, live or numbers.
			-- A bug: that one. No bug scans the area. Distances are 3D (docs/mobility-plan.md section 6).
			local t = if k then k.target or k.foe else b.foe
			if t and not t.gone then
				local far = Traits.exposed(s, if t.members then t.flies else Bugs.aloft(t)) -- a Vulnerable one: seen and shot from further off
				near2 *= far * far
				if t.members then
					for _, m in t.members do
						if m.hp > 0 then
							local mx, my, mz = m.px, m.py, m.pz -- as xyzOf, without the call for a live one: the hottest loop here
							if not m.live then
								mx, my, mz = xyzOf(m)
							end
							if mx then
								local dx, dy, dz = px - mx, py - my, pz - mz
								local d2 = dx * dx + dy * dy + dz * dz
								if d2 < near2 then
									near, near2 = m, d2
								end
							end
						end
					end
					if s.traits.focus and near then
						near, near2 = toughest(t.members, px, py, pz, (s.range * far) ^ 2, near, near2)
					end
				elseif t.hp > 0 then
					local mx, my, mz = xyzOf(t)
					if mx then
						local dx, dy, dz = px - mx, py - my, pz - mz
						local d2 = Rules.edge2(dx * dx + dy * dy + dz * dz, t.stats)
						if d2 < near2 then
							near, near2 = t, d2
						end
					end
				end
			end
			b.near = near
		elseif near then
			local mx, my, mz = nil, nil, nil
			if near.hp > 0 then
				mx, my, mz = xyzOf(near)
			end
			if mx then
				local dx, dy, dz = px - mx, py - my, pz - mz
				near2 = Rules.edge2(dx * dx + dy * dy + dz * dz, near.stats)
			else
				near, b.near = nil, nil -- died since; the next scan finds another
			end
		end
		local far = if near then Traits.exposed(s, Bugs.aloft(near)) else 1
		if free then
			-- The hero its general sent it at, if any, and the stash (one point): checked every tick.
			local ht = heroAt[if k then k.heroT else b.foeHero]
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
			if b.faction ~= ALLY then
				local d, at = Bugs.nearFort(px, py, pz, bestDist)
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
		local key = if not best or bestIsBug then best elseif best.root then best.root elseif best.fort then "fort" else "stash" -- (hero entries are new each tick)
		local blocked = best ~= nil and b.noHit == key and now < (b.noHitUntil or 0)
		if best and bestDist <= reach and not blocked and now - b.lastAttack >= s.attackCooldown and not canHit(b, best, bestIsBug) then
			b.noHit, b.noHitUntil, blocked = key, now + 1, true
		end
		if best and bestDist <= reach and not blocked then
			if now - b.lastAttack >= s.attackCooldown then
				b.lastAttack = now
				-- Clients start the swing now (BugAnim); the hit lands when the swing connects, Config.AttackWindup later.
				b.attacks += 1 -- goes out in the next snapshot
				-- A shocktroop's first blow on each new target (Traits.charge).
				-- shortcut: only while it's a live bug; far blocks fight by their numbers alone (Blocks.luau).
				if s.traits.charge and b.charged ~= key then
					b.charged = key
					dmg *= s.traits.charge
				end
				swingTail += 1
				swings[swingTail] = { at = os.clock() + Config.AttackWindup, b = b, s = s, target = best, isBug = bestIsBug, dmg = dmg }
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
		elseif b.running or b.faction ~= ALLY then
			-- Waves march on the stash (and creeps off a turtle run to it, Turtles.luau), round clumps, or over them when climbers save time that way (Routes).
			local climb = Climb.climbs(s) and Routes.toStash(b)
			over = climb ~= nil and climb ~= false
			goal = stash and (if wings then stash.pos else climb or Nav.toStash(b, stash.pos))
		elseif b.rally then
			goal = if b.exact then b.rally else b.rally + slotOffset(b.slot)
		elseif ownerRoot then
			-- Past the hero's back edge: its root box is its body's footprint, so big heroes are deep.
			goal = Surfaces.over(ownerRoot.CFrame:PointToWorldSpace(slotOffset(b.slot) + Vector3.new(0, 0, ownerRoot.Size.Z / 2)), ownerRoot.Position)
		end

		if best and s.traits.bomber and not b.hold then
			-- A bomber never stops over its enemy: on with its block, or round and round above it on its own.
			local a = now * 1.5 + b.id
			goal = slot or (if bestIsBug then Bugs.posOf(best) else best.pos) + Vector3.new(math.cos(a), 0, math.sin(a)) * 10
		end
		if wings then
			-- Its height: well over whatever is under it and just ahead; near its enemy, down at that one's level.
			if not b.top or (b.phase + stepCount) % 2 == 0 then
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
			local want = b.top + math.max(wings, b.aloft or 0) + rise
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
			b.hover = math.max(0, up + math.clamp(want - Surfaces.ground(b.x, b.z) - up, -CLIMB * dt, CLIMB * dt))
		elseif s.traits.fly and (b.hover or 0) > 0 then -- landing
			b.hover = math.max(0, b.hover - CLIMB * dt)
		end

		local shut = goal ~= nil and b.s == 0 and not wings and Nav.blocked(b.x, b.z) -- it doesn't move before the wall rule below asks again
		if goal and shut then
			-- Inside a home (set down there, or shoved in): out to open ground first. The wall rule below only stops
			-- steps from open ground in, so a bug already inside would walk on through.
			local fx, fz = Nav.free(b.x, b.z)
			goal = Vector3.new(fx, 0, fz)
		end
		local pace = s.speed * Rules.rush(b.rush, now) * (b.speedMul or 1) * (if b.running then Config.Turtle.run else 1) * dt
		if goal then
			local y = Surfaces.ground(goal.X, goal.Z)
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
				-- Hitbox: never step inside another bug or a hero, of either side, so forces meet and push rather
				-- than walk through each other, and crowds don't stack. The two split the overlap by mass: a heavy
				-- bug shoves light ones out of its way, a light one slides round a heavy one. A hero's share of it
				-- is moved in the hero pass below. Checked every other tick (opposite the target scan), which is
				-- enough at a bug's pace to keep them apart.
				if (b.phase + stepCount) % 2 == 1 and not (wings and b.hover >= CLEAR) then
					local hx, hz = nx // HIT, nz // HIT
					for gx = hx - 1, hx + 1 do
						for gz = hz - 1, hz + 1 do
							local cell = hits[cellKey(gx, gz)]
							if cell then
								for _, o in cell do
									if o ~= b and not o.air then
										local sep = b.radius + o.radius
										if o.faction ~= b.faction then
											sep = math.min(sep, s.range * 0.8) -- so a melee bug can still hit what it bumps
										end
										local rx, rz = nx - o.px, nz - o.pz
										if rx * rx + rz * rz >= sep * sep then
											continue -- most of them: not worth the call
										end
										local ox, oz = overlap(nx, nz, o.px, o.pz, sep)
										if ox ~= 0 or oz ~= 0 then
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

	-- Corpses fly on; each that lands puffs and goes.
	local flying = {}
	for _, c in corpses do
		fly(c, dt, nil)
		if c.air then
			flying[#flying + 1] = c
		else
			Fx.puff(Bugs.posOf(c), c.color)
			Bugs.byId[c.id] = nil
			table.insert(dead, c.id)
		end
	end
	corpses = flying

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
				if b.block then
					b.block.dirty = true
				end
			elseif b.killed and b.air then
				corpses[#corpses + 1] = b
			else
				if b.killed then
					Fx.puff(Bugs.aimOf(b), b.color)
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
	table.move(sleptIds, 1, #sleptIds, #dead + 1, dead)
	table.clear(sleptIds)
	Bugs.send(dead)
	stepMs += ((os.clock() - started) * 1000 - stepMs) * 0.1
	if stepCount % 10 == 0 then
		ReplicatedStorage:SetAttribute("BugStepMs", math.round(stepMs * 10) / 10)
	end
end

-- Shots (Config.Enemies' shell, shellSpeed, splash, lob): a shot flies to where its target stood when it was fired
-- and lands after its flight; a hero who has moved off that spot by then dodges it. Its shell knocks back and
-- staggers what it hits, by weight (Rules.knockback, Rules.stagger); heavy ones shake screens and leave craters.
-- miss (optional): what goes off on the ground when the shot hits nothing, a shell as these; bugs dodge such a shot as heroes do.
local SHAKE_SHELL, CRATER_SHELL = 5, 8
local DODGE = 0.5 -- studs of slack around a hero a direct shot was aimed at
local DIRT = Color3.fromRGB(90, 70, 50)
local BLAST = Color3.fromRGB(255, 140, 40)

local function impact(s, faction: string, from: Vector3, aim: Vector3, target, isBug: boolean)
	local splash = s.splash or 0
	local now, missed = os.clock(), false
	local function hitBug(o)
		Bugs.hit(o, s.damage, s.ap, if splash > 0 then aim else from, s.shell)
		local t = Rules.stagger(s.shell, o.stats.mass)
		if t > 0 and o.hp > 0 and not o.stats.static then
			o.stun = math.max(o.stun or 0, now + t)
		end
	end
	local function hitHero(hum: Humanoid, hero)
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
			Bugs.shoot(r, ALLY, root.Position, if back then Bugs.posOf(back) else from, back, back ~= nil)
			return
		end
		if hum.Health > 0 then
			hum:TakeDamage(Rules.damage(s.damage, s.ap, hero.lightArmor, hero.heavyArmor) * hero.toughness) -- heroes wear armor too
			stagger(hum, Rules.stagger(s.shell, hero.mass))
		end
	end
	local function near(p: Vector3, r: number): boolean
		local dx, dz = p.X - aim.X, p.Z - aim.Z
		return dx * dx + dz * dz <= r * r
	end
	if splash > 0 then
		-- shortcut: a splash walks every bug; give it the step's grid if artillery gets common.
		for _, o in Bugs.list do
			if o.hp > 0 and o.faction ~= faction then
				local x, z = o.x, o.z -- what posOf gives on the ground, without working out its height
				if o.s ~= 0 then
					local p = Bugs.posOf(o)
					x, z = p.X, p.Z
				end
				local dx, dz, r = x - aim.X, z - aim.Z, splash + o.radius
				local up = o.stats.traits.fly and (o.hover or 0) or 0
				if dx * dx + dz * dz <= r * r and (up < CLEAR or math.abs(Bugs.aimOf(o).Y - aim.Y) <= r) then -- (a blast on the ground doesn't reach a flyer high over it)
					hitBug(o)
				end
			end
		end
		if faction ~= ALLY then
			for _, h in Bugs.heroes() do
				if near(h.root.Position, splash + math.max(h.root.Size.X, h.root.Size.Z) / 2) then
					hitHero(h.hum, h.hero)
				end
			end
			local st = Bugs.stash
			if (st and near(st.pos, splash + st.radius)) or select(2, Bugs.nearFort(aim.X, aim.Y, aim.Z, splash)) then
				Bugs.onStashHit(s.damage)
			end
		end
		Fx.puff(aim, DIRT)
	elseif isBug then
		-- Bugs don't dodge: a marching block would sidestep most shots by accident. Heroes do (below).
		if target.hp > 0 and not (s.miss and not near(Bugs.posOf(target), target.radius + DODGE)) then
			hitBug(target)
		else
			missed = true
		end
	elseif not target then
		missed = true -- a hero's shot at empty ground
	elseif target.hum then
		if target.root.Parent and near(target.root.Position, target.hit + DODGE) then
			hitHero(target.hum, target.hero)
		else
			missed = true
		end
	elseif target.stash then
		Bugs.onStashHit(s.damage)
	end
	if missed and s.miss then
		impact(s.miss, faction, from, Vector3.new(aim.X, Surfaces.ground(aim.X, aim.Z) + 0.3, aim.Z), nil, false)
	end
	if s.shell >= SHAKE_SHELL then
		impactRemote:FireAllClients(aim, s.shell)
	end
	if s.shell >= CRATER_SHELL then
		Fx.crater(aim, if splash > 0 then splash * 0.6 else 1.5)
	elseif s.blast then -- a light explosive (Pillbug's HE): a fireball ring and a small scorch, no screen shake
		Fx.ring(aim, splash, BLAST)
		Fx.crater(aim, splash * 0.35)
	end
end

-- A shot of `s` (shell, shellSpeed, splash, lob, damage, ap) by `faction` from `from` to `aim`. target (optional):
-- what it was fired at, a bug if isBug; with none it hits only what its splash reaches.
function Bugs.shoot(s, faction: string, from: Vector3, aim: Vector3, target, isBug: boolean)
	local time = (aim - from).Magnitude / s.shellSpeed
	if s.lob then
		local ground = Vector3.new(aim.X, Surfaces.ground(aim.X, aim.Z) + 0.3, aim.Z)
		Fx.lob(from, ground, time, s.color or DIRT)
		Fx.mark(ground, s.splash or 1, time) -- where it'll land, so it can be dodged
	elseif s.bolt then
		Fx.bolt(from, aim, s.color) -- lightning
	else
		Fx.tracer(from, aim, s.color or Color3.fromRGB(255, 220, 120), s.shellSpeed) -- color: Dalgo's fireballs
	end
	task.delay(time, impact, s, faction, from, aim, target, isBug)
end

-- A bug's shot at what it's fighting.
function Bugs.fire(b, target, isBug: boolean)
	local aim = if isBug then Bugs.aimOf(target) elseif target.root then target.root.Position else target.pos
	local s = b.stats
	if b.dmgMul then -- We Hold Here
		s = table.clone(s)
		s.damage *= b.dmgMul
	end
	Bugs.shoot(s, b.faction, Bugs.aimOf(b), aim, target, isBug)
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
local function blockRecord(k)
	local kc = k.kinds
	if not kc or kc.list ~= k.members or kc.n ~= #k.members then
		local kind, kind2 = 0, 0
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
		kc = { list = k.members, n = #k.members, kind = kind, kind2 = kind2 }
		k.kinds = kc
	end
	local kind, kind2 = kc.kind, kc.kind2
	local bearer = k.bearer
	-- off the ground: its spot and facing on its surface, as live bugs' records (BugNet); vx, vz are along it then too
	local on = k.s ~= 0
	local facing = (if on then math.atan2(k.ufx, k.ufz) else math.atan2(k.fx, k.fz)) % (2 * math.pi)
	return {
		id = k.id, ally = k.faction == ALLY, alive = #k.members, kind = kind, kind2 = kind2,
		flag = if bearer and bearer.hp > 0 and bearer.block == k then bearer.rank else 0,
		x = if on then k.u else k.cx, z = if on then k.v else k.cz, s = k.s,
		vx = k.vx, vz = k.vz, facing = facing, state = blockState(k), aloft = k.flies == true,
		-- what changes count: velocity and facing as the network rounds them
		qvx = math.round(k.vx * 4), qvz = math.round(k.vz * 4), qf = math.round(facing / (2 * math.pi) * 256) % 256,
	}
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
-- Bugs.send's scratch, reused like Bugs.step's: the live record made for each bug this tick (shared by every
-- player's packet), the LIVE_NEAR grid, each bug's order, the loose bugs, one player's near bugs and their squared
-- distances, and the packet itself (packed into a buffer before the next player's is filled).
local recs, cells, cellPool, order, loose, near, d2Of = {}, {}, {}, {}, {}, {}, {}
local brecs = {} -- block or regiment -> its record this tick, made once for every player; each player sent it keeps a copy
local packet = { live = {}, blocks = {}, moved = {}, volleys = {}, regiments = {}, onto = {}, ontoB = {} }
-- A live record into packet p, with its surface alongside if it's off the ground.
-- shortcut: the surface goes with every record off the ground, not only on change (plan section 7), so a client never
-- has to remember it; track what each player was told if walls fill up and onto costs show in the stress readout.
local function addLive(p, r, b)
	p.live[#p.live + 1] = r
	if b.s ~= 0 then
		p.onto[#p.onto + 1] = { id = b.id, s = b.s }
	end
end
function Bugs.send(dead: { number })
	if stepCount % 10 == 1 then
		shareBudget()
	end
	local now = os.clock()
	local gone = goneBlocks
	goneBlocks = {}
	local goneB = table.create(#gone)
	for i, k in gone do
		goneB[i] = k.id
	end
	local goneR = Bugs.goneRegiments
	Bugs.goneRegiments = {}
	local volleys = Bugs.volleys
	Bugs.volleys = {}
	table.clear(recs)
	table.clear(brecs)
	local function liveRecord(b)
		local r = recs[b]
		if not r then
			local k = if b.block and not b.retreat then b.block else nil
			r = {
				id = b.id, kind = b.kind, owner = b.ownerIndex, ally = b.faction == ALLY,
				x = if b.s ~= 0 then b.u else b.x, z = if b.s ~= 0 then b.v else b.z, -- off the ground: u, v (BugNet)
				hp = b.hp / b.stats.hp, attacks = b.attacks, h = if b.air then b.air.h else b.hover or 0, -- hover: escorts flying with their hero (Abilities), creeps on a turtle's ramp or (below 0) burrowing up (Main)
				block = if k then k.id else 0, slot = if k then b.rank else 0,
			}
			recs[b] = r
		end
		return r
	end
	local band3, slow, bucket = stepCount % 5 == 0, stepCount % 10 == 0, stepCount % 5
	local time = workspace:GetServerTimeNow()
	-- Live bugs and corpses, bucketed once a tick in cells of LIVE_NEAR, so each player reads only the 3x3 cells
	-- around its focus. order: each one's place in Bugs.list then corpses, which is the order its record goes out in
	-- (the client caps ouch sounds per packet, so the order picks which bugs get one). loose: the ones in no block,
	-- in that order, which go to every player on slow ticks.
	-- shortcut: every player still checks every block (12 x 15,000 / 5 a tick); bucket them too if the profiler says so.
	emptyGrid(cells, cellPool)
	table.clear(order)
	table.clear(loose)
	local n = 0
	for _, list in { Bugs.list, corpses } do
		for _, b in list do
			n += 1
			order[b] = n
			local cell = cellIn(cells, cellPool, cellKey(b.x // LIVE_NEAR, b.z // LIVE_NEAR))
			cell[#cell + 1] = b
			if not b.block then
				loose[#loose + 1] = b
			end
		end
	end
	local byOrder = function(a, b)
		return order[a] < order[b]
	end
	for _, plr in Players:GetPlayers() do
		local st = sentTo[plr]
		if not st then
			st = { blocks = {}, regs = {} }
			sentTo[plr] = st
		end
		for _, k in gone do
			st.blocks[k] = nil
		end
		local f = focusOf[plr]
		if not f then
			local root = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			f = root and root.Position
		end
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
			table.clear(near)
			table.clear(d2Of)
			local cx, cz = fx // LIVE_NEAR, fz // LIVE_NEAR
			for gx = cx - 1, cx + 1 do
				for gz = cz - 1, cz + 1 do
					local cell = cells[cellKey(gx, gz)]
					if cell then
						for _, b in cell do
							local dx, dz = b.x - fx, b.z - fz
							local d2 = dx * dx + dz * dz
							if d2 < LIVE_NEAR * LIVE_NEAR then
								near[#near + 1] = b
								d2Of[b] = d2
							end
						end
					end
				end
			end
			table.sort(near, byOrder) -- back into list order, as one pass over the lists would have them
			if slow then
				for _, b in loose do
					if not d2Of[b] then
						addLive(p, liveRecord(b), b)
					end
				end
			end
			local budget = budgetOf[plr] or D.pc
			if #near > budget then
				table.sort(near, function(a, b)
					return d2Of[a] < d2Of[b]
				end)
			end
			for i, b in near do
				if i <= budget or band3 then
					addLive(p, liveRecord(b), b)
				end
			end

			for _, k in Bugs.blocks do
				if k.id % 5 ~= bucket or #k.members == 0 or #p.blocks + #p.moved >= BLOCKS_PER_TICK then
					continue
				end
				local r = brecs[k]
				if not r then
					r = blockRecord(k)
					brecs[k] = r
				end
				local last = st.blocks[k]
				local send = last == nil
				if last then
					local age = now - last.t
					-- (a new surface counts: the one event a march over surfaces needs per portal, section 8)
					local changed = r.qvx ~= last.qvx or r.qvz ~= last.qvz or r.qf ~= last.qf or r.state ~= last.state or r.aloft ~= last.aloft or r.kind ~= last.kind or r.flag ~= last.flag or r.s ~= last.s
					local dx, dz = k.cx - fx, k.cz - fz
					if dx * dx + dz * dz < BLOCK_NEAR * BLOCK_NEAR then
						send = changed or r.alive ~= last.alive or age >= 2
					else
						send = changed or age >= 30 or (r.alive // 4 ~= last.alive // 4 and age >= 5)
					end
				end
				if send then
					r = table.clone(r) -- this player's own: its t and full are set below
					-- Short record if the client already has this block's facing, state and kinds; a full one at
					-- least every 30 s, so a client that missed one catches up.
					if last and r.s == last.s and r.qf == last.qf and r.state == last.state and r.aloft == last.aloft and r.kind == last.kind and r.kind2 == last.kind2 and r.flag == last.flag and now - last.full < 30 then
						p.moved[#p.moved + 1] = r
						r.full = last.full
					else
						p.blocks[#p.blocks + 1] = r
						r.full = now
					end
					r.t = now
					st.blocks[k] = r
					if k.s ~= 0 then
						p.ontoB[#p.ontoB + 1] = { id = k.id, s = k.s }
					end
				end
			end

			for _, r in Bugs.regiments do
				local rec = brecs[r]
				if not rec then
					rec = regimentRecord(r)
					brecs[r] = rec
				end
				local last = st.regs[r]
				if not last or now - last.t >= 30 or rec.count ~= last.count or rec.qvx ~= last.qvx or rec.qvz ~= last.qvz or rec.state ~= last.state then
					rec = table.clone(rec) -- this player's own, as for blocks
					p.regiments[#p.regiments + 1] = rec
					rec.t = now
					st.regs[r] = rec
				end
			end

			for _, v in volleys do
				local dx, dz = v.x - fx, v.z - fz
				if dx * dx + dz * dz < BLOCK_NEAR * BLOCK_NEAR then
					p.volleys[#p.volleys + 1] = v
				end
			end
		end
		for r in st.regs do
			if r.gone then
				st.regs[r] = nil
			end
		end
		if not BugNet.empty(p) then
			snapshot:FireClient(plr, BugNet.pack(p))
		end
	end
end

return Bugs
