local player = game:GetService("Players").LocalPlayer
local remote = game:GetService("ReplicatedStorage"):WaitForChild("HeroQuip")
local bubbles = {}
local running = false

-- Only sample while speaking. Hero distance controls visibility even in strategy view.
local function update()
	running = true
	repeat
		local char = player.Character
		local viewer = char and char:FindFirstChild("HumanoidRootPart")
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local camera = workspace.CurrentCamera
		for root, bubble in bubbles do
			local gui = bubble.gui
			if not root:IsDescendantOf(workspace) or os.clock() >= bubble.expires
				or not viewer or not hum or hum.Health <= 0 or not char:FindFirstChild("HeroBody")
				or (viewer.Position - root.Position).Magnitude > 200 then
				gui:Destroy()
				bubbles[root] = nil
			else
				local distance = if camera then (camera.CFrame.Position - root.Position).Magnitude else 200
				local scale = math.clamp(30 / math.max(distance, 1), 1/3, 1)
				gui.Size = UDim2.fromOffset(260 * scale, 50 * scale)
				gui.Enabled = true
			end
		end
		if not next(bubbles) then break end
		task.wait(0.2)
	until false
	running = false
end

remote.OnClientEvent:Connect(function(root, text)
	if not root or not root:IsDescendantOf(workspace) then return end
	if bubbles[root] then bubbles[root].gui:Destroy() end
	local g = Instance.new("BillboardGui")
	g.Enabled = false
	g.StudsOffset, g.AlwaysOnTop = Vector3.new(0, 6, 0), true
	local t = Instance.new("TextLabel")
	t.Size, t.BackgroundColor3, t.BackgroundTransparency = UDim2.fromScale(1, 1), Color3.fromRGB(12, 14, 16), 0.15
	t.Text, t.TextScaled, t.Font, t.TextColor3 = text, true, Enum.Font.BuilderSansBold, Color3.fromRGB(232, 232, 232)
	local edge = Instance.new("UIStroke")
	edge.Color, edge.ApplyStrokeMode = Color3.fromRGB(125, 130, 135), Enum.ApplyStrokeMode.Border
	edge.Parent = t
	t.Parent = g
	g.Parent = root
	bubbles[root] = {gui = g, expires = os.clock() + 3}
	if not running then update() end
end)
