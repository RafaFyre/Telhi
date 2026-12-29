-- The armory's catalog: what each section's aisles sell, for this match only. Server (src/server/Armory.luau) sells
-- and applies them; the client (src/client/Armory.client.luau) shows them.
local Config = require(script.Parent.Config)

local Armory = {}

-- Clash has no fortress or replacement turtle deliveries.
function Armory.available(item): boolean
	return game:GetService("ReplicatedStorage"):GetAttribute("BattleType") ~= "Clash"
		or (item.section ~= "Base" and item.id ~= "PersonalShellrazer")
end

-- Up/down on the armory cycles these in order, looping.
Armory.sections = {
	{ name = "Hero", aisles = { "Armor", "Weapons", "Equipment", "Creeps" } },
	{ name = "Creep", aisles = { "Armor", "Weapons", "Equipment" } },
	{ name = "Base", aisles = { "Weapons", "Facilities", "Upgrades", "Creeps" } }, -- shared by everyone in the match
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

Armory.START_REQUISITION = 10000 -- what everyone starts a match with. shortcut: for testing, set it back to 0 before release
Armory.PAY_EVERY = 5 -- seconds between payouts; each pays PAY_EVERY x the wave number
Armory.NEAR_BASE = 30 -- studs from the food stash or an outpost within which the armory opens during a wave

-- The armory opens between waves (the Director's UpgradeOpen), or during one for a hero near the base or an outpost
-- (any part tagged "Outpost"). The server checks it on every purchase; the client closes the armory when it turns false.
function Armory.canShop(plr: Player): boolean
	local storage=game:GetService("ReplicatedStorage")
	if storage:GetAttribute("BattleType")=="Incursion" then return false end -- cut off from the armory
	if storage:GetAttribute("BattleType")=="Clash" then
		local phase=storage:GetAttribute("ClashPhase")
		return phase=="Deployment" or phase=="Night"
	end
	if storage:GetAttribute("UpgradeOpen") then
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

-- { id, section, aisle, name, cost, stats }. Stats add to the hero's own (Heroes.luau). Creep aisles are empty for now.
-- Base's war turtle slots (warTurtle = true) each put one War Turtle on the field (server/Turtles.luau);
-- BaseBabyWarTurtle puts the Baby War Turtle in the General's creep pool (Main). Its structures
-- build: { build (a Blueprints kind), at (its plot, studs from the middle of the base; the attackers come from -z), blurb (its card's line), creeps (added to the General's share of each war turtle) }.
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
	return { damage = 5 * t, gunDamage = 0.1 * t, ap = t } -- gunDamage: a gun gets this fraction of its own damage instead (it fires too fast for a flat bonus)
end)
add("Hero", "Equipment", "equipment", function(t)
	return { hp = 20 * t }
end)

local personal = {
	id="PersonalShellrazer", section="Hero", aisle="Creeps", name="Personal Shellrazer",
	cost=1000, stats={}, blurb="Deploy your caravan this match",
}
table.insert(Armory.items,personal)
Armory.byId[personal.id]=personal

local function structure(aisle: string, name: string, cost: number, build: string, at: Vector3, blurb: string, creeps: number?)
	local item = {
		id = "Base" .. name:gsub("%s", ""), section = "Base", aisle = aisle, name = name, cost = cost, stats = {},
		build = build, at = at, blurb = blurb, creeps = creeps,
	}
	table.insert(Armory.items, item)
	Armory.byId[item.id] = item
end
structure("Weapons", "West tower", 500, "tower", Vector3.new(-120, 0, -110), "Turret tower, front left")
structure("Weapons", "East tower", 500, "tower", Vector3.new(120, 0, -110), "Turret tower, front right")
structure("Weapons", "Far west tower", 1000, "tower", Vector3.new(-170, 0, -20), "Turret tower, left flank")
structure("Weapons", "Far east tower", 1000, "tower", Vector3.new(170, 0, -20), "Turret tower, right flank")
structure("Facilities", "Barracks", 750, "barracks", Vector3.new(125, 0, 60), "The General gets more of each turtle's troops", 3)
structure("Facilities", "Field armory", 400, "outpost", Vector3.new(0, 0, -210), "Shop here during a wave")
structure("Upgrades", "West wall", 250, "wall", Vector3.new(-52, 0, -140), "Wall your shooters can man")
structure("Upgrades", "Center wall", 250, "wall", Vector3.new(0, 0, -140), "Wall your shooters can man")
structure("Upgrades", "East wall", 250, "wall", Vector3.new(52, 0, -140), "Wall your shooters can man")

local function turtle(id: string, name: string, size: string, blurb: string)
	local item = { id = id, section = "Base", aisle = "Creeps", name = name, cost = Config.WarTurtle.sizes[size].cost, stats = {}, blurb = blurb }
	table.insert(Armory.items, item)
	Armory.byId[id] = item
	return item
end
turtle("BaseBabyWarTurtle", "Baby war turtles", "Baby War Turtle", "They join the base's creeps")
for i = 1, Config.WarTurtle.sizes["War Turtle"].most do
	turtle("BaseWarTurtle" .. i, "Juvenile Shellrazer " .. i, "War Turtle", "One more Juvenile Shellrazer on the field").warTurtle = true
end

return Armory
