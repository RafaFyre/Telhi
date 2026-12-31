-- Waves every banner tagged WindBanner (the fortress's, tools/build-fortress.py): a Model of anchored Banner and Band parts,
-- hanging in level rows; every war flag tagged WarFlag (planted: Abilities.plantFlag; an outpost's: Structures.luau); and every stiff one tagged WindFlag (Wind.fly). They all blow the way of Wind.luau's one wind. Each client moves its own copy; the server's stay hanging straight.
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local Flag = require(script.Parent.Flag)
local Wind = require(game:GetService("ReplicatedStorage").Shared.Wind)

local FAR = 500 -- studs from the camera past which one hangs still (a war flag only turns with the wind now and then)
local RATE = math.pi -- radians a second: a wave every 2 seconds
local WAVE = 7.5 -- radians of wave down its whole length
local SWELL, OUT, SWAY = 1.5, 2.6, 0.5 -- studs at its foot: the wave's height, how far the wind holds it off the wall, its swing sideways
local LEAN = 1 -- studs at its foot the wind moves it, along the wall or off it: under OUT - SWELL, or it'd go into the wall
local TURN = 0.2 -- seconds between turns of the stiff flags

local banners = {} -- model -> { top (its frame at the middle of its top edge, facing out), tall, phase, parts, rest, rows }

local flags = {} -- model -> its Flag.Flag

local function add(model)
	task.wait(1) -- for the rest of it to come from the server
	if not model:HasTag("WindBanner") or not model:IsDescendantOf(workspace) then return end
	local parts, rest = {}, {}
	local first: BasePart?
	local low, high = math.huge, -math.huge
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") then
			table.insert(parts, p)
			if p.Name == "Banner" then
				first = first or p
			end
			low, high = math.min(low, p.Position.Y - p.Size.Y / 2), math.max(high, p.Position.Y + p.Size.Y / 2)
		end
	end
	if not first then
		return
	end
	local top = first.CFrame.Rotation + Vector3.new(first.Position.X, high, first.Position.Z)
	local rows, byHeight = {}, {}
	for i, p in parts do
		local r = top:ToObjectSpace(p.CFrame)
		local row = byHeight[r.Y]
		if not row then
			row = { y = r.Y }
			byHeight[r.Y] = row
			table.insert(rows, row)
		end
		rest[i] = { x = r.X, z = r.Z, row = row }
	end
	banners[model] = { top = top, tall = high - low, phase = top.X * 0.15 + top.Z * 0.1, parts = parts, rest = rest, rows = rows }
end

-- Where the cloth is at `y` studs down (below 0) from its top: x along it, z off the wall (out is +Z of its own).
local function cloth(b, y: number, t: number): (number, number)
	local d = math.clamp(-y / b.tall, 0, 1)
	local a = d * WAVE - t * RATE + b.phase
	return d * (SWAY * math.cos(a) + LEAN * b.wind.X), d * (SWELL * math.sin(a) + OUT + LEAN * b.wind.Z)
end

local parts, frames = {}, {}
local farAt = 0 -- when the far flags turn next
local midAt = 0 -- and when those past NEAR do
local NEAR, MID = 200, 0.05 -- studs from the camera within which war flags are posed every frame, and seconds between poses past it
RunService.PreRender:Connect(function()
	if not next(banners) and not next(flags) then return end
	local t, eye, wind = os.clock(), workspace.CurrentCamera.CFrame.Position, Wind.direction()
	local ahead = workspace.CurrentCamera.CFrame.LookVector
	for _, b in banners do
		local to = b.top.Position - eye
		local d = to.Magnitude
		if d > FAR or d > 40 and to:Dot(ahead) < 0 then -- (nor one behind the camera, as the flags)
			continue
		end
		b.wind = b.top:VectorToObjectSpace(wind)
		-- Every strip and trim piece at this height shares the same bend.
		for _, row in b.rows do
			row.x, row.z = cloth(b, row.y, t)
			local _, z0 = cloth(b, row.y + 0.5, t)
			local _, z1 = cloth(b, row.y - 0.5, t)
			row.turn = CFrame.Angles(math.atan(z0 - z1), 0, 0)
		end
		for i, r in b.rest do
			local row = r.row
			table.insert(parts, b.parts[i])
			table.insert(frames, b.top * CFrame.new(r.x + row.x, row.y, r.z + row.z) * row.turn)
		end
	end
	local far = t >= farAt
	if far then
		farAt = t + 1
	end
	local mid = t >= midAt
	if mid then
		midAt = t + MID
	end
	for _, flag in flags do
		local to = flag.hoist.Position - eye
		local d = to.Magnitude
		if far or d < FAR and (mid or d < NEAR) and (d < 40 or to:Dot(ahead) > 0) then -- (not one behind the camera)
			Flag.pose(flag, CFrame.identity, t, flag.hoist.X, parts, frames)
		end
	end
	if #parts > 0 then
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
		table.clear(parts)
		table.clear(frames)
	end
end)

local function plant(model)
	task.wait(1) -- as in add
	flags[model] = if model:HasTag("WarFlag") and model:IsDescendantOf(workspace) then Flag.new(model, CFrame.identity) else nil
end
CollectionService:GetInstanceAddedSignal("WarFlag"):Connect(plant)
CollectionService:GetInstanceRemovedSignal("WarFlag"):Connect(function(model)
	flags[model] = nil
end)
for _, model in CollectionService:GetTagged("WarFlag") do
	task.spawn(plant, model)
end

CollectionService:GetInstanceAddedSignal("WindBanner"):Connect(add)
CollectionService:GetInstanceRemovedSignal("WindBanner"):Connect(function(model)
	banners[model] = nil
end)
for _, model in CollectionService:GetTagged("WindBanner") do
	task.spawn(add, model)
end

while true do
	for _, flag in CollectionService:GetTagged("WindFlag") do
		flag:PivotTo(Wind.turn(flag:GetPivot()))
	end
	task.wait(TURN)
end
