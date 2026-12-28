-- What brings players down into a Fungal Incursion (Shared/Incursion.luau flies them): the dragonfly, the helicopter, the
-- airship and the bird. Built standing at the origin, nose to -z, its feet or floor at y = 0.
-- shortcut: made of plain parts, no engine or wing sounds; swap in real models once they're drawn (keep the seats, Incursion.FLIGHTS).
local DropShip = {}

local M = Enum.Material
local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- A part `off` from `hinge`. turn: "spin" (a rotor, about the hinge's y) or "flap" (a wing, about its z), else it's fixed.
local function add(ship, size: Vector3, hinge: CFrame, color: Color3, material: Enum.Material, round: boolean?, turn: string?, off: CFrame?): BasePart
	local p = Instance.new("Part")
	p.Size, p.Color, p.Material = size, color, material
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	if round then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
	end
	p.Parent = ship.model
	table.insert(ship.parts, p)
	table.insert(ship.places, { hinge = if turn or not off then hinge else hinge * off, off = off or CFrame.identity, turn = turn })
	return p
end

local at = CFrame.new
local tip = CFrame.Angles

local BUILD = {}

function BUILD.dragonfly(s)
	local shell, belly, dark = rgb(58, 96, 92), rgb(142, 128, 84), rgb(34, 40, 40)
	add(s, Vector3.new(5, 4.4, 8), at(0, 4.8, -3), shell, M.Fabric)
	add(s, Vector3.new(5.6, 4.6, 4.4), at(0, 5.2, -9), shell, M.Fabric, true)
	for side = -1, 1, 2 do
		add(s, Vector3.new(3, 3.6, 3.4), at(side * 1.9, 5.9, -10), rgb(120, 52, 40), M.Fabric, true)
		for i = 0, 2 do -- legs, down to the ground
			add(s, Vector3.new(0.5, 5, 0.5), at(side * 3.2, 2.2, -5.4 + i * 2.6) * tip(0, 0, side * 0.35), dark, M.Fabric)
		end
		for i = 0, 1 do
			local wing = add(s, Vector3.new(20, 0.15, 4.6), at(side * 2.4, 6.6, -5.5 + i * 5), rgb(206, 214, 204), M.Fabric, false, "flap", tip(0, side * (i * 2 - 1) * -0.16, 0) * at(side * 10, 0, 0))
			wing.Transparency = 0.35
		end
	end
	for i = 0, 5 do -- the long tail, banded
		add(s, Vector3.new(3.4 - i * 0.25, 3 - i * 0.25, 4), at(0, 5.5, 3 + i * 3.8), if i % 2 == 0 then belly else shell, M.Fabric)
	end
end

function BUILD.helicopter(s)
	local hull, dark, trim = rgb(74, 82, 62), rgb(42, 45, 44), rgb(150, 132, 74)
	add(s, Vector3.new(8, 0.8, 17), at(0, 2.6, 0), dark, M.Concrete) -- the floor, top at 3
	add(s, Vector3.new(8, 1.2, 17), at(0, 10.4, 0), hull, M.Concrete)
	add(s, Vector3.new(8, 4.6, 5), at(0, 5.2, -10.5), hull, M.Concrete)
	add(s, Vector3.new(7.4, 3.6, 4), at(0, 8.4, -9.6) * tip(0.35, 0, 0), rgb(60, 76, 82), M.Concrete)
	add(s, Vector3.new(8, 8, 1), at(0, 6.8, 8.6), hull, M.Concrete)
	add(s, Vector3.new(2.6, 2.8, 20), at(0, 8.6, 18.5), hull, M.Concrete)
	add(s, Vector3.new(0.8, 7, 3.4), at(0, 11.6, 27.6), trim, M.Concrete)
	for side = -1, 1, 2 do
		add(s, Vector3.new(0.6, 0.6, 18), at(side * 4.2, 0.4, 0), dark, M.Concrete)
		for z = -5, 5, 10 do
			add(s, Vector3.new(0.4, 2.4, 0.4), at(side * 4, 1.5, z), dark, M.Concrete)
		end
		add(s, Vector3.new(0.5, 7, 0.8), at(side * 3.7, 6.5, -7.4), hull, M.Concrete)
	end
	add(s, Vector3.new(1.2, 2, 1.2), at(0, 11.8, 0), dark, M.Concrete)
	for i = 0, 1 do
		add(s, Vector3.new(38, 0.25, 1.5), at(0, 13, 0), dark, M.Concrete, false, "spin", tip(0, i * math.pi / 2, 0))
	end
	add(s, Vector3.new(7, 0.2, 0.7), at(1, 12, 27.6) * tip(0, 0, math.pi / 2), dark, M.Concrete, false, "spin")
end

function BUILD.airship(s)
	local skin, rib, wood = rgb(168, 150, 116), rgb(112, 60, 46), rgb(104, 78, 54)
	add(s, Vector3.new(18, 1, 46), at(0, 0.5, 0), wood, M.Wood) -- the deck, top at 1
	add(s, Vector3.new(34, 30, 116), at(0, 28, 0), skin, M.Fabric, true)
	for i = -1, 1 do
		add(s, Vector3.new(34.6 - math.abs(i) * 5, 30.6 - math.abs(i) * 4.4, 5), at(0, 28, i * 28), rib, M.Fabric, true)
	end
	add(s, Vector3.new(0.8, 34, 16), at(0, 28, 50), rib, M.Fabric)
	add(s, Vector3.new(38, 0.8, 16), at(0, 28, 50), rib, M.Fabric)
	for side = -1, 1, 2 do
		for z = -20, 20, 10 do
			add(s, Vector3.new(0.35, 14, 0.35), at(side * 8.6, 8, z), wood, M.Wood)
		end
		add(s, Vector3.new(0.4, 0.4, 46), at(side * 8.8, 4, 0), wood, M.Wood)
		add(s, Vector3.new(3, 3, 8), at(side * 13, 2, 14), rib, M.Concrete)
		add(s, Vector3.new(8.6, 0.8, 4), at(side * 9, 2, 14), wood, M.Wood)
		add(s, Vector3.new(11, 0.4, 1.2), at(side * 13, 2, 18.6) * tip(math.pi / 2, 0, 0), wood, M.Wood, false, "spin")
	end
end

function BUILD.bird(s)
	local coat, pale, horn = rgb(72, 58, 48), rgb(196, 178, 146), rgb(190, 140, 62)
	add(s, Vector3.new(14, 10, 34), at(0, 0.2, 0), coat, M.Fabric, true) -- its back, top about 5
	add(s, Vector3.new(9, 8, 14), at(0, 2.6, -17), coat, M.Fabric, true)
	add(s, Vector3.new(7.4, 7, 9), at(0, 4.8, -24), pale, M.Fabric, true)
	add(s, Vector3.new(2.4, 2.2, 6), at(0, 4.2, -30) * tip(-0.25, 0, 0), horn, M.Fabric)
	add(s, Vector3.new(11, 0.8, 16), at(0, 0.6, 22), coat, M.Fabric)
	add(s, Vector3.new(11.4, 0.6, 4), at(0, 0.6, 30), pale, M.Fabric)
	for side = -1, 1, 2 do
		add(s, Vector3.new(1, 1.4, 1), at(side * 3.1, 5.8, -26), rgb(24, 22, 20), M.Fabric, true)
		add(s, Vector3.new(26, 1.2, 17), at(side * 5, 2.4, -3), coat, M.Fabric, false, "flap", at(side * 13, 0, 0))
		add(s, Vector3.new(24, 0.8, 11), at(side * 5, 2.4, -3), pale, M.Fabric, false, "flap", at(side * 37, 0, 3) * tip(0, side * -0.18, 0))
		add(s, Vector3.new(1, 1, 8), at(side * 3, -4.4, 10) * tip(0.2, 0, 0), horn, M.Fabric)
	end
end

function DropShip.build(by: string)
	local model = Instance.new("Model")
	model.Name = "DropShip"
	local ship = { model = model, by = by, parts = {}, places = {}, cframes = {} }
	BUILD[by](ship)
	return ship
end

-- Stands it at `spot`, its rotors and wings where they are t seconds in.
function DropShip.pose(ship, spot: Vector3, t: number)
	local base = at(spot)
	local spin, left, right
	for i, p in ship.places do
		if not p.turn then
			ship.cframes[i] = base * p.hinge
			continue
		end
		local moved
		if p.turn == "spin" then
			spin = spin or tip(0, t * 26, 0)
			moved = spin
		else
			if not left then
				local beat = if ship.by == "bird" then math.sin(t * 5) * 0.4 else math.sin(t * 70) * 0.35
				left, right = tip(0, 0, -beat), tip(0, 0, beat)
			end
			moved = if p.hinge.X < 0 then left else right
		end
		ship.cframes[i] = base * p.hinge * moved * p.off
	end
	workspace:BulkMoveTo(ship.parts, ship.cframes, Enum.BulkMoveMode.FireCFrameChanged)
end

return DropShip
