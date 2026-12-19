-- Builds rocks, flowers (the size of trees, next to bugs) and grass tuffets, each around the origin standing on y = 0.
-- Solid parts stand upright and flat on the ground or on each other: Surfaces links a wall to the ground along its foot,
-- so a tipped solid couldn't be climbed. Tilted parts (petals, blades, chips) are for looks: bugs walk through them.
local Nature = {}

-- Each type's range in studs: how wide a rock is, how tall a flower or a tuffet is. Type names are folder names in
-- Clumps, shared with the home clumps' (small, medium, large, huge), so no two may match.
Nature.KINDS = {
	rocks = { unit = "width", order = { "pebble", "rock", "boulder" }, types = { pebble = { 3, 5 }, rock = { 8, 16 }, boulder = { 20, 40 } } },
	flowers = { unit = "height", order = { "daisy", "tulip", "dandelion", "clover" }, types = { daisy = { 25, 45 }, tulip = { 20, 35 }, dandelion = { 25, 50 }, clover = { 6, 12 } } },
	grass = { unit = "height", order = { "tuft", "tussock", "thicket" }, types = { tuft = { 5, 10 }, tussock = { 10, 18 }, thicket = { 14, 25 } } },
}

-- tuning (studs)
local PEBBLE_H = 3.5 -- under Nav's CLIMB (4), so bugs walk over pebbles
local LEAF_Y = 10 -- lowest leaf: bugs walk under (Nav skips Leaf and Bloom parts)
local STEM = 2.8 -- thinnest stem: any thinner and a leaf's edge links to the wrong side of it (Surfaces samples 1 stud off its middle)
local CAP = 2.2 -- lowest cap on a rock: Surfaces makes no wall under 2 studs, so a lower one couldn't be climbed
local BLADES = { tuft = 10, tussock = 22, thicket = 40 }
local STONE = { Color3.fromRGB(128, 124, 118), Color3.fromRGB(108, 106, 104), Color3.fromRGB(146, 136, 122) }
local PETALS = { Color3.fromRGB(245, 240, 230), Color3.fromRGB(230, 110, 140), Color3.fromRGB(240, 170, 60), Color3.fromRGB(150, 110, 210), Color3.fromRGB(215, 60, 55) }
local GREENS = { Color3.fromRGB(86, 130, 62), Color3.fromRGB(104, 146, 70), Color3.fromRGB(72, 112, 58) }
local YELLOW, WHITE = Color3.fromRGB(235, 190, 60), Color3.fromRGB(245, 245, 240)
local MAT = Enum.Material

function Nature.build(kind: string, min: number, max: number, seed: number): Model
	local rng = Random.new(seed)
	local size = rng:NextNumber(min, max)
	local model = Instance.new("Model")
	model.Name = ("%s_%d_%d"):format(kind, math.round(size), seed)
	model:SetAttribute("Type", kind)
	model:SetAttribute("Seed", seed)

	local function pick(list)
		return list[rng:NextInteger(1, #list)]
	end
	local function part(name: string, cf: CFrame, s: Vector3, color: Color3, material: Enum.Material, solid: boolean, class: string?): any
		local p = Instance.new(class or "Part") :: any
		p.Name, p.Anchored = name, true
		p.CanCollide, p.CanQuery, p.CanTouch = solid, solid, solid
		p.CFrame, p.Size, p.Color, p.Material = cf, s, color, material
		p.Parent = model
		return p
	end
	local function yaw(a: number): CFrame
		return CFrame.Angles(0, a, 0)
	end

	if BLADES[kind] then
		for _ = 1, BLADES[kind] do
			local a, r = rng:NextNumber() * 2 * math.pi, math.sqrt(rng:NextNumber()) * size * 0.2
			local h = size * rng:NextNumber(0.6, 1)
			local cf = CFrame.new(math.sin(a) * r, 0, math.cos(a) * r) * yaw(a) * CFrame.Angles(math.rad(rng:NextNumber(4, 26)), 0, 0)
			local p = part("Blade", cf * CFrame.new(0, h / 2 - 0.4, 0), Vector3.new(0.4, h, size * 0.06 + 0.4), pick(GREENS), MAT.Grass, false, "WedgePart")
			p.CastShadow = false
		end
	elseif Nature.KINDS.rocks.types[kind] then
		local h = size * rng:NextNumber(0.55, 0.8)
		if kind == "pebble" then
			h = math.min(h, PEBBLE_H)
		end
		local color, turn = pick(STONE), rng:NextNumber() * math.pi
		local w, d = size * rng:NextNumber(0.6, 0.8), size * rng:NextNumber(0.5, 0.75)
		part("Rock", yaw(turn) * CFrame.new(0, h / 2, 0), Vector3.new(w, h, d), color, MAT.Slate, true)
		for i = 1, rng:NextInteger(2, 3) do -- lower shoulders leaning in on it
			local a = turn + i * 2.2 + rng:NextNumber(-0.4, 0.4)
			local sh = h * rng:NextNumber(0.35, 0.75)
			part("Rock", CFrame.new(math.sin(a) * size * 0.28, sh / 2, math.cos(a) * size * 0.28) * yaw(rng:NextNumber() * math.pi), Vector3.new(size * rng:NextNumber(0.35, 0.5), sh, size * rng:NextNumber(0.35, 0.5)), color, MAT.Slate, true)
		end
		if kind ~= "pebble" then
			local top = math.max(CAP, h * 0.3) -- a cap standing wholly on the main block's roof
			part("Rock", yaw(turn) * CFrame.new(w * rng:NextNumber(-0.15, 0.15), h + top / 2, d * rng:NextNumber(-0.15, 0.15)), Vector3.new(w * 0.6, top, d * 0.6), color, MAT.Slate, true)
			for _ = 1, 4 do -- tipped chips round the foot
				local a = rng:NextNumber() * 2 * math.pi
				local c = size * rng:NextNumber(0.1, 0.2)
				part("Chip", CFrame.new(math.sin(a) * size * 0.45, c * 0.2, math.cos(a) * size * 0.45) * CFrame.Angles(rng:NextNumber(-0.6, 0.6), a, rng:NextNumber(-0.6, 0.6)), Vector3.new(c * 1.4, c, c), color, MAT.Slate, false)
			end
		end
	elseif kind == "clover" then -- a low patch to walk through
		for i = 1, 5 do
			local a, r = i * 1.257 + rng:NextNumber(-0.4, 0.4), if i == 1 then 0 else size * rng:NextNumber(0.4, 0.7)
			local h, leaf = size * rng:NextNumber(0.6, 1), size * 0.35
			local at = CFrame.new(math.sin(a) * r, 0, math.cos(a) * r)
			local green = pick(GREENS)
			part("Stalk", at * CFrame.new(0, h / 2, 0), Vector3.new(0.4, h, 0.4), green, MAT.Grass, false)
			for k = 0, 2 do
				local disc = part("Petal", at * CFrame.new(0, h, 0) * yaw(a + k * 2.094) * CFrame.Angles(0.15, 0, 0) * CFrame.new(0, 0, leaf * 0.5) * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(0.3, leaf, leaf), green, MAT.Grass, false)
				disc.Shape = Enum.PartType.Cylinder
			end
		end
	else -- daisy, tulip, dandelion: a stem bugs climb, leaves to perch on, and the bloom's middle as a platform on top
		size = math.max(size, 16) -- room for a leaf over LEAF_Y
		local color, green = pick(PETALS), pick(GREENS)
		local thick = math.max(STEM, size * 0.05)
		local wide = math.clamp(size * 0.2, 5, 12) -- the bloom's middle
		local deep = if kind == "tulip" then wide * 0.6 else math.max(2, size * 0.07)
		local stem = size - deep
		part("Stem", CFrame.new(0, stem / 2, 0), Vector3.new(thick, stem, thick), green, MAT.Grass, true)
		local side = rng:NextInteger(0, 3)
		for i = 1, 3 do -- each flat against one face of the stem
			local len = size * rng:NextNumber(0.15, 0.25)
			local y = math.max(LEAF_Y + 0.25, stem * (0.15 + i * 0.17))
			part("Leaf", CFrame.new(0, y, 0) * yaw((side + i) * math.pi / 2) * CFrame.new(0, 0, thick / 2 + len / 2), Vector3.new(4, 0.5, len), green, MAT.Grass, true)
		end
		part("Bloom", CFrame.new(0, stem + deep / 2, 0), Vector3.new(wide, deep, wide), if kind == "tulip" then color elseif kind == "daisy" then YELLOW else WHITE, MAT.Fabric, true)
		if kind == "daisy" then
			local len = size * 0.22
			for i = 1, 10 do
				part("Petal", CFrame.new(0, stem + deep / 2, 0) * yaw(i * math.pi / 5) * CFrame.Angles(0.12, 0, 0) * CFrame.new(0, 0, wide * 0.45 + len / 2), Vector3.new(wide * 0.5, 0.6, len), color, MAT.Fabric, false)
			end
		elseif kind == "tulip" then -- a cup round the platform
			local tall = wide * 1.5
			for i = 1, 8 do
				part("Petal", CFrame.new(0, stem, 0) * yaw(i * math.pi / 4) * CFrame.new(0, 0, wide * 0.6) * CFrame.Angles(0.15, 0, 0) * CFrame.new(0, tall / 2, 0), Vector3.new(wide * 0.6, tall, 0.5), color, MAT.Fabric, false)
			end
		else -- dandelion: a puff round the platform
			local r = size * 0.2
			local middle = Vector3.new(0, stem + deep / 2, 0)
			local puff = part("Petal", CFrame.new(middle), Vector3.one * r * 2, WHITE, MAT.Fabric, false)
			puff.Shape, puff.Transparency = Enum.PartType.Ball, 0.6
			for _ = 1, 16 do
				local out = rng:NextUnitVector()
				part("Seed", CFrame.lookAt(middle + out * r * 0.6, middle + out * r * 2 + Vector3.new(0.01, 0, 0)), Vector3.new(0.2, 0.2, r), WHITE, MAT.Fabric, false)
			end
		end
	end

	model.WorldPivot = CFrame.identity
	return model
end

do -- self-check: solids stand upright on the ground or on something, pebbles stay walkable, leaves clear bugs' heads
	for _, k in Nature.KINDS do
		for _, kind in k.order do
			for seed = 1, 3 do
				local m = Nature.build(kind, k.types[kind][1], k.types[kind][2], seed)
				local tops = { [0] = true }
				for _, p in m:GetChildren() do
					if p.CanCollide and p.Name ~= "Leaf" then
						local foot = p.Position.Y - p.Size.Y / 2
						local held = false
						for y in tops do
							held = held or math.abs(y - foot) < 1e-3
						end
						assert(held and p.CFrame.UpVector.Y > 0.999, kind .. ": a solid part floats or leans")
						tops[p.Position.Y + p.Size.Y / 2] = true
						assert(kind ~= "pebble" or p.Size.Y < 4, "pebble too tall to walk over")
					elseif p.Name == "Leaf" then
						assert(p.Position.Y - 0.25 >= LEAF_Y - 1e-3, "leaf too low to walk under")
					end
				end
				m:Destroy()
			end
		end
	end
end

return Nature
