-- What a unit's keywords and its name do: the third and fourth of its four parts (Units.luau). Game code asks for a trait
-- (unit.traits.charge), never for a keyword or a name, so giving a unit a behavior is one line here.
-- (What kind of creature it is, and what it can climb, stay with Keywords.luau.)
--
-- line: where AI generals use it (General, Wing, Field, Mass, Tactics). Blocks form of one line each. From front to back:
--   shield  in front, and to the alley by an objective
--   shock   the assault: first onto a threat, first up to the enemy's line
--   heavy   slow hulks, in blocks of their own so they hold nobody else up
--   melee   the rest that fight hand to hand
--   flank   round the enemy's line, to the shooters behind it (Tactics.sortie)
--   ranged  behind, and up on roofs
--   sniper  at the very back: first pick of the roofs, last to be sent at a threat
--   bomber  back and forth over the enemy, dropping bombs (Tactics.sortie)
-- charge: its first blow on each new target hits this many times as hard.
-- focus: of the enemies in reach it shoots the toughest, not the nearest.
-- loyal: Royal Claim can't turn it.
-- fly: it can fly, its swarm's middle this many studs up (Traits.drift). It marches like anyone else but for (Bugs.step, k.flies):
-- bombers, always up; every other block of shooters, over its own front line (k.air); and flankers going wide round the
-- enemy, down again Tactics.LAND studs from them at least (k.leap). On its own, only with a hero who's flying.
-- soars: it's in the air by itself (a live bug), whatever its block does: whoever has riders, the dragonflies. They fly at Traits.CRUISE.
-- bomber: it flies over its enemy, and drops what it shoots.
-- Whoever is in the air is Vulnerable (Keywords.luau): shot at from Traits.VULNERABLE times as far (Traits.exposed).
local Traits = {}

export type Traits = { line: string?, charge: number?, focus: boolean?, loyal: boolean?, fly: number?, soars: boolean?, bomber: boolean? }

Traits.LOW = 1.5 -- studs a flyer's feet are off the ground (or over its enemy's) in a fight: a blow from the ground still reaches it
Traits.VULNERABLE = 3 -- times a shooter's range and sight at which it can shoot a flyer in the air
Traits.CRUISE = 120 -- studs up a dragonfly flies when it isn't attacking (Dogfight.luau has the rest)
Traits.CLOUD = 12 -- studs from the bottom of a flying swarm to its top
local SPREAD = 8 -- studs across which a flyer may be off its place in the ranks, so no rows show

-- Where in its swarm's cloud a flyer is, from its place in the ranks: studs along x, up, and along z. Server and clients
-- work out the same from the seed: its block's id * Config.Field.size + its slot, or a loose bug's id.
-- (Multiples of these three fractions fill a box evenly: no clumps, no rows.)
function Traits.drift(seed: number): (number, number, number)
	return (seed * 0.8191725 % 1 - 0.5) * SPREAD, (seed * 0.5497005 % 1 - 0.5) * Traits.CLOUD, (seed * 0.6710436 % 1 - 0.5) * SPREAD
end

-- How many times its usual range and sight a unit of `stats` has against an enemy, if that one is in the air (aloft).
-- Not for bombs and mortars: they come down on the ground.
function Traits.exposed(stats, aloft: boolean?): number
	return if aloft and stats.ranged and not stats.lob then Traits.VULNERABLE else 1
end

-- By keyword. Where a unit has several that set the same trait, the one further down wins.
Traits.keywords = {
	{ "Armored", { line = "shield" } },
	{ "Heavily Armored", { line = "shield" } },
	{ "Shocktroop", { line = "shock", charge = 1.5 } },
	{ "Sniper", { line = "sniper", focus = true } },
	{ "Flyer", { fly = 12 } },
	{ "Flanker", { line = "flank" } },
	{ "Bomber", { line = "bomber", fly = 20, bomber = true } },
} :: { { any } }

-- By the unit's own name, over its keywords'.
Traits.names = {
	["Ant Major"] = { loyal = true }, -- the king's own guard
	["Red Ant Major"] = { loyal = true },
	["Super Major"] = { loyal = true }, ["Super Major Gunner"] = { loyal = true }, -- the same bug, with either weapon
	["Red Super Major"] = { loyal = true }, ["Red Super Major Gunner"] = { loyal = true },
	["War Snail"] = { line = "heavy" },
} :: { [string]: Traits }

-- A unit's traits. Its keywords and weapons (unit.ranged) must be set.
function Traits.of(unit): Traits
	local out: { [string]: any } = { line = if unit.ranged then "ranged" else "melee", soars = if unit.riders then true else nil }
	for _, row in Traits.keywords do
		if table.find(unit.keywords, row[1]) then
			for k, v in row[2] do
				out[k] = v
			end
		end
	end
	if unit.riders then
		out.fly = Traits.CRUISE
	end
	for k, v in Traits.names[unit.name] or {} do
		out[k] = v
	end
	return out :: any
end

-- Makes k a block of one line: what the AI generals' code goes by.
function Traits.mark(k, line: string)
	k.line, k.ranged, k.shield = line, line == "ranged" or line == "sniper" or line == "bomber", line == "shield"
end

do
	local major = Traits.of({ name = "Ant Major", keywords = { "Insect", "Large", "Shocktroop", "Armored" }, ranged = true })
	local beetle = Traits.of({ name = "Beetle Warrior", keywords = { "Insect", "Large", "Armored", "Shocktroop" } })
	assert(major.line == "shock" and beetle.line == "shock" and beetle.charge == major.charge, "the same keywords, in any order, do the same")
	assert(major.loyal and not beetle.loyal, "and a name sets a unit apart")
	local bomber = Traits.of({ name = "x", keywords = { "Insect", "Medium", "Bomber", "Flyer" }, ranged = true })
	assert(bomber.line == "bomber" and bomber.fly == 20, "a bomber flies higher than the other flyers")
	assert(Traits.of({ name = "x", keywords = {}, ranged = true }).line == "ranged" and Traits.of({ name = "x", keywords = {} }).line == "melee", "its weapon, with no keyword to say")
	assert(Traits.of({ name = "x", keywords = { "Flyer" }, riders = {} }).fly == Traits.CRUISE, "and a dragonfly far higher")
	assert(Traits.exposed({ ranged = true }, true) == 3 and Traits.exposed({ ranged = true }, false) == 1, "a flyer in the air is shot from 3 times as far")
	assert(Traits.exposed({}, true) == 1 and Traits.exposed({ ranged = true, lob = true }, true) == 1, "but not by blades or bombs")
	local low, high = math.huge, -math.huge
	for seed = 1, 20 do
		local x, y, z = Traits.drift(seed)
		assert(math.abs(x) <= SPREAD / 2 and math.abs(z) <= SPREAD / 2 and math.abs(y) <= Traits.CLOUD / 2, "a flyer stays in its swarm")
		low, high = math.min(low, y), math.max(high, y)
	end
	assert(high - low > Traits.CLOUD * 0.8, "one block alone fills its cloud from bottom to top")
end

return Traits
