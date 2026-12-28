-- Permanent weapon upgrades (docs/weapon-upgrades.md): bought per hero with saved Coin (server/Progress.luau, the hero
-- screen's Weapons), kept in its record as weapons = { [upgrade id] = level }. Each works only while its weapon is out.
--
-- To add an upgrade: a row in Upgrades.list. It shows up in the shop, sells, saves and works from that alone.
--   id        never change or reuse one: saves name it
--   category  "Melee" or "Ranged"
--   weights   the classes it's for (Gear.classes): { Heavy = true }; or
--   weapons   the only weapons it's for, by name: { Branch = true }
--   stats     what it changes: { stat = { its amount at each level } }, any number of them (names in STATS)
--   text      what a level does; {stat} is that stat's amount
--   costs     Coin for each level (Upgrades.COSTS without)
-- To add a kind of effect: a row in STATS that puts it on the hero, and if it's a new field, code that reads it.
local Gear = require(script.Parent.Gear)

local Upgrades = {}

Upgrades.COSTS = { 1000, 2500, 5000 }

-- percent: amounts are fractions, written as percent. add(h, hero, v, level): puts it on h, the hero's own copy with that
-- weapon out (h.gun is its own too); hero is as it was before anything was bought, so upgrades never compound.
local STATS = {
	damage = { percent = true, add = function(h, hero, v)
		h.damage += hero.damage * v
	end },
	ap = { add = function(h, _, v)
		h.ap += v
	end },
	-- Melee
	knockback = { percent = true, add = function(h, hero, v)
		h.heft += hero.heft * v
	end },
	haste = { percent = true, add = function(h, _, v) -- Main.server, Hero.client: strikes this many times as fast
		h.haste = (h.haste or 1) + v
	end },
	reach = { percent = true, add = function(h, _, v) -- Main.server; not for a keyframed swing (Kett's hero.poses), which hits where the weapon is
		h.reach = (h.reach or 1) + v
	end },
	splash = { add = function(h, _, v) -- Main.server's spill: studs around each enemy struck
		h.splash = (h.splash or 0) + v
	end },
	guard = { percent = true, add = function(h, _, v) -- server/Armory.luau: less damage taken while swinging
		h.guard = (h.guard or 0) + v
	end },
	-- Ranged
	reload = { percent = true, add = function(h, _, v)
		h.gun.reload /= 1 + v
	end },
	rate = { percent = true, add = function(h, _, v)
		h.gun.rate /= 1 + v
	end },
	clip = { percent = true, add = function(h, hero, v, level)
		h.gun.clip += math.max(level, math.round(hero.gun.clip * v)) -- a one-shot mortar still gains a shot a level
	end },
	range = { percent = true, add = function(h, hero, v)
		h.gun.range += hero.gun.range * v
	end },
	shellSpeed = { percent = true, add = function(h, hero, v)
		h.gun.shellSpeed += hero.gun.shellSpeed * v
	end },
} :: { [string]: { percent: boolean?, add: (any, any, number, number) -> () } }

local LIGHT, MEDIUM, HEAVY = { Light = true }, { Medium = true }, { Heavy = true }
local HEAVY_UP = { Heavy = true, ["Super Heavy"] = true }
-- In the order the shop shows them.
Upgrades.list = {
	{ id = "quickHands", name = "Quick Hands", icon = "⚡", category = "Melee", weights = LIGHT, stats = { haste = { 0.08, 0.16, 0.25 } }, text = "Strikes {haste}% faster" },
	{ id = "findTheGap", name = "Find the Gap", icon = "🎯", category = "Melee", weights = LIGHT, stats = { ap = { 1, 2, 3 } }, text = "+{ap} armor piercing" },
	{ id = "honedEdge", name = "Honed Edge", icon = "🗡️", category = "Melee", weights = MEDIUM, stats = { damage = { 0.08, 0.16, 0.25 } }, text = "+{damage}% damage" },
	{ id = "longGrip", name = "Long Grip", icon = "📏", category = "Melee", weights = MEDIUM, stats = { reach = { 0.05, 0.1, 0.15 } }, text = "+{reach}% reach" },
	{ id = "deadWeight", name = "Dead Weight", icon = "🪨", category = "Melee", weights = HEAVY, stats = { knockback = { 0.15, 0.3, 0.5 } }, text = "+{knockback}% knockback" },
	{ id = "armorBreaker", name = "Armor Breaker", icon = "🔨", category = "Melee", weights = HEAVY, stats = { ap = { 2, 4, 6 } }, text = "+{ap} armor piercing" },
	{ id = "wideSwing", name = "Wide Swing", icon = "🌀", category = "Melee", weights = HEAVY_UP, stats = { splash = { 2, 3, 4 } }, text = "Hits also strike bugs within {splash} studs" },
	{ id = "unstoppable", name = "Unstoppable", icon = "🛡️", category = "Melee", weights = HEAVY_UP, stats = { guard = { 0.05, 0.1, 0.15 } }, text = "{guard}% less damage taken while swinging" },
	{ id = "fastReload", name = "Fast Reload", icon = "🔄", category = "Ranged", weights = LIGHT, stats = { reload = { 0.1, 0.2, 0.3 } }, text = "Reloads {reload}% faster" },
	{ id = "hairTrigger", name = "Hair Trigger", icon = "⚡", category = "Ranged", weights = LIGHT, stats = { rate = { 0.08, 0.16, 0.25 } }, text = "Fires {rate}% faster" },
	{ id = "deepMagazine", name = "Deep Magazine", icon = "📦", category = "Ranged", weights = MEDIUM, stats = { clip = { 0.15, 0.3, 0.5 } }, text = "+{clip}% clip size" },
	{ id = "steadyAim", name = "Steady Aim", icon = "🔭", category = "Ranged", weights = MEDIUM, stats = { range = { 0.08, 0.16, 0.25 } }, text = "+{range}% range" },
	{ id = "heavyLoad", name = "Heavy Load", icon = "💥", category = "Ranged", weights = HEAVY, stats = { damage = { 0.1, 0.2, 0.3 } }, text = "+{damage}% damage" },
	{ id = "highVelocity", name = "High Velocity", icon = "☄️", category = "Ranged", weights = HEAVY, stats = { shellSpeed = { 0.15, 0.3, 0.45 } }, text = "Shots fly {shellSpeed}% faster" },
	{ id = "ammoBelt", name = "Ammo Belt", icon = "📦", category = "Ranged", weights = HEAVY_UP, stats = { clip = { 0.2, 0.4, 0.6 } }, text = "+{clip}% clip size (at least a shot a level)" },
	{ id = "denseRounds", name = "Dense Rounds", icon = "🎯", category = "Ranged", weights = HEAVY_UP, stats = { ap = { 1, 2, 3 } }, text = "+{ap} armor piercing" },
} :: { any }

function Upgrades.costs(u): { number }
	return u.costs or Upgrades.COSTS
end

-- Whether a hero (Heroes.luau) carries a weapon that upgrade is for, in hand or not.
function Upgrades.fits(hero, u): boolean
	if u.weapons then
		return u.weapons[hero.arsenal[u.category]] == true
	end
	return u.weights[hero.weaponTags[u.category]] == true
end

-- Coin for the next level of upgrade `id`, for a hero with `levels` of them; nil if there's none for it to buy.
function Upgrades.cost(hero, levels: { [string]: number }, id: string): number?
	local u = Upgrades.byId[id]
	return if u and Upgrades.fits(hero, u) then Upgrades.costs(u)[(levels[id] or 0) + 1] else nil
end

function Upgrades.describe(u, level: number): string
	return (string.gsub(u.text, "{(%w+)}", function(stat)
		return tostring(math.round(u.stats[stat][level] * (if STATS[stat].percent then 100 else 1)))
	end))
end

-- Puts the levels bought for the weapon it has out on h, `hero`'s own copy.
function Upgrades.apply(h, hero, levels: { [string]: number })
	local category = if h.gun then "Ranged" else "Melee"
	for id, level in levels do
		local u = Upgrades.byId[id]
		if u and u.category == category and Upgrades.fits(hero, u) then
			for stat, amounts in u.stats do
				STATS[stat].add(h, hero, amounts[level], level)
			end
		end
	end
end

-- Checks a row, so a slip in one stops the server at start-up with its name.
local function check(u)
	assert((u.weights ~= nil) ~= (u.weapons ~= nil), u.id .. " needs weights or weapons, not both")
	for weight in u.weights or {} do
		assert(Gear.classes[u.category][weight], `{u.id}: no such class: {u.category} {weight}`)
	end
	for name in u.weapons or {} do
		assert(Gear.tags[name] and Gear.tags[name].category == u.category, `{u.id}: {name} is not a {u.category} weapon (Gear.classes)`)
	end
	for stat, amounts in u.stats do
		assert(STATS[stat], `{u.id}: no such stat: {stat} (STATS)`)
		assert(#amounts == #Upgrades.costs(u), `{u.id}: {stat} needs an amount for each level it sells`)
	end
	for level in Upgrades.costs(u) do
		Upgrades.describe(u, level)
	end
end

Upgrades.byId = {}
for _, u in Upgrades.list do
	assert(not Upgrades.byId[u.id], "two upgrades are called " .. u.id)
	check(u)
	Upgrades.byId[u.id] = u
end

do -- self-check
	local arsenal, tags = { Melee = "Fists", Ranged = "Mortar" }, { Melee = "Heavy", Ranged = "Heavy" }
	local fists = { damage = 20, ap = 1, heft = 10, arsenal = arsenal, weaponTags = tags }
	local mortar = { damage = 30, ap = 4, arsenal = arsenal, weaponTags = tags, gun = { clip = 1 } }
	assert(Upgrades.cost(fists, {}, "deadWeight") == 1000 and Upgrades.cost(fists, { deadWeight = 2 }, "deadWeight") == 5000, "each level has its price")
	assert(not Upgrades.cost(fists, { deadWeight = 3 }, "deadWeight") and not Upgrades.cost(fists, {}, "honedEdge") and not Upgrades.cost(fists, {}, "nope"), "only its own weapons' upgrades, up to the top level")
	local levels = { deadWeight = 3, wideSwing = 1, ammoBelt = 2, heavyLoad = 1 }
	local h = table.clone(fists)
	Upgrades.apply(h, fists, levels)
	assert(h.heft == 15 and h.splash == 2 and h.damage == 20, "melee upgrades with a melee weapon out")
	h = table.clone(mortar)
	h.gun = table.clone(mortar.gun)
	Upgrades.apply(h, mortar, levels)
	assert(h.gun.clip == 3 and h.damage == 33 and not h.splash, "ranged ones with a gun")
	local own = { id = "x", category = "Melee", weapons = { Fists = true }, stats = { ap = { 1 }, damage = { 0.5 } }, costs = { 9 }, text = "+{ap}, +{damage}%" }
	check(own)
	assert(Upgrades.fits(fists, own) and not Upgrades.fits({ arsenal = { Melee = "Hammer" }, weaponTags = tags }, own), "one weapon's own upgrade")
	assert(Upgrades.describe(own, 1) == "+1, +50%", "its text")
end

return Upgrades
