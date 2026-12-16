-- Points the camera at each new hero body. The server builds characters itself (HeroBody.spawn), and on a respawn
-- Roblox leaves the camera on the old, destroyed Humanoid instead of following the new one.
local Players = game:GetService("Players")

local function follow(char: Model)
	local hum = char:WaitForChild("Humanoid", 10)
	if hum and Players.LocalPlayer.Character == char then
		workspace.CurrentCamera.CameraSubject = hum
	end
end

Players.LocalPlayer.CharacterAdded:Connect(follow)
if Players.LocalPlayer.Character then
	task.spawn(follow, Players.LocalPlayer.Character)
end
