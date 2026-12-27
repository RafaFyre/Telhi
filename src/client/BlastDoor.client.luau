-- Slides the blast doors in the perimeter walls (tagged BlastDoor, tools/build-fortress.py) into the walls beside them while the server
-- says they're Open (an attribute on the gate, Structures.luau). Each client moves its own copy; the server's stay shut.
local CollectionService = game:GetService("CollectionService")
local TweenService = game:GetService("TweenService")

local SLIDE = TweenInfo.new(1.2, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)

local function add(door)
	task.wait(1) -- for the rest of it to come from the server
	local left, right = door:WaitForChild("Left", 10), door:WaitForChild("Right", 10)
	local a, b = left and left:WaitForChild("Leaf", 10), right and right:WaitForChild("Leaf", 10)
	if not (a and b) or not door.Parent then
		return
	end
	local gate, away = door.Parent, b.Position - a.Position -- the leaves touch when shut, so from middle to middle is a leaf's width
	local shut = {}
	for leaf, way in { [left] = -away, [right] = away } do
		for _, p in leaf:GetChildren() do
			shut[p] = { p.CFrame, p.CFrame + way }
		end
	end
	local function move()
		for p, at in shut do
			TweenService:Create(p, SLIDE, { CFrame = if gate:GetAttribute("Open") then at[2] else at[1] }):Play()
		end
	end
	gate:GetAttributeChangedSignal("Open"):Connect(move)
	move()
end

CollectionService:GetInstanceAddedSignal("BlastDoor"):Connect(add)
for _, door in CollectionService:GetTagged("BlastDoor") do
	task.spawn(add, door)
end
