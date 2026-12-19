-- A royal army's own general: a wing commander for a hero with `army` (Heroes.luau: the Ant King). Every creep of
-- his, up to hero.army, is the wing's. Each forms a block of its kind where it was raised (in front of the ant hole
-- that sent it, out from the stash for the rest), and once a second this general places the blocks that have taken
-- the field: first guarding its king (meeting enemies that come within GUARD_R of him, the rest ringing him), and
-- once OFFENSIVE are in his army, keeping only a guard and sending the rest against the enemy groups nearest him.
-- His Rally overrides it (Wing.order): every block goes to the rally point until Follow hands them back. With its
-- king dead the wing holds by the stash. The army table owns its creeps, as General.owner owns the General's: no
-- Character and not a hero's, so its blocks can sleep as numbers away from heroes (docs/band-plan.md).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local Keywords = require(ReplicatedStorage.Shared.Keywords)
local Bugs = require(script.Parent.Bugs)
local Field = require(script.Parent.Field)

local F = Config.Field
local ALLY = Config.AllyFaction
local OFFENSIVE = 1000 -- troops before the wing goes on the attack
local GUARD_SHARE = 0.25 -- of his blocks kept round him on the attack, at least GUARD_MIN
local GUARD_MIN = 2
local GUARD_R = 60 -- studs: enemy groups this near him are the guard's to meet
local CLUSTER = 30 -- studs per cell when grouping enemies
local STALE = 30 -- seconds an empty muster point stays (an ant hole that's gone)

local Wing = {}
Wing.armies = {} :: { [any]: any } -- by king: { Name, king, count, at, musters, blocks }

function Wing.armyOf(king)
	local a = Wing.armies[king]
	if not a then
		a = { Name = "Royal Army", king = king, count = 0, at = nil :: Vector3?, musters = {}, blocks = {} }
		Wing.armies[king] = a
	end
	return a
end

-- The king's order: every block of his to `at`, or with none back to his general.
function Wing.order(king, at: Vector3?)
	local a = Wing.armies[king]
	if a then
		a.at = at
	end
end

local function kindOf(stats): string
	if Keywords.has(stats, "Armored") or Keywords.has(stats, "Heavily Armored") then
		return "shield"
	end
	return if stats.ranged then "ranged" else "melee"
end

-- A new creep of `stats` for king's army (hero.army at most), standing at `at` and mustering into its kind's block at
-- `muster`, the block facing (fx, fz). Returns the creep, or nil if there was no room.
function Wing.raise(king, hero, stats, at: Vector3, muster: Vector3, fx: number, fz: number): any?
	local a = Wing.armyOf(king)
	if a.count >= hero.army then
		return nil
	end
	a.count += 1 -- recounted each think; this keeps a burst within the cap meanwhile
	local b = Bugs.spawn(ALLY, stats, at, a, nil, muster)
	Wing.muster(a, b, muster, fx, fz)
	return b
end

-- A creep of army a's falls in at `muster`, in its kind's block there, the block facing (fx, fz).
function Wing.muster(a, bug, muster: Vector3, fx: number, fz: number)
	local kind = kindOf(bug.stats)
	local id = `{kind}@{muster.X // 4},{muster.Z // 4}`
	local k = a.musters[id]
	if not k then
		k = Bugs.newBlock(ALLY, muster, fx, fz, true)
		k.kind = kind
		a.musters[id] = k
	end
	Bugs.join(k, bug)
end

-- Blocks joining an army as they are (Royal Claim's turned blocks).
function Wing.adopt(king, k)
	local a = Wing.armyOf(king)
	for _, m in k.members do
		m.owner = a
	end
	k.forming = nil
	table.insert(a.blocks, k)
end

local function send(k, pos: Vector3, fx: number, fz: number)
	k.tx, k.tz, k.fx, k.fz = pos.X, pos.Z, fx, fz
end

local function flatUnit(v: Vector3): Vector3
	local f = Vector3.new(v.X, 0, v.Z)
	return if f.Magnitude > 1 then f.Unit else Vector3.new(0, 0, -1)
end

-- Blocks side by side across the way from `from` to `at`, ten to a row, facing that way.
local function line(list, at: Vector3, from: Vector3)
	local f = flatUnit(at - from)
	local across = math.min(#list, 10)
	for i, k in list do
		local right = ((i - 1) % 10 - (across - 1) / 2) * Field.PITCH
		send(k, at + Vector3.new(-f.Z * right, 0, f.X * right) - f * ((i - 1) // 10) * Field.PITCH, f.X, f.Z)
	end
end

-- Takes blocks from the front of `free` for each target in turn (enough for its weight), placing them on the side
-- facing `home`. Returns the blocks left over.
local function staff(free, targets, home: Vector3)
	local i = 1 -- the next free block
	for _, t in targets do
		if i > #free then
			break
		end
		local take = math.min(math.ceil(t.weight * 1.2 / F.size), #free - i + 1)
		line(table.move(free, i, i + take - 1, 1, {}), t.pos + flatUnit(home - t.pos) * 8, home)
		i += take
	end
	return table.move(free, i, #free, 1, {})
end

local function place(a, king: Vector3?, clusters)
	local blocks = a.blocks
	if #blocks == 0 then
		return
	end
	local home = king or (Bugs.stash and Bugs.stash.pos)
	if a.at then
		line(blocks, a.at, home or a.at)
		return
	end
	if not home then
		return
	end
	local h = home :: Vector3
	local dist = {}
	for _, k in blocks do
		dist[k] = (k.cx - h.X) ^ 2 + (k.cz - h.Z) ^ 2
	end
	table.sort(blocks, function(x, y)
		return dist[x] < dist[y]
	end)
	local guardN = if a.count >= OFFENSIVE then math.min(#blocks, math.max(GUARD_MIN, math.ceil(#blocks * GUARD_SHARE))) else #blocks
	local guard = table.move(blocks, 1, guardN, 1, {})
	local strike = table.move(blocks, guardN + 1, #blocks, 1, {})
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
	table.sort(near, function(x, y)
		return x.weight > y.weight
	end)
	-- The guard's rest ring him, facing out, wide enough to stand side by side.
	local ring = staff(guard, near, h)
	local r = 12 + #ring * Field.PITCH / (2 * math.pi)
	for i, k in ring do
		local ang = (i - 1) / #ring * 2 * math.pi
		send(k, h + Vector3.new(math.cos(ang) * r, 0, math.sin(ang) * r), math.cos(ang), math.sin(ang))
	end
	local left = staff(strike, clusters, h)
	if #left > 0 and clusters[1] then
		line(left, clusters[1].pos + flatUnit(h - clusters[1].pos) * 8, h) -- more than enough: all on the nearest
	end
end

function Wing.think()
	if not next(Wing.armies) then
		return
	end
	local now = os.clock()
	-- Enemy groups across the map: a block or regiment counts once, at its centre, weighed by its members (its first
	-- member's toughness for all), so a battle of 100,000 costs its blocks here, not its bugs. Loose bugs one by one.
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
		if b.hp > 0 and not b.block and b.faction ~= ALLY and not b.stats.static then
			add(b.x, b.z, 1, heft(b.stats))
		end
	end
	for _, k in Bugs.blocks do
		local m = k.members[1]
		if m and k.faction ~= ALLY and not m.stats.static then
			add(k.cx, k.cz, #k.members, #k.members * heft(m.stats))
		end
	end
	for _, r in Bugs.regiments do
		local m = r.members[1]
		if m and r.faction ~= ALLY then
			add((r.x1 + r.x2) / 2, (r.z1 + r.z2) / 2, r.count, r.count * heft(m.stats))
		end
	end
	local roots, heroes = {}, {} -- heroes: those who cover a threat; not the kings, whom their wings are there to guard
	for _, h in Bugs.heroes() do
		roots[h.owner] = h.root.Position
		if not h.hero.army then
			table.insert(heroes, h)
		end
	end
	local clusters = {}
	for _, c in cells do
		local pos = Vector3.new(c.x / c.n, 0, c.z / c.n)
		local weight = c.weight - Field.heroCover(heroes, pos)
		if weight > 0 then -- else the heroes there have it in hand
			table.insert(clusters, { pos = pos, weight = weight })
		end
	end
	for king, a in Wing.armies do
		if typeof(king) == "Instance" and not king.Parent then
			a.at = nil -- its king left: the wing's general keeps it for good
		end
		a.count = 0 -- every creep of his joins a block when raised, so his blocks hold them all (the dead drop next tick)
		for id, k in a.musters do
			if #k.members >= F.size or (#k.members > 0 and now - k.since > F.formTime) then
				k.forming, k.started = nil, #k.members
				k.ranged, k.shield = k.kind == "ranged", k.kind == "shield"
				table.insert(a.blocks, k)
				a.musters[id] = nil
			elseif #k.members == 0 and now - k.since > STALE then
				k.forming = nil -- empty and not forming: Bugs.step drops it
				a.musters[id] = nil
			else
				a.count += #k.members -- still mustering (a block taking the field is counted below)
			end
		end
		local live = {}
		for _, k in a.blocks do
			if not k.gone and #k.members > 0 then
				table.insert(live, k)
				a.count += #k.members
			end
		end
		a.blocks = live
		place(a, roots[king], clusters) -- (place sorts clusters and stamps each with its distance: fine to share)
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
