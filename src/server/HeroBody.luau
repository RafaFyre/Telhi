-- Builds a player's character from their hero's model (Models/Heroes): the Roblox avatar is never loaded.
-- A Humanoid drives an invisible root box, so walking, jumping, controls and camera are Roblox's own; the model is
-- welded to the box and only rides along, so its shape is free.
local HttpService = game:GetService("HttpService")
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

local FRAMED = { Body = true, Head = true, Armor = true, Arm = true, Forearm = true, WeaponArm = true, WeaponForearm = true } -- the parts the camera makes room for

-- Puts `hero`'s model on the character, replacing the one it wears.
local function mount(char: Model, hero)
	local root = char.HumanoidRootPart :: BasePart
	local old = char:FindFirstChild("HeroBody")

	local drawn = table.clone(hero) -- always built with the hero's own weapon; HeroBody.hold puts any other in its hands
	drawn.weapons, drawn.holds = Heroes.byId[hero.id].weapons, Heroes.byId[hero.id].holds
	local model = Heroes.buildModel(drawn) -- standing on y = 0 at the origin, facing -Z, like the root's own frame
	local body = model.Body :: BasePart
	root.Size = Vector3.new(body.Size.X, 2, body.Size.Z) -- the hero's footprint: what bumps into walls and other heroes
	local height, left, right = 0, 0, 0 -- of its body, head, arms and armor, without flag and weapons: how far off the camera stands (HeroArm)
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") and FRAMED[p.Name] then
			local c, s = p.CFrame, p.Size / 2
			local x = math.abs(c.XVector.X) * s.X + math.abs(c.YVector.X) * s.Y + math.abs(c.ZVector.X) * s.Z
			height = math.max(height, c.Y + math.abs(c.XVector.Y) * s.X + math.abs(c.YVector.Y) * s.Y + math.abs(c.ZVector.Y) * s.Z)
			left, right = math.min(left, c.X - x), math.max(right, c.X + x)
		end
	end
	model:SetAttribute("Height", height)
	model:SetAttribute("Width", right - left)
	local feet = CFrame.new(0, -HeroBody.ROOT_Y, 0)
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p.CFrame = root.CFrame * feet * p.CFrame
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
	model:SetAttribute("Hero", hero.id) -- BugAnim: the hero's own sway
	model:SetAttribute("Rig", #model:GetDescendants()) -- BugAnim waits for all of it to reach the client
	if old then old:Destroy() end
	model.Parent = char
	HeroBody.hold(char, hero)
end

-- Puts `hero`'s weapons in its hands. The body stays as it is: this only says what it holds, and every client puts
-- the weapon in its hand and moves its arms to hold and use it (BugAnim's hold). Any of Gear.weapons, at any time.
function HeroBody.hold(char: Model, hero)
	local model = (char :: any).HeroBody
	local own = hero.weapons == Heroes.byId[hero.id].weapons
	model:SetAttribute("Held", if own then nil else hero.kit or HttpService:JSONEncode(hero.weapons))
	model:SetAttribute("Resting", hero.resting) -- BugAnim: weapons he holds but isn't fighting with
	model:SetAttribute("Weapon", hero.weapon) -- BugAnim: whose swing or kick it is
	model:SetAttribute("Gun", hero.gun ~= nil) -- BugAnim: a ranged hero's shots get no sword sound
end

function HeroBody.dress(char: Model, hero)
	mount(char, hero)
	local hum = char:FindFirstChildOfClass("Humanoid") :: Humanoid
	local SP = game:GetService("StarterPlayer") -- a leap (Leap.client) takes the place of the jump
	hum.JumpPower = if hero.leap then 0 else SP.CharacterJumpPower
	hum.JumpHeight = if hero.leap then 0 else SP.CharacterJumpHeight
	hum:SetAttribute("Walk", hero.speed) -- its own pace; BaseWalk: that with whatever is speeding or slowing it (Abilities)
	hum:SetAttribute("BaseWalk", hero.speed)
	if os.clock() >= (hum:GetAttribute("StunUntil") or 0) then
		hum.WalkSpeed = hero.speed
	end
	hum.MaxHealth = hero.hp
	hum.Health = hero.hp
end

-- Plays the hero's weapon swing on every client (BugAnim watches Body's Attack attribute, same as for bugs).
-- pitch: a shot's, how far up it goes (radians): BugAnim tilts the gun to it.
function HeroBody.swing(char: Model, pitch: number?)
	local body = char:FindFirstChild("HeroBody") and char.HeroBody:FindFirstChild("Body")
	if body then
		if pitch then
			body:SetAttribute("Aim", pitch)
		end
		body:SetAttribute("Attack", (body:GetAttribute("Attack") or 0) + 1)
	end
end

-- Plays the hero's parry (Swings.parry) on every client: BugAnim watches the Parry attribute.
function HeroBody.parry(char: Model)
	local body = char:FindFirstChild("HeroBody") and char.HeroBody:FindFirstChild("Body")
	if body then
		body:SetAttribute("Parry", (body:GetAttribute("Parry") or 0) + 1)
	end
end

-- Plays an execution (Executions.luau) on every client. The count makes the same one play again.
function HeroBody.execute(char: Model, name: string)
	local body = char:FindFirstChild("HeroBody") and char.HeroBody:FindFirstChild("Body")
	if body then
		local n = tonumber(string.match(body:GetAttribute("Execute") or "", "%d+")) or 0
		body:SetAttribute("Execute", name .. " " .. n + 1)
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

local function floorOf(root: BasePart): Vector3? -- what's under his feet: a part, or a pile of the dead (a player's has parts only on his own client)
	local down = Vector3.new(0, -(HeroBody.ROOT_Y + 0.6), 0)
	local hit = workspace:Raycast(root.Position, down, floorRays)
	return if hit then hit.Position else (Surfaces.pileOn(root.Position, root.Position + down))
end
local filtered = {} -- the roots the filter was last set for: all a ray can hit of a hero (mount), and far cheaper to set than whole characters
-- Once a tick (Main): heroes as Bugs.heroes() gives them.
function HeroBody.falls(heroes)
	local same = #filtered == #heroes
	for i, h in heroes do
		same = same and filtered[i] == h.root
	end
	if not same then
		filtered = {}
		for i, h in heroes do
			filtered[i] = h.root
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
		elseif held or floorOf(root) then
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
