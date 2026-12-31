-- The Onslaught world map's miniatures: the nine kinds of Location (OnslaughtAtlas.kinds), the armies, the battle rings
-- and the mercenary caravans. AtlasView.luau puts them on the map.
local Models = {}
local Wind = require(game:GetService("ReplicatedStorage").Shared.Wind)

local rgb = Color3.fromRGB
local MUD, CLAY, SAND = rgb(150, 98, 52), rgb(176, 122, 66), rgb(201, 156, 96) -- Telhi mounds, dark to light
local STONE, PALE, GLASS = rgb(107, 109, 101), rgb(158, 160, 152), rgb(92, 116, 128) -- the Ancients'
local WOOD, DARK, TILE = rgb(121, 84, 50), rgb(46, 34, 26), rgb(126, 66, 48)
local M = Enum.Material

-- A model at cf, and a builder for its parts, placed from there. round: an ellipsoid of its size, else a block.
-- scale: how big it all comes out, 1 if left out.
local function kit(name: string, cf: CFrame, scale: number?)
	local s = scale or 1
	local model = Instance.new("Model")
	model.Name = name
	local function put(x: number, y: number, z: number, w: number, h: number, d: number, color: Color3, material: Enum.Material, round: boolean?, turn: CFrame?): Part
		local p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
		p.Size, p.Color, p.Material = Vector3.new(w, h, d) * s, color, material
		local placed = cf * CFrame.new(x * s, y * s, z * s)
		p.CFrame = if turn then placed * turn else placed
		if round then
			Instance.new("SpecialMesh").Parent = p -- a sphere mesh by default
		end
		p.Parent = model
		return p
	end
	return model, put
end

local TILT = CFrame.Angles(math.rad(45), 0, 0)
local function house(put, x: number, z: number, s: number, color: Color3) -- one of the Ancients' homes, by its roof
	put(x, 0.55 * s, z, 1.7 * s, 1.1 * s, 1.3 * s, color, M.Concrete)
	put(x, 1.1 * s, z, 1.8 * s, 0.98 * s, 0.98 * s, TILE, M.Slate, false, TILT)
end

-- A mound of `tiers`, each narrower than the one under it, with a door in its foot.
local function mound(put, x: number, z: number, span: number, tiers: number, rise: number)
	for i = 0, tiers - 1 do
		local w = span * (1 - i / (tiers + 0.6))
		put(x, 0.35 * rise + i * rise, z, w, rise * 2.1, w, MUD:Lerp(SAND, i / tiers), M.Sandstone, true)
	end
	put(x, 0.5, z + span * 0.45, span * 0.2, 1.5, span * 0.16, DARK, M.Wood, true)
end

local function hive(put)
	mound(put, 0, 0, 7, 5, 1.6)
	for i, a in { 0.4, 1.9, 3.3, 4.9 } do -- its lesser spires
		local h = 3.2 + i % 3
		put(math.cos(a) * 2.7, h / 2, math.sin(a) * 2.7, 1.5, h * 1.3, 1.5, CLAY, M.Sandstone, true)
	end
	return 9
end

local function city(put)
	mound(put, -0.6, -0.4, 4.6, 2, 1.5)
	house(put, 2.2, 1.6, 1, PALE)
	house(put, 2.3, -1.5, 0.85, STONE)
	house(put, -2.3, 2.2, 0.85, PALE)
	return 5
end

-- Piers out from the shore over the water (local +x), and boats beyond them. deck, water: how high each is from here.
local function docks(put, pier: number, deck: number, water: number)
	for _, side in { -1.7, 1.7 } do
		put((3 + pier + 4) / 2, deck, side, pier + 1, 0.35, 0.9, WOOD, M.Wood)
		put(pier + 3.6, (deck + water) / 2, side, 0.4, deck - water + 0.6, 1.1, DARK, M.Wood)
		local x, z = pier + 2.5, side * 1.95
		put(x, water + 0.25, z, 2.2, 0.9, 0.95, WOOD, M.Wood, true)
		put(x, water + 1.3, z, 0.15, 2, 0.15, DARK, M.Wood)
		put(x, water + 1.5, z, 0.12, 1.2, 1.3, SAND, M.Fabric)
	end
end

local BUILD = {
	hive = hive,
	city = city,
	megacity = function(put)
		for i = 0, 9 do -- a wide skirt of mounds
			local a = i * math.pi / 5
			local s = 3 + (i * 7 % 4) * 0.4
			put(math.cos(a) * 5.7, 0.5, math.sin(a) * 5.7, s, s * 0.85, s, MUD:Lerp(SAND, (i * 3 % 5) / 5), M.Sandstone, true)
		end
		for i, t in { { 0, 0, 15 }, { 2.3, 0.5, 11 }, { -2.2, -0.7, 12.5 }, { 0.5, -2.6, 9.5 }, { -0.6, 2.5, 10 }, { 3, -2.4, 7 }, { -2.9, 2.3, 7.5 }, { 2.6, 3, 6 } } do -- the Ancients' towers, homes grown up them
			local h = t[3]
			put(t[1], h / 2, t[2], 1.6, h, 1.6, if i % 2 == 0 then GLASS else PALE, M.Concrete)
			put(t[1], 0.6, t[2], 2.7, h * 0.62, 2.7, CLAY, M.Sandstone, true)
			if i <= 5 then
				put(t[1] + 0.3, h * (0.55 + i % 3 * 0.12), t[2] + 0.3, 2.2, 1.7, 2.2, SAND, M.Sandstone, true)
			end
		end
		return 16.5
	end,
	town = function(put)
		for i, c in { { -2.3, -1.4, 2 }, { 1.9, -2, 1.7 }, { 0.2, 2.2, 2.1 } } do
			put(c[1], 0.3, c[2], c[3], c[3], c[3], MUD:Lerp(SAND, i / 4), M.Sandstone, true)
		end
		house(put, 2.6, 1.1, 0.7, PALE)
		house(put, -2.4, 1.6, 0.7, STONE)
		return 3.2
	end,
	village = function(put)
		for i, c in { { -2.6, 0.9, 1.3 }, { 1.4, -2.3, 1.1 }, { 2.3, 2, 1.4 } } do
			put(c[1], 0.15, c[2], c[3], c[3], c[3], MUD:Lerp(SAND, i / 4), M.Sandstone, true)
		end
		return 2.4
	end,
	hiveport = function(put, pier, deck, water)
		docks(put, pier, deck, water)
		return hive(put)
	end,
	port = function(put, pier, deck, water)
		docks(put, pier, deck, water)
		return city(put)
	end,
	floating = function(put)
		local FLAT = CFrame.Angles(0, 0, math.pi / 2)
		for i, r in { { 0, 0, 4.6, 2.6 }, { 3.9, 1.3, 2.6, 1.5 }, { -3.2, 2.5, 2.8, 1.6 }, { -1.6, -3.7, 2.4, 1.3 } } do -- rafts, a dome on each
			put(r[1], 0.15, r[2], 0.6, r[3], r[3], WOOD, M.Wood, false, FLAT).Shape = Enum.PartType.Cylinder
			put(r[1], 0.5, r[2], r[4], r[4] * 1.5, r[4], CLAY:Lerp(SAND, i / 4), M.Sandstone, true)
			if i > 1 then -- a walkway to the middle one
				put(r[1] / 2, 0.35, r[2] / 2, math.sqrt(r[1] ^ 2 + r[2] ^ 2), 0.2, 0.5, DARK, M.Wood, false, CFrame.Angles(0, -math.atan2(r[2], r[1]), 0))
			end
		end
		return 3
	end,
	gate = function(put) -- the Ruin is out through it (local +x)
		for _, side in { -1, 1 } do
			put(0, 3.4, side * 2.9, 2.4, 6.8, 2.2, STONE, M.Slate)
			put(0, 7.3, side * 2.9, 2.8, 1, 2.6, PALE, M.Concrete)
			put(0, 8.5, side * 2.9, 0.9, 1.9, 0.9, TILE, M.Slate, true)
			put(0, 1.7, side * 6, 1.3, 3.4, 4.2, STONE, M.Slate)
			for k = -1, 1 do
				put(0, 3.7, side * 6 + k * 1.4, 1.3, 0.8, 0.7, PALE, M.Concrete)
			end
		end
		put(0, 5.7, 0, 1.9, 1.5, 3.8, PALE, M.Concrete)
		put(0, 2.5, 0, 0.7, 5, 3.7, DARK, M.Wood)
		for k = -1, 1 do -- its bars
			put(0, 2.5, k * 1.1, 0.95, 5, 0.22, rgb(196, 146, 62), M.Metal)
		end
		return 7
	end,
}

local LOCATION = 0.5 -- how big the Locations stand, against the sizes written above

-- A Location's model, standing at `at`, and its nation's flag over it. For a port, deck and water: how much higher its
-- piers and the water are than `at`.
function Models.location(parent: Instance, location, at: Vector3, tint: Color3, deck: number?, water: number?)
	local model, put = kit(location.id, CFrame.new(at) * CFrame.Angles(0, -location.bearing, 0), LOCATION)
	-- The shore doesn't shrink with the model: its distances go in unscaled.
	local top = BUILD[location.kind](put, location.pier / LOCATION, deck and deck / LOCATION, water and water / LOCATION)
	put(0, top / 2 + 0.6, 0, 0.25, top + 1.2, 0.25, STONE, M.Metal)
	Wind.fly(put(1.3, top + 0.4, 0, 2.4, 1.5, 0.2, tint, M.Fabric), CFrame.new(-1.3 * LOCATION, 0, 0))
	model.Parent = parent
	return model
end

-- An army: three fronts of ranks under one flag, facing `facing`. Its nation's colour.
function Models.army(parent: Instance, at: Vector3, facing: Vector3, tint: Color3)
	local model, put = kit("Army", CFrame.lookAt(at, at + facing))
	for block = -1, 1 do
		for rank = 0, 2 do
			put(block * 2.4, 0.5, rank * 0.85 - math.abs(block) * 0.5, 1.9, 1, 0.5, tint:Lerp(Color3.new(), 0.25 + rank * 0.1), M.Fabric)
		end
	end
	put(0, 2.6, 2.6, 0.2, 5.2, 0.2, DARK, M.Wood)
	Wind.fly(put(0.95, 4.4, 2.6, 1.9, 1.3, 0.15, tint, M.Fabric), CFrame.new(-0.95, 0, 0))
	model.Parent = parent
	return model
end

-- The ring of trampled ground a battle is fought on, in its match type's colour.
function Models.battle(parent: Instance, at: Vector3, color: Color3)
	local model, put = kit("Battle", CFrame.new(at))
	for i = 0, 11 do
		local a = i * math.pi / 6
		put(math.cos(a) * 5, 0.4, math.sin(a) * 5, 0.5, 0.5, 1.7, color, M.Concrete, false, CFrame.Angles(0, -a, 0))
	end
	model.Parent = parent
	return model
end

-- A mercenary caravan: a small Shellrazer with a tower on its back, facing -Z, its feet at the model's pivot.
-- shortcut: everyone rides this one; pick by the player's Warband fortress once each caravan beast has a miniature.
function Models.caravan(parent: Instance, flag: Color3): Model
	local model, put = kit("Caravan", CFrame.identity)
	local SHELL, SCUTE, SKIN = rgb(41, 71, 42), rgb(83, 121, 56), rgb(135, 164, 79) -- the Shellrazer's own (Shellrazer.luau)
	put(0, 1.1, 0, 4, 1.2, 4.6, SCUTE, M.Concrete, true)
	put(0, 1.5, 0, 3.4, 2.4, 4, SHELL, M.Concrete, true)
	put(0, 2.5, 0, 1.6, 0.6, 1.9, SCUTE, M.Concrete, true)
	put(0, 1.5, -2.5, 0.9, 0.9, 1.8, SKIN, M.Concrete, true)
	put(0, 2.1, -3.2, 1.1, 0.9, 1.3, SKIN, M.Concrete)
	for _, x in { -1.5, 1.5 } do
		for _, z in { -1.5, 1.5 } do
			put(x, 0.5, z, 1, 1.1, 1.1, SKIN, M.Concrete, true)
		end
	end
	put(0, 3.4, 0.2, 1.5, 1.7, 1.5, WOOD, M.Wood)
	put(0, 4.35, 0.2, 1.9, 0.25, 1.9, DARK, M.Wood)
	put(0, 5.6, 0.2, 0.15, 2.4, 0.15, DARK, M.Wood)
	Wind.fly(put(0, 6.2, 0.95, 0.12, 1, 1.5, flag, M.Fabric), CFrame.new(0, 0, -0.75) * CFrame.Angles(0, -math.pi / 2, 0)) -- (long along its Z)
	model.WorldPivot = CFrame.identity
	model.Parent = parent
	return model
end

return Models
