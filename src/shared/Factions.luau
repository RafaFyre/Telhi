-- Onslaught's factions. Each player save (server/Standing.luau) keeps a standing with every faction, -100 to +100;
-- at JOIN or more you can join one. Members may enter its home (a members-only Location, WorldMap.luau) and pick its
-- heroes (Heroes.luau `faction`), who bring its units (Config.Enemies). Winning a battle at a faction's Location aids it:
-- +AID with it, -AID/2 with each of its rivals. Lore text lives in Lore.luau.
local Factions = {}

Factions.MIN, Factions.MAX, Factions.JOIN = -100, 100, 0
Factions.AID = 10
Factions.SAVES = 3 -- save slots per player

-- house: who rises against it in a civil struggle (Sides.luau); every faction that fields armies needs one.
-- land: its nation on the Onslaught map (AtlasSites.luau): every Location there is its own to defend (OnslaughtAtlas.luau).
-- peace: it's at war with its rivals only: no other nation on the map ever attacks it, nor it them (Factions.atPeace, WorldWar.luau).
-- symbol: an emoji stand-in for the faction's emblem (shortcut: swap in ImageLabel art when it exists).
Factions.list = {
	{
		id = "ant", name = "Black Ant Empire", house = "House Cindermaw", land = "Black Ant Empire", symbol = "🐜", color = Color3.fromRGB(60, 50, 60),
		rule = "Empire: a High Queen over lesser queens",
		members = "Every insect is welcome",
		blurb = "The oldest power in the ruins. The Empire takes in any insect who will serve, and its lesser queens hold the provinces in the High Queen's name.",
		rivals = { "spider", "rodent", "redant" },
	},
	{
		id = "redant", name = "Red Ant Empire", house = "House Emberjaw", land = "Red Ant Empire", symbol = "🔥", color = Color3.fromRGB(230, 88, 26),
		rule = "Empire: a rival queen and her marshals",
		members = "Red ants, and the roaches who march with them",
		blurb = "The black ants' oldest enemy, and their nearest kin. The red ants broke from the High Queen long ago, and roaches fight in their line where the black ants field beetles.",
		rivals = { "ant" },
	},
	{
		id = "bee", name = "Bee Kingdom", house = "House Goldthorn", land = "Bee Kingdom", symbol = "🐝", color = Color3.fromRGB(230, 180, 30),
		rule = "Monarchy: one queen and a royal family; the greater houses rule the hives",
		members = "Bees only, for the most part",
		blurb = "Every bee can fly, and the Hive never lets anyone forget it. It will fight beside allies without a second thought, but its alliances are fragile these days.",
		rivals = { "spider", "rodent" },
	},
	{
		-- (id: from when they were the Flea Nomads; saves know it by that)
		id = "flea", name = "Flea League", house = "House Quickbite", land = "Flea League", symbol = "🦟", color = Color3.fromRGB(150, 90, 60),
		rule = "Democracy: an elected council",
		members = "Fleas, roaches, mice and rats",
		blurb = "Most insects and mammals hate each other. In the League they share a council, a harbor and a front line, and it has made its peace with the nations of both. Only the Conclave, with no use for a peace it didn't weave, still comes for it.",
		rivals = { "spider" }, peace = true,
	},
	{
		id = "spider", name = "Spider Conclave", house = "House Palethread", land = "Spider Conclave", symbol = "🕷️", color = Color3.fromRGB(110, 40, 120),
		rule = "A web of dictatorships",
		members = "Spiders, and whoever they can use",
		blurb = "Many dictators, many hands, one web. The Conclave rules by manipulation and mind control, and its threads reach the wheels of every other society.",
		rivals = { "ant", "bee", "flea" },
	},
	{
		id = "rodent", name = "Rodent Republic", house = "House Greywhisker", land = "Rodent Republic", symbol = "🐀", color = Color3.fromRGB(120, 120, 130),
		rule = "A republic in name only",
		members = "Rodents; few kinds, and no flea equivalents",
		blurb = "Smaller in number and kind than the insect powers, the Republic makes up for it with tech. Its expansion has ruffled a lot of feathers.",
		rivals = { "ant", "bee" },
	},
}

Factions.byId = {}
for _, f in Factions.list do
	Factions.byId[f.id] = f
end
for _, f in Factions.list do
	for _, r in f.rivals do
		assert(Factions.byId[r] and r ~= f.id, "bad rival " .. r .. " of " .. f.id)
	end
end

-- Whether two nations on the map (their names there) never fight: one keeps the peace, and the other isn't its rival.
function Factions.atPeace(a: string, b: string): boolean
	for _, f in Factions.list do
		if f.peace and (f.land == a or f.land == b) then
			for _, r in f.rivals do
				if Factions.byId[r].land == (if f.land == a then b else a) then
					return false
				end
			end
			return true
		end
	end
	return false
end

-- A fresh save slot: neutral with everyone, in no faction.
function Factions.newSlot(): { standing: { [string]: number }, faction: string? }
	local standing = {}
	for _, f in Factions.list do
		standing[f.id] = 0
	end
	return { standing = standing, faction = nil }
end

local function add(slot, id: string, n: number)
	slot.standing[id] = math.clamp((slot.standing[id] or 0) + n, Factions.MIN, Factions.MAX)
end

-- Aid faction `id` by n: +n with it, -n/2 with its rivals. Falling below 0 with your own faction expels you.
function Factions.aid(slot, id: string, n: number)
	add(slot, id, n)
	for _, r in Factions.byId[id].rivals do
		add(slot, r, -n / 2)
	end
	if slot.faction and slot.standing[slot.faction] < 0 then
		slot.faction = nil
	end
end

function Factions.canJoin(slot, id: string): boolean
	return Factions.byId[id] ~= nil and slot.faction ~= id and (slot.standing[id] or 0) >= Factions.JOIN
end

do
	assert(Factions.atPeace("Flea League", "Rodent Republic") and Factions.atPeace("Beetle Union", "Flea League"), "the League is at peace with insects and mammals")
	assert(not Factions.atPeace("Flea League", "Spider Conclave") and not Factions.atPeace("Spider Conclave", "Flea League") and not Factions.atPeace("Bee Kingdom", "Rodent Republic"), "but not the Conclave, nor they with each other")
	local s = Factions.newSlot()
	Factions.aid(s, "bee", 60)
	assert(s.standing.bee == 60 and s.standing.spider == -30 and s.standing.ant == 0, "aid raises it, lowers rivals")
	assert(Factions.canJoin(s, "bee") and Factions.canJoin(s, "ant") and not Factions.canJoin(s, "spider"), "join at JOIN or more")
	s.faction = "bee"
	Factions.aid(s, "spider", 100)
	assert(s.standing.bee == 10 and s.faction == "bee", "still a member at 10")
	Factions.aid(s, "spider", 40)
	assert(s.standing.bee == -10 and s.faction == nil and s.standing.spider == 100, "expelled below 0; capped at MAX")
end

return Factions
