-- Server-side bugs (allied creeps and enemy waves), kept as data: the server never makes or replicates a bug model.
-- Each bug's `part` is a stand-in Part that is never parented, so its Position, CFrame and Size work as before for
-- every caller but nothing replicates. After each tick the bugs go out as packed snapshots (BugNet) and each client
-- draws them in render tiers (src/client/BugView.luau). Hit flashes and health bars are drawn there too.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local Rules = require(ReplicatedStorage.Shared.Rules)
local Config = require(ReplicatedStorage.Shared.Config)
local Heroes = require(ReplicatedStorage.Shared.Heroes)
local BugNet = require(ReplicatedStorage.Shared.BugNet)
local Fx = require(script.Parent.Fx)

local ALLY = Config.AllyFaction
local F = Config.Field

local Bugs = {}
Bugs.list = {} :: { any }
Bugs.stash = nil :: { pos: Vector3, radius: number }?
Bugs.front = nil :: Vector3? -- where AI heroes hold instead of the stash (set by Director during Carnage)
Bugs.onStashHit = function(_damage: number) end
Bugs.byId = {} :: { [number]: any } -- Strategic View orders name bugs by their snapshot id
-- AI heroes (AiHeroes.luau): { Character: Model?, hero, Name }. They own creeps like players do; anything with a
-- Character can be an owner, and owners with none (the General) just never have creeps follow them.
Bugs.aiHeroes = {} :: { any }
-- Blocks (formations) that generals move (Field.luau, General.luau): { faction, members, cx, cz (its front rank's
-- centre), tx, tz (where it's going), fx, fz (its facing), started (bugs when it took the field), speed, forming }.
-- Each tick here they move, and their bugs walk to their places in the ranks.
Bugs.blocks = {} :: { any }

-- Empty on the server: each client puts the bug models it draws up close in here (BugView), and BugAnim animates them.
local folder = Instance.new("Folder")
folder.Name = "Bugs"
folder.Parent = workspace

local templates = ReplicatedStorage.Shared.Models.Bugs
-- Every bug type needs a model (src/shared/Models/Bugs/<name>.rbxmx) with a part named Body.
for _, stats in BugNet.kinds do
	local m = templates:FindFirstChild(stats.model or stats.name)
	assert(m and m:FindFirstChild("Body"), "missing bug model with a Body part: " .. (stats.model or stats.name))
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
focusRemote.OnServerEvent:Connect(function(plr, pos)
	if typeof(pos) == "Vector3" and pos == pos then -- pos == pos fails for NaN
		focusOf[plr] = pos
	end
end)
Players.PlayerRemoving:Connect(function(plr)
	ownerIndex[plr], focusOf[plr] = nil, nil
end)

local nextId = 0

-- Marching: a block that's moving carries a looped march sound (Sounds/Marching cuts) at its front rank's centre.
-- Paste the asset IDs from Studio's Asset Manager; each block picks one, so neighbours don't march in lockstep.
local MARCH = {
	"rbxassetid://119212460805797", -- march_loop_1
	"rbxassetid://132287812455731", -- march_loop_2
	"rbxassetid://126197648365138", -- march_loop_3
	"rbxassetid://93074455384829", -- march_loop_4
	"rbxassetid://122380218513848", -- march_loop_5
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
		if k.marching then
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
			p.Position = Vector3.new(k.cx, 1, k.cz) -- placed now, not at the next 2 Hz update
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
			s.Parent.Position = Vector3.new(k.cx, 1, k.cz)
		end
	end
end

-- A new bug standing at position, facing -Z like its model. owner: a Player, an AI hero or the General's table.
-- stats.model (optional) borrows another bug's model.
function Bugs.spawn(faction: string, stats, position: Vector3, owner: any?, slot: number?, rally: Vector3?)
	assert(BugNet.kindOf[stats.name], "bug isn't General or in Config.Enemies, so snapshots can't name it: " .. stats.name)
	local body = templates[stats.model or stats.name].Body :: BasePart -- the template stands on y = 0 at the origin
	local p = Instance.new("Part") -- the stand-in: never parented, see the top of this file
	p.Anchored = true
	p.Size = body.Size
	-- shortcut: flat world, bugs sit at a fixed height; raycast down once the map has elevation.
	p.CFrame = CFrame.new(position.X, 0, position.Z) * body.CFrame
	repeat
		nextId = nextId % 65535 + 1 -- ids are 16 bits in a snapshot; skip any still alive
	until not Bugs.byId[nextId]

	local bug = {
		id = nextId,
		kind = BugNet.kindOf[stats.name],
		ownerIndex = if typeof(owner) == "Instance" then ownerIndex[owner] or 0 else 0,
		part = p,
		color = body.Color,
		radius = math.max(body.Size.X, body.Size.Z) / 2 + F.hitboxPad, -- its hitbox, against enemy bugs
		y = p.Position.Y,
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
	}
	table.insert(Bugs.list, bug)
	Bugs.byId[bug.id] = bug
	return bug
end

-- A new, empty block at `at`, facing (fx, fz). A forming block stays even while empty (a muster point).
function Bugs.newBlock(faction: string, at: Vector3, fx: number, fz: number, forming: boolean?)
	local block = {
		faction = faction, members = {}, cx = at.X, cz = at.Z, tx = at.X, tz = at.Z, fx = fx, fz = fz,
		started = 0, speed = 0, forming = forming, since = os.clock(),
	}
	table.insert(Bugs.blocks, block)
	return block
end

-- Puts a bug in the block's last place (leaving any block it was in).
function Bugs.join(block, bug)
	table.insert(block.members, bug)
	bug.block, bug.rank = block, #block.members
end

-- from (optional): where the hit came from, for knockback away from it.
function Bugs.hit(bug, damage: number, ap: number, from: Vector3?, knockback: number?): number
	local dealt = Rules.damage(damage, ap, bug.stats.light, bug.stats.heavy)
	bug.hp -= dealt -- removed at the end of step()
	if bug.hp <= 0 then
		bug.killed = true -- dies with a puff; bugs removed by a reset just vanish
		return dealt
	end
	if from and knockback and not bug.stats.static then
		local away = bug.part.Position - from
		away = Vector3.new(away.X, 0, away.Z)
		if away.Magnitude > 0.01 then
			bug.part.CFrame += away.Unit * knockback / (if bug.stats.heavy > 0 then 3 else 1) -- heavies barely budge
		end
	end
	return dealt
end

function Bugs.order(owner: any, rally: Vector3?)
	for _, b in Bugs.list do
		if b.owner == owner then
			b.rally = rally
			b.exact = false
		end
	end
end

function Bugs.count(faction: string): number
	local n = 0
	for _, b in Bugs.list do
		if b.faction == faction and b.hp > 0 then
			n += 1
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
end

local function rootOf(owner: any?): BasePart?
	local char = owner and owner.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum and hum.Health > 0 then
		return char:FindFirstChild("HumanoidRootPart") :: BasePart?
	end
	return nil
end

-- Every living hero, players' and AI: { owner, root, hum, hero, mode }.
function Bugs.heroes(): { any }
	local out = {}
	for _, plr in Players:GetPlayers() do
		local root = rootOf(plr)
		if root then
			local hum = (root.Parent :: Model):FindFirstChildOfClass("Humanoid")
			table.insert(out, { owner = plr, root = root, hum = hum, hero = Heroes.active(plr), mode = plr:GetAttribute("Mode") })
		end
	end
	for _, ai in Bugs.aiHeroes do
		local root = rootOf(ai)
		if root then
			local hum = (root.Parent :: Model):FindFirstChildOfClass("Humanoid")
			table.insert(out, { owner = ai, root = root, hum = hum, hero = ai.hero, mode = "Onslaught" })
		end
	end
	return out
end

-- Rows of ten (a hero commands up to 100), used behind the hero and around a rally point.
local function slotOffset(slot: number): Vector3
	local col, row = (slot - 1) % 10, (slot - 1) // 10
	return Vector3.new((col - 4.5) * 3.5, 0, 5 + row * 3.5)
end

-- Grid cell size: at least the longest aggro range, so the 3x3 cells around a bug hold everything it can see.
local CELL = 0
for _, e in Config.Enemies do
	CELL = math.max(CELL, e.aggro)
end
local function cellKey(cx: number, cz: number): number
	return cx * 100003 + cz -- unique while |cz| < 50,000 cells, far past any map
end

-- Hitboxes: every bug and hero keeps out of every other, either side. A fine grid of all bugs (HIT studs a cell)
-- keeps each check to the few bugs around.
-- shortcut: 3x3 cells of HIT only see 4+ studs around, so two War Snails (or a hero and a snail) can overlap a little;
-- widen HIT if big bugs start stacking.
local HIT = 4
-- (x, z) pushed out to `sep` from (ox, oz) if closer. reach (against an enemy): kept inside 80% of it, so a melee
-- bug can still hit what it bumps into.
local function pushOut(x: number, z: number, ox: number, oz: number, sep: number, reach: number?): (number, number)
	if reach then
		sep = math.min(sep, reach * 0.8)
	end
	local dx, dz = x - ox, z - oz
	local d2 = dx * dx + dz * dz
	if d2 >= sep * sep or d2 < 1e-6 then
		return x, z
	end
	local d = math.sqrt(d2)
	return ox + dx / d * sep, oz + dz / d * sep
end

-- Runs at 10 Hz over every bug, so it's kept lean: bugs go in the grid as themselves (no wrapper tables), one grid
-- per faction so a bug only walks cells of factions it fights, distances are compared squared (no square roots, no
-- Vector2s), and each owner's hero is looked up once per tick instead of once per creep.
local stepCount = 0
local stepMs = 0 -- smoothed cost of a tick, shown by the stress-test readout
function Bugs.step(dt: number, now: number)
	local started = os.clock()
	stepCount += 1
	local grids = {} -- faction -> cell key -> bugs
	local hits = {} -- HIT cell key -> bugs, every faction
	for _, b in Bugs.list do
		if b.hp > 0 then
			local p = b.part.Position
			b.px, b.pz = p.X, p.Z
			local grid = grids[b.faction]
			if not grid then
				grid = {}
				grids[b.faction] = grid
			end
			local key = cellKey(p.X // CELL, p.Z // CELL)
			local cell = grid[key]
			if not cell then
				cell = {}
				grid[key] = cell
			end
			cell[#cell + 1] = b
			local hk = cellKey(p.X // HIT, p.Z // HIT)
			local h = hits[hk]
			if not h then
				h = {}
				hits[hk] = h
			end
			h[#h + 1] = b
		end
	end
	-- Heroes and the stash are few and always checked. hit: a hero's hitbox radius (its root box's footprint).
	local fixed = {}
	for _, h in Bugs.heroes() do
		local p = h.root.Position
		table.insert(fixed, {
			pos = p, px = p.X, pz = p.Z, faction = ALLY, radius = 0, hum = h.hum, hero = h.hero,
			root = h.root, ai = typeof(h.owner) ~= "Instance", hit = math.max(h.root.Size.X, h.root.Size.Z) / 2,
		})
	end
	local stash = Bugs.stash
	if stash then
		table.insert(fixed, { pos = stash.pos, px = stash.pos.X, pz = stash.pos.Z, faction = ALLY, radius = stash.radius, stash = true })
	end
	-- Heroes go in the hit grid too, so a bug's hitbox check finds them with the bugs around it.
	for _, t in fixed do
		if t.hum then
			local hk = cellKey(t.px // HIT, t.pz // HIT)
			local h = hits[hk] or {}
			hits[hk] = h
			h[#h + 1] = { px = t.px, pz = t.pz, radius = t.hit, faction = ALLY, isHero = true }
		end
	end
	-- Blocks: drop the fallen (in order, so the back rank steps up into the gaps), then move each toward where its
	-- general sent it, as fast as its slowest bug.
	local blocks = {}
	for _, k in Bugs.blocks do
		local live, slowest = {}, math.huge
		for _, m in k.members do
			if m.hp > 0 and m.block == k and not m.retreat then
				live[#live + 1] = m
				m.rank = #live
				slowest = math.min(slowest, m.stats.speed)
			end
		end
		k.members = live
		k.marching = false
		if #live > 0 then
			k.speed = slowest * 0.9 -- a little slower, so stragglers catch up
			local dx, dz = k.tx - k.cx, k.tz - k.cz
			local d = math.sqrt(dx * dx + dz * dz)
			k.marching = d > 0.01
			if d > 0.01 then
				local f = math.min(d, k.speed * dt) / d
				k.cx += dx * f
				k.cz += dz * f
			end
		end
		if #live > 0 or k.forming then
			blocks[#blocks + 1] = k
		else
			k.gone = true
			if k.sound then
				fadeOutMarch(k)
			end
		end
	end
	Bugs.blocks = blocks
	updateMarch(now)
	local FILES = F.files

	local roots = {} -- owner -> root part, or false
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
		local s = b.stats
		local pos = b.part.Position
		local px, pz = b.px, b.pz
		local ownerRoot = ownerRootOf(b.owner)
		-- Its place in its block's ranks: `files` across, from the front rank back.
		local slot: Vector3? = nil
		local k = b.block
		if k and not b.retreat then
			local right, back = ((b.rank - 1) % FILES - (FILES - 1) / 2) * F.spacing, (b.rank - 1) // FILES * F.spacing
			slot = Vector3.new(k.cx - k.fz * right - k.fx * back, 0, k.cz + k.fx * right - k.fz * back)
		end
		local anchor = slot or b.post or b.rally or (ownerRoot and ownerRoot.Position)
		local leash = if slot then F.leash else s.leash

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
		-- Staggered: half the bugs scan the grid each tick for their nearest hostile bug and remember it; on the other
		-- tick they only re-measure that one. It's their target if they're free to fight, and their hitbox check below.
		local near, near2 = b.near, s.aggro * s.aggro
		if s.stashOnly or b.retreat then -- stash-only bugs ignore other bugs
			near = nil
		elseif (b.phase + stepCount) % 2 == 0 then
			near = nil
			local cx, cz = px // CELL, pz // CELL
			for faction, grid in grids do
				if faction == b.faction then
					continue
				end
				for gx = cx - 1, cx + 1 do
					for gz = cz - 1, cz + 1 do
						local cell = grid[cellKey(gx, gz)]
						if cell then
							for _, t in cell do
								local dx, dz = px - t.px, pz - t.pz
								local d2 = dx * dx + dz * dz
								if d2 < near2 then
									near, near2 = t, d2
								end
							end
						end
					end
				end
			end
			b.near = near
		elseif near then
			if near.hp > 0 and near.px then
				local dx, dz = px - near.px, pz - near.pz
				near2 = dx * dx + dz * dz
			else
				near, b.near = nil, nil -- died since; the next scan finds another
			end
		end
		if free then
			-- Heroes and the stash are few and checked every tick.
			for _, t in fixed do
				if t.faction ~= b.faction and (not s.stashOnly or t.stash) then
					local dx, dz = px - t.px, pz - t.pz
					local d = math.sqrt(dx * dx + dz * dz) - t.radius
					if d < bestDist then
						best, bestDist = t, d
					end
				end
			end
			if near and bestDist > 0 and near2 < bestDist * bestDist then
				best, bestDist, bestIsBug = near, math.sqrt(near2), true
			end
		end

		local goal: Vector3? = nil
		if best and bestDist <= s.range then
			if now - b.lastAttack >= s.attackCooldown then
				b.lastAttack = now
				-- Clients start the swing now (BugAnim); the hit lands when the swing connects, Config.AttackWindup later.
				b.attacks += 1 -- goes out in the next snapshot
				local target, isBug = best, bestIsBug
				task.delay(Config.AttackWindup, function()
					if b.hp <= 0 then
						return -- killed mid-swing
					end
					if s.ranged then
						Fx.tracer(b.part.Position, if isBug then target.part.Position else target.pos, Color3.fromRGB(255, 220, 120))
					end
					if isBug then
						if target.hp > 0 then
							Bugs.hit(target, s.damage, s.ap)
						end
					elseif target.hum then
						if target.hum.Health > 0 then
							-- Heroes wear armor too.
							target.hum:TakeDamage(Rules.damage(s.damage, s.ap, target.hero.lightArmor, target.hero.heavyArmor))
						end
					elseif target.stash then
						Bugs.onStashHit(s.damage)
					end
				end)
			end
		elseif best then
			goal = if bestIsBug then best.part.Position else best.pos
		elseif b.retreat then
			goal = b.retreat
		elseif slot then
			goal = slot -- in the ranks
		elseif b.post then
			goal = b.post -- a general, where it commands from
		elseif b.march then
			goal = b.march -- Carnage armies advance on the enemy's line
		elseif b.faction ~= ALLY then
			goal = stash and stash.pos -- waves march on the stash
		elseif b.rally then
			goal = if b.exact then b.rally else b.rally + slotOffset(b.slot)
		elseif ownerRoot then
			-- Past the hero's back edge: its root box is its body's footprint, so big heroes are deep.
			goal = ownerRoot.CFrame:PointToWorldSpace(slotOffset(b.slot) + Vector3.new(0, 0, ownerRoot.Size.Z / 2))
		end

		if goal then
			local flat = Vector3.new(goal.X - pos.X, 0, goal.Z - pos.Z)
			local dist = flat.Magnitude
			if dist > 1 then
				local newPos = pos + flat.Unit * math.min(dist, s.speed * dt)
				newPos = Vector3.new(newPos.X, b.y, newPos.Z)
				-- Hitbox: never step inside another bug or a hero, of either side; slide round its edge instead, so
				-- forces meet and push rather than walk through each other, and crowds don't stack. Checked every
				-- other tick (opposite the target scan), which is enough at a bug's pace to keep them apart.
				if (b.phase + stepCount) % 2 == 1 then
					local nx, nz = newPos.X, newPos.Z
					local hx, hz = nx // HIT, nz // HIT
					for gx = hx - 1, hx + 1 do
						for gz = hz - 1, hz + 1 do
							local cell = hits[cellKey(gx, gz)]
							if cell then
								for _, o in cell do
									if o ~= b then
										nx, nz = pushOut(nx, nz, o.px, o.pz, b.radius + o.radius, if o.faction ~= b.faction then s.range else nil)
									end
								end
							end
						end
					end
					newPos = Vector3.new(nx, b.y, nz)
				end
				b.part.CFrame = CFrame.lookAt(newPos, newPos + flat) -- an unparented part: no physics, no replication
			end
		end
	end

	-- Hero hitboxes: an AI hero (the server walks it) is pushed out of any bug it walked into, either side. Players'
	-- heroes are walked by their own client, which pushes them the same way (BugView).
	for _, t in fixed do
		if t.ai then
			local x, z = t.px, t.pz
			local hx, hz = x // HIT, z // HIT
			for gx = hx - 1, hx + 1 do
				for gz = hz - 1, hz + 1 do
					local cell = hits[cellKey(gx, gz)]
					if cell then
						for _, o in cell do
							if not o.isHero and o.hp > 0 then -- heroes bump each other by physics
								x, z = pushOut(x, z, o.px, o.pz, t.hit + o.radius)
							end
						end
					end
				end
			end
			if x ~= t.px or z ~= t.pz then
				t.root.CFrame += Vector3.new(x - t.px, 0, z - t.pz)
			end
		end
	end

	-- Remove the dead (swap-remove, order doesn't matter).
	local dead = {}
	local i = 1
	while i <= #Bugs.list do
		local b = Bugs.list[i]
		if b.hp <= 0 then
			if b.killed then
				Fx.puff(b.part.Position, b.color)
			end
			Bugs.byId[b.id] = nil
			table.insert(dead, b.id)
			Bugs.list[i] = Bugs.list[#Bugs.list]
			Bugs.list[#Bugs.list] = nil
		else
			i += 1
		end
	end
	Bugs.send(dead)
	stepMs += ((os.clock() - started) * 1000 - stepMs) * 0.1
	if stepCount % 10 == 0 then
		ReplicatedStorage:SetAttribute("BugStepMs", math.round(stepMs * 10) / 10)
	end
end

local function record(buf: buffer, at: number, b)
	local p = b.part.Position
	BugNet.write(buf, at, b.id, b.kind, b.ownerIndex, b.faction == ALLY, p.X, p.Z, b.hp / b.stats.hp, b.attacks)
end

-- Snapshots after each tick (packet layout in BugNet): every FULL_EVERY ticks one full snapshot to everyone, on the
-- others each player gets the bugs near their camera. Every packet carries the ids that died this tick.
function Bugs.send(dead: { number })
	if stepCount % BugNet.FULL_EVERY == 0 then
		local buf, at = BugNet.header(true, dead, #Bugs.list)
		for _, b in Bugs.list do
			record(buf, at, b)
			at += BugNet.RECORD
		end
		snapshot:FireAllClients(buf)
		return
	end
	local r2 = BugNet.NEAR * BugNet.NEAR
	-- shortcut: every player checks every bug (25 x 5,000 is ~125k checks a tick); use the step's grid if it shows up.
	for _, plr in Players:GetPlayers() do
		local f = focusOf[plr]
		if not f then
			local root = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			f = root and root.Position
		end
		local near = {}
		if f then
			local fx, fz = f.X, f.Z
			for _, b in Bugs.list do
				local p = b.part.Position
				local dx, dz = p.X - fx, p.Z - fz
				if dx * dx + dz * dz < r2 then
					near[#near + 1] = b
				end
			end
		end
		if #near > 0 or #dead > 0 then
			local buf, at = BugNet.header(false, dead, #near)
			for _, b in near do
				record(buf, at, b)
				at += BugNet.RECORD
			end
			snapshot:FireClient(plr, buf)
		end
	end
end

return Bugs
