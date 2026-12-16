-- Hero roster. shortcut: 7 placeholder heroes with placeholder models; swap in the real 39-hero roster and art once we have them.
local Config = require(script.Parent.Config)

local Heroes = {}

-- Sword swing sounds (hero_beetle_attack1-4), for your own strike (Hero.client) and every other hero's (BugAnim).
Heroes.SWING_SOUNDS = {
	"rbxassetid://84547714256802",
	"rbxassetid://104157822101044",
	"rbxassetid://134508787267546",
	"rbxassetid://137037290547602",
}

-- tier: "free" (from first launch), "grind" (earned by playing) or "pass" (Robux game pass), per the design doc.
Heroes.list = {
	{
		id = "kett", name = "Kett", title = "Beetle Guard", tier = "free",
		hp = 160, damage = 20, ap = 1, lightArmor = 3, heavyArmor = 1,
		color = Color3.fromRGB(70, 110, 60), -- tints ability effects; the look is Models/Heroes/<id>
	},
	{
		id = "sira", name = "Sira", title = "Mantis Blade", tier = "free",
		hp = 110, damage = 32, ap = 2, lightArmor = 1, heavyArmor = 0,
		color = Color3.fromRGB(140, 200, 80), -- tints ability effects; the look is Models/Heroes/<id>
	},
	{
		id = "vey", name = "Vey", title = "Firefly Scout", tier = "free",
		hp = 90, damage = 22, ap = 4, lightArmor = 0, heavyArmor = 0,
		color = Color3.fromRGB(60, 50, 40), -- tints ability effects; the look is Models/Heroes/<id>
	},
	{
		id = "drum", name = "Drum", title = "Dung Roller", tier = "grind",
		hp = 200, damage = 16, ap = 0, lightArmor = 4, heavyArmor = 2,
		color = Color3.fromRGB(90, 60, 40), -- tints ability effects; the look is Models/Heroes/<id>
	},
	{
		id = "nix", name = "Nix", title = "Weevil Sapper", tier = "grind",
		hp = 120, damage = 26, ap = 6, lightArmor = 1, heavyArmor = 0,
		color = Color3.fromRGB(110, 100, 130), -- tints ability effects; the look is Models/Heroes/<id>
	},
	{
		id = "oru", name = "Oru", title = "Stag Warden", tier = "pass",
		hp = 180, damage = 28, ap = 3, lightArmor = 3, heavyArmor = 2,
		color = Color3.fromRGB(120, 40, 30), -- tints ability effects; the look is Models/Heroes/<id>
	},
	{
		id = "lumen", name = "Lumen", title = "Moth Seer", tier = "pass",
		hp = 100, damage = 30, ap = 5, lightArmor = 0, heavyArmor = 0,
		color = Color3.fromRGB(210, 200, 170), -- tints ability effects; the look is Models/Heroes/<id>
	},
}

-- One ability per hero, of three kinds:
-- charge: dash forward `distance`, hitting bugs along the way; whirl: hit everything within `radius` around you;
-- flare: hit everything within `radius` of a spot `distance` ahead.
local ABILITIES = {
	kett = { kind = "charge", name = "Horn Charge", cooldown = 6, distance = 18, damage = 30, ap = 2 },
	sira = { kind = "whirl", name = "Blade Whirl", cooldown = 7, radius = 9, damage = 28, ap = 2 },
	vey = { kind = "flare", name = "Firefly Flare", cooldown = 5, distance = 20, radius = 7, damage = 26, ap = 5 },
	drum = { kind = "charge", name = "Dung Roll", cooldown = 8, distance = 24, damage = 24, ap = 1 },
	nix = { kind = "flare", name = "Acid Bomb", cooldown = 7, distance = 16, radius = 6, damage = 30, ap = 8 },
	oru = { kind = "whirl", name = "Mandible Sweep", cooldown = 8, radius = 11, damage = 34, ap = 4 },
	lumen = { kind = "flare", name = "Moonbeam", cooldown = 6, distance = 24, radius = 9, damage = 28, ap = 5 },
}

Heroes.byId = {}
for _, h in Heroes.list do
	Heroes.byId[h.id] = h
	h.command = h.command or 100 -- most creeps this hero commands; give a hero its own `command` above to change it
	h.ability = assert(ABILITIES[h.id], "hero has no ability: " .. h.id)
end
Heroes.default = "kett"

-- shortcut: only free heroes unlock; earning grind heroes and checking game passes isn't wired up yet.
function Heroes.unlocked(hero): boolean
	return hero.tier == "free"
end
assert(Heroes.byId[Heroes.default] and Heroes.unlocked(Heroes.byId[Heroes.default]), "default hero must exist and be free")

-- The hero a player is fighting as right now: in Proving Grounds any hero can be tried, locked ones included.
function Heroes.active(plr: Player)
	local id = if plr:GetAttribute("Mode") == "ProvingGrounds" then plr:GetAttribute("TrialHero") else nil
	return Heroes.byId[id or plr:GetAttribute("Hero")] or Heroes.byId[Heroes.default]
end

local templates = script.Parent.Models.Heroes
for _, h in Heroes.list do
	local m = templates:FindFirstChild(h.id)
	assert(m and m:FindFirstChild("Body"), "missing hero model with a Body part: " .. h.id)
end

-- A fresh copy of the hero's model (src/shared/Models/Heroes/<id>.rbxmx): standing on y = 0, facing -Z, all parts anchored.
function Heroes.buildModel(hero): Model
	local m = templates[hero.id]:Clone()
	m.PrimaryPart = m.Body -- hero select spins the model around its pivot
	for _, p in m:GetDescendants() do
		if p.Name == "Banner" and p:IsA("BasePart") then
			p.Color = Config.Flags.ally -- heroes fly the player's team flag
		end
	end
	return m
end

return Heroes
