-- What the armory's Base section can build (Armory.luau sells them, server/Structures.luau stands them on the map), and
-- the map surfaces of what's built, made the same way on the server and every client: the server lists what stands in
-- the map's Built attribute ("kind:x:y:z;" each, in the order built) and both sides apply that list.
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
		{ Vector3.new(-15.4, 8.2, -10.5), Vector3.new(6, 16.4, 6) }, -- the corners' pillars, guns and all
		{ Vector3.new(15.4, 8.2, -10.5), Vector3.new(6, 16.4, 6) },
		{ Vector3.new(-15.4, 8.2, 10.5), Vector3.new(6, 16.4, 6) },
		{ Vector3.new(15.4, 8.2, 10.5), Vector3.new(6, 16.4, 6) },
		{ Vector3.new(0, 2.8, 14.2), Vector3.new(10.5, 5.6, 7.7) }, -- the General's platform
	},
}

-- A structure's solid boxes, standing at (x, y, z).
function Blueprints.boxes(kind: string, x: number, y: number, z: number)
	local boxes = {}
	for _, p in Blueprints.kinds[kind] do
		table.insert(boxes, { cf = CFrame.new(Vector3.new(x, y, z) + p[1]), size = p[2] })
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
	for kind, x, y, z in built:sub(#applied + 1):gmatch("(%a+):(%-?%d+):(%-?%d+):(%-?%d+);") do
		Surfaces.add(Blueprints.boxes(kind, tonumber(x) :: number, tonumber(y) :: number, tonumber(z) :: number))
	end
	applied = built
end

return Blueprints
