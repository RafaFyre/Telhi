-- Unit keywords: what a unit or hero is (one type), how big (one size), and any roles. Each unit in Units.luau, the General
-- (Config) and each hero in Heroes.luau lists its own in `keywords`. Game code asks Keywords.has(unit, "Insect").
-- What they do so far: Insect, Reptile and Mollusk units can climb every surface (walls, roofs, ceilings, wires;
-- docs/mobility-plan.md). What the roles make a unit do is in Traits.luau.
local Keywords = {}

Keywords.TYPES = { "Insect", "Mammal", "Robot", "Reptile", "Mollusk" }
Keywords.SIZES = { "Small", "Medium", "Large", "Huge", "Gargantuan", "Kaiju" }
Keywords.ROLES = {
	"Armored",
	"Heavily Armored",
	"Sieger",
	"Gunner", -- medium-ranged
	"Runner", -- after attacking it pulls away and recharges; a Gunner Runner repositions instead
	"Sniper",
	"Artillery",
	"Cavalry",
	"Shocktroop",
	"Mortar",
	"Flyer", -- can fly, when its general has it fly (Traits); it never climbs
	"Flanker", -- goes round the enemy's line to what's behind it
	"Bomber", -- flies high over the enemy and drops its shells
	"Miniboss", -- its faction's champion: one for every 2000 or so of its troops (Sides.luau), never by weight
	"Super Creep", -- a player's creep that acts like a mini hero (Rafa, 2026-12-29): single digits, one per level (Warband.luau), always live in its hero's guard (Wing.creep)
	-- Kin and rank (the bee and ant heroes, Heroes.luau): Royal Will spares Bee and Royalty; Royal Presence and Royal
	-- Claim work on Ant.
	"Bee",
	"Ant",
	"Royalty",
	"Monstrum", -- a wild animal, without the human mind and ways of the Telhi: the Dragonfly
	-- Vulnerable: shooters reach it from 3 times as far. A unit has it while it's in the air (Bugs.aloft, Traits.exposed),
	-- not in its list.
	"Vulnerable", -- and worn out: a hero has it only for a while (Kingswrath's third charge, Abilities)
}

local group = {} -- keyword -> "type", "size" or "role"
for name, list in { type = Keywords.TYPES, size = Keywords.SIZES, role = Keywords.ROLES } do
	for _, k in list do
		group[k] = name
	end
end

local sets = setmetatable({}, { __mode = "k" }) -- a unit's keyword list -> set of its keywords

function Keywords.has(unit, keyword: string): boolean
	if not group[keyword] then -- (not assert: its message would be built on every call, and this runs per bug per tick)
		error("not a keyword: " .. keyword, 2)
	end
	local list = unit.keywords
	if not list then
		return false
	end
	local set = sets[list]
	if not set then
		set = {}
		for _, k in list do
			set[k] = true
		end
		sets[list] = set
	end
	return set[keyword] == true
end

-- Climbs walls, roofs, ceilings and wires. Not a Gargantuan one (the War Turtle): too heavy.
local climbers = setmetatable({}, { __mode = "k" }) -- a unit's keyword list -> whether it climbs: asked per bug per tick
function Keywords.climbs(unit): boolean
	local list = unit.keywords
	local known = list and climbers[list]
	if known ~= nil then
		return known
	end
	local climbs = not Keywords.has(unit, "Gargantuan") and not Keywords.has(unit, "Flyer") and (Keywords.has(unit, "Insect") or Keywords.has(unit, "Reptile") or Keywords.has(unit, "Mollusk"))
	if list then
		climbers[list] = climbs
	end
	return climbs
end

-- Every keyword known, exactly one type and one size.
function Keywords.check(name: string, list: { string }?)
	assert(list, name .. " needs keywords (a type and a size, see Keywords.luau)")
	local count = { type = 0, size = 0, role = 0 }
	for _, k in list do
		local g = assert(group[k], name .. ": unknown keyword " .. tostring(k))
		count[g] += 1
	end
	assert(count.type == 1 and count.size == 1, name .. " needs exactly one type and one size keyword")
end

do
	local flea, lizard = { keywords = { "Insect", "Small" } }, { keywords = { "Reptile", "Large", "Heavily Armored" } }
	assert(Keywords.has(flea, "Small") and not Keywords.has(flea, "Armored"), "has reads the list")
	assert(not Keywords.climbs({ keywords = { "Reptile", "Gargantuan" } }), "a war turtle stays on the ground")
	assert(not Keywords.climbs({ keywords = { "Insect", "Medium", "Flyer" } }), "a flyer goes over, not up")
	assert(Keywords.climbs(flea) and Keywords.climbs(lizard) and Keywords.climbs({ keywords = { "Mollusk", "Large" } }) and not Keywords.climbs({ keywords = { "Robot", "Huge" } }), "insects, reptiles and mollusks climb")
end

return Keywords
