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
	p.Material = Enum.Material.SmoothPlastic
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	p.Parent = parent
	return p
end

-- look: color (every part but eyes and flag), colors (by part name, over color), scale,
-- wings (a color: four translucent rectangles on the back). The model faces -Z, standing anywhere; parts anchored.
function StandIns.dress(m: Model, look)
	if look.scale then
		m:ScaleTo(look.scale)
	end
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") and not KEEP[p.Name] then
			local c = look.colors and look.colors[p.Name] or look.color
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
			wing.Material = Enum.Material.Glass
		end
	end
end

-- The War Turtles' models (TurtleModel), made once on the server before Bugs checks models.
function StandIns.makeTemplates()
	local folder = script.Parent.Models.Bugs
	local TurtleModel = require(script.Parent.TurtleModel)
	for name in TurtleModel.sizes do
		if not folder:FindFirstChild(name) then
			local m = TurtleModel.fortress(name) -- (and its legs, only clients' business)
			m.Parent = folder
		end
	end
end

return StandIns
