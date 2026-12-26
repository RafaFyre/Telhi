-- Waves every banner tagged WindBanner (the fortress's, tools/build-fortress.py): a Model of anchored Banner and Band parts,
-- hanging in level rows. Each client moves its own copy; the server's stay hanging straight.
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local FAR = 500 -- studs from the camera past which one hangs still
local RATE = math.pi -- radians a second: a wave every 2 seconds
local WAVE = 7.5 -- radians of wave down its whole length
local SWELL, OUT, SWAY = 1.5, 2.6, 0.5 -- studs at its foot: the wave's height, how far the wind holds it off the wall, its swing sideways

local banners = {} -- model -> { top (its frame at the middle of its top edge, facing out), tall, phase, parts, rest, frames }

local function add(model)
	task.wait(1) -- for the rest of it to come from the server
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
	for i, p in parts do
		rest[i] = top:ToObjectSpace(p.CFrame)
	end
	banners[model] = { top = top, tall = high - low, phase = top.X * 0.15 + top.Z * 0.1, parts = parts, rest = rest, frames = table.create(#parts) }
end

-- Where the cloth is at `y` studs down (below 0) from its top: x along it, z off the wall (out is +Z of its own).
local function cloth(b, y: number, t: number): (number, number)
	local d = math.clamp(-y / b.tall, 0, 1)
	local a = d * WAVE - t * RATE + b.phase
	return d * SWAY * math.cos(a), d * (SWELL * math.sin(a) + OUT)
end

RunService.PreRender:Connect(function()
	local t, eye = os.clock(), workspace.CurrentCamera.CFrame.Position
	for _, b in banners do
		if (b.top.Position - eye).Magnitude > FAR then
			continue
		end
		for i, r in b.rest do
			local x, z = cloth(b, r.Y, t)
			local _, z0 = cloth(b, r.Y + 0.5, t)
			local _, z1 = cloth(b, r.Y - 0.5, t)
			b.frames[i] = b.top * CFrame.new(r.X + x, r.Y, r.Z + z) * CFrame.Angles(math.atan(z0 - z1), 0, 0)
		end
		workspace:BulkMoveTo(b.parts, b.frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end)

CollectionService:GetInstanceAddedSignal("WindBanner"):Connect(add)
CollectionService:GetInstanceRemovedSignal("WindBanner"):Connect(function(model)
	banners[model] = nil
end)
for _, model in CollectionService:GetTagged("WindBanner") do
	task.spawn(add, model)
end
