--!optimize 2
-- Revelation's armies on the field: the game's own, all of them, near and far. Every division (March.luau) is an ordinary army as a grand Clash has them:
-- Field.army, blocks of two hundred, regiments once every hero is far off, with their own weapons, bands, abilities and bodies; the lobby beasts are war
-- beasts (WarTurtle.luau). Nothing here fights: it fields them, and once a second tells each where its general wants it.
-- They come out of their side's landed hives by the ramps, one behind the other, and march to their front at the double (the road, below), the first of them
-- already most of the way there as the assault begins; the rest are aboard till the road is clear. Whoever has far to go later marches there too.
-- For that the mega map is the ground the battle stands on for as long as the assault lasts (Surfaces.sky), so one server holds one battle: see `busy`.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Shared = ReplicatedStorage.Shared
local Bugs = require(script.Parent.Bugs)
local Clash = require(script.Parent.Clash)
local Config = require(Shared.Config)
local Field = require(script.Parent.Field)
local March = require(Shared.March)
local Layout = require(Shared.MegaLayout)
local Nav = require(script.Parent.Nav)
local Orders = require(Shared.Orders)
local Sides = require(Shared.Sides)
local SkyArmy = require(Shared.SkyArmy)
local BugNet = require(Shared.BugNet)
local Units = require(Shared.Units)
local Surfaces = require(Shared.Surfaces)
local Traits = require(Shared.Traits)

local F = Config.Field
local FILES = 10 -- of a division, side by side: five blocks deep
local DEEP = F.size / F.files * F.spacing -- a block
assert(FILES * Field.PITCH <= March.WIDE, "a division fits its place")
local TIER = 5 -- troops are picked as in Clash and Carnage
local BREAKS = 0.1 -- of a division left: it's gone
local REACH = 700 -- studs, middle to middle, from which it goes for an enemy: a first rank, not the ranks behind it
local LONG = 1500 -- farther than this it goes by road, in column
local RUN = 30 -- studs a second they march (a snapshot has room for 31)
local FIRST, LAST = 45, 540 -- seconds into an assault that the first and the last are in their line
local START = 300 -- from the middle of a hive to where they set out
local SIDE = 520 -- a column's flank: how far from a fort its road keeps
local TURN = 250 -- studs before a bend of the road that a column begins to wheel into the next stretch
local HOLDS = { hold = true, gap = true, hide = true, form = true, bombard = true } -- orders that keep it where it was sent
local FACTION = { attack = Config.AllyFaction, defend = "Enemy" }

local MegaArmy = {}
-- shortcut: black ants attack and red ants defend, till hiveliners have nations
MegaArmy.HOUSE = { attack = "ant", defend = "redant" }
MegaArmy.BEAST = 6000 -- soldiers a lobby beast is worth, in what fells it
-- What each shell of a strike does: blast studs round it, hurt to each there, men at most of those nobody is near.
local STRIKES = { bomb = { blast = 60, hurt = 120, ap = 6, men = 120 }, artillery = { blast = 45, hurt = 120, ap = 6, men = 120 }, bombard = { blast = 32, hurt = 60, ap = 4, men = 30 } }
local kept -- the battle map's state while the assault is on

-- Why a Revelation can't begin here now, or another battle can't during one (nil: it can).
function MegaArmy.busy(revelation: boolean): string?
	local on, other = false, ReplicatedStorage:GetAttribute("BattleType") ~= nil or ReplicatedStorage:GetAttribute("DrillOwner") ~= nil
	for _, plr in Players:GetPlayers() do
		on = on or plr:GetAttribute("Revelation") ~= nil
		other = other or not plr:GetAttribute("Revelation") and (plr:GetAttribute("Mode") or plr:GetAttribute("PendingMode") or plr:GetAttribute("Campaign") or plr:GetAttribute("DrillStage")) ~= nil
	end
	return if (if revelation then other and not on else on) then "Another battle is under way on this server." else nil
end

local function placeOf(b)
	return if b.order then b.spot else b.home
end

-- Division b takes the field, its first rank's middle at b.x, b.z, facing along hx, hz.
local function raise(b, rosters, hx: number, hz: number)
	local slot, faction = placeOf(b), FACTION[b.side]
	local f, at = slot[4], Vector3.new(b.x, 0, b.z)
	if b.beast then
		b.turtle = require(script.Parent.WarTurtle).armyShellrazer(faction, at, f, Vector3.new(slot[1], 0, slot[2]), March.BEASTS[b.beast % #March.BEASTS + 1])
		b.turtle.fx, b.turtle.fz = hx, hz
		return
	end
	local roster = rosters[b.side]
	if not roster then
		roster = Clash.roster(Sides.byId[MegaArmy.HOUSE[b.side]])
		rosters[b.side] = roster
	end
	local army = Field.army(faction, nil, 0, f, { { at = at, goal = at, files = FILES } })
	-- As Clash's, with cold soldiers and all; but it holds its place, and fights till BREAKS.
	army.clash, army.stays, army.routLoss = true, true, 1 - BREAKS
	army.blockSize, army.rowDepth, army.muster = F.size, DEEP, at
	b.army = army
	army.home, army.fx, army.fz = f, hx, hz -- (Field's advance)
	for _, file in army.files do
		file.clashX = file.x
		local off = (file.x - b.x) * f
		file.x, file.z = b.x + off * hz, b.z - off * hx
	end
	local banner, bosses = roster.banner, roster.bosses
	local each, every = if banner then banner.per // F.size else 0, F.huge // F.size
	for i = 1, b.men // F.size do
		local file, row = army.files[(i - 1) % FILES + 1], (i - 1) // FILES
		local boss = if #bosses > 0 and (i - 1) % every == every // 2 then bosses[(i - 1) // every % #bosses + 1] else nil
		local shoots = row > 0 and not boss and math.random() < Config.Carnage.ranged
		local stats = Sides.pick(army, if shoots then roster.ranged else roster.melee, TIER, math.random())
		local x, z = Nav.free(file.x - hx * row * DEEP, file.z - hz * row * DEEP)
		local k = Bugs.newBlock(faction, Vector3.new(x, 0, z), hx, hz)
		k.army, k.wing, k.started = army, 1, F.size
		Traits.mark(k, stats.traits.line)
		Bugs.muster(k, stats, if each > 0 and (i - 1) % each == each // 2 then banner else nil, F.size)
		if boss then
			Bugs.retinue(k, boss)
		end
		if row == 0 then
			file.front = k
		else
			Field.file(army, 1, k)
		end
	end
end

------------------------------------------------------------------ the road

-- The way for b from x, z to its place, round the forts and hives: { x1, z1, x2, z2, ... }.
local function wayTo(b, x: number, z: number): { number }
	local slot = placeOf(b)
	return Nav.path(x, z, slot[1], slot[2], nil, SIDE, true) or { slot[1], slot[2] }
end

-- Where b comes out, which is the end of a landed hive that feeds its front: { from inside it, to the foot of its ramp, the hive }. nil while none is down.
-- Once a side has no more hives on the ground there, as the defenders of a front that has broken through to the capital, they come from the map's edge.
local function door(army, b): any?
	local posts, air = Layout.posts(army.live), true
	local ends = March.ENDS[b.front]
	for i = 0, #ends - 1 do
		local e = ends[(b.gate + i) % #ends + 1]
		local p = posts[(if b.side == "attack" then 3 else 8) + e[1]]
		if p.Y == Layout.HULL.radius then
			air = false
			for _, down in March.landed do
				if (down - p).Magnitude < 1 then
					return { x = p.X + e[2] * START, z = p.Z, footX = p.X + e[2] * (Layout.HULL.length / 2 + Layout.RAMP + 200), key = b.side .. e[1] .. e[2] }
				end
			end
		end
	end
	local x, f = Layout.middle(b.front, 1), placeOf(b)[4]
	return if air then { x = x, z = -f * (Layout.DEPTH / 2 - 600), footX = x, key = b.side .. b.front } else nil
end

-- b sets out from its hive, or is `far` studs along its way already.
local function setOut(b, out, far: number, rosters)
	local x, z, road = out.x, out.z, { out.footX, out.z }
	local on = wayTo(b, out.footX, out.z)
	table.move(on, 1, #on, 3, road)
	local hx, hz = math.sign(out.footX - out.x), if out.footX == out.x then placeOf(b)[4] else 0
	while true do
		local dx, dz = road[1] - x, road[2] - z
		local d = math.sqrt(dx * dx + dz * dz)
		if d > 1 then
			hx, hz = dx / d, dz / d
		end
		if far < d or #road == 2 then
			far = math.min(far, d)
			break
		end
		far -= d
		x, z = road[1], road[2]
		table.remove(road, 1)
		table.remove(road, 1)
	end
	b.x, b.z, b.road, b.roadTo = x + hx * far, z + hz * far, road, placeOf(b)
	raise(b, rosters, hx, hz)
end
local function long(b, out): number
	local x, z, sum = out.footX, out.z, math.abs(out.footX - out.x)
	local on = wayTo(b, x, z)
	for i = 1, #on, 2 do
		sum += math.sqrt((on[i] - x) ^ 2 + (on[i + 1] - z) ^ 2)
		x, z = on[i], on[i + 1]
	end
	return sum
end

-- Everyone in column by the door they come from, the beasts between the divisions: those the assault finds on the road already set out at once, the others wait aboard.
local function muster(army, mine)
	local columns = {}
	for i, b in army.blocks do
		b.gate = i
	end
	for _, beasts in { true, false } do
		for _, b in army.blocks do
			if (b.beast ~= nil) == beasts then
				local out = door(army, b)
				local key = (if out then out.key else b.side .. b.front) .. (if beasts then " beasts" else "")
				local column = columns[key] or { waits = {} }
				columns[key] = column
				table.insert(column.waits, { b = b, out = out })
			end
		end
	end
	mine.columns = {}
	local n = 0
	for key, column in columns do
		local rest = { waits = {} }
		mine.columns[key] = rest
		rest.space = (LAST - FIRST) * RUN / #column.waits -- from one division to the next
		for i, e in column.waits do
			local far = if e.out then long(e.b, e.out) - FIRST * RUN - (i - (if e.b.beast then 0.5 else 1)) * rest.space else 0
			if far > 0 then
				setOut(e.b, e.out, far, mine.rosters)
				n += 1
				if n % 2 == 0 then -- a few blocks a frame, as Clash musters
					task.wait()
					if kept ~= mine then
						return
					end
				end
			else
				rest.early = rest.early or rest.space + far -- (so many studs sooner than the rest)
				table.insert(rest.waits, e.b)
			end
		end
	end
end
-- The next of each column sets out as soon as the one before it is out of its way.
local function release(army, now: number)
	for key, column in kept.columns or {} do
		column.left = column.left or now - (column.early or 0) / RUN
		while column.waits[1] and column.waits[1].dead do
			table.remove(column.waits, 1)
		end
		local b = column.waits[1]
		local out = b and now >= column.left + column.space / RUN and now >= (b.waits or 0) and door(army, b)
		if out then
			table.remove(column.waits, 1)
			column.left = now
			setOut(b, out, 0, kept.rosters)
		end
	end
end

-- Turns a division to hx, hz, a regiment's line with it, a little each second.
local WHEEL = 0.35 -- radians
local function face(b, hx: number, hz: number)
	b.army.fx, b.army.fz = hx, hz
	for _, r in Bugs.regiments do
		if r.army == b.army and not r.gone and not r.fighting then
			local x, z, dx, dz = (r.x1 + r.x2) / 2, (r.z1 + r.z2) / 2, (r.x2 - r.x1) / 2, (r.z2 - r.z1) / 2
			local by = math.clamp(math.atan2(dx * hx + dz * hz, -dx * hz + dz * hx), -WHEEL, WHEEL) -- (its right hand, to (-hz, hx))
			local c, s = math.cos(by), math.sin(by)
			dx, dz = dx * c - dz * s, dz * c + dx * s
			r.x1, r.z1, r.x2, r.z2 = x - dx, z - dz, x + dx, z + dz
		end
	end
end

-- Division b stands round x, z from now on, whole and in its ranks: out of the sky (a deep strike).
local function carry(b, x: number, z: number)
	local dx, dz = x - b.x, z - b.z
	b.x, b.z = x, z
	if b.beast then
		b.turtle.b.x, b.turtle.b.z = x, z
		return
	end
	for _, file in b.army.files do
		file.x, file.z = file.x + dx, file.z + dz
	end
	for _, k in Bugs.blocks do
		if (k.army or k.follows) == b.army then -- (follows: a miniboss's own little block, Bugs.retinue)
			k.cx, k.cz, k.tx, k.tz = k.cx + dx, k.cz + dz, k.tx + dx, k.tz + dz
			k.target, k.foe, k.heroT, k.pri, k.route, k.fighting = nil, nil, nil, nil, nil, false
			if Bugs.spatial then
				Bugs.spatial.moved(k, k.cx, k.cz)
				Bugs.spatial.wake(k)
			end
			for _, m in if k.hasLive then k.members else {} do
				if m.live then
					m.s, m.x, m.z = 0, Bugs.place(k, m.rank)
				end
			end
		end
	end
	for _, r in Bugs.regiments do
		if r.army == b.army then
			r.x1, r.x2, r.z1, r.z2 = r.x1 + dx, r.x2 + dx, r.z1 + dz, r.z2 + dz
		end
	end
	Bugs.resend(b.army)
end

-- What's left of these armies leaves the field.
local function disband(gone: { [any]: boolean })
	for i = #Bugs.list, 1, -1 do
		local m = Bugs.list[i]
		if m.army and gone[m.army] or m.block and m.block.follows and gone[m.block.follows] then
			Bugs.sleepNow(m, i)
			m.hp = 0
		end
	end
	for _, k in Bugs.blocks do
		local owner = k.army or k.follows
		if owner and gone[owner] then
			k.members, k.dirty, k.hasLive, k.forming, k.target = {}, true, false, nil, nil
			if Bugs.spatial then
				Bugs.spatial.wake(k)
			end
		end
	end
	for _, r in Bugs.regiments do
		r.gone = r.gone or gone[r.army] == true
	end
	for i = #Field.armies, 1, -1 do
		if gone[Field.armies[i]] then
			table.remove(Field.armies, i)
		end
	end
end

------------------------------------------------------------------ the air battle (SkyArmy.luau)

local AirFight = require(script.Parent.AirFight)
local skyRemote = require(script.Parent.Remote)("SkyArmy") -- where its swarms are, once a second
local SWARMS = { "Dragonfly Fighter", "Dragonfly Gunship", "Dragonfly Fighter", "Dragonfly Dive Bomber", "Dragonfly Fighter", "Dragonfly Gunship" } -- by turns
local SKY_FILES = 30 -- swarms side by side
local MOVES = 400 -- studs a second that a battle moves over to the next sector

-- New swarms for whoever is short of them, from its hives: a side is never more than one below its number.
local function launch(a, first: boolean?)
	while a.men + F.size <= SkyArmy.MEN do
		a.made += 1
		local file = a.army.files[(a.made * 7) % SKY_FILES + 1]
		local z = -a.f * (if first then SkyArmy.HOME * 0.3 + (a.made % 5) * 60 else SkyArmy.HOME)
		local k = Bugs.newBlock(a.army.faction, Vector3.new(file.x, 0, z), 0, a.f)
		local name = SWARMS[a.made % #SWARMS + 1]
		local stats = Units.byName[if a.side == "attack" then name else "Red " .. name]
		k.wing, k.started = 1, F.size
		Traits.mark(k, stats.traits.line)
		k.army = a.army
		Bugs.muster(k, stats, nil, F.size)
		Field.file(a.army, 1, k)
		a.men += F.size
	end
end

local function openSky(live: { number })
	local sky = { middle = {}, sides = {} }
	for front = 1, #live do
		sky.middle[front] = select(2, Layout.middle(front, math.min(live[front], Layout.SECTORS)))
		for _, side in { "attack", "defend" } do
			local f = if side == "attack" then -1 else 1
			local x = SkyArmy.field(front)
			local army = Field.army(FACTION[side], nil, 0, f, { { at = Vector3.new(x, 0, -f * 200), goal = Vector3.new(x, 0, 0), files = SKY_FILES } })
			army.clash, army.stays, army.sky, army.routLoss = true, true, true, math.huge
			army.blockSize, army.rowDepth, army.muster = F.size, DEEP, Vector3.new(x, 0, -f * 200)
			for _, file in army.files do
				file.clashX = file.x
			end
			local a = { side = side, front = front, f = f, army = army, men = 0, made = 0 }
			launch(a, true)
			table.insert(sky.sides, a)
		end
	end
	return sky
end

-- Once a second: the fallen are replaced, and everyone in the Revelation told where they are.
local function stepSky(sky, live: { number }, base: number)
	local of, list = {}, {}
	local now, outMen, out = workspace:GetServerTimeNow(), AirFight.out()
	for _, a in sky.sides do
		a.men, of[a.army] = 0, a
	end
	for front, z in sky.middle do
		local to = select(2, Layout.middle(front, math.min(live[front], Layout.SECTORS)))
		sky.middle[front] = z + math.clamp(to - z, -MOVES, MOVES)
	end
	for _, k in Bugs.blocks do
		local a = of[k.army]
		if a and not k.gone and #k.members > 0 then
			local men = (if k.dirty then require(script.Parent.Blocks).strength(k) else #k.members) + (outMen[k] or 0)
			a.men += men
			local x, z = SkyArmy.shown(a.front, k.cx, k.cz, sky.middle[a.front])
			table.insert(list, { k = k, out = out[k] or 0, id = k.id % 65536, x = x, z = z, facing = math.atan2(k.fx, k.fz), men = men, kind = BugNet.kindOf[k.members[1].stats.name], attacks = a.side == "attack", fights = k.fighting == true })
		end
	end
	for _, a in sky.sides do
		launch(a)
	end
	SkyArmy.reckon(list)
	sky.list = list
	AirFight.step(list, base, now)
	local buf = SkyArmy.pack(list)
	for _, plr in Players:GetPlayers() do
		if plr:GetAttribute("Revelation") then
			skyRemote:FireClient(plr, buf)
		end
	end
end

-- Where hives lie on the ground now, posts (Layout.posts). MegaMap.luau says so once a second.
function MegaArmy.land(posts: { Vector3 })
	local same = #posts == #March.landed
	for i, p in posts do
		same = same and p == March.landed[i]
	end
	if not kept or same and kept.hulls then
		return
	end
	March.landed = posts
	for _, b in kept.hulls or {} do
		b.gone = true
	end
	local boxes = {}
	for _, p in posts do
		table.insert(boxes, { cf = CFrame.new(p), size = Vector3.new(Layout.HULL.length, 0, 2 * Layout.HULL.radius), fort = true, hollow = true })
	end
	kept.hulls = Nav.stand(boxes)
end

-- What stands on the ground at `key` (a sector, the forts), as Nav.stand's boxes; nil: it's gone. Returns them as Nav keeps them.
function MegaArmy.build(key: any, boxes: { any }?): { any }?
	if not kept then
		return nil
	end
	for _, b in kept.built[key] or {} do
		b.gone = true
	end
	kept.built[key] = if boxes then Nav.stand(boxes) else nil
	Nav.changed()
	return kept.built[key]
end

-- landed: as MegaArmy.land's; where the fronts have them, if not said.
function MegaArmy.open(army, y: number, seed: number, truce: boolean, landed: { Vector3 }?)
	if kept then
		MegaArmy.close()
	end
	Bugs.clear()
	kept = { army = army, y = y, rosters = {}, built = {}, fort = Bugs.fort, open = Bugs.openBattle, walls = Bugs.walls }
	Bugs.fort, Bugs.walls, Bugs.openBattle, Bugs.truce = nil, nil, true, truce
	Nav.away(true)
	Nav.wide(Layout.WIDTH, Layout.DEPTH)
	local posts = {}
	for i, p in Layout.posts(army.live) do
		if p.Y == Layout.HULL.radius then
			table.insert(posts, p)
		end
	end
	March.landed = {}
	MegaArmy.land(landed or posts)
	Surfaces.sky(March.surface(army.layout, y))
	Bugs.indexClash(true)
	ReplicatedStorage:SetAttribute("MegaGround", seed) -- SurfaceView.client.luau does the same
	kept.sky = openSky(army.live)
	local mine = kept
	task.spawn(muster, army, mine)
end

function MegaArmy.close()
	if not kept then
		return
	end
	local gone = {}
	for _, b in kept.army.blocks do
		if b.army then
			gone[b.army] = true
		end
	end
	for _, a in kept.sky.sides do
		gone[a.army] = true
	end
	AirFight.close()
	disband(gone)
	Bugs.clear()
	Bugs.indexClash(false)
	Surfaces.sky(nil)
	March.landed = {}
	Nav.away(false)
	Bugs.fort, Bugs.walls, Bugs.openBattle, Bugs.truce = kept.fort, kept.walls, kept.open, false
	kept = nil
	ReplicatedStorage:SetAttribute("MegaGround", nil)
end

-- A block changes hosts for the miniboss that goes by it.
local function rehost(k, army)
	for _, r in Bugs.blocks do
		if r.host == k and not r.gone then
			for _, o in Bugs.blocks do
				if o ~= k and o.army == army and not o.gone and #o.members > 0 then
					r.host = o
					break
				end
			end
		end
	end
end

-- The nearest of a side's own blocks within r of `at`, out of its division for a player to command (Wing.adopt); nil: none there is free.
function MegaArmy.take(side: string, at: Vector3, r: number): any?
	local best, near = nil, r * r
	for _, k in Bugs.blocks do
		local d = (k.cx - at.X) ^ 2 + (k.cz - at.Z) ^ 2
		if d < near and k.faction == FACTION[side] and k.army and k.army.stays and #k.members > 0 and not (k.gone or k.retreat or k.broken or k.retinue or k.forming) then
			best, near = k, d
		end
	end
	if not best then
		return nil
	end
	local army = best.army
	for _, file in army.files do
		if file.front == best then
			file.front = nil -- (Field has the next one step up)
		end
		for _, list in { file.queue, file.shooters } do
			local i = table.find(list, best)
			if i then
				table.remove(list, i)
			end
		end
	end
	for _, list in army.sorties do
		local i = table.find(list, best)
		if i then
			table.remove(list, i)
		end
	end
	rehost(best, army)
	best.army, best.taken, best.air, best.orderSpeed, best.hurry = nil, army, nil, nil, nil
	best.tx, best.tz, best.target, best.foe = best.cx, best.cz, nil, nil
	for _, m in best.members do
		m.army = false -- (nil would be its template's)
	end
	if Bugs.spatial then
		Bugs.spatial.wake(best)
	end
	return best
end

-- One of those goes back to its division, or if that's gone to another of its side.
function MegaArmy.rejoin(k)
	local home
	for _, b in if kept then kept.army.blocks else {} do
		if b.army and FACTION[b.side] == k.faction and (not home or b.army == k.wasOf) then
			home = b.army
		end
	end
	for _, m in k.members do
		m.army = home
		m.hp = if home then m.hp else 0
	end
	k.army, k.wing, k.dirty, k.wasOf = home, 1, true, nil
	if home then
		Field.file(home, 1, k)
	end
	if Bugs.spatial then
		Bugs.spatial.wake(k)
	end
end

-- How many of each division still stand, and where.
local function tally(army)
	local sum = {}
	for _, b in army.blocks do
		if b.army then
			sum[b.army] = { 0, 0, 0, false }
		elseif b.turtle and not b.dead then
			b.x, b.z = b.turtle.b.x, b.turtle.b.z
		end
	end
	for _, k in Bugs.blocks do
		local s = sum[k.army]
		if s and not k.gone and not k.retreat then
			local n = if k.dirty or k.hasLive then require(script.Parent.Blocks).strength(k) else #k.members
			s[1], s[2], s[3], s[4] = s[1] + n, s[2] + k.cx * n, s[3] + k.cz * n, s[4] or k.fighting == true
		end
	end
	for _, r in Bugs.regiments do
		local s = sum[r.army]
		if s and not (r.gone or r.routed) then
			local n = if r.dirty then require(script.Parent.Blocks).strength(r) else r.count
			s[1], s[2], s[3], s[4] = s[1] + n, s[2] + (r.x1 + r.x2) / 2 * n, s[3] + (r.z1 + r.z2) / 2 * n, s[4] or r.fighting == true
		end
	end
	for _, b in army.blocks do
		local s = b.army and sum[b.army]
		if s then
			b.men, b.fights = s[1], s[4]
			if s[1] > 0 then
				b.x, b.z = s[2] / s[1], s[3] / s[1]
			end
		end
	end
end

-- Where they go: to the nearest enemy in reach, else to their place, by road if that's far. Those under an order to hold go to their place and fight who comes.
local function command(army)
	local goals = {}
	for _, b in army.blocks do
		if b.dead then
			continue
		end
		local slot = placeOf(b)
		if not (b.army or b.turtle) then
			if b.drops and kept.columns then -- out of its hive's belly
				b.x, b.z, b.drops = slot[1], slot[2], nil
				for _, column in kept.columns do
					local i = table.find(column.waits, b)
					if i then
						table.remove(column.waits, i)
					end
				end
				raise(b, kept.rosters, 0, slot[4])
			end
			continue
		end
		local away = (b.x - slot[1]) ^ 2 + (b.z - slot[2]) ^ 2
		if b.drops then
			carry(b, slot[1], slot[2])
			b.drops, b.road = nil, nil
			away = (b.x - slot[1]) ^ 2 + (b.z - slot[2]) ^ 2
		end
		b.there = away < 250 ^ 2 -- (its middle is some way behind its first rank)
		if b.fights then
			b.hides = nil
		end
		local falls = b.side == "defend" and away > LONG ^ 2 -- (their line is lost: they fall back to the next, whoever is after them)
		local best, near = nil, REACH ^ 2
		for _, o in if falls or b.order and HOLDS[b.duty] then {} else army.blocks do
			if o.side ~= b.side and not o.dead and (o.army or o.turtle) then
				local d = (o.x - b.x) ^ 2 + (o.z - b.z) ^ 2
				if d < near then
					best, near = o, d
				end
			end
		end
		local x, z, hx, hz = slot[1], slot[2], 0, slot[4]
		if best then
			x, z, b.road = best.x, best.z, nil
		elseif away > LONG ^ 2 then
			if not b.road or b.roadTo ~= slot then
				b.road, b.roadTo = wayTo(b, b.x, b.z), slot
			end
			local road = b.road
			while #road > 2 and (road[1] - b.x) ^ 2 + (road[2] - b.z) ^ 2 < TURN ^ 2 do
				table.remove(road, 1)
				table.remove(road, 1)
			end
			x, z = road[1], road[2]
			local d = math.sqrt((x - b.x) ^ 2 + (z - b.z) ^ 2)
			hx, hz = (x - b.x) / d, (z - b.z) / d
		else
			b.road = nil
		end
		local goal, run = Vector3.new(x, 0, z), if best or b.there or b.fights then nil else RUN
		if b.turtle then
			b.turtle.armyGoal, b.turtle.run = goal, run
		else
			b.army.wings[1].goal, goals[b.army], b.army.run, b.army.falls = goal, goal, if falls then RUN else run, falls
			face(b, hx, hz)
		end
	end
	for _, r in Bugs.regiments do
		r.goal = goals[r.army] or r.goal
	end
end

-- A shell or a bomb lands among one side's soldiers: at, r studs round it, what it does to each. men: the most it fells of those who are numbers.
function MegaArmy.blast(side: string, at: Vector3, r: number, damage: number, ap: number, men: number)
	local faction = FACTION[side]
	for _, m in Bugs.list do
		if m.hp > 0 and m.faction == faction and not m.guise and not Bugs.aloft(m) and (m.x - at.X) ^ 2 + (m.z - at.Z) ^ 2 < (r + m.radius) ^ 2 then
			Bugs.hit(m, damage, ap, at, 8)
		end
	end
	local function strike(m)
		if men > 0 and not m.live and m.hp > 0 then
			local p = Bugs.posOf(m)
			if (p.X - at.X) ^ 2 + (p.Z - at.Z) ^ 2 < (r + m.radius) ^ 2 then
				men -= 1
				Bugs.hit(m, damage, ap)
			end
		end
	end
	local reach = r + F.files * F.spacing
	for _, k in if Bugs.spatial then Bugs.spatial.query(at.X, at.Z, reach, {}) else Bugs.blocks do
		if k.faction == faction and (k.cx - at.X) ^ 2 + (k.cz - at.Z) ^ 2 < reach * reach then
			for _, m in k.members do
				strike(m)
			end
		end
	end
	Bugs.regimentRows(FACTION[if side == "attack" then "defend" else "attack"], at.X, at.Z, reach, function(reg, first, last)
		for i = first, last do
			strike(reg.members[i])
		end
	end)
end

-- What flak could shoot at of a side's: a flight of each swarm and one of each that's out, as FortGuns.new takes them; swarm: for MegaArmy.flak.
function MegaArmy.fliers(side: string): { any }
	local marks = {}
	for _, s in if kept then kept.sky.list or {} else {} do
		if s.attacks == (side == "attack") and s.men > 0 and not s.k.gone then
			local i, base = math.random(math.ceil(s.men / SkyArmy.FLIGHT)), Vector3.new(0, kept.y, 0)
			local function at(t: number): Vector3?
				return if s.k.gone then nil else SkyArmy.flight(s, i, s.x, s.z, t) + base
			end
			if bit32.extract(s.out, i - 1) == 0 then
				table.insert(marks, { p = at(workspace:GetServerTimeNow()), key = s.k, at = at, air = true, swarm = s.k })
			end
		end
	end
	for _, b in AirFight.leads(side) do
		table.insert(marks, { p = Bugs.posOf(b), key = b, air = true, at = function(): Vector3?
			return if b.hp > 0 and b.live then Bugs.posOf(b) + Vector3.new(b.hx or 0, 0, b.hz or 0) * b.stats.speed * 0.5 else nil
		end })
	end
	return marks
end
-- A shell of a fort's bursts among them. swarm: whom it was at, if they're numbers: so many (men) of them fall.
function MegaArmy.flak(side: string, at: Vector3, r: number, damage: number, ap: number, men: number, swarm)
	for _, b in Bugs.list do
		if b.sky and b.hp > 0 and b.faction == FACTION[side] and (Bugs.posOf(b) - at).Magnitude < r + b.radius then
			Bugs.hit(b, damage, ap, at, 8)
		end
	end
	for _, m in if swarm and not swarm.gone then swarm.members else {} do
		if men > 0 and m.hp > 0 then
			men -= 1
			m.hp = 0
			swarm.dirty = true
		end
	end
	if swarm and Bugs.spatial then
		Bugs.spatial.wake(swarm)
	end
end

local FLIGHT = { bomb = 3.5, artillery = 3, bombard = 2.2 } -- seconds, as client/HiveArmies.luau draws them (artillery's differ with the hive)
-- True once, when a bombardment's shooters stand in their ring and it begins.
local function strike(army, s, now: number): boolean
	local began = false
	if s.order == "bombard" and not s.ready then
		for _, b in army.blocks do
			s.ready = s.ready or not b.dead and b.order == s.id and b.shoots and b.there
		end
		if not s.ready then
			return false
		end
		began = true
	end
	local how, every = STRIKES[s.order], Orders.beat(s.order)
	local last = (now - FLIGHT[s.order] - s.t) // every
	local over = ((if s.order == "bombard" then s.ends else s.t + Orders.STRIKE) - s.t) // every
	for k = math.max(1, (s.fell or last - 1) + 1), math.min(last, over) do
		MegaArmy.blast(if s.side == "attack" then "defend" else "attack", Orders.shell(s, k), how.blast, how.hurt, how.ap, how.men)
	end
	s.fell = last
	return began
end

-- Once a second through an assault. Returns the ids of the bombardments that begin now.
function MegaArmy.step(army, now: number, strikes: { [number]: any }): { number }
	local begun = {}
	if not kept then
		return begun
	end
	for id, s in strikes do
		if strike(army, s, now) then
			table.insert(begun, id)
		end
	end
	release(army, now)
	tally(army)
	local gone, redraw = {}, {}
	for _, b in army.blocks do
		if b.dead then
			continue
		elseif b.turtle then
			b.dead = b.turtle.b.hp <= 0
		elseif b.army and b.men < March.SOLDIERS * BREAKS then
			b.dead, b.men, b.order = true, 0, nil
			gone[b.army], b.army = true, nil
			redraw[b.side .. b.front] = b
		end
	end
	if next(gone) then
		disband(gone)
		for _, b in redraw do
			March.draw(army, b.side, b.front)
		end
	end
	command(army)
	stepSky(kept.sky, army.live, kept.y)
	return begun
end

return MegaArmy
