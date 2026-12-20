-- Stress-test readout, shown while a "/stress" test runs (src/server/Stress.luau): what the client draws, its frame
-- rate, the snapshot data it receives and what a server tick costs.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BugView = require(script.Parent.BugView)

local gui = Instance.new("ScreenGui")
gui.Name = "TelhiStress"
gui.ResetOnSpawn = false
gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
local label = Instance.new("TextLabel")
label.Size = UDim2.fromOffset(1100, 26)
label.Position = UDim2.new(0.5, -550, 0, 110) -- below the Director's banner, which covered it
label.BackgroundColor3 = Color3.new(0, 0, 0)
label.BackgroundTransparency = 0.35
label.TextColor3 = Color3.new(1, 1, 1)
label.Font = Enum.Font.Code
label.TextSize = 16
label.Parent = gui

local frames = 0
RunService.PreRender:Connect(function()
	frames += 1
end)

while true do
	local bytes0, frames0 = BugView.bytes, frames
	task.wait(1)
	gui.Enabled = ReplicatedStorage:GetAttribute("StressTest") ~= nil
	if not gui.Enabled then
		continue -- no test running: nothing to count every bug for
	end
	local n, blocks, meshes, regiments, troops = 0, 0, 0, 0, 0
	for _ in BugView.bugs do
		n += 1
	end
	for _, b in BugView.blocks do
		blocks += 1
		troops += b.alive
		if #b.rows > 0 then
			meshes += 1
		end
	end
	for _, r in BugView.regiments do
		regiments += 1
		troops += r.count
	end
	label.Text = string.format(
		"drawn %d | rigs %d | flips %d | dots %d | blocks %d (%d whole) | regiments %d | troops %d | %d fps | snapshots %.1f KB/s | server tick %s ms",
		n, BugView.rigs, BugView.flips, n - BugView.rigs - BugView.flips, blocks, meshes, regiments, troops,
		frames - frames0, (BugView.bytes - bytes0) / 1024, tostring(ReplicatedStorage:GetAttribute("BugStepMs") or "?")
	)
end
