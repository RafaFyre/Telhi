--!native
--!optimize 2
-- Surfaces bugs can stand on (docs/mobility-plan.md sections 1 and 10, step 1): made from the map once when it loads,
-- on the server and on every client alike from the server's list of part boxes (Surfaces.pack, ~60 bytes a part,
-- sent once on join), so both agree on every surface's id without sending the surfaces.
-- A surface: { id, kind, cf, w, d, cu, cv, nu, nv, cells, heights?, links }
-- shortcut: a bug on a wire stands on its line, so on a pole it's drawn inside the pole's 0.3-stud radius.
--   cf     corner: X and Z run along it, Y is its normal. w, d: its size along X and Z.
--   cells  u8 per cell (nu by nv cells of cu by cv studs): 0 open, 1 covered (pressed against a part), 2 too steep.
--   links  { u0, v0, u1, v1, to }: a stretch of its own edge (or a seam inside it, where another face's edge stands
--          on it) carrying on to surface `to`. A bug's u, v map across from its world position, so nothing more is kept.
-- Wires (step 5): every part named Wire or Pole is a line, a wire surface. Its X runs along it, its normal is as near
-- world up as it can be, and it's WIRE_W wide with the line down its middle (v = d / 2). The stretch of it inside a
-- solid part (a wire starts inside its home) is cut off. Only its two ends link: to the roof or wall where it comes
-- out, to another wire's end (a wire to its pole's top) and to the ground (a pole's foot).
local Hills = require(script.Parent.Hills)

local clashWidth = require(script.Parent.Config).Clash.widthMultiplier
local Surfaces = {}

Surfaces.GROUND, Surfaces.ROOF, Surfaces.WALL, Surfaces.UNDER, Surfaces.WIRE = 1, 2, 3, 4, 5
local WIRE_W = 0.2 -- studs, a wire surface's width

local CELL = 2 -- studs, a part face's cells
local GROUND_CELL = 4 -- the ground's cells (and the Terrain samples)
local MIN = 2 -- faces under this many studs a side give no surface
local PRESS = 0.25 -- studs out from a face to test for another part pressed against it
local TOL = 0.3 -- studs: how near an edge point must lie to another face to link to it
local BUCKET = 16 -- studs, the spatial hash's cells

Surfaces.list = {}
-- Per surface list (weak keys, so a self-check's list goes with its tables): the solids' buckets, the faces' buckets,
-- and the roofs' 2D buckets (Surfaces.below), for lookups after the build.
local solidsOf = setmetatable({}, { __mode = "k" })
local facesOf = setmetatable({}, { __mode = "k" })
local roofsOf = setmetatable({}, { __mode = "k" })
local baseOf = setmetatable({}, { __mode = "k" }) -- how many are the map's own; structures built in a match come after (Surfaces.add)

-- A part's six faces in its own space: normal, and the face's X (its Z is X cross normal, so the CFrame is right-handed).
local FACES = {
	{ Vector3.yAxis, Vector3.xAxis },
	{ -Vector3.yAxis, Vector3.xAxis },
	{ Vector3.xAxis, Vector3.zAxis },
	{ -Vector3.xAxis, Vector3.zAxis },
	{ Vector3.zAxis, Vector3.xAxis },
	{ -Vector3.zAxis, Vector3.xAxis },
}

local function key(bx: number, by: number, bz: number): number
	return ((bx + 4096) * 8192 + (by + 4096)) * 8192 + (bz + 4096)
end

-- Calls fn(key) for every bucket the world box (centre c, half extents e) touches.
local function eachBucket(c: Vector3, e: Vector3, fn)
	for bx = (c.X - e.X) // BUCKET, (c.X + e.X) // BUCKET do
		for by = (c.Y - e.Y) // BUCKET, (c.Y + e.Y) // BUCKET do
			for bz = (c.Z - e.Z) // BUCKET, (c.Z + e.Z) // BUCKET do
				fn(key(bx, by, bz))
			end
		end
	end
end

local function extents(cf: CFrame, s: Vector3): Vector3
	local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
	return Vector3.new(
		math.abs(r.X) * s.X + math.abs(u.X) * s.Y + math.abs(l.X) * s.Z,
		math.abs(r.Y) * s.X + math.abs(u.Y) * s.Y + math.abs(l.Y) * s.Z,
		math.abs(r.Z) * s.X + math.abs(u.Z) * s.Y + math.abs(l.Z) * s.Z
	) / 2
end

local function cellIndex(s, u: number, v: number): number
	local i = math.clamp(u // s.cu, 0, s.nu - 1)
	local j = math.clamp(v // s.cv, 0, s.nv - 1)
	return j * s.nu + i
end

-- The cell at (u, v) on surface s: 0 open, 1 covered, 2 too steep. Off its edge reads the nearest cell.
function Surfaces.at(s, u: number, v: number): number
	return buffer.readu8(s.cells, cellIndex(s, u, v))
end

-- The ground's height off its own plane at (u, v), from Terrain (0 for a flat surface).
-- Blended between the four samples round it, so bugs don't step up slopes.
function Surfaces.height(s, u: number, v: number): number
	if s.detail then
		local measured = s.detail(u,v)
		if measured then return measured end
	end
	local h = s.heights
	if not h then
		return 0
	end
	local nu = s.nu
	local x, y = math.clamp(u / s.cu - 0.5, 0, nu - 1), math.clamp(v / s.cv - 0.5, 0, s.nv - 1)
	local i, j = x // 1, y // 1
	local a, b = x - i, y - j
	local k, right, down = (j * nu + i) * 4, if i < nu - 1 then 4 else 0, if j < s.nv - 1 then nu * 4 else 0
	return (buffer.readf32(h, k) * (1 - a) + buffer.readf32(h, k + right) * a) * (1 - b)
		+ (buffer.readf32(h, k + down) * (1 - a) + buffer.readf32(h, k + down + right) * a) * b
end

-- World (x, z) as u, v on the ground s. Nearly every map's Ground is unturned (`square`, set in build): then it's a subtraction.
local function groundUV(s, x: number, z: number): (number, number)
	if s.square then
		return x - s.x0, z - s.z0
	end
	local l = s.cf:PointToObjectSpace(Vector3.new(x, s.cf.Y, z))
	return l.X, l.Z
end

-- Mounds of the dead (server Mounds.luau) lie on top of the ground: a height at some corners of a MOUND-stud grid in world x, z,
-- each square of it two flat triangles, cut from its first corner to its last. Where a hill bulges through them, the hill's the ground. Never part of the ground the surfaces are built
-- on (Surfaces.height), so a server and client with different mounds still make the same surfaces.
Surfaces.MOUND = 6
Surfaces.moundTurn = 0 -- goes up when they change
Surfaces.moundChanged = {} :: { [number]: boolean } -- the corners that did, the last time
local MOUND = Surfaces.MOUND
local mounds, mounded = {} :: { [number]: number }, false
local x0, z0, x1, z1 = 0, 0, 0, 0 -- the box round them all: most of the field is outside it

local function corner(i: number, j: number): number
	return (i + 4096) * 8192 + j + 4096
end
Surfaces.corner = corner

local function boxOf(corners: { [number]: any }): (number, number, number, number) -- with the squares beside them
	local i0, j0, i1, j1 = math.huge, math.huge, -math.huge, -math.huge
	for k in corners do
		local i, j = k // 8192 - 4096, k % 8192 - 4096
		i0, j0, i1, j1 = math.min(i0, i), math.min(j0, j), math.max(i1, i), math.max(j1, j)
	end
	return (i0 - 1) * MOUND, (j0 - 1) * MOUND, (i1 + 1) * MOUND, (j1 + 1) * MOUND
end

-- The raised corners now, each by its number (Surfaces.corner): studs up. Not to be changed.
function Surfaces.heaps(): { [number]: number }
	return mounds
end

-- Every mound at once: "i j hhh" for each run of raised corners (i, j), (i, j + 1) and on, a hex digit each in half studs, with ;
-- between runs (Surfaces.mounds writes it). only: just those of these tiles (Surfaces.tile), the rest staying as they are.
function Surfaces.raise(text: string, only: { [number]: boolean }?)
	local was, changed = mounds, {}
	mounds = {}
	for i, j, run in text:gmatch("(%-?%d+) (%-?%d+) (%x+)") do
		local k = corner(tonumber(i) :: number, tonumber(j) :: number)
		for n = 1, #run do
			mounds[k + n - 1] = tonumber(run:sub(n, n), 16) / 2
		end
	end
	if only then
		local new = mounds
		mounds = was
		for tile in only do
			for k in Surfaces.tileCorners(tile) do
				if mounds[k] ~= new[k] then
					mounds[k], changed[k] = new[k], true
				end
			end
		end
	else
		for k, h in mounds do
			if was[k] ~= h then
				changed[k] = true
			end
		end
		for k in was do
			if not mounds[k] then
				changed[k] = true
			end
		end
	end
	mounded = next(mounds) ~= nil
	x0, z0, x1, z1 = boxOf(mounds)
	Surfaces.moundChanged = changed
	Surfaces.moundTurn += 1
end

-- Whether the last change moved the ground at world (x, z): heights read anywhere else still hold.
function Surfaces.moundMoved(x: number, z: number): boolean
	local k, set = corner(x // MOUND, z // MOUND), Surfaces.moundChanged
	return set[k] or set[k + 1] or set[k + 8192] or set[k + 8193] or false
end

-- The mounds go to the clients in tiles, TILE corners each way, so that a pile that grows sends only its own. The tile corner k is in, and all in one.
local TILE = 16
function Surfaces.tile(k: number): number
	return corner((k // 8192 - 4096) // TILE, (k % 8192 - 4096) // TILE)
end
function Surfaces.tileCorners(tile: number): { [number]: boolean }
	local all, i, j = {}, (tile // 8192 - 4096) * TILE, (tile % 8192 - 4096) * TILE
	for a = i, i + TILE - 1 do
		for b = j, j + TILE - 1 do
			all[corner(a, b)] = true
		end
	end
	return all
end

-- What Surfaces.raise reads, from each raised corner's number (Surfaces.corner) and its half studs, 1 to 15.
function Surfaces.mounds(heights: { [number]: number }): string
	local keys, out = {}, {}
	for k in heights do
		table.insert(keys, k)
	end
	table.sort(keys)
	for n, k in keys do
		if keys[n - 1] ~= k - 1 then
			table.insert(out, `{if n > 1 then ";" else ""}{k // 8192 - 4096} {k % 8192 - 4096} `)
		end
		table.insert(out, string.format("%x", heights[k]))
	end
	return table.concat(out)
end

-- The tutorial's camp hangs over the map and is flat (DrillCamp.GROUND studs either way).
local function rangeHeight(x,z)
	local o=Surfaces.drillOrigin
	if math.abs(x-o.X)>1000 or math.abs(z-o.Z)>1000 then return nil end
	return o.Y
end

-- The ground's world height at world (x, z), without the mounds on it: y = 0 with no surfaces made yet.
local function bare(x: number, z: number): number
	if Surfaces.drillOrigin then
		local y=rangeHeight(x,z)
		if y then return y end
	end
	local s = Surfaces.list[1]
	if not s or s.kind ~= Surfaces.GROUND then
		return 0
	elseif not s.heights then
		return s.cf.Y
	end
	local u, v = groundUV(s, x, z)
	return s.cf.Y + Surfaces.height(s, u, v)
end

-- The bare ground at a corner of the mounds' grid, as the server has it: a client's finer heights (SurfaceView's) would put
-- the mounds' sides elsewhere than the wedges are.
local bases, basesOf = {} :: { [number]: number }, nil
local function base(i: number, j: number, k: number): number
	if basesOf ~= Surfaces.list then
		bases, basesOf = {}, Surfaces.list
	end
	local y = bases[k]
	if not y then
		local g = Surfaces.list[1]
		local detail = g and g.detail
		if detail then
			g.detail = nil
		end
		y = bare(i * MOUND, j * MOUND)
		if detail then
			g.detail = detail
		end
		bases[k] = y
	end
	return y
end

-- The mound at world (x, z), where the bare ground is at y: how far over that it is, and how much it rises for each stud of x and of z.
local function mound(x: number, z: number, y: number): (number, number, number)
	if x <= x0 or x >= x1 or z <= z0 or z >= z1 then
		return 0, 0, 0
	end
	local i, j = x // MOUND, z // MOUND
	local k = corner(i, j)
	local a, d = mounds[k] or 0, mounds[k + 8193] or 0
	local b, c = mounds[k + 8192] or 0, mounds[k + 1] or 0
	if a + b + c + d == 0 then
		return 0, 0, 0
	end
	local u, v = x / MOUND - i, z / MOUND - j
	a, d = a + base(i, j, k), d + base(i + 1, j + 1, k + 8193)
	local top, sx, sz
	if u >= v then
		b += base(i + 1, j, k + 8192)
		top, sx, sz = a + (b - a) * u + (d - b) * v, (b - a) / MOUND, (d - b) / MOUND
	else
		c += base(i, j + 1, k + 1)
		top, sx, sz = a + (c - a) * v + (d - c) * u, (d - c) / MOUND, (c - a) / MOUND
	end
	if top <= y then
		return 0, 0, 0
	end
	return top - y, sx, sz
end

-- How high the mound at world (x, z) is, in studs.
function Surfaces.rise(x: number, z: number): number
	return (mound(x, z, bare(x, z)))
end

-- The ground's world height at world (x, z), mounds and all.
function Surfaces.ground(x: number, z: number): number
	local y = bare(x, z)
	return if mounded and x > x0 and x < x1 and z > z0 and z < z1 then y + mound(x, z, y) else y
end

-- The first pile on the way from `from` to `to`, whose sides have parts only near heroes (MoundFloor.luau), so that a ray that hit the ground at `to` may
-- have gone through one: where, and which way that faces. nil if there's none. Only the last LAST studs are looked at: rays that hit the ground come down on it.
local LAST, EVERY = 60, 1.5
function Surfaces.pileOn(from: Vector3, to: Vector3): (Vector3?, Vector3?)
	local d = to - from
	local long = d.Magnitude
	if not mounded or long < 0.1 then
		return nil, nil
	end
	local function into(t: number): boolean
		local p = from + d * t
		local y = bare(p.X, p.Z)
		local rise = mound(p.X, p.Z, y)
		return rise > 0 and p.Y < y + rise - 0.02 and p.Y > y - 1
	end
	local step, out = EVERY / long, math.max(0, 1 - LAST / long)
	if into(out) then
		return nil, nil -- (it starts in one)
	end
	while out < 1 do
		local t = math.min(1, out + step)
		if into(t) then
			for _ = 1, 8 do
				local half = (out + t) / 2
				if into(half) then
					t = half
				else
					out = half
				end
			end
			local p = from + d * t
			return p, Surfaces.frame(0, p.X, p.Z, 0).UpVector
		end
		out = t
	end
	return nil, nil
end

-- World point p, as high over its own ground as `from` is over the ground there: a spot in a formation spread from a
-- point on a slope (or on a roof) keeps to the slope (or the roof's height).
function Surfaces.over(p: Vector3, from: Vector3): Vector3
	return Vector3.new(p.X, Surfaces.ground(p.X, p.Z) + from.Y - Surfaces.ground(from.X, from.Z), p.Z)
end

-- The world point on s at (u, v), at the ground's own height there.
function Surfaces.point(s, u: number, v: number): Vector3
	return s.cf:PointToWorldSpace(Vector3.new(u, Surfaces.height(s, u, v), v))
end

-- The ground's normal at (u, v), in world space: from the Terrain heights round it, else straight out of it.
function Surfaces.normal(s, u: number, v: number): Vector3
	if not s.heights then
		return s.cf.UpVector
	end
	local cu, cv = s.step or s.cu, s.step or s.cv
	local du = (Surfaces.height(s, u + cu, v) - Surfaces.height(s, u - cu, v)) / (2 * cu)
	local dv = (Surfaces.height(s, u, v + cv) - Surfaces.height(s, u, v - cv)) / (2 * cv)
	return s.cf:VectorToWorldSpace(Vector3.new(-du, 1, -dv).Unit)
end

-- Where a bug stands, as a CFrame: on surface `id` at (x, z), `h` studs out from it. Its Y is the surface's normal,
-- its X and Z the surface's own (so a heading's yaw turns about Y). On the ground (id 0, or the ground's own id)
-- x, z are world x, z, as they always were, standing at the Terrain's height and turned to its slope.
-- With no surfaces made yet, the flat world at y = 0.
function Surfaces.frame(id: number, x: number, z: number, h: number): CFrame
	local s = Surfaces.list[id] or Surfaces.list[1]
	if Surfaces.drillOrigin and (id==0 or not s or s.kind==Surfaces.GROUND) then
		local y=rangeHeight(x,z)
		if y then return CFrame.new(x,y+h,z) end
	end
	if not s then
		return CFrame.new(x, h, z)
	elseif s.kind ~= Surfaces.GROUND then
		return s.cf * CFrame.new(x, h, z)
	end
	local y = bare(x, z)
	local rise, sx, sz = 0, 0, 0
	if mounded then
		rise, sx, sz = mound(x, z, y)
	end
	if not s.heights and rise == 0 then
		return CFrame.new(x, y + h, z)
	end
	local n
	if rise > 0 then
		n = Vector3.new(-sx, 1, -sz).Unit
	else
		local u, v = groundUV(s, x, z)
		n = Surfaces.normal(s, u, v)
	end
	local along = (Vector3.xAxis - n * n.X).Unit
	return CFrame.fromMatrix(Vector3.new(x, y + rise, z) + n * h, along, n)
end

-- Surfaces.frame's Position, without working out which way it's turned.
function Surfaces.stand(id: number, x: number, z: number, h: number): Vector3
	local s = Surfaces.list[id] or Surfaces.list[1]
	if not s then
		return Vector3.new(x, h, z)
	elseif s.kind ~= Surfaces.GROUND then
		return s.cf:PointToWorldSpace(Vector3.new(x, h, z))
	elseif mounded and x > x0 and x < x1 and z > z0 and z < z1 then
		local y = bare(x, z)
		local rise, sx, sz = mound(x, z, y)
		if rise > 0 then
			return Vector3.new(x, y + rise, z) + Vector3.new(-sx, 1, -sz).Unit * h
		end
	end
	if not s.heights then
		return Vector3.new(x, s.cf.Y + h, z)
	end
	local u, v = groundUV(s, x, z)
	local at = Vector3.new(x, s.cf.Y + Surfaces.height(s, u, v), z)
	return if h == 0 then at else at + Surfaces.normal(s, u, v) * h
end

-- Squared distance from (u, v) to a link's stretch, and the nearest point on it.
local function toLink(l, u: number, v: number): (number, number, number)
	local du, dv = l[3] - l[1], l[4] - l[2]
	local len2 = du * du + dv * dv
	local t = if len2 > 0 then math.clamp(((u - l[1]) * du + (v - l[2]) * dv) / len2, 0, 1) else 0
	local pu, pv = l[1] + du * t, l[2] + dv * t
	return (u - pu) ^ 2 + (v - pv) ^ 2, pu, pv
end

local LINK_CELL = 8 -- studs, the buckets links are found by
-- The links of s within r studs of (u, v), nearest first, each as { link, d2, pu, pv } (pu, pv: its nearest point).
-- s's links are bucketed the first time they're asked for.
function Surfaces.linksNear(s, u: number, v: number, r: number)
	local grid = s.linkGrid
	if not grid then
		grid = {}
		for _, l in s.links do
			for bu = math.min(l[1], l[3]) // LINK_CELL, math.max(l[1], l[3]) // LINK_CELL do
				for bv = math.min(l[2], l[4]) // LINK_CELL, math.max(l[2], l[4]) // LINK_CELL do
					local k = bu * 65536 + bv
					grid[k] = grid[k] or {}
					table.insert(grid[k], l)
				end
			end
		end
		s.linkGrid = grid
	end
	local out, seen = {}, {}
	for bu = (u - r) // LINK_CELL, (u + r) // LINK_CELL do
		for bv = (v - r) // LINK_CELL, (v + r) // LINK_CELL do
			for _, l in grid[bu * 65536 + bv] or {} do
				if not seen[l] then
					seen[l] = true
					local d2, pu, pv = toLink(l, u, v)
					if d2 <= r * r then
						table.insert(out, { l, d2, pu, pv })
					end
				end
			end
		end
	end
	if #out > 1 then
		table.sort(out, function(a, b)
			return a[2] < b[2]
		end)
	end
	return out
end

-- Whether id is the ground (bugs there keep world x, z).
function Surfaces.isGround(id: number): boolean
	local s = Surfaces.list[id]
	return id == 0 or s == nil or s.kind == Surfaces.GROUND
end

local function newSurface(kind: number, cf: CFrame, w: number, d: number, cell: number)
	local nu, nv = math.max(1, math.ceil(w / cell - 0.01)), math.max(1, math.ceil(d / cell - 0.01))
	return { kind = kind, cf = cf, w = w, d = d, nu = nu, nv = nv, cu = w / nu, cv = d / nv, cells = buffer.create(nu * nv), links = {} }
end

local function addSolid(solids, b)
	b.half = b.size / 2
	eachBucket(b.cf.Position, extents(b.cf, b.size), function(k)
		local t = solids[k]
		if not t then
			t = {}
			solids[k] = t
		end
		table.insert(t, b)
	end)
end
local function solidIn(solids, p: Vector3): boolean
	local near = solids and solids[key(p.X // BUCKET, p.Y // BUCKET, p.Z // BUCKET)]
	if not near then
		return false -- open air, most of the time (not `or {}`: that makes a table every call)
	end
	for _, b in near do
		local l = b.cf:PointToObjectSpace(p)
		if math.abs(l.X) <= b.half.X and math.abs(l.Y) <= b.half.Y and math.abs(l.Z) <= b.half.Z then
			return true
		end
	end
	return false
end
-- Whether p is in the ground, on a map whose ground is Terrain (else its Ground part is one of the solids).
local function inGround(g, p: Vector3): boolean
	if not (g and g.heights) then
		return false
	end
	local l = g.cf:PointToObjectSpace(p)
	return l.Y < Surfaces.height(g, l.X, l.Z)
end
local skyFrom = math.huge -- on the mega map: over this there's nothing in a shot's way
-- Query the same baked solids and terrain as pathfinding. Include the
-- endpoint even for a sub-stud step so short segments leave no gaps.
function Surfaces.projectileCover(a: Vector3,b: Vector3): Vector3?
	if a.Y > skyFrom and b.Y > skyFrom then return nil end
	local solids,g=solidsOf[Surfaces.list],Surfaces.list[1]
	local steps=math.max(1,math.ceil((b-a).Magnitude*2))
	for i=1,steps do
		local p=a:Lerp(b,i/steps)
		if solidIn(solids,p) or inGround(g,p) then return p end
	end
	return nil
end

-- Marks s's covered cells, or only cells i0..i1 by j0..j1; false if every one is covered (the face gives no surface).
-- g: the ground, which covers what's in it too (nil when s is the ground itself).
local function cover(solids, s, g, i0: number?, i1: number?, j0: number?, j1: number?, checkpoint): boolean
	local open = false
	for j = j0 or 0, j1 or s.nv - 1 do
		if checkpoint and j%4==0 then checkpoint() end
		for i = i0 or 0, i1 or s.nu - 1 do
			local u, v = (i + 0.5) * s.cu, (j + 0.5) * s.cv
			local idx = j * s.nu + i
			if buffer.readu8(s.cells, idx) == 0 then
				local p = s.cf:PointToWorldSpace(Vector3.new(u, Surfaces.height(s, u, v) + PRESS, v))
				if solidIn(solids, p) or inGround(g, p) then
					buffer.writeu8(s.cells, idx, 1)
				else
					open = true
				end
			end
		end
	end
	return open
end
-- Adds the open faces of the boxes to list (their solids must be in already).
local function boxFaces(solids, boxes, list, checkpoint)
	local g = if list[1] and list[1].kind == Surfaces.GROUND then list[1] else nil
	for i, b in boxes do
		if checkpoint and i%16==0 then checkpoint() end
		local cf, size = b.cf, b.size
		for _, f in FACES do
			local n, x = f[1], f[2]
			local z = x:Cross(n)
			local w, d, t = math.abs(x:Dot(size)), math.abs(z:Dot(size)), math.abs(n:Dot(size))
			if w >= MIN and d >= MIN then
				local corner = n * (t / 2) - x * (w / 2) - z * (d / 2)
				local nw = cf:VectorToWorldSpace(n)
				local kind = if nw.Y > 0.5 then Surfaces.ROOF elseif nw.Y < -0.5 then Surfaces.UNDER else Surfaces.WALL
				local s = newSurface(kind, CFrame.fromMatrix(cf:PointToWorldSpace(corner), cf:VectorToWorldSpace(x), nw, cf:VectorToWorldSpace(z)), w, d, CELL)
				if cover(solids, s, g) then
					table.insert(list, s)
				end
			end
		end
	end
end
-- Puts surfaces `from` on into the faces' buckets and links their edges to the faces near them. Returns the links made.
local function link(list, faces, from: number, work): number
	local checkpoint = work and work.checkpoint
	local replay = work and work.replay
	local data = if replay then replay elseif work and work.record and #list<65536 then buffer.create(768*1024) else nil
	local pos = 4
	if replay and buffer.readu32(replay,0)~=#list then replay,data=nil,nil end
	-- Links: each face's edges, sampled every CELL studs, against the faces near them (the ground tested always).
	for i = from, #list do
		if checkpoint and i%64==0 then checkpoint() end
		local s = list[i]
		if s.kind ~= Surfaces.GROUND then
			local e = extents(s.cf, Vector3.new(s.w, 0, s.d)) + Vector3.one * TOL
			eachBucket(s.cf:PointToWorldSpace(Vector3.new(s.w / 2, 0, s.d / 2)), e, function(k)
				local t = faces[k]
				if not t then
					t = {}
					faces[k] = t
				end
				table.insert(t, s)
			end)
		end
	end
	local function onto(t, p: Vector3): (number?, number?)
		local l = t.cf:PointToObjectSpace(p)
		local tolY = if t.heights then 1 else TOL -- shortcut: Terrain heights are coarse; sample finer if links miss
		if math.abs(l.Y - Surfaces.height(t, l.X, l.Z)) <= tolY and l.X >= -TOL and l.X <= t.w + TOL and l.Z >= -TOL and l.Z <= t.d + TOL then
			return l.X, l.Z
		end
		return nil, nil
	end
	local ground1 = if list[1] and list[1].kind == Surfaces.GROUND then list[1] else nil
	local count = 0
	for i = from, #list do
		if checkpoint and i%16==0 then checkpoint() end
		local s = list[i]
		local n = s.cf.UpVector
		local edges = { { 0, 0, 1, 0, s.w }, { s.w, 0, 0, 1, s.d }, { s.w, s.d, -1, 0, s.w }, { 0, s.d, 0, -1, s.d } }
		local isWire = s.kind == Surfaces.WIRE
		if isWire then -- only its two ends
			edges = { edges[2], edges[4] }
		end
		for _, e in edges do
			local samples = math.max(1, math.round(e[5] / CELL))
			local step = e[5] / samples
			local runTo, runFrom = 0, 0
			local function close(upTo: number)
				if runTo ~= 0 then
					local u0, v0 = e[1] + e[3] * runFrom, e[2] + e[4] * runFrom
					local u1, v1 = e[1] + e[3] * upTo, e[2] + e[4] * upTo
					table.insert(s.links, { u0, v0, u1, v1, runTo })
					count += 1
					-- A seam inside the other face (a wall's foot on the ground) is linked back from there too.
					local t = list[runTo]
					local a = t.cf:PointToObjectSpace(s.cf:PointToWorldSpace(Vector3.new(u0, 0, v0)))
					local c = t.cf:PointToObjectSpace(s.cf:PointToWorldSpace(Vector3.new(u1, 0, v1)))
					local mu, mv = (a.X + c.X) / 2, (a.Z + c.Z) / 2
					-- (a wire's end always gets one, except on another wire: that one's own end links back)
					if t.kind ~= Surfaces.WIRE and (isWire or math.min(mu, mv, t.w - mu, t.d - mv) > TOL + 0.5) then
						table.insert(t.links, { a.X, a.Z, c.X, c.Z, s.id })
						count += 1
					end
				end
			end
			-- Transmit only changes of destination along each edge. Replaying
			-- the same sample boundaries reconstructs both directions exactly.
			if replay then
				local changes=buffer.readu16(replay,pos)
				pos+=2
				for _=1,changes do
					local k=buffer.readu16(replay,pos)
					local at=(k-0.5)*step-step/2
					close(at)
					runTo,runFrom=buffer.readu16(replay,pos+2),at
					pos+=4
				end
				close(e[5])
				continue
			end
			local header=pos
			if data then
				if samples>65535 or pos+2>buffer.len(data) then data=nil else pos+=2 end
			end
			for k = 1, samples do
				local at = (k - 0.5) * step
				local p = s.cf:PointToWorldSpace(Vector3.new(e[1] + e[3] * at, 0, e[2] + e[4] * at))
				-- The best face here: an open cell first, then the straightest carry-on.
				local best, bestScore = 0, -math.huge
				local function try(t)
					if t == s or (t.cf.UpVector:Dot(n) < -0.9 and not isWire) or (t.kind == Surfaces.WIRE and not isWire) then
						return -- (only a wire's own ends link onto a wire)
					end
					local tu, tv = onto(t, p)
					if tu then
						local score = t.cf.UpVector:Dot(n) + (if Surfaces.at(t, tu, tv) == 0 then 10 else 0)
						if score > bestScore or (score == bestScore and t.id < best) then
							best, bestScore = t.id, score
						end
					end
				end
				for _, t in faces[key(p.X // BUCKET, p.Y // BUCKET, p.Z // BUCKET)] or {} do
					try(t)
				end
				if ground1 then
					try(ground1)
				end
				if best ~= runTo then
					if data then
						if pos+4>buffer.len(data) then data=nil else
							buffer.writeu16(data,pos,k)
							buffer.writeu16(data,pos+2,best)
							pos+=4
						end
					end
					close(at - step / 2)
					runTo, runFrom = best, at - step / 2
				end
			end
			if data then buffer.writeu16(data,header,(pos-header-2)/4) end
			close(e[5])
		end
	end
	if data and not replay then
		buffer.writeu32(data,0,#list)
		work.packed=buffer.create(pos)
		buffer.copy(work.packed,0,data,0,pos)
	end
	return count
end

-- boxes: { { cf: CFrame, size: Vector3 } }, the solid parts. ground: the Ground box (its top is the ground surface),
-- or nil. solidGround: whether that box is a real part (it covers the faces sitting on it). sample(x, z): Terrain's
-- world height there, or nil where it has none, or nil for no Terrain; or the ground's heights buffer ready made. wires: boxes that are wires and poles (each a
-- line along its longest side), or nil. Fills Surfaces.list.
function Surfaces.build(boxes, ground, solidGround: boolean, sample: ((number, number) -> number?) | buffer | nil, wires, work)
	local checkpoint = work and work.checkpoint
	-- Solids by bucket, for the covered test.
	local solids = {}
	local all = table.clone(boxes)
	if ground and solidGround then
		table.insert(all, ground)
	end
	for i, b in all do
		if checkpoint and i%128==0 then checkpoint() end
		addSolid(solids, b)
	end
	local function solidAt(p: Vector3): boolean
		return solidIn(solids, p)
	end

	local list = {}
	if ground then
		local top = ground.cf * CFrame.new(-ground.size.X / 2, ground.size.Y / 2, -ground.size.Z / 2)
		local g = newSurface(Surfaces.GROUND, top, ground.size.X, ground.size.Z, ground.cell or GROUND_CELL)
		g.square, g.x0, g.z0 = top.Rotation == CFrame.identity, top.X, top.Z
		if typeof(sample) == "buffer" then
			g.heights = sample -- the server's heights, as sent to a client
		elseif sample then
			g.heights = buffer.create(g.nu * g.nv * 4)
			for j = 0, g.nv - 1 do
				if checkpoint and j%4==0 then checkpoint() end
				for i = 0, g.nu - 1 do
					local p = top:PointToWorldSpace(Vector3.new((i + 0.5) * g.cu, 0, (j + 0.5) * g.cv))
					local y = sample(p.X, p.Z)
					buffer.writef32(g.heights, (j * g.nu + i) * 4, if y then y - p.Y else 0)
				end
			end
		end
		if g.heights then
			-- Slopes steeper than 60 degrees count as walls (cell 2).
			for j = 0, g.nv - 1 do
				if checkpoint and j%4==0 then checkpoint() end
				for i = 0, g.nu - 1 do
					local function hAt(a, b)
						return buffer.readf32(g.heights, (math.clamp(b, 0, g.nv - 1) * g.nu + math.clamp(a, 0, g.nu - 1)) * 4)
					end
					local dx = (hAt(i + 1, j) - hAt(i - 1, j)) / (2 * g.cu)
					local dz = (hAt(i, j + 1) - hAt(i, j - 1)) / (2 * g.cv)
					if 1 / math.sqrt(1 + dx * dx + dz * dz) < 0.5 then
						buffer.writeu8(g.cells, j * g.nu + i, 2)
					end
				end
			end
		end
		cover(solids, g,nil,nil,nil,nil,nil,checkpoint)
		table.insert(list, g)
	end
	boxFaces(solids, boxes, list, checkpoint)
	for i, b in wires or {} do
		if checkpoint and i%32==0 then checkpoint() end
		local cf, size = b.cf, b.size
		local axis, len = cf.RightVector, size.X
		if size.Y > len then
			axis, len = cf.UpVector, size.Y
		end
		if size.Z > len then
			axis, len = cf.LookVector, size.Z
		end
		local a = cf.Position - axis * (len / 2)
		-- Cut off its ends inside solids: t0, t1 (0 to 1 along it) are the first and last points out in the open.
		local function at(t: number): Vector3
			return a + axis * (len * t)
		end
		local function edge(open: number, shut: number): number -- bisect to where it comes out
			for _ = 1, 12 do
				local mid = (open + shut) / 2
				if solidAt(at(mid)) then
					shut = mid
				else
					open = mid
				end
			end
			return open
		end
		local steps = math.max(2, math.ceil(len / 0.25))
		local t0, t1 = nil, nil
		for k = 0, steps do
			if not solidAt(at(k / steps)) then
				t0 = if k == 0 then 0 else edge(k / steps, (k - 1) / steps)
				break
			end
		end
		for k = steps, 0, -1 do
			if not solidAt(at(k / steps)) then
				t1 = if k == steps then 1 else edge(k / steps, (k + 1) / steps)
				break
			end
		end
		if t0 and t1 and (t1 - t0) * len >= MIN then
			local up = Vector3.yAxis - axis * axis.Y
			up = if up.Magnitude > 0.1 then up.Unit else (Vector3.xAxis - axis * axis.X).Unit -- an upright pole: any side
			local z = axis:Cross(up)
			local s = newSurface(Surfaces.WIRE, CFrame.fromMatrix(at(t0) - z * (WIRE_W / 2), axis, up, z), (t1 - t0) * len, WIRE_W, CELL)
			table.insert(list, s) -- no covered cells: it's out in the open
		end
	end
	for id, s in list do
		s.id = id
	end

	local faces = {}
	local count = link(list, faces, 1,work)
	if work and work.cancelled and work.cancelled() then return 0 end
	Surfaces.list = list
	solidsOf[list], facesOf[list] = solids, faces
	baseOf[list] = #list
	return count
end

-- A second ground, up over the battle map: a Revelation's (March.surface), { y, w, d, height(x, z) } round 0, 0. While it's there everything stands
-- on it instead, as whatever is worked out from Surfaces.list is worked out anew. nil: the battle map's own is back.
-- shortcut: bare hills, no parts on it: soldiers go round cover and forts (Nav.wide) but shoot through them. Give it boxes (addSolid) when that shows.
Surfaces.aloft = false
local below -- the battle map's list meanwhile
local OVER = 1200 -- studs over it: higher than any hill
function Surfaces.sky(ground: any?)
	if Surfaces.aloft then
		Surfaces.list, Surfaces.aloft, skyFrom = below, false, math.huge
	end
	if ground then
		local x, z = -ground.w / 2, -ground.d / 2
		local g: any = newSurface(Surfaces.GROUND, CFrame.new(x, ground.y, z), ground.w, ground.d, 1000)
		g.id, g.square, g.x0, g.z0, g.heights, g.step = 1, true, x, z, true, 4
		g.detail = function(u: number, v: number): number
			return ground.height(u + x, v + z)
		end
		below, Surfaces.list, Surfaces.aloft = Surfaces.list, { g }, true
		skyFrom = ground.y + OVER
		solidsOf[Surfaces.list], facesOf[Surfaces.list], baseOf[Surfaces.list] = {}, {}, 1
	end
end

-- Structures built during a match (Structures.luau): their faces go after the map's own, so ids stay put, and the list
-- becomes a new table, so everything worked out from the old one (Surfaces.list compared) is worked out again.
local function swap(list)
	local new = table.clone(list)
	solidsOf[new], facesOf[new], baseOf[new] = solidsOf[list], facesOf[list], baseOf[list]
	list[1].linkGrid, list[1].adj = nil, nil
	Surfaces.list = new
end
-- Opens the ground cells under a box and covers them again by what stands there now.
local function reground(g, solids, b)
	local c, e = g.cf:PointToObjectSpace(b.cf.Position), extents(b.cf, b.size)
	local i0, i1 = math.clamp((c.X - e.X) // g.cu, 0, g.nu - 1), math.clamp((c.X + e.X) // g.cu, 0, g.nu - 1)
	local j0, j1 = math.clamp((c.Z - e.Z) // g.cv, 0, g.nv - 1), math.clamp((c.Z + e.Z) // g.cv, 0, g.nv - 1)
	for j = j0, j1 do
		for i = i0, i1 do
			local idx = j * g.nu + i
			if buffer.readu8(g.cells, idx) == 1 then
				buffer.writeu8(g.cells, idx, 0)
			end
			if g.shutMemo then
				buffer.writeu8(g.shutMemo, idx, 0)
			end
		end
	end
	cover(solids, g, nil, i0, i1, j0, j1)
end

-- Adds solid boxes standing on open ground to the map's surfaces. The same calls in the same order give the same ids
-- on the server and every client. Returns the first new surface's id.
-- shortcut: a box against a clump doesn't cover the clump's faces it touches; build on open ground.
function Surfaces.add(boxes): number
	local list = Surfaces.list
	local g, solids = list[1], solidsOf[list]
	local from = #list + 1
	if not g or g.kind ~= Surfaces.GROUND then
		return from
	end
	for _, b in boxes do
		b.added = true
		addSolid(solids, b)
	end
	boxFaces(solids, boxes, list)
	for i = from, #list do
		list[i].id = i
	end
	for _, b in boxes do
		reground(g, solids, b)
	end
	link(list, facesOf[list], from)
	swap(list)
	return from
end

-- Takes every added structure off the map again. Bugs on them must be off first (Structures.luau).
function Surfaces.trim()
	local list = Surfaces.list
	local base = baseOf[list] or #list
	if #list <= base then
		return
	end
	local gone = {}
	for _, t in solidsOf[list] do
		for i = #t, 1, -1 do
			if t[i].added then
				gone[t[i]] = true
				table.remove(t, i)
			end
		end
	end
	for _, t in facesOf[list] do
		for i = #t, 1, -1 do
			if t[i].id > base then
				table.remove(t, i)
			end
		end
	end
	local g = list[1]
	for i = #g.links, 1, -1 do
		if g.links[i][5] > base then
			table.remove(g.links, i)
		end
	end
	for b in gone do
		reground(g, solidsOf[list], b)
	end
	for i = #list, base + 1, -1 do
		list[i] = nil
	end
	swap(list)
end

-- Whether world point p is inside a solid part of the map.
function Surfaces.solidAt(p: Vector3): boolean
	return solidIn(solidsOf[Surfaces.list], p)
end

-- Whether bugs take a part for solid: what heroes do, but for the fortress's hollow (tools/build-fortress.py), where heroes
-- meet its FortRoom parts and bugs its unseen FortMass, which fills it: no bug gets in, shoots in or stands about inside.
-- Nor for the mounds of the dead: they're ground (Surfaces.raise).
function Surfaces.solid(p: BasePart): boolean
	return p.Name == "FortMass" or (p.CanCollide and p.Name ~= "FortRoom" and p.Name ~= "Mound")
end

-- A clear line from a to b: no solid part on it, sampled every stud (docs/mobility-plan.md section 6, shots).
-- The ends themselves don't count (a shooter stands on its roof). Not the Ground part (it's the floor, not in the way).
local HIDES = 3 -- studs of a pile of bodies that count: the lowest guns fire over the rest
function Surfaces.clear(a: Vector3, b: Vector3): boolean
	if a.Y > skyFrom and b.Y > skyFrom then return true end
	local d = b - a
	local len = d.Magnitude
	local g = Surfaces.list[1]
	local floor = (if g then g.cf.Y else 0) + 0.1
	local hills = g and g.heights
	local solids = solidsOf[Surfaces.list]
	-- The ground is nowhere higher than the highest of the four samples round it: over that, there's no need to work it out.
	local quick = hills and g.square and not g.detail and not Surfaces.drillOrigin
	local ci, cj, top = -1, -1, 0
	for t = 0.5, len - 0.5, 1 do
		local p = a + d * (t / len)
		if p.Y > floor and solidIn(solids, p) then
			return false
		elseif hills or mounded then
			if quick and not (mounded and p.X > x0 and p.X < x1 and p.Z > z0 and p.Z < z1) then
				local i = math.clamp((p.X - g.x0) / g.cu - 0.5, 0, g.nu - 1) // 1
				local j = math.clamp((p.Z - g.z0) / g.cv - 0.5, 0, g.nv - 1) // 1
				if i ~= ci or j ~= cj then
					ci, cj = i, j
					local k, right, down = (j * g.nu + i) * 4, if i < g.nu - 1 then 4 else 0, if j < g.nv - 1 then g.nu * 4 else 0
					top = g.cf.Y + math.max(buffer.readf32(hills, k), buffer.readf32(hills, k + right), buffer.readf32(hills, k + down), buffer.readf32(hills, k + down + right))
				end
				if p.Y > top - 0.99 then
					continue
				end
			end
			local y = bare(p.X, p.Z)
			if p.Y < y + math.min((mound(p.X, p.Z, y)), HIDES) - 1 then
				return false -- (a stud of a hill, or of a pile of bodies, doesn't count: two bugs either side of a rise still see each other)
			end
		end
	end
	return true
end

-- The highest roof under world point (x, y, z), at or below it: the roof, its u, v there and its world height.
-- nil if there's none (the ground is under it). For a falling bug's landing (section 2).
function Surfaces.below(x: number, y: number, z: number)
	local list = Surfaces.list
	local grid = roofsOf[list]
	if not grid then
		grid = {}
		for _, s in list do
			if s.kind == Surfaces.ROOF then
				local c = s.cf:PointToWorldSpace(Vector3.new(s.w / 2, 0, s.d / 2))
				local e = extents(s.cf, Vector3.new(s.w, 0, s.d))
				for bx = (c.X - e.X) // BUCKET, (c.X + e.X) // BUCKET do
					for bz = (c.Z - e.Z) // BUCKET, (c.Z + e.Z) // BUCKET do
						local k = bx * 65536 + bz
						grid[k] = grid[k] or {}
						table.insert(grid[k], s)
					end
				end
			end
		end
		roofsOf[list] = grid
	end
	local best, bu, bv, by = nil, 0, 0, -math.huge
	for _, s in grid[(x // BUCKET) * 65536 + z // BUCKET] or {} do
		local l = s.cf:PointToObjectSpace(Vector3.new(x, y, z))
		local dl = s.cf:VectorToObjectSpace(-Vector3.yAxis) -- straight down, in its own space
		local t = l.Y / -dl.Y -- studs down to its plane
		if t >= -0.5 then
			local u, v = l.X + dl.X * t, l.Z + dl.Z * t
			if u >= 0 and v >= 0 and u <= s.w and v <= s.d and Surfaces.at(s, u, v) == 0 and y - t > by then
				best, bu, bv, by = s, u, v, y - t
			end
		end
	end
	return best, bu, bv, by
end

-- The surface world point p lies on, its normal within 25 degrees of n: the surface and p's u, v on it. nil if none
-- (or it's the ground). A hero finds its surface this way, from a ray along its own down (section 9).
function Surfaces.find(p: Vector3, n: Vector3)
	local faces = facesOf[Surfaces.list]
	for _, t in (faces and faces[key(p.X // BUCKET, p.Y // BUCKET, p.Z // BUCKET)]) or {} do
		if t.cf.UpVector:Dot(n) > 0.9 then
			local l = t.cf:PointToObjectSpace(p)
			if math.abs(l.Y) < 0.6 and l.X >= -TOL and l.Z >= -TOL and l.X <= t.w + TOL and l.Z <= t.d + TOL then
				return t, math.clamp(l.X, 0, t.w), math.clamp(l.Z, 0, t.d)
			end
		end
	end
	return nil, 0, 0
end

-- Whether bugs on surfaces a and b (0 the ground) can reach each other in melee: the same surface, or two linked
-- across an edge (a bug on a roof hits one climbing over its edge). Section 6.
function Surfaces.touching(a: number, b: number): boolean
	local list = Surfaces.list
	a, b = if a == 0 and list[1] then 1 else a, if b == 0 and list[1] then 1 else b
	if a == b or not list[a] or not list[b] then
		return true
	end
	local function adj(s)
		if not s.adj then
			s.adj = {}
			for _, l in s.links do
				s.adj[l[5]] = true
			end
		end
		return s.adj
	end
	return adj(list[a])[b] == true or adj(list[b])[a] == true
end

-- (u, v) on surface s, carried over its edge when it's past one (section 5: a rank wraps round a roof's edge):
-- onto the surface linked there, as far in as it was past. Returns the surface id (0 the ground: world x, z) and u, v.
-- Past an edge to nowhere, or onto a wire, it's held at the edge. At most two edges are crossed.
function Surfaces.wrap(s, u: number, v: number, depth: number?): (number, number, number)
	if u >= 0 and v >= 0 and u <= s.w and v <= s.d then
		return s.id, u, v
	end
	local eu, ev = math.clamp(u, 0, s.w), math.clamp(v, 0, s.d)
	local over = math.sqrt((u - eu) ^ 2 + (v - ev) ^ 2)
	local c = Surfaces.linksNear(s, eu, ev, 1)[1]
	local t = c and Surfaces.list[c[1][5]]
	if not t or t.kind == Surfaces.WIRE or (depth or 0) >= 2 then
		return s.id, eu, ev
	end
	local p = s.cf:PointToWorldSpace(Vector3.new(c[3], 0, c[4]))
	if t.kind == Surfaces.GROUND then -- off a wall's foot: out along the ground, away from the wall
		local out = s.cf.UpVector * Vector3.new(1, 0, 1)
		out = if out.Magnitude > 0.1 then out.Unit else Vector3.zero
		return 0, p.X + out.X * over, p.Z + out.Z * over
	end
	local l = t.cf:PointToObjectSpace(p)
	-- in from whichever of t's edges p lies on
	local du, dv = 1, 0
	local best = l.X
	if t.w - l.X < best then
		du, dv, best = -1, 0, t.w - l.X
	end
	if l.Z < best then
		du, dv, best = 0, 1, l.Z
	end
	if t.d - l.Z < best then
		du, dv = 0, -1
	end
	return Surfaces.wrap(t, l.X + du * over, l.Z + dv * over, (depth or 0) + 1)
end

-- Where a block's rank-th member stands (section 5), its front-rank centre (cx, cz) on surface id (0 the ground: world
-- x, z) facing (fx, fz) along it: files across from the front rank back, or on a wire single file, each `spacing`
-- behind the one before. Ranks past an edge wrap over it. Returns the surface id (0 the ground) and u, v (world x, z
-- on the ground). The server (Bugs.spot) and every client (BugView) place members by this, so they agree.
function Surfaces.place(id: number, cx: number, cz: number, fx: number, fz: number, rank: number, files: number, spacing: number): (number, number, number)
	local s = if id ~= 0 then Surfaces.list[id] else nil
	local right, back
	if s and s.kind == Surfaces.WIRE then
		right, back = 0, (rank - 1) * spacing
	else
		right, back = ((rank - 1) % files - (files - 1) / 2) * spacing, (rank - 1) // files * spacing
	end
	local u, v = cx - fz * right - fx * back, cz + fx * right - fz * back
	if not s or s.kind == Surfaces.GROUND then
		return 0, Surfaces.open(u, v)
	end
	local w, wu, wv = Surfaces.wrap(s, u, v)
	if w == 0 then
		return 0, Surfaces.open(wu, wv)
	end
	return w, wu, wv
end

local OPEN_RINGS = 8 -- ground cells (4 studs) Surfaces.open looks out
local TALL = 4 -- studs: a solid this high over a ground cell shuts it (Nav's CLIMB: lower ones are walked over)
-- Whether ground cell (i, j) is under a home (or too steep): a covered cell whose cover stands over TALL.
local function shut(g, i: number, j: number): boolean
	local idx = j * g.nu + i
	local c = buffer.readu8(g.cells, idx)
	if c ~= 1 then
		return c == 2
	end
	-- the map is fixed once made: remember each covered cell's answer (0 unknown, 1 open, 2 shut)
	local memo = g.shutMemo
	if not memo then
		memo = buffer.create(g.nu * g.nv)
		g.shutMemo = memo
	end
	local m = buffer.readu8(memo, idx)
	if m == 0 then
		m = if Surfaces.solidAt(g.cf:PointToWorldSpace(Vector3.new((i + 0.5) * g.cu, Surfaces.height(g, (i + 0.5) * g.cu, (j + 0.5) * g.cv) + TALL, (j + 0.5) * g.cv))) then 2 else 1
		buffer.writeu8(memo, idx, m)
	end
	return m == 2
end
-- World (x, z) on the ground, moved out of any home standing there: the nearest point of the nearest open ground
-- cell. A block's rank laid over a home stands its members along the home's side instead of inside it.
function Surfaces.open(x: number, z: number): (number, number)
	local g = Surfaces.list[1]
	if not g or g.kind ~= Surfaces.GROUND then
		return x, z
	end
	local lu, lv = groundUV(g, x, z)
	local gi, gj = math.clamp(lu // g.cu, 0, g.nu - 1), math.clamp(lv // g.cv, 0, g.nv - 1)
	if buffer.readu8(g.cells, gj * g.nu + gi) == 0 or not shut(g, gi, gj) then
		return x, z
	end
	for r = 1, OPEN_RINGS do
		local bu, bv, bestD = nil, nil, math.huge
		for j = gj - r, gj + r do
			for i = gi - r, gi + r do
				if math.max(math.abs(i - gi), math.abs(j - gj)) == r and i >= 0 and j >= 0 and i < g.nu and j < g.nv
					and not shut(g, i, j) then
					-- the point of that cell nearest (x, z), half a stud in from its sides
					local pu = math.clamp(lu, i * g.cu + 0.5, (i + 1) * g.cu - 0.5)
					local pv = math.clamp(lv, j * g.cv + 0.5, (j + 1) * g.cv - 0.5)
					local d = (pu - lu) ^ 2 + (pv - lv) ^ 2
					if d < bestD then
						bu, bv, bestD = pu, pv, d
					end
				end
			end
		end
		if bu then
			local p = g.cf:PointToWorldSpace(Vector3.new(bu, 0, bv))
			return p.X, p.Z
		end
	end
	return x, z
end

-- A number both sides work out from the same map, to check the server and a client made the same surfaces.
function Surfaces.sum(): number
	local h = #Surfaces.list
	for _, s in Surfaces.list do
		local covered = 0
		for i = 0, s.nu * s.nv - 1 do
			covered += buffer.readu8(s.cells, i)
		end
		h = (h * 31 + s.kind * 7 + math.round(s.w * 100) + math.round(s.d * 100) * 3 + covered + #s.links * 11) % 2147483647
	end
	return h
end

-- Terrain's world height at (x, z), or nil for no Terrain there; nil when the place has no Terrain at all.
local function terrainSample(): ((number, number) -> number?)?
	if workspace.Terrain:CountCells() == 0 then
		return nil
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { workspace.Terrain }
	return function(x, z)
		local hit = workspace:Raycast(Vector3.new(x, 2000, z), Vector3.new(0, -4000, 0), params)
		return hit and hit.Position.Y
	end
end

local BOX = 60 -- bytes a box: 12 f32 of CFrame, 3 of size

-- Makes the surfaces from a packed box list (Surfaces.pack): the server's own, or the copy a client got from it.
-- Clients can't read the parts themselves: Roblox sends turned parts' rotations rounded, so links near the
-- tolerance come out differently. heights: the ground's, so neither has to read them off the Terrain: the map's Hills (its
-- value, a few KB), or the server's sampled ones (Surfaces.list[1].heights, for a client). Returns surfaces, links, ms.
function Surfaces.fromPacked(b: buffer, heights: (buffer | string)?, work): (number, number, number)
	local t0 = os.clock()
	local flags, n = buffer.readu8(b, 0), buffer.readu32(b, 1)
	local boxes = {}
	for i = 0, n - 1 do
		local f = {}
		for k = 1, 15 do
			f[k] = buffer.readf32(b, 5 + i * BOX + (k - 1) * 4)
		end
		table.insert(boxes, { cf = CFrame.new(table.unpack(f, 1, 12)), size = Vector3.new(f[13], f[14], f[15]) })
	end
	local ground = if bit32.btest(flags, 1) then table.remove(boxes, 1) else nil
	-- 1,365,760 ground cells on Cinderveil. Solid structures retain their own resolution.
	if ground and bit32.btest(flags, 8) then ground.cell = 12 end
	local sample: any = heights
	if typeof(heights) == "string" then
		local top = (ground.cf * CFrame.new(0, ground.size.Y / 2, 0)).Position
		local read = Hills.read(heights, top)
		if bit32.btest(flags, 8) then
			local cell, nx, nz = heights:match("^(%d+) (%d+) (%d+) ")
			local hx = (tonumber(nx)-1)*tonumber(cell)/2
			local hz = (tonumber(nz)-1)*tonumber(cell)/2
			sample = function(x,z) return if math.abs(x-top.X)>hx or math.abs(z-top.Z)>hz then top.Y else read(x,z) end
		elseif bit32.btest(flags, 4) then
			sample = function(x,z) return if math.abs(x-top.X) > ground.size.X/(2*clashWidth) then top.Y else read(x,z) end
		else sample = read end
	end
	local nw = buffer.readu32(b, 5 + n * BOX) -- then the wires and poles, after the solid boxes
	local wires = {}
	for i = 0, nw - 1 do
		local f = {}
		for k = 1, 15 do
			f[k] = buffer.readf32(b, 9 + (n + i) * BOX + (k - 1) * 4)
		end
		table.insert(wires, { cf = CFrame.new(table.unpack(f, 1, 12)), size = Vector3.new(f[13], f[14], f[15]) })
	end
	local links = Surfaces.build(boxes, ground, bit32.btest(flags, 2), sample or terrainSample(), wires,work)
	return #Surfaces.list, links, (os.clock() - t0) * 1000
end

-- Every solid part of the map (not the Ground, stash or spawn), packed for Surfaces.fromPacked: a u8 of flags
-- (1: ground first, 2: physical ground, 4: extended, 8: grand Clash), a u32 count, the boxes, then a u32 count and the boxes of
-- the wires and poles (they aren't solids: a wire comes out of its pole's top, not its side).
function Surfaces.pack(map: Instance): buffer
	local groundPart = map:FindFirstChild("Ground") :: BasePart?
	local boxes, wires = {}, {}
	local minX, minZ, maxX, maxZ = math.huge, math.huge, -math.huge, -math.huge
	for _, p in map:GetDescendants() do
		if p:IsA("BasePart") then
			local e = extents(p.CFrame, p.Size)
			minX, maxX = math.min(minX, p.Position.X - e.X), math.max(maxX, p.Position.X + e.X)
			minZ, maxZ = math.min(minZ, p.Position.Z - e.Z), math.max(maxZ, p.Position.Z + e.Z)
			-- Loose parts move under physics, so only grounded ones are terrain.
			if (p.Name == "Wire" or p.Name == "Pole") and p.Anchored then
				table.insert(wires, { cf = p.CFrame, size = p.Size })
			elseif Surfaces.solid(p) and p:IsGrounded() and p ~= groundPart and p.Name ~= "FoodStash" and p.Name ~= "HeroSpawn" and p.Name ~= "GroundExtension" then
				table.insert(boxes, { cf = p.CFrame, size = p.Size })
			end
		end
	end
	local flags = 0
	if groundPart then
		local wide = map:FindFirstChild("ClashGround") ~= nil
		local size = groundPart.Size * Vector3.new(if wide then clashWidth else 1, 1, 1)
		local grand = wide and map:GetAttribute("DistrictId") == "cinderveil"
		if grand then size = Vector3.new(map:GetAttribute("BattleWidth"),size.Y,map:GetAttribute("BattleDepth")) end
		table.insert(boxes, 1, { cf = groundPart.CFrame, size = size })
		flags = (if map:FindFirstChild("Hills") then 1 else 3) + (if wide then 4 else 0) -- with hills it's only their size (Hills.luau)
		if grand then flags += 8 end
	elseif workspace.Terrain:CountCells() > 0 and minX < math.huge then -- Terrain and no Ground part: a flat ground at y = 0 over the map, heights from Terrain
		table.insert(boxes, 1, { cf = CFrame.new((minX + maxX) / 2, -0.5, (minZ + maxZ) / 2), size = Vector3.new(maxX - minX, 1, maxZ - minZ) })
		flags = 1
	end
	local b = buffer.create(9 + (#boxes + #wires) * BOX)
	buffer.writeu8(b, 0, flags)
	buffer.writeu32(b, 1, #boxes)
	buffer.writeu32(b, 5 + #boxes * BOX, #wires)
	local function put(at: number, box)
		local f = { box.cf:GetComponents() }
		f[13], f[14], f[15] = box.size.X, box.size.Y, box.size.Z
		for k = 1, 15 do
			buffer.writef32(b, at + (k - 1) * 4, f[k])
		end
	end
	for i, box in boxes do
		put(5 + (i - 1) * BOX, box)
	end
	for i, box in wires do
		put(9 + (#boxes + i - 1) * BOX, box)
	end
	return b
end

-- Self-check: a 40 by 40 ground, an 8-stud home on it and a 4-stud home stacked on that.
do
	local g = { cf = CFrame.new(0, -0.5, 0), size = Vector3.new(40, 1, 40) }
	local low = { cf = CFrame.new(0, 4, 0), size = Vector3.new(8, 8, 8) }
	local high = { cf = CFrame.new(0, 10, 0), size = Vector3.new(4, 4, 4) }
	local record={record=true}
	Surfaces.build({ low, high }, g, true, nil,nil,record)
	local reference=Surfaces.list
	assert(record.packed,"surface edge encoding")
	Surfaces.build({low,high},g,true,nil,nil,{replay=record.packed})
	for i,s in reference do
		local links=Surfaces.list[i].links
		assert(#links==#s.links,"surface edge count")
		for j,l in s.links do
			for k=1,5 do assert(l[k]==links[j][k],"surface edge replay") end
		end
	end
	local list = Surfaces.list
	local kinds = {}
	for _, s in list do
		kinds[s.kind] = (kinds[s.kind] or 0) + 1
	end
	assert(#list == 11 and kinds[Surfaces.GROUND] == 1 and kinds[Surfaces.ROOF] == 2 and kinds[Surfaces.WALL] == 8, "both bottoms are covered, leaving 11 faces")
	local ground, lowTop = list[1], nil
	for _, s in list do
		if s.kind == Surfaces.ROOF and s.w == 8 then
			lowTop = s
		end
	end
	assert(lowTop and (lowTop.cf:PointToWorldSpace(Vector3.new(4, 0, 4)) - Vector3.new(0, 8, 0)).Magnitude < 0.01, "the roof sits on its home")
	assert(Surfaces.at(ground, 20, 20) == 1 and Surfaces.at(ground, 2, 2) == 0, "the ground under the home is covered")
	assert(lowTop and Surfaces.at(lowTop, 4, 4) == 1 and Surfaces.at(lowTop, 0.5, 0.5) == 0, "the roof under the stacked home is covered")
	local wallToGround, roofToWall, seams = false, false, 0
	for _, s in list do
		for _, l in s.links do
			local t = list[l[5]]
			if s.kind == Surfaces.WALL and t.kind == Surfaces.GROUND then
				wallToGround = true
			elseif s == lowTop and t.kind == Surfaces.WALL then
				roofToWall = true
			end
			if s == ground then
				seams += 1
			end
		end
	end
	assert(wallToGround and roofToWall, "walls link down to the ground, and the roof's edges round onto the walls")
	assert(seams == 4, "the ground links back up the four walls of the home standing on it")
	assert((Surfaces.frame(0, 3, 4, 1).Position - Vector3.new(3, 1, 4)).Magnitude < 0.01 and Surfaces.isGround(1), "on the ground x, z are world x, z")
	local ox, oz = Surfaces.open(1, 1)
	assert(math.abs(ox - 4.5) < 0.01 and math.abs(oz - 1) < 0.01, ("open: out of the home by its nearest side (%.2f, %.2f)"):format(ox, oz))
	assert(select(2, Surfaces.open(10, 3)) == 3 and select(2, Surfaces.place(0, 0, 0, 0, 1, 1, 1, 0)) ~= 0, "open: open ground stays, a rank on the home doesn't")
	local onRoof = Surfaces.frame(lowTop.id, 4, 4, 1)
	assert((onRoof.Position - Vector3.new(0, 9, 0)).Magnitude < 0.01 and onRoof.UpVector:Dot(Vector3.yAxis) > 0.999, "on a roof: its u, v, and up off it")
	local top = select(4, Surfaces.below(0, 20, 0))
	local side, _, _, sideY = Surfaces.below(3, 20, 3)
	assert(math.abs(top - 12) < 0.01 and side == lowTop and math.abs(sideY - 8) < 0.01 and Surfaces.below(10, 20, 10) == nil, "below: the highest open roof under a point")
	assert(not Surfaces.clear(Vector3.new(-10, 4, 0), Vector3.new(10, 4, 0)) and Surfaces.clear(Vector3.new(-10, 20, 0), Vector3.new(10, 20, 0)), "clear: no line through a home")
	local ws, wu, wv = Surfaces.place(lowTop.id, 4, 1, 0, 1, 2, 1, 3) -- 3 behind the front, 2 past the roof's edge
	assert(list[ws].kind == Surfaces.WALL and math.abs(Surfaces.frame(ws, wu, wv, 0).Y - 6) < 0.01, "a rank past a roof's edge wraps down its wall")
	assert(Surfaces.touching(lowTop.id, ws) and Surfaces.touching(0, ws) and not Surfaces.touching(0, lowTop.id), "touching: linked surfaces only")
	local wall = Surfaces.find(Vector3.new(-4, 4, 0), Vector3.new(-1, 0, 0))
	assert(wall and wall.kind == Surfaces.WALL, "find: the wall a point is on")
	-- A tower built on it gets ids after the map's own, links to the ground and is solid; trimmed, all is as before.
	local sum = Surfaces.sum()
	local from = Surfaces.add({ { cf = CFrame.new(14, 4, 0), size = Vector3.new(6, 8, 6) } })
	assert(from == 12 and #Surfaces.list == 16 and Surfaces.list[16].id == 16, "add: a roof and four walls after the map's own")
	assert(Surfaces.solidAt(Vector3.new(14, 4, 0)) and Surfaces.open(14, 0) ~= 14, "add: the tower is solid, and the ground under it shut")
	assert(select(4, Surfaces.below(14, 20, 0)) == 8 and Surfaces.touching(0, 13), "add: its roof can be landed on, its walls climbed")
	Surfaces.trim()
	assert(Surfaces.sum() == sum and not Surfaces.solidAt(Vector3.new(14, 4, 0)) and Surfaces.open(14, 0) == 14, "trim: the map as it was")
	-- A wire from inside the home (as ClumpTool makes them) out through its roof to the top of a 10-stud pole.
	local from, to = Vector3.new(0, 7.7, 0), Vector3.new(16, 10, 0)
	Surfaces.build({ low }, g, true, nil, {
		{ cf = CFrame.lookAt((from + to) / 2, to), size = Vector3.new(0.2, 0.2, (to - from).Magnitude) },
		{ cf = CFrame.new(16, 5, 0), size = Vector3.new(0.6, 10, 0.6) },
	})
	local wire, pole, roof = nil, nil, nil
	for _, s in Surfaces.list do
		if s.kind == Surfaces.WIRE then
			if s.cf.RightVector.Y > 0.9 then
				pole = s
			else
				wire = s
			end
		elseif s.kind == Surfaces.ROOF then
			roof = s
		end
	end
	assert(wire and pole and roof, "a wire and its pole make two wire surfaces")
	assert(wire.cf.Position.X > 1.9 and wire.cf.Position.X < 2.3 and math.abs(wire.cf.Y - 8) < 0.01, "the wire starts where it comes out of the roof")
	local function linksTo(s, t)
		for _, l in s.links do
			if l[5] == t.id then
				return true
			end
		end
		return false
	end
	assert(linksTo(wire, roof) and linksTo(roof, wire), "the wire's end and the roof link both ways")
	assert(linksTo(wire, pole) and linksTo(pole, wire), "the wire's far end and the pole's top link both ways")
	assert(linksTo(pole, Surfaces.list[1]) and linksTo(Surfaces.list[1], pole), "the pole's foot and the ground link both ways")
	assert(#wire.links == 2 and #pole.links == 2, "wires link only at their ends")
	-- On a slope, turned or not: the same ground and the same spot, quick way or not.
	for _, turn in { CFrame.identity, CFrame.Angles(0, 0.5, 0) } do
		Surfaces.build({}, { cf = CFrame.new(3, -0.5, -2) * turn, size = Vector3.new(40, 1, 40) }, false, function(x, z)
			return x * 0.3 + z * 0.1
		end)
		assert(Surfaces.list[1].square == (turn == CFrame.identity), "square: an unturned ground only")
		assert(math.abs(Surfaces.ground(5, 1) - 1.6) < 0.01, "the slope's height")
		assert((Surfaces.stand(0, 5, 1, 2) - Surfaces.frame(0, 5, 1, 2).Position).Magnitude < 1e-3, "stand: where frame stands")
	end
	-- A mound on level ground: its corner's height, half way down its side, level with the ground a square off; and it changes no surface.
	Surfaces.build({}, g, true)
	local sum = Surfaces.sum()
	assert(Surfaces.mounds({ [Surfaces.corner(1, -1)] = 4, [Surfaces.corner(1, 0)] = 2, [Surfaces.corner(-3, 5)] = 1 }) == "-3 5 1;1 -1 42", "mounds: in runs")
	Surfaces.raise("1 -1 2")
	assert(Surfaces.ground(6, -6) == 1 and Surfaces.ground(3, -6) == 0.5 and Surfaces.ground(0, -6) == 0 and Surfaces.ground(6, -12) == 0, "raise: a mound's heights")
	local up = Surfaces.frame(0, 3, -6, 2)
	assert(math.abs(up.UpVector.X + 0.1622) < 1e-3 and (Surfaces.stand(0, 3, -6, 2) - up.Position).Magnitude < 1e-3, "raise: bugs lean as its side does")
	assert(Surfaces.sum() == sum and Surfaces.clear(Vector3.new(0, 1, -6), Vector3.new(19, 1, -6)), "raise: no surface changes, and a low one hides nobody")
	Surfaces.raise("1 -1 6")
	assert(not Surfaces.clear(Vector3.new(0, 1, -6), Vector3.new(24, 1, -6)) and Surfaces.clear(Vector3.new(0, 4, -6), Vector3.new(24, 4, -6)), "raise: a high one stops a shot, not one over it")
	Surfaces.raise("")
	assert(Surfaces.ground(6, -6) == 0, "raise: and gone again")
	Surfaces.list = {}
	assert(Surfaces.frame(0, 1, 2, 3) == CFrame.new(1, 3, 2), "no surfaces: the flat world")
end

return Surfaces
