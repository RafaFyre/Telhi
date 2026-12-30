-- Fuses the bodies of dead bugs into a few meshes each, for the clients to lay (client Corpses.luau): a part for each surface a piece has, not one for
-- each of its hundred parts. On the server for the reason the Shellrazers are: a player's device has little room for EditableMeshes
-- (Shared/ShellrazerMeshes.luau). Only the kinds that take the field are made, a few milliseconds a frame; cut and smashed ones once one falls that way.
-- What a piece is comes from Shared/CorpseShapes.luau. A kind that isn't ready, or can't be made, is laid part by part, as the clients can by themselves.
-- In ReplicatedStorage.CorpseMeshes: a folder "<kind> <how> <near or far>" each, with a folder for every piece. A far one has the attribute Light, too:
-- the light version that the clients merge (Shared/BodyLight.luau).
local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local BugNet = require(Shared.BugNet)
local Units = require(Shared.Units)
local Shapes = require(Shared.CorpseShapes)
local Light = require(Shared.BodyLight)

local Bake = {}

local SLICE = 0.002 -- seconds of a frame it works for
local TRIANGLES, VERTICES = 20000, 60000 -- the most Roblox lets a mesh have
local TEAM = { Banner = true, TeamBand = true } -- parts in their team's colours: each client's to paint, so both teams share the rest
local WET = { Eye = true, Pupil = true, Blood = true } -- small and glossy: they take the finish of the body they're on, or they'd be a mesh of their own
local KEPT = 20 -- seconds with nothing to make before the shapes and pictures read are let go: they're hundreds of MB, and can be read again
local SPLATS, SPOTS = 4, 6 -- patterns of blood, and spots in each

local bank = Instance.new("Folder")
bank.Name = "CorpseMeshes"
bank.Parent = ReplicatedStorage

local since = 0
local function breathe()
	if os.clock() - since > SLICE then
		if _G.profAdd then
			_G.profAdd("CorpseBake", os.clock() - since) -- (what Roblox takes to read or make a mesh or picture counts too)
		end
		task.wait()
		since = os.clock()
	end
end

-- A shape: v, n, u, c its vertices, normals, UVs and colours (c nil: white), and three of each a triangle, by their places in those: tv, tn, tu, tc.
-- middle and size: the box round it.
local function measured(g)
	local low, high = Vector3.one * math.huge, Vector3.one * -math.huge
	for _, p in g.v do
		low, high = low:Min(p), high:Max(p)
	end
	g.middle, g.size = (low + high) / 2, high - low
	return g
end

-- Flat faces, each a ring of corners as seen from outside it, counterclockwise.
local function faceted(faces: { { Vector3 } })
	local g = { v = {}, n = {}, u = { Vector2.zero }, tv = {}, tn = {}, tu = {} } :: any
	for _, ring in faces do
		local first = #g.v
		table.move(ring, 1, #ring, first + 1, g.v)
		table.insert(g.n, (ring[2] - ring[1]):Cross(ring[3] - ring[1]).Unit)
		for k = 3, #ring do
			for _, i in { 1, k - 1, k } do
				table.insert(g.tv, first + i)
				table.insert(g.tn, #g.n)
				table.insert(g.tu, 1)
			end
		end
	end
	return measured(g)
end

local shapes = {
	Block = function()
		local faces = {}
		for _, n in { Vector3.xAxis, Vector3.yAxis, Vector3.zAxis, -Vector3.xAxis, -Vector3.yAxis, -Vector3.zAxis } do
			local a = (if math.abs(n.Y) > 0.5 then Vector3.xAxis else Vector3.yAxis) / 2
			local b = n:Cross(a)
			table.insert(faces, { n / 2 - a - b, n / 2 + a - b, n / 2 + a + b, n / 2 - a + b })
		end
		return faceted(faces)
	end,
	Cylinder = function() -- lies along X
		local faces, ends = {}, { {}, {} }
		for k = 0, 15 do
			local p, q = k * math.pi / 8, (k + 1) * math.pi / 8
			local a, b = Vector3.new(0, math.cos(p), math.sin(p)) / 2, Vector3.new(0, math.cos(q), math.sin(q)) / 2
			local out = Vector3.xAxis / 2
			table.insert(faces, { a - out, b - out, b + out, a + out })
			table.insert(ends[1], a + out)
			table.insert(ends[2], 1, a - out)
		end
		table.insert(faces, ends[1])
		table.insert(faces, ends[2])
		return faceted(faces)
	end,
	Wedge = function() -- its back (+Z) upright, sloping down to its front
		local function p(x, y, z)
			return Vector3.new(x, y, z) / 2
		end
		return faceted({
			{ p(-1, -1, -1), p(1, -1, -1), p(1, -1, 1), p(-1, -1, 1) },
			{ p(-1, -1, 1), p(1, -1, 1), p(1, 1, 1), p(-1, 1, 1) },
			{ p(-1, 1, 1), p(1, 1, 1), p(1, -1, -1), p(-1, -1, -1) },
			{ p(1, -1, -1), p(1, 1, 1), p(1, -1, 1) },
			{ p(-1, -1, -1), p(-1, -1, 1), p(-1, 1, 1) },
		})
	end,
	Ball = function()
		local ROUND, UP = 16, 10
		local g = { v = {}, n = {}, u = { Vector2.zero }, tv = {}, tn = {}, tu = {} } :: any
		for j = 0, UP do
			for i = 0, ROUND - 1 do
				local a, b = i * 2 * math.pi / ROUND, j * math.pi / UP
				local n = Vector3.new(math.cos(a) * math.sin(b), -math.cos(b), math.sin(a) * math.sin(b))
				table.insert(g.v, n / 2)
				table.insert(g.n, n)
			end
		end
		for j = 0, UP - 1 do
			for i = 0, ROUND - 1 do
				local a, b = j * ROUND + i + 1, j * ROUND + (i + 1) % ROUND + 1
				local c, d = a + ROUND, b + ROUND
				for _, t in { if j > 0 then { a, d, b } else false, if j < UP - 1 then { a, c, d } else false } :: { any } do
					if t then
						for _, k in t do
							table.insert(g.tv, k)
							table.insert(g.tn, k)
							table.insert(g.tu, 1)
						end
					end
				end
			end
		end
		return measured(g)
	end,
}

local read = {} :: { [string]: any } -- shapes read so far: by mesh, or by a primitive's name
local function primitive(name: string)
	read[name] = read[name] or shapes[name]()
	return read[name]
end

-- An uploaded mesh's shape.
local function meshOf(id: string)
	if read[id] then
		return read[id]
	end
	local mesh = assert(AssetService:CreateEditableMeshAsync(Content.fromUri(id)), "no room to read " .. id)
	local g = { v = {}, n = {}, u = {}, c = {}, tv = {}, tn = {}, tu = {}, tc = {} } :: any
	local ok, why = pcall(function()
		local at = {}
		for _, id in mesh:GetVertices() do
			table.insert(g.v, mesh:GetPosition(id))
			at[id] = #g.v
			breathe()
		end
		local ns, us, cs = {}, {}, {}
		local function place(seen, out, id, value)
			if not seen[id] then
				table.insert(out, value)
				seen[id] = #out
			end
			return seen[id]
		end
		for _, f in mesh:GetFaces() do
			local vs, fn, fu, fc = mesh:GetFaceVertices(f), mesh:GetFaceNormals(f), mesh:GetFaceUVs(f), mesh:GetFaceColors(f)
			for k = 3, #vs do -- (a face can have four corners)
				for _, i in { 1, k - 1, k } do
					table.insert(g.tv, at[vs[i]])
					table.insert(g.tn, place(ns, g.n, fn[i], mesh:GetNormal(fn[i]) or Vector3.yAxis))
					table.insert(g.tu, place(us, g.u, fu[i], mesh:GetUV(fu[i]) or Vector2.zero))
					table.insert(g.tc, place(cs, g.c, fc[i], mesh:GetColor(fc[i]) or Color3.new(1, 1, 1)))
				end
			end
			breathe()
		end
	end)
	mesh:Destroy()
	assert(ok, why)
	read[id] = measured(g)
	if _G.profAdd then _G.bakeTris = (_G.bakeTris or 0) + #g.tv // 3 end -- PROF (MemProf.luau)
	return read[id]
end

local function over(a: number, b: number): number
	return if b > 1e-6 then a / b else 1
end

-- A part's shape, and how it's scaled about which point of it, and moved, to be the part. nil for one that can't be fused.
local function shapeOf(q: BasePart): (any, Vector3, Vector3, Vector3)
	local mesh = q:FindFirstChildOfClass("SpecialMesh")
	if mesh then
		if mesh.MeshType == Enum.MeshType.FileMesh then
			return meshOf(mesh.MeshId), mesh.Scale, Vector3.zero, mesh.Offset
		end
		local name = if mesh.MeshType == Enum.MeshType.Sphere then "Ball" elseif mesh.MeshType == Enum.MeshType.Cylinder then "Cylinder" elseif mesh.MeshType == Enum.MeshType.Brick then "Block" else nil
		return name and primitive(name), q.Size * mesh.Scale, Vector3.zero, mesh.Offset
	elseif q.ClassName == "MeshPart" then
		local g = meshOf((q :: MeshPart).MeshId)
		return g, Vector3.new(over(q.Size.X, g.size.X), over(q.Size.Y, g.size.Y), over(q.Size.Z, g.size.Z)), g.middle, Vector3.zero
	elseif q.ClassName == "WedgePart" then
		return primitive("Wedge"), q.Size, Vector3.zero, Vector3.zero
	elseif q.ClassName == "Part" then
		local shape = (q :: Part).Shape
		if shape == Enum.PartType.Ball then
			return primitive("Ball"), Vector3.one * math.min(q.Size.X, q.Size.Y, q.Size.Z), Vector3.zero, Vector3.zero
		end
		local name = if shape == Enum.PartType.Cylinder then "Cylinder" elseif shape == Enum.PartType.Wedge then "Wedge" elseif shape == Enum.PartType.Block then "Block" else nil
		return name and primitive(name), q.Size, Vector3.zero, Vector3.zero
	end
	return nil, Vector3.one, Vector3.zero, Vector3.zero
end

local function twoSided(q: any): boolean -- (asked for with care: not every version of Roblox lets a script read it)
	local ok, both = pcall(function()
		return q.DoubleSided
	end)
	return ok and both == true
end

local function uri(content): string
	return if content and content.Uri then tostring(content.Uri) else "" -- (one with no picture has a content, but no Uri)
end

-- What a part's surface is made of: parts with the same can be one mesh, whatever their colours. And whether it's plain, with no picture on it.
local function surfaceOf(q: BasePart): (string, boolean)
	local skin = q:FindFirstChildOfClass("SurfaceAppearance") :: any
	local mesh = q:FindFirstChildOfClass("SpecialMesh")
	local picture = if skin then `{uri(skin.ColorMapContent)} {uri(skin.NormalMapContent)} {uri(skin.RoughnessMapContent)} {uri(skin.MetalnessMapContent)} {tostring(skin.AlphaMode)} {tostring(skin.Color)}`
		elseif q.ClassName == "MeshPart" then (q :: MeshPart).TextureID
		elseif mesh then mesh.TextureId or ""
		else ""
	local see = math.round(q.Transparency * 100)
	return `{picture}|{tostring(q.Material)}|{see}|{q.ClassName == "MeshPart" and twoSided(q)}`, picture == "" and see == 0
end

-- The parts of a piece in lists that can each be one mesh: { parts, team = its name if it's in the team's colours }.
local function sorted(parts: { any }): { any }
	local groups, by, wet, plain = {}, {}, {}, nil
	local function add(key: string, p, team: string?)
		local g = by[key]
		if not g then
			g = { parts = {}, team = team, key = key }
			by[key] = g
			table.insert(groups, g)
		end
		table.insert(g.parts, p)
		return g
	end
	for _, p in parts do
		local q = p.part
		local key, bare = surfaceOf(q)
		if TEAM[q.Name] then
			add(q.Name .. key, p, q.Name)
		elseif bare and WET[q.Name] then
			table.insert(wet, p)
		else
			local g = add(key, p)
			if bare and (not plain or #g.parts > #plain.parts) then
				plain = g
			end
		end
	end
	for _, p in wet do
		if plain then
			table.insert(plain.parts, p)
		else
			add(surfaceOf(p.part), p)
		end
	end
	return groups
end

-- A mesh of `all`, a list of { shape, scale, middle, offset, cf, color }. Gives the part, and where its middle is.
local function made(all: { any }): (MeshPart, Vector3)
	local mesh = assert(AssetService:CreateEditableMesh(), "no room for a mesh")
	local low, high = Vector3.one * math.huge, Vector3.one * -math.huge
	local ok, result = pcall(function()
		for _, a in all do
			for _, v in a.g.v do
				local p = a.cf * ((v - a.middle) * a.scale + a.offset)
				low, high = low:Min(p), high:Max(p)
			end
			breathe()
		end
		local center = (low + high) / 2
		local colors = {}
		local function dye(c: Color3): number
			local hex = c:ToHex()
			colors[hex] = colors[hex] or mesh:AddColor(c, 1)
			return colors[hex]
		end
		for _, a in all do
			local g, vs, ns, us, cs = a.g, {}, {}, {}, {}
			for i, v in g.v do
				vs[i] = mesh:AddVertex(a.cf * ((v - a.middle) * a.scale + a.offset) - center)
				breathe()
			end
			for i, n in g.n do
				ns[i] = mesh:AddNormal(a.cf:VectorToWorldSpace(n / a.scale:Max(Vector3.one * 1e-4)).Unit)
			end
			for i, u in g.u do
				us[i] = mesh:AddUV(u)
			end
			for i, c in g.c or {} do
				cs[i] = dye(Color3.new(c.R * a.color.R, c.G * a.color.G, c.B * a.color.B))
			end
			local one = dye(a.color)
			for i = 1, #g.tv, 3 do
				local va, vb, vc = vs[g.tv[i]], vs[g.tv[i + 1]], vs[g.tv[i + 2]]
				if va ~= vb and vb ~= vc and va ~= vc then
					local f = mesh:AddTriangle(va, vb, vc)
					mesh:SetFaceNormals(f, { ns[g.tn[i]], ns[g.tn[i + 1]], ns[g.tn[i + 2]] })
					mesh:SetFaceUVs(f, { us[g.tu[i]], us[g.tu[i + 1]], us[g.tu[i + 2]] })
					mesh:SetFaceColors(f, if g.tc then { cs[g.tc[i]], cs[g.tc[i + 1]], cs[g.tc[i + 2]] } else { one, one, one })
				end
				breathe()
			end
		end
		local how, content = AssetService:CreateDataModelContentAsync(Content.fromObject(mesh))
		assert(how == Enum.CreateContentResult.Success, "mesh bake failed: " .. tostring(how))
		return AssetService:CreateMeshPartAsync(content, { CollisionFidelity = Enum.CollisionFidelity.Box })
	end)
	mesh:Destroy() -- (what was made of it stays)
	since = os.clock()
	assert(ok, result)
	return result, (low + high) / 2
end

local warned = {} :: { [string]: boolean }
local function complain(what: string, why: any, merging: boolean?)
	local text = tostring(why)
	if not warned[text] then
		warned[text] = true
		warn(if merging then `Telhi: the far bodies of {what} aren't merged: {text}` else `Telhi: the bodies of {what} aren't fused, so they're laid part by part: {text}`)
	end
end

-- Meshes made so far, by all that's in them: units that share a body, or a weapon, share its meshes.
local fused = {} :: { [string]: any }
local function print3(v: Vector3): string
	return string.format("%.3f,%.3f,%.3f", v.X, v.Y, v.Z)
end

-- Puts a group's meshes in `into`, each with where it goes ("At"). Gives how many triangles they have.
local function fuse(group, into: Instance, what: string): number
	local names = { group.key }
	for _, p in group.parts do
		local q, mesh = p.part, p.part:FindFirstChildOfClass("SpecialMesh")
		table.insert(names, `{q.ClassName} {q.ClassName == "MeshPart" and q.MeshId} {q.ClassName == "Part" and tostring(q.Shape)} {mesh and tostring(mesh.MeshType) .. tostring(mesh.MeshId) .. print3(mesh.Scale)} {print3(q.Size)} {print3(p.cf.Position)} {print3(p.cf.XVector)} {print3(p.cf.YVector)} {q.Color:ToHex()}`)
	end
	local key = table.concat(names, ";")
	local out = fused[key]
	if not out then
		out = { triangles = 0 }
		local ok, why = pcall(function()
			local lists, vertices, triangles = { {} }, 0, 0
			for _, p in group.parts do
				local g, scale, middle, offset = shapeOf(p.part)
				assert(g, "a " .. p.part.ClassName .. " can't be fused")
				local v, t = #g.v, #g.tv // 3
				if vertices + v > VERTICES or triangles + t > TRIANGLES then
					table.insert(lists, {})
					vertices, triangles = 0, 0
				end
				vertices += v
				triangles += t
				out.triangles += t
				table.insert(lists[#lists], { g = g, scale = scale, middle = middle, offset = offset, cf = p.cf, color = if group.team then Color3.new(1, 1, 1) else p.part.Color })
			end
			for _, all in lists do
				local q, at = made(all)
				local like = group.parts[1].part
				Shapes.still(q)
				q.Name = group.team or "Fused"
				q.Color, q.Material, q.Transparency = Color3.new(1, 1, 1), like.Material, like.Transparency
				if like.ClassName == "MeshPart" then
					q.TextureID = like.TextureID
					if twoSided(like) then
						q.DoubleSided = true
					end
				end
				local skin = like:FindFirstChildOfClass("SurfaceAppearance")
				if skin then
					skin:Clone().Parent = q
				end
				q:SetAttribute("At", CFrame.new(at))
				table.insert(out, q)
			end
		end)
		if not ok then -- as they are, then
			complain(what, why)
			table.clear(out)
			out.triangles = 0
			for _, p in group.parts do
				local q = p.part:Clone()
				q:SetAttribute("At", p.cf)
				table.insert(out, q)
				out.triangles += 200
			end
		end
		fused[key] = out
	end
	for _, q in ipairs(out) do
		q:Clone().Parent = into
	end
	return out.triangles
end

-- A picture, made small: what its colour is about (u, v), and how much of it covers what's under it.
local SMALL = 64
local pictures = {} :: { [string]: any }
local function pictureOf(id: string): (Vector2) -> (Color3, number)
	if pictures[id] then
		return pictures[id]
	end
	local image = assert(AssetService:CreateEditableImageAsync(Content.fromUri(id)), "no room to read " .. id)
	local wide, high = image.Size.X, image.Size.Y
	local ok, pixels = pcall(function()
		return image:ReadPixelsBuffer(Vector2.zero, image.Size)
	end)
	image:Destroy()
	assert(ok, pixels)
	local small = {}
	for y = 0, SMALL - 1 do
		for x = 0, SMALL - 1 do
			local r, g, b, a = 0, 0, 0, 0
			for i = 0, 3 do -- (16 pixels of each square, evenly)
				for j = 0, 3 do
					local at = ((y + (i + 0.5) / 4) / SMALL * high // 1 * wide + (x + (j + 0.5) / 4) / SMALL * wide // 1) * 4
					r += buffer.readu8(pixels, at)
					g += buffer.readu8(pixels, at + 1)
					b += buffer.readu8(pixels, at + 2)
					a += buffer.readu8(pixels, at + 3)
				end
			end
			small[y * SMALL + x] = { Color3.new(r / 4080, g / 4080, b / 4080), a / 4080 }
			breathe()
		end
	end
	pictures[id] = function(uv)
		local s = small[(uv.Y % 1) * SMALL // 1 * SMALL + (uv.X % 1) * SMALL // 1]
		return s[1], s[2]
	end
	return pictures[id]
end

-- The light version of a far body's pieces, as text.
local function lightOf(pieces): string
	local all, by = {}, {}
	for i, piece in ipairs(pieces) do
		by[i] = {}
		for _, p in piece.parts do
			local q = p.part
			local g, scale, middle, offset = shapeOf(q)
			assert(g, "a " .. q.ClassName .. " can't be merged")
			local skin, mesh = q:FindFirstChildOfClass("SurfaceAppearance") :: any, q:FindFirstChildOfClass("SpecialMesh")
			local id = if skin then uri(skin.ColorMapContent) elseif q.ClassName == "MeshPart" then q.TextureID elseif mesh then mesh.TextureId or "" else ""
			local picture = id ~= "" and pictureOf(id)
			local one = { v = {}, t = g.tv, c = {}, team = if TEAM[q.Name] then Light.TEAM[q.Name] else nil }
			for k, v in g.v do
				one.v[k] = p.cf * ((v - middle) * scale + offset)
				breathe()
			end
			for k in g.tv do
				local c = if g.tc then g.c[g.tc[k]] else Color3.new(1, 1, 1)
				c = Color3.new(c.R * q.Color.R, c.G * q.Color.G, c.B * q.Color.B)
				if picture then
					local over, much = picture(g.u[g.tu[k]])
					c = c:Lerp(over, much)
				end
				one.c[k] = c
				breathe()
			end
			table.insert(all, one)
			table.insert(by[i], #all)
		end
	end
	Light.thin(all, breathe)
	for _, parts in by do
		for k, n in parts do
			parts[k] = all[n]
		end
	end
	return Light.write(by)
end

local function publish(folder: Folder)
	folder:SetAttribute("Count", #folder:GetDescendants()) -- (a client may see the folder before what's in it)
	folder.Parent = bank
end

local function body(kind: number, how: string, far: boolean)
	local stats = BugNet.kinds[kind]
	local pieces = Shapes.pieces(Units.build(stats), how, if far then "far" else "full")
	local folder = Instance.new("Folder")
	folder.Name = `{kind} {how} {if far then "far" else "near"}`
	if far then
		local ok, light = pcall(lightOf, pieces)
		if ok then
			folder:SetAttribute("Light", light)
		else
			complain(stats.name, light, true)
		end
	end
	local triangles = 0
	for i, piece in ipairs(pieces) do
		local f = Instance.new("Folder")
		f.Name = tostring(i)
		f:SetAttribute("Main", piece.main.cf)
		f:SetAttribute("Size", piece.main.size)
		f.Parent = folder
		for _, group in sorted(piece.parts) do
			triangles += fuse(group, f, stats.name)
		end
	end
	folder:SetAttribute("Own", pieces.own)
	folder:SetAttribute("Triangles", triangles)
	publish(folder)
end

-- The blood round one that's cut or smashed: a pool a stud wide with spots of it thrown towards +Z, for the clients to stretch.
local function blood()
	local folder = Instance.new("Folder")
	folder.Name = "Blood"
	for n = 1, SPLATS do
		local random, faces, light = Random.new(n), {}, { v = {}, c = {}, t = {} }
		for i = 0, SPOTS do
			local at, wide = Vector3.zero, 1
			if i > 0 then
				local turn = random:NextNumber(0, 2 * math.pi)
				wide = math.min(random:NextNumber(0.12, 0.45), 0.21)
				at = Vector3.zAxis * random:NextNumber(0, 0.5) + Vector3.new(math.cos(turn), 0, math.sin(turn)) * random:NextNumber(0.4, 0.65)
			end
			local ring = {}
			for k = 0, 23 do
				local a = k * math.pi / 12
				table.insert(ring, at + Vector3.new(math.sin(a), 0, math.cos(a)) * wide / 2)
			end
			table.insert(faces, ring)
			local first, step = #light.v, if i == 0 then 3 else 6 -- (8 corners the pool, 4 a spot)
			for k = 1, 24, step do
				table.insert(light.v, ring[k])
				table.insert(light.c, Shapes.BLOOD)
			end
			for k = 3, 24 // step do
				for _, c in { 1, k - 1, k } do
					table.insert(light.t, first + c)
				end
			end
		end
		local q, at = made({ { g = faceted(faces), scale = Vector3.one, middle = Vector3.zero, offset = Vector3.zero, cf = CFrame.identity, color = Color3.new(1, 1, 1) } })
		Shapes.still(q)
		q.Name, q.Color, q.Material = tostring(n), Shapes.BLOOD, Enum.Material.SmoothPlastic
		q:SetAttribute("At", at)
		q:SetAttribute("Light", Light.write({ { light } }))
		q.Parent = folder
	end
	publish(folder)
end

local queue, asked, working = {} :: { any }, {} :: { [string]: boolean }, false
local turns = 0 -- jobs ever asked for
local function ask(key: string, what: string, f: () -> ())
	if asked[key] then
		return
	end
	asked[key] = true
	table.insert(queue, { what, f })
	turns += 1
	if working then
		return
	end
	working = true
	task.spawn(function()
		task.wait() -- (not in the middle of whatever asked)
		since = os.clock()
		while queue[1] do
			local job = table.remove(queue, 1) :: any
			local ok, why = pcall(job[2])
			if not ok then
				complain(job[1], why)
			end
			breathe()
		end
		working = false
		local done = turns
		task.wait(KEPT)
		if not working and turns == done then
			table.clear(read)
			table.clear(pictures)
		end
	end)
end

local kinds, ways = {} :: { number }, {} :: { string } -- the kinds that took the field, and the ways any was cut or smashed

local function both(kind: number, how: string)
	for _, far in { true, false } do
		ask(`{kind} {how} {far}`, BugNet.kinds[kind].name, function()
			body(kind, how, far)
		end)
	end
end

-- A bug of this kind takes the field.
local seen = {} :: { [number]: boolean }
function Bake.want(kind: number)
	if seen[kind] then
		return
	end
	seen[kind] = true
	local stats = BugNet.kinds[kind]
	if stats.girth or stats.static then -- (those leave no body)
		return
	end
	table.insert(kinds, kind)
	both(kind, "")
	for _, how in ways do
		both(kind, how)
	end
end

-- One was cut or smashed: more will be.
function Bake.gore(how: string)
	if how == "" or table.find(ways, how) then
		return
	end
	table.insert(ways, how)
	ask("blood", "the dead", blood)
	for _, kind in kinds do
		both(kind, how)
	end
end

return Bake
