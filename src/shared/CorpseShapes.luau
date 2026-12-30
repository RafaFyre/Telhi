-- The pieces a dead bug lies in: whole, cut in half ("cleave") or smashed ("smash"), and the weapons it drops. The server fuses each piece into a few
-- meshes (server CorpseBake.luau); until those have come the clients lay the same pieces part by part (client Corpses.luau).
local Shapes = {}

Shapes.BLOOD = Color3.fromRGB(170, 190, 40) -- never red: see client Gore.luau

local PARTS = { near = 13, far = 3 } -- of a whole one, at most: 13 are enough for an ant to keep its legs
local CUT = { near = 4, far = 2 } -- of each piece of one that's cut or smashed
local ARMS = 4 -- parts of each weapon beside a near one, at most (a far one has none)
local PALE = Color3.fromRGB(232, 232, 232) -- the pupils of the dead
local WORN = { SpecialMesh = true, BlockMesh = true, CylinderMesh = true, SurfaceAppearance = true, Decal = true, Texture = true } -- what a part keeps of what's in it

-- Half of what a box of `size`, turned as `cf` is, measures along `n`.
local function half(cf: CFrame, size: Vector3, n: Vector3): number
	return (math.abs(cf.XVector:Dot(n)) * size.X + math.abs(cf.YVector:Dot(n)) * size.Y + math.abs(cf.ZVector:Dot(n)) * size.Z) / 2
end

-- Makes `part` `k` times as long along its own `axis` ("X", "Y" or "Z").
local function squash(part: BasePart, axis: string, k: number)
	local by = Vector3.new(if axis == "X" then k else 1, if axis == "Y" then k else 1, if axis == "Z" then k else 1)
	part.Size *= by
	local mesh = part:FindFirstChildOfClass("SpecialMesh")
	if mesh and mesh.MeshType == Enum.MeshType.FileMesh then -- (its size is its own, not its part's)
		mesh.Scale *= by
	end
end

-- The axis of `cf` nearest to `n`, its name and how near it is (1: the same).
local function nearest(cf: CFrame, n: Vector3): (Vector3, string, number)
	local best, name, most = cf.YVector, "Y", -1
	for axis, v in { X = cf.XVector, Y = cf.YVector, Z = cf.ZVector } do
		local d = v:Dot(n)
		if math.abs(d) > most then
			best, name, most = if d < 0 then -v else v, axis, math.abs(d)
		end
	end
	return best, name, most
end

local function volume(p): number
	return p.size.X * p.size.Y * p.size.Z
end

-- A lump of blood, or a disc of it, put in the model: { part, cf, size }.
local function clot(m: Model, shape: Enum.PartType, size: Vector3, cf: CFrame)
	local p = Instance.new("Part")
	p.Name, p.Shape, p.Size, p.Color, p.Material = "Blood", shape, size, Shapes.BLOOD, Enum.Material.SmoothPlastic
	p.Parent = m
	return { part = p, cf = cf, size = size }
end

-- Cuts `all` across the middle of the Body: what is above, and what is below. What spans the cut is made into two, each squashed to its own side.
-- shortcut: a squashed half is rounded at the cut, not flat, so a disc of blood covers it; cut the meshes in Blender if it looks wrong.
local function halves(m: Model, all: { any }, from: CFrame): { { any } }
	local body = m:FindFirstChild("Body") :: BasePart
	local up = nearest(CFrame.identity, from:VectorToWorldSpace(Vector3.yAxis))
	local top, bottom = {}, {}
	local wide = math.min(body.Size.X, body.Size.Z) * 0.85
	for _, p in all do
		local at, e = p.cf.Position:Dot(up), half(p.cf, p.size, up)
		local along, axis, straight = nearest(p.cf, up)
		local over = if e > 0 then math.clamp((at + e) / (2 * e), 0, 1) else 1 -- the share of it above the cut
		if over > 0.25 and over < 0.75 and straight > 0.9 and e > 0.2 and (p.cf.Position - up * at).Magnitude < wide then -- (not a spear at its side)
			local low = p.part:Clone()
			for _, q in low:GetChildren() do -- (what it wears is sorted on its own: a copy here would be left where the model was made)
				if q:IsA("BasePart") then
					q:Destroy()
				end
			end
			low.Parent = p.part.Parent
			squash(low, axis, 1 - over)
			squash(p.part, axis, over)
			table.insert(top, { part = p.part, cf = p.cf + along * (e * (1 - over)), size = p.part.Size })
			table.insert(bottom, { part = low, cf = p.cf - along * (e * over), size = low.Size })
		else
			table.insert(if at >= 0 then top else bottom, p)
		end
	end
	local flat = CFrame.fromMatrix(Vector3.zero, up, if math.abs(up.Y) > 0.9 then Vector3.zAxis else Vector3.yAxis)
	for _, piece in { top, bottom } do
		table.insert(piece, clot(m, Enum.PartType.Cylinder, Vector3.new(0.12, wide, wide), flat))
	end
	return { top, bottom }
end

-- What a smashed one comes apart at, and what goes with the nearest of them when it isn't in one, or in a Model with one.
local TORN = { Head = "head", Leg = "leg", Arm = "arm", WeaponArm = "arm", FlagArm = "arm" }
local OF = { Shin = "leg", Foot = "leg", Forearm = "arm", WeaponForearm = "arm", FlagForearm = "arm", Hand = "arm" }

-- Its head and each limb whole, with all they wear, bloody where they were torn off, and its trunk in two.
local function limbs(m: Model, all: { any }, from: CFrame): { { any } }
	local roots = {}
	for _, p in all do
		if TORN[p.part.Name] then
			table.insert(roots, p)
		end
	end
	local function closest(p, fits): any
		local best, near = nil, math.huge
		for _, r in roots do
			local d = (r.cf.Position - p.cf.Position).Magnitude
			if d < near and fits(r) then
				best, near = r, d
			end
		end
		return best
	end
	local function rootOf(p): any
		local at: Instance = p.part
		while at ~= m do
			local group = at.Parent :: Instance
			local r = closest(p, function(o)
				return o.part == at or (o.part.Parent == group and group ~= m and not group:IsA("BasePart"))
			end)
			if r then
				return r
			elseif OF[at.Name] then
				return closest(p, function(o)
					return TORN[o.part.Name] == OF[at.Name]
				end)
			end
			at = group
		end
		return nil
	end
	local pieces, trunk, out = {}, {}, {}
	for _, p in all do
		local r = rootOf(p)
		if r then
			pieces[r] = pieces[r] or {}
			table.insert(pieces[r], p)
		else
			table.insert(trunk, p)
		end
	end
	for _, r in roots do
		local way = -r.cf.Position.Unit -- to the middle of the Body
		local at, thick = r.cf.Position + way * half(r.cf, r.size, way) * 0.85, math.min(r.size.X, r.size.Y, r.size.Z)
		if r.part.Name == "Head" then -- a flat stump on it, and one on the trunk
			local across = way:Cross(if math.abs(way.Y) > 0.9 then Vector3.zAxis else Vector3.yAxis).Unit
			for _, piece in { pieces[r], trunk } do
				table.insert(piece, clot(m, Enum.PartType.Cylinder, Vector3.new(0.1, thick * 0.65, thick * 0.65), CFrame.fromMatrix(at, way, across)))
			end
		else
			table.insert(pieces[r], clot(m, Enum.PartType.Ball, Vector3.one * thick, CFrame.new(at)))
		end
		table.insert(out, pieces[r])
	end
	for _, piece in halves(m, trunk, from) do
		table.insert(out, piece)
	end
	return out
end

-- What it holds that q is a part of: a weapon or shield (all the parts of one are together in its arm). nil if it's none.
local function held(m: Model, q: Instance): Instance?
	local of, at: Instance? = nil, q
	while at and at ~= m do
		if at.Name == "Weapon" or at.Name == "Shield" then
			of = at.Parent
		end
		at = at.Parent
	end
	return of
end

-- Sorts a model's parts into the pieces it comes apart in: lists of { part, cf (from its Body), size }, the biggest first in each.
-- How many of them are the bug's own, too: the rest, after those, are the weapons it drops.
function Shapes.split(m: Model, how: string): ({ { any } }, number)
	local from = (m:FindFirstChild("Body") :: BasePart).CFrame:Inverse()
	local all, arms, by = {}, {}, {}
	for _, q in m:GetDescendants() do
		if q:IsA("BasePart") and q.Transparency < 1 then
			local to, of = all, held(m, q)
			if of then
				to = by[of]
				if not to then
					to = {}
					by[of] = to
					table.insert(arms, to)
				end
			end
			table.insert(to, { part = q, cf = from * q.CFrame, size = q.Size })
		end
	end
	local out = if how == "cleave" then halves(m, all, from) elseif how == "smash" then limbs(m, all, from) else { all }
	local own = #out
	table.move(arms, 1, #arms, own + 1, out)
	for _, piece in out do
		table.sort(piece, function(a, b)
			return volume(a) > volume(b)
		end)
	end
	return out, own
end

function Shapes.still(q: BasePart)
	q.Anchored, q.CanCollide, q.CanQuery, q.CanTouch, q.CastShadow = true, false, false, false, false
end

-- Takes a bug's model apart into { own = how many are the bug's (the rest are what it drops), { main = { cf (from its Body), size } of the
-- biggest part, parts = { part, cf (from the main one's middle), team (whether it's in the team's colours) } } each }. tier: "full" for all its parts, "near" or "far" for its biggest. Uses the model up.
function Shapes.pieces(m: Model, how: string, tier: string)
	for _, q in m:GetDescendants() do
		if q:IsA("BasePart") and q.Name:find("Pupil") then
			q.Color = PALE
		end
	end
	local pieces, own = Shapes.split(m, how)
	local h = { own = own } :: any
	for i, piece in pieces do
		if i > own and tier == "far" then
			break
		end
		local kept, most = {}, if tier == "full" then math.huge elseif i > own then ARMS elseif how == "" then PARTS[tier] else CUT[tier]
		for _, p in piece do
			local hidden = tier ~= "full" and (p.part.Name == "Vein" or p.part.Name:find("Eyelid") ~= nil)
			if tier ~= "full" and p.part.Name == "Body" then
				for _, o in kept do
					hidden = hidden or o.part.Parent == p.part -- (what it wears is bigger, so it's round it)
				end
			end
			if not hidden then
				table.insert(kept, p)
				if #kept == most then
					break
				end
			end
		end
		if piece[1] then
			table.insert(h, { main = { cf = piece[1].cf, size = piece[1].size }, parts = kept })
		else
			h.own -= if i <= own then 1 else 0
		end
	end
	-- Each on its own: some are worn on others, so all are taken off before what's left on them goes (what's destroyed can't be used again).
	for _, piece in ipairs(h) do
		for _, p in piece.parts do
			p.part.Parent = nil
		end
	end
	for _, piece in ipairs(h) do
		local grip = CFrame.new(-piece.main.cf.Position)
		for _, p in piece.parts do
			for _, o in p.part:GetChildren() do
				if not WORN[o.ClassName] then
					o:Destroy()
				end
			end
			Shapes.still(p.part)
			p.cf = grip * p.cf
			p.team = p.part.Name == "Banner" or p.part.Name == "TeamBand" -- in its team's colours
		end
	end
	m:Destroy()
	return h
end

return Shapes
