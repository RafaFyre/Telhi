-- Builds the world map's countries, borders, roads, mountain wall and fog (AtlasMeshes, from tools/build-atlas-land.py) into plain MeshParts
-- once, in ReplicatedStorage.AtlasMeshes, for every player's map (client/AtlasView.luau). On the server for the reason
-- the Shellrazers are: a player's device has little room for EditableMeshes (Shared/ShellrazerMeshes.luau).
if require(script.Parent.Cities).waitKind() ~= "lobby" then
	return -- only a lobby has the menu that opens the map
end

local assets = game:GetService("AssetService")

local HALF = 864 -- studs from the map's middle to its edge

local function bake(name: string, data): MeshPart
	local mesh = assert(assets:CreateEditableMesh(), "EditableMesh budget exhausted")
	local ok, part, middle = pcall(function()
		local v, t = data.v, data.t
		local function n(s: string, at: number): number
			return tonumber(string.sub(s, at, at + 3), 16) :: number
		end
		local points, low, high = table.create(#v // 14), Vector3.one * math.huge, Vector3.one * -math.huge
		for at = 1, #v, 14 do
			local p = Vector3.new(n(v, at) / 32 - HALF, n(v, at + 8) / 256, n(v, at + 4) / 32 - HALF)
			table.insert(points, p)
			low, high = low:Min(p), high:Max(p)
		end
		local center = (low + high) / 2
		local ids = table.create(#points)
		for i, p in points do
			ids[i] = mesh:AddVertex(p - center)
		end
		local colors = {}
		for i, hex in data.colors do
			colors[i] = mesh:AddColor(Color3.fromHex(hex), 1)
		end
		if #colors == 1 then
			colors[2] = mesh:AddColor(Color3.fromHex(data.colors[1]):Lerp(Color3.new(), 0.42), 1) -- a country darkens toward its borders
		end
		local shades = table.create(#points)
		for i = 1, #points do
			shades[i] = colors[(tonumber(string.sub(v, i * 14 - 1, i * 14), 16) :: number) + 1]
		end
		local up = mesh:AddNormal(Vector3.yAxis) -- the map's flat layers are all lit alike, like ink on a map
		local wall, soft = data.kind == "wall", data.kind == "fog" or data.kind == "veil"
		local function cross(a: number, b: number, c: number): Vector3
			return (points[b] - points[a]):Cross(points[c] - points[a])
		end
		local round = {} -- the fog's own normals, a corner's the mean of its faces'
		if soft then
			local sum = table.create(#points, Vector3.zero)
			for at = 1, #t, 12 do
				local a, b, c = n(t, at) + 1, n(t, at + 4) + 1, n(t, at + 8) + 1
				local face = cross(a, b, c)
				sum[a] += face
				sum[b] += face
				sum[c] += face
			end
			for i, s in sum do
				round[i] = mesh:AddNormal(s.Unit)
			end
		end
		for at = 1, #t, 12 do
			local a, b, c = n(t, at) + 1, n(t, at + 4) + 1, n(t, at + 8) + 1
			local face = mesh:AddTriangle(ids[a], ids[b], ids[c])
			local flat = if wall then mesh:AddNormal(cross(a, b, c).Unit) else up -- the mountains are faceted
			mesh:SetFaceNormals(face, if soft then { round[a], round[b], round[c] } else { flat, flat, flat })
			mesh:SetFaceColors(face, { shades[a], shades[b], shades[c] })
		end
		local result, content = assets:CreateDataModelContentAsync(Content.fromObject(mesh))
		assert(result == Enum.CreateContentResult.Success, "mesh bake failed: " .. tostring(result))
		return assets:CreateMeshPartAsync(content, { CollisionFidelity = Enum.CollisionFidelity.Box }), center
	end)
	mesh:Destroy()
	assert(ok, name .. ": " .. tostring(part))
	part.Name = name
	part.Anchored, part.CanCollide, part.CanTouch, part.CanQuery, part.CastShadow = true, false, false, false, false
	part.Color, part.Material = Color3.new(1, 1, 1), Enum.Material.SmoothPlastic
	part.Transparency = if data.kind == "nation" then 0.22 elseif data.kind == "ruin" then 0.38 elseif data.kind == "fog" then 0.04 elseif data.kind == "veil" then 0.6 else 0
	part.Position = middle
	part:SetAttribute("Kind", data.kind)
	return part
end

local bank = Instance.new("Folder")
bank.Name = "AtlasMeshes"
for _, module in script.Parent.AtlasMeshes:GetChildren() do
	local ok, result = pcall(function()
		return bake(module.Name, require(module))
	end)
	if ok then
		result.Parent = bank
	else
		warn("Telhi: world map piece missing: " .. tostring(result))
	end
	task.wait() -- a piece a frame, so nothing else on the server waits
end
bank.Parent = game:GetService("ReplicatedStorage") -- all at once: its being there says it's whole
