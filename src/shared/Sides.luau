-- The two factions of a battle (Factions.luau), both out of FIELDED: ours defends the stash, theirs attacks it. A place
-- that is a fielded faction's home is defended by that faction, anywhere else by any of them. When a faction draws
-- itself it's a civil struggle: a rival house of its own attacks, with the same troops. The Director draws them as
-- each battle starts; clients read the attributes BattleFaction (ours) and BattleEnemy (theirs).
local Config = require(script.Parent.Config)
local Factions = require(script.Parent.Factions)
local Rules = require(script.Parent.Rules)

local Sides = {}

local FIELDED = { "ant", "bee" } -- the only factions in battles for now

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
	rodent = { { "Rat Brawler", 1, 8 }, { "Rat Trooper", 1, 4, 0.8 } },
}

-- What else a side fields of its own kind: its mission engineers and the enemy heroes it sends. The rest field the fleas' and the ant.
local CREW = {
	ant = { engineer = "Ant Engineer" },
	bee = { engineer = "Bee Engineer", hero = "Enemy Bee Hero" },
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

-- home: the faction whose place it is, nil for no one's. a, b: rolls in [0, 1).
function Sides.draw(home: string?, a: number, b: number)
	local ours = if table.find(FIELDED, home) then home else FIELDED[math.floor(a * #FIELDED) + 1]
	local theirs = FIELDED[math.floor(b * #FIELDED) + 1]
	Sides.ours, Sides.theirs = sides[ours], if theirs == ours then sides[ours].rebels else sides[theirs]
end

do
	local army, came = {}, {}
	for i = 1, 4000 do
		local s = Sides.pick(army, sides.ant.line, 5, (i % 97) / 97)
		came[s.name] = (came[s.name] or 0) + 1
	end
	assert(came["Ant Banner Bearer"] == 20 and came["Ant Captain"] == 2, "a flagbearer to 200 and a captain to 2000")
	for id, kin in { ant = { "Ant", "Beetle Warrior", "War Snail" }, bee = { "Bee", "Bee" } } do
		for _, s in sides[id].pool do
			assert(table.find(s.keywords, kin[1]) or table.find(kin, s.name), id .. "s field only their own: " .. s.name)
		end
	end
	for _, id in FIELDED do
		for i, foe in FIELDED do
			Sides.draw(id, 0, (i - 1) / #FIELDED)
			assert(Sides.ours.id == id and Sides.theirs.id == foe, "its home's faction defends, any attacks")
			assert(Sides.theirs.name == (if foe == id then Factions.byId[id].house else Factions.byId[foe].name), "a civil struggle is against a rival house")
		end
	end
	for _, home in { "spider", false } do
		Sides.draw(home or nil, 0.999, 0)
		assert(Sides.ours.id == "bee" and Sides.theirs.id == "ant", "anywhere else: any fielded faction defends")
	end
	Sides.ours, Sides.theirs = sides.ant, sides.bee
end

return Sides
