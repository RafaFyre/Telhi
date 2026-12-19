-- Stand-in looks made from existing bug models: recolored, scaled, with rectangle wings, a sword or gun stuck on.
-- shortcut: placeholder art built in code; replace with real models (Models/Heroes/<id>, Models/Bugs/<name>) once drawn.
-- Heroes.buildModel dresses a hero's borrowed model with hero.look; the server makes the escorts' bug templates
-- (StandIns.makeTemplates, from Bugs.luau at start-up) so every client gets them in ReplicatedStorage.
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

-- look: color (every part but eyes and flag), colors (by part name, over color), scale, drop (part names to remove),
-- wings (a color: four translucent rectangles on the back), sword (a Weapon on the right forearm; a number makes it that many times as long and wide), gun (on the left),
-- cannon (the Pillbug's Heavy MG on the left). The model faces -Z, standing anywhere; parts anchored.
function StandIns.dress(m: Model, look)
	if look.scale then
		m:ScaleTo(look.scale)
	end
	for _, name in look.drop or {} do
		for _, p in m:GetDescendants() do
			if p.Name == name then
				p:Destroy()
			end
		end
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
	local function hand(names: { string }, side: number): Vector3
		for _, n in names do
			local f = m:FindFirstChild(n, true)
			if f and f:IsA("BasePart") then
				return f.Position - Vector3.new(0, f.Size.Y / 2, 0)
			end
		end
		return at + Vector3.new(side * s.X * 0.6, 0, -s.Z * 0.3)
	end
	if look.sword then
		local times = if look.sword == true then 1 else look.sword
		local len = s.Z * 1.6 * times
		local h = hand({ "WeaponForearm" }, 1)
		part("Weapon", Vector3.new(0.2, 0.35 * times, len), CFrame.new(h + Vector3.new(0, 0, -len / 2)), Color3.fromRGB(200, 200, 210), m)
	end
	if look.gun then
		local len = s.Z * 1.1
		local h = hand({ "FlagForearm", "LeftArm" }, -1)
		part("Gun", Vector3.new(0.4, 0.5, len), CFrame.new(h + Vector3.new(0, 0, -len * 0.4)), Color3.fromRGB(50, 50, 55), m)
	end
	if look.cannon then
		local src = script.Parent.Models.Bugs.Pillbug:FindFirstChild("Heavy MG", true) :: Model
		local mg = src:Clone()
		local size = mg:GetExtentsSize()
		mg:ScaleTo(mg:GetScale() * s.Z * 1.6 / math.max(size.Z, 0.1))
		local h = hand({ "LeftArm", "FlagForearm" }, -1)
		mg:PivotTo(CFrame.new(h + Vector3.new(-0.2, 0, -mg:GetExtentsSize().Z * 0.35)))
		mg.Parent = m
	end
end

-- Escort bug templates (Config.Enemies Ant Major and Bee Guard, and the War Turtles from TurtleModel), made once on the server before Bugs checks models.
local TEMPLATES = {
	["Ant Major"] = { from = "Beetle", look = { color = Color3.fromRGB(25, 25, 28), drop = { "Weapon" }, cannon = true } },
	["Bee Guard"] = {
		from = "Ant Warrior",
		look = { color = Color3.fromRGB(235, 190, 40), colors = { Head = Color3.fromRGB(25, 25, 25) }, wings = Color3.fromRGB(220, 230, 255), sword = true },
	},
}
function StandIns.makeTemplates()
	local folder = script.Parent.Models.Bugs
	for name, t in TEMPLATES do
		if not folder:FindFirstChild(name) then
			local m = folder[t.from]:Clone()
			m.Name = name
			StandIns.dress(m, t.look)
			m.Parent = folder
		end
	end
	local TurtleModel = require(script.Parent.TurtleModel)
	for name in TurtleModel.sizes do
		if not folder:FindFirstChild(name) then
			local m = TurtleModel.fortress(name) -- (and its legs, only clients' business)
			m.Parent = folder
		end
	end
end

return StandIns
