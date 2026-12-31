-- AI blocks consolidate into larger formations. A king's blocks fill each other up to full ones (Mass.fill), each still
-- ordered on its own.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)

local F = Config.Field
local SIZES = { F.big, F.huge } -- troops that make a unit of tier 2 and 3; tier 1 is a block on its own
local COL = F.files * F.spacing -- one block's width in a unit, and its depth
local ROW = F.size / F.files * F.spacing
local TURN = math.cos(math.rad(30)) -- a unit keeps its facing until it's asked to turn further than this

local Mass = {}

-- Merges units ({ tier, n (troops), x, z, order? }) where enough of a tier stand within F.join of one of them: join(into,
-- from) moves the troops over. One worn below half its tier's size drops a tier, so it's gathered up again. Units under a
-- player's order stay as they are. Returns the units left.
function Mass.gather(units, join: (any, any) -> ())
	for _, u in units do
		while u.tier > 1 and u.n < SIZES[u.tier - 1] / 2 do
			u.tier -= 1
		end
	end
	local merged = {}
	for tier, size in SIZES do
		for i, seed in units do
			if merged[seed] or seed.tier ~= tier or seed.order then
				continue
			end
			local set, n = {}, seed.n
			for j = i + 1, #units do
				if n >= size then
					break
				end
				local o = units[j]
				if not merged[o] and o.tier == tier and not o.order and (o.x - seed.x) ^ 2 + (o.z - seed.z) ^ 2 < F.join * F.join then
					table.insert(set, o)
					n += o.n
				end
			end
			if n >= size then
				for _, o in set do
					merged[o] = true
					join(seed, o)
				end
				seed.tier, seed.n = tier + 1, n
			end
		end
	end
	local left = {}
	for _, u in units do
		if not merged[u] then
			table.insert(left, u)
		end
	end
	return left
end

local function alive(k): boolean
	return not k.gone and #k.members > 0
end

-- Which rank a block takes in a big one, by its line (Traits), from the front.
local RANK = { shield = 1, heavy = 2, shock = 3, melee = 4, flank = 5, ranged = 6, sniper = 7, bomber = 8 }
local function kindRank(k): number
	return RANK[k.line or (if k.ranged then "ranged" else "melee")]
end

-- Worn blocks of a kind become one where they fit (the troops behind join the one in front).
local function refill(blocks)
	local last = {}
	for _, k in blocks do
		if alive(k) then
			local rank = kindRank(k)
			local to = last[rank]
			if to and #to.members + #k.members <= F.size then
				local members = k.members
				k.members, k.dirty = {}, true -- Bugs.step drops the emptied block
				for _, m in members do
					if m.hp > 0 then
						Mass.move(to, m)
					end
				end
				to.started = math.max(to.started, #to.members)
			else
				last[rank] = k
			end
		end
	end
end

-- Partial blocks of a kind within F.join of each other fill up to F.size, the fullest from the smallest. Blocks under a
-- player's order, still forming or in retreat are left alone, as are Clash's (their members share templates) and those a player took command of.
function Mass.fill(blocks)
	local list = {}
	for _, k in blocks do
		if alive(k) and #k.members < F.size and not k.forming and not k.retreat and not (k.unit and k.unit.order)
			and not (k.army and k.army.clash) and not k.taken then
			table.insert(list, k)
		end
	end
	table.sort(list, function(a, b)
		return if #a.members ~= #b.members then #a.members > #b.members else a.id < b.id
	end)
	for i, to in list do
		for j = #list, i + 1, -1 do
			local from = list[j]
			local n = math.min(F.size - #to.members, #from.members)
			if n > 0 and #to.members > 0 and kindRank(from) == kindRank(to) and (from.cx - to.cx) ^ 2 + (from.cz - to.cz) ^ 2 < F.join * F.join then
				for _ = 1, n do
					Mass.move(to, table.remove(from.members))
				end
				from.dirty = true -- Bugs.step drops it once emptied
				from.started = math.max(from.started - n, #from.members)
				to.started = math.max(to.started, #to.members)
				if from.unit then
					from.unit.total = nil -- its card counts afresh: those who moved aren't losses
				end
			end
		end
	end
end

-- Takes the fallen blocks out: those behind step up, and the last block fills the hole left at the back.
local function closeUp(blocks, across: number)
	local i = 1
	while i <= #blocks do
		if alive(blocks[i]) then
			i += 1
		else
			local hole = i
			while hole + across <= #blocks do
				blocks[hole] = blocks[hole + across]
				hole += across
			end
			local last = table.remove(blocks)
			if hole <= #blocks then
				blocks[hole] = last
			end
		end
	end
end

local function usual(n: number): number -- blocks across: 10 stand 2 wide and 5 deep, 100 stand 5 wide and 20 deep
	return math.ceil(math.sqrt(n) / 2)
end

local BIG_ROWS = math.max(1, F.huge / F.size / 2) -- two columns per 2,000-troop formation
-- The rows at the middles of the big blocks that `rows` rows of blocks make, from the front.
function Mass.middles(rows: number): { number }
	local n = math.max(1, rows // BIG_ROWS)
	local out = {}
	for i = 1, n do
		out[i] = math.ceil((i - 0.5) / n * rows)
	end
	return out
end

function Mass.bears(k): boolean
	return k.bearer ~= nil and k.bearer.hp > 0
end

-- Flagbearers to the centres of their big blocks: the blocks they're in trade places with those there.
function Mass.centre(blocks, across: number)
	local bearing = {}
	for _, k in blocks do
		if Mass.bears(k) then
			table.insert(bearing, k)
		end
	end
	if #bearing == 0 then
		return
	end
	local centres, free = {}, {}
	for _, row in Mass.middles(math.ceil(#blocks / across)) do
		for col = 1, across, 2 do
			local i = (row - 1) * across + col
			if i <= #blocks then
				centres[i] = true
				if not Mass.bears(blocks[i]) then
					table.insert(free, i)
				end
			end
		end
	end
	for _, k in bearing do
		local i = table.find(blocks, k) :: number
		if not centres[i] and #free > 0 then
			local to = table.remove(free, 1) :: number
			blocks[i], blocks[to] = blocks[to], k
			i = to
		end
		Mass.seat(k, (i - 1) % across + 1, across)
	end
end

local nextId = 0
-- The units of an army's living blocks, each block on its own to begin with, consolidated. A unit: { id, tier, blocks
-- (front rank first), across, n, x, z (its middle), fx, fz (as last placed), order? }; every block keeps its `unit`.
function Mass.units(blocks, independent: boolean?): { any }
	local units, seen = {}, {}
	for _, k in blocks do
		local u = k.unit
		if not u then
			nextId += 1
			u = { id = nextId, tier = 1, blocks = { k }, across = 1 }
			k.unit = u
		end
		if not seen[u] then
			seen[u] = true
			refill(u.blocks)
			closeUp(u.blocks, u.across)
			if #u.blocks > 0 then
				u.n, u.x, u.z = 0, 0, 0
				for _, b in u.blocks do
					u.n += #b.members
					u.x += b.cx / #u.blocks
					u.z += b.cz / #u.blocks
				end
				table.insert(units, u)
			end
		end
	end
	if independent then return units end
	local grown = {}
	units = Mass.gather(units, function(into, from)
		grown[into], grown[from] = true, nil
		for _, k in from.blocks do
			k.unit = into
			table.insert(into.blocks, k)
		end
	end)
	for u in grown do
		refill(u.blocks)
		closeUp(u.blocks, 1)
		table.sort(u.blocks, function(a, b)
			local ra, rb = kindRank(a), kindRank(b)
			return if ra ~= rb then ra < rb else a.id < b.id
		end)
		u.across = usual(#u.blocks)
	end
	for _, u in units do
		Mass.centre(u.blocks, u.across)
	end
	return units
end

function Mass.width(u): number
	return math.min(u.across, #u.blocks) * COL
end

function Mass.depth(u): number
	return math.ceil(#u.blocks / u.across) * ROW
end

-- Sends a unit to stand with its front rank centred on `at`, facing along unit (fx, fz).
function Mass.place(u, at: Vector3, fx: number, fz: number)
	if #u.blocks > 1 and u.fx and fx * u.fx + fz * u.fz > TURN then
		fx, fz = u.fx, u.fz -- a deep block doesn't wheel for every small shift of the enemy
	end
	u.fx, u.fz = fx, fz
	local across = math.min(u.across, #u.blocks)
	local over = 0
	for n, k in u.blocks do
		local i = n
		if k.air then -- shooters on the wing (Bugs.step): over its front ranks, not behind with the rest
			over += 1
			i = over
		end
		local right, back = ((i - 1) % u.across - (across - 1) / 2) * COL, (i - 1) // u.across * ROW
		k.tx, k.tz, k.fx, k.fz = at.X - fz * right - fx * back, at.Z + fx * right - fz * back, fx, fz
	end
end

-- Units side by side on a front centred on `at`, facing (fx, fz), up to `wide` blocks to a row (ten blocks' width by default). Blocks of shooters on
-- the wing take no room in it: they go over the others, those that fight hand to hand if there are any.
function Mass.line(list, at: Vector3, fx: number, fz: number, wide: number?)
	local air, ground, melee = {}, {}, {}
	for _, u in list do
		local k = u.blocks[1]
		table.insert(if k.air then air else ground, u)
		if not k.ranged then
			table.insert(melee, u)
		end
	end
	if #ground == 0 then
		air, ground = {}, list
	end
	list = ground
	local most = if wide then wide * (COL + F.gap) else 10 * COL
	local i, back = 1, 0
	while i <= #list do
		local j, width, depth = i, 0, 0
		while list[j] and (j == i or width + Mass.width(list[j]) <= most) do
			width += Mass.width(list[j]) + F.gap
			depth = math.max(depth, Mass.depth(list[j]))
			j += 1
		end
		local x = -width / 2
		for n = i, j - 1 do
			local w = Mass.width(list[n]) + F.gap
			local right = x + w / 2
			Mass.place(list[n], at + Vector3.new(-fz * right - fx * back, 0, fx * right - fz * back), fx, fz)
			x += w
		end
		back += depth + F.lineGap
		i = j
	end
	local under = if #melee > 0 then melee else ground
	for n, u in air do
		local k = under[(n - 1) % #under + 1].blocks[1]
		Mass.place(u, Vector3.new(k.tx, at.Y, k.tz), fx, fz)
	end
end

-- Units in a ring round `at`, facing out, wide enough to stand side by side and to keep their rear ranks `clear` of it.
function Mass.ring(list, at: Vector3, clear: number)
	local round, deep = 0, 0
	for _, u in list do
		round += Mass.width(u) + F.gap
		deep = math.max(deep, Mass.depth(u))
	end
	local r, done = clear + math.max(round / (2 * math.pi), deep - ROW), 0
	for _, u in list do
		local w = Mass.width(u) + F.gap
		local a = (done + w / 2) / round * 2 * math.pi
		done += w
		Mass.place(u, at + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r), math.cos(a), math.sin(a))
	end
end

-- A general sends the units led by shocktroops first, and by snipers last: their distance, squared, counts this many times.
local EAGER = { shock = 0.25, sniper = 4 }

-- Takes the units of `free` nearest `at` until they number `need` troops, out of `free`. One at least, if there is one.
function Mass.take(free, at: Vector3, need: number): { any }
	local dist = {}
	for _, u in free do
		dist[u] = (u.x - at.X) ^ 2 + (u.z - at.Z) ^ 2
		local front = u.blocks and u.blocks[1]
		dist[u] *= front and EAGER[front.line] or 1
	end
	table.sort(free, function(a, b)
		return dist[a] > dist[b] -- nearest last, to take them off the end
	end)
	local out, n = {}, 0
	while #free > 0 and (n < need or #out == 0) do
		local u = table.remove(free)
		n += u.n
		table.insert(out, u)
	end
	return out
end

-- Moves a bug into a block (Bugs.join; a stand-in during the self-check).
function Mass.move(k, m)
	table.insert(k.members, m)
end
-- Says where in its block a flagbearer stands (Bugs.seat; likewise).
function Mass.seat(_k, _col: number, _across: number) end

-- Self-check (runs on server start).
do
	local function block(id: number, n: number, x: number, ranged: boolean?)
		local k = { id = id, members = {}, started = n, cx = x, cz = 0, ranged = ranged }
		for _ = 1, n do
			table.insert(k.members, { hp = 1 })
		end
		return k
	end
	local blocks = {}
	for i = 1, 10 do
		blocks[i] = block(i, F.size, 0, i == 1)
	end
	local own = Mass.units(blocks, true)
	assert(#own == 10 and own[1].n == 200 and own[1] ~= own[2], "Independent player blocks")
	Mass.place(own[1], Vector3.zero, 0, 1)
	assert(blocks[1].tx == 0 and blocks[2].tx == nil, "Order only moves selected block")
	local a, b, c, far, told = block(11, 122, 0), block(12, 49, 0), block(13, 44, 0), block(14, 50, F.join * 2), block(15, 50, 0)
	told.unit = { order = {} }
	Mass.fill({ c, far, told, b, a, block(16, 50, 0, true) })
	assert(#a.members == 200 and #b.members == 15 and #c.members == 0 and #far.members == 50 and #told.members == 50, "Mass: partial blocks fill up to full ones")
	blocks[10].cx = F.join * 2
	assert(#Mass.units(blocks) == 10, "Distant block stays separate")
	blocks[10].cx = 0
	local units = Mass.units(blocks)
	local big = units[1]
	assert(#units == 1 and big.tier == 3 and big.n == F.huge and big.across == 2, "Ten AI blocks form a mass")
	assert(big.blocks[10] == blocks[1], "Mass: shooters at the back")
	Mass.place(big, Vector3.zero, 0, 1)
	assert(big.blocks[1].tx == COL / 2 and big.blocks[2].tx == -COL / 2 and big.blocks[3].tz == -ROW, "Mass: 2 across, edge to edge")
	local third = big.blocks[3]
	big.blocks[1].members = {}
	Mass.units(blocks)
	assert(#big.blocks == 9 and big.blocks[1] == third, "Mass: the block behind steps up")
	local two = { { tier = 2, n = 90, x = 0, z = 0 }, { tier = 1, n = 120, x = 0, z = 0 } }
	two = Mass.gather(two, function() end)
	assert(#two == 1 and two[1].tier == 2 and two[1].n == 210, "Mass: a worn big block is gathered up again")
	two = Mass.gather({ { tier = 1, n = 120, x = 0, z = 0, order = {} }, { tier = 1, n = 120, x = 0, z = 0 } }, function() end)
	assert(#two == 2, "Mass: units under orders aren't merged")
	local ten = {}
	for i = 1, 10 do
		ten[i] = block(i, 20, 0)
	end
	local flag = ten[1]
	flag.bearer = { hp = 1 }
	Mass.centre(ten, 2)
	assert(ten[5] == flag and ten[1].id == 5, "Mass: the flag in the middle row of a big block")
	local sword, wing = block(1, 20, 0), block(2, 20, 0, true)
	wing.air = true
	Mass.line({ { blocks = { wing }, across = 1 }, { blocks = { sword }, across = 1 } }, Vector3.new(7, 0, 9), 0, 1)
	assert(sword.tx == 7 and sword.tz == 9 and wing.tx == 7 and wing.tz == 9, "Mass: shooters on the wing over the melee")
	local rows = Mass.middles(20)
	assert(#rows == 4 and rows[1] == 3 and rows[4] == 18 and Mass.middles(1)[1] == 1, "Mass: a middle to every big block")
	local near = { x = 30, z = 0, n = 20, blocks = { { line = "melee" } } }
	local shock = { x = 50, z = 0, n = 20, blocks = { { line = "shock" } } }
	assert(Mass.take({ shock, near }, Vector3.zero, 20)[1] == shock, "Mass: shocktroops go first")
end

local Bugs = require(script.Parent.Bugs)
Mass.move, Mass.seat = Bugs.join, Bugs.seat

return Mass
