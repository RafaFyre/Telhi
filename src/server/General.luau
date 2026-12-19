-- The stash's General: an allied bug that holds the stash and, once a second, deploys its creeps like a strategy-game
-- AI. Its creeps form blocks of Config.Field.size by the stash (Bugs.newBlock). Each think it lists jobs (enemy groups
-- closing on the stash, heroes in trouble), ranks them by urgency, sends the nearest free blocks to each in proportion
-- to the danger, side by side facing the threat, and rings the stash with the blocks left, facing out.
-- Kept cheap for big matches: one pass over the bugs feeds two count grids, heroes read 9 grid cells instead of
-- scanning every enemy, at most MAX_JOBS jobs are staffed, and a quiet field with no new creeps costs no reassignment.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local Bugs = require(script.Parent.Bugs)
local Field = require(script.Parent.Field)
local Tactics = require(script.Parent.Tactics)
local Keywords = require(ReplicatedStorage.Shared.Keywords)

local G = Config.General
local F = Config.Field
local ALLY = Config.AllyFaction
local CLUSTER = 30 -- studs per cell when grouping threats
local NEAR = 8 -- studs per cell of the crowd grid; a hero's 3x3 cells (about 8-16 studs around) count as "near"
local MAX_JOBS = 8

local General = {}
General.owner = { Name = "General" } -- owns the General's creeps; no Character, so they never "follow" it
local bug = nil

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function key(x: number, z: number, size: number): number
	return (x // size) * 100003 + z // size
end

-- Sends a block to stand at pos facing along unit (fx, fz).
local function send(k, pos: Vector3, fx: number, fz: number)
	k.tx, k.tz, k.fx, k.fz = pos.X, pos.Z, fx, fz
end

-- Keeps the General itself alive at the stash. Called on every allied creep wave.
function General.ensure()
	if bug and bug.hp > 0 then
		return
	end
	local stash = Bugs.stash :: any
	local post = stash.pos + Vector3.new(0, 0, stash.radius + 4)
	if not workspace:FindFirstChild("GeneralPlatform") then
		local dais = Instance.new("Part")
		dais.Name = "GeneralPlatform"
		dais.Anchored = true
		dais.Size = Vector3.new(6, G.platform, 6)
		dais.Position = Vector3.new(post.X, G.platform / 2, post.Z)
		dais.Color = G.flag
		dais.Material = Enum.Material.Slate
		dais.Parent = workspace
	end
	bug = Bugs.spawn(ALLY, G, post, nil, nil, post)
	bug.exact = true
	bug.y += G.platform -- Bugs.step keeps every bug at its own y
end

-- Hero HP a few seconds back, to see who is losing health fast. Weak keys: dead heroes' humanoids drop out.
local history = setmetatable({}, { __mode = "k" }) :: { [Humanoid]: { number } }
local HISTORY = 3 -- seconds (one sample per think)
local quietCount = -1 -- blocks last guarding with nothing to do; same count and still quiet = nothing to redo
local lastObjective = nil -- a new objective (or none) is something to redo too: shields go to its alley (Tactics)
-- The blocks its newest creeps gather in, by the stash, one per kind (Tactics sends shields and shooters apart).
local forming = {} :: { [string]: any }
local blocks = {} -- its blocks that have taken the field

local function kindOf(b): string
	if Keywords.has(b.stats, "Armored") or Keywords.has(b.stats, "Heavily Armored") then
		return "shield"
	end
	return if b.stats.ranged then "ranged" else "melee"
end

function General.think()
	local stash = Bugs.stash
	if not stash then
		return
	end
	local home = Bugs.home or stash -- the fortress and the stash together, on a map with one
	local threatR2 = G.threatRadius * G.threatRadius

	-- One pass: the General's creeps, a crowd grid of every enemy, and threat clusters near the stash.
	local creeps, crowd, cells = {}, {}, {}
	for _, b in Bugs.all() do -- numbers too: a block past the live cap still threatens the stash
		if b.hp <= 0 then
			continue
		end
		if b.owner == General.owner then
			table.insert(creeps, b)
		elseif b.faction ~= ALLY and not b.stats.static then
			local px, pz = b.x, b.z -- what posOf gives a live bug on the ground, without the Vector3
			if not (b.live and b.s == 0) then
				local p = Bugs.posOf(b)
				px, pz = p.X, p.Z
			end
			local k = key(px, pz, NEAR)
			crowd[k] = (crowd[k] or 0) + 1
			local dx, dz = px - home.pos.X, pz - home.pos.Z
			local d2 = dx * dx + dz * dz
			if d2 < threatR2 then
				-- Tough bugs weigh more; bugs that go straight for the stash double.
				local w = math.max(1, b.stats.hp / 25) * (if b.stats.stashOnly then 2 else 1)
				local ck = key(px, pz, CLUSTER)
				local c = cells[ck]
				if not c then
					c = { x = 0, z = 0, n = 0, weight = 0, d2 = 0 }
					cells[ck] = c
				end
				c.x += px
				c.z += pz
				c.n += 1
				c.weight += w
				c.d2 += d2
			end
		end
	end
	-- New creeps fall in by the stash; the block takes the field once full, or after formTime with whoever came.
	local now = os.clock()
	for _, c in creeps do
		-- (one off a turtle is still on its way: Turtles.luau; a Baby War Turtle fights alone: WarTurtle.luau)
		if not c.block and not c.running and not c.stats.girth then
			local kind = kindOf(c)
			forming[kind] = forming[kind] or Bugs.newBlock(ALLY, stash.pos - Vector3.new(0, 0, stash.radius + 10), 0, -1, true)
			Bugs.join(forming[kind], c)
		end
	end
	for kind, k in forming do
		if #k.members >= F.size or (#k.members > 0 and now - k.since > F.formTime) then
			k.forming, k.started = nil, #k.members
			k.ranged, k.shield = kind == "ranged", kind == "shield"
			table.insert(blocks, k)
			forming[kind] = Bugs.newBlock(ALLY, Vector3.new(k.cx, 0, k.cz), 0, -1, true)
		elseif #k.members == 0 then
			k.since = now
		end
	end
	local live = {}
	for _, k in blocks do
		if not k.gone and #k.members > 0 then
			table.insert(live, k)
		end
	end
	blocks = live
	if #blocks == 0 then
		return
	end

	local jobs = {} -- { pos, need, urgency }

	-- Threats: closer groups are more urgent. Creeps meet them on the stash side, fewer where a hero already stands.
	local heroes = Bugs.heroes()
	for _, c in cells do
		local center = Vector3.new(c.x / c.n, 0, c.z / c.n)
		local weight = c.weight - Field.heroCover(heroes, center)
		if weight <= 0 then
			continue -- the heroes there have it in hand
		end
		local d = math.sqrt(c.d2 / c.n)
		local toStash = home.pos - center
		local pos = if toStash.Magnitude > 10 then center + toStash.Unit * 8 else center
		table.insert(jobs, { pos = pos, need = math.ceil(weight * 1.2), urgency = weight * (1 + 2 * (1 - d / G.threatRadius)) })
	end

	-- Heroes in need: losing HP fast, surrounded, or low and in a fight.
	for _, h in heroes do
		if h.mode == "ProvingGrounds" or not h.hum then
			continue
		end
		local hp, max = h.hum.Health, h.hum.MaxHealth
		local log = history[h.hum] or {}
		history[h.hum] = log
		table.insert(log, hp)
		if #log > HISTORY + 1 then
			table.remove(log, 1)
		end
		local rate = math.max(0, (log[1] - hp) / max / math.max(1, #log - 1))
		local pos = flat(h.root.Position)
		local near = 0
		for dx = -1, 1 do
			for dz = -1, 1 do
				near += crowd[key(pos.X + dx * NEAR, pos.Z + dz * NEAR, NEAR)] or 0
			end
		end
		local frac = hp / max
		if rate >= G.hurtRate or near >= G.surrounded or (frac < 0.4 and near > 0) then
			local urgency = 2 * (rate * 30 + near * 0.6 + (if frac < 0.4 then 4 else 0))
			table.insert(jobs, { pos = pos, need = 4 + math.ceil(near * 1.5), urgency = urgency })
		end
	end

	if #jobs == 0 and #blocks == quietCount and Bugs.objective == lastObjective then
		Tactics.general(blocks)
		return -- already ringing the stash, no new block to place
	end
	quietCount = if #jobs == 0 then #blocks else -1
	lastObjective = Bugs.objective

	-- Most urgent first; each takes its nearest free blocks (distances worked out once per job, not per comparison),
	-- side by side across the threat's line, facing it.
	table.sort(jobs, function(a, b)
		return a.urgency > b.urgency
	end)
	local free = table.clone(blocks)
	for j = 1, math.min(#jobs, MAX_JOBS) do
		if #free == 0 then
			break
		end
		local job = jobs[j]
		local take = math.min(math.ceil(job.need / F.size), #free)
		if take < #free then
			local dist = {}
			for _, k in free do
				local dx, dz = k.cx - job.pos.X, k.cz - job.pos.Z
				dist[k] = dx * dx + dz * dz
			end
			table.sort(free, function(a, b)
				return dist[a] < dist[b]
			end)
		end
		local out = flat(job.pos - home.pos)
		local f = if out.Magnitude > 1 then out.Unit else Vector3.new(0, 0, -1)
		for k = 1, take do
			local right = (k - (take + 1) / 2) * Field.PITCH
			free[k].guard = false
			send(free[k], job.pos + Vector3.new(-f.Z * right, 0, f.X * right), f.X, f.Z)
		end
		free = table.move(free, take + 1, #free, 1, {})
	end

	-- The blocks left ring the base, facing out, in a ring wide enough to stand them side by side and outside its walls.
	local r = math.max(home.radius + 10, stash.radius + 10 + #free * Field.PITCH / (2 * math.pi))
	for k, blk in free do
		local a = (k - 1) / #free * 2 * math.pi
		local fx, fz = math.cos(a), math.sin(a)
		blk.guard = true -- it may man the ramparts (Tactics)
		send(blk, home.pos + Vector3.new(fx * r, 0, fz * r), fx, fz)
	end
	Tactics.general(blocks) -- shooters onto roofs near their posts, shields to the objective's alley
end

task.spawn(function()
	task.wait(0.35) -- off Field's and Wing's beat, so the three don't all think in one frame
	while true do
		task.wait(1)
		General.think()
	end
end)

return General
