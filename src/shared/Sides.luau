-- The two factions of a battle (Factions.luau), both out of FIELDED: ours defends the stash, theirs attacks it. The
-- faction whose land the city is on defends, and the one attacking it on the world map (WorldWar.attacker) attacks.
-- shortcut: a nation with no army of its own yet is stood in for by any other fielded faction; add it to FIELDED once
-- it has one. Off the map any two meet. When a faction draws itself it's a civil struggle: a rival house of its own
-- attacks, with the same troops. The Director draws them as
-- each battle starts; clients read the attributes BattleFaction (ours) and BattleEnemy (theirs).
local Config = require(script.Parent.Config)
local Factions = require(script.Parent.Factions)
local Rules = require(script.Parent.Rules)

local Sides = {}

local FIELDED = { "ant", "redant", "bee", "rodent" } -- the only factions in battles for now

-- Each faction's troops: { unit (Config.Enemies), the wave it's unlocked on, weight, rise }, as minWave, weight and rise
-- are for Config.Enemies. Each needs one for wave 1. per: not by weight but one in every so many of an army's troops
-- (Sides.pick): a flagbearer to a big block of 200, a captain to 2000.
-- shortcut: a faction short of kinds of its own fields others' (the Conclave's mind-controlled);
-- give it its own once they exist.
local ROSTERS = {
	ant = {
		{ "Ant Banner Bearer", 1, 0, per = Config.Field.big }, { "Ant Captain", 1, 0, per = Config.Field.huge },
		{ "Ant Warrior", 1, 10 }, { "Ant Gunner", 2, 4, 0.5 }, { "Queensguard", 3, 3, 1 },
		{ "Beetle Warrior", 3, 2, 0.4 }, { "War Snail", 4, 1, 0.3 }, { "Ant Major", 5, 1, 0.3 },
	},
	redant = { -- the same army in orange-red (Units.RED), with roaches for beetles
		{ "Red Ant Banner Bearer", 1, 0, per = Config.Field.big }, { "Red Ant Captain", 1, 0, per = Config.Field.huge },
		{ "Red Ant Warrior", 1, 10 }, { "Red Ant Gunner", 2, 4, 0.5 }, { "Red Queensguard", 3, 3, 1 },
		{ "Roach Warrior", 3, 2, 0.4 }, { "War Snail", 4, 1, 0.3 }, { "Red Ant Major", 5, 1, 0.3 },
	},
	bee = {
		{ "Bee Banner Bearer", 1, 0, per = Config.Field.big },
		{ "Bee Swordsman", 1, 10 }, { "Bee Gunner", 1, 4, 0.5 }, { "Bee Shielder", 2, 4, 0.8 }, { "Bee Skirmisher", 2, 3, 0.5 },
		{ "Bee Bombardier", 3, 1.5, 0.3 }, { "Bumblebee Brawler", 3, 1, 0.3 }, { "Bumblebee Smasher", 4, 1, 0.3 },
		{ "Bumblebee Melta", 4, 0.7, 0.2 }, { "Bumblebee AntiArmor", 5, 0.5, 0.2 },
	},
	flea = {
		{ "Flea", 1, 10 }, { "Sword Flea", 2, 5, 1 }, { "Gnat Swarmer", 2, 4 }, { "Rifle Flea", 3, 3, 0.5 },
		{ "Flea Shielder", 3, 4, 1 }, { "Flea Gunner", 4, 3, 0.6 }, { "Flea Mortar", 6, 1, 0.3 },
	},
	spider = { { "Thrall", 1, 10 }, { "Hungry Bug", 2, 3 }, { "Flea Gunner", 2, 4, 0.5 }, { "Ant Warrior", 3, 3, 0.8 }, { "War Snail", 5, 1, 0.4 } },
	-- shortcut: no flagbearer or captain, and no frames for the far view (client/BugFrames.luau): they show as dots there.
	rodent = {
		{ "Axe Mouse", 1, 10 }, { "Rat Trooper", 1, 4, 0.8 }, { "Rabbit Swordsman", 2, 4, 0.8 },
		{ "Rabbit Berserker", 3, 3, 0.5 }, { "Rabbit Mauler", 4, 1, 0.3 },
	},
}

-- What else a side fields of its own kind: its mission engineers and the enemy heroes it sends. The rest field the fleas' and the ant.
local CREW = {
	ant = { engineer = "Ant Engineer" },
	redant = { engineer = "Red Ant Engineer", hero = "Red Enemy Hero" },
	bee = { engineer = "Bee Engineer", hero = "Enemy Bee Hero" },
	rodent = { engineer = "Rodent Engineer", hero = "Enemy Rodent Hero" },
}

local units = {}
for _, u in Config.Enemies do
	units[u.name] = u
end

-- id -> { id, name, the (its name in a sentence), rebels (the same side as its rival house), general, engineer, hero (their stats), pool (its whole roster, for Rules.pick), line (the same without stash-only bugs, for troops in ranks) }
local sides = {}
for _, f in Factions.list do
	local crew = CREW[f.id] or {}
	local side = {
		id = f.id, name = f.name, the = "the " .. f.name, pool = {}, line = {}, general = Config.Generals[f.id] or Config.General,
		engineer = assert(units[crew.engineer or "Engineer Flea"]), hero = assert(units[crew.hero or "Enemy Hero"]),
	}
	for _, r in assert(ROSTERS[f.id], "no troops for faction " .. f.id) do
		local s = table.clone(assert(units[r[1]], "troops not in Config.Enemies: " .. r[1]))
		s.minWave, s.weight, s.rise, s.per = r[2], r[3], r[4], r.per
		table.insert(side.pool, s)
		if not s.stashOnly then
			table.insert(side.line, s)
		end
	end
	assert(Rules.pick(side.line, 1, 0), f.id .. " needs a troop for wave 1")
	if f.house then
		side.rebels = table.clone(side)
		side.rebels.name, side.rebels.the = f.house, f.house
	end
	sides[f.id] = side
end

Sides.byId = sides

-- The next troop of `army` (any table; it keeps the count) from `pool`: whoever is due one in every `per`, else by weight.
function Sides.pick(army, pool, wave: number, roll: number)
	army.picked = (army.picked or 0) + 1
	for _, s in pool do
		if s.per and army.picked % s.per == s.per // 2 then -- (// 2: half an army's worth brings its first, and the two kinds never fall together)
			return s
		end
	end
	return Rules.pick(pool, wave, roll)
end

-- The battle's, on the server.
Sides.ours, Sides.theirs = sides.ant, sides.bee

local function armyOf(location): string?
	return if location and table.find(FIELDED, location.faction) then location.faction else nil
end
local function any(roll: number, but: string?): string
	local pool = {}
	for _, id in FIELDED do
		if id ~= but then
			table.insert(pool, id)
		end
	end
	return pool[math.floor(roll * #pool) + 1]
end

-- city, attacker: the Location fought over and the one the attack comes from (OnslaughtAtlas), nil off the map.
-- a, b: rolls in [0, 1).
function Sides.draw(city, attacker, a: number, b: number)
	local foe = armyOf(attacker)
	local ours = armyOf(city) or any(a, foe)
	local theirs = foe or any(b, if city then ours else nil)
	Sides.ours, Sides.theirs = sides[ours], if theirs == ours then sides[ours].rebels else sides[theirs]
end

do
	local army, came = {}, {}
	for i = 1, 4000 do
		local s = Sides.pick(army, sides.ant.line, 5, (i % 97) / 97)
		came[s.name] = (came[s.name] or 0) + 1
	end
	assert(came["Ant Banner Bearer"] == 20 and came["Ant Captain"] == 2, "a flagbearer to 200 and a captain to 2000")
	for id, kin in { ant = { "Ant", "Beetle Warrior", "War Snail" }, redant = { "Ant", "Roach Warrior", "War Snail" }, bee = { "Bee", "Bee" }, rodent = { "Mammal" } } do
		for _, s in sides[id].pool do
			assert(table.find(s.keywords, kin[1]) or table.find(kin, s.name), id .. "s field only their own: " .. s.name)
			assert(not table.find(s.keywords, "Ant") or (s.name:sub(1, 4) == "Red ") == (id == "redant"), "red ants fight for the red empire, black for the black: " .. s.name)
		end
	end
	for _, id in FIELDED do
		for i, foe in FIELDED do
			Sides.draw({ faction = id }, { faction = foe }, 0.999, 0)
			assert(Sides.ours.id == id and Sides.theirs.id == foe, "the land's faction defends, the one attacking attacks")
			for _, r in { 0, 0.5, 0.999 } do
				Sides.draw({ faction = id }, {}, r, r)
				assert(Sides.ours.id == id and Sides.theirs.id ~= id, "a stand-in attacks, never the defender")
				Sides.draw({ faction = "spider" }, { faction = id }, r, r)
				assert(Sides.theirs.id == id and Sides.ours.id ~= id, "a stand-in defends, never the attacker")
				Sides.draw({}, {}, r, r)
				assert(Sides.ours ~= Sides.theirs and Sides.ours.id ~= Sides.theirs.id, "two stand-ins differ")
			end
			Sides.draw(nil, nil, (table.find(FIELDED, id) - 1) / #FIELDED, (i - 1) / #FIELDED)
			assert(Sides.ours.id == id and Sides.theirs.id == foe, "off the map any two meet")
			assert(Sides.theirs.name == (if foe == id then Factions.byId[id].house else Factions.byId[foe].name), "a civil struggle is against a rival house")
		end
	end
	Sides.ours, Sides.theirs = sides.ant, sides.bee
end

return Sides
