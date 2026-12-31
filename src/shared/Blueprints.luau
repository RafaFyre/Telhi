-- What the armory's Base section can build (Armory.luau sells them, server/Structures.luau stands them on the map), and
-- the map surfaces of what's built, made the same way on the server and every client: the server lists what stands in
-- the map's Built attribute ("kind:x:y:z:depth;" each, in the order built) and both sides apply that list.
local Surfaces = require(script.Parent.Surfaces)

local Blueprints = {}

-- Each part: its centre from the middle of the plot's ground, and its size.
Blueprints.kinds = {
	tower = { -- as GlassView's own towers
		{ Vector3.new(0, 4, 0), Vector3.new(12, 8, 12) },
		{ Vector3.new(0, 12, 0), Vector3.new(10, 8, 10) },
		{ Vector3.new(0, 24.5, 0), Vector3.new(6, 17, 6) },
		{ Vector3.new(0, 33.5, 0), Vector3.new(8, 1, 8) },
	},
	wall = { { Vector3.new(0, 5, 0), Vector3.new(36, 10, 6) } },
	barracks = {
		{ Vector3.new(0, 6, 0), Vector3.new(24, 12, 18) },
		{ Vector3.new(0, 14, 0), Vector3.new(18, 4, 12) },
	},
	outpost = { -- the solid of Models/Outpost.rbxmx (tools/build-military-base.py)
		{ Vector3.new(0, 7.7, 0), Vector3.new(25.2, 15.4, 21) },
		{ Vector3.new(0, 17.5, 0), Vector3.new(24.2, 4.2, 22.8) },
		{ Vector3.new(-6.3, 25.55, 0.7), Vector3.new(7.7, 11.9, 7.7) }, -- the spotlight tower
		{ Vector3.new(-6.3, 36.1, 0.7), Vector3.new(8, 9.2, 8) },
		{ Vector3.new(-15.4, 6.3, -10.5), Vector3.new(6, 12.6, 6) }, -- the corners' pillars, up to their guns
		{ Vector3.new(15.4, 6.3, -10.5), Vector3.new(6, 12.6, 6) },
		{ Vector3.new(-15.4, 6.3, 10.5), Vector3.new(6, 12.6, 6) },
		{ Vector3.new(15.4, 6.3, 10.5), Vector3.new(6, 12.6, 6) },
		{ Vector3.new(0, 2.8, 14.2), Vector3.new(10.5, 5.6, 7.7) }, -- the General's platform
	},
}

-- The concrete an outpost stands on where the ground isn't level: its top at y, reaching `depth` down.
Blueprints.FOUNDATION = Vector3.new(43, 0, 37.5) -- all of the outpost and 3 studs round it
local OFF = 2.25 -- its middle is behind the outpost's, for the General's platform
function Blueprints.foundation(x: number, y: number, z: number, depth: number)
	return { cf = CFrame.new(x, y - depth / 2, z + OFF), size = Blueprints.FOUNDATION + Vector3.new(0, depth, 0) }
end

-- Where an outpost at (x, z) stands: the height, and how deep its foundation goes (0: none, the ground is level).
-- shortcut: walls, towers and barracks still stand at the height of their middle; send them through here if they float too.
function Blueprints.footing(x: number, z: number): (number, number)
	local low, high = math.huge, -math.huge
	for i = -4, 4 do
		for j = -4, 4 do
			local gx, gz = x + i / 8 * Blueprints.FOUNDATION.X, z + OFF + j / 8 * Blueprints.FOUNDATION.Z
			local y = Surfaces.ground(gx, gz) - Surfaces.rise(gx, gz) -- not on the dead
			low, high = math.min(low, y), math.max(high, y)
		end
	end
	if high - low < 0.5 then
		return math.round((low + high) / 2), 0
	end
	local top = math.ceil(high) + 1
	return top, top - math.floor(low)
end

-- A structure's solid boxes, standing at (x, y, z), on a foundation if it has a depth.
function Blueprints.boxes(kind: string, x: number, y: number, z: number, depth: number)
	local boxes = {}
	for _, p in Blueprints.kinds[kind] do
		table.insert(boxes, { cf = CFrame.new(Vector3.new(x, y, z) + p[1]), size = p[2] })
	end
	if depth > 0 then
		table.insert(boxes, Blueprints.foundation(x, y, z, depth))
	end
	return boxes
end

local applied = "" -- the Built list the surfaces have now
-- Brings the surfaces in line with a Built list: adds what's new, or starts over from the map when it isn't a longer
-- version of the last one (a new match took the old structures down).
function Blueprints.reset() applied="" end
function Blueprints.apply(built: string)
	if built:sub(1, #applied) ~= applied then
		Surfaces.trim()
		applied = ""
	end
	for kind, x, y, z, depth in built:sub(#applied + 1):gmatch("(%a+):(%-?%d+):(%-?%d+):(%-?%d+):(%d+);") do
		Surfaces.add(Blueprints.boxes(kind, tonumber(x) :: number, tonumber(y) :: number, tonumber(z) :: number, tonumber(depth) :: number))
	end
	applied = built
end

return Blueprints
