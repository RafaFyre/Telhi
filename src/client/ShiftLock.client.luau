-- Shift lock while playing a hero: the mouse stays locked to the screen centre and the hero always faces where the
-- camera looks. The camera itself is on HeroArm all through a battle. Hold Left Alt for a free cursor (to click the Proving Grounds list, buttons); the Telhi settings menu
-- and Roblox's own menu free it too.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Heroes = require(ReplicatedStorage.Shared.Heroes) -- the active hero's gun sets the reticle height

local HeroArm = require(script.Parent.HeroArm)

local player = Players.LocalPlayer

-- Reticle at the exact screen centre (where the locked mouse aims); replaces the mouse icon while locked.
local reticle = Instance.new("ScreenGui")
reticle.Name = "Reticle"
reticle.IgnoreGuiInset = true
reticle.ResetOnSpawn = false
reticle.Enabled = false
reticle.Parent = player:WaitForChild("PlayerGui")
local cross = Instance.new("Frame") -- 0x0 at the aim point; ranged heroes move it up to Heroes.GUN_AIM_Y
cross.BackgroundTransparency = 1
cross.Position = UDim2.fromScale(0.5, 0.5)
cross.Parent = reticle
for _, size in { Vector2.new(16, 2), Vector2.new(2, 16) } do
	local bar = Instance.new("Frame")
	bar.AnchorPoint = Vector2.new(0.5, 0.5)
	bar.Size = UDim2.fromOffset(size.X, size.Y)
	bar.BackgroundColor3 = Color3.new(1, 1, 1)
	bar.BorderSizePixel = 0
	local outline = Instance.new("UIStroke")
	outline.Transparency = 0.4
	outline.Parent = bar
	bar.Parent = cross
end

local locked = false
local function setLocked(hum: Humanoid?, value: boolean)
	if hum then
		hum.AutoRotate = not value
	end
	if locked ~= value then
		locked = value
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = not value
		reticle.Enabled = value
	end
end

-- Puts the camera on its arm. Roblox's own camera turns it with the mouse, stick or finger; only its place is ours.
-- Strategic View, a leap, the arrival and the drill's scenes have the camera to themselves (Scriptable).
local armed: Model? = nil -- the hero it's on
local function arm(char: Model?, root: BasePart?, dt: number)
	local cam = workspace.CurrentCamera
	local on = char ~= nil and root ~= nil and player:GetAttribute("Mode") ~= nil and cam.CameraType == Enum.CameraType.Custom
	player.CameraMinZoomDistance = if on then 5 else 0.5 -- the wheel can't take Roblox's camera into first person, which hides the hero
	if armed and not (on and armed == char) then
		HeroArm.reset()
	end
	if on then
		cam.CFrame = HeroArm.frame(char :: Model, root :: BasePart, if armed then HeroArm.tip(dt) else nil) -- back from elsewhere: behind the hero again
	end
	armed = if on then char else nil
end
RunService:BindToRenderStep("TelhiArmBefore", Enum.RenderPriority.Input.Value - 1, HeroArm.before)

-- After the camera scripts, which reset MouseBehavior every frame.
RunService:BindToRenderStep("TelhiShiftLock", Enum.RenderPriority.Camera.Value + 1, function(dt: number)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	arm(char, root, dt)
	local want = hum ~= nil and root ~= nil and hum.Health > 0
		and player:GetAttribute("Mode") ~= nil
		and not player:GetAttribute("DrillCamera")
		and not player:GetAttribute("MenuOpen")
		and not player:GetAttribute("ArmoryOpen") -- the armory needs a free cursor
		and not player:GetAttribute("ClashConsulting") -- select the assigned army wing
		and not player:GetAttribute("Strategic") -- Strategic View needs a free cursor
		and not player:GetAttribute("Arriving") -- the arrival turns your hero and the camera
		and not GuiService.MenuIsOpen
		and not UserInputService:IsKeyDown(Enum.KeyCode.LeftAlt)
	setLocked(hum, want)
	if not want then
		return
	end
	UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
	cross.Position = UDim2.fromScale(0.5, if Heroes.active(player).gun then Heroes.GUN_AIM_Y else 0.5)
	local look = HeroArm.turn().LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude > 1e-3 and not player:GetAttribute("Executing") and not (char :: Model):GetAttribute("Climbing") then -- on a wall HeroClimb turns it
		local r = root :: BasePart
		r.CFrame = CFrame.lookAt(r.Position, r.Position + flat)
	end
end)
