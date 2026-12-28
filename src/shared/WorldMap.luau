-- The Locations on the world map. Each one is its own Roblox server (see server/Cities.luau).
-- pos (on the map's ground plane, roughly -110..110 by -70..70) decides which Locations link in campaigns.
-- Its look is the model Models/Maps/WorldMap/Locations/<id>; keep that model at the same spot.
-- battles (optional): the battle types its server takes turns at, instead of Config.Onslaught.battles.
-- faction (Factions.luau): that faction's home, open to all; winning a battle there aids the faction.
local WorldMap = {}

WorldMap.list = {
	{ id = "glasshollow", name = "Glasshollow", kind = "city", pos = Vector2.new(-70, -35), heroes = 1, battles = { "Onslaught" },
		blurb = "Shattered glass towers, where the old humans stacked themselves into the sky." },
	{ id = "rustspires", faction = "rodent", name = "The Rust Spires", kind = "city", pos = Vector2.new(15, -45), heroes = 2, battles = { "Clash" },
		blurb = "300,000-soldier Clash. A forest of corroded pylons humming with leftover current." },
	{ id = "drownedmall", faction = "flea", name = "The Drowned Mall", kind = "city", pos = Vector2.new(75, 20), heroes = 1,
		blurb = "Half-sunk halls full of plastic treasure and things that bite." },
	{ id = "signalhill", name = "Signal Hill", kind = "city", pos = Vector2.new(-20, 40), heroes = 2,
		blurb = "A dead radio mast. Whoever holds it sees the whole valley." },
	{ id = "kesh", faction = "ant", name = "Mound of Kesh", kind = "hive", pos = Vector2.new(-95, 35), heroes = 1,
		blurb = "An ancient hive grown through a buried highway." },
	{ id = "amberdeep", faction = "bee", name = "Amberdeep Hive", kind = "hive", pos = Vector2.new(55, -5), heroes = 2,
		blurb = "Its walls are sap, and its larders are the richest in the ruins." },
	{ id = "cinderveil", faction = "spider", name = "Cinderveil Hive", kind = "hive", pos = Vector2.new(95, -50), heroes = 1, battles = { "Clash" }, grandClash = true,
		blurb = "3,000,000-soldier Clash. Built in the ash of the last fire. Nothing grows here but the hive." },
}

WorldMap.byId = {}
for _, location in WorldMap.list do
	assert(not WorldMap.byId[location.id], "duplicate Location id " .. location.id)
	WorldMap.byId[location.id] = location
	assert(not location.faction or require(script.Parent.Factions).byId[location.faction], "unknown faction on Location " .. location.id)
end

return WorldMap
