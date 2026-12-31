-- Every troop the server has told us of, summed per side and CELL-stud cell, so 200,000 bugs come to a few hundred
-- entries: { ally, x, z (their middle), n, vx, vz (their velocity, on average) }. For the battle map, the arrival's shot of
-- the frontline and the music.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Surfaces = require(ReplicatedStorage.Shared.Surfaces)
local BugView = require(script.Parent.BugView)

local Troops = {}

local DEFAULT_CELL = 40

-- Blocks and regiments whole, then loose bugs.
function Troops.cells(cellSize: number?): { { ally: boolean, x: number, z: number, n: number, vx: number, vz: number } }
	local CELL=cellSize or DEFAULT_CELL
	local now = os.clock()
	local cells, out = {}, {}
	local function count(ally: boolean, x: number, z: number, n: number, vx: number, vz: number)
		local key = ((x // CELL) * 4096 + z // CELL) * 2 + (if ally then 1 else 0)
		local c = cells[key]
		if not c then
			c = { ally = ally, x = 0, z = 0, n = 0, vx = 0, vz = 0 }
			cells[key] = c
			out[#out+1]=c
		end
		c.x += x * n
		c.z += z * n
		c.n += n
		c.vx += vx * n
		c.vz += vz * n
	end
	for _, b in BugView.blocks do
		if b.alive > 0 then
			local t = math.min(now - b.at, 35) -- moved on by its speed between records, as BugView does
			local x, z, vx, vz = b.x + b.vx * t, b.z + b.vz * t, b.vx, b.vz
			if (b.s or 0) ~= 0 then
				local p = Surfaces.frame(b.s, x, z, 0).Position
				x, z, vx, vz = p.X, p.Z, 0, 0 -- (up a wall, its speed isn't one across the map)
			end
			count(b.ally, x, z, b.alive, vx, vz)
		end
	end
	for _, r in BugView.regiments do
		local t = math.min(now - r.at, 35)
		local parts = math.max(1, math.ceil(math.sqrt((r.x2 - r.x1) ^ 2 + (r.z2 - r.z1) ^ 2) / CELL))
		for i = 1, parts do
			local a = (i - 0.5) / parts
			count(r.ally, r.x1 + (r.x2 - r.x1) * a + r.vx * t, r.z1 + (r.z2 - r.z1) * a + r.vz * t, r.count / parts, r.vx, r.vz)
		end
	end
	for _, v in BugView.bugs do
		if not v.layout and not BugView.blocks[v.block] then -- the rest are in their block's count
			local p = BugView.position(v, now)
			count(v.ally, p.X, p.Z, 1, 0, 0)
		end
	end
	for _, c in out do
		c.x /= c.n
		c.z /= c.n
		c.vx /= c.n
		c.vz /= c.n
	end
	return out
end

return Troops
