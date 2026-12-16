-- Shift lock while playing a hero: the mouse stays locked to the screen centre and the hero always faces where the
-- camera looks. Hold Left Alt for a free cursor (to click the Proving Grounds list, buttons); the Telhi settings menu
-- and Roblox's own menu free it too.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local OFFSET = Vector3.new(2, 0, 0) -- camera over the right shoulder, so the hero doesn't hide the centre of the screen

local locked = false
local function setLocked(hum: Humanoid?, value: boolean)
	if hum then
		hum.AutoRotate = not value
		hum.CameraOffset = if value then OFFSET else Vector3.zero
	end
	if locked ~= value then
		locked = value
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	end
end

-- After the camera scripts, which reset MouseBehavior every frame.
RunService:BindToRenderStep("TelhiShiftLock", Enum.RenderPriority.Camera.Value + 1, function()
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local want = hum ~= nil and root ~= nil and hum.Health > 0
		and player:GetAttribute("Mode") ~= nil
		and not player:GetAttribute("MenuOpen")
		and not player:GetAttribute("Strategic") -- Strategic View needs a free cursor
		and not GuiService.MenuIsOpen
		and not UserInputService:IsKeyDown(Enum.KeyCode.LeftAlt)
	setLocked(hum, want)
	if not want then
		return
	end
	UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
	local look = workspace.CurrentCamera.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude > 1e-3 then
		local r = root :: BasePart
		r.CFrame = CFrame.lookAt(r.Position, r.Position + flat)
	end
end)
