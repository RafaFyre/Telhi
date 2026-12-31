-- Carnage (Config.Carnage): capture the flags. Two hosts of ready-made blocks fight over five points, some in clumps and some in the open. A point's first
-- taking raises an outpost there, and each one held scores. Each side also has an outpost of its own in a corner, where its heroes come back. Waves march in from off the map as a side wears down; the side that's behind on
-- points gets a lobby beast with its wave.
-- match = { at (the map's middle), startAt, ends (os.clock), points, sides = { ours, theirs }, folder, onEnd }
-- point = { at, flag, hold (1 all ours .. -1 all theirs), owner (1, -1, 0 nobody), ours, theirs (strength there) }
-- side = { faction, who, sign (1 ours, -1 theirs; also which way along z its edge of the map is), edge, score, left, armies (Field armies), coming }
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local Sides = require(ReplicatedStorage.Shared.Sides)
local Surfaces = require(ReplicatedStorage.Shared.Surfaces)
local Traits = require(ReplicatedStorage.Shared.Traits)
local Blocks = require(script.Parent.Blocks)
local Bugs = require(script.Parent.Bugs)
local Clash = require(script.Parent.Clash)
local Field = require(script.Parent.Field)
local Nav = require(script.Parent.Nav)
local Structures = require(script.Parent.Structures)
local Turtles = require(script.Parent.Turtles)
local WarTurtle = require(script.Parent.WarTurtle)

local CAR, F, ALLY = Config.Carnage, Config.Field, Config.AllyFaction
local NEUTRAL = Color3.fromRGB(215, 215, 210)
local POLE = 200 -- studs: over the tallest clumps
local ROW = 60 -- from one row of a wave to the next
local JOIN = 350 -- how near its commander a block falls in with its army: a worn front is relieved from no further away
local PER_FRAME = 5 -- blocks raised a frame

local Carnage = {}
local match = nil :: any
local rng = Random.new()

-- A point's hold and owner dt seconds on, with this much strength of each side there. An empty one goes back to how its owner left it.
local function take(hold: number, owner: number, ours: number, theirs: number, dt: number): (number, number)
	local lead, total = ours - theirs, ours + theirs
	local to = if total == 0 then owner elseif lead == 0 then hold else math.sign(lead)
	local step = dt / CAR.captureTime * (if total == 0 then 1 else math.clamp(math.abs(lead) / total, 0.25, 1))
	hold += math.clamp(to - hold, -step, step)
	if math.abs(hold) >= 1 then
		owner = math.sign(hold)
	elseif hold * owner <= 0 then
		owner = 0
	end
	return hold, owner
end
do
	local hold, owner = take(0, 0, 200, 0, CAR.captureTime)
	assert(hold == 1 and owner == 1, "alone at a flag, it's taken in captureTime")
	hold, owner = take(hold, owner, 0, 200, CAR.captureTime / 2)
	assert(hold == 0.5 and owner == 1, "half taken back, it still scores for its holder")
	assert(take(hold, owner, 0, 0, CAR.captureTime) == 1, "left alone, it goes back to its holder")
	hold, owner = take(hold, owner, 0, 200, CAR.captureTime / 2)
	assert(hold == 0 and owner == 0, "at the middle it's nobody's")
	assert(take(0.5, 0, 100, 100, 5) == 0.5, "even strength holds it where it is")
end

local function open(x: number, z: number): Vector3
	local nx, nz = Nav.free(x, z)
	return Vector3.new(nx, 0, nz)
end

-- Where the flags go on this map.
local function places(middle: Vector3): { Vector3 }
	local clumps, out = {}, {}
	for _, m in workspace.Map:GetChildren() do
		if m:IsA("Model") and (m.Name:match("^Clump_huge") or m.Name:match("^Clump_large")) then
			table.insert(clumps, (m:GetBoundingBox()).Position)
		end
	end
	for i, p in CAR.points do
		local at = middle + p.at
		local best, bestD = nil, CAR.clumpReach
		for c, spot in if p.clump then clumps else {} do
			local d = math.sqrt((spot.X - at.X) ^ 2 + (spot.Z - at.Z) ^ 2)
			if d < bestD then
				best, bestD = c, d
			end
		end
		if best then
			at = table.remove(clumps, best) :: Vector3 -- one flag to a clump
		end
		local x, z = Structures.plot("outpost", at)
		out[i] = Vector3.new(x, 0, z)
	end
	return out
end

local function part(name: string, size: Vector3, at: Vector3, color: Color3, material: Enum.Material, parent: Instance): BasePart
	local p = Instance.new("Part")
	p.Name, p.Size, p.Position, p.Color, p.Material = name, size, at, color, material
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	p.Parent = parent
	return p
end

-- The big flagpole beside a point's outpost, and an unseen marker at its top. Each client flies the flag on it, as high as the point is held. Clients read its Letter, Hold and Ours (we can come back there) (client/Carnage.client.luau); the battle map, its colour.
local function flag(name: string, at: Vector3, color: Color3, folder: Instance): BasePart
	local foot = Vector3.new(at.X + 24, Surfaces.ground(at.X + 24, at.Z), at.Z)
	local f = part(name, Vector3.one, foot + Vector3.new(0, POLE - 26, 0), color, Enum.Material.Fabric, folder)
	f.Transparency = 1
	part("Pole", Vector3.new(4, POLE, 4), foot + Vector3.new(0, POLE / 2, 0), Color3.fromRGB(70, 74, 80), Enum.Material.Concrete, f)
	return f
end

-- A side's i-th army, no troops yet, its line at z.
local function raise(m, side, i: number, z: number)
	local x = m.at.X + CAR.armies[i]
	local cmd = table.clone(side.who.general)
	cmd.hp, cmd.speed = CAR.commanderHp, F.generalSpeed
	local plan = {}
	for w = -1, 1 do
		local wx = x + w * CAR.files * Field.PITCH
		table.insert(plan, { at = Vector3.new(wx, 0, z), goal = Vector3.new(wx, 0, m.at.Z), files = CAR.files })
	end
	local commander = Bugs.spawn(side.faction, cmd, open(x, z + side.sign * CAR.back))
	commander.muster = Vector3.new(x, 0, side.edge)
	local army = Field.army(side.faction, commander, 0, -side.sign, plan)
	army.side = side
	for _, wing in army.wings do
		wing.at = Vector3.new(wing.at.X, 0, side.edge) -- where the routed go: off the map
	end
	side.armies[i] = army
end

-- n troops in blocks, in rows back from z, a column to each file of the side's armies. They fall in once they've marched up (fallIn).
local function muster(m, side, n: number, z: number)
	local roster, columns = side.roster, CAR.files * 3
	local every = F.huge // F.size
	local flags = if roster.banner then roster.banner.per // F.size else 0
	for i = 1, n // F.size do
		local a = (i - 1) % #side.armies + 1
		local column, row = (i - 1) // #side.armies % columns, (i - 1) // (#side.armies * columns)
		local army, off = side.armies[a], (column - (columns - 1) / 2) * Field.PITCH
		side.sent += 1
		local special = if #roster.bosses > 0 and side.sent % every == every // 2 then roster.bosses[side.sent // every % #roster.bosses + 1]
			elseif flags > 0 and side.sent % flags == flags // 2 then roster.banner
			else nil
		local shoots = row > 0 and rng:NextNumber() < CAR.ranged
		local stats = Sides.pick(side, if shoots then roster.ranged else roster.melee, CAR.tier, rng:NextNumber())
		local x = m.at.X + CAR.armies[a] + off
		local k = Bugs.newBlock(side.faction, open(x, z + side.sign * row * ROW), 0, -side.sign)
		local home = Vector3.new(x, 0, side.edge)
		k.army, k.started = army, F.size
		Traits.mark(k, stats.traits.line)
		for s = 1, F.size do
			local b = Bugs.spawnNumber(side.faction, if special and s == F.files // 2 then special else stats, k)
			b.army, b.muster = army, home
		end
		table.insert(side.coming, { block = k, army = army, wing = column // CAR.files + 1, off = off })
		if i % PER_FRAME == 0 then
			task.wait()
			if match ~= m then
				return
			end
		end
	end
end

-- Blocks on their way march toward their army's commander, and join its line once they're near.
local function fallIn(side)
	local still = {}
	for _, c in side.coming do
		local k = c.block
		if k.gone or c.army.routed or #k.members == 0 then
			continue
		end
		local p = Bugs.posOf(c.army.general)
		local x, z = p.X + c.off, p.Z
		if (x - k.cx) ^ 2 + (z - k.cz) ^ 2 < JOIN * JOIN then
			Field.file(c.army, c.wing, k)
			continue
		end
		if not c.x or (x - c.x) ^ 2 + (z - c.z) ^ 2 > ROW * ROW then -- (a new goal is a new path: not for every step the commander takes)
			c.x, c.z = x, z
			k.tx, k.tz = Nav.free(x, z)
		end
		table.insert(still, c)
	end
	side.coming = still
end

local function safe(side, p): boolean
	return p.owner == side.sign and p.hold * side.sign >= 1
end

-- The point to make for from (x, z): the nearest that isn't safely the side's own, best one nobody else is on.
local function nearest(m, side, x: number, z: number, taken)
	local best, bestD = nil, math.huge
	for _, p in m.points do
		local d = math.sqrt((p.at.X - x) ^ 2 + (p.at.Z - z) ^ 2) + (if safe(side, p) then 1e5 else 0) + (if taken[p] then 1e4 else 0)
		if d < bestD then
			best, bestD = p, d
		end
	end
	return best
end

local function command(m, side)
	local taken = {}
	for _, army in side.armies do
		if army.routed then
			continue
		end
		if not army.aim or safe(side, army.aim) then
			local p = Bugs.posOf(army.general)
			army.aim = nearest(m, side, p.X, p.Z, taken)
		end
		taken[army.aim] = true
		army.siegeGoal = army.aim.at
		for _, wing in army.wings do
			wing.goal = army.aim.at
		end
		for _, r in Bugs.regiments do
			if r.army == army then
				r.goal = army.aim.at
			end
		end
	end
	local beast = side.beast
	if beast and beast.b.hp > 0 then
		beast.armyGoal = nearest(m, side, beast.b.x, beast.b.z, {}).at
	end
end

-- Counts what each side has left, and its strength at every point.
local function count(m)
	for _, side in m.sides do
		side.left = 0
	end
	for _, p in m.points do
		p.ours, p.theirs = 0, 0
	end
	local function at(ours: boolean, x: number, z: number, n: number)
		for _, p in m.points do
			if (p.at.X - x) ^ 2 + (p.at.Z - z) ^ 2 < CAR.radius * CAR.radius then
				if ours then
					p.ours += n
				else
					p.theirs += n
				end
			end
		end
	end
	local function body(o, x: number, z: number, n: number)
		if n > 0 then
			at(o.faction == ALLY, x, z, n)
			if o.army and o.army.side and not o.army.routed then
				o.army.side.left += n
			end
		end
	end
	for _, k in Bugs.blocks do
		if not k.gone and not k.retreat then
			body(k, k.cx, k.cz, if k.dirty or k.hasLive then (Blocks.strength(k)) else #k.members)
		end
	end
	for _, r in Bugs.regiments do
		if not r.gone and not r.routed then
			body(r, (r.x1 + r.x2) / 2, (r.z1 + r.z2) / 2, r.count)
		end
	end
	for _, b in Bugs.list do
		if not b.block and b.hp > 0 and not b.retreat and not b.stats.static then
			at(b.faction == ALLY, b.x, b.z, if b.guise then CAR.heroWorth else 1)
		end
	end
	for _, h in Bugs.heroes() do
		if h.mode ~= "ProvingGrounds" then
			at(true, h.root.Position.X, h.root.Position.Z, CAR.heroWorth)
		end
	end
end

local function capture(m, dt: number)
	for i, p in m.points do
		local before = p.owner
		p.hold, p.owner = take(p.hold, p.owner, p.ours, p.theirs, dt)
		p.flag:SetAttribute("Hold", p.hold)
		if p.owner ~= before then
			p.flag.Color = if p.owner == 1 then Config.Flags.ally elseif p.owner == -1 then Config.Flags.enemy else NEUTRAL
			p.flag:SetAttribute("Ours", p.owner == 1)
			if p.owner ~= 0 then
				Structures.claim(`Point {i}`, p.at, p.owner == 1)
			end
		end
		for _, side in m.sides do
			if p.owner == side.sign then
				side.score = math.min(CAR.win, side.score + CAR.perPoint * dt)
			end
		end
	end
	m.folder:SetAttribute("Ours", m.sides[1].score)
	m.folder:SetAttribute("Theirs", m.sides[2].score)
end

-- A wave, off the map: fresh armies for the routed ones, the troops, and a beast if the side is behind.
local function reinforce(m, side, foe)
	for i, army in side.armies do
		if army.routed then
			raise(m, side, i, side.edge)
		end
	end
	muster(m, side, CAR.wave, side.edge)
	if match ~= m or foe.score - side.score < CAR.behind or (side.beast and side.beast.b.hp > 0) then
		return
	end
	local kinds = side.who.beasts or { "Elder Shellrazer" }
	side.beasts += 1
	side.beast = WarTurtle.armyShellrazer(side.faction, Vector3.new(m.at.X, 0, side.edge + side.sign * 400), -side.sign, m.at, kinds[(side.beasts - 1) % #kinds + 1], true)
end

-- Where our AI heroes and War Turtles go: the points we don't safely hold, nearest our edge first.
local function lead(m)
	local ours = m.sides[1]
	local list = {}
	for _, p in m.points do
		if not safe(ours, p) then
			table.insert(list, p.at)
		end
	end
	table.sort(list, function(a, b)
		return a.Z > b.Z
	end)
	Bugs.objectives = list
	-- shortcut: one front for every AI hero; share them out over the points if they bunch up.
	for _, side in m.sides do
		if not side.front or safe(side, side.front) then
			side.front = nearest(m, side, m.at.X, side.edge, {})
		end
	end
	Bugs.front, Bugs.foeFront = ours.front.at, m.sides[2].front.at
end

local function run(m)
	for _, side in m.sides do
		for i in CAR.armies do
			raise(m, side, i, m.at.Z + side.sign * CAR.line)
		end
	end
	for _, side in m.sides do
		muster(m, side, CAR.armySize, m.at.Z + side.sign * CAR.line)
		if match ~= m then
			return
		end
	end
	task.wait(math.max(0, m.startAt - os.clock()))
	local last = os.clock()
	while match == m do
		local now = os.clock()
		for _, side in m.sides do
			for _, army in side.armies do
				if not army.routed and army.general.hp <= 0 then
					Field.rout(army)
				end
			end
		end
		count(m)
		capture(m, now - last)
		last = now
		local ours, theirs = m.sides[1], m.sides[2]
		if math.max(ours.score, theirs.score) >= CAR.win or now >= m.ends then
			local won = ours.score > theirs.score or (ours.score == theirs.score and ours.left >= theirs.left)
			m.over = true
			for _, army in (if won then theirs else ours).armies do
				Field.rout(army)
			end
			m.onEnd(won)
			return
		end
		for i, side in m.sides do
			command(m, side)
			fallIn(side)
			if side.left <= CAR.waveAt then
				reinforce(m, side, m.sides[3 - i])
				if match ~= m then
					return
				end
			end
		end
		lead(m)
		task.wait(1)
	end
end

-- After the map is ready (World.setClashWidth, Structures.setClash). onEnd(won).
function Carnage.start(onEnd: (boolean) -> ())
	local ground = workspace.Map:FindFirstChild("Ground") :: BasePart
	local m = {
		at = Vector3.new(ground.Position.X, 0, ground.Position.Z), onEnd = onEnd, points = {}, sides = {}, folder = Instance.new("Folder"),
		startAt = os.clock() + CAR.firstDelay, ends = os.clock() + CAR.firstDelay + CAR.maxTime, over = false,
	}
	match = m
	for i, who in { Sides.ours, Sides.theirs } do
		local sign = if i == 1 then 1 else -1
		m.sides[i] = {
			faction = if i == 1 then ALLY else "Enemy", who = who, sign = sign, roster = Clash.roster(who), edge = Turtles.edge(sign) + sign * ROW,
			score = 0, left = 0, armies = {}, coming = {}, sent = 0, beasts = 0, beast = nil,
		}
	end
	m.folder.Name = "CarnagePoints"
	for i, at in places(m.at) do
		local f = flag("Poi", at, NEUTRAL, m.folder)
		f:SetAttribute("Letter", string.char(64 + i))
		f:SetAttribute("Hold", 0)
		m.points[i] = { at = at, flag = f, hold = 0, owner = 0, ours = 0, theirs = 0 }
	end
	for i, side in m.sides do
		local x, z = Structures.plot("outpost", m.at + Vector3.new(ground.Size.X / 2 - CAR.corner, 0, ground.Size.Z / 2 - CAR.corner) * side.sign)
		local at = Vector3.new(x, 0, z)
		Structures.claim(`Base {i}`, at, i == 1)
		local f = flag("Base", at, if i == 1 then Config.Flags.ally else Config.Flags.enemy, m.folder)
		f:SetAttribute("Hold", side.sign)
		-- before its door, on the side of the battle
		if i == 1 then
			Bugs.respawn = at - Vector3.zAxis * 36
			f:SetAttribute("Ours", true)
			m.base = f
		else
			Bugs.foeRespawn = at + Vector3.zAxis * 36
		end
	end
	m.folder:SetAttribute("Ours", 0)
	m.folder:SetAttribute("Theirs", 0)
	m.folder:SetAttribute("Ends", workspace:GetServerTimeNow() + CAR.firstDelay + CAR.maxTime)
	m.folder.Parent = workspace
	-- till the battle starts
	Bugs.front, Bugs.foeFront = Vector3.new(m.at.X, 0, m.at.Z + CAR.line), Vector3.new(m.at.X, 0, m.at.Z - CAR.line)
	task.spawn(run, m)
end

function Carnage.stop()
	if match then
		match.folder:Destroy()
		match, Bugs.respawn, Bugs.foeRespawn, Bugs.foeFront = nil, nil, nil, nil
	end
end

function Carnage.running(): boolean
	return match ~= nil
end

-- Where a fallen player who picked this flag comes back; nil while it isn't ours. A decided match asks for no pick: the corner.
function Carnage.spawnPoint(picked: any): Vector3?
	if not match or match.over or picked == match.base then
		return Bugs.respawn
	end
	for _, p in match.points do
		if p.flag == picked and p.owner == 1 then
			return p.at + Vector3.zAxis * 36 -- behind it, on our side
		end
	end
	return nil
end

function Carnage.status(label: string): string
	local ours, theirs = match.sides[1], match.sides[2]
	local head = string.format("%s  |  CARNAGE to %d  |  %s %d  vs  %s %d", label, CAR.win, ours.who.name, ours.score // 1, theirs.who.name, theirs.score // 1)
	local wait = match.startAt - os.clock()
	if wait > 0 then
		return string.format("%s  |  armies forming, battle in %ds", head, math.ceil(wait))
	end
	return string.format("%s  |  troops %d vs %d", head, ours.left, theirs.left)
end

return Carnage
