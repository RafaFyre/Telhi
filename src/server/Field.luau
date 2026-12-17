-- Generals and their line of blocks, cut down from Rafasconquest's land battles (BattlePlan and FieldBattle there).
-- An army fights as a line of blocks (Bugs.newBlock, Config.Field): one block per file at the front, the rest queued
-- behind their file, shooters between the two. Once a second its general:
--   - forms its new bugs into blocks at their wing's muster point, melee and shooters apart, and sends each block off
--     to the file of that wing that needs it most,
--   - marches each front block on the enemy, keeping the line while the enemy is ahead and turning to face it once
--     it's beside or behind, and closes to contact once an enemy is within reach,
--   - relieves a front block that has lost half its bugs with a fresh one from its file's queue and merges worn
--     blocks in the queue, so the line holds,
--   - stands behind the middle of its line, stepping further back while enemies are near it.
-- Not ported (yet): cavalry and wedges, bait and pincer, terrain, morale, and the charge when a battle stalls.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local Bugs = require(script.Parent.Bugs)

local F = Config.Field
local ALLY = Config.AllyFaction
local THINK = 1 -- seconds between a general's orders
local SIGHT = 40 -- studs per cell of the enemy grid; a front block sees enemies in its 3x3 cells
local ARRIVED = 4 -- a block this close to where it was sent is in place
local PITCH = (F.files - 1) * F.spacing + F.gap -- from one file's centre to the next

local Field = {}
Field.armies = {} :: { any }
Field.PITCH = PITCH

local function alive(k): boolean
	return k ~= nil and not k.gone and #k.members > 0
end

local function newForming(army, at: Vector3)
	local k = Bugs.newBlock(army.faction, at, army.fx, army.fz, true)
	k.army = army
	return k
end

-- Set by Blocks.luau: a block released to a wing that's a regiment (band 6) joins the regiment.
Field.absorb = function(_file, _block) end

-- A new army facing (fx, fz), toward the enemy. general: a bug that commands it (or nil). wings: { { at = Vector3
-- (its muster point and where its files start), goal = Vector3 (where it marches while it sees no enemy), files } }.
function Field.army(faction: string, general, fx: number, fz: number, wings)
	local army = { faction = faction, general = general, fx = fx, fz = fz, wings = {}, files = {}, routed = false }
	for w, wing in wings do
		army.wings[w] = { at = wing.at, goal = wing.goal }
		local behind = wing.at - Vector3.new(fx, 0, fz) * F.lineGap
		army.wings[w].forming = { melee = newForming(army, wing.at), ranged = newForming(army, behind) }
		for f = 1, wing.files do
			local right = (f - (wing.files + 1) / 2) * PITCH
			table.insert(army.files, { wing = w, x = wing.at.X - fz * right, z = wing.at.Z + fx * right, queue = {}, shooters = {} })
		end
	end
	if general then
		general.post = general.part.Position
	end
	table.insert(Field.armies, army)
	return army
end

-- The forming block of this kind marches off to the file of its wing that needs it most: shooters to the file with the
-- fewest shooters, melee to one with no front, else the shortest queue.
local function release(army, w: number, kind: string)
	local wing = army.wings[w]
	local block = wing.forming[kind]
	block.forming, block.started, block.ranged = nil, #block.members, kind == "ranged"
	wing.forming[kind] = newForming(army, Vector3.new(block.cx, 0, block.cz))
	Field.file(army, w, block)
end

-- A ready block joins the file of wing w that needs it most (shooters to the file with the fewest shooters, melee to
-- one with no front, else the shortest queue). A wing that's a regiment takes it in (Field.absorb).
function Field.file(army, w: number, block)
	block.army, block.forming = army, nil
	local best, bestN = nil, math.huge
	for _, file in army.files do
		if file.wing == w then
			local n = if block.ranged then #file.shooters else (if alive(file.front) then 1 else 0) + #file.queue
			if n < bestN then
				best, bestN = file, n
			end
		end
	end
	if best.regiment then
		Field.absorb(best, block)
		return
	end
	table.insert(if block.ranged then best.shooters else best.queue, block)
end

-- Adds a new bug to wing w's forming block.
function Field.enlist(army, w: number, bug)
	local kind = if bug.stats.ranged then "ranged" else "melee"
	local block = army.wings[w].forming[kind]
	Bugs.join(block, bug)
	bug.army, bug.muster = army, army.wings[w].at
	if #block.members >= F.size then
		release(army, w, kind)
	end
end

-- Every bug of the army falls back to its muster point (Bugs.step takes it off the field there).
function Field.rout(army)
	army.routed = true
	for _, b in Bugs.all() do -- numbers too: their blocks march off whole (Bugs.step)
		if b.army == army and b.hp > 0 then
			b.retreat, b.march = b.muster, nil
			if b.block then
				b.block.dirty = true
			end
		end
	end
end

-- Forgets every army (a battle ended). Their bugs are cleared or routed by the caller.
function Field.clear()
	for _, army in Field.armies do
		for _, wing in army.wings do
			for _, k in wing.forming do
				k.forming = nil -- Bugs.step drops it once empty
			end
		end
	end
	table.clear(Field.armies)
end

-- The living blocks of a list, worn neighbours merged into one where they fit.
local function prune(list)
	local out = {}
	for _, k in list do
		if alive(k) then
			local last = out[#out]
			if last and #last.members < last.started * F.fit and #last.members + #k.members <= F.size then
				for _, m in k.members do
					Bugs.join(last, m) -- Bugs.step drops them from k, which then empties and goes
				end
				last.started = math.max(last.started, #last.members)
			else
				out[#out + 1] = k
			end
		end
	end
	return out
end

-- A worn front block swaps with the first fit block of its file's queue, which walks up to its place in the line.
local function relieve(file)
	local front = file.front
	if #front.members > front.started * F.relief then
		return
	end
	for i, k in file.queue do
		if #k.members >= k.started * F.fit then
			table.remove(file.queue, i)
			table.insert(file.queue, front)
			k.tx, k.tz, k.fx, k.fz = front.tx, front.tz, front.fx, front.fz
			file.front = k
			return
		end
	end
end

-- Living hostile bugs by faction, in cells of SIGHT, as flat {x, z, x, z, ...} lists; heroes count as Telhi.
-- A block counts as its front rank's two ends and centre (docs/band-plan.md section 5: generals read blocks, not
-- bugs), so a battle of 300,000 costs a few points per block; loose bugs count one by one.
local function enemyGrid()
	local grids = {}
	local function add(faction: string, x: number, z: number)
		local g = grids[faction]
		if not g then
			g = {}
			grids[faction] = g
		end
		local key = (x // SIGHT) * 100003 + z // SIGHT
		local c = g[key]
		if not c then
			c = {}
			g[key] = c
		end
		c[#c + 1] = x
		c[#c + 1] = z
	end
	for _, b in Bugs.list do
		if b.hp > 0 and not b.retreat and not b.stats.static and not b.block then
			local p = b.part.Position
			add(b.faction, p.X, p.Z)
		end
	end
	for _, k in Bugs.blocks do
		local n = #k.members
		if n > 0 and not k.retreat then
			local half = (math.min(n, F.files) - 1) / 2 * F.spacing
			add(k.faction, k.cx, k.cz)
			add(k.faction, k.cx - k.fz * half, k.cz + k.fx * half)
			add(k.faction, k.cx + k.fz * half, k.cz - k.fx * half)
		end
	end
	for _, h in Bugs.heroes() do
		if h.mode ~= "ProvingGrounds" then
			add(ALLY, h.root.Position.X, h.root.Position.Z)
		end
	end
	return grids
end

-- The nearest enemy of `faction` to (x, z) within about SIGHT (the stash counts, edge not centre): distance, x, z.
local function nearest(grids, faction: string, x: number, z: number): (number, number?, number?)
	local best2, bx, bz = math.huge, nil, nil
	local cx, cz = x // SIGHT, z // SIGHT
	for f, g in grids do
		if f == faction then
			continue
		end
		for gx = cx - 1, cx + 1 do
			for gz = cz - 1, cz + 1 do
				local c = g[gx * 100003 + gz]
				if c then
					for i = 1, #c, 2 do
						local dx, dz = c[i] - x, c[i + 1] - z
						local d2 = dx * dx + dz * dz
						if d2 < best2 then
							best2, bx, bz = d2, c[i], c[i + 1]
						end
					end
				end
			end
		end
	end
	local best = math.sqrt(best2)
	local stash = Bugs.stash
	if stash and faction ~= ALLY then
		local dx, dz = stash.pos.X - x, stash.pos.Z - z
		local d = math.sqrt(dx * dx + dz * dz) - stash.radius
		if d < best and d < SIGHT * 1.5 then
			best, bx, bz = math.max(0, d), stash.pos.X, stash.pos.Z
		end
	end
	return best, bx, bz
end

-- One front block's march: toward the nearest enemy it sees, else the nearest enemy block, else its wing's goal.
-- Straight ahead, keeping the line, while that is ahead of the army; once it's beside or behind, toward it.
local function advance(army, file, front, grids, hostileBlocks)
	if front.retreat then
		return -- called back: marching to camp (Bugs.step)
	end
	local dx, dz = front.tx - front.cx, front.tz - front.cz
	if dx * dx + dz * dz > ARRIVED * ARRIVED then
		return -- still getting into its place
	end
	local d, tx, tz = nearest(grids, army.faction, front.tx, front.tz)
	local seen = tx ~= nil
	if not seen then
		local best2 = math.huge
		for _, k in hostileBlocks do
			local ox, oz = k.cx - front.tx, k.cz - front.tz
			if ox * ox + oz * oz < best2 then
				best2, tx, tz = ox * ox + oz * oz, k.cx, k.cz
			end
		end
		if not tx then
			local goal = army.wings[file.wing].goal
			tx, tz = goal.X, goal.Z
		end
	end
	local ox, oz = tx - front.tx, tz - front.tz
	local len = math.sqrt(ox * ox + oz * oz)
	if len < F.contact then
		return
	end
	local sx, sz = army.fx, army.fz
	if ox * army.fx + oz * army.fz < math.abs(ox * army.fz - oz * army.fx) then
		sx, sz = ox / len, oz / len
	end
	local step = front.speed * THINK
	if seen and d <= F.engage then
		sx, sz = ox / len, oz / len -- squares up to the enemy it's fighting
		step = math.min(step, d - F.contact)
	end
	front.fx, front.fz = sx, sz
	if step > 0 then
		front.tx += sx * step
		front.tz += sz * step
	end
end

-- Blocks behind a file's front stand `back` studs behind it, facing the same way.
local function place(k, front, back: number)
	if k.retreat then
		return
	end
	k.tx, k.tz = front.tx - front.fx * back, front.tz - front.fz * back
	k.fx, k.fz = front.fx, front.fz
end

local function command(army, grids, hostileBlocks, now: number)
	for w, wing in army.wings do
		for kind, k in wing.forming do
			if #k.members > 0 and now - k.since > F.formTime then
				release(army, w, kind) -- don't wait forever on a trickle of reinforcements
			elseif #k.members == 0 then
				k.since = now
			end
		end
	end
	local cx, cz, n = 0, 0, 0
	for _, file in army.files do
		if file.regiment then
			continue -- its wing is one regiment, far from every hero (Blocks.luau)
		end
		file.queue, file.shooters = prune(file.queue), prune(file.shooters)
		if not alive(file.front) then
			-- The front fell: the next block (melee first) takes its place in the line.
			file.front = table.remove(file.queue, 1) or table.remove(file.shooters, 1)
			if file.front then
				file.front.tx, file.front.tz = file.x, file.z
			end
		end
		local front = file.front
		if front then
			relieve(file)
			front = file.front
			advance(army, file, front, grids, hostileBlocks)
			file.x, file.z = front.tx, front.tz
			cx, cz, n = cx + front.tx, cz + front.tz, n + 1
			local back = 0
			for _, k in file.shooters do
				back += F.shootBack
				place(k, front, back)
			end
			for _, k in file.queue do
				back += F.lineGap
				place(k, front, back)
			end
		end
	end
	-- The general: behind the middle of the line, never where the enemy has pushed in.
	local g = army.general
	if g and g.hp > 0 and n > 0 then
		local x, z = cx / n - army.fx * F.generalBack, cz / n - army.fz * F.generalBack
		for _ = 1, 8 do
			if nearest(grids, army.faction, x, z) >= F.generalSafe then
				break
			end
			x, z = x - army.fx * 10, z - army.fz * 10
		end
		g.post = Vector3.new(x, 0, z)
	end
end

-- Targets (docs/band-plan.md section 5): which enemy block each block's bugs fight. A block gets the nearest enemy
-- block ahead in its own lane (PITCH wide, straight ahead), else the nearest within REACH; a block of shooters the
-- strongest (alive x damage) within its range. Read by Bugs.step, so bugs choose among 20 instead of scanning.
-- shortcut: heroes aren't block targets yet; bugs still check the few heroes themselves every tick (Bugs.step).
local REACH = 80
local function cellsOf(blocks)
	local cells = {}
	for _, k in blocks do
		local key = (k.cx // SIGHT) * 100003 + k.cz // SIGHT
		local c = cells[key]
		if not c then
			c = {}
			cells[key] = c
		end
		c[#c + 1] = k
	end
	return cells
end

local function strength(k): number
	local m = k.members[1]
	return #k.members * (if m then m.stats.damage / m.stats.attackCooldown else 0)
end

local function pickTarget(k, cells)
	local lead = k.members[1]
	local range = if k.ranged and lead then lead.stats.range + F.files * F.spacing / 2 else nil
	local reach = range or REACH
	local inLane, laneAhead = nil, math.huge
	local near, nearD2 = nil, reach * reach
	local strong, strongest = nil, 0
	local cx, cz, span = k.cx // SIGHT, k.cz // SIGHT, math.ceil(reach / SIGHT)
	for gx = cx - span, cx + span do
		for gz = cz - span, cz + span do
			local c = cells[gx * 100003 + gz]
			if c then
				for _, e in c do
					if e.faction ~= k.faction and not e.gone and #e.members > 0 then
						local ox, oz = e.cx - k.cx, e.cz - k.cz
						local d2 = ox * ox + oz * oz
						if range then
							if d2 < nearD2 and strength(e) > strongest then
								strong, strongest = e, strength(e)
							end
						else
							local ahead = ox * k.fx + oz * k.fz
							if ahead > -F.contact and ahead < REACH and math.abs(ox * k.fz - oz * k.fx) < PITCH / 2 and ahead < laneAhead then
								inLane, laneAhead = e, ahead
							end
							if d2 < nearD2 then
								near, nearD2 = e, d2
							end
						end
					end
				end
			end
		end
	end
	return strong or inLane or near
end

function Field.target()
	local fielded = {}
	for _, k in Bugs.blocks do
		if not k.gone and #k.members > 0 then
			fielded[#fielded + 1] = k
		end
	end
	local cells = cellsOf(fielded)
	for _, k in fielded do
		k.target = if k.retreat or k.forming then nil else pickTarget(k, cells)
	end
end

function Field.think()
	Field.target()
	if #Field.armies == 0 then
		return
	end
	local grids = enemyGrid()
	local byFaction = {} -- faction -> its blocks that have taken the field
	for _, k in Bugs.blocks do
		if not k.forming and #k.members > 0 then
			local list = byFaction[k.faction] or {}
			byFaction[k.faction] = list
			list[#list + 1] = k
		end
	end
	local now = os.clock()
	for _, army in Field.armies do
		if not army.routed then
			local hostile = {}
			for f, list in byFaction do
				if f ~= army.faction then
					table.move(list, 1, #list, #hostile + 1, hostile)
				end
			end
			command(army, grids, hostile, now)
		end
	end
end

-- Self-check (runs on server start): relief swaps a worn front for a fit queued block, and worn blocks merge.
do
	local function fake(n: number, started: number)
		local k = { members = {}, started = started, tx = 0, tz = 0, fx = 0, fz = 1 }
		for _ = 1, n do
			table.insert(k.members, {})
		end
		return k
	end
	local worn, spent, fresh = fake(9, 20), fake(5, 20), fake(20, 20)
	local file = { front = worn, queue = { spent, fresh } }
	relieve(file)
	assert(file.front == fresh and file.queue[2] == worn, "Field: a worn front block should swap with a fit one")
	local merged = prune({ fake(6, 20), fake(8, 20) })
	assert(#merged == 1 and #merged[1].members == 14, "Field: two worn blocks should merge")

	-- Targets: the block in my lane beats a nearer one beside it; with none ahead, the nearest within reach.
	local function at(faction: string, x: number, z: number)
		local k = fake(20, 20)
		k.faction, k.cx, k.cz = faction, x, z
		for i, m in k.members do
			m.hp, m.stats = 20, { damage = 4, attackCooldown = 1, range = 3 }
			k.members[i] = m
		end
		return k
	end
	local me, ahead, beside = at("A", 0, 0), at("B", 0, 40), at("B", 30, 10)
	assert(pickTarget(me, cellsOf({ me, ahead, beside })) == ahead, "Field: lane target first")
	assert(pickTarget(me, cellsOf({ me, beside })) == beside, "Field: nearest when the lane is empty")
	assert(pickTarget(me, cellsOf({ me, at("A", 0, 20) })) == nil, "Field: no friendly targets")
end

task.spawn(function()
	while true do
		task.wait(THINK)
		Field.think()
	end
end)

return Field
