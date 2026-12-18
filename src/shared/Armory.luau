-- The armory's catalog: what each section's aisles sell, for this match only. Server (src/server/Armory.luau) sells
-- and applies them; the client (src/client/Armory.client.luau) shows them.
local Armory = {}

-- Up/down on the armory cycles these in order, looping.
Armory.sections = {
	{ name = "Hero", aisles = { "Armor", "Weapons", "Equipment" } },
	{ name = "Creep", aisles = { "Armor", "Weapons", "Equipment" } },
	{ name = "Base", aisles = { "Weapons", "Facilities", "Upgrades" } }, -- shared by everyone in the match
}

-- How each stat reads on an item's card.
Armory.statNames = {
	lightArmor = "Light armor",
	heavyArmor = "Heavy armor",
	damage = "Damage",
	ap = "Armor piercing",
	hp = "Health",
}
Armory.statOrder = { "lightArmor", "heavyArmor", "damage", "ap", "hp" }

Armory.COIN_EVERY = 5 -- seconds between payouts; each pays COIN_EVERY x the wave number
Armory.NEAR_BASE = 30 -- studs from the food stash or an outpost within which the armory opens during a wave

-- The armory opens between waves (the Director's UpgradeOpen), or during one for a hero near the base or an outpost
-- (any part tagged "Outpost"). The server checks it on every purchase; the client closes the armory when it turns false.
function Armory.canShop(plr: Player): boolean
	if game:GetService("ReplicatedStorage"):GetAttribute("UpgradeOpen") then
		return true
	end
	local root = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return false
	end
	local map = workspace:FindFirstChild("Map")
	local spots = game:GetService("CollectionService"):GetTagged("Outpost")
	table.insert(spots, map and map:FindFirstChild("FoodStash"))
	for _, p in spots do
		if p:IsA("BasePart") and (root.Position - p.Position).Magnitude <= Armory.NEAR_BASE then
			return true
		end
	end
	return false
end

local COST = { 100, 250, 500, 1000, 2000 }

-- { id, section, aisle, name, cost, stats }. Stats add to the hero's own (Heroes.luau). Creep and Base aisles are empty for now.
Armory.items = {}
Armory.byId = {}
local function add(section: string, aisle: string, name: string, stats: (number) -> { [string]: number })
	for tier = 1, 5 do
		local item = {
			id = section .. aisle .. tier,
			section = section,
			aisle = aisle,
			name = string.format("Tier %d %s", tier, name),
			cost = COST[tier],
			stats = stats(tier),
		}
		table.insert(Armory.items, item)
		Armory.byId[item.id] = item
	end
end
add("Hero", "Armor", "armor", function(t)
	return { lightArmor = 10 * t, heavyArmor = t }
end)
add("Hero", "Weapons", "weapon", function(t)
	return { damage = 5 * t, ap = t }
end)
add("Hero", "Equipment", "equipment", function(t)
	return { hp = 20 * t }
end)

return Armory
