-- Places the battle map and sets the lighting.
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local CampaignRules = require(ReplicatedStorage.Shared.CampaignRules)
local Config = require(ReplicatedStorage.Shared.Config)
local Hills = require(ReplicatedStorage.Shared.Hills)
local Nav = require(script.Parent.Nav)
local Surfaces = require(ReplicatedStorage.Shared.Surfaces)
local Wind = require(ReplicatedStorage.Shared.Wind)
local WorldMap = require(ReplicatedStorage.Shared.WorldMap)
local Remote = require(script.Parent.Remote)
local Routes = require(script.Parent.Routes)

local World = {}
local surfaceRemote = Remote("Surfaces")
local packed, heights, edges, published
surfaceRemote.OnServerEvent:Connect(function(plr, revision)
	if revision ~= nil then
		if revision == published then plr:SetAttribute("LoadedSurface", revision) end
		return
	end
	if packed then surfaceRemote:FireClient(plr, packed, heights,edges,published) end
end)

function World.readyFor(plr)
	return published ~= nil and not World.loading and plr:GetAttribute("LoadedSurface") == published
end

-- Each ClumpNode part under root (placed with the Clump Tool plugin) becomes a random saved clump (or rock, flower, grass) of its Type attribute,
-- from Models/Clumps (the saved file) and ServerStorage.Clumps (saved in this place, not yet in a file), at a random
-- turn. Hand-placed clumps are left as they are.
function World.fillClumpNodes(root: Instance)
	local stores = { ReplicatedStorage.Shared.Models, game:GetService("ServerStorage") }
	for _, node in root:GetDescendants() do
		if node.Name == "ClumpNode" and node:IsA("BasePart") then
			local choices = {}
			for _, store in stores do
				local pool = store:FindFirstChild("Clumps") and store.Clumps:FindFirstChild(tostring(node:GetAttribute("Type")))
				for _, clump in if pool then pool:GetChildren() else {} do
					table.insert(choices, clump)
				end
			end
			if #choices > 0 then
				local clump = choices[math.random(#choices)]:Clone()
				clump:PivotTo(node.CFrame * CFrame.new(0, -node.Size.Y / 2, 0) * CFrame.Angles(0, math.random() * 2 * math.pi, 0))
				clump.Parent = node.Parent
			else
				warn("ClumpNode at", node.Position, "has no saved clumps of type", node:GetAttribute("Type"))
			end
			node:Destroy()
		end
	end
end

-- A map sitting in Workspace: for Onslaught any model with a FoodStash directly inside, for other modes a model
-- named like one of that mode's maps.
local function dropped(mode: string, folder: Instance): Model?
	for _, m in workspace:GetChildren() do
		if m:IsA("Model") and (if mode == "Onslaught" then m:FindFirstChild("FoodStash") else folder:FindFirstChild(m.Name)) then
			return m
		end
	end
	return nil
end

-- The map to play for <mode>, ready to parent: in Studio, a map you dropped into Workspace (so Play runs your edits
-- as they are, like hero and bug models); otherwise a copy of a random map from Models/Maps/<mode>, from the city's
-- own <cityId> folder when that has any, else from the loose maps. Live servers drop any map left in Workspace.
-- nil (with a warning) if the mode has no maps at all.
function World.takeMap(mode: string, cityId: string?): Model?
	local folder = ReplicatedStorage.Shared.Models.Maps[mode]
	local here = dropped(mode, folder)
	if here and RunService:IsStudio() then
		print("Telhi: " .. mode .. " map " .. here.Name .. " (from Workspace)")
		return here
	end
	while here do
		here:Destroy()
		here = dropped(mode, folder)
	end
	local picked = World.pickMap(mode, folder, cityId)
	if not picked then
		warn("Telhi: no maps in ReplicatedStorage.Shared.Models.Maps." .. mode .. " (is Rojo synced? was a map moved out to Workspace?)")
		return nil
	end
	local m = picked:Clone()
	print("Telhi: " .. mode .. " map " .. m.Name)
	return m
end

function World.pickMap(mode: string, folder: Instance, cityId: string?): Model?
	local forced = Config.ForceMap[mode]
	if forced then
		for _, place in { folder, unpack(folder:GetChildren()) } do -- the loose maps and each city folder
			local m = place:FindFirstChild(forced)
			if m and m:IsA("Model") then
				return m
			end
		end
		error("Config.ForceMap: no map " .. forced .. " in Models/Maps/" .. mode)
	end
	local own = cityId and folder:FindFirstChild(cityId)
	local pool = {}
	for _, m in (if own and own:FindFirstChildOfClass("Model") then own else folder):GetChildren() do
		if m:IsA("Model") then
			table.insert(pool, m)
		end
	end
	return pool[math.random(math.max(1, #pool))]
end

-- The walls round the map's fortress, with the towers on them: the version Config.Perimeter names, or either
-- (tools/place-walls.mjs). In place of any towers of the map's own. map: its Ground's top already at the origin.
local function surround(map: Model, name: string)
	local folder = ReplicatedStorage.Shared.Models:FindFirstChild("Walls")
	local versions = folder and folder:FindFirstChild(name)
	if not versions or map:FindFirstChild("Perimeter gate 1") then
		return
	end
	local all = versions:GetChildren()
	local version = if Config.Perimeter then assert(versions:FindFirstChild(Config.Perimeter), "Config.Perimeter: no walls " .. Config.Perimeter .. " for " .. name) else all[math.random(#all)]
	for _, m in map:GetChildren() do
		if m.Name:match("^Tower") then
			m:Destroy()
		end
	end
	local walls = version:Clone()
	for _, m in walls:GetChildren() do
		m.Parent = map
	end
	print("Telhi: perimeter walls: " .. version.Name)
end

-- cityId: a city server's city, which plays from its own maps when it has some.
function World.build(cityId: string?): BasePart -- returns the stash
	for _, old in workspace:GetChildren() do
		if old.Name == "Baseplate" or old.Name == "SpawnLocation" then
			old:Destroy()
		end
	end

	-- Ground, ruins, clumps, the food stash and the hero spawn, in world coordinates.
	-- Studio can't teleport to a city and makes its one map before you pick one, so there it's the start city's.
	local from = cityId or (if RunService:IsStudio() then CampaignRules.START else nil)
	local map = assert(World.takeMap("Onslaught", from), "no battle map to play (see the warning above)") -- every mode fights on it
	if not cityId then
		-- Studio can't teleport to a city, so a city's own map played there makes this that city's server: its battle
		-- types (WorldMap.battles), name and landmark.
		for _, city in WorldMap.list do
			local own = ReplicatedStorage.Shared.Models.Maps.Onslaught:FindFirstChild(city.id)
			if own and own:FindFirstChild(map.Name) then
				ReplicatedStorage:SetAttribute("CityId", city.id)
				ReplicatedStorage:SetAttribute("CityName", city.name)
			end
		end
	end
	local name = map.Name
	map.Name = "Map"
	-- A map with Hills (Shared/Hills.luau) has them painted below. Else each map brings its own Terrain: a TerrainRegion named Terrain inside it, pasted at its Corner attribute (in
	-- cells). A Terrain map has no Ground part (Surfaces.pack takes the ground's heights from Terrain only then).
	-- To save it, select the map in Studio and run this in the command bar (it takes the Terrain under the map's box):
	--   local m=game.Selection:Get()[1] local cf,s=m:GetBoundingBox() local lo,hi=(cf.Position-s/2)/4,(cf.Position+s/2)/4
	--   local c=Vector3int16.new(math.floor(lo.X),-64,math.floor(lo.Z)) local r=workspace.Terrain:CopyRegion(Region3int16.new(c,Vector3int16.new(math.ceil(hi.X),64,math.ceil(hi.Z))))
	--   local old=m:FindFirstChild("Terrain") if old then old:Destroy() end r.Name="Terrain" r:SetAttribute("Corner",Vector3.new(c.X,c.Y,c.Z)) r.Parent=m
	local region = map:FindFirstChild("Terrain")
	if region and region:IsA("TerrainRegion") then
		local c = region:GetAttribute("Corner") :: Vector3
		workspace.Terrain:Clear()
		workspace.Terrain:PasteRegion(region, Vector3int16.new(c.X, c.Y, c.Z), true)
	elseif map.Parent ~= workspace then -- a stored map without its own Terrain gets none (a map dropped in Studio keeps what's painted)
		workspace.Terrain:Clear()
	end
	-- Bugs walk at y = 0 and waves spawn in a ring around the origin, so a map built anywhere in Studio is moved to put
	-- its Ground's top at y = 0 and its centre at the origin. The stash stays wherever it is on the map.
	local ground = map:FindFirstChild("Ground") :: BasePart?
	if ground then
		map:PivotTo(map:GetPivot() - (ground.Position + Vector3.new(0, ground.Size.Y / 2, 0)))
	end
	surround(map, name)
	-- The map is scenery: bugs are data, not physics. A part left unanchored (GlassView's fortress and towers) would be
	-- a wall to Nav but no surface (Surfaces.pack skips loose parts), so nothing could climb it. Before the map is in
	-- the world and before painting, which waits: physics must never step it loose.
	local function anchor()
		for _, p in map:GetDescendants() do
			if p:IsA("BasePart") then
				p.Anchored = true
				if p.Name == "Flag" then -- on a clump's roof (ClumpTool/Generator.luau), its pole just past the end of it
					Wind.fly(p, CFrame.new(-0.55 * p.Size.X, 0, 0))
				end
			end
		end
	end
	World.fillClumpNodes(map) -- before painting, which wears the ground round their homes
	anchor()
	if Hills.of(map) then
		local t = os.clock()
		local over, worst, missed = Hills.paint(map)
		print(("Telhi: hills painted, %.0f ms, %.2f studs too high on average, %.2f at worst"):format((os.clock() - t) * 1000, over, worst))
		if missed > 0 then
			warn("Telhi: couldn't measure the hills at", missed, "spots, so things may stand in the ground there")
		end
		for _, p in map:GetDescendants() do
			if p:IsA("BasePart") and p.Name == "Road" then -- in the Terrain now; kept for the battle map (BattleMap.client.luau)
				p.Transparency = 1
			end
		end
	end
	map.Parent = workspace
	World.fillClumpNodes(workspace) -- loose ones, outside the map
	local stash = map:FindFirstChild("FoodStash") :: BasePart?
	-- Maps without a saved fortress still have a defensible base, four separated wall sections with open gates.
	local fortress=false
	for _,m in map:GetChildren() do if m:IsA("Model") and m.Name:match("^Fortress") then fortress=true end end
	if stash and not fortress then
		local m=Instance.new("Model");m.Name="FortressBase"
		for i=1,4 do
			local a=(i-1)*math.pi/2
			local p=Instance.new("Part");p.Name="Wall";p.Anchored=true;p.Size=Vector3.new(34,10,5)
			p.CFrame=CFrame.new(stash.Position.X,5,stash.Position.Z)*CFrame.Angles(0,a,0)*CFrame.new(0,0,36)
			p.Material=Enum.Material.Slate;p.Color=Color3.fromRGB(125,122,118);p.Parent=m
		end
		m.Parent=map
	end
	World.refresh(map, stash)

	local atmosphere = Instance.new("Atmosphere")
	atmosphere.Density = 0.35
	atmosphere.Color = Color3.fromRGB(220, 190, 150)
	atmosphere.Decay = Color3.fromRGB(150, 110, 80)
	atmosphere.Parent = Lighting
	Lighting.ClockTime = 16.5

	return assert(map:FindFirstChild("FoodStash"), "the map needs a part named FoodStash") :: BasePart
end

-- Keep the same Map instance (the battle map, spawn and client map scripts hold references to it).
-- open: a battle with no stash to march on. stagger: spread over frames; yields.
function World.refresh(map, stash, open, stagger)
	Nav.fromMap(map, if open then nil else stash and stash.Position)
	local nextPacked = Surfaces.pack(map)
	local hills = map:FindFirstChild("Hills")
	local work = {record=true}
	World.loading = work
	work.cancelled = function() return World.loading ~= work end
	if stagger then
		local deadline=os.clock()+0.008
		work.checkpoint=function()
			if os.clock()>=deadline then
				task.wait()
				deadline=os.clock()+0.008
			end
		end
	end
	local n, links, ms = Surfaces.fromPacked(nextPacked, hills and hills.Value,work)
	if work.cancelled() then return end
	World.loading = nil
	packed,edges=nextPacked,work.packed
	heights = if hills then hills.Value else Surfaces.list[1] and Surfaces.list[1].heights
	Routes.build()
	map:SetAttribute("SurfaceSum", Surfaces.sum())
	published=(map:GetAttribute("SurfaceRevision") or 0)+1
	map:SetAttribute("SurfaceRevision", published)
	print(("Telhi: %d surfaces, %d links, %.0f ms"):format(n, links, ms))
end

local buildDistrict = require(script.Parent.District)
local Fungal = require(script.Parent.FungalGround)
local siegeScenery = {}
local displaced = {}
local originalFloor
local function fortified(obj: Instance): boolean
	return (obj.Name:match("^Fortress") or obj.Name:match("^Tower") or obj.Name:match("^Perimeter") or obj.Name:match("^Turret")) ~= nil
end
local function prepareField(enabled: boolean, grand: boolean?, district: string?, bare: boolean?)
	local map = workspace:FindFirstChild("Map")
	local ground = map and map:FindFirstChild("Ground")
	if not ground or not ground:IsA("BasePart") then return end
	local extension = map:FindFirstChild("ClashGround")
	local width = if grand then Config.Clash.grand.width else ground.Size.X * (if enabled then Config.Clash.widthMultiplier else 1)
	local depth = if grand then Config.Clash.grand.depth else ground.Size.Z
	if not World.loading and map:GetAttribute("DistrictId") == district and (map:GetAttribute("Bare") == true) == (bare == true) and enabled == (extension ~= nil) and (not enabled or map:GetAttribute("BattleWidth") == width) then return end
	World.loading = {}
	map:SetAttribute("Bare", bare)
	if map:FindFirstChild("District") then buildDistrict(map,nil,width,depth) end
	if extension then extension:Destroy() end
	for _,obj in displaced do obj.Parent=map end
	table.clear(displaced)
	if originalFloor then
		if originalFloor.pad then originalFloor.pad.CFrame = originalFloor.padFrame end
		originalFloor.generated:Destroy()
		ground.Transparency,ground.CanCollide,ground.CanQuery = originalFloor.alpha,originalFloor.solid,originalFloor.query
		workspace.Terrain:SetMaterialColor(Enum.Material.Basalt,originalFloor.basalt)
		if originalFloor.hills then
			originalFloor.hills.Parent = map
			Hills.paint(map,false)
		else
			workspace.Terrain:Clear()
		end
		originalFloor = nil
	end
	local stash = map:FindFirstChild("FoodStash")
	local fungal = Fungal.has(district) -- a Fungal Incursion's own ground: nothing of the map's stays but its size
	if enabled or fungal then
		for _, obj in map:GetChildren() do
			if if fungal then obj ~= ground and obj.Name ~= "HeroSpawn" and obj.Name ~= "Hills" else district and (obj.Name:match("^Clump_") or obj.Name=="Ruin") then
				table.insert(displaced,obj)
				obj.Parent=nil
			elseif obj == stash or fortified(obj) then
				table.insert(siegeScenery,obj)
				obj.Parent=nil
			end
		end
	else
		for _, obj in siegeScenery do obj.Parent=map end
		table.clear(siegeScenery)
		for _, obj in if bare then map:GetChildren() else {} do
			if fortified(obj) then
				table.insert(siegeScenery,obj)
				obj.Parent=nil
			end
		end
	end
	if grand or fungal then
		if grand then
			-- Marker for the extended navigation surface. No physical extension tiles.
			extension = Instance.new("Folder")
			extension.Name = "ClashGround"
			extension.Parent = map
		end
		local generated = Instance.new("StringValue")
		generated.Name = "Hills"
		generated.Value = if fungal then Fungal.hills(district :: string,ground.Size) else Hills.cinderveil(width,depth)
		local old = map:FindFirstChild("Hills")
		originalFloor = {hills=old,generated=generated,alpha=ground.Transparency,solid=ground.CanCollide,
			query=ground.CanQuery,basalt=workspace.Terrain:GetMaterialColor(Enum.Material.Basalt)}
		if old then old.Parent=nil end
		ground.Transparency = 1
		ground.CanCollide = false
		ground.CanQuery = false
		generated.Parent = map
	elseif enabled then
		extension = Instance.new("Folder")
		extension.Name = "ClashGround"
		local w, d = ground.Size.X, ground.Size.Z
		local extensionWidth = (width-w)/2
		for _, side in {-1, 1} do
			for ix = 1, math.ceil(extensionWidth/1024) do
				for iz = 1, math.ceil(depth/1024) do
					local dx, dz = math.min(1024, extensionWidth-(ix-1)*1024), math.min(1024, depth-(iz-1)*1024)
					local p = Instance.new("Part")
					p.Name, p.Anchored = "GroundExtension", true
					p.Size = Vector3.new(dx, ground.Size.Y, dz)
					p.CFrame = ground.CFrame * CFrame.new(side*(w/2+(ix-1)*1024+dx/2), 0, -depth/2+(iz-1)*1024+dz/2)
					p.Color, p.Material = ground.Color, ground.Material
					p.Parent = extension
				end
			end
		end
		-- Fill the central strip beyond the original north and south edges.
		local extra = (depth-d)/2
		for _, side in {-1, 1} do
			for ix = 1, math.ceil(w/1024) do
				for iz = 1, math.ceil(extra/1024) do
					local dx, dz = math.min(1024,w-(ix-1)*1024), math.min(1024,extra-(iz-1)*1024)
					local p = Instance.new("Part")
					p.Name, p.Anchored = "GroundExtension", true
					p.Size = Vector3.new(dx,ground.Size.Y,dz)
					p.CFrame = ground.CFrame * CFrame.new(-w/2+(ix-1)*1024+dx/2,0,side*(d/2+(iz-1)*1024+dz/2))
					p.Color, p.Material, p.Parent = ground.Color, ground.Material, extension
				end
			end
		end
		-- Re-use the existing large clumps in both wings, giving armies defensible terrain.
		local homes=ReplicatedStorage.Shared.Models:FindFirstChild("Homes")
		local large=homes and (homes:FindFirstChild("Clump90_1013") or homes:FindFirstChild("Clump100_1014"))
		if not district and large and large:IsA("Model") then
			for _,side in {-1,1} do
				for i=1,3 do
					local m=large:Clone()
					local cf,size=m:GetBoundingBox()
					local target=ground.Position+Vector3.new(side*extensionWidth+(i-2)*w*.21,ground.Size.Y/2+size.Y/2,(i-2)*d*.13)
					m:TranslateBy(target-cf.Position)
					for _,p in m:GetDescendants() do if p:IsA("BasePart") then p.Anchored=true end end
					m.Parent=extension
				end
			end
		end
		extension.Parent = map
	end
	map:SetAttribute("BattleDepth", depth)
	map:SetAttribute("BattleWidth", width)
	if district then buildDistrict(map,district,width,depth) end
	if grand or fungal then
		Hills.paint(map,grand)
		local pad = map:FindFirstChild("HeroSpawn", true)
		if pad and pad:IsA("BasePart") then
			originalFloor.pad, originalFloor.padFrame = pad, pad.CFrame
			local p = pad.Position
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Include
			params.FilterDescendantsInstances = {workspace.Terrain}
			local hit = workspace:Raycast(Vector3.new(p.X,128,p.Z),Vector3.new(0,-256,0),params)
			local y = if hit then hit.Position.Y else Hills.of(map)(p.X,p.Z)
			pad.Position = Vector3.new(p.X,y-pad.Size.Y/2,p.Z)
		end
	end
	if not stash then
		for _, obj in siegeScenery do
			if obj.Name == "FoodStash" then stash = obj; break end
		end
	end
	-- The stash is detached for Clash. There is no stash destination to
	-- flood across the enlarged battlefield until siege play resumes.
	World.refresh(map, stash or map:FindFirstChild("FoodStash"), enabled or fungal, true)
end

-- A hero swap can restart the round while painting or building navigation.
-- Finish publishing the field once so the returning round can reuse it.
local preparing = false
local request = 0
-- bare: the map without its fort, but with its stash (Carnage).
-- district: a look for the field (District.luau); "fungal" and "fungalheart" are a Fungal Incursion's, not a Clash's.
function World.setClashWidth(enabled: boolean, grand: boolean?, district: string?, bare: boolean?)
	request += 1
	local ticket = request
	while preparing do
		task.wait()
		if ticket ~= request then return end
	end
	preparing = true
	local ok, err = pcall(prepareField, enabled, grand, district, bare)
	preparing = false
	if not ok then error(err) end
end

return World
