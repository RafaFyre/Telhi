-- Revelation's own hive city, the landmark beside its mega map (MegaBackground.luau): the world map's hive city (WorldMapView.luau), its
-- outline kept, with twice the homes at twice the size, and what shows from up close: ledges, upper storeys, domes, masts, pods, and
-- the lights of the city. Also the plain piles the far-off cities are made of.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Generator = require(ReplicatedStorage.Shared.ClumpGenerator)
local WorldMapView = require(script.Parent.WorldMapView)

local HiveCity = {}

HiveCity.SEED = 7 -- for a landmark that is no city on the world map
local MORE = 2 -- times the world map's homes
local WARM, WHITE, COLD, RED = Color3.fromRGB(255, 190, 95), Color3.fromRGB(255, 236, 200), Color3.fromRGB(130, 215, 255), Color3.fromRGB(255, 70, 50)
local STOREY = 2.2 -- how far apart the rows of windows are. All sizes here are in the pile's own studs, homes being 8 to 16 wide

local STEP = 5 -- how far apart it looks for something in the way
local WAYS = { Vector3.new(0, 0, -STEP), Vector3.new(-0.7 * STEP, 0, -STEP), Vector3.new(0.7 * STEP, 0, -STEP), Vector3.new(0, 0.35 * STEP, -STEP) }

local TOWER = { 19, 31 } -- how tall one skyscraper of a stack is: at most, its part stays under the 2,048 studs a part can be
HiveCity.MATERIAL = "Skyscraper" -- the MaterialVariant of its walls (default.project.json; drawn by tools/skyscraper-texture.mjs)

-- look: "glow" for a light, "tower" for a skyscraper's walls.
type Put = (size: Vector3, cf: CFrame, color: Color3, shape: (Enum.MeshType | Enum.PartType)?, look: string?) -> ()

-- How high the pile stands at x, z.
local CELL = 4
local function cell(x: number, z: number): number
	return (math.floor(x / CELL) + 4096) * 8192 + math.floor(z / CELL) + 4096
end
local function cells(h: any, more: number, fn: (number) -> ())
	local c, s = math.abs(math.cos(h.yaw)), math.abs(math.sin(h.yaw))
	local hx, hz = (c * h.w + s * h.d) / 2 + more, (s * h.w + c * h.d) / 2 + more
	for cx = math.floor((h.x - hx) / CELL), math.floor((h.x + hx) / CELL) do
		for cz = math.floor((h.z - hz) / CELL), math.floor((h.z + hz) / CELL) do
			fn((cx + 4096) * 8192 + cz + 4096)
		end
	end
end

-- Can a spot be seen from anywhere on the map? Along a few ways out over the pile: straight, to either side, and up to the hiveliners.
local function sight(tops: { [number]: number }, reach: number): (Vector3) -> boolean
	return function(p)
		for _, way in WAYS do
			local clear = true
			for k = 1, math.ceil((p.Z + reach) / STEP) do -- to the front of the core
				if (tops[cell(p.X + way.X * k, p.Z + way.Z * k)] or 0) > p.Y + way.Y * k then
					clear = false
					break
				end
			end
			if clear then
				return true
			end
		end
		return false
	end
end

-- Piles up n homes and makes those that can be seen, with a top or a side that no other covers. Returns them, and how high it stands by cell.
-- stacked: each home is skyscrapers one on another (h.stack: how far down each starts, how tall it is, and how much of the home's width
-- it has), as many as the map can see. A home it sees nothing of, at the back, is one plain block.
function HiveCity.pile(put: Put, n: number, rng: Random, pause: () -> (), stacked: boolean?): ({ any }, { [number]: number })
	local homes, tops, seen = Generator.stack(n, rng, nil, pause), {}, {}
	local seenAt = sight(tops, Generator.reach(n))
	for _, h in homes do
		pause()
		cells(h, 0, function(c)
			tops[c] = math.max(tops[c] or 0, h.y + h.h)
		end)
	end
	for _, h in homes do
		pause()
		local shows = false
		cells(h, CELL, function(c)
			shows = shows or (tops[c] or 0) < h.y + h.h
		end)
		if shows then
			h.color = Generator.COLORS[rng:NextInteger(1, #Generator.COLORS)]
			local at = CFrame.new(h.x, h.y + h.h, h.z) * CFrame.Angles(0, h.yaw, 0)
			h.stack = {}
			local from, k = 0, 1
			while stacked and h.h - from > 0.01 do
				local tall = math.min(rng:NextNumber(TOWER[1], TOWER[2]), h.h - from)
				k = if k == 1 then rng:NextNumber(0.8, 0.92) else 1
				local seen = false
				for _, x in { -0.4, 0, 0.4 } do -- its near side, at the top and halfway down
					for _, down in { 0.5, tall / 2 } do
						seen = seen or seenAt(Vector3.new(h.x + x * h.w, h.y + h.h - from - down, h.z - h.d / 2 - CELL * 0.75))
					end
				end
				if seen then
					table.insert(h.stack, { from = from, tall = tall, k = k })
					put(Vector3.new(h.w * k, tall, h.d * k), at * CFrame.new(0, -from - tall / 2, 0), h.color:Lerp(Color3.new(1, 1, 1), rng:NextNumber(0.1, 0.45)), Enum.MeshType.Brick, "tower")
				end
				from += tall
			end
			if #h.stack == 0 then
				put(Vector3.new(h.w, h.h, h.d), at * CFrame.new(0, -h.h / 2, 0), h.color, Enum.MeshType.Brick, if stacked then "tower" else nil)
			end
			table.insert(seen, h)
		end
	end
	return seen, tops
end

-- What the city is built with: how many homes, what each stud of the pile is times `scale` (studs for each stud of the world map), and
-- how wide it stands then, to the foot of its core. rng: at the start of the city's own, so it has the outline it has on the world map.
function HiveCity.plan(rng: Random, scale: number): { homes: number, size: number, radius: number }
	local range = Generator.TYPES.mega
	local n = rng:NextInteger(range[1], range[2])
	local size = WorldMapView.HIVE_SCALE * MORE ^ (-1 / 3) * scale -- a pile is as wide as the cube root of its homes
	return { homes = n * MORE, size = size, radius = Generator.reach(n * MORE) * size }
end

-- Builds it, in the pile's own studs, its middle at 0, 0. The map lies to -z: only the walls that way have lights and pods.
function HiveCity.build(put: Put, homes: number, rng: Random, pause: () -> ())
	local seen, tops = HiveCity.pile(put, homes, rng, pause, true)
	local function chance(k: number): boolean
		return rng:NextNumber() < k
	end
	local seenAt = sight(tops, Generator.reach(homes))
	local function glow(): Color3
		local k = rng:NextNumber()
		return if k < 0.6 then WARM elseif k < 0.88 then WHITE else COLD
	end
	for _, h in seen do
		pause()
		local top = h.y + h.h
		local up = CFrame.new(h.x, top, h.z) * CFrame.Angles(0, h.yaw, 0)
		local dark, light = h.color:Lerp(Color3.new(), 0.3), h.color:Lerp(Color3.new(1, 1, 1), 0.12)
		if (tops[cell(h.x, h.z)] or 0) <= top and seenAt(Vector3.new(h.x, top + 2, h.z - h.d / 2)) then -- its roof is open to the sky
			put(Vector3.new(h.w, 0.7, h.d), up, dark, Enum.MeshType.Brick) -- a roof, over the windows its walls' material puts there too
			local wide, high = rng:NextNumber(0.5, 0.75), rng:NextNumber(2, 5.5)
			if chance(0.55) then
				put(Vector3.new(h.w * wide, high, h.d * wide), up * CFrame.new(rng:NextNumber(-1, 1), high / 2, rng:NextNumber(-1, 1)), light, Enum.MeshType.Brick, "tower")
				if chance(0.35) then
					put(Vector3.new(h.w * wide * 0.5, high * 0.8, h.d * wide * 0.5), up * CFrame.new(0, high * 1.4, 0), dark, Enum.MeshType.Brick)
				end
			elseif chance(0.25) then
				put(Vector3.new(h.w * wide, h.w * wide * 0.9, h.w * wide), up, light, Enum.MeshType.Sphere)
			end
			if chance(0.1) then
				local mast = rng:NextNumber(9, 18)
				put(Vector3.new(0.5, mast, 0.5), up * CFrame.new(h.w * 0.2, mast / 2, h.d * 0.2), dark, Enum.MeshType.Brick)
				put(Vector3.one * 1.3, up * CFrame.new(h.w * 0.2, mast, h.d * 0.2), RED, Enum.PartType.Ball, "glow")
			end
		end
		for side = 0, 3 do
			local wide, deep = h.w, h.d
			if side % 2 == 1 then
				wide, deep = deep, wide
			end
			local wall = up * CFrame.Angles(0, side * math.pi / 2, 0) * CFrame.new(0, 0, -deep / 2) -- on the wall's top edge, -z out of it
			if wall.LookVector.Z > 0.3 then
				continue
			end
			local function shows(x: number, down: number): boolean -- that spot of the wall
				return seenAt(wall * Vector3.new(x, -down, -CELL * 0.75))
			end
			-- Down the stack, a skyscraper at a time: a pod, and a few lights together, brighter than those of its windows.
			for _, tower in h.stack do
				local from, tall = tower.from, tower.tall
				local face = wall * CFrame.new(0, 0, (1 - tower.k) * deep / 2)
				if tall < 2.5 then
					continue
				end
				if tall > 7 and chance(0.2) then -- a pod, with a lit front
					local w, y = wide * rng:NextNumber(0.25, 0.5), from + rng:NextNumber(2.5, tall - 2.5)
					local x = rng:NextNumber(-0.25, 0.25) * wide
					if shows(x, y) then
						local at = face * CFrame.new(x, -y, -1)
						put(Vector3.new(w, rng:NextNumber(2, 5), 2.4), at, if chance(0.5) then dark else light, Enum.MeshType.Brick)
						put(Vector3.new(w * 0.7, 0.5, 0.2), at * CFrame.new(0, 0.4, -1.2), glow(), Enum.MeshType.Brick, "glow")
					end
				end
				local kind, color, rows = rng:NextNumber(0, 1.7), glow(), math.floor(tall / STOREY)
				local function lamp(w: number, high: number, x: number, row: number, round: boolean?)
					local down = from + (row - 0.4) * STOREY
					if not shows(x, down) then
						return
					end
					local at = face * CFrame.new(x, -down, 0)
					if round then
						put(Vector3.new(0.2, w, w), at * CFrame.Angles(0, math.pi / 2, 0), color, Enum.PartType.Cylinder, "glow")
					else
						put(Vector3.new(w, high, 0.2), at, color, Enum.MeshType.Brick, "glow")
					end
				end
				local x, row = rng:NextNumber(-0.36, 0.36) * wide, rng:NextInteger(1, rows)
				if kind < 0.1 then -- a lit gallery
					lamp(wide * rng:NextNumber(0.5, 0.8), 0.4, 0, row)
				elseif kind < 0.18 and tall > 6 and shows(x, from + tall / 2 + math.min(tall * 0.35, 4.5)) then -- a stairwell
					put(Vector3.new(0.5, math.min(tall * 0.7, 9), 0.2), face * CFrame.new(x, -from - tall / 2, 0), color, Enum.MeshType.Brick, "glow")
				elseif kind < 0.4 then -- round windows side by side
					local across, n = rng:NextNumber(0.8, 1.4), rng:NextInteger(1, 3)
					for i = 1, n do
						lamp(across, across, x * 0.5 + (i - (n + 1) / 2) * across * 1.6, row, true)
					end
				elseif kind < 0.65 then -- a column of windows
					local w = rng:NextNumber(0.8, 1.6)
					for i = 1, math.min(rows - row + 1, rng:NextInteger(2, 4)) do
						lamp(w, 0.7, x, row + i - 1)
					end
				elseif kind < 0.92 then -- windows here and there
					for _ = 1, math.min(rows, rng:NextInteger(1, 3)) do
						lamp(rng:NextNumber(0.7, 2), rng:NextNumber(0.5, 0.9), rng:NextNumber(-0.36, 0.36) * wide, rng:NextInteger(1, rows))
					end
				end
			end
		end
	end
end

return HiveCity
