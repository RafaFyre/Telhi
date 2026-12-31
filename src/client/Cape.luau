--!native
-- Capes, and long hair, that flow in the one wind (Wind.luau) and in the air its wearer runs through. The part's own mesh is bent live, a thread at a time:
-- each hangs from the shoulders, keeps its length and streams left, right or back, never forward (Rafa, 2026-12-30) nor into the body.
-- Far off, or where a mesh can't be edited (the experience's "Allow Mesh / Image APIs" is off), it stays stiff, as it was uploaded.
local AssetService = game:GetService("AssetService")

local Wind = require(game:GetService("ReplicatedStorage").Shared.Wind)

local Cape = {}
Cape.NAMES = { Cape = true, Cloak = true, Coat = true }

local LIMIT = math.rad(100) -- how far round to either side of straight back it can stream
local BREEZE = 8 -- studs a second the wind blows at: it's weighed against how fast he goes
local LIFT, SOFT = math.rad(78), 9 -- how high the strongest wind lifts it off hanging, and studs a second to get two thirds of the way there
local PINNED = 0.14 -- of its height: what's fixed to the shoulders
local EASE = 3.5 -- how fast it comes round to a new wind, a second
local NEAR, FAR, MOST = 70, 90, 6 -- studs off that one starts and stops flowing, and how many do at once besides your own: a device has little room for editable meshes
local ROWS = 16 -- heights its outline is measured at
local RATE, SLOW, CLOSE = 1 / 31, 1 / 16, 30 -- seconds between bends: yours and those within CLOSE studs, and the rest
local RETRY = 30 -- seconds before any tries again, once a mesh couldn't be edited
Cape.NEAR = NEAR

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- How far back his outline is at height y: as far as the cape itself lies there at rest, so outside whatever it's worn over.
local function depth(s, y: number): number
	local row = math.clamp((s.top - y) / s.tall, 0, 1) * (ROWS - 1) + 1
	local i = math.min(math.floor(row), ROWS - 1)
	return s.depths[i] + (s.depths[i + 1] - s.depths[i]) * (row - i)
end

-- What bending needs of each point, where they rest in the wearer's upright space (facing -Z, his middle at x = z = 0). side, deep: half his width with his arms, and half his depth.
function Cape.shape(points: { Vector3 }, side: number, deep: number)
	local top, low = -math.huge, math.huge
	for _, p in points do
		if p.Z > 0 then
			top, low = math.max(top, p.Y), math.min(low, p.Y)
		end
	end
	local pin = top - (top - low) * PINNED
	local s = { points = points, side = side, top = top, tall = top - low, depths = table.create(ROWS, deep), long = pin - low, moves = {}, rests = {}, hang = {}, down = {}, inside = {}, sin1 = {}, cos1 = {}, sin2 = {}, cos2 = {} }
	for _, p in points do
		if p.Z > 0 and math.abs(p.X) < side * 0.9 then
			local row = (top - p.Y) / s.tall * (ROWS - 1) + 1
			local back = p.Z / math.sqrt(1 - (p.X / side) ^ 2)
			for i = math.max(1, math.floor(row)), math.min(ROWS, math.ceil(row)) do
				s.depths[i] = math.max(s.depths[i], back)
			end
		end
	end
	for i, p in points do
		local behind = 1 - smooth((math.abs(math.atan2(p.X, p.Z)) - math.rad(55)) / math.rad(40)) -- what comes round to his front stays there
		local hang = math.max(0, pin - p.Y) * behind
		if hang > 0 then
			local down, across = math.clamp((pin - p.Y) / s.long, 0, 1), p.X / side
			table.insert(s.moves, i)
			table.insert(s.rests, p)
			table.insert(s.hang, hang)
			table.insert(s.down, down)
			table.insert(s.inside, math.min(1, math.sqrt((p.X / side) ^ 2 + (p.Z / depth(s, p.Y)) ^ 2))) -- under 1: it rests closer than his outline
			-- where it is in each of its two waves
			table.insert(s.sin1, down * math.sin(5 * down + 1.7 * across))
			table.insert(s.cos1, down * math.cos(5 * down + 1.7 * across))
			table.insert(s.sin2, 0.16 * down * math.sin(4 * down - 2.3 * across))
			table.insert(s.cos2, 0.16 * down * math.cos(4 * down - 2.3 * across))
		end
	end
	return s
end

-- Where what hangs of it goes (out[k] is for point s.moves[k]; the rest stays put), streaming `yaw` round from straight back (+ to his right), lifted `lift` off hanging.
function Cape.bend(s, yaw: number, lift: number, t: number, out: { Vector3 }): { Vector3 }
	local side, top, depths, perRow = s.side, s.top, s.depths, (ROWS - 1) / s.tall
	local hangs, downs, insides, sin1, cos1, sin2, cos2 = s.hang, s.down, s.inside, s.sin1, s.cos1, s.sin2, s.cos2
	local s6, c6, s4, c4 = math.sin(6 * t), math.cos(6 * t), math.sin(4.3 * t), math.cos(4.3 * t)
	for k, p in s.rests do
		local hang = hangs[k]
		local up = math.max(0, lift * (0.55 + 0.45 * downs[k]) + 0.2 * (sin1[k] * c6 - cos1[k] * s6))
		local way = math.clamp(yaw + sin2[k] * c4 - cos2[k] * s4, -LIMIT, LIMIT)
		local su = math.sin(up)
		local far = hang * su
		local x, y, z = p.X + far * math.sin(way), p.Y + hang * (1 - math.sqrt(1 - su * su)), p.Z + far * math.cos(way) -- (never lifted past level, so that's its cosine)
		-- Kept outside his outline: what rested closer than that comes out to it as it moves off.
		local row = math.clamp((top - y) * perRow, 0, ROWS - 1) + 1
		local i = math.min(math.floor(row), ROWS - 1)
		local deep = depths[i] + (depths[i + 1] - depths[i]) * (row - i) -- (depth, without the call)
		local inside = insides[k]
		local need = inside + (1 - inside) * math.min(1, far / side)
		local ax, az = x / side, z / deep
		local at = ax * ax + az * az
		if at < need * need then
			local grow = need / math.max(math.sqrt(at), 1e-3)
			x, z = x * grow, z * grow
		end
		out[k] = Vector3.new(x, y, z)
	end
	return out
end

-- Long hair, all its meshes as one: it bends round more and more from its root, on the back of his head, so it keeps its length.
function Cape.lock(points: { Vector3 })
	local top, tip, z, n = -math.huge, -math.huge, 0, 0
	for _, p in points do
		top, tip = math.max(top, p.Y), math.max(tip, p.Z)
	end
	for _, p in points do
		if p.Y > top - 0.08 then
			z, n = z + p.Z, n + 1
		end
	end
	local s = { points = points, root = Vector3.new(0, top - 0.1, z / n), moves = {}, rests = {}, along = {} }
	for i, p in points do
		local along = math.clamp((p.Z - z / n) / (tip - z / n), 0, 1) ^ 1.2
		if along > 0 then
			table.insert(s.moves, i)
			table.insert(s.rests, p - s.root)
			table.insert(s.along, along)
		end
	end
	return s
end

function Cape.sway(s, yaw: number, lift: number, t: number, out: { Vector3 }): { Vector3 }
	local root, along = s.root, s.along
	local rx, ry, rz = root.X, root.Y, root.Z
	for i, p in s.rests do
		local k = along[i]
		local x, y, z = p.X, p.Y, p.Z
		local way = math.clamp(k * (yaw + 0.2 * math.sin(4 * k + 0.6 * x - 4.3 * t)), -LIMIT, LIMIT)
		local up = k * (0.35 * lift + 0.14 * math.sin(5 * k - 0.8 * x - 6 * t))
		local su, cu, sw, cw = math.sin(up), math.cos(up), math.sin(way), math.cos(way)
		y, z = y * cu + z * su, z * cu - y * su
		out[i] = Vector3.new(rx + x * cw + z * sw, ry + y, rz + z * cw - x * sw)
	end
	return out
end

-- Which way it streams, in air going (x, z) past him, and how high it lifts. was: the way it streams now. Air from behind him takes it to a side:
-- the one it's on, unless the other is much nearer.
function Cape.stream(x: number, z: number, was: number): (number, number)
	local speed = math.sqrt(x * x + z * z)
	local yaw = if speed > 1e-3 then math.atan2(x, z) else 0
	if math.abs(yaw) > LIMIT then
		yaw = (if math.abs(yaw) > math.rad(150) and was ~= 0 then math.sign(was) else math.sign(yaw)) * LIMIT
	end
	return yaw, LIFT * (1 - math.exp(-speed / SOFT))
end

-- pieces: its parts, each with its rest: where it is in his upright space as he's built. Hair has no side and deep.
function Cape.new(pieces: { { part: MeshPart, rest: CFrame } }, side: number?, deep: number?)
	table.sort(pieces, function(a, b) -- (always in one order, as they share a shape)
		return a.part.Name < b.part.Name
	end)
	return { pieces = pieces, side = side, deep = deep, yaw = 0, lift = 0, owed = math.random() * RATE, at = nil, going = Vector3.zero, stepped = 0, phase = math.random() * 10 } :: any
end

local flowing = {} -- cape -> true
local shapes = {} -- by mesh and fit: everyone in the same one shares its measure
local retryAt = 0

local function stiffen(c)
	flowing[c] = nil
	c.shape = nil
	for _, e in c.pieces do
		if e.mesh then
			if e.soft then
				e.part:ApplyMesh(e.stiff)
			end
			e.mesh:Destroy()
			e.mesh, e.soft = nil, nil
		end
	end
end

local function loosen(c)
	flowing[c] = true
	local ok, why = pcall(function()
		local first: MeshPart = c.pieces[1].part
		local key = string.format("%s %s %s %.2f %.2f", first.MeshId, tostring(first.Size), tostring(c.pieces[1].rest.Position), c.side or 0, c.deep or 0)
		local s = shapes[key]
		local points, ids = {}, {}
		for _, e in c.pieces do
			local part: MeshPart = e.part
			local scale = part.Size / part.MeshSize
			local mesh = assert(AssetService:CreateEditableMeshAsync(part.MeshContent), "no room for another editable mesh")
			e.mesh, e.stiff = mesh, e.stiff or part:Clone()
			local own = mesh:GetVertices()
			if not s then
				for _, p in mesh:BatchGetValues(own) do
					table.insert(points, e.rest * (p * scale))
				end
			end
			table.move(own, 1, #own, #ids + 1, ids)
			e.last = #ids
			local back = e.rest:Inverse() -- from his upright space into the mesh's own, as an origin and three axes
			local o = back * Vector3.zero
			e.o, e.x, e.y, e.z = o / scale, (back * Vector3.new(1, 0, 0) - o) / scale, (back * Vector3.new(0, 1, 0) - o) / scale, (back * Vector3.new(0, 0, 1) - o) / scale
			mesh:BatchSetValues(mesh:GetNormals(), nil) -- its shading follows its folds
			local soft = AssetService:CreateMeshPartAsync(Content.fromObject(mesh), { CollisionFidelity = Enum.CollisionFidelity.Box, RenderFidelity = Enum.RenderFidelity.Precise })
			soft.TextureID = part.TextureID
			local size = part.Size
			part:ApplyMesh(soft)
			part.Size, e.soft = size, true
		end
		if not s then
			s = if c.side then Cape.shape(points, c.side, c.deep) else Cape.lock(points)
			shapes[key] = s
		end
		local k = 1
		for _, e in c.pieces do -- which of what moves is each piece's (moves is in order)
			e.from, e.ids, e.set = k, {}, {}
			while s.moves[k] and s.moves[k] <= e.last do
				table.insert(e.ids, ids[s.moves[k]])
				k += 1
			end
		end
		c.shape = s
	end)
	if ok then
		flowing[c] = true
	else
		stiffen(c)
		if retryAt == 0 then
			warn("A cape or mane stays stiff: " .. tostring(why))
		end
		retryAt = os.clock() + RETRY
	end
end

local bent: { Vector3 } = {} -- reused
-- upright: where his upright space is now (his head's, for hair). own: it's yours. Returns whether it flows: then each piece belongs at upright * rest.
function Cape.step(c, upright: CFrame, now: number, dt: number, distance: number, own: boolean): boolean
	c.stepped = now
	c.owed += dt
	if c.owed < (if own or distance < CLOSE then RATE else SLOW) then
		return c.shape ~= nil
	end
	dt, c.owed = c.owed, 0
	local moved = upright.Position - (c.at or upright.Position)
	c.at = upright.Position
	if moved.Magnitude < 100 * dt then -- (not put somewhere else)
		c.going = c.going:Lerp(moved / dt, math.min(1, dt * 8))
	end
	if not flowing[c] then
		if distance > NEAR and not own or os.clock() < retryAt then
			return false
		end
		local count = 0
		for other in flowing do
			if now - other.stepped > 2 then -- its wearer is gone, or out of sight
				stiffen(other)
			else
				count += 1
			end
		end
		if count < MOST or own then
			task.spawn(loosen, c)
		end
	elseif distance > FAR and not own and c.shape then
		stiffen(c)
	end
	if not c.shape then
		return false
	end
	local gust = BREEZE * (1 + 0.25 * math.sin(now * 0.9 + c.phase))
	local air = upright:VectorToObjectSpace(Wind.direction() * gust - c.going)
	local yaw, lift = Cape.stream(air.X, air.Z, c.yaw)
	local k = 1 - math.exp(-EASE * dt)
	c.yaw += (yaw - c.yaw) * k -- (through straight back, as both ends are short of his front)
	c.lift += (lift - c.lift) * k
	local bend = if c.side then Cape.bend else Cape.sway
	bend(c.shape, c.yaw, c.lift, now + c.phase, bent)
	for _, e in c.pieces do
		local set, from, o, ex, ey, ez = e.set, e.from - 1, e.o, e.x, e.y, e.z
		for i = 1, #e.ids do
			local p = bent[from + i]
			set[i] = o + ex * p.X + ey * p.Y + ez * p.Z
		end
		e.mesh:BatchSetValues(e.ids, set)
	end
	return true
end

return Cape
