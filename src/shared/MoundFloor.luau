-- What heroes stand on where the dead lie in piles (Surfaces.raise): unseen wedges, exactly where bugs stand, but only under and round heroes. Nobody else needs
-- them, and a wedge for every pile was tens of thousands of parts, on the server and again on every client. Each client makes its own hero's
-- (SurfaceView.client.luau), and the server those of its AI heroes (Main.server.luau). A ray to the ground further off asks Surfaces.pileOn.
-- They're named Mound, so that nothing takes them for a wall (Surfaces.solid).
local Surfaces = require(script.Parent.Surfaces)

local Floor = {}

local CELL = Surfaces.MOUND
local THICK = 6 -- studs, a wedge: enough that nobody is left under one that rises

local folder = nil :: Model?
local squares = {} :: { [number]: { any } } -- by first corner: four wedges, then what each two of them were last set to
local spare = {} :: { { any } }
local turn, at = -1, {} :: { number } -- the mounds (Surfaces.moundTurn) and squares the heroes were in when last looked at

-- Two wedges that make the triangle a, b, c, its face up: { size, cframe } each.
local function triangle(a: Vector3, b: Vector3, c: Vector3)
	local ab, ac, bc = b - a, c - a, c - b
	if ab:Dot(ab) > ac:Dot(ac) and ab:Dot(ab) > bc:Dot(bc) then
		a, c = c, a
	elseif ac:Dot(ac) > bc:Dot(bc) then
		a, b = b, a
	end
	ab, ac, bc = b - a, c - a, c - b -- (bc the longest now, so the foot of the height from a is on it)
	local right = ac:Cross(ab).Unit
	local up, back = bc:Cross(right).Unit, bc.Unit
	local high = math.abs(ab:Dot(up))
	local down = right * (if right.Y > 0 then -THICK / 2 else THICK / 2)
	return { Vector3.new(THICK, high, math.abs(ab:Dot(back))), CFrame.fromMatrix((a + b) / 2 + down, right, up, back) },
		{ Vector3.new(THICK, high, math.abs(ac:Dot(back))), CFrame.fromMatrix((a + c) / 2 + down, -right, up, -back) }
end

-- Sets the square whose first corner is number `key` to the heights now, moving wedges no longer needed elsewhere before any are made. Cut from (i, j) to
-- (i + 1, j + 1), as in Surfaces.
local function square(key: number, heaps: { [number]: number }, free: { { any } })
	local parts = squares[key] or table.remove(free) or table.remove(spare)
	if not parts then
		parts = {}
		for k = 1, 4 do
			local p = Instance.new("WedgePart")
			p.Name = "Mound"
			p.Anchored, p.CanTouch, p.CastShadow, p.Transparency = true, false, false, 1
			parts[k] = p
		end
	end
	squares[key] = parts
	local i, j = key // 8192 - 4096, key % 8192 - 4096
	local function corner(x: number, z: number): Vector3
		x, z = x * CELL, z * CELL
		return Vector3.new(x, Surfaces.ground(x, z), z)
	end
	-- Only what changed is set.
	local a, d
	for k, mid in { heaps[key + 8192] or 0, heaps[key + 1] or 0 } do
		local is = ((key * 32 + (heaps[key] or 0) * 2) * 32 + mid * 2) * 32 + (heaps[key + 8193] or 0) * 2
		if parts[k + 4] ~= is then
			parts[k + 4] = is
			a, d = a or corner(i, j), d or corner(i + 1, j + 1)
			local p, q = triangle(a, if k == 1 then corner(i + 1, j) else corner(i, j + 1), d)
			local one, two = parts[k * 2 - 1], parts[k * 2]
			one.Size, one.CFrame = p[1], p[2]
			two.Size, two.CFrame = q[1], q[2]
		end
	end
	for k = 1, 4 do
		if parts[k].Parent ~= folder then
			parts[k].Parent = folder
		end
	end
end

-- Wedges for every raised square within `reach` studs of any of `heroes`, and no others. Cheap to ask again when nothing changed.
function Floor.step(heroes: { Vector3 }, reach: number)
	local map = workspace:FindFirstChild("Map")
	if not map then
		return
	end
	local same = turn == Surfaces.moundTurn and #at == #heroes and folder ~= nil and folder.Parent == map
	for n, p in heroes do
		local key = Surfaces.corner(p.X // CELL, p.Z // CELL)
		same = same and at[n] == key
		at[n] = key
	end
	if same then
		return
	end
	for n = #at, #heroes + 1, -1 do
		at[n] = nil
	end
	if turn ~= Surfaces.moundTurn and not next(Surfaces.heaps()) then -- the battle's cleared: the next may have other ground
		table.clear(spare)
	end
	turn = Surfaces.moundTurn
	if not folder or folder.Parent ~= map then -- another map, and what was in the last went with it
		if folder then
			folder:Destroy()
		end
		folder = Instance.new("Model")
		folder.Name = "Mounds"
		folder.ModelStreamingMode = Enum.ModelStreamingMode.Persistent -- never gone from under a hero, however far he came from
		folder.Parent = map
		table.clear(squares)
		table.clear(spare)
	end
	local heaps, near = Surfaces.heaps(), {}
	for _, key in at do
		local i, j, r = key // 8192 - 4096, key % 8192 - 4096, math.ceil(reach / CELL)
		for x = i - r, i + r do
			for z = j - r, j + r do
				local k = Surfaces.corner(x, z)
				if heaps[k] or heaps[k + 1] or heaps[k + 8192] or heaps[k + 8193] then
					near[k] = true
				end
			end
		end
	end
	local free = {}
	for key, parts in squares do
		if not near[key] then
			squares[key], parts[5], parts[6] = nil, nil, nil
			table.insert(free, parts)
		end
	end
	for key in near do
		square(key, heaps, free)
	end
	for _, parts in free do
		for k = 1, 4 do
			parts[k].Parent = nil
		end
		table.insert(spare, parts)
	end
end

return Floor
