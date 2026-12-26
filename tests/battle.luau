local Bugs = {blocks = {}, list = {}, aloft = function(b) return b.flies end}
local F = {files = 10, spacing = 5, contact = 3}
local Config = {Clash = {heroNear = 25}}
local ALLY, EMPTY, SIGHT, PITCH = "A", {}, 40, 51
local Traits = {exposed = function() return 1.5 end}
local Rules = {edge2 = function(d) return d end}
local heroes = {}
local _G = {}
local function build(old)
	local Field = {heroes = function() return heroes end}
	if old then
		-- BASELINE
	else
		-- CURRENT
	end
	return Field.target
end
local before, after = build(true), build(false)
local melee = {stats = {damage = 2, attackCooldown = 1}}
local shooter = {stats = {damage = 3, attackCooldown = 1, ranged = true, range = 120}}
for i = 0, 14999 do
	local side = if i < 7500 then 1 else -1
	local ranged = i % 5 == 0
	table.insert(Bugs.blocks, {
		id = i + 1, faction = if side == 1 then ALLY else "Enemy",
		cx = (i % 100 - 50) * PITCH, cz = -side * (150 + (i % 7500 // 100) * 12),
		fx = 0, fz = side, ranged = ranged, flies = i % 17 == 0, s = 0,
		members = table.create(20, if ranged then shooter else melee),
	})
end
local results = {}
local function compare(name)
	before()
	local expected = {}
	for i, k in Bugs.blocks do
		expected[i] = {k.target, k.heroT, k.foe, k.pri}
	end
	local function check()
		for i, k in Bugs.blocks do
			local e = expected[i]
			assert(e[1] == k.target and e[2] == k.heroT and e[3] == k.foe and e[4] == k.pri, name .. i)
		end
	end
	local function median(list)
		table.sort(list)
		return list[3]
	end
	local peaks, totals, counts, sync = {}, {}, {}, {}
	for run = 1, 5 do
		local single = coroutine.create(after)
		local start = os.clock()
		assert(coroutine.resume(single))
		assert(coroutine.status(single) == "dead")
		sync[run] = (os.clock() - start) * 1000
		check()
		for _, k in Bugs.blocks do
			k.target, k.heroT, k.foe, k.pri = nil, nil, nil, nil
		end
		local peak, total, count = 0, 0, 0
		local worker = coroutine.create(function() after(coroutine.yield) end)
		repeat
			local t = os.clock()
			assert(coroutine.resume(worker))
			local ms = (os.clock() - t) * 1000
			peak, total, count = math.max(peak, ms), total + ms, count + 1
		until coroutine.status(worker) == "dead"
		check()
		peaks[run], totals[run], counts[run] = peak, total, count
	end
	table.insert(results, string.format("%s sync %.2f ms, peak %.2f ms, total %.2f ms, %d slices, worst %.2f ms",
		name, median(sync), median(peaks), median(totals), median(counts), peaks[5]))
end
local Index = (function()
-- INDEX
end)()
Bugs.spatial=Index.new(Bugs.blocks)
compare("separated")
for _, k in Bugs.blocks do k.cz += k.fz * 165; Bugs.spatial.update(k) end
heroes[1] = {x = -80, z = 350, strength = 90, root = {Parent = true}, worth = 3}
Bugs.list[1] = {x = 55, z = -360, hp = 10, live = true, faction = "Enemy", stats = {static = true, priority = true}}
compare("contact")

-- Simulate casualties, a departing hero and a new retreat order during a pass.
local last = Bugs.blocks[#Bugs.blocks]
local changed = false
after(function()
	changed = true
	Bugs.list[1].hp = 0
	heroes[1].root.Parent = nil
	last.retreat = true
	Bugs.blocks[#Bugs.blocks - 1].gone = true
end)
assert(changed and not last.target and not last.foe and not last.heroT)
for i = 14000, 14998 do
	local k = Bugs.blocks[i]
	assert(not k.heroT and not k.foe and not (k.target and k.target.gone))
end

Bugs.buckets = {[0]={},{},{},{},{}}
for _, k in Bugs.blocks do table.insert(Bugs.buckets[k.id%5], k) end
-- Saturate all buckets with moving blocks. Every block must reach the client.
local unchanged, nearOnly = {}, {}
local dueBlocks, st, seen = {}, {blocks = {}, cursors = {}}, {}
local BLOCKS_PER_TICK, BLOCK_NEAR = 300, 100
local players, sentTo, captured = {1}, {[1]=st}, {}
local fx, fz = 0, 0
for now = 1, 50 do
	local bucket = now % 5
	local p, brecs = {blocks = {}, moved = {}, ontoB = {}}, {}
	local function blockRecord(k) return {id = k.id, qvx = now, facing = 0} end
	-- BUCKET
	-- SEND
	assert(#p.blocks + #p.moved == BLOCKS_PER_TICK)
	for _, r in p.blocks do
		assert(not seen[r.id])
		seen[r.id] = true
	end
end
for i = 1, 15000 do assert(seen[i]) end
return table.concat(results, ", ") .. " | targets match, all 15000 blocks sent"
