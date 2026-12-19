-- Unit keywords: what a unit or hero is (one type), how big (one size), and any roles. Each unit in Config (Enemies,
-- General) and each hero in Heroes.luau lists its own in `keywords`. Game code asks Keywords.has(unit, "Insect").
-- What they do so far: Insect, Reptile and Mollusk units can climb every surface (walls, roofs, ceilings, wires;
-- docs/mobility-plan.md). The rest are tags to build on.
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
	-- Kin and rank (the bee and ant heroes, Heroes.luau): Royal Will spares Bee and Royalty; Royal Presence and Royal
	-- Claim work on Ant.
	"Bee",
	"Ant",
	"Royalty",
	"Vulnerable", -- worn out: a hero has it only for a while (Kingswrath's third charge, Abilities)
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
function Keywords.climbs(unit): boolean
	return not Keywords.has(unit, "Gargantuan") and (Keywords.has(unit, "Insect") or Keywords.has(unit, "Reptile") or Keywords.has(unit, "Mollusk"))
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
	local Config = require(script.Parent.Config)
	Keywords.check(Config.General.name, Config.General.keywords)
	for _, u in Config.Enemies do
		Keywords.check(u.name, u.keywords)
	end
	local flea, lizard = { keywords = { "Insect", "Small" } }, { keywords = { "Reptile", "Large", "Heavily Armored" } }
	assert(Keywords.has(flea, "Small") and not Keywords.has(flea, "Armored"), "has reads the list")
	assert(not Keywords.climbs({ keywords = { "Reptile", "Gargantuan" } }), "a war turtle stays on the ground")
	assert(Keywords.climbs(flea) and Keywords.climbs(lizard) and Keywords.climbs({ keywords = { "Mollusk", "Large" } }) and not Keywords.climbs({ keywords = { "Robot", "Huge" } }), "insects, reptiles and mollusks climb")
end

return Keywords
