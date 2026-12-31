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
local LockOn = require(script.Parent.LockOn)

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
local bars = {}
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
	table.insert(bars, bar)
end
-- White, or on an enemy you're locked on to (LockOn): red, yellow while it's out of your gun's range.
local LOCKED, FAR = Color3.fromRGB(255, 60, 50), Color3.fromRGB(255, 205, 60)
local function paint(color: Color3)
	for _, bar in bars do
		bar.BackgroundColor3 = color
	end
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
	local want = hum ~= nil and root ~= nil and hum.Health > 0
		and player:GetAttribute("Mode") ~= nil
		and not player:GetAttribute("DrillCamera")
		and not player:GetAttribute("MenuOpen")
		and not player:GetAttribute("ArmoryOpen") -- the armory needs a free cursor
		and not player:GetAttribute("ClashConsulting") -- select the assigned army wing
		and not player:GetAttribute("MapOpen") -- the battle map is dragged about
		and not player:GetAttribute("ElevatorOpen") -- its list of floors is clicked
		and not player:GetAttribute("Strategic") -- Strategic View needs a free cursor
		and not player:GetAttribute("Radial") -- so does the G menu (Radial.luau)
		and not player:GetAttribute("Arriving") -- the arrival turns your hero and the camera
		and not GuiService.MenuIsOpen
		and not UserInputService:IsKeyDown(Enum.KeyCode.LeftAlt)
	if not want then
		LockOn.clear()
	end
	local gun = Heroes.active(player).gun
	local y = if gun then Heroes.GUN_AIM_Y else 0.5
	local foe = root and LockOn.step(root.Position, dt)
	if foe and armed == char then
		HeroArm.face(root :: BasePart, foe, y, dt)
	end
	arm(char, root, dt)
	setLocked(hum, want)
	if not want then
		return
	end
	paint(if not foe then Color3.new(1, 1, 1)
		elseif gun and (foe - (root :: BasePart).Position).Magnitude > Heroes.mine(player).gun.range then FAR
		else LOCKED)
	UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
	cross.Position = UDim2.fromScale(0.5, y)
	local look = HeroArm.turn().LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude > 1e-3 and not player:GetAttribute("Executing") and not (char :: Model):GetAttribute("Climbing") then -- on a wall HeroClimb turns it
		local r = root :: BasePart
		r.CFrame = CFrame.lookAt(r.Position, r.Position + flat)
	end
end)
