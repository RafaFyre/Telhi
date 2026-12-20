--!native
--!optimize 2
-- The band plan's server side (docs/band-plan.md sections 2-4): twice a second, every block's band from its distance
-- to the nearest hero, which members are live bugs (the live cap, shared evenly by heroes, woken and put back at
-- Config.Bands.wakeRate), and the fights of blocks kept as numbers:
--   band 4: block math once a second (melee from the front rank, volleys from shooters),
--   band 5: Lanchester's square law, solved once per fight and queued as an event for when a side falls to half,
--   band 6: a wing past band 5 for regimentAfter seconds merges into one regiment, which marches and fights
--           regiments by the same law; it splits back into blocks when a hero (or an enemy block) comes near.
-- Blocks themselves live in Bugs.blocks (Bugs.luau); their targets come from their generals (Field.luau).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local Rules = require(ReplicatedStorage.Shared.Rules)
local Traits = require(ReplicatedStorage.Shared.Traits)
local Bugs = require(script.Parent.Bugs)
local Field = require(script.Parent.Field)
local BattleSound = require(script.Parent.BattleSound)
local Surfaces = require(ReplicatedStorage.Shared.Surfaces)
local BugNet = require(ReplicatedStorage.Shared.BugNet)

local B = Config.Bands
local F = Config.Field
local THINK = 0.5
local CONTACT = F.engage + F.contact -- front centres this close: two melee blocks are fighting
local NEAR, FAR = B.edges[3][1], B.edges[4][2] -- hero grid cells: band 4's enter edge, band 5's leave edge
local LANCHESTER_CAP = 600 -- seconds: a fight that won't halve anyone sooner is looked at again then

local Blocks = {}

-- A block's band (2-6) at distance d from the nearest hero, having been in band prev: it moves to a closer band at
-- that band's enter edge, and out only past its leave edge, so nothing flickers at the line.
function Blocks.band(d: number, prev: number): number
	for i, edge in B.edges do
		local band = i + 1
		if d < (if prev <= band then edge[2] else edge[1]) then
			return band
		end
	end
	return 6
end

-- The live cap shared out (section 3): wants[i] members of each candidate { n = alive, hero = nearest hero's index },
-- given nearest first. Each hero gets cap / heroes, nearest members first; what a hero leaves goes to the rest.
function Blocks.share(cands, heroes: number, cap: number): { number }
	local wants, quota = {}, {}
	for h = 1, heroes do
		quota[h] = cap / heroes
	end
	local left = 0
	for i, c in cands do
		local take = math.clamp(math.floor(quota[c.hero] or 0), 0, c.n)
		wants[i] = take
		quota[c.hero] -= take
	end
	for h = 1, heroes do
		left += math.max(0, quota[h])
	end
	for i, c in cands do
		local more = math.min(c.n - wants[i], math.floor(left))
		wants[i] += more
		left -= more
	end
	return wants
end

-- Event queue: a binary heap of { time, ... } by time.
local heap = {}
local function push(e)
	table.insert(heap, e)
	local i = #heap
	while i > 1 do
		local p = i // 2
		if heap[p].time <= heap[i].time then
			break
		end
		heap[p], heap[i] = heap[i], heap[p]
		i = p
	end
end
local function pop()
	local top = heap[1]
	local last = table.remove(heap)
	if #heap > 0 then
		heap[1] = last
		local i = 1
		while true do
			local l, r, s = i * 2, i * 2 + 1, i
			if l <= #heap and heap[l].time < heap[s].time then
				s = l
			end
			if r <= #heap and heap[r].time < heap[s].time then
				s = r
			end
			if s == i then
				break
			end
			heap[s], heap[i] = heap[i], heap[s]
			i = s
		end
	end
	return top
end

local function alive(list): { any }
	local out = {}
	for _, m in list do
		if m.hp > 0 then
			out[#out + 1] = m
		end
	end
	return out
end
local function aliveCount(list): number -- #alive(list), without making the list
	local n = 0
	for _, m in list do
		if m.hp > 0 then
			n += 1
		end
	end
	return n
end

-- `amount` HP of damage on a block's members, front rank first. Live ones are hit as bugs (they die with a puff).
local function deal(k, amount: number)
	for _, m in k.members do
		if amount <= 0 then
			break
		end
		if m.hp > 0 then
			local take = math.min(m.hp, amount)
			m.hp -= take
			amount -= take
			if m.hp <= 0 and m.live then
				m.killed = true
			end
		end
	end
	k.dirty = true
end

-- Per-bug damage a second of `s` against `t`'s armour, ranged ones landing hitShare of their shots.
local function dps(s, t): number
	local d = Rules.damage(s.damage, s.ap, t.light, t.heavy) / s.attackCooldown
	return if s.ranged then d * B.hitShare else d
end

-- Lanchester fights (band 5 blocks, band 6 regiments). Each side: { members, ... }; a fight is solved once, and its
-- event fires when one side falls to half; leaving the band or the target ends it early, at the time it ends.
local function startFight(a, b, now: number)
	local A, Bm = alive(a.members), alive(b.members)
	if #A == 0 or #Bm == 0 then
		return
	end
	local sa, sb = A[1].stats, Bm[1].stats
	local ra, rb = dps(sa, sb) / sb.hp, dps(sb, sa) / sa.hp -- each A takes ra B's a second
	local f = { a = a, b = b, t0 = now, A0 = #A, B0 = #Bm, ra = ra, rb = rb }
	f.time = now + Rules.lanchesterHalf(f.A0, f.B0, ra, rb, LANCHESTER_CAP)
	a.fight, b.fight = f, f
	push(f)
end

-- Members of `side` down to n, the front ones falling first.
-- shortcut: whole members fall; the plan cuts every member's HP in proportion.
local function cutTo(side, n: number)
	local living = alive(side.members)
	for i = 1, #living - math.max(0, math.round(n)) do
		living[i].hp = 0
	end
	side.dirty = true
end

local function endFight(f, now: number)
	if f.done then
		return
	end
	f.done = true
	local A, Bn = Rules.lanchester(f.A0, f.B0, f.ra, f.rb, math.max(0, now - f.t0))
	cutTo(f.a, A)
	cutTo(f.b, Bn)
	if f.a.fight == f then
		f.a.fight = nil
	end
	if f.b.fight == f then
		f.b.fight = nil
	end
end

-- Regiments (band 6).
local nextRegimentId = 0
local function flatDist(ax: number, az: number, bx: number, bz: number): number
	return math.sqrt((ax - bx) ^ 2 + (az - bz) ^ 2)
end

-- A block's front rank's world height (docs/mobility-plan.md section 8: a shooting block's high ground is its drop).
local function frontY(k): number
	if k.s == 0 then
		return Surfaces.ground(k.cx, k.cz)
	end
	return Surfaces.frame(k.s, k.u, k.v, 0).Y
end

local function onWire(k): boolean
	local s = k.s ~= 0 and Surfaces.list[k.s]
	return s and s.kind == Surfaces.WIRE or false
end

local function wingFiles(army, w: number): { any }
	local out = {}
	for _, file in army.files do
		if file.wing == w then
			out[#out + 1] = file
		end
	end
	return out
end

local function wingBlocks(files): { any }
	local out = {}
	local function add(k)
		if k and not k.gone and #k.members > 0 then
			out[#out + 1] = k
		end
	end
	for _, file in files do
		add(file.front)
		for _, k in file.queue do
			add(k)
		end
		for _, k in file.shooters do
			add(k)
		end
	end
	return out
end

local function merge(army, w: number, files, blocks)
	for _, k in blocks do
		for _, m in k.members do
			if m.live then
				return -- not all asleep yet: next pass
			end
		end
	end
	nextRegimentId = nextRegimentId % 65535 + 1 -- shortcut: wraps without checking; 65,535 merges before a repeat
	-- Its front line: from the first file's front to the last's.
	local first, last = files[1], files[#files]
	local function at(file)
		local k = file.front
		if k and not k.gone then
			return k.cx, k.cz
		end
		return file.x, file.z
	end
	local x1, z1 = at(first)
	local x2, z2 = at(last)
	local r = {
		id = nextRegimentId, faction = army.faction, army = army, wing = w, members = {}, x1 = x1, z1 = z1, x2 = x2, z2 = z2,
		vx = 0, vz = 0, speed = math.huge, start = 0, count = 0, goal = army.wings[w].goal, home = army.wings[w].at,
	}
	for _, k in blocks do
		for _, m in k.members do
			if m.hp > 0 then
				m.block, m.regiment = nil, r
				table.insert(r.members, m)
				r.speed = math.min(r.speed, m.stats.speed * 0.9)
			end
		end
		k.members, k.dirty, k.target = {}, true, nil -- Bugs.step drops the emptied block
	end
	r.count, r.start = #r.members, #r.members
	for _, file in files do
		file.regiment, file.front, file.queue, file.shooters = r, nil, {}, {}
	end
	table.insert(Bugs.regiments, r)
end

-- A block released to a merged wing joins its regiment (Field.file).
Field.absorb = function(file, k)
	local r = file.regiment
	local added = 0
	for _, m in k.members do
		if m.hp > 0 and not m.retreat then
			Bugs.sleepNow(m) -- reinforcements spawn live at the muster point
			m.block, m.regiment = nil, r
			table.insert(r.members, m)
			added += 1
		end
	end
	k.members, k.dirty = {}, true
	r.count = aliveCount(r.members)
	r.start += added
end

-- The regiment back into blocks of F.size along its front line, every member at the pool's average HP.
local function split(r)
	if r.fight then
		endFight(r.fight, os.clock())
	end
	local members = alive(r.members)
	local hp, n = 0, #members
	for _, m in members do
		hp += m.hp / m.stats.hp
	end
	local share = if n > 0 then hp / n else 1
	table.sort(members, function(a, b)
		return a.kind < b.kind -- shooters and swords in blocks of their own
	end)
	local bearers = {}
	for i = n, 1, -1 do
		if BugNet.bears[members[i].kind] then
			table.insert(bearers, table.remove(members, i))
		end
	end
	for j, m in bearers do -- and a flagbearer to each big block, not all in one
		table.insert(members, math.min((j - 1) * F.big + F.big // 2, #members + 1), m)
	end
	for _, file in wingFiles(r.army, r.wing) do
		file.regiment = nil
	end
	local fx, fz = r.army.fx, r.army.fz
	local chunks = math.ceil(n / F.size)
	for c = 1, chunks do
		local a = (c - 1) % math.max(1, F.filesPerWing) / math.max(1, F.filesPerWing - 1)
		local x = r.x1 + (r.x2 - r.x1) * a - fx * F.lineGap * ((c - 1) // F.filesPerWing)
		local z = r.z1 + (r.z2 - r.z1) * a - fz * F.lineGap * ((c - 1) // F.filesPerWing)
		local k = Bugs.newBlock(r.faction, Vector3.new(x, 0, z), fx, fz)
		for i = (c - 1) * F.size + 1, math.min(n, c * F.size) do
			local m = members[i]
			m.regiment, m.hp = nil, m.stats.hp * share
			Bugs.join(k, m)
		end
		k.started, k.ranged = #k.members, k.members[1].stats.ranged == true
		Field.file(r.army, r.wing, k)
	end
	r.gone = true
end

local function stepRegiments(now: number, farCells)
	local list = {}
	for _, r in Bugs.regiments do
		if not r.gone then
			r.members = alive(r.members)
			r.count = #r.members
			if r.count == 0 then
				r.gone = true
			end
			for _, m in r.members do
				if m.retreat then -- its army was routed or called back (Field.rout, Director)
					r.routed, r.home = true, m.retreat
					break
				end
			end
		end
		if not r.gone then
			list[#list + 1] = r
		end
	end
	for _, r in list do
		local cx, cz = (r.x1 + r.x2) / 2, (r.z1 + r.z2) / 2
		local _, d = Field.nearestIn(farCells, FAR, cx, cz) -- exact within FAR, and splitAt is inside it
		local blockNear = false
		for _, k in Bugs.blocks do
			if k.faction ~= r.faction and #k.members > 0 and flatDist(k.cx, k.cz, cx, cz) < 60 then
				blockNear = true
				break
			end
		end
		if not r.routed and (d < B.splitAt or blockNear) then
			split(r)
			continue
		end
		if not r.routed and r.count < r.start * B.regimentRout then
			r.routed = true -- as Carnage's retreat rule: the wing falls back
		end
		-- Moving: toward home if routed, else the nearest enemy regiment within 400, else its wing's goal.
		local tx, tz = r.goal.X, r.goal.Z
		local foe, foeD = nil, 400
		if r.routed then
			tx, tz = r.home.X, r.home.Z
		else
			for _, o in list do
				if o.faction ~= r.faction and not o.gone then
					local od = flatDist((o.x1 + o.x2) / 2, (o.z1 + o.z2) / 2, cx, cz)
					if od < foeD then
						foe, foeD = o, od
					end
				end
			end
			if foe then
				tx, tz = (foe.x1 + foe.x2) / 2, (foe.z1 + foe.z2) / 2
			end
		end
		r.fighting = foe ~= nil and foeD < 20
		local dx, dz = tx - cx, tz - cz
		local len = math.sqrt(dx * dx + dz * dz)
		r.vx, r.vz = 0, 0
		if r.fighting then
			if not r.fight and not foe.fight then
				startFight(r, foe, now)
			end
		elseif len > 1 then
			local step = math.min(len, r.speed * THINK)
			local mx, mz = dx / len * step, dz / len * step
			r.x1, r.z1, r.x2, r.z2 = r.x1 + mx, r.z1 + mz, r.x2 + mx, r.z2 + mz
			r.vx, r.vz = mx / THINK, mz / THINK
		elseif r.routed then
			for _, m in r.members do
				m.hp = 0 -- home: off the field
			end
			r.gone = true
		end
		if r.fight and r.fight.done == nil and (r.routed or not r.fighting) then
			endFight(r.fight, now)
		end
	end
	local keep = {}
	for _, r in Bugs.regiments do
		if r.gone then
			if r.fight then
				endFight(r.fight, now)
			end
			table.insert(Bugs.goneRegiments, r.id)
		else
			keep[#keep + 1] = r
		end
	end
	Bugs.regiments = keep
end

local pass = 0
function Blocks.think()
	pass += 1
	local now = os.clock()
	-- The hero grid (docs/band-plan.md section 2): a block looks in the 3x3 cells around it, never at every hero.
	-- NEAR cells find any hero within band 4's edge exactly; past that, FAR cells (band 5's leave edge) settle 5 or 6.
	local heroes = Field.heroes(true)
	local nearCells, farCells = Field.grid(heroes, NEAR), Field.grid(heroes, FAR)

	-- Bands, from each block's front centre to the nearest hero. A hero's own creeps stay live.
	local cands, loose = {}, #Bugs.list
	for _, k in Bugs.blocks do
		local n = #k.members
		if n == 0 then
			continue
		end
		local h, d = Field.nearestIn(nearCells, NEAR, k.cx, k.cz)
		if d > NEAR then
			h, d = Field.nearestIn(farCells, FAR, k.cx, k.cz)
		end
		k.heroD, k.nearHero = d, if h then h.i else 1
		k.band = if k.owned then 2 else Blocks.band(d, k.band or 6)
		if k.hasLive or k.dirty then -- (all numbers otherwise: no need to walk them; a join or wake sets dirty)
			for _, m in k.members do
				if m.live then
					loose -= 1
				end
			end
		end
		if k.band <= 3 and not k.retreat then
			cands[#cands + 1] = k
		end
	end
	table.sort(cands, function(a, b)
		return a.heroD < b.heroD
	end)

	-- Which members are live: the cap shared out, then woken and put back at most wakeRate a second each way.
	local shares = {}
	for i, k in cands do
		shares[i] = { n = aliveCount(k.members), hero = k.nearHero }
	end
	local wants = Blocks.share(shares, math.max(1, #heroes), math.max(0, B.liveCap - loose))
	local want = {}
	for i, k in cands do
		want[k] = if k.owned then #k.members else wants[i]
	end
	local budget = math.ceil(B.wakeRate * THINK)
	local sleeps = budget
	local withLive = {}
	for _, k in Bugs.blocks do
		if k.hasLive and not k.owned then
			withLive[#withLive + 1] = k
		end
	end
	table.sort(withLive, function(a, b)
		return (a.heroD or math.huge) > (b.heroD or math.huge) -- farthest first
	end)
	for _, k in withLive do
		do
			local w = want[k] or 0
			local liveN = 0
			for _, m in k.members do
				if m.live and not m.sleep then
					liveN += 1
				end
			end
			-- Past band 4 nobody sees them as bugs: all back at once, no rate limit.
			local free = k.band >= 5
			for r = #k.members, 1, -1 do
				if liveN <= w or (sleeps <= 0 and not free) then
					break
				end
				local m = k.members[r]
				if m.live and not m.sleep then
					Bugs.sleep(m)
					if m.sleep then
						liveN -= 1
						if not free then
							sleeps -= 1
						end
					end
				end
			end
		end
	end
	local wakes = budget
	for _, k in cands do
		if wakes <= 0 then
			break
		end
		local w = want[k]
		local liveN = 0
		for _, m in k.members do
			if m.live and not m.sleep then
				liveN += 1
			end
		end
		for _, m in k.members do
			if liveN >= w or wakes <= 0 then
				break
			end
			if not m.live and m.hp > 0 then
				Bugs.wake(m)
				liveN += 1
				wakes -= 1
			elseif m.sleep then
				m.sleep = nil -- wanted after all
				liveN += 1
			end
		end
	end

	-- Fights of blocks kept as numbers, each block once a second (half of them each pass).
	for _, k in Bugs.blocks do
		local t = k.target
		if #k.members == 0 or not t or t.gone or #t.members == 0 then
			k.fighting = false
			if k.fight then
				endFight(k.fight, now)
			end
			continue
		end
		local lead = k.members[1]
		local reach = if k.ranged then lead.stats.range * Traits.exposed(lead.stats, t.flies) + F.files * F.spacing / 2 else CONTACT
		if k.ranged and (k.s ~= 0 or t.s ~= 0) then -- shooting down from a roof reaches further, as for bugs (section 6)
			reach *= 1 + 0.5 * math.min(1, math.max(0, frontY(k) - frontY(t)) / 20)
		end
		k.fighting = flatDist(k.cx, k.cz, t.cx, t.cz) <= reach
		if k.fight and (not k.fighting or k.band < 5 or (t.band or 2) < 5 or (k.fight.a == k and k.fight.b ~= t)) then
			endFight(k.fight, now)
		end
		if not k.fighting or k.hasLive or pass % 2 ~= k.id % 2 then
			continue
		end
		if k.band >= 5 and (t.band or 2) >= 5 and not t.hasLive then
			if not k.fight and not t.fight then
				startFight(k, t, now)
			end
		else
			-- Block math: a second's worth (each block acts every other pass). A whole block of numbers fighting
			-- live bugs, nearer in, deals its damage the same way, onto them as hits.
			local s, ts = lead.stats, t.members[1].stats
			local n = aliveCount(k.members)
			if onWire(k) then
				n = math.min(n, 1) -- single file on a wire: only its front member fights (section 8)
			end
			if k.ranged then
				deal(t, Rules.volley(n, s.damage, s.attackCooldown, B.hitShare) * THINK * 2)
				table.insert(Bugs.volleys, { from = k.id, at = t.id, shells = math.min(n, 12), kind = lead.kind, x = k.cx, z = k.cz })
			else
				local front = math.min(n, F.files)
				deal(t, Rules.blockMelee(front, s.damage, s.ap, ts.light, ts.heavy, s.attackCooldown, (lead.dmgMul or 1) - 1) * THINK * 2)
			end
		end
	end
	while #heap > 0 and heap[1].time <= now do
		local f = pop()
		endFight(f, f.time)
	end

	-- Regiments: wings far from every hero for regimentAfter seconds merge; regiments march, fight and split.
	for _, army in Field.armies do
		if army.routed then
			continue
		end
		for w, wing in army.wings do
			local files = wingFiles(army, w)
			if #files == 0 or files[1].regiment then
				wing.farSince = nil
				continue
			end
			local blocks = wingBlocks(files)
			local far = #blocks > 0
			for _, k in blocks do
				if (k.band or 2) < 6 or k.hasLive or k.retreat then
					far = false
					break
				end
			end
			if not far then
				wing.farSince = nil
			elseif not wing.farSince then
				wing.farSince = now
			elseif now - wing.farSince >= B.regimentAfter then
				merge(army, w, files, blocks)
				wing.farSince = nil
			end
		end
	end
	stepRegiments(now, farCells)
	BattleSound.step(now)
end

-- Self-check (runs on server start).
do
	assert(Blocks.band(40, 6) == 2 and Blocks.band(55, 6) == 3 and Blocks.band(55, 2) == 2, "bands: enter at the edge, leave past the margin")
	assert(Blocks.band(135, 3) == 3 and Blocks.band(135, 4) == 4 and Blocks.band(1050, 5) == 5 and Blocks.band(1050, 6) == 6, "band margins")
	assert(Blocks.band(5000, 2) == 6, "far is band 6")
	local w = Blocks.share({ { n = 20, hero = 1 }, { n = 20, hero = 1 }, { n = 20, hero = 2 } }, 2, 40)
	assert(w[1] == 20 and w[2] == 0 and w[3] == 20, "live cap: an even share each")
	w = Blocks.share({ { n = 20, hero = 1 }, { n = 20, hero = 1 }, { n = 5, hero = 2 } }, 2, 40)
	assert(w[1] == 20 and w[2] == 15 and w[3] == 5, "live cap: what one hero leaves goes to the other")
	for _, t in { 5, 1, 4, 2, 3 } do
		push({ time = t })
	end
	local order = {}
	while #heap > 0 do
		table.insert(order, pop().time)
	end
	assert(table.concat(order, ",") == "1,2,3,4,5", "event queue order")
end

task.spawn(function()
	while true do
		task.wait(THINK)
		Blocks.think()
	end
end)

return Blocks
