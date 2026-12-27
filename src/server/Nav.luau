--!native
--!optimize 2
-- Where bugs can walk: a grid of CELL-stud cells over the battle map, built once when the map loads (Nav.fromMap).
-- A cell is blocked when a solid part stands on it more than CLIMB studs tall (homes in clumps; low ruins are walked
-- over), so clumps become walls and the gaps between them chokepoints. Everything else stays 2D and cheap:
--   - a bug never steps from an open cell into a blocked one (Bugs.step slides it along the wall),
--   - a block's centre walks straight while its way is clear and follows an A* path round the walls when it isn't
--     (Nav.along, cached until its goal moves to another cell; A* work is capped per tick),
--   - loose bugs on their way to the stash follow one distance field to it, worked out once (Nav.toStash).
-- Off the grid (the Proving Grounds, far out) everything is open.
local Hills = require(game:GetService("ReplicatedStorage").Shared.Hills)
local Surfaces = require(game:GetService("ReplicatedStorage").Shared.Surfaces)

local Nav = {}

local CELL = 4
local CLIMB = 4 -- studs above the ground: taller parts block
local OVERHEAD = { Leaf = true, Bloom = true, Lintel = true } -- parts bugs walk under: flowers' (the Map Tools' Nature.luau; only the stem blocks), and over a gate in the perimeter walls
local PAD = 1 -- studs added round each blocking part, so bug centres keep off its walls
local BUDGET = 40000 -- A* cells expanded per tick, over all searches; a search past it gives up and retries later
local RETRY = 2 -- seconds before a block whose search gave up tries again
local FREE_RINGS = 12 -- how far (in cells) Nav.free looks for open ground

local W, H, ox, oz = 0, 0, 0, 0
local grid: buffer? = nil -- u8 per cell: 1 = blocked
local mapGrid: buffer? = nil -- the grid as the map alone has it, kept while structures are built on it (Nav.add)
local field: buffer? = nil -- u16 per cell: steps to the stash (65535 = can't get there)
local stashX, stashZ = 0, 0
local heap, keys = {}, {} -- A* scratch too: its open cells, a binary heap by key (each search keeps its own count, so nothing is cleared)
-- Eight bytes per map cell. Metadata packs a 27-bit generation, a
-- closed bit and the incoming direction (1..8, zero at the start).
local gBuf, metadata
local stamp = 0
local budget = BUDGET
-- Coarse occupancy is conservative: a nonempty tile still uses the exact grid.
-- Removing structures can only leave false positives until the next map build.
local TILE_CELLS = 32
local TILE = CELL * TILE_CELLS
local occupied = {}
local changes = 0 -- goes up whenever the grid changes
local fieldAt = -1 -- `changes` when the stash field was worked out: it only speaks for the grid as it was then

local function cellOf(x: number, z: number): (number, number)
	return (x - ox) // CELL, (z - oz) // CELL
end
local function inside(gx: number, gz: number): boolean
	return gx >= 0 and gz >= 0 and gx < W and gz < H
end
local function blockedCell(gx: number, gz: number): boolean
	return inside(gx, gz) and buffer.readu8(grid :: buffer, gz * W + gx) == 1
end
local function centre(i: number): (number, number)
	return ox + (i % W + 0.5) * CELL, oz + (i // W + 0.5) * CELL
end

-- Summed-area table over conservative tiles. Long orders cost four
-- reads after the first query for this map revision. Any occupied tile
-- in the rectangle sends the formation back to exact pathfinding.
local prefix, prefixRevision, stride = {}, -1, 0
local function clearRectangle(ax,az,bx,bz)
	if not grid then return false end
	if ax>bx then ax,bx=bx,ax end
	if az>bz then az,bz=bz,az end
	local cols,rows = math.ceil(W/TILE_CELLS),math.ceil(H/TILE_CELLS)
	if ax<0 or az<0 or bx>=cols or bz>=rows then return false end
	if prefixRevision~=changes then
		stride=rows+1
		prefix=table.create((cols+1)*stride,0)
		for x=0,cols-1 do
			local col, sum, i = occupied[x],0,x*stride+2
			for z=0,rows-1 do
				if col and col[z] then sum+=1 end
				prefix[i+stride]=prefix[i]+sum
				i+=1
			end
		end
		prefixRevision=changes
	end
	local a,b=ax*stride+1,(bx+1)*stride+1
	return prefix[b+bz+1]-prefix[b+az]==prefix[a+bz+1]-prefix[a+az]
end
function Nav.open(x: number, z: number, tx: number, tz: number): boolean
	local ax, az = (x - ox) // TILE, (z - oz) // TILE
	local bx, bz = (tx - ox) // TILE, (tz - oz) // TILE
	if math.abs(ax - bx) > 1 or math.abs(az - bz) > 1 then return clearRectangle(ax,az,bx,bz) end
	local a, b = occupied[ax], occupied[bx]
	return not ((a and (a[az] or a[bz])) or (b and (b[az] or b[bz])))
end

-- Revision for ground checks cached outside the pathfinder.
function Nav.revision(): number
	return changes
end

-- A dirty fine cell may still contain clear segments. The caller falls
-- back to Nav.open there. One fine cell of padding covers any move
-- up to 40 studs from any point inside the formation's 40-stud cell.
local unsafe, checkedAt = {}, -1
function Nav.shortObstacles()
	if checkedAt ~= changes then
		table.clear(unsafe)
		for gx,column in occupied do
			for gz in column do
				local x,z = ox+gx*TILE,oz+gz*TILE
				for ix=(x-40)//40,(x+TILE+40)//40 do
					for iz=(z-40)//40,(z+TILE+40)//40 do
						unsafe[ix*100003+iz]=true
					end
				end
			end
		end
		checkedAt = changes
	end
	return unsafe
end

function Nav.blocked(x: number, z: number): boolean
	local g = grid
	if not g then
		return false
	end
	local gx, gz = (x - ox) // CELL, (z - oz) // CELL -- (blockedCell written out: this runs thousands of times a tick)
	return gx >= 0 and gz >= 0 and gx < W and gz < H and buffer.readu8(g, gz * W + gx) == 1
end

-- Nothing blocked between the two points: every cell the line touches after the first is open. Walks the cells
-- exactly (a grid DDA), so a line can't clip a wall's corner between samples. Through a corner exactly, both cells
-- beside it must be open.
function Nav.clear(ax: number, az: number, bx: number, bz: number): boolean
	local g, w, h = grid, W, H
	if not g then
		return true
	end
	local gx, gz = cellOf(ax, az)
	local dx, dz = bx - ax, bz - az
	local sx, sz = if dx > 0 then 1 else -1, if dz > 0 then 1 else -1
	local nextX, nextZ, stepX, stepZ = math.huge, math.huge, math.huge, math.huge -- line fraction at the next edge
	if dx ~= 0 then
		nextX = (ox + (gx + (if dx > 0 then 1 else 0)) * CELL - ax) / dx
		stepX = CELL / math.abs(dx)
	end
	if dz ~= 0 then
		nextZ = (oz + (gz + (if dz > 0 then 1 else 0)) * CELL - az) / dz
		stepZ = CELL / math.abs(dz)
	end
	while math.min(nextX, nextZ) < 1 do
		if nextX < nextZ then
			gx += sx
			nextX += stepX
		elseif nextZ < nextX then
			gz += sz
			nextZ += stepZ
		else
			if blockedCell(gx + sx, gz) or blockedCell(gx, gz + sz) then
				return false
			end
			gx, gz = gx + sx, gz + sz
			nextX, nextZ = nextX + stepX, nextZ + stepZ
		end
		if gx >= 0 and gz >= 0 and gx < w and gz < h and buffer.readu8(g, gz * w + gx) == 1 then
			return false
		end
	end
	return true
end

-- The open point nearest (x, z): itself if open, else the nearest open cell's centre within FREE_RINGS.
function Nav.free(x: number, z: number): (number, number)
	if not Nav.blocked(x, z) then
		return x, z
	end
	local gx, gz = cellOf(x, z)
	for r = 1, FREE_RINGS do
		local best, bestD = nil, math.huge
		for dz = -r, r do
			for dx = -r, r do
				if math.max(math.abs(dx), math.abs(dz)) == r and inside(gx + dx, gz + dz) and not blockedCell(gx + dx, gz + dz) then
					local d = dx * dx + dz * dz
					if d < bestD then
						best, bestD = (gz + dz) * W + gx + dx, d
					end
				end
			end
		end
		if best then
			return centre(best)
		end
	end
	return x, z
end

local DIRS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }
-- A step from (gx, gz) by d is allowed: onto an open cell, and diagonally only past two open sides (no corner cutting).
local function canStep(gx: number, gz: number, d): boolean
	local nx, nz = gx + d[1], gz + d[2]
	if not inside(nx, nz) or blockedCell(nx, nz) then
		return false
	end
	return d[1] == 0 or d[2] == 0 or (not blockedCell(gx + d[1], gz) and not blockedCell(gx, gz + d[2]))
end
-- DIRS again for the two searches, which write canStep out (it runs eight times a cell): the straight four come first,
-- and only the diagonals past them look at the cells beside.
local DX, DZ = { 1, -1, 0, 0, 1, 1, -1, -1 }, { 0, 0, 1, -1, 1, -1, 1, -1 }

-- A* from (ax, az) to (bx, bz) over open cells, then pulled straight: waypoints { x1, z1, x2, z2, ... } ending at
-- (bx, bz). nil if either end is off the grid, there's no way, or the tick's budget ran out.
function Nav.path(ax: number, az: number, bx: number, bz: number, checkpoint: (() -> ())?): { number }?
	if not grid then
		return nil
	end
	local sx, sz = cellOf(ax, az)
	local tx, tz = cellOf(bx, bz)
	if not inside(sx, sz) or not inside(tx, tz) or blockedCell(tx, tz) then
		return nil
	end
	local w, h0, cells0 = W, H, grid :: buffer
	local start, goal = sz * w + sx, tz * w + tx
	-- One end can walk to the stash and the other can't: they're walled off from each other, so there's no way. (Not
	-- from inside a wall, which a path may step out of.) Searching for it would spend the whole tick's budget.
	if field and fieldAt == changes and buffer.readu8(cells0, start) == 0
		and (buffer.readu16(field, start * 2) == 65535) ~= (buffer.readu16(field, goal * 2) == 65535) then
		return nil
	end
	if budget <= 0 and start ~= goal then
		return nil -- the tick's budget is spent
	end
	stamp += 1
	if stamp >= 134217728 then
		buffer.fill(metadata,0,0)
		stamp=1
	end
	local generation, gBuf, metadata = stamp*32, gBuf, metadata
	local heap, keys, size = heap, keys, 1
	heap[1], keys[1] = start, 0
	local function h(gx, gz)
		local dx, dz = math.abs(gx - tx), math.abs(gz - tz)
		return (math.max(dx, dz) + 0.4142 * math.min(dx, dz)) * 1.001 -- octile; a hair over, so ties go toward the goal
	end
	local function push(i, key)
		size += 1
		local n = size
		while n > 1 do
			local p = n // 2
			if keys[p] <= key then
				break
			end
			heap[n], keys[n] = heap[p], keys[p]
			n = p
		end
		heap[n], keys[n] = i, key
	end
	local function pop(): number
		local top, last, key = heap[1], heap[size], keys[size]
		size -= 1
		local i = 1
		while true do
			local m = i * 2
			if m > size then
				break
			end
			if m < size and keys[m + 1] < keys[m] then
				m += 1
			end
			if keys[m] >= key then
				break
			end
			heap[i], keys[i] = heap[m], keys[m]
			i = m
		end
		heap[i], keys[i] = last, key
		return top
	end
	buffer.writef32(gBuf, start * 4, 0)
	buffer.writeu32(metadata, start * 4, generation)
	local found = false
	local remaining = BUDGET
	while size > 0 do
		local cur = pop()
		if cur == goal then
			found = true
			break
		end
		local state = buffer.readu32(metadata,cur*4)
		if bit32.band(state,16)==0 then
			buffer.writeu32(metadata,cur*4,state+16)
			budget -= 1
			if checkpoint then
				remaining -= 1
				if remaining < 0 then return nil end
				if remaining%128==0 and budget>0 then checkpoint() end
			end
			if budget < 0 then
				return nil
			end
			local gx, gz = cur % w, cur // w
			local g = buffer.readf32(gBuf, cur * 4)
			for j = 1, 8 do
				local dx, dz = DX[j], DZ[j]
				local nx, nz = gx + dx, gz + dz
				local n = cur + dz * w + dx
				if nx >= 0 and nz >= 0 and nx < w and nz < h0 and buffer.readu8(cells0, n) == 0
					and (j <= 4 or (buffer.readu8(cells0, cur + dx) == 0 and buffer.readu8(cells0, cur + dz * w) == 0)) then
					local ng = g + (if j > 4 then 1.4142 else 1)
					local old = buffer.readu32(metadata,n*4)
					local fresh = bit32.band(old,0xffffffe0) ~= generation
					if fresh or ng < buffer.readf32(gBuf, n * 4) then
						buffer.writeu32(metadata,n*4,generation+j+(if fresh then 0 else bit32.band(old,16)))
						buffer.writef32(gBuf, n * 4, ng)
						push(n, ng + h(nx, nz))
					end
				end
			end
		end
	end
	if not found then
		return nil
	end
	local cells = {}
	local i = goal
	while i ~= -1 do
		table.insert(cells, i)
		local j = bit32.band(buffer.readu32(metadata,i*4),15)
		if j==0 then break end
		i -= DZ[j]*w+DX[j]
	end
	-- Pull it straight: from each corner, on to the furthest cell in a row still in clear sight.
	local pts = {}
	local cx, cz = ax, az
	local k = #cells - 1 -- cells[#cells] is the start
	while k >= 1 do
		local j = k
		while j > 1 do
			if checkpoint and j%32==0 then checkpoint() end
			local nx, nz = centre(cells[j - 1])
			if not Nav.clear(cx, cz, nx, nz) then
				break
			end
			j -= 1
		end
		if j == 1 then
			if not Nav.clear(cx, cz, bx, bz) then -- the goal's own cell is in sight, but not the exact spot in it
				cx, cz = centre(cells[1])
				table.insert(pts, cx)
				table.insert(pts, cz)
			end
			break
		end
		cx, cz = centre(cells[j])
		table.insert(pts, cx)
		table.insert(pts, cz)
		k = j - 1
	end
	table.insert(pts, bx)
	table.insert(pts, bz)
	return pts
end

-- Ground formations wait at the last safe position while blocked. A single FIFO
-- entry per mover tracks its latest request. Resume only if no other
-- search has overwritten the shared heap or visited-cell buffers.
local pending = {}
local head, tail = 1, 0
local SEARCH_SLICE = 0.002
local active, activeStamp, deadline
local function yieldSearch()
	if os.clock() >= deadline then coroutine.yield() end
end

function Nav.processPending()
	if head > tail or budget <= 0 then return end
	local started = os.clock()
	deadline = started + SEARCH_SLICE
	while head <= tail and budget > 0 do
		local c = pending[head]
		local k = c.waiting
		if k and not k.gone and k.nav == c and c.version == changes and grid
			and k.cx == c.x and k.cz == c.z and k.tx == c.orderX and k.tz == c.orderZ then
			local available = budget
			if not active or activeStamp~=stamp or active.request~=c.request then
				active={thread=coroutine.create(Nav.path),request=c.request}
			end
			local ok,pts=coroutine.resume(active.thread,c.x,c.z,c.tx,c.tz,yieldSearch)
			if not ok then error(pts) end
			if coroutine.status(active.thread)~="dead" then
				activeStamp=stamp
				break
			end
			c.pts = pts
			if not c.pts then
				if budget <= 0 and available < BUDGET then
					c.key = nil -- exhausted the tick budget: retry with a fresh allowance
				else
					c.failed = os.clock()
				end
			end
		elseif k then
			c.key = nil
		end
		active=nil
		c.waiting,c.queued=nil,nil
		pending[head]=nil
		head+=1
		if os.clock() - started >= SEARCH_SLICE then break end
	end
	if head > tail then
		head, tail = 1, 0
	end
	if _G.profAdd then _G.profAdd("Nav.searchSlice", os.clock() - started) end
end

-- Moves (x, z) up to `dist` toward (tx, tz), round walls when the straight way is blocked. `c` is the mover's own
-- table: it keeps the path while the goal stays in the same cell.
function Nav.along(c, x: number, z: number, tx: number, tz: number, dist: number, block: any?): (number, number)
	if grid then
		local gx, gz = cellOf(tx, tz)
		local key = gz * W + gx
		-- A target that has only crept a few cells (a bug or hero walking) keeps the old path: its last leg heads
		-- straight for the live target anyway. Re-pathing every cell it crossed was most of the server's A* time.
		local moved = c.version ~= changes or (c.key ~= key and not (c.pts and math.abs(gx - c.gx) <= 3 and math.abs(gz - c.gz) <= 3))
		if c.waiting and (not block or c.tx ~= tx or c.tz ~= tz or c.x ~= x or c.z ~= z) then
			moved = true
		end
		if moved or (c.failed and os.clock() - c.failed > RETRY) then
			c.version, c.waiting = changes, nil
			c.key, c.gx, c.gz, c.i, c.failed = key, gx, gz, 1, nil
			c.pts = nil
			if not Nav.clear(x, z, tx, tz) then
				if block then
					c.orderX, c.orderZ = block.tx, block.tz
					c.x, c.z, c.tx, c.tz, c.waiting = x, z, tx, tz, block
					c.request=(c.request or 0)+1
					if not c.queued then
						tail += 1
						pending[tail], c.queued = c, true
					end
					return x, z
				end
				c.pts = Nav.path(x, z, tx, tz)
				if not c.pts then
					c.failed = os.clock() -- straight on, sliding along the wall, until it tries again
				end
			end
		end
	end
	if block and (c.waiting or c.failed) then return x, z end
	local pts = c.pts
	while dist > 0 do
		local wx, wz = tx, tz
		local last = not pts or c.i * 2 >= #pts
		if not last then
			wx, wz = pts[c.i * 2 - 1], pts[c.i * 2]
		end
		local dx, dz = wx - x, wz - z
		local d = math.sqrt(dx * dx + dz * dz)
		if d > dist then
			return x + dx / d * dist, z + dz / d * dist
		end
		x, z, dist = wx, wz, dist - d
		if last then
			break
		end
		c.i += 1
	end
	return x, z
end

-- The point to walk straight at from (x, z) on the way to (tx, tz): the next corner of the way round, or (tx, tz)
-- itself once it's in sight (or there's no way). `c` as in Nav.along.
function Nav.corner(c, x: number, z: number, tx: number, tz: number): (number, number)
	Nav.along(c, x, z, tx, tz, 0) -- finds the path, or keeps it
	local pts = c.pts
	while pts and c.i * 2 < #pts do
		local wx, wz = pts[c.i * 2 - 1], pts[c.i * 2]
		if (wx - x) ^ 2 + (wz - z) ^ 2 >= 4 then
			return wx, wz
		end
		c.i += 1
	end
	return tx, tz
end

-- Where a loose bug b heading for the stash should walk now: the stash itself while it can see it (rechecked every
-- RETRY seconds per bug), else the next cell down the distance field.
function Nav.toStash(b, stash: Vector3): Vector3
	if not field then
		return stash
	end
	local now = os.clock()
	if not b.navAt or now - b.navAt > RETRY then
		b.navAt = if b.navAt then now else now - math.random() * RETRY -- staggered, so bugs don't all check at once
		b.navClear = Nav.clear(b.x, b.z, stash.X, stash.Z)
	end
	local gx, gz = cellOf(b.x, b.z)
	if b.navClear or not inside(gx, gz) then
		return stash
	end
	-- The way on is the same from anywhere in its cell: looked up once a cell, not every tick.
	local cell = gz * W + gx
	if b.navCell == cell and b.navField == field and b.navGrid == changes then
		return b.navTo
	end
	local best, bestD = nil, buffer.readu16(field, cell * 2)
	for _, d in DIRS do
		if canStep(gx, gz, d) then
			local n = (gz + d[2]) * W + gx + d[1]
			local nd = buffer.readu16(field, n * 2)
			if nd < bestD then
				best, bestD = n, nd
			end
		end
	end
	if not best then
		return stash
	end
	local x, z = centre(best)
	b.navCell, b.navField, b.navGrid, b.navTo = cell, field, changes, Vector3.new(x, 0, z)
	return b.navTo
end

-- Studs from (x, z) to the stash along the ground, by its distance field; math.huge where it can't get there.
-- shortcut: a diagonal step counts as one cell, so this runs up to 30% short on diagonals; Routes compares against it.
function Nav.stashDistance(x: number, z: number): number
	if not field then
		return math.huge
	end
	local gx, gz = cellOf(x, z)
	if not inside(gx, gz) then
		return math.huge
	end
	local n = buffer.readu16(field, (gz * W + gx) * 2)
	return if n == 65535 then math.huge else n * CELL
end

-- Forgets the map (for self-checks that build a small one).
function Nav.reset()
	active=nil
	changes += 1
	for _, c in pending do
		c.queued, c.waiting, c.key = nil, nil, nil
	end
	table.clear(occupied)
	table.clear(pending)
	head, tail = 1, 0
	grid, mapGrid, field, Nav.ready = nil, nil, nil, false
	gBuf, metadata = nil, nil
end

-- Refills the A* budget; Bugs.step calls it each tick.
function Nav.tick()
	budget = BUDGET
end

-- Marks the cells the boxes stand on as blocked in g.
local function mark(g: buffer, boxes)
	for _, b in boxes do
		local cf, s = b.cf, b.size
		local r, l = cf.RightVector, cf.LookVector
		local hx, hz = s.X / 2 + PAD, s.Z / 2 + PAD
		local ex = math.abs(r.X) * hx + math.abs(l.X) * hz
		local ez = math.abs(r.Z) * hx + math.abs(l.Z) * hz
		local x0, z0 = cellOf(cf.X - ex, cf.Z - ez)
		local x1, z1 = cellOf(cf.X + ex, cf.Z + ez)
		for gz = math.max(0, z0), math.min(H - 1, z1) do
			for gx = math.max(0, x0), math.min(W - 1, x1) do
				local px, pz = ox + (gx + 0.5) * CELL - cf.X, oz + (gz + 0.5) * CELL - cf.Z
				if math.abs(px * r.X + pz * r.Z) <= hx and math.abs(px * l.X + pz * l.Z) <= hz then
					buffer.writeu8(g, gz * W + gx, 1)
					local col = gx // TILE_CELLS
					if not occupied[col] then occupied[col] = {} end
					occupied[col][gz // TILE_CELLS] = true
				end
			end
		end
	end
end

-- Breadth first out from (x, z), the open ground by the stash: steps to it from every cell (diagonals count as one).
-- slice (optional): yields a frame after this many cells, and gives up (nil) if `stop` says the grid has changed.
local function flood(x: number, z: number, slice: number?, stop: (() -> boolean)?): buffer?
	local w, h, g = W, H, grid :: buffer
	local f = buffer.create(W * H * 2)
	buffer.fill(f, 0, 255)
	local sx, sz = cellOf(x, z)
	if inside(sx, sz) then
		local queue = buffer.create(W * H * 4)
		local head, tail = 0, 1
		buffer.writeu32(queue, 0, sz * W + sx)
		buffer.writeu16(f, (sz * W + sx) * 2, 0)
		while head < tail do
			if slice and head % slice == slice - 1 then
				task.wait()
				if (stop :: any)() then
					return nil
				end
			end
			local cur = buffer.readu32(queue, head * 4)
			head += 1
			local gx, gz = cur % w, cur // w
			local nd = buffer.readu16(f, cur * 2) + 1
			for j = 1, 8 do
				local dx, dz = DX[j], DZ[j]
				local nx, nz = gx + dx, gz + dz
				local n = cur + dz * w + dx
				if nx >= 0 and nz >= 0 and nx < w and nz < h and buffer.readu16(f, n * 2) == 65535 and buffer.readu8(g, n) == 0
					and (j <= 4 or (buffer.readu8(g, cur + dx) == 0 and buffer.readu8(g, cur + dz * w) == 0)) then
					buffer.writeu16(f, n * 2, nd)
					buffer.writeu32(queue, tail * 4, n)
					tail += 1
				end
			end
		end
	end
	return f
end

-- Structures built during a match block from now on; Nav.trim opens the map up again. Nav.refield after either.
function Nav.add(boxes)
	if not grid then
		return
	end
	if not mapGrid then
		mapGrid = buffer.create(W * H)
		buffer.copy(mapGrid :: buffer, 0, grid, 0)
	end
	changes += 1
	mark(grid, boxes)
end
function Nav.trim()
	if grid and mapGrid then
		changes += 1
		grid, mapGrid = mapGrid, nil
	end
end

-- Works the stash's distance field out again, spread over about a dozen frames. True once it's in; false if the grid
-- changed meanwhile (that change's own call does it).
function Nav.refield(): boolean
	local mine = changes
	local f = field and flood(stashX, stashZ, 20000, function()
		return changes ~= mine
	end)
	if f then
		field, fieldAt = f, mine
	end
	return f ~= nil
end

-- boxes: { { cf: CFrame, size: Vector3 } } that block, standing upright. Bounds: minX, minZ to maxX, maxZ.
-- stash: where loose bugs head (its distance field is worked out here), or nil.
function Nav.build(boxes, minX: number, minZ: number, maxX: number, maxZ: number, stash: Vector3?)
	ox, oz = minX, minZ
	W, H = math.ceil((maxX - minX) / CELL), math.ceil((maxZ - minZ) / CELL)
	local g = buffer.create(W * H)
	table.clear(occupied)
	mark(g, boxes)
	mapGrid = nil
	changes += 1
	grid = g
	gBuf, metadata = buffer.create(W * H * 4), buffer.create(W * H * 4)
	stamp = 0
	field = nil
	if stash then
		stashX, stashZ = Nav.free(stash.X, stash.Z)
		field, fieldAt = flood(stashX, stashZ), changes
	end
	Nav.ready = true
end

-- Every solid part of the map standing taller than CLIMB above the ground blocks (the ground, stash and spawn don't).
function Nav.fromMap(map: Instance, stash: Vector3?)
	local ground = map:FindFirstChild("Ground") :: BasePart?
	local floor = if ground then ground.Position.Y + ground.Size.Y / 2 else 0
	local hills = Hills.of(map)
	local boxes = {}
	local minX, minZ, maxX, maxZ = math.huge, math.huge, -math.huge, -math.huge
	if ground and map:GetAttribute("DistrictId")=="cinderveil" then
		local w,d = map:GetAttribute("BattleWidth")/2,map:GetAttribute("BattleDepth")/2
		minX,maxX,minZ,maxZ = ground.Position.X-w,ground.Position.X+w,ground.Position.Z-d,ground.Position.Z+d
	end
	for _, p in map:GetDescendants() do
		if p:IsA("BasePart") then
			local cf, s = p.CFrame, p.Size
			local ex = (math.abs(cf.RightVector.X) * s.X + math.abs(cf.UpVector.X) * s.Y + math.abs(cf.LookVector.X) * s.Z) / 2
			local ey = (math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z) / 2
			local ez = (math.abs(cf.RightVector.Z) * s.X + math.abs(cf.UpVector.Z) * s.Y + math.abs(cf.LookVector.Z) * s.Z) / 2
			minX, maxX = math.min(minX, cf.X - ex), math.max(maxX, cf.X + ex)
			minZ, maxZ = math.min(minZ, cf.Z - ez), math.max(maxZ, cf.Z + ez)
			if Surfaces.solid(p) and p ~= ground and p.Name ~= "GroundExtension" and not OVERHEAD[p.Name] and p.Name ~= "FoodStash" and p.Name ~= "HeroSpawn" and cf.Y + ey > (if hills then hills(cf.X, cf.Z) else floor) + CLIMB then
				table.insert(boxes, { cf = cf, size = s })
			end
		end
	end
	if minX == math.huge then
		return
	end
	local t = os.clock()
	Nav.build(boxes, minX, minZ, maxX, maxZ, stash)
	print(("Telhi: nav grid %dx%d, %d blocking parts, %.0f ms"):format(W, H, #boxes, (os.clock() - t) * 1000))
end

-- Self-check on a small map: a wall across the middle with a gap at one end.
do
	Nav.build({ { cf = CFrame.new(0, 5, 10), size = Vector3.new(60, 10, 4) } }, -40, -40, 40, 40, Vector3.new(0, 0, 30))
	assert(Nav.blocked(0, 10) and not Nav.blocked(0, 0) and not Nav.blocked(36, 10), "grid marks the wall only")
	assert(not Nav.clear(0, 0, 0, 30) and Nav.clear(0, 0, 30, 0), "sight is cut by the wall only")
	local pts = assert(Nav.path(0, 0, 0, 30), "a way round the wall")
	local x, z = 0, 0
	for i = 1, #pts, 2 do
		assert(Nav.clear(x, z, pts[i], pts[i + 1]), "every leg of a path is clear")
		x, z = pts[i], pts[i + 1]
	end
	local c, steps = {}, 0
	x, z = 0, 0
	while (x ~= 0 or z ~= 30) and steps < 200 do
		x, z = Nav.along(c, x, z, 0, 30, 2)
		assert(not Nav.blocked(x, z), "walking a path never enters the wall")
		steps += 1
	end
	assert(x == 0 and z == 30, "walking a path arrives")
	c, steps, x, z = {}, 0, 0, 0
	while math.abs(x) + math.abs(z - 30) > 0.01 and steps < 200 do
		local wx, wz = Nav.corner(c, x, z, 0, 30)
		local d = math.sqrt((wx - x) ^ 2 + (wz - z) ^ 2)
		x, z = x + (wx - x) / d * math.min(1, d), z + (wz - z) / d * math.min(1, d)
		steps += 1
	end
	assert(steps < 200, "walking from corner to corner arrives")
	local b = { x = 0, z = 0 }
	for _ = 1, 200 do
		if math.abs(b.x) < 0.01 and math.abs(b.z - 30) < 0.01 then
			break
		end
		b.navAt = nil -- recheck sight every step here
		local g = Nav.toStash(b, Vector3.new(0, 0, 30))
		local dx, dz = g.X - b.x, g.Z - b.z
		local d = math.sqrt(dx * dx + dz * dz)
		local s = math.min(2, d) / d -- as Bugs.step strides: never past where it's going
		b.x, b.z = b.x + dx * s, b.z + dz * s
		assert(not Nav.blocked(b.x, b.z), "following the stash field never enters the wall")
	end
	assert(math.abs(b.x) < 3 and math.abs(b.z - 30) < 3, "the stash field leads to the stash")
	local fx, fz = Nav.free(0, 10)
	assert(not Nav.blocked(fx, fz) and math.abs(fz - 10) < 6, "free finds open ground next to the wall")
	assert(Nav.stashDistance(0, 0) > 30 and Nav.stashDistance(0, 10) == math.huge, "the stash is round the wall, and not through it")
	Nav.add({ { cf = CFrame.new(0, 5, -20), size = Vector3.new(8, 10, 8) } })
	assert(Nav.blocked(0, -20) and Nav.blocked(0, 10), "a tower built on the map blocks too")
	Nav.trim()
	assert(not Nav.blocked(0, -20) and Nav.blocked(0, 10), "taken down, only the map's own walls are left")
	Nav.reset()
end

return Nav
