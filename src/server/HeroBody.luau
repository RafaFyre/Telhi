-- Builds a player's character from their hero's model (Models/Heroes): the Roblox avatar is never loaded.
-- A Humanoid drives an invisible root box, so walking, jumping, controls and camera are Roblox's own; the model is
-- welded to the box and only rides along, so its shape is free.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Heroes = require(ReplicatedStorage.Shared.Heroes)

local HeroBody = {}

-- Root 2 studs tall with a 2-stud hip, like a default R15 avatar, so code that offsets from the root (strike arc,
-- ability fx, spawn heights) still lands where it did. shortcut: one hip height for every hero; make it per hero if a
-- hero's legs are much shorter or longer than 2 studs.
local HIP = 2
HeroBody.ROOT_Y = HIP + 1 -- root centre above the feet
local DEATH_SOUNDS = {
	"rbxassetid://84888629852396", -- hero_death_1
	"rbxassetid://99922129469106", -- hero_death_2
}

-- Puts `hero`'s model on the character (replacing the one it wears) and gives it that hero's HP.
function HeroBody.dress(char: Model, hero)
	local root = char.HumanoidRootPart :: BasePart
	local hum = char:FindFirstChildOfClass("Humanoid") :: Humanoid
	local old = char:FindFirstChild("HeroBody")
	if old then
		old:Destroy()
	end

	local model = Heroes.buildModel(hero) -- standing on y = 0 at the origin, facing -Z, like the root's own frame
	local body = model.Body :: BasePart
	root.Size = Vector3.new(body.Size.X, 2, body.Size.Z) -- the hero's footprint: what bumps into walls and other heroes
	local feet = root.CFrame * CFrame.new(0, -HeroBody.ROOT_Y, 0)
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p.CFrame = feet * p.CFrame
			p.Anchored = false
			p.CanCollide = false
			p.CanQuery = false -- mouse.Hit (rally) and raycasts go through your own hero
			p.CanTouch = false
			p.Massless = true
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = root
			weld.Part1 = p
			weld.Parent = p
		end
	end
	model.Name = "HeroBody"
	model:SetAttribute("Gun", hero.gun ~= nil) -- BugAnim: a ranged hero's shots get no sword sound
	model:SetAttribute("Hero", hero.id) -- BugAnim: the hero's own sway
	model.Parent = char
	hum.MaxHealth = hero.hp
	hum.Health = hero.hp
end

-- Plays the hero's weapon swing on every client (BugAnim watches Body's Attack attribute, same as for bugs).
function HeroBody.swing(char: Model)
	local body = char:FindFirstChild("HeroBody") and char.HeroBody:FindFirstChild("Body")
	if body then
		body:SetAttribute("Attack", (body:GetAttribute("Attack") or 0) + 1)
	end
end

-- Plays the hero's slam (hero.slam: the Ant Captain's Smash) on every client: BugAnim watches the Slam attribute.
function HeroBody.slam(char: Model)
	local body = char:FindFirstChild("HeroBody") and char.HeroBody:FindFirstChild("Body")
	if body then
		body:SetAttribute("Slam", (body:GetAttribute("Slam") or 0) + 1)
	end
end

-- A fresh `hero` character named `name` in the workspace, its root placed at `at`. AI heroes use this directly.
function HeroBody.build(name: string, hero, at: CFrame): (Model, Humanoid)
	local char = Instance.new("Model")
	char.Name = name
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Transparency = 1
	root.CFrame = at
	root.Parent = char
	char.PrimaryPart = root

	local hum = Instance.new("Humanoid")
	hum.RigType = Enum.HumanoidRigType.R15 -- R15 stands on HipHeight; R6 would look for leg parts
	hum.HipHeight = HIP
	hum.RequiresNeck = false -- there's no neck joint; without this the Humanoid dies on spawn
	hum.Parent = char
	HeroBody.dress(char, hero)
	-- Every hero, player or AI, is built here, so this covers any hero's death. A server Play is heard by every client.
	local death = Instance.new("Sound")
	death.Name = "DeathSound"
	death.SoundId = DEATH_SOUNDS[math.random(#DEATH_SOUNDS)]
	death.RollOffMinDistance = 15
	death.Parent = root
	hum.Died:Once(function()
		death:Play()
	end)
	char.Parent = workspace
	return char, hum
end

-- Replaces the player's character with a fresh `hero`, its root placed at `at`.
function HeroBody.spawn(plr: Player, hero, at: CFrame): (Model, Humanoid)
	local old = plr.Character
	local char, hum = HeroBody.build(plr.Name, hero, at)
	plr.Character = char -- controls and camera follow this model now
	if old then
		old:Destroy()
	end
	char.HumanoidRootPart:SetNetworkOwner(plr) -- the client moves it, like a normal character
	return char, hum
end

return HeroBody
