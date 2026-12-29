-- Onslaught has its own coordinate space. The original list and campaign saves stay separate.
local legacy = require(script.Parent.WorldMap)
local landOf = {} -- nation on the map -> the faction it is
for _, f in require(script.Parent.Factions).list do
	if f.land then
		landOf[f.land] = f.id
	end
end
local Atlas = {list = {}, byId = {}, travelScale = 0.15}

-- The nine kinds of Location (tools/build-onslaught-atlas.mjs gives each its own; client/AtlasView.luau draws them).
-- ground: how high it stands on the map: on dry land, low on a shore, or on the water itself.
Atlas.kinds = {
	megacity = { name = "Megacity", ground = 8, blurb = "A Telhi colony on the remains of a human city. A skyscraper to the Ancients is a mountain of streets to the Telhi." },
	hive = { name = "Hive City", ground = 8, blurb = "Billions of Telhi packed into one towering mound, the great capitals of the age." },
	city = { name = "City", ground = 8, blurb = "A regular city mound, neither as tall nor as dense as a hive city. Most are repurposed from the Ancients' residential neighborhoods." },
	town = { name = "Town", ground = 8, blurb = "A few clumps set up together. Less populated, with lots of room." },
	village = { name = "Village", ground = 8, blurb = "Scattered clumps, a long way from the rest of Telhi society." },
	hiveport = { name = "Bustling Water Port", ground = 2, blurb = "A hive city built on the shoreline." },
	port = { name = "Water Port", ground = 2, blurb = "A regular city built on a shore." },
	floating = { name = "Floating Town", ground = 0, blurb = "Some Telhi are blessed with surface tension. Their towns ride the water where sea beasts don't prowl." },
	gate = { name = "Gate to The Ruin", ground = 8, blurb = "One of the seven gates out of the Heartlands. The road past it is cut: mountains, and then the fog." },
}

for _, row in require(script.Parent.AtlasSites) do
	local id, x, z, region, tint, kind, name, bearing, pier, ruin = table.unpack(row)
	local kindOf = assert(Atlas.kinds[kind], "no such kind of Location: " .. kind)
	local location = if legacy.byId[id] then table.clone(legacy.byId[id]) else {
		id = id, name = name, heroes = 1, battles = {"Onslaught"},
		blurb = kindOf.blurb,
	}
	location.kind = kind
	location.fixed = legacy.byId[id] ~= nil -- its battles are its own: the wars (WorldWar.luau) leave it alone
	location.bearing = bearing -- which way a port's water or a gate's Ruin lies, from +x toward +z
	location.pier = pier -- how far off a port's water starts
	location.ground = kindOf.ground
	location.pos = Vector2.new(x,z)
	location.region = region
	location.faction = landOf[region] -- whose land it is, whoever has it in the campaign: they defend it (Sides.draw)
	location.ruin = ruin -- out past the mountain wall, under the fog
	location.tint = tint
	assert(not Atlas.byId[id], "Duplicate atlas site " .. id)
	Atlas.byId[id] = location
	table.insert(Atlas.list,location)
end
return Atlas
