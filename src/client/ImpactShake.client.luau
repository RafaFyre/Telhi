-- Shakes the camera when a heavy shell lands nearby (Bugs.luau fires Impact with where and how heavy). Trauma builds
-- with each blast, falls off with distance, and decays; the shake is trauma squared, so small blasts stay subtle.
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local REACH = 150 -- studs: further than this, a blast doesn't shake you
local FULL = 12 -- shell weight that shakes at full strength up close
local DECAY = 1.5 -- trauma lost a second
local trauma = 0

local impact = ReplicatedStorage:WaitForChild("Impact") :: RemoteEvent
impact.OnClientEvent:Connect(function(pos: Vector3, shell: number)
	if GuiService.ReducedMotionEnabled then
		return -- the player turned on Reduced Motion in Roblox's settings
	end
	local d = (workspace.CurrentCamera.Focus.Position - pos).Magnitude
	trauma = math.min(1, trauma + shell / FULL * math.clamp(1 - d / REACH, 0, 1))
end)

-- Just after Roblox's camera has placed itself, which it redoes from scratch every frame, so the offset never builds up.
RunService:BindToRenderStep("ImpactShake", Enum.RenderPriority.Camera.Value + 1, function(dt)
	if trauma <= 0 then
		return
	end
	local s = trauma * trauma * 0.05 -- radians at full trauma
	local t = os.clock() * 25
	local camera = workspace.CurrentCamera
	camera.CFrame *= CFrame.Angles(math.noise(t, 1.5) * s, math.noise(t, 7.5) * s, math.noise(t, 13.5) * s * 0.5)
	trauma = math.max(0, trauma - dt * DECAY)
end)
