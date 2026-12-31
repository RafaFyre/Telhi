-- Moves every elevator (tagged Elevator, tools/build-huge-fort.py) as Lift.luau says, on each client by itself, and carries your hero in its car.
-- Its call buttons, and the panel in the car, are prompts; where it has more than two stops the panel is a list to click.
-- shortcut: another player's hero in the same car is seen a little behind it, as the network has it; carry those here too if that looks bad.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Lift = require(ReplicatedStorage.Shared.Lift)
local Ui = require(script.Parent.Ui)
local remote = ReplicatedStorage:WaitForChild("Lift") :: RemoteEvent
local player = Players.LocalPlayer

local HALF, SHOWS = 4.5, 6.5 -- a leaf's width, and how far from the middle it shows: past that it's in the wall (as built)
local ACROSS, BACK, FRONT, INSIDE = 6.2, 6.2, 7, 3.6 -- the shaft about its middle; how near the doors one may stand as they shut
local TALL = 11 -- the car

local lifts = {} -- model -> see add
local gui: ScreenGui? = nil -- the list of floors
local listed -- the elevator it's for

local function close()
	if gui then
		gui:Destroy()
		gui, listed = nil, nil
		player:SetAttribute("ElevatorOpen", nil) -- ShiftLock.client.luau leaves the cursor free while it's on
	end
end

local function title(s): string
	return s.name:sub(1, 1) .. s.name:sub(2):lower()
end

local function list(l)
	close()
	local g = Instance.new("ScreenGui")
	g.Name, g.ResetOnSpawn = "Elevator", false
	local rows = #l.stops
	local sheet = Ui.plate(g, UDim2.fromOffset(300, 70 + rows * 34), UDim2.fromScale(0.5, 0.5), false)
	sheet.AnchorPoint = Vector2.new(0.5, 0.5)
	local fit = Instance.new("UIScale") -- a small screen has all of it too
	fit.Scale = math.min(1, workspace.CurrentCamera.ViewportSize.Y / (110 + rows * 34))
	fit.Parent = sheet
	for i, s in l.stops do -- the top floor on top
		local here = s.height == l.height
		Ui.button(sheet, title(s), UDim2.new(1, -40, 0, 30), UDim2.fromOffset(20, 18 + (rows - i) * 34), if here then Ui.YELLOW else Ui.STEEL, function()
			if not here then
				remote:FireServer(l.model, s.height)
			end
			close()
		end)
	end
	Ui.button(sheet, "Close", UDim2.new(1, -40, 0, 30), UDim2.new(0, 20, 1, -44), Ui.RED, close)
	g.Parent = player:WaitForChild("PlayerGui")
	gui, listed = g, l
	player:SetAttribute("ElevatorOpen", true)
end

local function prompt(at: BasePart, action: string, object: string, reach: number, act: () -> ()): ProximityPrompt
	local p = Instance.new("ProximityPrompt")
	p.ActionText, p.ObjectText, p.MaxActivationDistance = action, object, reach
	p.RequiresLineOfSight = false
	p.Triggered:Connect(act)
	p.Parent = at
	return p
end

local function add(model)
	task.wait(1) -- for the rest of it to come from the server
	local car = model:WaitForChild("Car", 10)
	local floor = car and car:WaitForChild("Car floor", 10)
	local panel = car and car:WaitForChild("Car buttons", 10)
	local stops = Lift.stops(model)
	if not (floor and panel and stops[1]) or not model:IsDescendantOf(workspace) then
		return
	end
	local l = { model = model, stops = stops, parts = {}, rest = {}, frames = {}, leaves = {}, height = stops[1].height, bottom = stops[1].height, ground = floor.Position.Y - floor.Size.Y / 2 - stops[1].height }
	for _, p in car:GetDescendants() do
		if p:IsA("BasePart") then
			table.insert(l.parts, p)
			table.insert(l.rest, p.CFrame)
		end
	end
	local first = stops[1].model
	local left, right = first:FindFirstChild("Elevator door left"), first:FindFirstChild("Elevator door right")
	local flat = Vector3.new(1, 0, 1)
	local across = ((right.Position - left.Position) * flat).Unit
	local out = ((left.Position + right.Position) / 2 - floor.Position) * flat
	l.middle, l.across, l.out = floor.Position * flat, across, out.Unit
	for _, s in stops do
		for side, sign in { left = -1, right = 1 } do
			for _, name in { "Elevator door ", "Elevator stripe " } do
				local p = s.model:FindFirstChild(name .. side)
				if p then
					local way = p.CFrame:VectorToObjectSpace(across)
					way = Vector3.new(math.abs(way.X), math.abs(way.Y), math.abs(way.Z)) -- which of its sizes is its width
					local at = p.CFrame - across * (p.Position - l.middle):Dot(across)
					table.insert(l.leaves, { part = p, stop = s.height, at = at, way = way, thin = p.Size - way * p.Size:Dot(way), sign = sign, solid = name == "Elevator door " })
				end
			end
		end
		local button = s.model:FindFirstChild("Call button")
		if button then
			s.prompt = prompt(button, "Call", "Elevator", Lift.REACH, function()
				remote:FireServer(model, s.height)
			end)
		end
	end
	l.prompt = prompt(panel, if #stops == 2 then "Ride" else "Choose a floor", "Elevator", 12, function()
		if #stops > 2 then
			list(l)
		else
			remote:FireServer(model, stops[if l.height == stops[1].height then 2 else 1].height)
		end
	end)
	lifts[model] = l
end

-- Where in the shaft your hero is: across it, towards its doors, and over the car's floor; nil if not in it
local function inside(l, root: BasePart): (number?, number?)
	local off = root.Position - l.middle
	local u, v, up = off:Dot(l.across), off:Dot(l.out), root.Position.Y - l.ground - l.height
	if math.abs(u) < ACROSS and v > -BACK and v < FRONT and up > 0 and up < TALL then
		return u, v
	end
	return nil
end

local function pose(l, height: number, stop: number, open: number, root: BasePart?)
	local dy = height - l.height
	local moving = open == 0
	if root and moving and not l.moving or root and dy ~= 0 then
		local u, v = inside(l, root)
		if u then -- up or down with it, and in from between the doors
			root.CFrame += Vector3.new(0, dy, 0) - l.out * math.max(0, v - INSIDE)
		end
	end
	if dy ~= 0 or not l.at then
		for i, r in l.rest do
			l.frames[i] = r + Vector3.new(0, height - l.bottom, 0)
		end
		workspace:BulkMoveTo(l.parts, l.frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
	for _, d in l.leaves do
		local k = if d.stop == stop then open else 0
		if k ~= d.open then
			d.open = k
			local wide = math.min(HALF, SHOWS - HALF * k)
			d.part.Size = d.thin + d.way * wide
			d.part.CFrame = d.at + l.across * d.sign * (HALF * k + wide / 2)
			d.part.CanCollide = d.solid and k < 0.01
		end
	end
	for _, s in l.stops do
		if s.prompt then
			s.prompt.Enabled = not (s.height == stop and open > 0)
		end
	end
	l.prompt.Enabled = not moving and listed ~= l
	l.height, l.moving, l.at = height, moving, true
end

-- Before each step of the physics, so that the floor and who stands on it move as one
RunService.PreSimulation:Connect(function()
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	for model, l in lifts do
		local to = model:GetAttribute("To") or l.bottom
		local height, stop, open = Lift.at(model:GetAttribute("From") or to, to, workspace:GetServerTimeNow() - (model:GetAttribute("Start") or 0))
		local listing = listed == l
		if height ~= l.height or open ~= l.open or listing ~= l.listing then
			pose(l, height, stop, open, if l.at then root else nil)
			l.open, l.listing = open, listing
		end
		if listing and not (root and inside(l, root)) then
			close() -- stepped out, or fell
		end
	end
end)

CollectionService:GetInstanceAddedSignal("Elevator"):Connect(add)
CollectionService:GetInstanceRemovedSignal("Elevator"):Connect(function(model)
	if listed and listed.model == model then
		close()
	end
	lifts[model] = nil
end)
for _, model in CollectionService:GetTagged("Elevator") do
	task.spawn(add, model)
end
