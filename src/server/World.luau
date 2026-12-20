-- Places the battle map and sets the lighting.
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local CampaignRules = require(ReplicatedStorage.Shared.CampaignRules)
local Config = require(ReplicatedStorage.Shared.Config)
local Hills = require(ReplicatedStorage.Shared.Hills)
local Nav = require(script.Parent.Nav)
local Surfaces = require(ReplicatedStorage.Shared.Surfaces)
local WorldMap = require(ReplicatedStorage.Shared.WorldMap)
local Remote = require(script.Parent.Remote)
local Routes = require(script.Parent.Routes)

local World = {}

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
	-- The map is scenery: bugs are data, not physics. A part left unanchored (GlassView's fortress and towers) would be
	-- a wall to Nav but no surface (Surfaces.pack skips loose parts), so nothing could climb it. Before the map is in
	-- the world and before painting, which waits: physics must never step it loose.
	local function anchor()
		for _, p in map:GetDescendants() do
			if p:IsA("BasePart") then
				p.Anchored = true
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
	Nav.fromMap(map, stash and stash.Position) -- after the clumps are in: they're the walls
	-- Surfaces are made from the packed boxes here too, so the server and clients start from the same numbers.
	local packed = Surfaces.pack(map)
	local hills = map:FindFirstChild("Hills") :: StringValue?
	local n, links, ms = Surfaces.fromPacked(packed, hills and hills.Value)
	print(("Telhi: %d surfaces, %d links, %.0f ms, from %d boxes (%d KB)"):format(n, links, ms, buffer.readu32(packed, 1), buffer.len(packed) // 1024))
	-- A client asks once it sees SurfaceSum, makes the same surfaces and checks they match (SurfaceView.client.luau).
	local remote = Remote("Surfaces")
	remote.OnServerEvent:Connect(function(plr)
		remote:FireClient(plr, packed, if hills then hills.Value else Surfaces.list[1] and Surfaces.list[1].heights)
	end)
	map:SetAttribute("SurfaceSum", Surfaces.sum())
	local portals, routeMs = Routes.build() -- after Nav (its stash field) and the surfaces
	print(("Telhi: %d portals costed to the stash, %.0f ms"):format(portals, routeMs))

	local atmosphere = Instance.new("Atmosphere")
	atmosphere.Density = 0.35
	atmosphere.Color = Color3.fromRGB(220, 190, 150)
	atmosphere.Decay = Color3.fromRGB(150, 110, 80)
	atmosphere.Parent = Lighting
	Lighting.ClockTime = 16.5

	return assert(map:FindFirstChild("FoodStash"), "the map needs a part named FoodStash") :: BasePart
end

return World
