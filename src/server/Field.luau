--!native
--!optimize 2
-- Generals and their line of blocks, cut down from Rafasconquest's land battles (BattlePlan and FieldBattle there).
-- An army fights as a line of blocks (Bugs.newBlock, Config.Field): one block per file at the front, the rest queued
-- behind their file, shooters between the two. Once a second its general:
--   - forms its new bugs into blocks at their wing's muster point, melee and shooters apart, and sends each block off
--     to the file of that wing that needs it most,
--   - marches each front block on the enemy, keeping the line while the enemy is ahead and turning to face it once
--     it's beside or behind, and closes to contact once an enemy is within reach,
--   - relieves a front block that has lost half its bugs with a fresh one from its file's queue and merges worn
--     blocks in the queue, so the line holds,
--   - as its troops gather, masses them (Config.Field.big and huge): a wing's files march in pairs, edge to edge, then
--     the whole army as one block, led by the file nearest the enemy,
--   - stands behind the middle of its line, stepping further back while enemies are near it.
-- Terrain: a front block whose step would cross a clump takes that step along the way round it instead (Nav.luau).
-- Then its tactics on surfaces (Tactics.luau): climbing shooters take roofs, and by an objective a few blocks go up.
-- Not ported (yet): cavalry and wedges, bait and pincer, morale, and the charge when a battle stalls.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local Rules = require(ReplicatedStorage.Shared.Rules)
local Bugs = require(script.Parent.Bugs)
local Mass = require(script.Parent.Mass)
local Nav = require(script.Parent.Nav)
local Tactics = require(script.Parent.Tactics)
local Traits = require(ReplicatedStorage.Shared.Traits)

local F = Config.Field
local ALLY = Config.AllyFaction
local THINK = 1 -- seconds between a general's orders
local SIGHT = 40 -- studs per cell of the enemy grid; a front block sees enemies in its 3x3 cells
local SORTIE = 300 -- studs from a bombing block that it goes for an enemy block (flankers: Tactics.FLANK)
local ARRIVED = 4 -- a block this close to where it was sent is in place
local ROW = F.size / F.files * F.spacing -- a block's depth: how far apart a mass's blocks queue
local PITCH = (F.files - 1) * F.spacing + F.gap -- from one file's centre to the next

local EMPTY = {}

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
	local army = { faction = faction, general = general, fx = fx, fz = fz, wings = {}, files = {}, routed = false, sorties = { flank = {}, bomber = {} } }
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
		general.post = Bugs.posOf(general)
	end
	table.insert(Field.armies, army)
	return army
end

-- The forming block of this kind marches off to the file of its wing that needs it most: shooters to the file with the
-- fewest shooters, melee to one with no front, else the shortest queue.
local function release(army, w: number, kind: string)
	local wing = army.wings[w]
	local block = wing.forming[kind]
	block.forming, block.started = nil, #block.members
	Traits.mark(block, kind)
	wing.forming[kind] = newForming(army, Vector3.new(block.cx, 0, block.cz))
	Field.file(army, w, block)
end

-- A ready block joins the file of wing w that needs it most (shooters to the file with the fewest shooters, melee to
-- one with no front, else the shortest queue). A wing that's a regiment takes it in (Field.absorb).
function Field.file(army, w: number, block)
	block.army, block.forming = army, nil
	local out = army.sorties[block.line]
	if out then -- never in the line: they go round it or over it (sorties, below)
		block.wing = w
		table.insert(out, block)
		return
	end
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
	local list = if block.ranged then best.shooters else best.queue
	table.insert(list, if block.line == "shock" then 1 else #list + 1, block) -- shocktroops are next into the line
end

-- Adds a new bug to wing w's forming block.
function Field.enlist(army, w: number, bug)
	-- By its line (Traits), but armored troops fall in with the rest here: an attacking army has no alley to hold.
	local kind = bug.stats.traits.line
	if kind == "shield" then
		kind = if bug.stats.ranged then "ranged" else "melee"
	end
	local forming = army.wings[w].forming
	forming[kind] = forming[kind] or newForming(army, army.wings[w].at)
	local block = forming[kind]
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

-- The i-th block of a file's queue takes its front's place in the line, and the front goes to the back.
local function swapFront(file, i: number)
	local front, k = file.front, table.remove(file.queue, i)
	table.insert(file.queue, front)
	k.tx, k.tz, k.fx, k.fz = front.tx, front.tz, front.fx, front.fz
	file.front = k
end

-- A worn front block swaps with the first fit block of its file's queue, which walks up to its place in the line.
local function relieve(file)
	local front = file.front
	if #front.members > front.started * F.relief then
		return
	end
	for i, k in file.queue do
		if #k.members >= k.started * F.fit then
			swapFront(file, i)
			return
		end
	end
end

-- Keeps a file's flagbearers at the middles of its big blocks: out of the front if a fit block can take it, then that
-- deep in the queue (the shooters stand between the two).
local function centreFlags(file)
	if Mass.bears(file.front) then
		for i, k in file.queue do
			if not Mass.bears(k) and #k.members >= k.started * F.fit then
				swapFront(file, i)
				break
			end
		end
	end
	local bearing, rest = {}, {}
	for _, k in file.queue do
		table.insert(if Mass.bears(k) then bearing else rest, k)
	end
	if #bearing == 0 then
		return
	end
	local ahead = 1 + #file.shooters
	local rows, at = Mass.middles(ahead + #file.queue), 0
	for j, k in bearing do
		at = math.clamp((rows[j] or math.huge) - ahead, at + 1, #rest + 1)
		table.insert(rest, at, k)
	end
	file.queue = rest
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
			add(b.faction, b.x, b.z)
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

-- The nearest enemy of `faction` to (x, z) within about SIGHT (the stash and the fortress count, edge not centre): distance, x, z.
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
	if faction ~= ALLY then
		local d, at = Bugs.nearFort(x, 0, z, math.min(best, SIGHT * 1.5))
		if at then
			best, bx, bz = d, at.X, at.Z -- blocks close up to its walls and stand there
		end
	end
	return best, bx, bz
end

-- One front block's march: toward the nearest enemy it sees, else the nearest enemy block, else its wing's goal; a
-- hero nearer than that draws it instead, at most its `worth` of blocks (heroes: Field.heroes points, `left` to go).
-- Straight ahead, keeping the line, while that is ahead of the army; once it's beside or behind, toward it.
-- pace (optional): the front leads a mass (march, below) at this speed, so it doesn't turn to square up to one enemy or
-- round a clump: the whole mass would wheel with it.
local function advance(army, file, front, grids, hostileBlocks, heroes, pace: number?)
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
			best2 = (tx - front.tx) ^ 2 + (tz - front.tz) ^ 2
		end
		local hero = nil
		for _, h in heroes do
			local d2 = (h.x - front.tx) ^ 2 + (h.z - front.tz) ^ 2
			if h.left > 0 and d2 < best2 then
				best2, hero = d2, h
			end
		end
		if hero then
			hero.left -= 1
			tx, tz = hero.x, hero.z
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
	local hx, hz = sx, sz -- which way it faces
	local step = (pace or front.speed) * THINK
	if seen and d <= F.engage then
		sx, sz = ox / len, oz / len
		if pace then
			hx, hz = front.fx, front.fz
		else
			hx, hz = sx, sz -- squares up to the enemy it's fighting
		end
		step = math.min(step, d - F.contact)
	end
	front.fx, front.fz = hx, hz
	if step > 0 then
		local px, pz = front.tx + sx * step, front.tz + sz * step
		if not front.flies and not Nav.clear(front.tx, front.tz, px, pz) then
			-- A clump in the way: the same step along the way round it, toward what it's marching on.
			tx, tz = Nav.free(tx, tz)
			front.plan = front.plan or {}
			px, pz = Nav.along(front.plan, front.tx, front.tz, tx, tz, step)
			local mx, mz = px - front.tx, pz - front.tz
			local ml = math.sqrt(mx * mx + mz * mz)
			if ml > 0.01 and not pace then
				front.fx, front.fz = mx / ml, mz / ml
			end
		end
		front.tx, front.tz = px, pz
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

-- How massed a body of n troops is, having been `was`: 1 files on their own, 2 big blocks, 3 huge ones. It breaks up
-- only once worn to half the size that massed it.
local function massed(n: number, was: number): number
	local now = if n >= F.huge then 3 elseif n >= F.big then 2 else 1
	if was == 3 and n >= F.huge / 2 then
		return 3
	end
	return if was >= 2 and n >= F.big / 2 then math.max(now, 2) else now
end

-- The army's files in the masses they march in, each left to right: pairs in a wing that's massed, all of them once the
-- army is, else each on its own. Made again only when that changes, so a wheeling mass keeps its order.
local function masses(army)
	local all, byWing = 0, {}
	for _, file in army.files do
		local n = 0
		if not file.regiment then
			n = if file.front then #file.front.members else 0
			for _, list in { file.queue, file.shooters } do
				for _, k in list do
					n += #k.members
				end
			end
		end
		all += n
		byWing[file.wing] = (byWing[file.wing] or 0) + n
	end
	local now = { if massed(all, if army.massed then army.massed[1] else 1) == 3 then 3 else 1 }
	for w in army.wings do
		now[w + 1] = if now[1] == 3 then 3 else math.min(2, massed(byWing[w] or 0, if army.massed then army.massed[w + 1] else 1))
	end
	local same = army.massed ~= nil
	for i, m in now do
		same = same and army.massed[i] == m
	end
	if same then
		return army.masses
	end
	army.massed, army.masses = now, {}
	if now[1] == 3 then
		local files, along = table.clone(army.files), {}
		for i, file in files do
			along[file] = file.z * army.fx - file.x * army.fz + i * 1e-3 -- (i: files on the same spot keep their order)
		end
		table.sort(files, function(a, b)
			return along[a] < along[b]
		end)
		army.masses[1] = files
		return army.masses
	end
	local last, lastWing = nil, nil
	for _, file in army.files do
		if last and #last == 1 and lastWing == file.wing and now[file.wing + 1] == 2 then
			table.insert(last, file)
		else
			last, lastWing = { file }, file.wing
			table.insert(army.masses, last)
		end
	end
	return army.masses
end

-- A mass's march: the front nearest an enemy leads (the middle one while none sees any), at a pace the slowest can catch
-- up with, and the others keep their places beside it.
local function march(army, files, grids, hostileBlocks, heroes)
	local lead, leadD, leadOff, slowest = nil, math.huge, math.huge, math.huge
	for i, file in files do
		local k = file.front
		if k and not file.regiment and not k.retreat then
			slowest = math.min(slowest, k.speed)
			-- (one off after a priority bug, Field.think, leads only if nobody else can)
			local d = if #files == 1 then 0 elseif k.pri then 1e9 else math.min(1e6, (nearest(grids, army.faction, k.tx, k.tz)))
			local off = math.abs(i - (#files + 1) / 2)
			if d < leadD or (d == leadD and off < leadOff) then
				lead, leadD, leadOff = i, d, off
			end
		end
	end
	if not lead then
		return
	end
	local front = files[lead].front
	advance(army, files[lead], front, grids, hostileBlocks, heroes, if #files > 1 then slowest * 0.8 else nil)
	for i, file in files do
		if i ~= lead then
			local k, right = file.front, (i - lead) * PITCH
			-- (one with no front keeps its place too: its next one steps up there, not where the last one fell)
			file.x, file.z = front.tx - front.fz * right, front.tz + front.fx * right
			if k and not file.regiment and not k.retreat then
				k.tx, k.tz, k.fx, k.fz = file.x, file.z, front.fx, front.fz
			end
		end
	end
end

local function command(army, grids, hostileBlocks, heroes, now: number)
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
				file.front.air = false -- shooters on the wing land: nobody is left in front for them to fly over
			end
		end
		if file.front then
			relieve(file)
			centreFlags(file)
		end
	end
	local groups = masses(army)
	for _, files in groups do
		for i, file in files do
			if file.front then
				Bugs.seat(file.front, i, #files)
			end
			for _, k in file.queue do
				Bugs.seat(k, i, #files)
			end
		end
		march(army, files, grids, hostileBlocks, heroes)
	end
	for _, file in army.files do
		local front = file.front
		if front and not file.regiment then
			local close = army.massed[file.wing + 1] > 1 -- its queue closes up, edge to edge
			file.x, file.z = front.tx, front.tz
			cx, cz, n = cx + front.tx, cz + front.tz, n + 1
			local back = 0
			local over = 0
			for _, k in file.shooters do
				if k.air then -- on the wing (Bugs.step): over the line, shooting at the enemy's front
					place(k, front, over)
					over += ROW
				else
					back += F.shootBack
					place(k, front, back)
				end
			end
			for _, k in file.queue do
				back += if close then ROW else F.lineGap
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

-- An army's flankers and bombers: each block out after the enemy, or behind its wing's line while there's none in reach.
local function sorties(army)
	for kind, list in army.sorties do
		army.sorties[kind] = prune(list)
		for _, k in army.sorties[kind] do
			if k.retreat or Tactics.sortie(k, SORTIE) then
				continue
			end
			local front, far = nil, false
			for _, file in army.files do
				if file.wing == k.wing then
					front = front or file.front
					far = far or file.regiment ~= nil
				end
			end
			if front then
				place(k, front, F.shootBack * 2)
			elseif not far then -- the line has fallen: on to where it was going
				local goal = army.wings[k.wing].goal
				k.tx, k.tz = goal.X, goal.Z
			end
		end
	end
end

-- What a hero's attack is worth a second, on the scale of a block's strength.
local function heroStrength(damage: number, cooldown: number): number
	return damage / cooldown * F.heroHits
end

-- Heroes as points for grids: { x, z, root, worth, strength, i }. worth: how many blocks may go for it at once (hp / 20,
-- docs/band-plan.md section 5). skipProving: leave out heroes in the Proving Grounds.
function Field.heroes(skipProving: boolean?): { any }
	local list = {}
	for _, h in Bugs.heroes() do
		if not (skipProving and h.mode == "ProvingGrounds") then
			local p = h.root.Position
			local hero = h.hero
			local hp = hero and hero.hp or 100
			local strength = if hero then heroStrength(hero.damage, if hero.gun then hero.gun.rate else Config.Hero.cooldown) else 0
			list[#list + 1] = { x = p.X, z = p.Z, root = h.root, worth = math.ceil(hp / 20), strength = strength, i = #list + 1 }
		end
	end
	return list
end

-- Creeps' worth of Telhi heroes (Bugs.heroes) already at a threat at `at`, so a general sends that many fewer.
local COVER = 30 -- studs from it a hero counts
function Field.heroCover(heroes, at: Vector3): number
	local cover = 0
	for _, h in heroes do
		local p = h.root.Position
		if h.hum and h.mode ~= "ProvingGrounds" and (p.X - at.X) ^ 2 + (p.Z - at.Z) ^ 2 < COVER * COVER then
			cover += Config.General.heroWorth * h.hum.Health / h.hum.MaxHealth
		end
	end
	return cover
end

-- Points ({ x, z, ... }) in cells of `size` studs. Anything within `size` of a point finds it in its own 3x3 cells,
-- so nobody walks every hero (docs/band-plan.md section 2).
function Field.grid(list, size: number)
	local cells = {}
	for _, e in list do
		local key = (e.x // size) * 100003 + e.z // size
		local c = cells[key]
		if not c then
			c = {}
			cells[key] = c
		end
		c[#c + 1] = e
	end
	return cells
end

-- The nearest point of a Field.grid to (x, z) in the 3x3 cells around it, and its distance (math.huge if none).
-- Exact for anything within `size`.
function Field.nearestIn(cells, size: number, x: number, z: number): (any?, number)
	local best, bestD2 = nil, math.huge
	local cx, cz = x // size, z // size
	for gx = cx - 1, cx + 1 do
		for gz = cz - 1, cz + 1 do
			local c = cells[gx * 100003 + gz]
			if c then
				for _, e in c do
					local dx, dz = e.x - x, e.z - z
					local d2 = dx * dx + dz * dz
					if d2 < bestD2 then
						best, bestD2 = e, d2
					end
				end
			end
		end
	end
	return best, math.sqrt(bestD2)
end

-- Targets (docs/band-plan.md section 5): generals pick what every block and loose bug fights, once a second, so no bug
-- scans the area. A block gets the nearest enemy block or hero ahead in its own lane (PITCH wide, straight ahead),
-- else the nearest within REACH; a block of shooters the strongest block (alive x damage) or hero (heroStrength) within
-- its range. The Swarm's own heroes (stats.hero) count as heroes too. A hero takes at most its `worth` of blocks,
-- so a few go for it, not the whole line.
-- Read by Bugs.step: a block's bugs choose among its target's 20 members, or go for its hero.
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

-- Shooters see enemies in the air from further (Traits.exposed), and those on the wing themselves take the nearest: the
-- enemy's front line. Blocks with no guns leave enemies in the air alone.
local function pickTarget(k, cells, heroCells, load, looseCells)
	local lead = k.members[1]
	local guns = lead ~= nil and lead.stats.ranged == true
	local range = if k.ranged and lead then lead.stats.range + F.files * F.spacing / 2 else nil
	local reach = range or REACH
	local reach2 = reach * reach
	local far = if range then lead.stats.range * Traits.exposed(lead.stats, true) + F.files * F.spacing / 2 else reach
	local far2 = far * far
	local inLane, laneAhead = nil, math.huge
	local near, nearD2 = nil, reach2
	local strong, strongest = nil, 0
	local loose, looseD2 = nil, reach2 -- a loose enemy bug (a hero's creep): only if there's nothing else
	local pri, priD2 = nil, reach2 -- a priority bug (Clash's engineers): before anything, unless a hero is on the block
	local heroClose, heroNear2 = false, Config.Clash.heroNear ^ 2
	local foeHeroes = heroCells and k.faction ~= ALLY
	local function consider(e, ex: number, ez: number, str: number)
		local ox, oz = ex - k.cx, ez - k.cz
		local d2 = ox * ox + oz * oz
		if range then
			if k.air then
				str = 1 / (1 + d2)
			end
			if d2 < (if e.flies then far2 else reach2) and str > strongest then
				strong, strongest = e, str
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
	local cx, cz, span = k.cx // SIGHT, k.cz // SIGHT, math.ceil(far / SIGHT)
	for gx = cx - span, cx + span do
		for gz = cz - span, cz + span do
			local key = gx * 100003 + gz
			for _, e in cells[key] or EMPTY do
				if e.faction ~= k.faction and not e.gone and #e.members > 0 and (guns or not e.flies) then
					consider(e, e.cx, e.cz, if range then strength(e) else 0)
				end
			end
			if foeHeroes then
				for _, h in heroCells[key] or EMPTY do
					if (load[h] or 0) < h.worth then
						consider(h, h.x, h.z, h.strength)
					end
					local ox, oz = h.x - k.cx, h.z - k.cz
					heroClose = heroClose or ox * ox + oz * oz < heroNear2
				end
			end
			if looseCells then
				for _, e in looseCells[key] or EMPTY do
					if e.bug.faction ~= k.faction then
						local ox, oz = e.x - k.cx, e.z - k.cz
						local d2 = Rules.edge2(ox * ox + oz * oz, e.bug.stats)
						if d2 < (if not loose and range and Bugs.aloft(e.bug) then far2 else looseD2) then
							loose, looseD2 = e.bug, d2
						end
						-- (only a block with live bugs: numbers fight blocks, never a lone bug, Blocks.luau)
						local s = e.bug.stats
						if s.hero and k.hasLive and (load[e.bug] or 0) < math.ceil(s.hp / 20) then
							consider(e.bug, e.x, e.z, heroStrength(s.damage, s.attackCooldown))
						end
						if s.priority and d2 < priD2 then
							pri, priD2 = e.bug, d2
						end
					end
				end
			end
		end
	end
	if pri and not heroClose then
		return nil, pri -- Field.target: the block goes for it (k.pri)
	end
	local best = strong or inLane or near
	if best and best.stats then
		return nil, best -- an enemy hero: a loose bug
	end
	return best, loose
end

-- A loose bug's target (a hero's creep, a stash-runner, a general): the nearest enemy block, loose bug or hero within
-- its aggro, plus how far it walks in a second. Returns a block, a bug, or a hero point (has `root`).
-- girth: the widest of those loose bugs' (a War Turtle's; 0 with none about): how much further off its middle can be than its edge.
-- air: any of them is in the air. One of those counts as Traits.exposed times nearer to a shooter, and a block of them not at all to a blade.
local function pickLoose(b, cells, looseCells, heroCells, girth: number, air: boolean?)
	local s = b.stats
	local see = Traits.exposed(s, air)
	local px, pz = b.x, b.z
	local r = s.aggro + s.speed * THINK
	local best, bestD2 = nil, r * r
	local function consider(e, ex: number, ez: number)
		local dx, dz = ex - px, ez - pz
		local d2 = dx * dx + dz * dz
		if e.stats then
			d2 = Rules.edge2(d2, e.stats)
		end
		if air and (e.flies or (e.stats and Bugs.aloft(e))) then
			if e.flies and not s.ranged then
				return
			end
			d2 /= Traits.exposed(s, true) ^ 2
		end
		if d2 < bestD2 then
			best, bestD2 = e, d2
		end
	end
	local function visit(key: number)
		for _, e in cells[key] or EMPTY do
			if e.faction ~= b.faction and not e.gone and #e.members > 0 then
				consider(e, e.cx, e.cz)
			end
		end
		for _, e in looseCells[key] or EMPTY do
			if e.bug.faction ~= b.faction then
				consider(e.bug, e.x, e.z)
			end
		end
		if b.faction ~= ALLY then
			for _, h in heroCells[key] or EMPTY do
				consider(h, h.x, h.z)
			end
		end
	end
	-- Its own cell first, then only those that could hold something nearer than the best so far.
	local cx, cz, span = px // SIGHT, pz // SIGHT, math.ceil((r * see + girth) / SIGHT)
	visit(cx * 100003 + cz)
	for gx = cx - span, cx + span do
		local dx = math.max(0, gx * SIGHT - px, px - (gx + 1) * SIGHT)
		for gz = cz - span, cz + span do
			local dz = math.max(0, gz * SIGHT - pz, pz - (gz + 1) * SIGHT)
			if (gx ~= cx or gz ~= cz) and (math.max(0, math.sqrt(dx * dx + dz * dz) - girth) / see) ^ 2 < bestD2 then
				visit(gx * 100003 + gz)
			end
		end
	end
	return best
end

function Field.target()
	local fielded = {}
	for _, k in Bugs.blocks do
		if not k.gone and #k.members > 0 then
			fielded[#fielded + 1] = k
		end
	end
	local heroCells = Field.grid(Field.heroes(), SIGHT)
	local loose, points = {}, {}
	for _, b in Bugs.list do
		if b.hp > 0 and not b.block and b.live then
			points[#points + 1] = { x = b.x, z = b.z, bug = b }
			if not (b.retreat or b.stats.static or b.stats.stashOnly) then
				loose[#loose + 1] = b
			end
		end
	end
	-- Per faction, only what isn't its own, so a bug deep in its own crowd doesn't read through every friend there.
	local foesOf = {}
	local function foes(faction: string)
		local f = foesOf[faction]
		if not f then
			local ks, ps, girth, air = {}, {}, 0, false
			for _, k in fielded do
				if k.faction ~= faction then
					ks[#ks + 1] = k
					air = air or k.flies == true
				end
			end
			for _, p in points do
				if p.bug.faction ~= faction then
					ps[#ps + 1] = p
					girth = math.max(girth, p.bug.stats.girth or 0)
					air = air or Bugs.aloft(p.bug)
				end
			end
			f = { cells = cellsOf(ks), loose = Field.grid(ps, SIGHT), girth = girth, air = air }
			foesOf[faction] = f
		end
		return f
	end
	local load = {} -- hero point, or enemy hero's bug -> blocks sent at it
	for _, k in fielded do
		local t, bug = nil, nil
		if not (k.retreat or k.forming) then
			local f = foes(k.faction)
			t, bug = pickTarget(k, f.cells, heroCells, load, f.loose)
		end
		k.foe = if t then nil else bug -- Bugs.step: its members go for this loose bug
		if k.foe and k.foe.stats.hero then
			load[k.foe] = (load[k.foe] or 0) + 1
		end
		k.pri = if not t and bug and bug.stats.priority then bug else nil -- Field.think marches it there
		if t and t.root then
			load[t] = (load[t] or 0) + 1
			k.target, k.heroT = nil, t.root
		else
			k.target, k.heroT = t, nil
		end
	end
	for _, b in loose do
		-- Strategic View orders: patrol turns back at each end of its beat; attack goes for its ordered target.
		if b.patrol and b.rally then
			local p = Bugs.posOf(b)
			local dx, dz = p.X - b.rally.X, p.Z - b.rally.Z
			if dx * dx + dz * dz < 16 then
				b.rally, b.patrol = b.patrol, b.rally
			end
		end
		local a = b.attackT
		if a and (a.gone or (a.members and #a.members == 0) or (a.hp and a.hp <= 0)) then
			b.attackT, a = nil, nil -- done: it stands where it got to
			b.rally, b.exact = Bugs.posOf(b), true
		end
		if a then
			b.foe, b.foeHero = a, nil
			b.rally, b.exact = if a.members then Vector3.new(a.cx, 0, a.cz) else Bugs.posOf(a), false
			continue
		end
		local f = foes(b.faction)
		local t = pickLoose(b, f.cells, f.loose, heroCells, f.girth, f.air)
		if t and t.root then
			b.foe, b.foeHero = nil, t.root
		else
			b.foe, b.foeHero = t, nil
		end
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
	local heroes = Field.heroes(true)
	for _, h in heroes do
		h.left = h.worth
	end
	local pusher = Tactics.pusher(Field.armies) -- the army that goes up onto the objective's clump, if any
	for _, army in Field.armies do
		if not army.routed then
			local hostile = {}
			for f, list in byFaction do
				if f ~= army.faction then
					table.move(list, 1, #list, #hostile + 1, hostile)
				end
			end
			command(army, grids, hostile, if army.faction == ALLY then EMPTY else heroes, now)
			sorties(army)
			Tactics.army(army, army == pusher) -- shooters onto roofs, and up onto the clump by an objective
		end
	end
	-- A block that picked a priority bug (an engineer) leaves its post for it; once it's dead, its file takes it back.
	for _, k in Bugs.blocks do
		local p = k.pri
		if p and p.hp > 0 and k.army and not k.army.routed then
			k.tx, k.tz = p.x, p.z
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
	local flag, next = fake(20, 20), fake(20, 20)
	flag.bearer = { hp = 1 }
	file = { front = flag, queue = { next, fake(20, 20), fake(20, 20), fake(20, 20) }, shooters = {} }
	centreFlags(file)
	assert(file.front == next and #file.queue == 4 and file.queue[2] == flag, "Field: the flag in the middle of its file")
	local merged = prune({ fake(6, 20), fake(8, 20) })
	assert(#merged == 1 and #merged[1].members == 14, "Field: two worn blocks should merge")

	-- Masses: a wing of 3 files pairs up at `big`, stays so until half that, and the army closes up whole at `huge`.
	local army = { fx = 0, fz = 1, wings = { {}, {} }, files = {} }
	for i = 1, 6 do
		army.files[i] = { wing = (i + 2) // 3, x = -i, z = 0, queue = {}, shooters = {} }
	end
	army.files[1].front = fake(F.big, F.big)
	local m = masses(army)
	assert(#m == 5 and #m[1] == 2 and m[1][2] == army.files[2], "Field: a big wing's files march in pairs")
	army.files[1].front = fake(F.big / 2, F.big)
	assert(masses(army) == m, "Field: worn, but not to half")
	army.files[6].front = fake(F.huge, F.huge)
	m = masses(army)
	assert(#m == 1 and m[1][1] == army.files[1] and m[1][6] == army.files[6], "Field: a huge army is one mass, left to right")
	army.files[6].front = nil
	assert(#masses(army) == 5, "Field: worn below half, it breaks up")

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
	local me, ahead, beside = at("A", 0, 0), at("B", 0, PITCH * 0.55 + 12), at("B", PITCH * 0.55, 10) -- just outside the lane, and nearer
	assert(pickTarget(me, cellsOf({ me, ahead, beside })) == ahead, "Field: lane target first")
	assert(pickTarget(me, cellsOf({ me, beside })) == beside, "Field: nearest when the lane is empty")
	assert(pickTarget(me, cellsOf({ me, at("A", 0, 20) })) == nil, "Field: no friendly targets")
	-- Heroes: one in my lane beats the block behind it, until it has its worth of blocks; the grid finds it.
	local hero = { x = 0, z = 10, worth = 1, root = true }
	local hc = Field.grid({ hero }, SIGHT)
	assert(pickTarget(me, cellsOf({ me, ahead }), hc, {}) == hero, "Field: a hero in the lane")
	assert(pickTarget(me, cellsOf({ me, ahead }), hc, { [hero] = 1 }) == ahead, "Field: a hero takes only its worth")
	-- Shooters weigh a hero against a block by strength, and blocks weigh the Swarm's heroes the same way.
	local guns = at("A", 0, 0)
	guns.ranged, guns.members[1].stats = true, { damage = 4, attackCooldown = 1, range = 30 }
	hero.strength = 100
	assert(pickTarget(guns, cellsOf({ ahead }), hc, {}) == hero, "Field: shooters take a hero stronger than the block")
	hero.strength = 10
	assert(pickTarget(guns, cellsOf({ ahead }), hc, {}) == ahead, "Field: shooters take a block stronger than the hero")
	-- A block on the wing: shooters see it from 3 times as far, blades leave it alone, and it shoots the nearest itself.
	local gunner = { damage = 4, attackCooldown = 1, range = 30, ranged = true }
	guns.members[1].stats = gunner
	local swarm = at("B", 0, 100)
	assert(pickTarget(guns, cellsOf({ swarm })) == nil, "Field: on the ground, out of range")
	swarm.flies = true
	assert(pickTarget(guns, cellsOf({ swarm })) == swarm, "Field: in the air, in range")
	swarm.cz = 20
	assert(pickTarget(me, cellsOf({ swarm })) == nil, "Field: out of a blade's reach")
	guns.air = true
	local front, rear = at("B", 0, 10), at("B", 0, 30)
	assert(pickTarget(guns, cellsOf({ rear, front })) == front, "Field: on the wing, they shoot the enemy's front")
	local foe = { faction = "B", stats = { hero = true, hp = 20, damage = 30, attackCooldown = 1 } }
	local lc = Field.grid({ { x = 0, z = 10, bug = foe } }, SIGHT)
	me.hasLive = true
	assert(select(2, pickTarget(me, cellsOf({ me, ahead }), nil, {}, lc)) == foe, "Field: an enemy hero in the lane")
	assert(pickTarget(me, cellsOf({ me, ahead }), nil, { [foe] = 1 }, lc) == ahead, "Field: an enemy hero takes only its worth")
	-- A loose bug: the nearest, though it's in the next cell; and a wide one by its edge, from further off.
	local creep = { faction = "A", x = 39, z = 1, stats = { aggro = 60, speed = 10 } }
	local function foeAt(x: number, girth: number?)
		return { x = x, z = 1, bug = { faction = "B", stats = { girth = girth } } }
	end
	local here, next, wide = foeAt(20), foeAt(45), foeAt(139, 98)
	assert(pickLoose(creep, {}, Field.grid({ here, next }, SIGHT), {}, 0) == next.bug, "Field: a loose bug takes the nearest, next cell or not")
	assert(pickLoose(creep, {}, Field.grid({ here, next, wide }, SIGHT), {}, 98) == wide.bug, "Field: a wide one counts from its edge")
	assert(pickLoose(creep, {}, Field.grid({ foeAt(200) }, SIGHT), {}, 0) == nil, "Field: nothing in reach")
	local halfHurt = { root = { Position = Vector3.new(10, 0, 0) }, hum = { Health = 50, MaxHealth = 100 } }
	assert(Field.heroCover({ halfHurt }, Vector3.zero) == Config.General.heroWorth / 2, "Field: a half-hurt hero covers half")
	assert(Field.heroCover({ halfHurt }, Vector3.new(90, 0, 0)) == 0, "Field: a hero far off covers nothing")
	assert(Field.nearestIn(Field.grid({ hero }, 300), 300, 250, 10) == hero, "hero grid: found from the next cell")
	assert(select(2, Field.nearestIn(Field.grid({ hero }, 300), 300, 900, 10)) == math.huge, "hero grid: none far off")
end

task.spawn(function()
	while true do
		task.wait(THINK)
		Field.think()
	end
end)

return Field
