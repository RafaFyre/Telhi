-- The bodies of killed bugs (server Fx.die), which lie where they fall until the battle is cleared. A weapon with `gore`
-- (Gear.stats) leaves less than a whole one: "cleave" two halves, "smash" its limbs, head and torn trunk. With blood and gore turned off
-- (Settings.client.luau) every body is whole and there's no blood, but the bodies are there all the same.
-- Every body is half buried: in the ground, or in the bodies it fell on, which takes three of them. So they pile up, and
-- the pile IS the bodies: the server only counts them and raises what bugs and heroes stand on, unseen, to the top of them (server
-- Mounds.luau). Where too few lie on it (blocks fighting as numbers leave none) it's covered with more of whoever fights there.
-- Whatever it held falls beside it.
-- They're part of the map: the server keeps where every one fell (Fx.luau), so all players have the same, also one who comes later. How many are
-- drawn has no limit unless Config.Corpses.limit is on. Each client lays them itself.
-- What keeps thousands of them cheap: each piece is a few meshes the server fused (CorpseBake.luau), not a hundred parts; what's taken away is used again, not
-- destroyed; which are near is asked of squares of the map, not of each body; and one at rest is looked at only when the pile under it changes.
-- Far ones are merged, too: about a square's worth of them in one mesh, of their light versions (Shared/BodyLight.luau), blood and all. It's made again only
-- when enough more have fallen or something in it moved, and what it was shows till then. If this device can't make meshes they stay a few parts each.
-- Once nothing has happened to a square of merged ones for a while they're only COLD bytes each, not a table, till something does (freeze and thaw).
-- Until a kind's meshes have come (or if they can't be made) it's laid part by part: the nearest whole, more of them their biggest parts, the rest fewer still.
-- shortcut: only bugs that die one by one leave a body, not a far block's numbers (their mounds are only filled, by each client as it likes).
local AssetService = game:GetService("AssetService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Light = require(ReplicatedStorage.Shared.BodyLight)
local Shapes = require(ReplicatedStorage.Shared.CorpseShapes)
local Surfaces = require(ReplicatedStorage.Shared.Surfaces)
local BugView = require(script.Parent.BugView)
local Gore = require(script.Parent.Gore)

local Corpses = {}

local NEAR, STAYS = 120, 1.15 -- studs from the camera past which all are far ones, and how many times that before a near one is again
local SQUARE = 24 -- studs, the squares of the map that are near or far
local LAID = 150 -- parts laid a frame, about, blood too: the rest wait their turn
local WORK = 200 -- bodies looked at a frame, about, when piles change under them: the rest wait their turn
local RATE = 0.25 -- seconds between two looks at which are nearest, and
local MOVED = 6 -- studs the camera has to have moved for one, if nothing else changed
local GRAVITY = 80 -- as Bugs.luau's
local FAR = 900 -- studs from the camera past which mounds aren't filled, with the limit on
local UNFUSED = 8000 -- triangles a body whose meshes haven't come is taken to have
local EACH = 10000 -- triangles near bodies may have between them, for each point of the Nearby detail setting (as many as ever were near are, whatever they have)
local CLOSE = 2.5 -- studs between two bodies, one of which lies on the other
local UNDER, HIGHEST, LEAST = 3, 2.4, 0.4 -- bodies it takes to hold up another, and studs its middle can be over the bare ground, and over a pile: past that it's the pile that rises, which is what's stood on
local THICK = 0.6 -- of its radius, half a body's thickness: how much higher the next layer is
local COVER, FARTHER = 8, 3 -- bodies it takes to cover a pile about a corner (Surfaces.MOUND), and how many are enough far off, with the limit on
local ON = 0.8 -- studs a pile can have risen since one fell for it to still show
local BATCH, FEW, QUIET = 24, 4, 8 -- far bodies of a square that are merged at once; or this few, once none came for so many seconds
local AGAIN = 5 -- seconds between two makings of a square's meshes when something in one moved
local SHIFT = 0.5 -- studs a merged body's floor can move and it still does
local FULL = 18000 -- triangles a merged mesh may have (Roblox's most is 20,000)
local SLICE = 0.0015 -- seconds of a frame merging works for
local DEEP = 0.3 -- studs under the ground past which a merged body's sides are left out
local SPARE = 1000 -- parts kept to be used again: about what a move to other bodies takes at once
local STILL, COLD = 20, 72 -- seconds nothing has happened to a square before its merged bodies are frozen, and bytes each is then
local DOWN = CFrame.Angles(math.pi / 2, 0, 0) -- on its back

local player = Players.LocalPlayer
local folder = Instance.new("Folder")
folder.Name = "Corpses"
folder.Parent = workspace

local list = {} :: { any } -- those that fell; c.i is each one's place in it
local squares = {} :: { [number]: any } -- { at, tier, n, triangles, bodies = { [c] = true } }, those that fill mounds too; and of the merged:
-- merged (its meshes: { square, part, bodies, n, triangles, wrong }), fresh (how many came since it was last looked at for more), since (when), made (when one was)
local corners = {} :: { [number]: { [any]: boolean } } -- the bodies nearest to each corner of the mounds' grid (Surfaces.corner)
local cells = {} :: { [number]: { any } } -- the fallen, by the CLOSE-stud cube each lies in
local fills = {} :: { [number]: { any } } -- the bodies that fill a mound, by its corner
local dirty = {} :: { [number]: boolean } -- corners whose cover is to be looked at again
local waiting, first, last = {} :: { [number]: any }, 1, 0 -- to be laid as their square is now, from `first` to `last`
local have = {} :: { [number]: boolean } -- the numbers of those the server has told of
local flying = {} :: { [any]: number } -- those whose pieces are still in the air -> since when
local filled = 0 -- bodies that fill mounds
local example = nil :: any -- one that was frozen, to fill mounds with if there's nobody else
local laid, work = 0, 0 -- parts laid this frame, and bodies looked at because piles changed
local stale, unsettled = {} :: { [any]: boolean }, {} :: { [number]: boolean } -- squares with frozen bodies, and corners, whose pile changed: to be looked at
local changed = false -- bodies came or went since the last look at which are nearest

local unlist: (any) -> ()
local thaw: (any) -> ()

local function wait(c)
	last += 1
	waiting[last] = c
end

local function limits(): (number, number, number, number) -- whole ones, near ones after those, triangles near ones may have, and, with the limit on, all that fell
	local detail = player:GetAttribute("NearbyDetail") or Config.Bands.detail.pc
	local near = math.min(120, detail * 3 // 2)
	return math.min(30, detail // 3), near, detail * EACH, if Config.Corpses.limit then near + math.min(1200, detail * detail // 6) // 2 else math.huge
end

-- The ground, or the roof, under p: a frame lying on it.
local function floorUnder(p: Vector3): CFrame
	local roof, _, _, y = Surfaces.below(p.X, p.Y + 1, p.Z)
	if roof and y > Surfaces.ground(p.X, p.Z) then
		return CFrame.new(p.X, y, p.Z) * roof.cf.Rotation
	end
	return Surfaces.frame(0, p.X, p.Z, 0)
end

-- Where a piece is `t` seconds after it's let go: thrown so that it lands at `to` at `time`.
local function arc(from: CFrame, to: CFrame, time: number, t: number): CFrame
	if t >= time then
		return to
	end
	local cf = from:Lerp(to, t / time)
	return cf + Vector3.new(0, GRAVITY / 2 * t * (time - t), 0)
end
Corpses.arc = arc

local function shown(c): string -- what's left of it, as this player sees it
	return if Gore.on() then c.gore else ""
end

-- What c lies on at p, no higher than the pile was when it fell: those that fall later lie over it.
local function floorOf(c, p: Vector3): CFrame
	local floor = floorUnder(p)
	return floor - Vector3.yAxis * math.max(0, Surfaces.rise(p.X, p.Z) - c.born)
end

-- Where the i-th weapon c dropped lies, whose biggest part is `main`: flat, a step from it and off any way.
local function dropped(c, i: number, main): CFrame
	local random = Random.new(c.seed * 8 + i)
	local size, axes = main.size, { main.cf.XVector, main.cf.YVector, main.cf.ZVector }
	local thin = if size.X <= size.Y and size.X <= size.Z then 1 elseif size.Y <= size.Z then 2 else 3
	local flat = CFrame.fromMatrix(Vector3.zero, axes[thin % 3 + 1], axes[thin]):Inverse() -- its thinnest way up
	local turn, out = random:NextNumber(0, 2 * math.pi), BugView.look(c).radius + random:NextNumber(0.3, 1.5)
	local at, spot = c.floor.Position, c.floor.Position + Vector3.new(math.cos(turn), 0, math.sin(turn)) * out
	if not Surfaces.clear(at + Vector3.yAxis, spot + Vector3.yAxis) then
		spot = at -- a wall in the way
	end
	local floor = floorOf(c, spot)
	return floor.Rotation * CFrame.Angles(0, random:NextNumber(0, 2 * math.pi), 0) * flat + floor.Position + floor.UpVector * math.min(size.X, size.Y, size.Z) / 4
end

-- Where the i-th of the pieces c is in comes to rest, whose biggest part is `main`: its middle on what it lies on, so half buried. The same
-- whether it's all there or only the biggest of it, if each piece is asked for in turn with a `random` of c's own seed.
local function lie(c, how: string, i: number, own: number, main, random): CFrame
	if i > own then
		return dropped(c, i - own, main)
	end
	local tilt, more = BugView.look(c).tilt, if c.finished then 1.5 else 1
	local yaw, throw = random:NextNumber(0, 2 * math.pi), c.way
	local turn = CFrame.Angles(0, c.yaw, 0) * DOWN * CFrame.Angles(0, c.roll, 0) * tilt
	if how == "smash" then
		throw = c.way * random:NextNumber(0, 1.5) + Vector3.new(math.cos(yaw), 0, math.sin(yaw)) * random:NextNumber(0.4, 1.8) -- (most of it in its own blood)
		turn = CFrame.Angles(0, yaw, 0) * DOWN * CFrame.Angles(0, random:NextNumber(-3, 3), 0) * tilt
	elseif how == "cleave" then -- the top is carried off by the blow; the legs drop where they stood
		throw = c.way * (if i == 1 then 6 else 0.6)
		turn = CFrame.Angles(0, yaw, 0) * (if i == 1 then DOWN else CFrame.Angles(0, 0, math.pi / 2)) * tilt
	elseif c.gore ~= "" then -- (cut or smashed for those with gore on)
		throw *= 4
	end
	local at = c.floor.Position
	local spot = at + throw * more
	if not Surfaces.clear(at + Vector3.yAxis, spot + Vector3.yAxis) then
		spot = at -- a wall in the way
	end
	local floor = floorOf(c, spot)
	local to = floor.Rotation * turn + floor.Position + floor.UpVector * c.over
	return if how == "smash" then to else to * CFrame.new(main.cf.Position) -- (the rest of it goes by its trunk, not its big head)
end

-- What bodies are made of (Shapes.pieces), by "<kind> <how> <tier>": from the server, "near" or "far"; or by ourselves, till those have come.
local baked, own = {} :: { [string]: any }, {} :: { [string]: any }
local bloods = {} :: { [string]: BasePart }
local function shapeOf(kind: number, how: string, tier: string): any
	local h = baked[`{kind} {how} {if tier == "far" then "far" else "near"}`]
	if h then
		return h
	end
	local key = `{kind} {how} {tier}`
	h = own[key]
	if not h then
		h = Shapes.pieces(BugView.dead(kind), how, tier)
		own[key] = h
	end
	return h
end

local spare = {} :: { [BasePart]: { BasePart } } -- parts nobody's using, by what they were cloned from
local retired = {} :: { [BasePart]: boolean } -- what won't be asked for again
local pooled = 0 -- how many are spare
local function take(of: BasePart): BasePart
	local free = spare[of]
	local q = free and table.remove(free)
	if q then
		pooled -= 1
	end
	return q or of:Clone()
end
local function give(q: BasePart, of: BasePart)
	if retired[of] or pooled >= SPARE then
		q:Destroy()
		return
	end
	q.Parent = nil
	pooled += 1
	spare[of] = spare[of] or {}
	table.insert(spare[of], q)
end

local function strip(c)
	if c.shape then
		local i = 0
		for _, piece in ipairs(c.shape) do
			for _, p in piece.parts do
				i += 1
				give(c.parts[i], p.part)
			end
		end
	end
	c.shape, c.parts, flying[c] = nil, nil, nil
end

-- Where each of c's pieces lies: worked out once, and again only if the floor under it or what's left of it changes.
local function restOf(c, h, how: string): { CFrame }
	if c.how ~= how or #c.rest < #h then
		local random = Random.new(c.seed)
		c.how, c.rest = how, {}
		for i, piece in ipairs(h) do
			c.rest[i] = lie(c, how, i, h.own, piece.main, random)
		end
	end
	return c.rest
end

local parts, frames = {} :: { BasePart }, {} :: { CFrame } -- to be moved this frame
local function put(c, h, at: { CFrame })
	local i = 0
	for k, piece in ipairs(h) do
		for _, p in piece.parts do
			i += 1
			parts[#parts + 1], frames[#frames + 1] = c.parts[i], at[k] * p.cf
		end
	end
end

local disc = Instance.new("Part")
disc.Name, disc.Shape, disc.Size, disc.Color, disc.Material = "Pool", Enum.PartType.Cylinder, Vector3.new(0.05, 1, 1), Gore.COLOR, Enum.Material.SmoothPlastic
Shapes.still(disc)

-- Whether c is seen in its square's merged mesh.
local function inOne(c): boolean
	return c.chunk ~= nil and c.chunk.part.Parent ~= nil and c.square.tier == "far"
end

-- The blood under it, while gore is on: a pool, and for one cut or smashed spots of it thrown the way of the blow, all one part. None up on a pile.
local function bloodOf(c): BasePart? -- what it's cloned from
	return if not Gore.on() or c.fill or c.born > 0.4 then nil elseif c.gore == "" then disc else bloods[tostring(c.seed % 4 + 1)] or disc
end
local function spilt(c): (number, CFrame) -- how wide it is, and a frame lying where it does, its -Z against the blow
	local wide = BugView.look(c).radius * (if c.gore == "" then 1.5 elseif c.gore == "smash" then 2.8 else 2.3) * (if c.finished then 1.5 else 1)
	local way = c.floor:VectorToObjectSpace(c.way)
	return wide, c.floor * CFrame.new(0, 0.1 + c.lift, 0) * CFrame.Angles(0, if c.way.Magnitude > 0 then math.atan2(way.X, way.Z) else c.yaw, 0)
end
local function bleed(c)
	local of = if inOne(c) then nil else bloodOf(c)
	if of == c.bled then
		return
	end
	if c.blood then
		give(c.blood, c.bled)
	end
	c.blood, c.bled = nil, of
	if not of then
		return
	end
	local q, wide, flat = take(of), spilt(c)
	if of == disc then
		q.Size = Vector3.new(0.05, wide, wide)
		q.CFrame = flat * CFrame.Angles(0, 0, math.pi / 2)
	else
		q.Size = Vector3.new(of.Size.X * wide, of.Size.Y, of.Size.Z * wide)
		q.CFrame = flat * CFrame.new((of:GetAttribute("At") :: Vector3) * wide)
	end
	q.Parent = folder
	c.blood = q
	laid += 1
end

-- What's merged. Something in c's mesh, or the one it's being put in, isn't so any more: it's to be made again.
local function spoil(c)
	for _, m in { c.chunk or false, c.going or false } :: { any } do
		if m then
			m.wrong, m.square.wrong = true, true
		end
	end
end

-- Lays c as its square is now; one that has just died is thrown there from where it stood.
local function wear(c)
	if c.settled then
		bleed(c)
	end
	if inOne(c) then
		laid += if c.shape then #c.parts else 0
		strip(c)
		return
	end
	local how = shown(c)
	local h = shapeOf(c.kind, how, c.square.tier)
	if c.shape == h then
		return
	end
	strip(c)
	local rest = restOf(c, h, how)
	c.shape, c.parts = h, {}
	if not c.settled then
		local longest = 0
		c.from, c.times = {}, {}
		for i, piece in ipairs(h) do
			local from = c.base * CFrame.new(piece.main.cf.Position)
			local drop = math.max(0, from.Position.Y - rest[i].Position.Y)
			local time = math.max(math.sqrt(2 * drop / GRAVITY), if how == "" then 0.35 elseif c.finished then 0.675 else 0.45)
			c.from[i], c.times[i] = from, time
			longest = math.max(longest, time)
		end
		c.time, flying[c] = longest, os.clock()
	end
	local at = if c.settled then rest else c.from
	for i, piece in ipairs(h) do
		for _, p in piece.parts do
			local q = take(p.part)
			if p.team then
				BugView.tint(q, c.kind, c.ally)
			end
			q.CFrame = at[i] * p.cf
			q.Parent = folder
			table.insert(c.parts, q)
		end
	end
	laid += #c.parts
end

local function move()
	if #parts > 0 then
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
		table.clear(parts)
		table.clear(frames)
	end
end

-- c's floor moved: so does it.
local function moved(c)
	c.how = nil
	if c.lies and (c.floor.Position - c.lies).Magnitude > SHIFT then
		spoil(c)
	end
	if c.shape then
		flying[c] = nil
		put(c, c.shape, restOf(c, c.shape, shown(c)))
	end
end

local lights = {} :: { [string]: any } -- read so far, by "<kind> <how>" and "Blood <n>"
local function lightOf(name: string, from: any): any
	if lights[name] == nil then
		lights[name] = if from then Light.read(from) else false
	end
	return lights[name]
end
do -- a plain pool's: 8 corners
	local pool = { v = {}, n = {}, c = {}, t = {} }
	for k = 0, 7 do
		pool.v[k + 1] = Vector3.new(math.sin(k * math.pi / 4), 0, math.cos(k * math.pi / 4)) / 2
		pool.n[k + 1], pool.c[k + 1] = Vector3.yAxis, Gore.COLOR
	end
	for k = 3, 8 do
		table.move({ 1, k - 1, k }, 1, 3, #pool.t + 1, pool.t)
	end
	lights["Blood"] = { pool }
end

local sample = Instance.new("Part") -- for a team's colours
local function colorOf(name: string, c): Color3
	sample.Name = name
	BugView.tint(sample, c.kind, c.ally)
	return sample.Color
end

-- What c is made of when it's merged: { shape, frame, scale } each. nil if its light version hasn't come, or can't be made.
local function merging(c): { any }?
	local how = shown(c)
	local h = baked[`{c.kind} {how} far`]
	local light = h and lightOf(`{c.kind} {how}`, h.light)
	if not light then
		return nil
	end
	local rest, out = restOf(c, h, how), {}
	for i, g in light do
		table.insert(out, { g, rest[i], 1 })
	end
	local of = bloodOf(c)
	if of then
		local wide, flat = spilt(c)
		table.insert(out, { (if of == disc then lights["Blood"] else lightOf("Blood " .. of:GetAttribute("Pattern") :: any, of:GetAttribute("Light")) or lights["Blood"])[1], flat, wide })
	end
	return out
end

local since = 0
local function breathe()
	if os.clock() - since > SLICE then
		if _G.cprofAdd then
			_G.cprofAdd("Corpses.merge", os.clock() - since) -- (what Roblox takes to read or make a mesh or picture counts too)
		end
		task.wait()
		since = os.clock()
	end
end

-- A part of the merged bodies in m, and of how many triangles; or false and why not.
local function fused(m): (boolean, any)
	local mesh = AssetService:CreateEditableMesh()
	if not mesh then
		return false, "no room for a mesh"
	end
	local ok, result = pcall(function()
		local low, high = Vector3.one * math.huge, Vector3.one * -math.huge
		local middle = m.square.at
		local all = {}
		for n, c in m.bodies do -- each corner's place, round the square's middle: the mesh's own middle isn't known yet
			local vs, ns, cs, ts, team = {}, {}, {}, {}, {}
			local lies = m.floors[n] -- (where it lay when its pieces were worked out)
			local floor = lies - middle
			local x, z = lies.X, lies.Z
			-- (half of one that lies on the bare ground is in it. Not on a roof: it may hang over the edge)
			local buried = c.born < 0.05 and math.abs(lies.Y + Surfaces.rise(x, z) - Surfaces.ground(x, z)) < 0.05
			for _, s in c.gone and {} or m.made[n] do
				local g, cf, scale = s[1], s[2] - middle, s[3]
				local places, under, at = {}, {}, {} -- at: each corner's number in the mesh, if it's in it
				for i, v in g.v do
					places[i] = cf * (v * scale)
					under[i] = buried and floor:PointToObjectSpace(places[i]).Y < -DEEP
				end
				for t = 1, #g.t, 3 do
					if under[g.t[t]] and under[g.t[t + 1]] and under[g.t[t + 2]] then
						continue
					end
					for k = t, t + 2 do
						local i = g.t[k]
						if not at[i] then
							local p, color = places[i], g.c[i]
							low, high = low:Min(p), high:Max(p)
							if type(color) == "string" then
								team[color] = team[color] or colorOf(color, c)
								color = team[color]
							end
							at[i] = #vs + 1
							vs[at[i]], ns[at[i]], cs[at[i]] = p, cf:VectorToWorldSpace(g.n[i]), color
						end
						table.insert(ts, at[i])
					end
				end
			end
			table.insert(all, { vs, ns, cs, ts })
			m.made[n] = false
			breathe()
		end
		local center = (low + high) / 2
		for _, one in all do
			local vs, alphas, faces = one[1], table.create(#one[1], 1), {}
			if #one[4] == 0 then
				continue
			end
			for i, v in vs do
				vs[i] = v - center
			end
			vs = mesh:BatchAdd(Enum.MeshAttribute.Vertex, vs)
			local ns, cs = mesh:BatchAdd(Enum.MeshAttribute.Normal, one[2]), mesh:BatchAdd(Enum.MeshAttribute.Color, one[3], alphas)
			local function each(ids) -- of each triangle's corners
				local t = {}
				for i = 1, #one[4], 3 do
					t[#t + 1] = { ids[one[4][i]], ids[one[4][i + 1]], ids[one[4][i + 2]] }
				end
				return t
			end
			faces = mesh:BatchAdd(Enum.MeshAttribute.Face, each(vs))
			mesh:BatchSetFaceAttributes(faces, each(ns))
			mesh:BatchSetFaceAttributes(faces, each(cs))
			breathe()
		end
		mesh:RemoveUnused() -- (each corner was given a normal and a colour before its own)
		local how, content = AssetService:CreateDataModelContentAsync(Content.fromObject(mesh))
		assert(how == Enum.CreateContentResult.Success, tostring(how))
		local q = AssetService:CreateMeshPartAsync(content, { CollisionFidelity = Enum.CollisionFidelity.Box, RenderFidelity = Enum.RenderFidelity.Precise })
		Shapes.still(q)
		q.Name, q.Material, q.CFrame = "Merged", Enum.Material.Concrete, CFrame.new(middle + center)
		return q
	end)
	mesh:Destroy() -- (what was made of it stays)
	return ok, result
end

-- Takes a merged mesh away; those in it are laid by themselves again, unless they went in another.
local function undo(m)
	m.part:Destroy()
	table.remove(m.square.merged, table.find(m.square.merged, m))
	for _, c in m.bodies do
		if c.chunk == m then
			c.chunk = nil
			if not c.gone then
				m.square.fresh += 1
				wait(c)
			end
		end
	end
end

-- Merges a square's far bodies: those that aren't yet, with a mesh that something is wrong in, or with those that have no more than they do. (So each body
-- is put in a mesh a few times, not once for each that falls later.)
local function merge(sq): string?
	local m = { square = sq, bodies = {}, triangles = 0, made = {}, floors = {} } :: any -- made, floors: each body's pieces, and its floor then
	sq.fresh, sq.wrong = 0, false
	since = os.clock()
	local was, loose = {}, {}
	for c in sq.bodies do -- (others may come while it waits)
		if not c.chunk then
			table.insert(loose, c)
		end
	end
	local function join(c)
		breathe()
		if c.gone then
			return
		end
		local all, n = merging(c), 0
		for _, s in all or {} do
			n += #s[1].t // 3
		end
		if all and c.settled and m.triangles + n <= FULL then
			m.triangles += n
			table.insert(m.bodies, c)
			table.insert(m.made, all)
			table.insert(m.floors, c.floor)
			c.lies, c.going = c.floor.Position, m -- (what happens to it from here on spoils m)
		elseif all then
			sq.fresh += 1 -- (next time)
		end
	end
	local bad = false
	for _, o in table.clone(sq.merged) do
		if o.wrong then
			if bad then
				sq.wrong = true
			else
				bad = true
				table.insert(was, o)
				for _, c in o.bodies do
					join(c)
				end
			end
		end
	end
	for _, c in loose do
		join(c)
	end
	for _, o in table.clone(sq.merged) do
		if not o.wrong and #o.bodies <= #m.bodies and m.triangles + o.triangles <= FULL then
			table.insert(was, o)
			for _, c in o.bodies do
				join(c)
			end
		end
	end
	local ok, q = true, nil
	local enough = #m.bodies >= FEW or bad
	if #m.bodies > 0 and enough and squares[sq.key] == sq then
		ok, q = fused(m)
	end
	for _, c in m.bodies do
		c.going = nil
	end
	m.made, m.floors = nil, nil
	if not enough then
		return nil
	elseif squares[sq.key] ~= sq then -- it was cleared meanwhile
		if ok and q then
			q:Destroy()
		end
		return nil
	end
	if not ok then
		sq.fresh += #m.bodies
		return q
	end
	if q then
		m.part, sq.made = q, os.clock()
		for _, c in m.bodies do
			c.chunk = m
		end
		if sq.tier == "far" then
			q.Parent = folder
		end
		table.insert(sq.merged, m)
	end
	for _, o in was do
		undo(o)
	end
	if q and sq.tier == "far" then
		for _, c in m.bodies do
			if not c.gone then
				strip(c)
				bleed(c)
			end
		end
	end
	sq.wrong = sq.wrong or m.wrong == true
	return nil
end

local HOWS = { [0] = "", "cleave", "smash" }
-- Packs a square's merged bodies away. Those not in a mesh stay as they are, and so do all if one of them has something going on.
local function freeze(sq, now: number)
	sq.woke = now -- (not asked again at once if it can't be)
	local n = 0
	for _, m in sq.merged do
		for _, c in m.bodies do
			if c.gone or c.chunk ~= m then
				continue
			elseif c.shape or c.blood or c.going or flying[c] or not c.settled then
				return
			end
			n += 1
		end
	end
	local b, at = buffer.create(n * COLD), 0
	for k, m in sq.merged do
		for _, c in m.bodies do
			if c.gone or c.chunk ~= m then
				continue
			end
			for i, v in { c.floor.Position, c.floor.XVector, c.floor.YVector } do
				buffer.writef32(b, at + i * 12 - 12, v.X)
				buffer.writef32(b, at + i * 12 - 8, v.Y)
				buffer.writef32(b, at + i * 12 - 4, v.Z)
			end
			for i, v in { c.yaw, c.roll, c.over, c.born, c.way.X, c.way.Z } do
				buffer.writef32(b, at + 32 + i * 4, v)
			end
			buffer.writeu32(b, at + 60, c.seed)
			buffer.writeu32(b, at + 64, c.fill or 0)
			buffer.writeu8(b, at + 68, c.kind)
			buffer.writeu8(b, at + 69, (if c.ally then 1 else 0) + (if c.finished then 2 else 0) + (if c.fill then 4 else 0) + (table.find(HOWS, c.gore) or 0) * 8)
			buffer.writeu16(b, at + 70, k)
			at += COLD
			example = { kind = c.kind, ally = c.ally }
			c.gone = true -- (this table of it)
			unlist(c)
		end
		m.bodies = {}
	end
	sq.cold = b
end

-- Looks for squares to merge, one at a time. If a mesh can't be made it's left for a while, and what's wrong is laid body by body.
local jobs, busy, scanned, off, told = {} :: { any }, false, 0, 0, false
local function fuseFar(now: number)
	if busy then
		return
	end
	local sq = table.remove(jobs)
	if not sq then
		if now - scanned < 1 then
			return
		end
		scanned = now
		for _, s in squares do
			if s.tier == "far" then
				if not s.cold and now - math.max(s.since, s.woke, s.made) > STILL and #s.merged > 0 and not s.wrong and not Config.Corpses.limit and not next(stale) and not next(unsettled) then
					freeze(s, now)
				end
				if now >= off and (s.fresh >= BATCH or s.fresh >= FEW and now - s.since > QUIET) or s.wrong and now - s.made > AGAIN then
					table.insert(jobs, s)
				end
			else -- a mesh of those that are near is put away once they're all laid
				for _, m in s.merged do
					if m.part.Parent then
						local all = true
						for _, c in m.bodies do
							all = all and (c.gone or c.parts ~= nil)
						end
						if all then
							m.part.Parent = nil
						end
					end
				end
			end
		end
		return
	end
	if squares[sq.key] ~= sq or sq.tier ~= "far" then
		return
	end
	busy = true
	thaw(sq)
	task.spawn(function()
		local why = if now >= off then merge(sq) else ""
		if why then
			for _, m in table.clone(sq.merged) do
				if m.wrong then
					undo(m)
				end
			end
			sq.wrong = false
			if why ~= "" then
				off = os.clock() + 30
				if not told then
					told = true
					warn("Telhi: far bodies aren't merged: " .. why)
				end
			end
		end
		busy = false
	end)
end

local function trianglesOf(c): number
	local h = baked[`{c.kind} {shown(c)} near`]
	return if h then h.triangles else UNFUSED
end

-- Puts c in all there is to find it by, but its square's counts; and takes it out.
local function cell(p: Vector3, x: number, y: number, z: number): number -- the one so many from p's
	return ((p.X // CLOSE + x + 32768) * 65536 + p.Y // CLOSE + y + 32768) * 65536 + p.Z // CLOSE + z + 32768
end
local function enlist(c, sq)
	local p = c.floor.Position
	c.square, c.triangles = sq, trianglesOf(c)
	sq.triangles += c.triangles
	sq.bodies[c] = true
	c.corner = Surfaces.corner(math.round(p.X / Surfaces.MOUND), math.round(p.Z / Surfaces.MOUND))
	corners[c.corner] = corners[c.corner] or {}
	corners[c.corner][c] = true
	if c.fill then
		fills[c.fill] = fills[c.fill] or {}
		table.insert(fills[c.fill], c)
	else
		table.insert(list, c)
		c.i, c.cell = #list, cell(p, 0, 0, 0)
		cells[c.cell] = cells[c.cell] or {}
		table.insert(cells[c.cell], c)
	end
end
function unlist(c)
	local sq = c.square
	sq.triangles -= c.triangles
	sq.bodies[c] = nil
	corners[c.corner][c] = nil
	if not next(corners[c.corner]) then
		corners[c.corner] = nil
	end
	local there = if c.fill then fills[c.fill] else cells[c.cell]
	local i = there and table.find(there, c)
	if i then
		table.remove(there, i)
		if #there == 0 then
			if c.fill then
				fills[c.fill] = nil
			else
				cells[c.cell] = nil
			end
		end
	end
	if not c.fill then
		local final = list[#list]
		list[c.i], final.i = final, c.i
		list[#list] = nil
	end
end

-- A square's frozen bodies, as they were.
function thaw(sq)
	local b = sq.cold
	if not b then
		return
	end
	sq.cold, sq.woke = nil, os.clock()
	work += buffer.len(b) // COLD
	for at = 0, buffer.len(b) - 1, COLD do
		local function f(i: number): number
			return buffer.readf32(b, at + i * 4)
		end
		local flags, seed, m = buffer.readu8(b, at + 69), buffer.readu32(b, at + 60), sq.merged[buffer.readu16(b, at + 70)]
		local fill = if flags // 4 % 2 == 1 then buffer.readu32(b, at + 64) else nil
		local c = {
			floor = CFrame.fromMatrix(Vector3.new(f(0), f(1), f(2)), Vector3.new(f(3), f(4), f(5)), Vector3.new(f(6), f(7), f(8))),
			yaw = f(9), roll = f(10), over = f(11), born = f(12), way = Vector3.new(f(13), 0, f(14)), seed = seed, fill = fill,
			kind = buffer.readu8(b, at + 68), ally = flags % 2 == 1, finished = flags // 2 % 2 == 1, gore = HOWS[flags // 8],
			lift = if fill then 0 else seed % 8 * 0.012, settled = true, chunk = m,
		} :: any
		c.lies = c.floor.Position
		table.insert(m.bodies, c)
		enlist(c, sq)
	end
end
local function thawAll()
	for _, sq in squares do
		thaw(sq)
	end
end
-- The squares within r studs of (x, z) that have frozen bodies.
local function frozen(x: number, z: number, r: number): { any }
	local all = {}
	for i = (x - r) // SQUARE, (x + r) // SQUARE do
		for j = (z - r) // SQUARE, (z + r) // SQUARE do
			local sq = squares[Surfaces.corner(i, j)]
			if sq and sq.cold then
				table.insert(all, sq)
			end
		end
	end
	return all
end
-- What lies within r studs of (x, z) is about to be asked for.
local function wake(x: number, z: number, r: number)
	for _, sq in frozen(x, z, r) do
		thaw(sq)
	end
end

-- Puts c among the bodies of its square.
local function enter(c)
	local p = c.floor.Position
	local key = Surfaces.corner(p.X // SQUARE, p.Z // SQUARE)
	local sq = squares[key]
	if not sq then
		local at = Vector3.new((p.X // SQUARE + 0.5) * SQUARE, p.Y, (p.Z // SQUARE + 0.5) * SQUARE)
		sq = { key = key, at = at, tier = if (at - workspace.CurrentCamera.CFrame.Position).Magnitude < NEAR then "near" else "far", n = 0, triangles = 0, bodies = {}, merged = {}, fresh = 0, since = 0, made = 0, woke = 0, wrong = false }
		squares[key] = sq
	end
	enlist(c, sq)
	sq.n += 1
	sq.fresh += 1
	sq.since = os.clock()
	changed = true
end

local function drop(c, hidden: boolean?) -- hidden: under so many others that what's left of it in a merged mesh doesn't show
	if not hidden then
		spoil(c)
	end
	strip(c)
	if c.blood then
		give(c.blood, c.bled)
		c.blood = nil
	end
	c.gone = true
	local sq = c.square
	sq.n -= 1
	unlist(c)
	if sq.n == 0 then
		for _, m in table.clone(sq.merged) do
			undo(m)
		end
		squares[sq.key] = nil
	end
	if c.fill then
		filled -= 1
	else
		dirty[c.corner] = true
	end
	changed = true
end

-- Whether so much fell on c since that nothing of it shows, the pile being `rise` high there.
local function deep(c, rise: number): boolean
	return rise - c.born > c.over + 2 * BugView.look(c).radius * THICK + 0.5
end

-- A bug killed at `pos`. False if its kind leaves no body. n: its number among the server's bodies; born: how high the pile was; old: it fell
-- before, or far off, so it just lies there.
local count = 0
function Corpses.add(pos: Vector3, id: number, kind: number, ally: boolean, gore: string, way: Vector3, finished: boolean, n: number?, born: number?, old: boolean?): boolean
	local look = BugView.look({ kind = kind })
	if look.stats.girth or look.stats.static then
		return false
	end
	if n and have[n] then
		return true
	elseif n then
		have[n] = true
	end
	count += 1
	local seed = n or count
	local random, rise = Random.new(seed), Surfaces.rise(pos.X, pos.Z)
	local high = math.min(born or rise, rise)
	local yaw = random:NextNumber(0, 2 * math.pi)
	yaw = if way.Magnitude > 0 then math.atan2(way.X, way.Z) else yaw -- it was facing the blow
	local floor = floorUnder(pos) - Vector3.yAxis * (rise - high)
	wake(floor.X, floor.Z, CLOSE)
	local tops = {} -- of the bodies it falls on: it takes three to hold it up
	for x = -1, 1 do
		for y = -1, 1 do
			for z = -1, 1 do
				for _, o in cells[cell(floor.Position, x, y, z)] or {} do
					if (o.floor.Position - floor.Position).Magnitude < CLOSE then
						table.insert(tops, o.floor.Y + o.over + BugView.look(o).radius * THICK)
					end
				end
			end
		end
	end
	table.sort(tops, function(a, b)
		return a > b
	end)
	local c = {
		over = if tops[UNDER] then math.clamp(tops[UNDER] - floor.Y, 0, math.max(HIGHEST - high, LEAST)) else 0, -- how far its middle is over the floor
		roll = if tops[1] then random:NextNumber(0, 2 * math.pi) else 0, -- (on its back, but in a heap any way up)
		kind = kind, ally = ally, gore = gore, way = way, finished = finished, seed = seed, yaw = yaw, floor = floor,
		born = high, settled = old, -- how high the pile was when it fell
		lift = seed % 8 * 0.012, -- so that two that overlap don't flicker
		base = not old and BugView.fallen(id) or CFrame.new(pos) * CFrame.Angles(0, yaw, 0) * look.tilt,
	} :: any
	if deep(c, rise) then
		return true
	end
	enter(c)
	if not old then
		Gore.burst(pos, (if gore == "" then 12 else 30) * (if finished then 2 else 1))
		c.settled = c.square.tier == "far"
	end
	local now = laid < LAID
	if now then
		wear(c)
	else
		wait(c)
	end
	if now or not c.settled then -- (one that waits bleeds when it's laid, but one just killed at once)
		bleed(c)
	end
	return true
end

function Corpses.clear()
	for _, sq in squares do -- all at once, the frozen without a look
		for _, m in sq.merged do
			m.part:Destroy()
		end
		for c in sq.bodies do
			c.gone = true
			strip(c)
			if c.blood then
				give(c.blood, c.bled)
				c.blood = nil
			end
		end
	end
	for _, all in { list, squares, corners, cells, fills, waiting, flying, dirty, stale, unsettled } :: { any } do
		table.clear(all)
	end
	first, last, filled, example, changed = 1, 0, 0, nil, true
	for k in Surfaces.heaps() do
		dirty[k] = true
	end
end

-- The server is about to tell of all there are, or there are none any more.
function Corpses.bury()
	Corpses.clear()
	table.clear(have)
	table.clear(spare) -- (the next battle has its own kinds)
	pooled = 0
end

-- Someone to fill a mound with: whoever else fell, or fights, in this battle.
local function anyone(): any
	if #list > 0 then
		return list[math.random(#list)]
	end
	local one, n = nil, 0
	for _, b in BugView.blocks do
		local stats = b.kind and BugView.look(b) and BugView.look(b).stats
		if stats and not stats.girth and not stats.static then
			n += b.alive
			if math.random() * n < b.alive then -- (a big block's likelier)
				one = b
			end
		end
	end
	return one or example
end

-- How many frozen bodies fill corner `key`, at (x, z), and how many others lie on top of the pile there.
local function resting(key: number, x: number, z: number): (number, number)
	local fill, lying = 0, 0
	for _, sq in frozen(x, z, Surfaces.MOUND) do
		local b = sq.cold
		work += buffer.len(b) // COLD / 4
		for at = 0, buffer.len(b) - 1, COLD do
			if buffer.readu8(b, at + 69) // 4 % 2 == 1 then
				fill += if buffer.readu32(b, at + 64) == key then 1 else 0
			else
				local px, pz = buffer.readf32(b, at), buffer.readf32(b, at + 8)
				if Surfaces.corner(math.round(px / Surfaces.MOUND), math.round(pz / Surfaces.MOUND)) == key and Surfaces.rise(px, pz) - buffer.readf32(b, at + 48) < ON then
					lying += 1
				end
			end
		end
	end
	return fill, lying
end

-- Covers the pile about a corner in bodies, less those that lie on it already. False if it isn't done yet.
local function cover(key: number): boolean
	local x, z = (key // 8192 - 4096) * Surfaces.MOUND, (key % 8192 - 4096) * Surfaces.MOUND
	local cold, lying = resting(key, x, z)
	local there = fills[key] or {}
	local has, n = #there + cold, 0
	if Surfaces.heaps()[key] then
		local enough = COVER
		if Config.Corpses.limit then
			local far = (Surfaces.stand(0, x, z, 0) - workspace.CurrentCamera.CFrame.Position).Magnitude
			local _, _, _, most = limits()
			enough = if far > FAR then 0 elseif far > NEAR then FARTHER else COVER
			enough = math.min(enough, math.max(0, 2 * most - #list - filled + has))
		end
		for c in corners[key] or {} do
			if not c.fill and Surfaces.rise(c.floor.X, c.floor.Z) - c.born < ON then
				lying += 1
			end
		end
		n = math.min(math.max(has, enough - lying), enough) -- (none is taken away for a body that fell since)
	end
	if n == has then
		return true
	end
	wake(x, z, Surfaces.MOUND)
	there = fills[key] or {}
	while #there > n do
		drop(there[#there])
	end
	while #there < n do
		local one = if laid < LAID then anyone() else nil
		if not one then
			break
		end
		-- Round and round from the corner out, close enough to lie in each other.
		local out, turn = Surfaces.MOUND * 0.6 * math.sqrt((#there + 0.5) / COVER), key + #there * 2.4
		local c = {
			fill = key, kind = one.kind, ally = one.ally, gore = "", way = Vector3.zero, seed = key % 9973 * 64 + #there,
			floor = Surfaces.frame(0, x + math.cos(turn) * out, z + math.sin(turn) * out, 0),
			yaw = math.random() * 2 * math.pi, roll = math.random() * 2 * math.pi, over = 0, born = math.huge, settled = true, lift = 0,
		} :: any
		filled += 1
		enter(c)
		there = fills[key]
		wear(c)
	end
	return #there >= n
end

-- Looks at a square's frozen bodies, whose pile may have changed: they're thawed only if one of them has to move or go.
local one = {} :: any -- of them
local function stir(sq)
	local b = sq.cold
	if not b then
		return
	end
	work += buffer.len(b) // COLD / 2
	local heaps, moves = Surfaces.heaps(), false
	for at = 0, buffer.len(b) - 1, COLD do
		local fill = if buffer.readu8(b, at + 69) // 4 % 2 == 1 then buffer.readu32(b, at + 64) else nil
		if fill and not heaps[fill] then
			dirty[fill] = true
		end
		if moves then
			continue
		end
		local p = Vector3.new(buffer.readf32(b, at), buffer.readf32(b, at + 4), buffer.readf32(b, at + 8))
		if fill then
			local floor = floorUnder(p)
			moves = math.abs(floor.Y - p.Y) > 0.01 or floor.YVector:Dot(Vector3.new(buffer.readf32(b, at + 24), buffer.readf32(b, at + 28), buffer.readf32(b, at + 32))) < 0.9999
		else
			local rise = Surfaces.rise(p.X, p.Z)
			one.kind, one.over, one.born = buffer.readu8(b, at + 68), buffer.readf32(b, at + 44), buffer.readf32(b, at + 48)
			moves = rise < one.born - 0.05 or deep(one, rise)
		end
	end
	if moves then
		thaw(sq)
		for c in sq.bodies do
			unsettled[c.corner] = true
		end
	end
end

-- The pile rose or fell about some corners: they're to be looked at, and covered again.
local mounds = 0
local function disturbed()
	if Surfaces.moundTurn > mounds + 1 then -- (one was missed)
		for _, sq in squares do
			stale[sq] = sq.cold and true or nil
		end
		for k in corners do
			unsettled[k] = true
		end
		for k in Surfaces.heaps() do
			dirty[k] = true
		end
		for k in fills do
			dirty[k] = true
		end
	else
		for k in Surfaces.moundChanged do
			dirty[k] = true
			for _, sq in frozen((k // 8192 - 4096) * Surfaces.MOUND, (k % 8192 - 4096) * Surfaces.MOUND, 1.5 * Surfaces.MOUND) do
				stale[sq] = true
			end
			for i = -1, 1 do
				for j = -1, 1 do
					unsettled[k + i * 8192 + j] = true
				end
			end
		end
	end
	mounds = Surfaces.moundTurn
end

-- The bodies there, a bit a frame: those that only fill it go with its surface. The rest stay where they fell, under those that fell since,
-- but none hangs over it, and those too deep to show go.
local function settle()
	for sq in stale do
		if work >= WORK then
			return
		end
		stale[sq] = nil
		stir(sq)
	end
	for k in unsettled do
		if work >= WORK then
			break
		end
		unsettled[k] = nil
		for c in table.clone(corners[k] or {}) do
			work += 1
			if c.fill then
				local floor = floorUnder(c.floor.Position)
				if floor ~= c.floor then
					c.floor = floor
					moved(c)
				end
				continue
			end
			local rise = Surfaces.rise(c.floor.X, c.floor.Z)
			if rise < c.born - 0.05 then
				c.born, c.over, c.floor, c.settled = rise, 0, floorUnder(c.floor.Position), true
				moved(c)
			elseif deep(c, rise) then
				drop(c, true)
			end
		end
	end
	move() -- (now: a part of one that goes may be another's before the frame is out)
end

-- Which squares are near: the nearest first, as many bodies as ever were, and more while they have few triangles between them.
local function look(eye: Vector3)
	local whole, more, triangles, most = limits()
	if Config.Corpses.limit then
		thawAll()
	end
	if #list > most then -- the furthest go
		local far = table.clone(list)
		for _, c in far do
			c.far = (c.floor.Position - eye).Magnitude
		end
		table.sort(far, function(a, b)
			return a.far > b.far
		end)
		for i = 1, #list - most do
			drop(far[i])
		end
	end
	local near = {}
	for _, sq in squares do
		sq.far = (sq.at - eye).Magnitude
		sq.want = "far"
		if sq.far < NEAR * (if sq.tier == "far" then 1 else STAYS) then
			table.insert(near, sq)
		end
	end
	table.sort(near, function(a, b)
		return a.far < b.far
	end)
	local n, has = 0, 0
	for _, sq in near do
		sq.want = if n < whole then "full" elseif n < whole + more or has < triangles then "near" else "far"
		n += sq.n
		has += sq.triangles
	end
	for _, sq in squares do
		if sq.want ~= sq.tier then
			sq.tier = sq.want
			thaw(sq)
			for _, m in sq.merged do
				if sq.tier == "far" and not m.wrong then
					m.part.Parent = folder
				end
			end
			for c in sq.bodies do
				wait(c)
			end
		end
	end
	if Config.Corpses.limit then
		for k in Surfaces.heaps() do
			dirty[k] = true
		end
	end
end

local looked, eyed, tried = 0, Vector3.zero, 0
RunService.Heartbeat:Connect(function()
	local now = os.clock()
	if mounds ~= Surfaces.moundTurn then
		disturbed()
	end
	settle()
	if now - looked >= RATE and next(squares) then
		local eye = workspace.CurrentCamera.CFrame.Position
		if changed or Config.Corpses.limit or (eye - eyed).Magnitude > MOVED then
			looked, eyed, changed = now, eye, false
			look(eye)
		end
	end
	while laid < LAID and first <= last do
		local c = waiting[first]
		waiting[first] = nil
		first += 1
		if not c.gone and not flying[c] then -- (one in the air is laid again where it lands)
			wear(c)
		end
	end
	if first > last then
		first, last = 1, 0
	end
	if next(dirty) and now >= tried and not next(stale) and not next(unsettled) then
		for k in dirty do
			if laid >= LAID or work >= WORK then
				break
			elseif cover(k) then
				dirty[k] = nil
			elseif laid < LAID then -- nobody to cover it with yet
				tried = now + 0.5
				break
			end
		end
	end
	for c, at in flying do
		local t = now - at
		local to = {}
		for i in ipairs(c.shape) do
			to[i] = arc(c.from[i], c.rest[i], c.times[i], t)
		end
		put(c, c.shape, to)
		if t >= c.time then
			c.settled, c.from, c.times, flying[c] = true, nil, nil, nil
			wait(c) -- (its square may be another tier by now)
		end
	end
	move()
	laid, work = 0, 0
	fuseFar(now)
	if _G.cprofAdd then
		_G.cprofAdd("Corpses", os.clock() - now) -- (and the first of a merge's slices: the rest are Corpses.merge)
	end
end)

-- Turned on or off: those that were cut or smashed are laid again, and the blood comes or goes.
player:GetAttributeChangedSignal("Gore"):Connect(function()
	thawAll()
	for _, c in list do
		spoil(c)
		bleed(c)
		if c.gore ~= "" then
			c.settled, flying[c] = true, nil
			wait(c)
		end
	end
end)

-- The server's meshes, as each kind's are made.
local function came(f: Instance)
	while #f:GetDescendants() < (f:GetAttribute("Count") or math.huge) do
		task.wait()
	end
	if f.Name == "Blood" then
		for _, q in f:GetChildren() do
			bloods[q.Name] = q :: BasePart
			q:SetAttribute("Pattern", q.Name)
			q.Name = "Pool"
		end
		return
	end
	local h = { own = f:GetAttribute("Own"), triangles = f:GetAttribute("Triangles"), light = f:GetAttribute("Light") } :: any
	for i = 1, #f:GetChildren() do
		local piece = f:FindFirstChild(tostring(i)) :: Instance
		local all = {}
		for _, q in piece:GetChildren() do
			table.insert(all, { part = q, cf = q:GetAttribute("At"), team = q.Name == "Banner" or q.Name == "TeamBand" })
		end
		h[i] = { main = { cf = piece:GetAttribute("Main"), size = piece:GetAttribute("Size") }, parts = all }
	end
	baked[f.Name] = h
	local kind, how, tier = f.Name:match("^(%d+) (%a*) (%a+)$")
	for _, was in if tier == "far" then { "far" } else { "full", "near" } do
		local key = `{kind} {how} {was}`
		for _, piece in ipairs(own[key] or {}) do
			for _, p in piece.parts do
				retired[p.part] = true
				for _, q in spare[p.part] or {} do
					pooled -= 1
					q:Destroy()
				end
				spare[p.part] = nil
			end
		end
		own[key] = nil
	end
	local id = tonumber(kind)
	for _, sq in squares do
		for c in sq.bodies do
			if c.kind == id then
				sq.triangles -= c.triangles
				c.triangles = trianglesOf(c)
				sq.triangles += c.triangles
				if not c.chunk then
					sq.fresh += 1
				end
				wait(c)
			end
		end
	end
	changed = true
end
task.spawn(function()
	local bank = ReplicatedStorage:WaitForChild("CorpseMeshes")
	bank.ChildAdded:Connect(came)
	for _, f in bank:GetChildren() do
		task.spawn(came, f)
	end
end)

workspace:WaitForChild("Bugs"):GetAttributeChangedSignal("Cleared"):Connect(Corpses.clear)
local ask = ReplicatedStorage:WaitForChild("Bodies") :: RemoteEvent
for _, what in { "Mode", "Revelation", "InHub" } do -- it goes elsewhere, or comes back: what lies there now
	player:GetAttributeChangedSignal(what):Connect(function()
		Corpses.clear()
		ask:FireServer()
	end)
end
ask:FireServer()

return Corpses
