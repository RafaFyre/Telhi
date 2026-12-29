-- Stand-in looks made from existing bug models: recolored, scaled, with rectangle wings.
-- shortcut: placeholder art built in code; replace with real models (Models/Heroes/<id>, Models/Bugs/<name>) once drawn.
-- Units.build dresses a unit's or hero's character model with its look; its weapons and armor are Gear.luau's.
local StandIns = {}

local KEEP = { Eye = true, Pupil = true, Banner = true, Mark = true, Pole = true } -- not recolored: eyes and the flag

local function part(name: string, size: Vector3, cf: CFrame, color: Color3, parent: Instance): BasePart
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = Enum.Material.Fabric
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	p.Parent = parent
	return p
end

-- A mushroom standing on `at`, its cap `wide` studs across.
local function mushroom(m: Instance, at: CFrame, wide: number, color: Color3): (BasePart, BasePart)
	local stalk = part("Stalk", Vector3.new(wide * 0.28, wide * 0.7, wide * 0.28), at * CFrame.new(0, wide * 0.35, 0), Color3.fromRGB(205, 192, 160), m)
	local cap = part("Cap", Vector3.new(wide, wide * 0.55, wide), at * CFrame.new(0, wide * 0.75, 0), color, m)
	local round = Instance.new("SpecialMesh")
	round.MeshType = Enum.MeshType.Sphere
	round.Parent = cap
	return stalk, cap
end
StandIns.mushroom = mushroom

-- look: color (every part but eyes and flag), colors (by part name, over color), swap (pairs: every part of the first color takes the second), scale,
-- wings (a color: four translucent rectangles on the back), fungus (a color: mushrooms growing out of it). The model faces -Z, standing anywhere; parts anchored.
function StandIns.dress(m: Model, look)
	if look.scale then
		m:ScaleTo(look.scale)
	end
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") and not KEEP[p.Name] then
			local c = look.colors and look.colors[p.Name] or look.color
			for _, pair in look.swap or {} do
				if p.Color == pair[1] then
					c = pair[2]
				end
			end
			if c then
				p.Color = c
			end
		end
	end
	local body = m:FindFirstChild("Body") :: BasePart
	local s, at = body.Size, body.Position
	if look.wings then
		-- Two each side on top of the back, swept back and out, the lower pair wider.
		local len = math.max(s.Z, s.X) * 1.1
		for i, w in { { 1, 0.35 }, { -1, 0.35 }, { 1, 0.75 }, { -1, 0.75 } } do
			local side, yaw = w[1], w[2]
			local root = CFrame.new(at + Vector3.new(side * s.X * 0.15, s.Y * 0.55 - (if i > 2 then 0.1 else 0), s.Z * 0.2))
			local cf = root * CFrame.Angles(0, side * yaw, 0) * CFrame.Angles(0.15, 0, 0) * CFrame.new(0, 0, len / 2)
			local wing = part("Wing", Vector3.new(len * 0.35, 0.05, len), cf, look.wings, m)
			wing.Transparency = 0.35
		end
	end
	if look.fungus then
		local wide = math.min(s.X, s.Y, s.Z)
		for i, g in { { 0, 0.4, 0.2, 0.9, 0 }, { 0.45, 0.25, -0.1, 0.55, -0.7 }, { -0.4, 0.3, 0.35, 0.65, 0.6 } } do
			-- (on the Body's middle, whichever way it leans; they ride along with it)
			mushroom(m, CFrame.new(at + Vector3.new(g[1], g[2], g[3]) * wide) * CFrame.Angles(0, i, g[5]), g[4] * wide, look.fungus)
		end
	end
end

-- A Fungal Incursion's nest: a mound of mould under a clump of mushrooms, standing on y = 0.
local function nest(): Model
	local m = Instance.new("Model")
	m.Name = "Fungal Nest"
	local body = part("Body", Vector3.new(7, 6, 7), CFrame.new(0, 3, 0), Color3.fromRGB(92, 84, 62), m)
	local round = Instance.new("SpecialMesh")
	round.MeshType = Enum.MeshType.Sphere
	round.Parent = body
	for i, g in { { 0, 5, 0, 7 }, { 2.6, 3, 1.4, 4 }, { -2.4, 3.4, 1, 4.6 }, { 0.8, 3.2, -2.8, 3.6 }, { -4, 0, -3, 2.6 }, { 4.4, 0, -1, 2.2 }, { 1, 0, 4.6, 3 } } do
		mushroom(m, CFrame.new(g[1], g[2], g[3]) * CFrame.Angles(0, i, -g[1] * 0.12), g[4], if i % 2 == 1 then Color3.fromRGB(176, 74, 60) else Color3.fromRGB(196, 150, 92))
	end
	m.PrimaryPart = body
	return m
end

-- The War Turtles' models (TurtleModel) and the Fungal Nest, made once on the server before Bugs checks models.
function StandIns.makeTemplates()
	local folder = script.Parent.Models.Bugs
	local TurtleModel = require(script.Parent.TurtleModel)
	for name in TurtleModel.sizes do
		if not folder:FindFirstChild(name) then
			local m = TurtleModel.fortress(name) -- (and its legs, only clients' business)
			m.Parent = folder
		end
	end
	if not folder:FindFirstChild("Fungal Nest") then
		nest().Parent = folder
	end
end

return StandIns
