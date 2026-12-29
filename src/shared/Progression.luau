-- What a player keeps between battles: Coin (paid by missions, spent on permanent upgrades), Prestige (it promotes you
-- and unlocks heroes; `bxp` in code and in saves, its old name: battle experience), and
-- for each hero its level, skills, weapon upgrades (WeaponUpgrades.luau), equipped weapons and banner. Rules and reading only; server/Progress.luau changes and saves it.
-- Clients read the attributes Bank, Bxp and HeroProgress (JSON: hero id -> { level, skills = { [id] = true }, weapons = { [upgrade id] = level }, arsenal = { Melee, Ranged } (what's equipped in place of its own), banner }).
-- A hero with a record there is owned; free heroes (Heroes.luau) need none until something is bought for them.
local HttpService = game:GetService("HttpService")
local WeaponUpgrades = require(script.Parent.WeaponUpgrades)

local Progression = {}

Progression.BXP_PAYOUT = 1 -- Prestige with each armory payout (Armory.PAY_EVERY seconds of battle)
Progression.BXP_WIN = 100 -- and for a battle won
-- Coin for a win where there are no missions to pay it (an Onslaught's are in Config.War.objective.kinds). Incursion: times its tier. A loss pays COIN_LOSS of it.
Progression.COIN_WIN = { Clash = 1500, Carnage = 1500, Incursion = 300 }
Progression.COIN_LOSS = 0.5
Progression.BXP_MISSION = 25 -- for a mission done, to everyone in the battle
Progression.KILLS_PER_BXP = 10 -- your own kills, not your creeps', to earn 1

-- Player ranks: 50, ten titles of five grades each. A rank is only Prestige read off a curve, so nothing more is saved.
Progression.titles = {
	{ name = "Recruit", color = Color3.fromRGB(125, 130, 135) },
	{ name = "Private", color = Color3.fromRGB(190, 125, 75) },
	{ name = "Corporal", color = Color3.fromRGB(215, 220, 225) },
	{ name = "Sergeant", color = Color3.fromRGB(235, 190, 100) },
	{ name = "Warrant Officer", color = Color3.fromRGB(220, 85, 70) },
	{ name = "Lieutenant", color = Color3.fromRGB(125, 130, 135) },
	{ name = "Captain", color = Color3.fromRGB(190, 125, 75) },
	{ name = "Major", color = Color3.fromRGB(215, 220, 225) },
	{ name = "Colonel", color = Color3.fromRGB(235, 190, 100) },
	{ name = "General", color = Color3.fromRGB(220, 85, 70) },
}
Progression.GRADES = 5
Progression.MAX_RANK = #Progression.titles * Progression.GRADES
local NUMERALS = { "I", "II", "III", "IV", "V" }

-- All the Prestige it takes to reach `rank`: 50 for rank 2, then 50 more for each step than for the last.
function Progression.rankAt(rank: number): number
	return 25 * rank * (rank - 1)
end

function Progression.rankOf(bxp: number): number
	local rank = 1
	while rank < Progression.MAX_RANK and bxp >= Progression.rankAt(rank + 1) do
		rank += 1
	end
	return rank
end

-- A rank's title (from Progression.titles), its number among them, its grade (1 to 5) and its full name.
function Progression.title(rank: number): (any, number, number, string)
	local i, grade = (rank - 1) // Progression.GRADES + 1, (rank - 1) % Progression.GRADES + 1
	local title = Progression.titles[i]
	return title, i, grade, title.name .. " " .. NUMERALS[grade]
end
-- Coin for Robux: make a developer product on the Creator Dashboard and put its id here. 0: not on sale, the + is hidden.
Progression.COIN_PRODUCT = { id = 0, coin = 5000 }

-- Decorative back banners (Heroes.buildModel): the old Ant Captain's, in each primary color.
Progression.banners = {
	{ id = "red", name = "Red Banner", color = Color3.fromRGB(200, 35, 35), blurb = "For heroes who want to be seen coming." },
	{ id = "yellow", name = "Yellow Banner", color = Color3.fromRGB(250, 205, 40), blurb = "Bright as noon over the tall grass." },
	{ id = "blue", name = "Blue Banner", color = Color3.fromRGB(40, 90, 220), blurb = "The color of the Telhi host." },
}
Progression.bannerById = {}
for _, b in Progression.banners do
	Progression.bannerById[b.id] = b
end

-- The skill tree, the same web for every hero: five spokes out from the middle, three rings round it. One point a skill.
-- A skill opens once one it's linked to is taken; the inner ring is linked to the middle, which everyone has.
local SPOKES = {
	{ stat = "hp", name = "Vitality", label = "Max HP", icon = "❤️", amount = 0.05, percent = true },
	{ stat = "damage", name = "Might", label = "Damage", icon = "⚔️", amount = 0.05, percent = true },
	{ stat = "ap", name = "Sharpness", label = "Armor Piercing", icon = "🎯", amount = 1 },
	{ stat = "heavyArmor", name = "Plating", label = "Heavy Armor", icon = "🔩", amount = 1 },
	{ stat = "lightArmor", name = "Thick Shell", label = "Light Armor", icon = "🛡️", amount = 2 },
}
Progression.RINGS = 3
Progression.skills = {}
Progression.skillById = {}
for ring = 1, Progression.RINGS do
	for i, s in SPOKES do
		local left, right = SPOKES[(i - 2) % #SPOKES + 1], SPOKES[i % #SPOKES + 1]
		local amount = s.amount * ring
		local skill = {
			id = s.stat .. ring, stat = s.stat, ring = ring, spoke = i, spokes = #SPOKES, icon = s.icon,
			name = s.name .. " " .. string.rep("I", ring),
			amount = amount, percent = s.percent,
			text = if s.percent then string.format("+%d%% %s", math.round(amount * 100), s.label) else string.format("+%d %s", amount, s.label),
			links = { left.stat .. ring, right.stat .. ring, s.stat .. (ring - 1), s.stat .. (ring + 1) }, -- ring 0 is the middle
		}
		table.insert(Progression.skills, skill)
		Progression.skillById[skill.id] = skill
	end
end

-- Each level is one skill point, so the top level fills the tree.
Progression.MAX_LEVEL = #Progression.skills + 1

-- Coin to go from `level` to the next.
function Progression.levelCost(level: number): number
	return 500 * level
end

-- How many levels `coin` buys a hero now at `level`.
function Progression.affordable(level: number, coin: number): number
	local n = 0
	while level < Progression.MAX_LEVEL and coin >= Progression.levelCost(level) do
		coin -= Progression.levelCost(level)
		level += 1
		n += 1
	end
	return n
end

function Progression.newRecord(): any
	return { level = 1, skills = {}, weapons = {}, arsenal = {} }
end

-- Skill points not spent yet.
function Progression.points(rec): number
	local n = rec.level - 1
	for _ in rec.skills do
		n -= 1
	end
	return n
end

-- Whether a skill is next to one the hero has (points aside).
function Progression.reachable(rec, id: string): boolean
	local skill = Progression.skillById[id]
	if skill.ring == 1 then
		return true
	end
	for _, l in skill.links do
		if rec.skills[l] then
			return true
		end
	end
	return false
end

function Progression.canTake(rec, id: string): boolean
	return not rec.skills[id] and Progression.points(rec) > 0 and Progression.reachable(rec, id)
end

-- plr's hero records (hero id -> record). Read only. Decoded once per change: the server asks several times a tick.
local cache: { [Player]: { json: string, heroes: any } } = setmetatable({}, { __mode = "k" }) :: any
function Progression.of(plr: Player): { [string]: any }
	local json = plr:GetAttribute("HeroProgress") or "{}"
	local c = cache[plr]
	if not c or c.json ~= json then
		c = { json = json, heroes = HttpService:JSONDecode(json) }
		cache[plr] = c
	end
	return c.heroes
end

-- `hero` with a record's skills, weapon upgrades and banner on it (the hero itself when there's no record).
function Progression.with(hero, rec)
	if not rec then
		return hero
	end
	local h = table.clone(hero)
	h.banner = rec.banner
	for id in rec.skills do
		local s = Progression.skillById[id]
		if s then
			h[s.stat] += if s.percent then hero[s.stat] * s.amount else s.amount
		end
	end
	h.hp = math.round(h.hp)
	if h.gun then
		h.gun = table.clone(h.gun)
	end
	WeaponUpgrades.apply(h, hero, rec.weapons)
	if h.gun then
		h.gun.damage, h.gun.ap = h.damage, h.ap -- a gun's shots carry their own (Heroes.luau)
	end
	return h
end

function Progression.apply(plr: Player, hero)
	return Progression.with(hero, Progression.of(plr)[hero.id])
end

do -- self-check
	for _, s in Progression.skills do
		for _, l in s.links do
			local other = Progression.skillById[l]
			assert(not other or table.find(other.links, s.id), "skill links go both ways: " .. s.id .. " " .. l)
		end
	end
	local rec = Progression.newRecord()
	assert(not Progression.canTake(rec, "hp1"), "no skill without a point")
	rec.level = 3
	assert(Progression.canTake(rec, "hp1") and not Progression.canTake(rec, "hp2"), "the tree opens from the middle")
	rec.skills.hp1 = true
	assert(Progression.canTake(rec, "hp2") and Progression.canTake(rec, "damage1") and not Progression.canTake(rec, "ap2"), "then along the links")
	rec.skills.ap1 = true
	assert(Progression.points(rec) == 0 and not Progression.canTake(rec, "hp2"), "points run out")
	local base = { hp = 100, damage = 10, ap = 1, lightArmor = 0, heavyArmor = 0, gun = { damage = 10, ap = 1 } }
	local h = Progression.with(base, rec)
	assert(h.hp == 105 and h.ap == 2 and h.gun.ap == 2 and base.hp == 100 and base.gun.ap == 1, "skills add to a copy of the hero")
	assert(Progression.affordable(1, 1500) == 2 and Progression.affordable(Progression.MAX_LEVEL, 1e9) == 0, "levels cost 500, then 1000")
	assert(Progression.rankOf(0) == 1 and Progression.rankOf(49) == 1 and Progression.rankOf(50) == 2 and Progression.rankOf(1e9) == 50, "ranks 1 to 50")
	assert(Progression.rankOf(Progression.rankAt(50) - 1) == 49 and Progression.rankOf(Progression.rankAt(50)) == 50, "each at its own Prestige")
	assert(select(4, Progression.title(1)) == "Recruit I" and select(4, Progression.title(6)) == "Private I" and select(4, Progression.title(50)) == "General V", "ten titles of five")
end

return Progression
