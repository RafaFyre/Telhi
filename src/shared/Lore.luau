-- The lore book (client/LoreBook.luau): four sections of { title, text } entries. Factions and Locations are built
-- from Factions.luau and WorldMap.luau so they stay in step; History and the leaders are written here.
local Factions = require(script.Parent.Factions)
local WorldMap = require(script.Parent.WorldMap)
local Atlas = require(script.Parent.OnslaughtAtlas)
local Heroes = require(script.Parent.Heroes)

local Lore = {}

local history = {
	{ title = "The Long Quiet", text = "Humanity has been gone for thousands of years. Their towers still stand, cracked and humming, and the ruins they left are the whole world now." },
	{ title = "The Telhi", text = "In the quiet, the bugs built civilisations of their own: the Telhi. Hives grew through buried highways, cities rose in shattered glass, and the old humans' wires became the Telhi's sidewalks in the air." },
	{ title = "The Swarm", text = "Not every bug wanted a city. The Swarm is hunger with legs: endless waves that march on any stash of food they can smell. Every Telhi power has bled holding its larders against it." },
	{ title = "The Six Powers", text = "Six powers rose from the ruins: the Black Ant Empire, the Red Ant Empire, the Bee Kingdom, the Flea League, the Spider Conclave and the Rodent Republic. They fight the Swarm, and when the Swarm is quiet, they fight each other." },
	{ title = "Fragile Alliances", text = "Heroes who fight in a power's territory earn its trust, and its rivals' suspicion. Earn enough and a power will take you in: its gates open, and its champions march with you." },
}

local leaders = {
	{ title = "The High Queen", text = "Sovereign of the Black Ant Empire. She rules through her lesser queens, and she has never turned away an insect who would serve." },
	{ title = "The Red Queen", text = "Sovereign of the Red Ant Empire. Her line broke from the High Queen's long ago, and she means to see it outlast her." },
	{ title = "The Queen of the Hive", text = "Sole queen of the Bee Kingdom. Her royal family and the greater houses rule the hives in her name, and none of them forget that every bee can fly." },
	{ title = "The League Council", text = "The elected voice of the Flea League: fleas and roaches on one side of the table, mice and rats on the other. It argues long and votes loud, and nobody has bitten anybody in years." },
	{ title = "The Conclave", text = "No one rules the Spider Conclave, and everyone does. Its dictators pull each other's strings as readily as yours." },
	{ title = "The First Senator", text = "Head of the Rodent Republic, in name. The Republic votes, and somehow always votes to expand." },
}

local function factionEntries()
	local out = {}
	for _, f in Factions.list do
		table.insert(out, { title = f.symbol .. "  " .. f.name, text = f.blurb .. "\n\nGovernment: " .. f.rule .. ".\nMembers: " .. f.members .. "." })
	end
	return out
end

local function characterEntries()
	local out = table.clone(leaders)
	for _, h in Heroes.list do
		local f = h.faction and Factions.byId[h.faction]
		local text = h.title .. (if f then ", a champion of the " .. f.name .. ". Only its members may lead them." else ", a hero of the Telhi.")
		table.insert(out, { title = h.name, text = text })
	end
	return out
end

local function placeEntries()
	local out = {}
	for _, location in WorldMap.list do
		local f = Factions.byId[Atlas.byId[location.id].faction or ""]
		local text = location.blurb .. (if f then "\n\nHome of the " .. f.name .. ". Open to all." else "\n\nOpen to all.")
		table.insert(out, { title = location.name, text = text })
	end
	for _, id in { "megacity", "hive", "city", "town", "village", "hiveport", "port", "floating", "gate" } do
		table.insert(out, { title = Atlas.kinds[id].name, text = Atlas.kinds[id].blurb })
	end
	-- Every country on the world map, with the names of its Locations.
	local names, order = {}, {}
	for _, location in Atlas.list do
		if not names[location.region] then
			names[location.region] = {}
			table.insert(order, location.region)
		end
		table.insert(names[location.region], location.name .. " (" .. Atlas.kinds[location.kind].name .. ")")
	end
	for _, region in order do
		table.insert(out, { title = region, text = table.concat(names[region], ", ") .. "." })
	end
	return out
end

Lore.sections = {
	{ name = "History", entries = history },
	{ name = "Factions", entries = factionEntries() },
	{ name = "Characters", entries = characterEntries() },
	{ name = "Locations", entries = placeEntries() },
}

return Lore
