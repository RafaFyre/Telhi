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

-- Voice lines (Sounds/Bug Heroes cuts): attack plays with each swing, idle every so often while standing (BugAnim).
local function ids(...: number): { string }
	local t = {}
	for i, id in { ... } do
		t[i] = "rbxassetid://" .. id
	end
	return t
end
local BEETLE_VOICE = {
	attack = ids(104806617441414, 95126814619602, 111432845710623, 81378861694594, 79790180689371, 111170728182110, 111321562633955), -- beetle_voice_attack1-7
	idle = ids(120984719363854, 117775629087804, 119421701673280), -- beetle_voice_select_1-3
}
local ANT_VOICE = {
	idle = ids(118956015203251, 89905231433754, 115483894168757, 103416850777449, 98044131908841), -- ant_voice_select_1-5
}

-- Seconds until a standing hero's next idle line: 5 to 14, most often near 9 (triangular). r is uniform in [0, 1).
function Heroes.idleDelay(r: number): number
	local lo, peak, hi = 5, 9, 14
	local cut = (peak - lo) / (hi - lo)
	return if r < cut then lo + math.sqrt(r * (hi - lo) * (peak - lo)) else hi - math.sqrt((1 - r) * (hi - lo) * (hi - peak))
end
assert(Heroes.idleDelay(0) == 5 and math.abs(Heroes.idleDelay(4 / 9) - 9) < 1e-9 and Heroes.idleDelay(0.999999) < 14)

-- tier: "free" (from first launch), "grind" (earned by playing) or "pass" (Robux game pass), per the design doc.
-- sway: running, radians the body turns with the arms (twist) and rocks side to side (roll); BugAnim.
Heroes.list = {
	{
		id = "kett", name = "Kett", title = "Beetle Guard", tier = "free",
		hp = 160, damage = 20, ap = 1, lightArmor = 3, heavyArmor = 1, mass = 12, heft = 5,
		model = "Beetle", scale = 1.4, -- about as tall as Ace and Maus
		voice = BEETLE_VOICE,
		-- Keyframed attack (PoseSwing): seconds into the swing at which it reaches each pose of Poses/Beetle.luau. The
		-- branch is the hitbox, from mid to finish; it holds the end until hold and is back in idle by back.
		poses = { name = "Beetle", windup = 0.22, mid = 0.32, finish = 0.42, hold = 0.55, back = 1.0 },
		-- Walking chest first (BugAnim): these parts lean forward (radians), and in step with the legs the shoulders
		-- swing back and forth (swing, about the vertical) and the chest sways left and right (sway). The arms ride it.
		-- tempo: how fast he steps (legs, chest and arms together), as a fraction of the usual walk.
		chest = { parts = { "LowerBack", "Back", "LeftShoulder", "RightShoulder" }, lean = 0.12, swing = 0.15, sway = 0.06, tempo = 0.5 },
		color = Color3.fromRGB(70, 110, 60), -- tints ability effects
		sway = { twist = 0.024, roll = 0.008 },
	},
	{
		id = "sira", name = "Sira", title = "Mantis Blade", tier = "free",
		hp = 110, damage = 32, ap = 2, lightArmor = 1, heavyArmor = 0, mass = 4, heft = 5,
		color = Color3.fromRGB(140, 200, 80), -- tints ability effects; the look is Models/Heroes/<id>
		sway = { twist = 0.024, roll = 0.008 },
	},
	{
		id = "vey", name = "Vey", title = "Firefly Scout", tier = "free",
		hp = 90, damage = 22, ap = 4, lightArmor = 0, heavyArmor = 0, mass = 3, heft = 3,
		color = Color3.fromRGB(60, 50, 40), -- tints ability effects; the look is Models/Heroes/<id>
		sway = { twist = 0.024, roll = 0.008 },
	},
	{
		id = "drum", name = "Drum", title = "Dung Roller", tier = "grind",
		hp = 200, damage = 16, ap = 0, lightArmor = 4, heavyArmor = 2, mass = 8, heft = 6,
		color = Color3.fromRGB(90, 60, 40), -- tints ability effects; the look is Models/Heroes/<id>
		sway = { twist = 0.024, roll = 0.008 },
	},
	{
		id = "nix", name = "Nix", title = "Weevil Sapper", tier = "grind",
		hp = 120, damage = 26, ap = 6, lightArmor = 1, heavyArmor = 0, mass = 4, heft = 4,
		color = Color3.fromRGB(110, 100, 130), -- tints ability effects; the look is Models/Heroes/<id>
		sway = { twist = 0.024, roll = 0.008 },
	},
	{
		id = "oru", name = "Oru", title = "Stag Warden", tier = "pass",
		hp = 180, damage = 28, ap = 3, lightArmor = 3, heavyArmor = 2, mass = 7, heft = 8,
		color = Color3.fromRGB(120, 40, 30), -- tints ability effects; the look is Models/Heroes/<id>
		sway = { twist = 0.024, roll = 0.008 },
	},
	{
		id = "lumen", name = "Lumen", title = "Moth Seer", tier = "pass",
		hp = 100, damage = 30, ap = 5, lightArmor = 0, heavyArmor = 0, mass = 3, heft = 3,
		color = Color3.fromRGB(210, 200, 170), -- tints ability effects; the look is Models/Heroes/<id>
		sway = { twist = 0.024, roll = 0.008 },
	},
	-- Ranged heroes: gun replaces the sword. Each click shoots where you point (Abilities.shoot): shell, shellSpeed,
	-- splash and lob as for bugs (Config.Enemies), out to `range` studs, every `rate` seconds, `clip` shots and
	-- then `reload` seconds to refill. Damage and armor piercing are the hero's.
	-- model, scale: borrows a bug's model (Models/Bugs), scaled up to hero size.
	{
		id = "ace", name = "Ace", title = "Ant Gunner", tier = "free",
		hp = 120, damage = 9, ap = 2, lightArmor = 2, heavyArmor = 0, mass = 4,
		model = "Ant Warrior", scale = 2,
		voice = ANT_VOICE,
		color = Color3.fromRGB(200, 170, 60),
		sway = { twist = 0.024, roll = 0.008 },
		gun = { shell = 2, shellSpeed = 150, range = 40, rate = 0.25, clip = 12, reload = 2 },
	},
	{
		id = "maus", name = "Maus", title = "Ant Bombardier", tier = "free",
		hp = 130, damage = 30, ap = 4, lightArmor = 2, heavyArmor = 1, mass = 5,
		model = "Ant Warrior", scale = 2.2,
		voice = ANT_VOICE,
		color = Color3.fromRGB(110, 90, 70),
		sway = { twist = 0.024, roll = 0.008 },
		gun = { shell = 15, shellSpeed = 45, splash = 7, lob = true, range = 45, rate = 0.4, clip = 1, reload = 2.5 },
	},
}

-- One ability per hero, of five kinds:
-- charge: dash forward `distance`, hitting bugs along the way; whirl: hit everything within `radius` around you;
-- flare: hit everything within `radius` of a spot `distance` ahead. heft: how hard it knocks bugs back (Rules.knockback).
-- summon: `count` of `unit` (a Config.Enemies name) join you as creeps for `life` seconds.
-- barrage: your next `shots` shots skip the clip, so they never wait on a reload.
local ABILITIES = {
	kett = { kind = "charge", name = "Horn Charge", cooldown = 6, distance = 18, damage = 30, ap = 2, heft = 12 },
	sira = { kind = "whirl", name = "Blade Whirl", cooldown = 7, radius = 9, damage = 28, ap = 2, heft = 9 },
	vey = { kind = "flare", name = "Firefly Flare", cooldown = 5, distance = 20, radius = 7, damage = 26, ap = 5, heft = 7 },
	drum = { kind = "charge", name = "Dung Roll", cooldown = 8, distance = 24, damage = 24, ap = 1, heft = 14 },
	nix = { kind = "flare", name = "Acid Bomb", cooldown = 7, distance = 16, radius = 6, damage = 30, ap = 8, heft = 8 },
	oru = { kind = "whirl", name = "Mandible Sweep", cooldown = 8, radius = 11, damage = 34, ap = 4, heft = 11 },
	ace = { kind = "summon", name = "Rifle Block", cooldown = 25, unit = "Rifle Flea", count = 20, life = 30 },
	maus = { kind = "barrage", name = "Barrage", cooldown = 18, shots = 8 },
	lumen = { kind = "flare", name = "Moonbeam", cooldown = 6, distance = 24, radius = 9, damage = 28, ap = 5, heft = 7 },
}

Heroes.byId = {}
for _, h in Heroes.list do
	Heroes.byId[h.id] = h
	h.command = h.command or 100 -- most creeps this hero commands; give a hero its own `command` above to change it
	h.ability = assert(ABILITIES[h.id], "hero has no ability: " .. h.id)
	-- mass: pushes lighter bodies aside (half of it against enemies); heft: its basic attack's weapon. Rules.luau.
	local hits = h.ability.kind ~= "summon" and h.ability.kind ~= "barrage"
	assert(h.mass and (h.heft or h.gun) and (h.ability.heft or not hits), "hero needs mass, heft (or a gun) and an ability heft: " .. h.id)
	assert(h.sway and h.sway.twist and h.sway.roll, "hero needs sway = { twist, roll }: " .. h.id)
	if h.gun then
		h.gun.damage, h.gun.ap = h.damage, h.ap -- a shot carries what Bugs.shoot needs
	end
end
Heroes.default = "kett"

-- shortcut: only free heroes unlock; earning grind heroes and checking game passes isn't wired up yet.
function Heroes.unlocked(hero): boolean
	return hero.tier == "free"
end
assert(Heroes.byId[Heroes.default] and Heroes.unlocked(Heroes.byId[Heroes.default]), "default hero must exist and be free")

-- Ranged heroes aim through a reticle this high up the screen (0 top, 1 bottom), not the centre: the camera looks
-- down past the hero while shots go out level. ShiftLock draws it there, Hero.client aims through it.
Heroes.GUN_AIM_Y = 0.3

-- The hero a player is fighting as right now: in Proving Grounds any hero can be tried, locked ones included.
function Heroes.active(plr: Player)
	local id = if plr:GetAttribute("Mode") == "ProvingGrounds" then plr:GetAttribute("TrialHero") else nil
	return Heroes.byId[id or plr:GetAttribute("Hero")] or Heroes.byId[Heroes.default]
end

local templates = script.Parent.Models.Heroes
local function template(hero): Instance?
	return if hero.model then script.Parent.Models.Bugs:FindFirstChild(hero.model) else templates:FindFirstChild(hero.id)
end
for _, h in Heroes.list do
	local m = template(h)
	assert(m and m:FindFirstChild("Body"), "missing hero model with a Body part: " .. (h.model or h.id))
end

-- A fresh copy of the hero's model (src/shared/Models/Heroes/<id>.rbxmx, or its borrowed bug model): standing on
-- y = 0, facing -Z, all parts anchored.
function Heroes.buildModel(hero): Model
	local m = (template(hero) :: Model):Clone()
	m.PrimaryPart = m.Body -- hero select spins the model around its pivot
	if hero.model then
		m:ScaleTo(hero.scale or 1)
		-- A bug model isn't saved at the origin (the Ant Warrior's sits at 60, 0, 48): centre its Body there, feet on y = 0.
		-- Lowest point over every part in world space: GetBoundingBox leans with the tilted Body, which sank the feet.
		local bottom = math.huge
		for _, p in m:GetDescendants() do
			if p:IsA("BasePart") then
				local c, s = p.CFrame, p.Size / 2
				bottom = math.min(bottom, c.Y - math.abs(c.XVector.Y) * s.X - math.abs(c.YVector.Y) * s.Y - math.abs(c.ZVector.Y) * s.Z)
			end
		end
		local at = m.Body.Position
		m:PivotTo(m:GetPivot() - Vector3.new(at.X, bottom, at.Z))
	end
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") then
			p.Anchored = true -- a borrowed bug model has loose parts (bugs weld them in BugView)
			if p.Name == "Banner" then
				p.Color = Config.Flags.ally -- heroes fly the player's team flag
			end
		end
	end
	return m
end

return Heroes
