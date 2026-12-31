-- Swings every door tagged VaultDoor (the fortress's, tools/build-fortress.py) open for a player near it, as a bank vault's: its Wheel
-- spins, its Pins draw in, then it turns on its Pivot. Each client moves its own copy, by where everyone is, so all see the same.
-- A bigger one, as the Huge fort's two leaves, does it all from as much farther off, by the size of its Hub.
-- shortcut: the door itself stops no one: it is open before a hero gets there, and bugs meet the fortress as one solid mass (Surfaces.solid).
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local NEAR, LEAVE = 26, 32 -- studs from the door it opens at, and shuts past
local SECONDS = 3 -- to open, or shut
local HUB = 1.8 -- the fortress's hub is this wide
local OPEN, PIN_IN = math.rad(105), 1.3 -- how far it turns; studs its pins draw in

local doors = {} -- model -> { pivot, hub, middle, parts, rest, kinds, frames, scale, t (0 shut to 1 open), open }

local function add(model)
	task.wait(1) -- for the rest of it to come from the server
	local pivot, wheel, pins = model:WaitForChild("Pivot", 10), model:WaitForChild("Wheel", 10), model:WaitForChild("Pins", 10)
	local hub = wheel and wheel:WaitForChild("Hub", 10)
	if not (pivot and hub and pins) or not model.Parent then
		return
	end
	local d = { pivot = pivot.CFrame, hub = hub.CFrame, middle = hub.Position, parts = {}, rest = {}, kinds = {}, frames = {}, scale = hub.Size.Y / HUB, t = 0, open = false }
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			table.insert(d.parts, p)
			table.insert(d.rest, p.CFrame)
			table.insert(d.kinds, if p.Parent == wheel then "wheel" elseif p.Parent == pins then "pin" else "door")
		end
	end
	doors[model] = d
end

local function ease(v: number): number
	v = math.clamp(v, 0, 1)
	return v * v * (3 - 2 * v)
end

local function pose(d)
	local spin = ease(d.t / 0.35) * 2 * math.pi
	local back = ease((d.t - 0.1) / 0.25) * PIN_IN * d.scale
	local turn = ease((d.t - 0.35) / 0.65) * OPEN
	local door = d.pivot * CFrame.Angles(0, -turn, 0) * d.pivot:Inverse()
	local spun = door * d.hub * CFrame.Angles(spin, 0, 0) * d.hub:Inverse() -- the hub and pins are cylinders: their X is their length
	for i, r in d.rest do
		local kind = d.kinds[i]
		d.frames[i] = if kind == "wheel" then spun * r elseif kind == "pin" then door * r * CFrame.new(-back, 0, 0) else door * r
	end
	workspace:BulkMoveTo(d.parts, d.frames, Enum.BulkMoveMode.FireCFrameChanged)
end

RunService.PreRender:Connect(function(dt)
	for _, d in doors do
		local near = math.huge
		for _, plr in Players:GetPlayers() do
			local root = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				near = math.min(near, (root.Position - d.middle).Magnitude)
			end
		end
		d.open = near < (if d.open then LEAVE else NEAR) * d.scale
		local t = math.clamp(d.t + (if d.open then dt else -dt) / (SECONDS * math.sqrt(d.scale)), 0, 1)
		if t ~= d.t then
			d.t = t
			pose(d)
		end
	end
end)

CollectionService:GetInstanceAddedSignal("VaultDoor"):Connect(add)
CollectionService:GetInstanceRemovedSignal("VaultDoor"):Connect(function(model)
	doors[model] = nil
end)
for _, model in CollectionService:GetTagged("VaultDoor") do
	task.spawn(add, model)
end
