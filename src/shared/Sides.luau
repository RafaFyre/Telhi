-- The two factions of a battle (Factions.luau): ours defends the stash, theirs, one of its rivals, attacks it. A place
-- that is some faction's home is defended by that faction, anywhere else by any of them. The Director draws them as
-- each battle starts; clients read the attributes BattleFaction (ours) and BattleEnemy (theirs).
local Config = require(script.Parent.Config)
local Factions = require(script.Parent.Factions)
local Rules = require(script.Parent.Rules)

local Sides = {}

-- Each faction's troops: { unit (Config.Enemies), the wave it's unlocked on, weight, rise }, as minWave, weight and rise
-- are for Config.Enemies. Each needs one for wave 1.
-- shortcut: a faction short of kinds of its own fields others' (the bees' allies, the Conclave's mind-controlled);
-- give it its own once they exist.
local ROSTERS = {
	ant = { { "Ant Warrior", 1, 10 }, { "Ant Gunner", 2, 4, 0.5 }, { "Queensguard", 3, 3, 1 }, { "Ant Major", 5, 1, 0.3 } },
	bee = { { "Hive Drone", 1, 10 }, { "Rifle Flea", 2, 4, 0.5 }, { "Bee Guard", 4, 2, 0.5 } },
	flea = {
		{ "Flea", 1, 10 }, { "Sword Flea", 2, 5, 1 }, { "Gnat Swarmer", 2, 4 }, { "Rifle Flea", 3, 3, 0.5 },
		{ "Flea Shielder", 3, 4, 1 }, { "Flea Gunner", 4, 3, 0.6 }, { "Flea Mortar", 6, 1, 0.3 },
	},
	spider = { { "Thrall", 1, 10 }, { "Hungry Bug", 2, 3 }, { "Flea Gunner", 2, 4, 0.5 }, { "Ant Warrior", 3, 3, 0.8 }, { "War Snail", 5, 1, 0.4 } },
	rodent = { { "Rat Brawler", 1, 8 }, { "Rat Trooper", 1, 4, 0.8 } },
}

local units = {}
for _, u in Config.Enemies do
	units[u.name] = u
end

-- id -> { id, name, pool (its whole roster, for Rules.pick), line (the same without stash-only bugs, for troops in ranks) }
local sides = {}
for _, f in Factions.list do
	local side = { id = f.id, name = f.name, pool = {}, line = {} }
	for _, r in assert(ROSTERS[f.id], "no troops for faction " .. f.id) do
		local s = table.clone(assert(units[r[1]], "troops not in Config.Enemies: " .. r[1]))
		s.minWave, s.weight, s.rise = r[2], r[3], r[4]
		table.insert(side.pool, s)
		if not s.stashOnly then
			table.insert(side.line, s)
		end
	end
	assert(Rules.pick(side.line, 1, 0), f.id .. " needs a troop for wave 1")
	assert(#f.rivals > 0, f.id .. " needs a rival to attack it")
	sides[f.id] = side
end

-- The battle's, on the server.
Sides.ours, Sides.theirs = sides.ant, sides.spider

-- home: the faction whose place it is, nil for no one's. a, b: rolls in [0, 1).
function Sides.draw(home: string?, a: number, b: number)
	local ours = home or Factions.list[math.floor(a * #Factions.list) + 1].id
	local rivals = Factions.byId[ours].rivals
	Sides.ours, Sides.theirs = sides[ours], sides[rivals[math.floor(b * #rivals) + 1]]
end

do
	for _, f in Factions.list do
		for _, b in { 0, 0.5, 0.999 } do
			Sides.draw(f.id, 0, b)
			assert(Sides.ours.id == f.id and Sides.theirs.id ~= f.id, "its home's faction defends, another attacks")
		end
	end
	Sides.draw(nil, 0.999, 0)
	assert(Sides.ours.id == Factions.list[#Factions.list].id, "no one's place: any faction defends")
end

return Sides
