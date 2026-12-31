--!native
--!optimize 2
-- The band plan's server side (docs/band-plan.md sections 2-4): twice a second, every block's band from its distance
-- to the nearest hero, which members are live bugs (the live cap, shared evenly by heroes, woken and put back at
-- Config.Bands.wakeRate), and the fights of blocks kept as numbers:
--   band 4: block math once a second (melee from the front rank, volleys from shooters),
--   band 5: Lanchester's square law, solved once per fight and queued as an event for when a side reaches its loss limit,
--   band 6: a wing past band 5 for regimentAfter seconds merges into one regiment, which marches and fights
--           regiments by the same law; it splits back into blocks when a hero (or an enemy block) comes near.
-- Blocks themselves live in Bugs.blocks (Bugs.luau); their targets come from their generals (Field.luau).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local Rules = require(ReplicatedStorage.Shared.Rules)
local Traits = require(ReplicatedStorage.Shared.Traits)
local Bugs = require(script.Parent.Bugs)
local Nav = require(script.Parent.Nav)
local Flight = require(script.Parent.Flight)
local Field = require(script.Parent.Field)
local Mounds = require(script.Parent.Mounds)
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

-- Event queue: one heap entry per exact deadline. Concurrent fights have
-- disjoint participants, so equal-time results can be applied together.
local heap, deadlines = {}, {}
local function push(e)
	local batch = deadlines[e.time]
	if batch then
		batch[#batch + 1] = e
		return
	end
	batch = { time = e.time, e }
	deadlines[e.time] = batch
	table.insert(heap, batch)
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
	deadlines[top.time] = nil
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

-- A positive dirty count is a dead prefix in a previously compact block.
-- Any unrelated edit sets dirty=true and supersedes this shortcut.
local function frontLoss(k, count)
	if count > 0 then
		if Bugs.spatial then Bugs.spatial.wake(k) end
		if (k.uniform or k.flagPlan) and not k.hasLive and k.dirty ~= true then
			k.dirty = (k.dirty or 0) + count
		else
			k.dirty = true
		end
	end
end

-- Whose soldiers a block or regiment is made of, or nil.
local function ownerOf(side): any
	local m = side.members[1]
	return if m then m.owner else nil
end

-- `amount` HP of damage on a block's members, front rank first. Live ones are hit as bugs (they die with a puff).
-- owner (optional): who gets the kills (Bugs.credit).
local function deal(k, amount: number, owner: any)
	local killed, bodies = 0, 0 -- (a live one's body is counted when it's cleared away, Bugs.luau)
	local list = k.members
	local lost = if type(k.dirty) == "number" then k.dirty else 0
	-- Sleeping members can inherit full health. Read it once and never
	-- write to any soldier beyond the hit, even when a salvo spans ranks.
	-- Unpromoted Clash soldiers inherit full HP via a metatable. Read
	-- overrides directly, including partial hits and any individual heals.
	if k.lineHP and k.dirty~=true and not k.hasLive then
		local base, bearer = k.lineHP, k.bearer
		for i = lost+1,#list do
			if amount<=0 then break end
			local m = list[i]
			local hp = rawget(m,"hp") or (if m==bearer then k.flagPlan.flagHP else base)
			if hp<=0 then continue end
			if amount<hp then
				m.hp=hp-amount
				break
			end
			m.hp=0
			amount-=hp
			killed+=1
			if owner then Bugs.credit(owner, m, hp) end
		end
		frontLoss(k,killed)
		Mounds.fallen(k,killed)
		return
	end
	local active = k.hasLive or k.dirty==true or not (k.uniform or k.flagPlan)
	for i = lost + 1, #list do
		if amount <= 0 then break end
		local m = list[i]
		local hp = m.hp
		if hp <= 0 then continue end
		if amount < hp then
			m.hp = hp - amount
			break
		end
		m.hp = 0
		amount -= hp
		killed += 1
		if owner then Bugs.credit(owner, m, hp) end
		if active and m.live then m.killed = true else bodies += 1 end
	end
	frontLoss(k, killed)
	Mounds.fallen(k, bodies)
end

-- Per-bug damage a second of `s` against `t`'s armour, ranged ones landing hitShare of their shots.
local function dps(s, t): number
	local d = Rules.damage(s.damage, s.ap, t.light, t.heavy) / s.attackCooldown
	return if s.ranged then d * B.hitShare else d
end

-- Lanchester fights (band 5 blocks, band 6 regiments). Each side: { members, ... }; a fight is solved once, and its
-- event fires when one side reaches its loss limit; leaving the band or the target ends it early, at the time it ends.
-- Bugs.step compacts a clean, sleeping block before clearing dirty. Regiments
-- have no such guarantee. A previous attack this pass can also invalidate it.
local function strength(side)
	local list = side.members
	if not side.hasLive and (side.dirty == false or type(side.dirty) == "number") then
		local lost = side.dirty or 0
		return #list - lost, list[lost + 1]
	end
	local count, first = 0, nil
	for _, m in list do
		if m.hp > 0 then
			count += 1
			first = first or m
		end
	end
	return count, first
end

Blocks.strength = strength

-- Share the exact bisection result for identical matchups within one pass.
-- Numeric keys retain both rates at full precision. No combatants are retained.
local durations = {}
local rates = {}
local function clashRate(side, stats, n, rate)
	if stats.ranged then return rate end
	local front = F.files * (side.files or 1)
	return rate * (math.min(front,n) / n)
end

local function matchup(na, nb, ra, rb, stopA, stopB)
	-- Include both morale limits in the cache for previously damaged formations.
	local cache = durations
	if stopA then
		local key = stopA .. ":" .. stopB
		if not durations[key] then durations[key] = {} end
		cache = durations[key]
	end
	local byB = cache[ra]
	if not byB then
		byB = {}
		cache[ra] = byB
	end
	local counts = byB[rb]
	if not counts then
		counts = {}
		byB[rb] = counts
	end
	local row = counts[na]
	if not row then
		row = {}
		counts[na] = row
	end
	if not row[nb] then
		row[nb] = { duration = Rules.lanchesterHalf(na, nb, ra, rb, LANCHESTER_CAP, stopA, stopB),
			A0 = na, B0 = nb, ra = ra, rb = rb }
	end
	return row[nb]
end

-- Only recycle after the deadline has been removed from the heap.
-- Cancelled fights still have a queue reference until then.
local freeFights = {}
local function startFight(a, b, now: number)
	local na, firstA = strength(a)
	local nb, firstB = strength(b)
	if not firstA or not firstB then
		return
	end
	local sa, sb = firstA.stats, firstB.stats
	-- Stats are shared by unit type and stable during this synchronous pass.
	local row = rates[sa]
	if not row then row = {}; rates[sa] = row end
	local pair = row[sb]
	if not pair then
		pair = {dps(sa, sb) / sb.hp, dps(sb, sa) / sa.hp}
		row[sb] = pair
	end
	local ra, rb = pair[1], pair[2]
	local stopA, stopB
	if a.army and a.army.clash and b.army and b.army.clash then
		stopA = math.floor((a.started or a.start or na)*(1-(a.army.routLoss or Config.Clash.routLoss)))
		stopB = math.floor((b.started or b.start or nb)*(1-(b.army.routLoss or Config.Clash.routLoss)))
		if na <= stopA or nb <= stopB then return end
		ra = clashRate(a,sa,na,ra)
		rb = clashRate(b,sb,nb,rb)
	end
	local model = matchup(na, nb, ra, rb, stopA, stopB)
	local f = freeFights[#freeFights]
	if f then
		freeFights[#freeFights] = nil
		f.a,f.b,f.t0,f.model,f.time,f.done = a,b,now,model,now+model.duration,nil
	else
		f = {a=a,b=b,t0=now,model=model,time=now+model.duration,done=false}
		f.done = nil
	end
	a.fight, b.fight = f, f
	push(f)
end

-- Keep the last n living members. Skip existing casualties without allocating a list.
-- owner (optional): who gets the kills.
local function cutTo(side, n: number, owner: any)
	local keep = math.max(0, math.round(n))
	local list = side.members
	if not side.hasLive and (side.dirty == false or type(side.dirty) == "number") then
		local lost = side.dirty or 0
		for i = lost + 1, #list - keep do
			list[i].hp = 0
			if owner then Bugs.credit(owner, list[i], 1) end
		end
		frontLoss(side, #list - keep - lost)
		Mounds.fallen(side, #list - keep - lost)
		return
	else
		local bodies = 0
		for i = #list, 1, -1 do
			local m = list[i]
			if m.hp > 0 then
				if keep > 0 then
					keep -= 1
				else
					m.hp = 0
					bodies += 1
					if owner then Bugs.credit(owner, m, 1) end
				end
			end
		end
		Mounds.fallen(side, bodies)
	end
	side.dirty = true
	if Bugs.spatial then Bugs.spatial.wake(side) end
end

local function endFight(f, now: number)
	if f.done then
		return
	end
	f.done = true
	-- Only reuse an outcome at the same elapsed time. Fights can end early
	-- when a target moves or a hero approaches.
	local model, elapsed = f.model, math.max(0, (if f.a.army and f.a.army.clash then math.min(now,f.time) else now) - f.t0)
	if model.elapsed ~= elapsed then
		model.A, model.B = Rules.lanchester(model.A0, model.B0, model.ra, model.rb, elapsed)
		model.elapsed = elapsed
	end
	cutTo(f.a, model.A, ownerOf(f.b))
	cutTo(f.b, model.B, ownerOf(f.a))
	if f.a.fight == f then
		f.a.fight = nil
	end
	if f.b.fight == f then
		f.b.fight = nil
	end
	-- A cancelled event may sit in the heap for minutes. Release its participants.
	f.a, f.b, f.model = nil, nil, nil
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

-- A movement tick can intervene between classification and the fight. Keep
-- only blocks close enough to cross the direct-damage / timed-fight boundary.
local boundary = {}
local function wingFiles(army, w: number): { any }
	-- File membership is fixed at deployment. Contents (front, queue,
	-- shooters and regiment) remain live through these references.
	local cache=army.wingIndex
	if not cache or cache.source~=army.files or cache.count~=#army.files then
		cache={source=army.files,count=#army.files,groups={}}
		for _,file in army.files do
			local group=cache.groups[file.wing]
			if not group then group={} cache.groups[file.wing]=group end
			table.insert(group,file)
		end
		army.wingIndex=cache
	end
	return cache.groups[w] or {}
end

-- Only materialize the ordered block list on an actual merge attempt.
local function eligible(files)
	local found=false
	local function accept(k)
		if not k or k.gone or #k.members==0 then return true end
		found=true
		return (k.band or 2)>=6 and not (k.hasLive or k.retreat or k.broken or k.army.sky) -- (sky: a Revelation's dragonflies stay swarms, SkyArmy.luau)
	end
	for _,file in files do
		if not accept(file.front) then return false end
		for _,k in file.queue do if not accept(k) then return false end end
		for _,k in file.shooters do if not accept(k) then return false end end
	end
	return found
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
		id = nextRegimentId, faction = army.faction, army = army, wing = w, files = #files, members = {}, x1 = x1, z1 = z1, x2 = x2, z2 = z2,
		vx = 0, vz = 0, speed = math.huge, start = 0, count = 0, goal = army.wings[w].goal, home = army.wings[w].at,
	}
	for _, k in blocks do
		if army.clash then r.start += k.started end
		for _, m in k.members do
			if m.hp > 0 then
				m.block, m.regiment = nil, r
				m.rank = #r.members + 1
				table.insert(r.members, m)
				r.speed = math.min(r.speed, m.stats.speed * 0.9)
			end
		end
		if Bugs.spatial then Bugs.spatial.wake(k) end
		k.members, k.dirty, k.target = {}, true, nil -- Bugs.step drops the emptied block
	end
	r.count, r.start, r.dirty = #r.members, math.max(r.start,#r.members), false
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
			m.rank = #r.members + 1
			table.insert(r.members, m)
			added += 1
		end
	end
	k.members, k.dirty = {}, true
	r.count += added
	r.start += added
end

-- Bucket once by unit kind. Preserve each survivor's actual HP and identity.
local function split(r)
	if r.fight then endFight(r.fight, os.clock()) end
	local kinds, groups, bearers = {}, {}, {}
	local n = 0
	for _, m in r.members do
		if m.hp <= 0 then continue end
		n += 1
		if BugNet.bears[m.kind] then
			bearers[#bearers+1] = m
		else
			local group = groups[m.kind]
			if not group then
				group = {}
				groups[m.kind] = group
				kinds[#kinds+1] = m.kind
			end
			group[#group+1] = m
		end
	end
	table.sort(kinds)
	local members = table.create(n)
	local nextFlag, flag = F.big // 2, 1
	for _, kind in kinds do
		for _, m in groups[kind] do
			if flag <= #bearers and #members+1 == nextFlag then
				members[#members+1] = bearers[flag]
				flag += 1
				nextFlag += F.big
			end
			members[#members+1] = m
		end
	end
	table.move(bearers,flag,#bearers,#members+1,members)
	local wing = wingFiles(r.army,r.wing)
	for _, file in wing do file.regiment = nil end
	local fx, fz = r.army.fx, r.army.fz
	local size = r.army.blockSize or F.size
	local gap = math.max(r.army.rowDepth or 0, F.lineGap)
	local chunks = math.ceil(n / size)
	local files=math.max(1,#wing)
	for c = 1, chunks do
		local a = (c - 1) % files / math.max(1, files - 1)
		local x = r.x1 + (r.x2 - r.x1) * a - fx * gap * ((c - 1) // files)
		local z = r.z1 + (r.z2 - r.z1) * a - fz * gap * ((c - 1) // files)
		x, z = Nav.free(x, z, Nav.HALF) -- (its line may lie over a wall)
		local k = Bugs.newBlock(r.faction, Vector3.new(x, 0, z), fx, fz)
		for i = (c - 1) * size + 1, math.min(n, c * size) do
			local m = members[i]
			m.regiment = nil
			Bugs.join(k, m)
		end
		k.started, k.ranged = #k.members, k.members[1].stats.ranged == true
		if r.army.clash then
			-- Carry the casualty fraction through a change of simulation band.
			k.started = #k.members * r.start / n
		end
		Field.file(r.army, r.wing, k)
	end
	r.gone = true
end

-- A split appends blocks that must be visible to later queries in this pass.
local function enemyNear(cells, first, faction, x, z)
	local blocks = Bugs.blocks
	local function close(k)
		-- (a miniboss with a regiment of his own to answer for him is no reason to split)
		if k.faction == faction or #k.members == 0 or (k.retinue and k.host.x1 and not k.host.gone) then return false end
		local dx, dz = k.cx - x, k.cz - z
		return dx*dx + dz*dz < 3600
	end
	if Bugs.spatial then
		for _,k in Bugs.spatial.query(x,z,60,{}) do
			if close(k) then return true,1 end
		end
		return false,1
	end
	if not cells then
		for _, k in blocks do
			if close(k) then return true, 1 end
		end
		return false, 1
	end
	for i = first, #blocks do
		local k = blocks[i]
		if #k.members > 0 then
			local key = (k.cx // 60)*100003 + k.cz // 60
			local bucket = cells[key]
			if not bucket then bucket = {}; cells[key] = bucket end
			bucket[#bucket+1] = k
		end
	end
	local center = (x // 60)*100003 + z // 60
	for dx = -1, 1 do
		for dz = -1, 1 do
			local bucket = cells[center + dx*100003 + dz]
			if bucket then
				for _, k in bucket do
					if close(k) then return true, #blocks+1 end
				end
			end
		end
	end
	return false, #blocks+1
end

local function stepRegiments(now: number, farCells)
	local list = {}
	for _, r in Bugs.regiments do
		if not r.gone then
			if r.dirty or not r.army.clash then
				local kept = 0
				for _,m in r.members do
					if m.hp > 0 then
						kept += 1
						r.members[kept],m.rank = m,kept
					end
				end
				for i=kept+1,#r.members do r.members[i]=nil end
				r.count = kept
				r.dirty = false
			end
			if r.count == 0 then
				if r.army.clash then
					r.army.wings[r.wing].broken = nil
					for _,file in r.army.files do
						if file.regiment==r then file.regiment=nil end
					end
				end
				r.gone = true
			end
			if not r.army.clash or r.army.routed then
				for _, m in r.members do
					if m.retreat then -- its army was routed or called back (Field.rout, Director)
						r.routed, r.home = true, m.retreat
						break
					end
				end
			end
		end
		if not r.gone then
			list[#list + 1] = r
		end
	end
	local cells, first = if #list >= 4 then {} else nil, 1
	for _, r in list do
		local cx, cz = (r.x1 + r.x2) / 2, (r.z1 + r.z2) / 2
		-- Match client velocity prediction across uneven planning intervals.
		-- Discard long gaps after a deployment or overnight pause.
		local elapsed = THINK
		if r.army.clash then
			if r.lastMarch and now - r.lastMarch <= 2 * THINK then
				elapsed = math.max(0, now - r.lastMarch)
			end
			r.lastMarch = now
		end
		if r.army.clash and not r.routed and r.count <= r.start * (1-(r.army.routLoss or Config.Clash.routLoss)) then
			r.routed = true
			r.army.wings[r.wing].broken = true
		end
		local _, d = Field.nearestIn(farCells, FAR, cx, cz) -- exact within FAR, and splitAt is inside it
		local blockNear = false
		if not r.routed and d >= B.splitAt then
			blockNear, first = enemyNear(cells, first, r.faction, cx, cz)
		end
		if not r.routed and (d < B.splitAt or blockNear) then
			split(r)
			continue
		end
		if not r.routed and not r.army.clash and r.count < r.start * B.regimentRout then
			r.routed = true -- as Carnage's retreat rule: the wing falls back
		end
		-- Moving: toward home if routed, else the nearest enemy regiment within 400, else its wing's goal.
		local tx, tz = r.goal.X, r.goal.Z
		local foe, foeD = nil, 400
		if r.routed then
			tx, tz = r.home.X, r.home.Z
		elseif not r.army.falls then -- (falling back to another line: MegaArmy.luau)
			for _, o in list do
				if o.faction ~= r.faction and not o.gone and not o.routed then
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
		local dodge = Bugs.shellOrders and Bugs.shellOrders[r]
		if dodge and not r.routed then
			tx,tz,foe = dodge.X,dodge.Z,nil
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
			local speed = r.speed
			if r.army.clash and not r.routed and not dodge then
				speed = r.army.run or speed * math.min(1, r.army.pace or 1)
			end
			local step = math.min(len, speed * elapsed)
			local mx, mz = dx / len * step, dz / len * step
			r.x1, r.z1, r.x2, r.z2 = r.x1 + mx, r.z1 + mz, r.x2 + mx, r.z2 + mz
			if step < len and elapsed > 0 then
				r.vx, r.vz = mx / elapsed, mz / elapsed
			end
		elseif r.routed and not r.army.clash then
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

function Blocks.assignBands(slice)
	-- The hero grid (docs/band-plan.md section 2): a block looks in the 3x3 cells around it, never at every hero.
	-- NEAR cells find any hero within band 4's edge exactly; past that, FAR cells (band 5's leave edge) settle 5 or 6.
	local heroes = Field.heroes(true)
	for _, plr in Players:GetPlayers() do -- a Revelation's defenders stand in Bugs.list, not among the heroes, but they see soldiers too
		local root = plr:GetAttribute("Revelation") == "defend" and plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
		if root and Surfaces.aloft and root.Position.Y >= Bugs.HIGH then
			heroes[#heroes + 1] = { x = root.Position.X, z = root.Position.Z, root = root, worth = 0, strength = 0, i = #heroes + 1 }
		end
	end
	local nearCache, farCache = {}, {}
	local nearCells, farCells = Field.grid(heroes, NEAR), Field.grid(heroes, FAR)

	-- Bands, from each block's front centre to the nearest hero. A hero's own creeps stay live.
	table.clear(boundary)
	local cands, loose, withLive = {}, #Bugs.list, {}
	local edge4, edge5 = B.edges[3], B.edges[4]
	local spatial = Bugs.spatial
	local scan = if spatial then spatial.detail(heroes,FAR,Bugs.list) else Bugs.blocks
	-- The live list is bounded. Counting here avoids reading every soldier
	-- in dirty formations on deployment and after mass casualties.
	if spatial then
		for _,m in Bugs.list do
			if m.live and m.block and not m.block.gone then loose -= 1 end
		end
	end
	-- Resume only between complete blocks. The scheduler finishes the scan
	-- before the next movement step so every lookup uses the same positions.
	-- The first slice also pays for the region query. Leave small scans intact.
	local stop = #scan
	if slice and slice.parts > 1 and #scan > 1024 then
		stop = math.ceil(#scan / (slice.parts + 1))
	end
	for i, k in scan do
		if i > stop then
			coroutine.yield()
			stop = i - 1 + math.ceil((#scan - i + 1) / slice.parts)
		end
		if k.gone then continue end
		if k.hasLive and not k.owned then
			withLive[#withLive + 1] = k
		end
		if #k.members == 0 then continue end
		local h, d
		if spatial and not spatial.coverage[k.region] then
			-- No hero can reach this region even at the outer leave edge.
			-- Live and owned blocks still need the normal wake/sleep pass.
			if not k.hasLive and not k.owned then
				k.heroD, k.nearHero, k.band = math.huge, 1, 6
				continue
			end
			d = math.huge
		else
			-- The coarse query prunes dense neighborhoods too. Equal-distance heroes
			-- can have a different traversal order in the fine grid.
			local tied
			h, d, tied = Field.nearestIn(farCells, FAR, k.cx, k.cz, farCache)
			if tied and d <= NEAR then
				h, d = Field.nearestIn(nearCells, NEAR, k.cx, k.cz, nearCache)
			end
		end
		k.heroD, k.nearHero = d, if h then h.i else 1
		local previous = k.band or 6
		local edge = if previous <= 4 then edge4[2] else NEAR
		if k.owned then
			k.band = 2
		elseif d >= edge then
			k.band = if d < (if previous <= 5 then edge5[2] else edge5[1]) then 5 else 6
		else
			k.band = Blocks.band(d, previous)
		end
		if spatial and (k.band <= 3 or k.hasLive) then spatial.track(k) end
		if spatial and k.sleepClock and k.band < 6 then spatial.wake(k) end
		if not k.owned and math.abs(d - edge) <= (k.speed or 0) * THINK then
			if spatial then spatial.track(k) end
			boundary[#boundary + 1] = {k, previous, k.cx, k.cz}
		end
		if not spatial and (k.hasLive or k.dirty) then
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
	-- A hero's own blocks with nobody to fight come last, so they don't take the cap from the enemies in front of it.
	local function idle(k): boolean
		return k.hasOwner == true and not k.owned and not (k.target or k.foe or k.heroT or k.fighting)
	end
	table.sort(cands, function(a, b)
		local ia, ib = idle(a), idle(b)
		if ia ~= ib then return ib end
		if spatial and a.heroD == b.heroD then return a.gridSerial < b.gridSerial end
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
				if not Bugs.wake(m) then break end
				liveN += 1
				wakes -= 1
			elseif m.sleep then
				m.sleep = nil -- wanted after all
				liveN += 1
			end
		end
	end

	return farCells
end

local pass = 0
function Blocks.think(farCells, splitDeadline)
	-- Read the current block list and targets. Only the hero grid is carried
	-- forward from band assignment, for the regiment split test.
	pass += 1
	local now = os.clock()
	-- Fights of blocks kept as numbers, each block once a second (half of them each pass).
	local combatStart = os.clock()
	for _, entry in boundary do
		local k = entry[1]
		if not k.gone and not k.owned and (entry[3] ~= k.cx or entry[4] ~= k.cz) then
			local h, d = Field.nearestIn(farCells, FAR, k.cx, k.cz)
			k.heroD, k.nearHero = d, if h then h.i else 1
			k.band = Blocks.band(d, entry[2])
		end
	end
	table.clear(boundary)
	table.clear(durations)
	table.clear(rates)
	local parity = pass % 2
	-- Once a full pass has cleared the last contact, wait for the next
	-- target assignment. Timed events and regiment logic still run below.
	local spatial = Bugs.spatial
	local contacts = if not spatial then Bugs.blocks elseif spatial.quiet then {} else spatial.contacts(Bugs.blocks)
	local quiet = true
	local count = #contacts
	local sliced = splitDeadline and spatial and count >= 4096
	-- A sparse roster may be recycled if new targets make it dense mid-pass.
	if sliced and contacts ~= Bugs.blocks then contacts = table.clone(contacts) end
	if sliced then spatial.quiet = true end
	local first = 1
	local quota = if sliced then math.ceil(count / 3) else count
	-- Target selection can run between heartbeats. Use the same opponents
	-- for all three batches, including formations with no current opponent.
	local targets
	if sliced then
		targets = table.create(count)
		for i = quota+1, count do targets[i] = contacts[i].target end
	end
	local function scan()
		local last = math.min(count, first + quota - 1)
		for i = first, last do
			local k = contacts[i]
			local t = if first > 1 then targets[i] else k.target
			if k.broken or #k.members == 0 or not t or t.gone or #t.members == 0 then
				k.fighting = false
				if k.fight then
					endFight(k.fight, now)
				end
				continue
			end
			quiet = false
			local reach = CONTACT
			if k.ranged then
				local stats = k.members[1].stats
				reach = stats.range * Traits.exposed(stats, t.flies) + F.files * F.spacing / 2
				if k.s ~= 0 or t.s ~= 0 then
					reach *= 1 + 0.5 * math.min(1, math.max(0, frontY(k) - frontY(t)) / 20)
				end
			end
			local dx, dz = k.cx - t.cx, k.cz - t.cz
			local fighting = dx * dx + dz * dz <= reach * reach
			k.fighting = fighting
			-- (a miniboss is worth far more than a head: his block never fights by the count, it takes turns)
			local timed = not k.retinue and not t.retinue and not k.ranged and not t.ranged and k.band >= 5 and (t.band or 2) >= 5
			local fight = k.fight
			if fight then
				if not fighting or not timed or t.broken or (fight.a == k and fight.b ~= t) then
					endFight(fight, now)
				elseif not t.hasLive then
					-- An existing timed fight needs no new attack until its event fires.
					continue
				end
			end
			if not fighting or k.hasLive or parity ~= k.id % 2 then continue end
			if timed and not t.hasLive and not t.broken then
				if not k.fight and not t.fight then
					startFight(k, t, now)
				end
			else
				local lead = k.boss or k.members[1]
				-- Block math: a second's worth (each block acts every other pass). A whole block of numbers fighting
				-- live bugs, nearer in, deals its damage the same way, onto them as hits.
				local s, ts = lead.stats, (t.boss or t.members[1]).stats
				-- Melee only needs a full front rank; a wire needs one survivor.
				local cap = if k.retinue or onWire(k) then 1 elseif k.ranged then #k.members else F.files
				local n = math.min(cap, #k.members)
				if type(k.dirty) == "number" then
					n = math.min(cap, #k.members - k.dirty)
				elseif k.dirty ~= false then
					n = 0
					for _, m in k.members do
						if m.hp > 0 then
							n += 1
							if n == cap then break end
						end
					end
				end
				if k.ranged then
					Flight.volley(k,t,s,Rules.volley(n,s.damage,s.attackCooldown,B.hitShare)*THINK*2,deal,F.files,F.spacing,ownerOf(k))
					table.insert(Bugs.volleys, { from = k.id, at = t.id, shells = math.min(n, 12), kind = lead.kind, x = k.cx, z = k.cz })
				else
					deal(t, Rules.blockMelee(n, s.damage, s.ap, ts.light, ts.heavy, s.attackCooldown, (lead.dmgMul or 1) - 1) * THINK * 2, ownerOf(k))
				end
			end
		end
		first = last + 1
		if _G.profAdd then _G.profAdd("Blocks.contact", os.clock() - combatStart) end
		-- A new target can arrive between batches. Preserve any wake
		-- signalled by the target worker while scanning an empty front.
		if spatial and last == count then spatial.quiet = quiet and (not sliced or spatial.quiet) end
	end

	local function finish()
		local resolveStart = os.clock()
		while #heap > 0 and heap[1].time <= now do
			local batch = pop()
			for i = 1, #batch do
				endFight(batch[i], batch.time)
				if #freeFights < 8192 then freeFights[#freeFights+1] = batch[i] end
			end
		end

		if _G.profAdd then
			_G.profAdd("Blocks.casualties", os.clock() - resolveStart)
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
				if not eligible(files) then
					wing.farSince = nil
				elseif not wing.farSince then
					wing.farSince = now
				elseif now - wing.farSince >= B.regimentAfter then
					merge(army, w, files, wingBlocks(files))
					wing.farSince = nil
				end
			end
		end
		stepRegiments(now, farCells)
	end
	-- Keep the same simulation timestamp and creation order across batches.
	local function advanceContact()
		if first > 1 then combatStart = os.clock() end
		scan()
		if first <= count then return advanceContact end
		if splitDeadline and spatial and count >= 1024 and heap[1] and heap[1].time <= now then
			return finish
		end
		finish()
	end
	return advanceContact()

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

-- Spread large Clash scans across idle frames before the half-second deadline.
-- Always separate the two passes. If every frame also moves formations, let
-- each phase run anyway rather than waiting indefinitely for an idle frame.
local elapsed = 0
local prepared = nil
local bandWorker, bandOwner, slice
local function runBands()
	if not bandWorker then return Blocks.assignBands() end
	local ok, grid = coroutine.resume(bandWorker, slice)
	if not ok then error(grid) end
	if coroutine.status(bandWorker) == "dead" then
		bandWorker, slice = nil, nil
		return grid
	end
	return nil
end
local deferred = false
local pendingResolution, resolutionIndex
local function resolvePending(drain)
	local finish, owner = pendingResolution, resolutionIndex
	pendingResolution, resolutionIndex = nil, nil
	if finish and owner == Bugs.spatial then
		repeat
			finish = finish()
		until not finish or not drain
		pendingResolution = finish
		if finish then resolutionIndex = owner end
	end
end
function Blocks.pauseCombat()
	resolvePending(true)
	local now=os.clock()
	for _,k in Bugs.blocks do
		if k.fight then endFight(k.fight,now) end
		k.fighting=false
	end
	for _,regiment in Bugs.regiments do
		if regiment.fight then endFight(regiment.fight,now) end
		regiment.fighting,regiment.vx,regiment.vz=false,0,0
	end
end

function Blocks.advance(dt: number, moving: boolean)
	elapsed += dt
	if pendingResolution then
		resolvePending(moving or elapsed >= THINK / 2)
		-- Leave room for queued snapshots during multi-frame contact scans.
		if elapsed < THINK / 2 then return pendingResolution == nil end
	end
	if bandOwner ~= Bugs.spatial then
		bandWorker, slice, prepared, bandOwner = nil, nil, nil, Bugs.spatial
	end
	if not prepared then
		local split = bandOwner and #Bugs.blocks >= 1024 and dt > 0 and dt < 0.05
		local lead = if split then math.min(5 * dt, 0.085) else math.min(2 * dt, THINK / 2)
		if not bandWorker then
			if elapsed < THINK - lead or (moving and elapsed < THINK - dt) then return end
			if split and not moving then
				bandWorker, slice = coroutine.create(Blocks.assignBands), {}
			end
		end
		if slice then
			slice.parts = if moving or not split then 1 else math.clamp(math.floor((THINK-elapsed)/dt + 0.001),1,5)
		end
		local started = os.clock()
		local slicing = slice ~= nil
		prepared = runBands()
		if _G.profAdd then _G.profAdd("Blocks.bands", os.clock() - started) end
		deferred = elapsed >= THINK
		-- Let bounded network sends share scan frames instead of forcing a
		-- full packet flush onto the movement tick.
		return not slicing
	end
	if elapsed < THINK then return end
	if moving and not deferred then
		deferred = true
		return
	end
	local grid = prepared
	prepared, deferred = nil, false
	elapsed = math.min(elapsed - THINK, THINK / 2)
	if not Bugs.combatPaused then
		pendingResolution = Blocks.think(grid, not moving and dt < 0.05)
		if pendingResolution then resolutionIndex = Bugs.spatial end
	end
	return true
end

return Blocks
