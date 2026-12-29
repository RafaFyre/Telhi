-- The warband: the creeps a player keeps between matches. Each kind below is hired once, for good, at the mercenary
-- market, and up to SLOTS of them are equipped for battle. Pure rules, self-checked; server/Warband.luau runs them and
-- client/WarbandView.luau shows them. Saved with the save slot (server/Standing.luau).
local Config = require(script.Parent.Config)
local Factions = require(script.Parent.Factions)
local Keywords = require(script.Parent.Keywords)
local WorldMap = require(script.Parent.WorldMap)

local WeaponRooms = require(script.Parent.WeaponRooms)
local Warband = {}

Warband.SLOTS = 8

-- The Caravan Fortress: the turtle your hub's tower rides (TurtleModel.caravan), smallest first.
Warband.FORTRESSES = { "Baby War Turtle", "Juvenile Shellrazer", "Adult Shellrazer", "Tarantula Morning", "Tarantula Night", "War Boar", "Warthog", "Black Cargo Pig", "Saddleback Cargo Pig", "Elder Shellrazer", "Dragon War Turtle", "Great Dragon War Turtle" }

-- How "How to hire" counts each kind of mission (Config.Missions).
Warband.missionNames = {
	stash = "Retrieve caches",
	hold = "Hold points",
	outpost = "Build outposts",
	sabotage = "Stop enemy outposts",
	assassinate = "Assassinate generals",
	champion = "Slay champions",
	miniboss = "Slay minibosses",
}

-- unit: its name and stats (Config.Enemies). count: how many creeps it brings. cost: Coin to hire it, once, for good.
-- hire, any mix of: at (a WorldMap Location the turtle must be at), mission and times (missions of that kind won in battle),
-- faction (a Factions id to be a member of).
-- shortcut: counts, costs and requirements are first guesses; tune them once people play it.
Warband.list = {
	{ unit = "Flea", count = 200, cost = 500, hire = { at = "glasshollow" } },
	{ unit = "Rifle Flea", count = 120, cost = 1000, hire = { at = "signalhill" } },
	{ unit = "Sword Flea", count = 160, cost = 750, hire = { at = "drownedmall" } },
	{ unit = "Flea Shielder", count = 120, cost = 750, hire = { at = "drownedmall" } },
	{ unit = "Ant Warrior", count = 140, cost = 1000, hire = { at = "kesh" } },
	{ unit = "Hired Bee Swordsman", count = 140, cost = 1000, hire = { at = "amberdeep" } },
	{ unit = "Flea Gunner", count = 140, cost = 1500, hire = { mission = "stash", times = 3 } },
	{ unit = "Flea Mortar", count = 60, cost = 1500, hire = { mission = "outpost", times = 3 } },
	{ unit = "War Snail", count = 40, cost = 2000, hire = { mission = "champion", times = 3 } },
	{ unit = "Ant Gunner", count = 120, cost = 1500, hire = { at = "kesh", mission = "sabotage", times = 2 } },
	{ unit = "Gnat Swarmer", count = 300, cost = 1500, hire = { faction = "flea" } },
	{ unit = "Thrall", count = 200, cost = 1500, hire = { at = "cinderveil", faction = "spider" } },
	{ unit = "Rat Trooper", count = 120, cost = 1500, hire = { at = "rustspires", faction = "rodent" } },
	{ unit = "Queensguard", count = 120, cost = 2000, hire = { at = "kesh", faction = "ant" } },
	{ unit = "Bee Guard", count = 60, cost = 2500, hire = { at = "amberdeep", mission = "champion", times = 2, faction = "bee" } },
	{ unit = "Ant Major", count = 50, cost = 3000, hire = { at = "kesh", mission = "assassinate", times = 3, faction = "ant" } },
	-- Super Creeps (the keyword, Units.luau): one at level 1, one more a level.
	{ unit = "Super Major", count = 1, cost = 5000, hire = { at = "kesh", mission = "miniboss", times = 3 } },
	{ unit = "Rumblebee", count = 1, cost = 5000, hire = { at = "amberdeep", mission = "miniboss", times = 3 } },
	{ unit = "Spider Lord", count = 1, cost = 5000, hire = { at = "cinderveil", mission = "miniboss", times = 3 } },
	{ unit = "Giant Rabbit", count = 1, cost = 5000, hire = { at = "rustspires", mission = "miniboss", times = 3 } },
	{ unit = "Flea Blademaster", count = 1, cost = 5000, hire = { at = "drownedmall", mission = "miniboss", times = 3 } },
}
Warband.LEVELS = 5 -- a Super Creep's highest

local units = {}
for _, u in Config.Enemies do
	units[u.name] = u
end
Warband.byId = {} -- by unit name
for _, c in Warband.list do
	local h = c.hire
	c.stats = assert(units[c.unit], "warband creep isn't in Config.Enemies: " .. c.unit)
	c.super = Keywords.has(c.stats, "Super Creep")
	assert(not Warband.byId[c.unit], "warband creep listed twice: " .. c.unit)
	assert(h.at or h.mission or h.faction, "warband creep can't be hired: " .. c.unit)
	assert(not h.at or WorldMap.byId[h.at], "unknown place to hire " .. c.unit)
	assert(not h.faction or Factions.byId[h.faction], "unknown faction to hire " .. c.unit)
	assert(not h.mission or (Warband.missionNames[h.mission] and Config.Missions[h.mission] and h.times), "bad mission to hire " .. c.unit)
	Warband.byId[c.unit] = c
end

-- What a creep does besides walk up and bite, for its card.
function Warband.abilities(stats): string
	local out = {}
	if stats.ranged then
		table.insert(out, "Ranged " .. stats.range)
	end
	if stats.splash then
		table.insert(out, "Splash " .. stats.splash)
	end
	if stats.ap > 0 then
		table.insert(out, "Pierce " .. stats.ap)
	end
	if Keywords.has(stats, "Flyer") then
		table.insert(out, "Flies (Vulnerable)")
	end
	if Keywords.climbs(stats) then
		table.insert(out, "Climbs")
	end
	return if #out > 0 then table.concat(out, ", ") else "None"
end

local unlockAll = Config.Warband.unlockAll

-- Whether a creep is this warband's to equip: hired, or everything is unlocked.
function Warband.owns(w, id: string): boolean
	return w.owned[id] == true or (unlockAll and Warband.byId[id] ~= nil)
end

-- equipped: a unit name per slot, "" for an empty one. levels: Super Creep -> its level, if past 1. missions: kind -> how many won. fortress: one of FORTRESSES.
function Warband.new()
	return { weapons = {}, fortress = "Juvenile Shellrazer", owned = {}, levels = {}, equipped = table.create(Warband.SLOTS, ""), missions = {} }
end

local RENAMED = { ["Hive Drone"] = "Hired Bee Swordsman", ["Bee Swordsman"] = "Hired Bee Swordsman" } -- old name in a save -> the creep it is now

-- A saved warband, checked field by field; anything missing or wrong is dropped.
function Warband.clean(saved: any)
	local w = Warband.new()
	if typeof(saved) ~= "table" then
		return w
	end
	if table.find(Warband.FORTRESSES, saved.fortress) then
		w.fortress = saved.fortress
	end
	w.weapons = WeaponRooms.clean(saved.weapons)
	if typeof(saved.owned) == "table" then
		for id in Warband.byId do
			w.owned[id] = saved.owned[id] == true or nil
		end
		for old, id in RENAMED do
			w.owned[id] = w.owned[id] or saved.owned[old] == true or nil
		end
	end
	if typeof(saved.levels) == "table" then
		for id, c in Warband.byId do
			local n = saved.levels[id]
			if c.super and typeof(n) == "number" and n >= 2 and n <= Warband.LEVELS then
				w.levels[id] = math.floor(n)
			end
		end
	end
	if typeof(saved.equipped) == "table" then
		for slot = 1, Warband.SLOTS do
			local id = saved.equipped[slot]
			id = RENAMED[id or ""] or id
			if typeof(id) == "string" and Warband.owns(w, id) and not table.find(w.equipped, id) then
				w.equipped[slot] = id
			end
		end
	end
	if typeof(saved.missions) == "table" then
		for kind in Warband.missionNames do
			local n = saved.missions[kind]
			if typeof(n) == "number" and n >= 1 and n < 1e9 then
				w.missions[kind] = math.floor(n)
			end
		end
	end
	return w
end

-- What it takes to hire a creep: a { text, ok } per requirement. at: the Location you're at; faction and coin: yours.
function Warband.needs(w, id: string, at: string?, faction: string?, coin: number): { { text: string, ok: boolean } }
	local h, cost = Warband.byId[id].hire, Warband.byId[id].cost
	local out = { { text = cost .. " Coin", ok = coin >= cost } }
	if h.at then
		table.insert(out, { text = "Be at " .. WorldMap.byId[h.at].name, ok = at == h.at })
	end
	if h.mission then
		local n = math.min(w.missions[h.mission] or 0, h.times)
		table.insert(out, { text = string.format("%s: %d / %d", Warband.missionNames[h.mission], n, h.times), ok = n >= h.times })
	end
	if h.faction then
		table.insert(out, { text = "Join the " .. Factions.byId[h.faction].name, ok = faction == h.faction })
	end
	return out
end

function Warband.canHire(w, id: string, at: string?, faction: string?, coin: number): boolean
	if not Warband.byId[id] or Warband.owns(w, id) then
		return false
	end
	for _, need in Warband.needs(w, id, at, faction, coin) do
		if not need.ok then
			return false
		end
	end
	return true
end

-- Puts an owned creep in `slot`, or the first empty one. One already equipped moves there, swapping with whoever has it.
function Warband.equip(w, id: string, slot: number?): boolean
	local to = slot or table.find(w.equipped, "")
	if not Warband.owns(w, id) or not to or w.equipped[to] == nil then
		return false
	end
	local from = table.find(w.equipped, id)
	if from then
		w.equipped[from] = w.equipped[to]
	end
	w.equipped[to] = id
	return true
end

function Warband.unequip(w, id: string): boolean
	local slot = id ~= "" and table.find(w.equipped, id)
	if slot then
		w.equipped[slot] = ""
	end
	return slot ~= false and slot ~= nil
end

-- How many a creep brings: a Super Creep one a level.
function Warband.count(w, id: string): number
	local c = Warband.byId[id]
	return if c.super then w.levels[id] or 1 else c.count
end

-- Moves an owned Super Creep `by` levels, 1 or -1. False if it can't go there.
-- shortcut: free, for testing (Rafa, 2026-12-29); charge for it here once levels have a price
function Warband.level(w, id: string, by: number): boolean
	local c = Warband.byId[id]
	if not (c and c.super and Warband.owns(w, id)) or by ~= 1 and by ~= -1 then
		return false
	end
	local to = Warband.count(w, id) + by
	if to < 1 or to > Warband.LEVELS then
		return false
	end
	w.levels[id] = to
	return true
end

-- How many of each equipped creep take the field with a hero who commands `cap`: all of them, or, when that's more than
-- cap, each kind's share of it, once every Super Creep has its place.
function Warband.field(w, cap: number): { [string]: number }
	local total, out = 0, {}
	for _, id in w.equipped do
		if id ~= "" and Warband.byId[id].super then
			out[id] = Warband.count(w, id)
			cap -= out[id]
		else
			total += if id ~= "" then Warband.byId[id].count else 0
		end
	end
	cap = math.max(0, cap)
	local before, given = 0, 0
	for _, id in w.equipped do
		if id ~= "" and not out[id] then
			before += Warband.byId[id].count
			local upTo = math.floor(before * math.min(1, cap / total) + 1e-6) -- running total, so the shares add up to cap
			out[id] = upTo - given
			given = upTo
		end
	end
	return out
end

-- Warband.field slot by slot, as they come: those in the first `first` slots with the player (own), the rest one a turtle.
function Warband.split(w, cap: number, first: number): { { id: string, n: number, own: boolean } }
	local field, out = Warband.field(w, cap), {}
	for slot, id in w.equipped do
		local n = field[id] or 0
		if n > 0 then
			table.insert(out, { id = id, n = n, own = slot <= first })
		end
	end
	return out
end

-- The creep to send next: the kind with the smallest share of `want` (Warband.field) in `have`; nil when all are out.
function Warband.next(want: { [string]: number }, have: { [string]: number }): string?
	local best, bestShare = nil, 1
	for id, n in want do
		local share = if n > 0 then (have[id] or 0) / n else 1
		if share < bestShare then
			best, bestShare = id, share
		end
	end
	return best
end

function Warband.selfTest()
	unlockAll = false -- the rules as they are without it
	local w = Warband.new()
	assert(Warband.canHire(w, "Flea", "glasshollow", nil, 500) and not Warband.canHire(w, "Flea", "kesh", nil, 500), "hired where it lives")
	assert(not Warband.canHire(w, "Flea", "glasshollow", nil, 499), "and paid for")
	assert(not Warband.canHire(w, "Flea", nil, nil, 500) and not Warband.canHire(w, "Nobody", "kesh", nil, 9000), "not on the road; not an unknown one")
	w.missions.assassinate = 3
	assert(Warband.canHire(w, "Ant Major", "kesh", "ant", 3000), "place, missions and faction together")
	assert(not Warband.canHire(w, "Ant Major", "kesh", "bee", 3000) and not Warband.canHire(w, "Ant Major", nil, "ant", 3000), "every one is needed")
	assert(not Warband.equip(w, "Flea"), "can't equip what you don't own")
	w.owned["Flea"], w.owned["Ant Major"] = true, true
	assert(not Warband.canHire(w, "Flea", "glasshollow", nil, 500), "hired once")
	assert(Warband.equip(w, "Flea") and Warband.equip(w, "Ant Major") and w.equipped[2] == "Ant Major", "first empty slot")
	assert(Warband.equip(w, "Flea", 2) and w.equipped[1] == "Ant Major" and w.equipped[2] == "Flea", "swaps")
	assert(not Warband.equip(w, "Flea", 9) and not Warband.equip(w, "Flea", 1.5), "no such slot")
	local all, some = Warband.field(w, 1000), Warband.field(w, 100)
	assert(all.Flea == 200 and all["Ant Major"] == 50, "everyone fits")
	assert(some.Flea == 80 and some["Ant Major"] == 20, "each kind's share of a small command")
	assert(Warband.next(some, { Flea = 80 }) == "Ant Major" and Warband.next(some, some) == nil, "whoever is missing most")
	local parts = Warband.split(w, 1000, 1)
	assert(#parts == 2 and parts[1].own and parts[1].n == 50 and parts[2].id == "Flea" and not parts[2].own, "slot 1 with you, slot 2 by turtle")
	local c = Warband.clean({ owned = { Flea = true, Nobody = true }, equipped = { "Nobody", "Flea", "Flea" }, missions = { stash = 2, hold = "x" } })
	assert(c.owned.Flea and not c.owned.Nobody and c.equipped[1] == "" and c.equipped[2] == "Flea" and c.equipped[3] == "", "junk dropped")
	local old = Warband.clean({ owned = { ["Hive Drone"] = true }, equipped = { "Hive Drone" } })
	assert(old.owned["Hired Bee Swordsman"] and old.equipped[1] == "Hired Bee Swordsman", "a renamed creep is kept")
	assert(c.missions.stash == 2 and not c.missions.hold and #c.equipped == Warband.SLOTS, "junk counts dropped")
	assert(Warband.clean({ fortress = "Tarantula Night" }).fortress == "Tarantula Night", "a Lobby Beast is kept")
	assert(c.fortress == "Juvenile Shellrazer" and Warband.clean({ fortress = "Baby War Turtle" }).fortress == "Baby War Turtle" and Warband.clean({ fortress = 3 }).fortress == "Juvenile Shellrazer", "a real fortress, or the War Turtle")
	assert(Warband.unequip(w, "Flea") and w.equipped[2] == "" and not Warband.unequip(w, "Flea") and not Warband.unequip(w, ""), "unequips once")
	assert(not Warband.level(w, "Rumblebee", 1), "can't level what you don't own")
	w.owned.Rumblebee = true
	assert(Warband.equip(w, "Flea", 1) and Warband.equip(w, "Rumblebee", 2) and Warband.field(w, 100).Rumblebee == 1 and Warband.field(w, 100).Flea == 99, "a Super Creep starts as one, whatever the share")
	assert(not Warband.level(w, "Rumblebee", -1) and not Warband.level(w, "Flea", 1) and not Warband.level(w, "Rumblebee", 3), "not under 1; only Super Creeps; one at a time")
	for _ = 2, Warband.LEVELS do
		assert(Warband.level(w, "Rumblebee", 1))
	end
	assert(not Warband.level(w, "Rumblebee", 1) and Warband.field(w, 1000).Rumblebee == 5 and Warband.clean(w).levels.Rumblebee == 5, "five at level 5, the most, and saved")
	assert(Warband.level(w, "Rumblebee", -1) and Warband.count(w, "Rumblebee") == 4, "and down again")
	assert(next(Warband.clean({ levels = { Rumblebee = 9, Flea = 3, ["Spider Lord"] = "x" } }).levels) == nil, "junk levels dropped")
	unlockAll = true
	assert(Warband.equip(Warband.new(), "Ant Major") and not Warband.equip(Warband.new(), "Nobody"), "unlocked: anyone real")
	unlockAll = Config.Warband.unlockAll
end

return Warband
