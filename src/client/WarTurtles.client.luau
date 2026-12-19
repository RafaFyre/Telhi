-- Draws the War Turtle creeps (server WarTurtle.luau), big and baby, and makes them solid: your hero can walk up the ramp
-- at a big one's back, stand on any deck and ride along. Not BugView's work like other bugs: a thing you stand on can't jitter,
-- so its place comes in its own remote and is drawn a little late, gliding between two known places.
-- Each client moves its own copy and carries its own hero, before physics runs, so the deck never slides underfoot.
-- shortcut: only players ride; the server walks AI heroes and has no decks for them.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local TurtleModel = require(ReplicatedStorage.Shared.TurtleModel)

local LATE = 0.2 -- seconds behind the server it's drawn: two of its ticks
local ROOT_Y = 3 -- HeroBody.ROOT_Y: the root's centre above the feet
local JUMP = 40 -- studs over the deck a rider stays carried, so jumping on it lands where it left
local player = Players.LocalPlayer

local turtles = {} -- id -> { model, parts, offsets, legs, places = { { t, at, yaw } }, base, walked, born, seen, bar, fill }
local riding = nil -- the one your hero is on
local rays = RaycastParams.new()
rays.FilterType = Enum.RaycastFilterType.Include

local function refilter()
	local models = {}
	for _, t in turtles do
		table.insert(models, t.model)
	end
	rays.FilterDescendantsInstances = models
end

local function add(id: number, name: string)
	local model, legs = TurtleModel.fortress(name)
	local k = TurtleModel.sizes[name].scale / 2 -- its size, the War Turtle's 1
	local t = { k = k, model = model, parts = {}, offsets = {}, legs = {}, places = {}, base = nil, walked = 0, born = os.clock(), seen = -1, cframes = {} }
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			table.insert(t.parts, p)
			table.insert(t.offsets, p.CFrame) -- it's made standing at the origin
			if p.Name == "Banner" then
				p.Color = Config.Flags.ally
			end
		end
	end
	for _, l in legs do
		table.insert(t.legs, { i = table.find(t.parts, l.p), hip = l.hip, leg = l.hip:ToObjectSpace(l.p.CFrame), phase = l.phase })
	end
	local gui = Instance.new("BillboardGui") -- its health, from its first hit on
	gui.Size = UDim2.fromOffset(140, 12)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 12 * k, 0)
	gui.AlwaysOnTop, gui.MaxDistance, gui.Enabled = true, 800, false
	local back = Instance.new("Frame")
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3, back.BorderSizePixel = Color3.new(0, 0, 0), 0
	back.Parent = gui
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3, fill.BorderSizePixel = Color3.fromRGB(110, 220, 70), 0
	fill.Parent = back
	gui.Parent = model:FindFirstChild("Banner")
	t.bar, t.fill = gui, fill
	turtles[id] = t
	return t
end

-- time: the server's. list: every War Turtle on the field, { id, name, x, y, z, yaw, share of its health left }.
(ReplicatedStorage:WaitForChild("WarTurtles") :: RemoteEvent).OnClientEvent:Connect(function(time: number, list)
	local here, changed = {}, false
	for _, r in list do
		local id = r[1]
		here[id] = true
		changed = changed or not turtles[id]
		local t = turtles[id] or add(id, r[2])
		table.insert(t.places, { t = time, at = Vector3.new(r[3], r[4], r[5]), yaw = r[6] })
		if #t.places > 10 then
			table.remove(t.places, 1)
		end
		t.bar.Enabled = r[7] < 1
		t.fill.Size = UDim2.fromScale(r[7], 1)
	end
	for id, t in turtles do
		if not here[id] then
			t.model:Destroy()
			turtles[id] = nil
			changed = true
			if riding == t then
				riding = nil
			end
		end
	end
	if changed then
		refilter() -- not on every packet: setting a filter is costly
	end
end)

-- Where it stands at server time `at`, between the two places either side.
local function poseAt(places, at: number): CFrame
	local a, b = places[1], places[1]
	for _, p in places do
		b = p
		if p.t >= at then
			break
		end
		a = p
	end
	local k = if b.t > a.t then math.clamp((at - a.t) / (b.t - a.t), 0, 1) else 1
	local turn = (b.yaw - a.yaw + math.pi) % (2 * math.pi) - math.pi -- the short way round
	return CFrame.new(a.at:Lerp(b.at, k)) * CFrame.Angles(0, a.yaw + turn * k, 0)
end

-- The turtle under your hero's feet, where it was drawn last; a rider in the air over it still counts.
local function under(root: BasePart?, hum: Humanoid?)
	if not (root and hum) or hum.Health <= 0 or hum:GetAttribute("Aloft") or (root.Parent :: Instance):GetAttribute("Climbing") then
		return nil
	end
	local hit = workspace:Raycast(root.Position, Vector3.new(0, -(ROOT_Y + (if riding then JUMP else 1.5)), 0), rays)
	if hit then
		for _, t in turtles do
			if hit.Instance:IsDescendantOf(t.model) then
				return t
			end
		end
	end
	return nil
end

RunService.PreSimulation:Connect(function()
	if not next(turtles) then
		return
	end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	riding = under(root, hum)
	local at, now = workspace:GetServerTimeNow() - LATE, os.clock()
	for _, t in turtles do
		local base = poseAt(t.places, at)
		local was = t.base
		if was then
			-- Legs swing by studs walked, so it stands square when it stops; turning on the spot they step too.
			local turned = math.acos(math.clamp(base.LookVector:Dot(was.LookVector), -1, 1))
			t.walked += (base.Position - was.Position).Magnitude + turned * 20 * t.k
		end
		t.base = base
		local seen = math.clamp((now - t.born) / Config.Turtle.fade, 0, 1)
		if seen ~= t.seen then
			t.seen = seen
			for _, p in t.parts do
				p.LocalTransparencyModifier = 1 - seen
			end
		end
		if base == was and t.model.Parent then
			continue -- standing still: its parts, and whoever rides it, are where they were put last
		end
		local cframes = t.cframes
		for i, off in t.offsets do
			cframes[i] = base * off
		end
		for _, l in t.legs do
			cframes[l.i] = base * l.hip * CFrame.Angles(0, 0, math.sin(t.walked / (6 * t.k) + l.phase) * 0.35) * l.leg
		end
		if not t.model.Parent then
			t.model.Parent = workspace
			refilter() -- it's in the world now, for the ray that finds who stands on it
		end
		workspace:BulkMoveTo(t.parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
		if riding == t and was and root then
			root.CFrame = root.CFrame.Rotation + base * was:PointToObjectSpace(root.Position)
		end
	end
end)
