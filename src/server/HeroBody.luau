-- Builds a player's character from their hero's model (Models/Heroes): the Roblox avatar is never loaded.
-- A Humanoid drives an invisible root box, so walking, jumping, controls and camera are Roblox's own; the model is
-- welded to the box and only rides along, so its shape is free.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Heroes = require(ReplicatedStorage.Shared.Heroes)
local Surfaces = require(ReplicatedStorage.Shared.Surfaces)

local HeroBody = {}

-- Root 2 studs tall with a 2-stud hip, like a default R15 avatar, so code that offsets from the root (strike arc,
-- ability fx, spawn heights) still lands where it did. shortcut: one hip height for every hero; make it per hero if a
-- hero's legs are much shorter or longer than 2 studs.
local HIP = 2
HeroBody.ROOT_Y = HIP + 1 -- root centre above the feet
local DEATH_SOUNDS = {
	"rbxassetid://127196134421547", -- hero_death_1 (the third upload, 84888629852396, no longer loads)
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
	local SP = game:GetService("StarterPlayer") -- a leap (Leap.client) takes the place of the jump
	hum.JumpPower = if hero.leap then 0 else SP.CharacterJumpPower
	hum.JumpHeight = if hero.leap then 0 else SP.CharacterJumpHeight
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

-- Plays a keyed move (Moves.luau: "leap", "raise", "tap") on every client. The count makes the same one play again.
function HeroBody.move(char: Model, name: string)
	local body = char:FindFirstChild("HeroBody") and char.HeroBody:FindFirstChild("Body")
	if body then
		local n = tonumber(string.match(body:GetAttribute("Move") or "", "%d+")) or 0
		body:SetAttribute("Move", name .. " " .. n + 1)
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

-- Falls (docs/mobility-plan.md sections 2 and 9): a hero takes 1 damage for every FALL studs it drops, through any
-- armor, as bugs do. A player's hero on a wall or wire (its client says which, HeroClimb) isn't falling: the server
-- believes it while the root is near that surface.
local FALL = 10
local surfaceRemote = Instance.new("RemoteEvent")
surfaceRemote.Name = "HeroSurface"
surfaceRemote.Parent = ReplicatedStorage
local surfaceOf = {} :: { [Player]: number }
surfaceRemote.OnServerEvent:Connect(function(plr, s)
	if typeof(s) == "number" and s == s and (s == 0 or Surfaces.list[s] ~= nil) then
		surfaceOf[plr] = s
	end
end)
Players.PlayerRemoving:Connect(function(plr)
	surfaceOf[plr] = nil
end)

-- Flight (hero.flight, HeroFlight.client): the client flies its own hero and says when it's in the air, which the
-- Humanoid's Flying attribute carries (no fall damage; Fierce Wings burns, Abilities).
-- shortcut: trusts the client on flight time and height; check them here if fliers start cheating.
local flightRemote = Instance.new("RemoteEvent")
flightRemote.Name = "HeroFlight"
flightRemote.Parent = ReplicatedStorage
flightRemote.OnServerEvent:Connect(function(plr, on)
	local hum = plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")
	if hum and typeof(on) == "boolean" then
		hum:SetAttribute("Flying", on and Heroes.active(plr).flight ~= nil or nil)
	end
end)

local tops = setmetatable({}, { __mode = "k" }) :: { [BasePart]: number } -- root -> highest it's been since it left the floor
local floorRays = RaycastParams.new()
floorRays.FilterType = Enum.RaycastFilterType.Exclude

-- Whether a point is on board a War Turtle, whose decks only clients have (WarTurtle.luau sets it): no falling there.
HeroBody.aboard = function(_at: Vector3): boolean
	return false
end

local filtered = {} -- the characters the filter was last set for (setting it every tick is costly)
-- Once a tick (Main): heroes as Bugs.heroes() gives them.
function HeroBody.falls(heroes)
	local same = #filtered == #heroes
	for i, h in heroes do
		same = same and filtered[i] == h.root.Parent
	end
	if not same then
		filtered = {}
		for i, h in heroes do
			filtered[i] = h.root.Parent
		end
		floorRays.FilterDescendantsInstances = filtered
	end
	for _, h in heroes do
		local root, y = h.root, h.root.Position.Y
		local s = if typeof(h.owner) == "Instance" then surfaceOf[h.owner] or 0 else 0
		local on = Surfaces.list[s]
		local held = on ~= nil and s ~= 0 and math.abs(on.cf:PointToObjectSpace(root.Position).Y) < HeroBody.ROOT_Y + 3
		if h.hum:GetAttribute("Flying") or h.hum:GetAttribute("Arriving") or HeroBody.aboard(root.Position) then
			tops[root] = nil -- flying or gliding down: it lands softly
		elseif held or workspace:Raycast(root.Position, Vector3.new(0, -(HeroBody.ROOT_Y + 0.6), 0), floorRays) then
			local top = tops[root]
			if top and top - y >= FALL and h.hum.Health > 0 then
				h.hum:TakeDamage((top - y) // FALL * h.hero.toughness)
			end
			tops[root] = nil
		else
			tops[root] = math.max(tops[root] or y, y)
		end
	end
end

return HeroBody
