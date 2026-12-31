-- What's going on on the Onslaught world map: the nations' armies, the battles, and the AI mercenary caravans on the
-- road. Nothing is stored or sent: it all follows from the server's clock, so every server and player sees the same war.
-- A battle marked at a Location is the one its server plays (server/Director.luau asks WorldWar.at): the nation whose
-- land it's on defends, the attacker's (WorldWar.attacker) attacks.
-- shortcut: winning a battle doesn't move a front or a border yet; that needs a saved world state shared by all servers.
local Atlas = require(script.Parent.OnslaughtAtlas)
local fronts = require(script.Parent.AtlasFronts)
local Factions = require(script.Parent.Factions)
local Config = require(script.Parent.Config)

local WorldWar = {}

WorldWar.TURN = 1800 -- seconds each front and each caravan keeps to one plan
WorldWar.CARAVANS = 14
local ARRIVE = 0.4 -- of its turn a caravan spends on the road; the battle takes the rest
local GAP = 9 -- map studs from a front's middle to each army

-- The match types a marker can stand for. Sizes and colours are AtlasView's.
WorldWar.types = {
	Onslaught = { icon = "🛡️", color = "e8b04a", text = "Onslaught" },
	Clash = { icon = "⚔️", color = "d8503c", text = "Clash" },
	Carnage = { icon = "💀", color = "9a5fd0", text = "Carnage" },
}

-- The same number in [0, 1) every time for the same three.
local function roll(i: number, turn: number, salt: number): number
	local n = (i * 7919 + turn % 1000003 * 611953 + salt * 15485863) % 2147483647
	for _ = 1, 3 do
		n = (n * 48271 + 12345) % 2147483647
	end
	return n / 2147483647
end

local permanent, neighbors = {}, {}
local free = {} -- the Locations a caravan may be sent against: none past the mountains
for _, l in Atlas.list do
	if l.fixed and l.battles and l.battles[1] ~= "Onslaught" then
		table.insert(permanent, l)
	end
	if not l.fixed and not l.ruin and l.kind ~= "gate" then
		table.insert(free, l)
	end
end

-- The nearest Location of another nation, one it isn't at peace with.
local function nearest(to)
	if neighbors[to] then return neighbors[to] end
	local best, far = nil, math.huge
	for _, l in Atlas.list do
		local d = (l.pos - to.pos).Magnitude
		if l.region ~= to.region and l.ruin == to.ruin and d < far and not Factions.atPeace(l.region, to.region) then
			best, far = l, d
		end
	end
	neighbors[to] = best
	return best
end

-- Geometry is fixed. The battle index changes only at a front turn,
-- a caravan departure or an arrival. Positions still interpolate at query time.
local armies, lines = {}, {}
for i, f in fronts do
	local a, b, middle = Atlas.byId[f[1]], Atlas.byId[f[2]], Vector2.new(f[3], f[4])
	local dir = (b.pos - a.pos).Unit
	table.insert(armies, { region = a.region, tint = a.tint, pos = middle - dir * GAP, facing = dir })
	table.insert(armies, { region = b.region, tint = b.tint, pos = middle + dir * GAP, facing = -dir })
	lines[i] = { a = a, b = b, middle = middle }
end

local turns, stages = {}, {}
local battles, index, routes = {}, {}, {}
local function update(t: number)
	local changed = false
	for i in lines do
		local turn = math.floor(t / WorldWar.TURN + i / #lines)
		if turns[i] ~= turn then
			turns[i], changed = turn, true
		end
	end
	for i = 1, WorldWar.CARAVANS do
		local clock = t / WorldWar.TURN + i / WorldWar.CARAVANS
		local turn = math.floor(clock)
		local stage = 2 * turn + (if (clock - turn) / ARRIVE < 1 then 0 else 1)
		if stages[i] ~= stage then
			stages[i], changed = stage, true
		end
	end
	if not changed then return end
	battles, index, routes = {}, {}, {}
	local function battle(kind: string, location, field: boolean, pos: Vector2, attacker, sides: string?)
		if index[location.id] then return end
		local entry = { type = kind, location = location, field = field, pos = pos, attacker = attacker, sides = sides or attacker.region .. " attacks " .. location.region }
		index[location.id] = entry
		table.insert(battles, entry)
	end
	for _, l in permanent do
		battle(l.battles[1], l, false, l.pos, nearest(l))
	end
	for i, line in lines do
		-- Every front is always fighting, and every nation has one, so each is always at war with a neighbor.
		local turn = turns[i]
		local field = roll(i, turn, 2) < 0.6
		local place = if roll(i, turn, 3) < 0.5 then line.a else line.b
		if index[place.id] then place = if place == line.a then line.b else line.a end -- another front's battle is there
		battle(if roll(i, turn, 4) < 0.6 then "Clash" else "Carnage", place, field, if field then line.middle else place.pos, if place == line.a then line.b else line.a)
	end
	for i, stage in stages do
		local turn = stage // 2
		local to = free[1 + math.floor(roll(i, turn, 5) * #free)]
		local from = nearest(to)
		if stage % 2 == 0 then
			table.insert(routes, { i = i, turn = turn, from = from, to = to, facing = (to.pos - from.pos).Unit })
		else
			battle("Onslaught", to, false, to.pos, from, "Mercenaries hired by " .. from.region .. " attack " .. to.region)
		end
	end
end

-- Read-only snapshots. Replacing the lists on changes keeps older views valid.
function WorldWar.now(t: number)
	update(t)
	local caravans = table.create(#routes)
	for i, r in routes do
		local gone = (t / WorldWar.TURN + r.i / WorldWar.CARAVANS - r.turn) / ARRIVE
		caravans[i] = { from = r.from, to = r.to, pos = r.from.pos:Lerp(r.to.pos, gone), facing = r.facing }
	end
	return { armies = armies, battles = battles, caravans = caravans }
end

function WorldWar.at(id: string, t: number)
	update(t)
	return index[id]
end

-- What a server at `location` (none: the lobby) plays by turns: the battle the map shows there, or its own. pvp: those with two teams of heroes, if it has any.
function WorldWar.battles(location, t: number, pvp: boolean): { string }
	local fight = location and WorldWar.at(location.id, t)
	local all, out = if fight then { fight.type } else location and location.battles or Config.Onslaught.battles, {}
	for _, b in if pvp then all else {} do
		if table.find(Config.Pvp.battles, b) then
			table.insert(out, b)
		end
	end
	return if #out > 0 then out else all
end

-- The Location whose nation attacks this one: its battle's, or else its nearest neighbor.
function WorldWar.attacker(location, t: number)
	local battle = WorldWar.at(location.id, t)
	return if battle then battle.attacker else nearest(location)
end

function WorldWar.selfTest()
	assert(#WorldWar.battles(nil, 1.8e9, true) == #Config.Pvp.battles and WorldWar.battles(nil, 1.8e9, false) == Config.Onslaught.battles, "PVP leaves the Onslaught match out")
	local seen, load = {}, {}
	local nations = {}
	for _, l in Atlas.list do
		if not l.ruin then nations[l.region] = true end
	end
	for _, f in fronts do
		assert(#f == 4 and Atlas.byId[f[1]].region ~= Atlas.byId[f[2]].region, "a front is between two nations")
	end
	for turn = 0, 40 do
		local t = 1.8e9 + turn * 700
		local war, at, fighting = WorldWar.now(t), {}, {}
		for _, c in war.caravans do
			assert(not c.from.ruin and not c.to.ruin, "no caravan crosses the mountains")
		end
		for _, b in war.battles do
			assert(WorldWar.types[b.type] and not at[b.location.id], "one battle of a known type to a server")
			assert(not b.location.fixed or b.type == b.location.battles[1], "a Location with battles of its own keeps them")
			at[b.location.id], seen[b.type] = true, true
			assert(not Factions.atPeace(b.attacker.region, b.location.region), "the peace holds")
			assert(b.attacker.region ~= b.location.region and WorldWar.attacker(b.location, t) == b.attacker, "another nation attacks")
			if b.type ~= "Onslaught" and not b.location.fixed then -- a front
				fighting[b.location.region], fighting[b.attacker.region] = true, true
			end
			assert(WorldWar.at(b.location.id, t).type == b.type, "the server plays what the map shows")
		end
		for nation in nations do
			assert(fighting[nation], nation .. " is at war with a neighbor")
		end
		if turn == 0 then
			for _, a in war.armies do
				load[a.region] = (load[a.region] or 0) + 1
				assert(load[a.region] <= 3, "three fronts to a nation at most")
			end
		end
	end
	assert(seen.Onslaught and seen.Clash and seen.Carnage, "every match type turns up")
end

return WorldWar
