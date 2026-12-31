-- A royal army's own general: a wing commander for a hero with `army` (Heroes.luau: the Ant King). Every creep of
-- his, up to hero.army, is the wing's. Each forms a block of its kind where it was raised (in front of the ant hole
-- that sent it, out from the stash for the rest), and once a second this general places the blocks that have taken
-- the field: first guarding its king (meeting enemies that come within GUARD_R of him, the rest ringing him), and
-- once OFFENSIVE are in his army, keeping only a guard and sending the rest against the enemy groups nearest him.
-- His partial blocks near each other fill up to full ones (Mass.fill), each with a card in Strategic View: one he
-- gives an order there (Wing.command) keeps it, and the general places only the rest.
-- His Rally overrides it (Wing.order): every block goes to the rally point until Follow hands them back. With its
-- king dead the wing holds by the stash. The army table owns its creeps, as General.owner owns the General's: no
-- Character and not a hero's, so its blocks can sleep as numbers away from heroes (docs/band-plan.md).
-- Every other hero's creeps past its guard (Config.Creep) are such an army too, an escort (Wing.creep): no general runs it. It
-- follows its hero behind the guard, meets what comes at him, and takes Rally, Follow, the rally flag and Strategic
-- View's orders as a king's does. It goes when its hero leaves (Bugs.removeOwner).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local Traits = require(ReplicatedStorage.Shared.Traits)
local Bugs = require(script.Parent.Bugs)
local Field = require(script.Parent.Field)
local Follow = require(script.Parent.Follow)
local Mass = require(script.Parent.Mass)
local BattleSound = require(script.Parent.BattleSound)
local Armory = require(script.Parent.Armory)
local Surfaces = require(ReplicatedStorage.Shared.Surfaces)

local F = Config.Field
local ALLY = Config.AllyFaction
local OFFENSIVE = 1000 -- troops before the wing goes on the attack
local GUARD_SHARE = 0.25 -- of his troops kept round him on the attack, at least GUARD_MIN blocks' worth
local GUARD_MIN = 2
local GUARD_R = 60 -- studs: enemy groups this near him are the guard's to meet
local CLUSTER = 30 -- studs per cell when grouping enemies
local BEAT = 15 -- studs from the end of its beat a patrolling unit turns back
local ABREAST = 2 -- blocks across an escort marches, unless its player set how many stand across
local FAR = 2000 -- studs a wing goes for an enemy on the mega map, where they stand hours apart
local STALE = 30 -- seconds an empty muster point stays (an ant hole that's gone)

local Wing = {}
Wing.armies = {} :: { [any]: any } -- by king: { Name, king, side, count (the blocks he took over aside), at, flag, escort, musters, blocks, cards }

function Wing.armyOf(king)
	local a = Wing.armies[king]
	if not a then
		a = { Name = "Royal Army", king = king, count = 0, at = nil :: Vector3?, musters = {}, filling = {}, blocks = {}, cards = {} }
		Wing.armies[king] = a
	end
	if a.count == 0 then
		a.side = Bugs.sideOf(king) -- (a Revelation's defenders are the Enemy)
	end
	return a
end

-- How many creeps each hero keeps live round it.
function Wing.guard(): number
	local heroes = math.max(1, #Players:GetPlayers() + #Bugs.aiHeroes)
	return math.clamp(Config.Bands.liveCap * Config.Creep.guardShare // heroes, 10, Config.Creep.guard)
end

-- A new creep for a hero without a royal army, at `at`: in its guard while `slot` (its lowest free one) is within that, else its
-- army's (its owner is the army table; never a Super Creep): hand that one to Wing.muster once it's where it falls in.
function Wing.creep(owner, stats, at: Vector3, slot: number, rally: Vector3?): any
	local side = Bugs.sideOf(owner)
	if slot <= Wing.guard() or table.find(stats.keywords or {}, "Super Creep") then
		return Bugs.spawn(side, stats, at, owner, slot, rally)
	end
	if not Wing.armies[owner] then
		Wing.armyOf(owner).escort = true -- (a king's in Clash, where his come by turtle, joins his army)
	end
	local a = Wing.armyOf(owner)
	a.count += 1 -- (recounted each think)
	return Bugs.spawn(side, stats, at, a)
end

-- How many creeps are in owner's blocks, or on their way to them.
function Wing.count(owner): number
	local a = Wing.armies[owner]
	return if a then a.count else 0
end

-- Where an escort's new blocks head once formed, until a Rally or Follow: its player's rally flag.
function Wing.flag(king, at: Vector3?)
	local a = Wing.armies[king]
	if a then
		a.flag = at
	end
end

-- Sets an army down at `at`, all of it (Clash's deployment) or the blocks `comes` picks.
function Wing.move(king, at: Vector3, comes: ((any) -> boolean)?)
	local a = Wing.armies[king]
	if not a then
		return
	end
	local function set(k)
		k.cx, k.cz, k.tx, k.tz, k.nav = at.X, at.Z, at.X, at.Z, nil
		for _, m in k.members do
			if m.live and not m.running then
				m.x, m.z, m.s = at.X + math.random(-8, 8), at.Z + math.random(-8, 8), 0
			end
		end
		if Bugs.spatial then
			Bugs.spatial.wake(k)
			Bugs.spatial.update(k)
		end
	end
	for _, k in a.blocks do
		if not k.gone and (not comes or comes(k)) then set(k) end
	end
	for _, k in a.musters do
		if not k.gone and (not comes or comes(k)) then set(k) end
	end
end

-- His blocks within r of `from` stand round `at` with him, without orders; the rest, and those he took command of, stay where they are.
function Wing.regroup(king, at: Vector3, from: Vector3, r: number)
	local a = Wing.armies[king]
	if not a then
		return
	end
	a.at, a.flag = nil, nil
	local function comes(k): boolean
		return not k.taken and (k.cx - from.X) ^ 2 + (k.cz - from.Z) ^ 2 <= r * r
	end
	for _, k in a.blocks do
		local u = k.unit
		if comes(k) then
			if u then
				u.order = nil
			end
		elseif not (u and u.order) then
			Wing.hold(k)
		end
	end
	Wing.move(king, at, comes)
end

-- A block stays where it stands until it's told otherwise.
function Wing.hold(k)
	k.unit = k.unit or Mass.units({ k }, true)[1]
	k.unit.order = { pos = Vector3.new(k.cx, 0, k.cz), fx = k.fx, fz = k.fz }
end

-- The blocks he took command of go back where they came from (MegaArmy.rejoin): he has left.
function Wing.release(king, rejoin: (any) -> ())
	local a = Wing.armies[king]
	for i = if a then #a.blocks else 0, 1, -1 do
		local k = a.blocks[i]
		if k.taken then
			table.remove(a.blocks, i)
			k.wasOf, k.taken, k.hasOwner, k.unit = k.taken, nil, nil, nil
			for _, m in k.members do
				m.owner = nil
			end
			rejoin(k)
		end
	end
end

-- The king's order: every block of his to `at`, or with none back to his general.
function Wing.order(king, at: Vector3?)
	local a = Wing.armies[king]
	if a then
		a.at = at
		for _, k in a.blocks do
			if k.unit then
				k.unit.order = nil -- his orders to single units in Strategic View too
			end
		end
	end
end

-- A new creep of `stats` for king's army (hero.army at most), standing at `at` and mustering into its kind's block at
-- `muster`, the block facing (fx, fz). Returns the creep, or nil if there was no room.
function Wing.raise(king, hero, stats, at: Vector3, muster: Vector3, fx: number, fz: number, reinforce: boolean?): any?
	local a = Wing.armyOf(king)
	if a.count >= hero.army then
		return nil
	end
	a.count += 1 -- recounted each think; this keeps a burst within the cap meanwhile
	local b = Bugs.spawn(a.side, stats, at, a, nil, muster)
	Wing.muster(a, b, muster, fx, fz, reinforce)
	return b
end

-- A creep of army a's falls in at `muster`, in its kind's block there, the block facing (fx, fz).
function Wing.muster(a, bug, muster: Vector3, fx: number, fz: number, reinforce: boolean?)
	local kind = bug.stats.traits.line
	local id = if reinforce then kind else `{kind}@{muster.X // 4},{muster.Z // 4}`
	-- Keep feeding the same deployed formation across small reinforcement batches.
	local partial = a.filling[id]
	if partial then
		if not partial.gone and #partial.members > 0 and partial.started < F.size and #partial.members < F.size then
			Bugs.join(partial, bug)
			partial.started += 1
			return
		end
		a.filling[id] = nil
	end
	local k = a.musters[id]
	if k and #k.members >= F.size then -- full, and off on the next think: the rest of a big summons start another
		a.musters[`{id}#{k.id}`] = k
		k = nil
	end
	if not k then
		k = Bugs.newBlock(a.side, muster, fx, fz, true)
		k.kind = kind
		a.musters[id] = k
	end
	Bugs.join(k, bug)
end

-- n creeps of `stats` for king's army at once, as a block of numbers at `at` facing (fx, fz).
function Wing.field(king, stats, n: number, at: Vector3, fx: number, fz: number)
	local a = Wing.armyOf(king)
	local k = Bugs.newBlock(a.side, at, fx, fz)
	for _ = 1, n do
		Bugs.spawnNumber(a.side, stats, k, a)
	end
	k.started = n
	a.count += n -- (recounted each think)
	Traits.mark(k, stats.traits.line)
	Wing.adopt(king, k)
end

-- Blocks joining an army as they are (Royal Claim's turned blocks, and those a player takes command of).
function Wing.adopt(king, k)
	k.hasOwner = true
	local a = Wing.armyOf(king)
	for _, m in k.members do
		m.owner = a
	end
	k.forming = nil
	table.insert(a.blocks, k)
end

local function flatUnit(v: Vector3): Vector3
	local f = Vector3.new(v.X, 0, v.Z)
	return if f.Magnitude > 1 then f.Unit else Vector3.new(0, 0, -1)
end

-- Units (Mass.luau) side by side across the way from `from` to `at`, facing that way.
local function line(list, at: Vector3, from: Vector3)
	local f = flatUnit(at - from)
	Mass.line(list, at, f.X, f.Z)
end

-- Sends each target in turn the units of `free` nearest it (enough for its weight), on the side facing `home`. Those
-- left over stay in `free`.
local function staff(free, targets, home: Vector3)
	for _, t in targets do
		if #free == 0 then
			break
		end
		line(Mass.take(free, t.pos, t.weight * 1.2), t.pos + flatUnit(home - t.pos) * 8, home)
	end
end

-- A unit its king ordered in Strategic View (Wing.command): stands where it was sent, walks its beat, or goes for its foe.
local function obey(u)
	local o = u.order
	if o.foe then
		local foe = o.foe
		if foe.gone or (foe.members and #foe.members == 0) or (foe.hp and foe.hp <= 0) then
			o.foe = nil -- done: it stands where that fell
		else
			local at = if foe.members then Vector3.new(foe.cx, 0, foe.cz) else Bugs.posOf(foe)
			local f = flatUnit(at - Vector3.new(u.x, 0, u.z))
			o.pos, o.fx, o.fz = at - f * F.contact, f.X, f.Z
		end
	elseif o.from then
		local back = (Mass.depth(u) - F.spacing) / 2 -- its front rank to its middle
		if (u.x - (o.pos.X - o.fx * back)) ^ 2 + (u.z - (o.pos.Z - o.fz * back)) ^ 2 < BEAT * BEAT then
			local f = flatUnit(o.from - o.pos)
			o.pos, o.from, o.fx, o.fz = o.from, o.pos, f.X, f.Z
		end
	end
	Mass.place(u, o.pos, o.fx, o.fz)
end

-- The king's order to one of his units (its card's Unit id): order = { pos, fx, fz, foe?, patrol? }, `across` blocks
-- wide (nil: as it is). It keeps it, and its shape, until his next one, Rally or Follow.
function Wing.command(king, id: number, order, across: number?)
	local a = Wing.armies[king]
	for _, k in if a then a.blocks else {} do
		local u = k.unit
		if u and u.id == id then
			if order.patrol then
				local lead = u.blocks[1]
				order.from = Vector3.new(lead.cx, 0, lead.cz) -- the other end of its beat
			end
			if across and across >= 1 and across <= 1000 then -- (NaN fails too)
				u.across = math.min(math.floor(across), #u.blocks)
			end
			u.order, u.fx = order, nil -- (no fx: it turns exactly as told)
			obey(u)
			local troops = {}
			for _, b in u.blocks do
				table.move(b.members, 1, #b.members, #troops + 1, troops)
			end
			BattleSound.marchOff(troops, order.pos)
			return
		end
	end
end

-- A card per unit in the king's Platoons folder, as platoons have (Main), for Strategic View to select and command it by.
local NAMES = { "Block", "Big Block", "Huge Block" }
local function showCards(king, a, units)
	local folder = typeof(king) == "Instance" and king:FindFirstChild("Platoons")
	local cards = {}
	if folder then
		for _, u in units do
			local card = a.cards[u] or Instance.new("Configuration")
			cards[u] = card
			u.total = math.max(u.total or 0, u.n, u.blocks[1].started or 0)
			local ids = {}
			for i, k in u.blocks do
				ids[i] = k.id
			end
			card.Name = NAMES[u.tier]
			card:SetAttribute("Unit", u.id)
			card:SetAttribute("Center", Vector3.new(math.round(u.x), 0, math.round(u.z)))
			card:SetAttribute("Alive", u.n)
			card:SetAttribute("Total", u.total)
			card:SetAttribute("Across", math.min(u.across, #u.blocks))
			card:SetAttribute("Blocks", table.concat(ids, ","))
			card:SetAttribute("Order", (3 - u.tier) * 1000000 + u.id) -- the biggest first
			card.Parent = folder
		end
	end
	for u, card in a.cards do
		if not cards[u] then
			card:Destroy()
		end
	end
	a.cards = cards
end

-- An escort's units with no order of their own: enough of them on the enemies near its hero (or its rally point), the rest
-- behind its guard, or ahead of it with the hero at the back. With its hero dead they stand where they are.
local function attend(a, root: BasePart?, threats, free)
	local h = a.at or (root and Vector3.new(root.Position.X, 0, root.Position.Z))
	if not h then
		return
	end
	local near = {}
	for _, c in threats do
		if (c.pos - h).Magnitude <= GUARD_R then
			table.insert(near, c)
		end
	end
	table.sort(near, function(x, y)
		return x.weight > y.weight
	end)
	staff(free, near, h)
	table.sort(free, function(x, y) -- shooters behind; and units keep their places
		local rx, ry = x.blocks[1].ranged == true, y.blocks[1].ranged == true
		return if rx ~= ry then ry else x.id < y.id
	end)
	if #free == 0 then
		return
	elseif a.at then
		line(free, a.at, if root then root.Position else Bugs.stash.pos)
		return
	end
	local g = Follow.lead(a.king, root)
	local set = if typeof(a.king) == "Instance" then a.king:GetAttribute("FollowFiles") or 0 else 0
	local wide = if set > 0 then math.max(1, math.round(set / F.files)) else ABREAST
	local ahead = g.front - math.ceil(#g.list / g.files) * Config.Platoon.spacing - F.gap
	if typeof(a.king) == "Instance" and a.king:GetAttribute("FollowPlace") == "back" then
		ahead = g.front + F.gap + math.ceil(#free / wide) * (Mass.depth(free[1]) + F.lineGap)
	end
	Mass.line(free, Vector3.new(g.x + g.fx * ahead, 0, g.z + g.fz * ahead), g.fx, g.fz, wide)
end

local function place(a, root: BasePart?, clusters, threats, units)
	local king = root and root.Position
	local free = {}
	for _, u in units do
		if u.order then
			obey(u)
		else
			table.insert(free, u)
		end
	end
	if a.escort then
		attend(a, root, threats, free)
		return
	end
	local home = king or (not Surfaces.aloft and Bugs.stash and Bugs.stash.pos) -- (no stash on the mega map: with its king dead it stands)
	if #free == 0 or not home then
		return
	end
	local h = home :: Vector3
	if a.at then
		line(free, a.at, h)
		return
	end
	-- The guard: the units nearest him, up to its share of his troops; one already guarding stays unless far outdone.
	local dist = {}
	local troops = 0
	for _, u in free do
		dist[u] = ((u.x - h.X) ^ 2 + (u.z - h.Z) ^ 2) * (if u.guard then 0.25 else 1)
		troops += u.n
	end
	table.sort(free, function(x, y)
		return dist[x] < dist[y]
	end)
	local want = if a.count >= OFFENSIVE then math.max(GUARD_MIN * F.size, troops * GUARD_SHARE) else math.huge
	local guard, strike, n = {}, {}, 0
	for _, u in free do
		u.guard = n < want
		n += u.n
		table.insert(if u.guard then guard else strike, u)
	end
	-- Nearest enemies first, for both: the guard takes those within GUARD_R, the strike force any.
	local near = {}
	for _, c in clusters do
		c.d = (c.pos - h).Magnitude
		if c.d <= GUARD_R then
			table.insert(near, c)
		end
	end
	table.sort(clusters, function(x, y)
		return x.d < y.d
	end)
	if Surfaces.aloft then
		local close = {}
		for _, c in clusters do
			if c.d <= FAR then
				table.insert(close, c)
			end
		end
		clusters = close
	end
	table.sort(near, function(x, y)
		return x.weight > y.weight
	end)
	staff(guard, near, h)
	table.sort(guard, function(x, y)
		return x.id < y.id -- so units keep their places in the ring
	end)
	Mass.ring(guard, h, 12)
	staff(strike, clusters, h)
	if #strike > 0 and clusters[1] then
		line(strike, clusters[1].pos + flatUnit(h - clusters[1].pos) * 8, h) -- more than enough: all on the nearest
	end
end

function Wing.think()
	if not next(Wing.armies) then
		return
	end
	local now = os.clock()
	-- Enemy groups across the map: a block or regiment counts once, at its centre, weighed by its members (its first
	-- member's toughness for all), so a battle of 100,000 costs its blocks here, not its bugs. Loose bugs one by one.
	local function look(side: string)
		local cells = {}
		local function add(x: number, z: number, n: number, weight: number)
			local ck = (x // CLUSTER) * 100003 + z // CLUSTER
			local c = cells[ck]
			if not c then
				c = { x = 0, z = 0, n = 0, weight = 0 }
				cells[ck] = c
			end
			c.x, c.z, c.n, c.weight = c.x + x * n, c.z + z * n, c.n + n, c.weight + weight
		end
		local function heft(stats): number
			return math.max(1, stats.hp / 25)
		end
		for _, b in Bugs.list do
			if b.hp > 0 and not b.block and b.faction ~= side and not b.stats.static then
				add(b.x, b.z, 1, heft(b.stats))
			end
		end
		for _, k in Bugs.blocks do
			local m = k.members[1]
			if m and k.faction ~= side and not m.stats.static then
				add(k.cx, k.cz, #k.members, #k.members * heft(m.stats))
			end
		end
		for _, r in Bugs.regiments do
			local m = r.members[1]
			if m and r.faction ~= side then
				add((r.x1 + r.x2) / 2, (r.z1 + r.z2) / 2, r.count, r.count * heft(m.stats))
			end
		end
		return cells
	end
	local roots, heroes = {}, {} -- heroes: those who cover a threat; not the kings, whom their wings are there to guard
	for _, h in Bugs.heroes() do
		roots[h.owner] = h.root
		local a = Wing.armies[h.owner]
		if a then
			a.escort = not h.hero.army
		end
		if not h.hero.army then
			table.insert(heroes, h)
		end
	end
	local seen = {} -- side -> { clusters, threats }; threats: all of them, for escorts, who fight beside their hero
	local function foesOf(side: string)
		if seen[side] then
			return seen[side][1], seen[side][2]
		end
		local clusters, threats = {}, {}
		seen[side] = { clusters, threats }
		for _, c in look(side) do
			local pos = Vector3.new(c.x / c.n, 0, c.z / c.n)
			table.insert(threats, { pos = pos, weight = c.weight })
			local weight = c.weight - (if side == ALLY then Field.heroCover(heroes, pos) else 0)
			if weight > 0 then -- else the heroes there have it in hand
				table.insert(clusters, { pos = pos, weight = weight })
			end
		end
		return clusters, threats
	end
	for king, a in Wing.armies do
		if typeof(king) == "Instance" and not king.Parent then
			Wing.order(king, nil) -- its king left: the wing's general keeps it for good
		end
		-- Every creep of his joins a block when raised, so his blocks hold them all (the dead drop next tick); an escort's
		-- run to theirs first.
		a.count = 0
		for _, b in if a.escort then Bugs.list else {} do
			if b.owner == a and not b.block and b.hp > 0 then
				a.count += 1
			end
		end
		local sent = {} -- new blocks off to the rally flag
		for id, k in a.musters do
			if #k.members >= F.size or (#k.members > 0 and now - k.since > F.formTime) then
				k.forming, k.started = nil, #k.members
				Traits.mark(k, k.kind)
				if a.escort and a.flag and not a.at then
					table.insert(sent, k)
				else
					table.insert(a.blocks, k)
				end
				if k.started < F.size and not a.escort then a.filling[id] = k end
				a.musters[id] = nil
			elseif #k.members == 0 and now - k.since > STALE then
				k.forming = nil -- empty and not forming: Bugs.step drops it
				a.musters[id] = nil
			else
				a.count += #k.members -- still mustering (a block taking the field is counted below)
			end
		end
		Mass.fill(a.blocks)
		table.move(sent, 1, #sent, #a.blocks + 1, a.blocks)
		local live = {}
		for _, k in a.blocks do
			if not k.gone and #k.members > 0 then
				table.insert(live, k)
				a.count += if k.taken then 0 else #k.members
			end
		end
		a.blocks = live
		local units = Mass.units(live, true)
		for _, k in sent do
			local f = flatUnit(a.flag - Vector3.new(k.cx, 0, k.cz))
			k.unit.order = { pos = a.flag, fx = f.X, fz = f.Z }
		end
		showCards(king, a, units)
		if a.side ~= ALLY and typeof(king) == "Instance" then -- (not one of Bugs.heroes)
			local char = king.Character
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			roots[king] = if hum and hum.Health > 0 then char:FindFirstChild("HumanoidRootPart") else nil
			a.escort = not Armory.hero(king).army
		end
		if #live > 0 then
			local clusters, threats = foesOf(a.side)
			place(a, roots[king], clusters, threats, units) -- (place sorts clusters and stamps each with its distance: fine to share)
		end
		if a.escort and a.count == 0 and #live == 0 and not next(a.musters) then
			Wing.armies[king] = nil
		end
	end
end

task.spawn(function()
	task.wait(0.7) -- off Field's and the General's beat, so the three don't all think in one frame
	while true do
		task.wait(1)
		Wing.think()
	end
end)

return Wing
