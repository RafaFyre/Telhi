-- Draws the war turtles that bring the creeps (server Turtles.luau): the hub's turtle and tower with a ramp on its right
-- flank, or a Warband Turtle (TurtleModel.facility) for one bringing equipped warbands, placed each frame from when it set off (TurtleRun).
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TurtleRun = require(ReplicatedStorage.Shared.TurtleRun)
local Config = require(ReplicatedStorage.Shared.Config)
local TurtleModel = require(ReplicatedStorage.Shared.TurtleModel)
local Background = require(script.Parent.Background)
local Hub = require(script.Parent.Hub)

local O = CFrame.new(Config.Hub.origin) -- where Hub.model builds it
local HINGE, REACH = TurtleRun.HINGE, TurtleRun.REACH
local RAMP = math.sqrt(HINGE.Y ^ 2 + REACH ^ 2) -- its length
local LOWERED = math.atan2(HINGE.Y, REACH)

local folder = workspace:WaitForChild("Turtles")
local turtles = {} -- its Configuration -> { start, stop, model, parts, offsets, legs, head, ramp, seen }

local FAR, FAR_RATE = 500, 1 / 15 -- past this many studs from the camera one moves only this often (seconds)

-- Each kind is built once and copied for every turtle: a battle starts with one for each player.
-- { model, offsets (each part's from the middle), legs, head, ramp (places in offsets) }
local templates = {}
local function template(warband: boolean)
	if templates[warband] then
		return templates[warband]
	end
	local model = Instance.new("Model")
	model.Name = "WarTurtle"
	local legs, head
	if warband then
		legs, head = TurtleModel.facility(model, O.Position, 2, Background.part, Background.blob)
	else
		legs, head = Hub.model(model)
		TurtleModel.fewShadows(model)
	end
	Background.part(model, Vector3.new(16, 14, 3), O * CFrame.new(0, HINGE.Y + 7, HINGE.Z - 3), Color3.fromRGB(30, 22, 16)) -- the doorway
	local ramp = Background.part(model, Vector3.new(14, 1, RAMP), O, Color3.fromRGB(80, 52, 30))
	local t, parts = { model = model, offsets = {}, legs = {}, head = 0, ramp = 0 }, {}
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p.CanCollide, p.CanTouch = false, false -- the tower is solid in the hub
			table.insert(parts, p)
			table.insert(t.offsets, O:ToObjectSpace(p.CFrame))
			if p == head then
				t.head = #parts
			elseif p == ramp then
				t.ramp = #parts
			end
		end
	end
	for _, l in legs do
		table.insert(t.legs, { i = table.find(parts, l.p), hip = O:ToObjectSpace(l.hip), leg = l.hip:ToObjectSpace(l.p.CFrame), phase = l.phase })
	end
	templates[warband] = t
	return t
end

local function add(run: Instance)
	local from = template(run:GetAttribute("Warband") == true)
	local model, parts = from.model:Clone(), {}
	for _, p in model:GetDescendants() do -- in the template's order
		if p:IsA("BasePart") then
			table.insert(parts, p)
		end
	end
	model.Parent = workspace
	turtles[run] = {
		start = run:GetAttribute("Start"), stop = CFrame.new(run:GetAttribute("Stop")), model = model, parts = parts,
		offsets = from.offsets, legs = from.legs, head = from.head, ramp = from.ramp,
		seen = -1, cframes = {}, at = nil, down = nil, movedAt = 0,
	}
end

folder.ChildAdded:Connect(add)
folder.ChildRemoved:Connect(function(run)
	local t = turtles[run]
	if t then
		t.model:Destroy()
		turtles[run] = nil
	end
end)
for _, run in folder:GetChildren() do
	add(run)
end

RunService.RenderStepped:Connect(function()
	for _, t in turtles do
		local now = workspace:GetServerTimeNow() - t.start
		local at, d, down = TurtleRun.at(now)
		local seen = math.clamp(math.min(now, TurtleRun.TOTAL - now) / Config.Turtle.fade, 0, 1)
		if seen ~= t.seen then
			t.seen = seen
			for _, p in t.parts do
				p.LocalTransparencyModifier = 1 - seen -- on top of its own (the cages are see-through)
			end
		end
		if at == t.at and down == t.down then
			continue -- standing still, its ramp too: every part is where it was put last
		end
		local base = t.stop * at
		local clock = os.clock()
		if clock - t.movedAt < FAR_RATE and (base.Position - workspace.CurrentCamera.CFrame.Position).Magnitude > FAR then
			continue -- (t.at is left as it was, so where it stops is never skipped)
		end
		t.at, t.down, t.movedAt = at, down, clock
		local cframes = t.cframes
		for i, off in t.offsets do
			cframes[i] = base * off
		end
		-- By studs walked, so it stands square when it stops: legs swing in diagonal pairs, the head nods.
		for _, l in t.legs do
			cframes[l.i] = base * l.hip * CFrame.Angles(0, 0, math.sin(d / 6 + l.phase) * 0.35) * l.leg
		end
		cframes[t.head] *= CFrame.new(0, math.sin(d / 3) * 0.8, 0)
		-- Up it stands against the shell; down it reaches the ground.
		cframes[t.ramp] = base * CFrame.new(HINGE) * CFrame.Angles(-math.pi / 2 + (math.pi / 2 + LOWERED) * down, 0, 0) * CFrame.new(0, -0.5, RAMP / 2)
		workspace:BulkMoveTo(t.parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end
end)
