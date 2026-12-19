-- Map Tools (the Clump Tool), a Studio plugin. Pick a kind: homes, rocks, flowers or grass. Mark a spot, pick a type and
-- range, Generate until the shape is right, then Save it as an asset (ServerStorage.Clumps.<type>). Place saved ones by
-- hand, or drop nodes that the server fills with a random saved one of their type at match start (World.luau).
-- Scatter fills the spot with fresh rocks, flowers or grass; Roads joins up the whole map (Roads.luau). Maps: open one for editing, place clumps and
-- nodes into it, save it to a file in src/shared/Models/Maps; Config.Map picks the one the game loads.
-- Build: see plugin.project.json.
local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Selection = game:GetService("Selection")
local ServerStorage = game:GetService("ServerStorage")
local Generator = require(script.Generator)
local Nature = require(script.Nature)
local Roads = require(script.Roads)

local NODE_COLORS = { small = Color3.fromRGB(90, 200, 120), medium = Color3.fromRGB(80, 160, 230), large = Color3.fromRGB(230, 170, 60), huge = Color3.fromRGB(220, 70, 70) }

local KIND_COLORS = { rocks = Color3.fromRGB(170, 170, 170), flowers = Color3.fromRGB(240, 120, 170), grass = Color3.fromRGB(110, 190, 80) }

local KINDS = { homes = { unit = "homes", order = Generator.ORDER, types = Generator.TYPES }, roads = { order = Roads.ORDER, types = Roads.TYPES } }
for kind, k in Nature.KINDS do
	KINDS[kind] = k
end
local KIND_ORDER = { "homes", "rocks", "flowers", "grass", "roads" }

local params
local function setType(kind: string, name: string)
	params.kind, params.type = kind, name
	if kind ~= "roads" then
		params.min, params.max = KINDS[kind].types[name][1], KINDS[kind].types[name][2]
	end
end
local function reset()
	params = { flag = true, count = 20 }
	setType("homes", "medium")
end
reset()
local function build(seed: number): Model
	if params.kind == "homes" then
		return Generator.build(params.type, params.min, params.max, params.flag, seed)
	end
	return Nature.build(params.type, params.min, params.max, seed)
end
local function newSeed(): number
	return Random.new():NextInteger(1, 999999)
end

local function folder(parent: Instance, name: string, archivable: boolean?): Folder
	local f = parent:FindFirstChild(name)
	if not f then
		f = Instance.new("Folder")
		f.Name = name
		f.Archivable = archivable ~= false
		f.Parent = parent
	end
	return f
end
-- The spot and the preview: Archivable off, so they never ship with the place or show up in Play.
local function work(): Folder
	return folder(workspace, "ClumpTool", false)
end
local function preview(): Model?
	return work():FindFirstChildOfClass("Model")
end
-- The map open for editing: a Workspace model opened with Edit map (TelhiMap: its folder), or any battle map you
-- dropped in yourself (a FoodStash directly inside). Placed clumps and nodes go into it; Play runs it (World.luau).
local function openMap(): Model?
	for _, m in workspace:GetChildren() do
		if m:IsA("Model") and (m:GetAttribute("TelhiMap") or m:FindFirstChild("FoodStash")) then
			return m
		end
	end
	return nil
end
local function placeInto(): Instance
	return openMap() or folder(workspace, "Clumps")
end

-- --- panel
local widget = plugin:CreateDockWidgetPluginGui("ClumpTool", DockWidgetPluginGuiInfo.new(Enum.InitialDockState.Float, false, false, 280, 560, 240, 420))
widget.Title = "Map Tools"
local toolbar = plugin:CreateToolbar("Clumps")
local toggle = toolbar:CreateButton("Clump Tool", "Generate and place homes, rocks, flowers, grass and roads", "")
toggle.ClickableWhenViewportHidden = true
toggle.Click:Connect(function()
	widget.Enabled = not widget.Enabled
end)

local theme = settings().Studio.Theme
local C = Enum.StudioStyleGuideColor
local root = Instance.new("Frame")
root.Size = UDim2.fromScale(1, 1)
root.BackgroundColor3 = theme:GetColor(C.MainBackground)
root.Parent = widget
local pad = Instance.new("UIPadding")
pad.PaddingTop, pad.PaddingBottom, pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 8), UDim.new(0, 8), UDim.new(0, 8), UDim.new(0, 8)
pad.Parent = root
local layout = Instance.new("UIListLayout")
layout.Padding = UDim.new(0, 6)
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Parent = root

local rows = 0
local function row(height: number?): Frame
	rows += 1
	local r = Instance.new("Frame")
	r.Size = UDim2.new(1, 0, 0, height or 26)
	r.BackgroundTransparency = 1
	r.LayoutOrder = rows
	r.Parent = root
	local l = Instance.new("UIListLayout")
	l.FillDirection = Enum.FillDirection.Horizontal
	l.Padding = UDim.new(0, 4)
	l.SortOrder = Enum.SortOrder.LayoutOrder
	l.Parent = r
	return r
end
local function label(parent: Instance, text: string, width: number): TextLabel
	local t = Instance.new("TextLabel")
	t.Size = UDim2.new(width, -4, 1, 0)
	t.BackgroundTransparency = 1
	t.Text, t.TextColor3, t.Font, t.TextSize = text, theme:GetColor(C.MainText), Enum.Font.SourceSans, 15
	t.TextXAlignment = Enum.TextXAlignment.Left
	t.Parent = parent
	return t
end
local function button(parent: Instance, text: string, width: number, onClick: () -> ()): TextButton
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(width, -4, 1, 0)
	b.BackgroundColor3, b.TextColor3 = theme:GetColor(C.Button), theme:GetColor(C.ButtonText)
	b.BorderColor3 = theme:GetColor(C.ButtonBorder)
	b.Text, b.Font, b.TextSize = text, Enum.Font.SourceSans, 15
	b.Parent = parent
	b.Activated:Connect(onClick)
	return b
end
local function main(b: TextButton, on: boolean)
	b.BackgroundColor3 = theme:GetColor(if on then C.DialogMainButton else C.Button)
	b.TextColor3 = theme:GetColor(if on then C.DialogMainButtonText else C.ButtonText)
end

local statusRow = row(44)
statusRow.LayoutOrder = 99 -- last
local status = label(statusRow, "Place a spot, then Generate.", 1)
status.TextWrapped = true
local function say(text: string)
	status.Text = text
end

-- Every change goes through here, so Ctrl+Z undoes it.
local function record(name: string, fn: () -> ())
	local id = ChangeHistoryService:TryBeginRecording(name)
	local ok, err = pcall(fn)
	if id then
		ChangeHistoryService:FinishRecording(id, if ok then Enum.FinishRecordingOperation.Commit else Enum.FinishRecordingOperation.Cancel)
	end
	if not ok then
		say("Error: " .. tostring(err))
	end
end

local function spot(): BasePart?
	return work():FindFirstChild("ClumpSpot") :: BasePart?
end
local function ground(s: BasePart): CFrame
	return s.CFrame * CFrame.new(0, -s.Size.Y / 2, 0)
end

-- What the camera looks at: the first thing hit, or the y = 0 plane.
local function lookPoint(): Vector3
	local cam = workspace.CurrentCamera.CFrame
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	rp.FilterDescendantsInstances = { work() }
	local hit = workspace:Raycast(cam.Position, cam.LookVector * 5000, rp)
	if hit then
		return hit.Position
	end
	local d = cam.LookVector
	return if d.Y < 0 then cam.Position - d * (cam.Position.Y / d.Y) else Vector3.new(cam.Position.X, 0, cam.Position.Z) + d * 100
end

-- The ground's height at (x, z): the Terrain, the open map's Ground or the Baseplate; nil where there's none.
local function groundHeight(): (number, number) -> number?
	local floors: { Instance } = { workspace.Terrain }
	local map = openMap()
	for _, p in { map and map:FindFirstChild("Ground"), workspace:FindFirstChild("Baseplate") } do
		table.insert(floors, p)
	end
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Include
	rp.FilterDescendantsInstances = floors
	return function(x, z)
		local hit = workspace:Raycast(Vector3.new(x, 2000, z), Vector3.new(0, -4000, 0), rp)
		return if hit then hit.Position.Y else nil
	end
end

-- --- actions
local function placeSpot()
	record("Place clump spot", function()
		local s = spot() or Instance.new("Part")
		s.Name, s.Anchored, s.CanCollide, s.CanQuery = "ClumpSpot", true, false, false
		s.Size, s.Material, s.Color, s.Transparency = Vector3.new(24, 0.2, 24), Enum.Material.Neon, Color3.fromRGB(255, 150, 40), 0.5
		s.CFrame = CFrame.new(lookPoint() + Vector3.new(0, 0.1, 0))
		s.Parent = work()
		Selection:Set({ s })
		say("Spot placed where the camera looks. Move or rotate it, then Generate.")
	end)
end

local function generate()
	local s = spot()
	if not s then
		return say("Place a spot first.")
	end
	record("Generate " .. params.type, function()
		local old = preview()
		if old then
			old:Destroy()
		end
		local model = build(newSeed())
		model:PivotTo(ground(s))
		model.Parent = work()
		say(model.Name .. ". Generate again for another, or Save.")
	end)
end

-- Fresh rocks, flowers or grass all over the spot (scale it to cover the area), clear of homes, roads and each other.
local function scatter()
	local s = spot()
	if not s then
		return say("Place a spot first, then scale it to cover the area.")
	end
	record("Scatter " .. params.type, function()
		local into = placeInto()
		local _, taken, nodes = Roads.scan(into)
		for _, o in nodes do
			table.insert(taken, { x = o.x, z = o.z, hx = o.r, hz = o.r, c = 1, s = 0 })
		end
		for _, d in into:GetDescendants() do
			if d.Name == "Road" or d.Name == "FoodStash" or d.Name == "HeroSpawn" then
				table.insert(taken, Roads.footprint(d.CFrame, d.Size))
			elseif d:IsA("Model") and d:GetAttribute("Seed") and not d:GetAttribute("Homes") then -- grass isn't solid, so scan misses it
				table.insert(taken, Roads.footprint(d:GetPivot(), d:GetExtentsSize()))
			end
		end
		local height, rng = groundHeight(), Random.new()
		local group = Instance.new("Folder")
		group.Name = "Scatter_" .. params.type
		local placed = 0
		for _ = 1, params.count do
			local model = build(newSeed())
			local size = model:GetExtentsSize()
			local r = math.max(size.X, size.Z) / 2
			for _ = 1, 30 do -- tries at finding it room
				local p = (s.CFrame * CFrame.new(rng:NextNumber(-0.5, 0.5) * s.Size.X, 0, rng:NextNumber(-0.5, 0.5) * s.Size.Z)).Position
				local free = true
				for _, f in taken do
					if Roads.distance(f, p.X, p.Z) < r then
						free = false
						break
					end
				end
				if free then
					model:PivotTo(CFrame.new(p.X, height(p.X, p.Z) or ground(s).Y, p.Z) * CFrame.Angles(0, rng:NextNumber() * 2 * math.pi, 0))
					model.Parent = group
					table.insert(taken, { x = p.X, z = p.Z, hx = r, hz = r, c = 1, s = 0 })
					placed += 1
					break
				end
			end
			if not model.Parent then
				model:Destroy()
			end
		end
		if placed == 0 then
			group:Destroy()
			return say("No room in the spot. Scale it up, or move it clear of homes and roads.")
		end
		group.Parent = into
		Selection:Set({ group })
		say(("Scattered %d of %d in %s.%s"):format(placed, params.count, into.Name, if placed < params.count then " The spot is full: scale it up for more." else ""))
	end)
end

-- Roads over the whole open map (or the loose clumps), replacing the ones there.
local function makeRoads()
	local into = placeInto()
	local points, solids, nodes = Roads.scan(into)
	if #points < 2 then
		return say("Roads need two or more homes, home nodes, a stash or a spawn to join in " .. into.Name .. ".")
	end
	record("Make roads", function()
		local height = groundHeight()
		local model = Roads.build(Roads.plan(points, solids, nodes, Roads.TYPES[params.type].width), params.type, function(x, z)
			return height(x, z) or 0
		end)
		local old = into:FindFirstChild("Roads")
		if old then
			old:Destroy()
		end
		model.Parent = into
		Selection:Set({ model })
		say(("Roads join %d places in %s. Moved something? Make them again."):format(#points, into.Name))
	end)
end

local function save()
	local p = preview()
	if not p then
		return say("Generate something first.")
	end
	record("Save clump", function()
		local copy = p:Clone()
		copy:PivotTo(CFrame.identity)
		copy.Parent = folder(folder(ServerStorage, "Clumps"), p:GetAttribute("Type"))
		Selection:Set({ copy })
		say("Saved to ServerStorage.Clumps." .. p:GetAttribute("Type") .. " as " .. copy.Name .. ".")
	end)
end

-- A fixed copy at the spot: the selected saved clump, else the preview.
local function placeHere()
	local s = spot()
	local picked = Selection:Get()[1]
	local source = if picked and picked:IsA("Model") and picked:GetAttribute("Seed") then picked else preview()
	if not s or not source then
		return say("Need a spot, and a saved clump selected (or a preview).")
	end
	record("Place clump", function()
		local copy = source:Clone()
		copy:PivotTo(ground(s))
		copy.Parent = placeInto()
		Selection:Set({ copy })
		say("Placed " .. copy.Name .. " in " .. copy.Parent.Name .. ". It stays the same every match.")
	end)
end

local function placeNode()
	local s = spot()
	if not s then
		return say("Place a spot first.")
	end
	local color = NODE_COLORS[params.type] or KIND_COLORS[params.kind]
	record("Place clump node", function()
		local node = Instance.new("Part")
		node.Name, node.Anchored, node.CanCollide, node.CanQuery = "ClumpNode", true, false, false
		node.Size, node.Material, node.Color, node.Transparency = Vector3.new(16, 1, 16), Enum.Material.Neon, color, 0.4
		node.CFrame = ground(s) * CFrame.new(0, 0.5, 0)
		node:SetAttribute("Type", params.type)
		local tag = Instance.new("BillboardGui")
		tag.Size, tag.StudsOffset, tag.AlwaysOnTop = UDim2.fromOffset(120, 30), Vector3.new(0, 4, 0), true
		local text = Instance.new("TextLabel")
		text.Size, text.BackgroundTransparency, text.TextScaled = UDim2.fromScale(1, 1), 1, true
		text.Text, text.TextColor3, text.Font = params.type .. (if params.kind == "homes" then " clump" else ""), color, Enum.Font.SourceSansBold
		text.Parent = tag
		tag.Parent = node
		node.Parent = placeInto()
		Selection:Set({ node })
		say("Node placed: a random saved " .. params.type .. " goes here each match.")
	end)
end

-- Where a map lives under Models/Maps: "Onslaught", or "Onslaught/<city id>" for a city's own maps.
local function pathOf(folder: Instance): string
	local maps = ReplicatedStorage.Shared.Models.Maps
	local path = folder.Name
	while folder.Parent ~= maps do
		folder = folder.Parent :: Instance
		path = folder.Name .. "/" .. path
	end
	return path
end

-- Opens a Workspace copy for editing (editing the original fights Rojo); one open at a time.
-- Selected in Models/Maps: a map opens that map; a mode or city folder opens a NewMap there, copied from that mode's
-- first map; nothing selected, a NewMap for Onslaught. The copy's TelhiMap attribute is its path, for Save.
local function editMap()
	local maps = ReplicatedStorage.Shared.Models.Maps
	local picked = Selection:Get()[1]
	if not (picked and picked:IsDescendantOf(maps) and (picked:IsA("Folder") or picked.Parent:IsA("Folder"))) then
		picked = maps.Onslaught
	end
	if openMap() then
		return say((openMap() :: Model).Name .. " is already open. Save it, then delete it from Workspace first.")
	end
	local folder = if picked:IsA("Folder") then picked else picked.Parent :: Instance
	local mode = maps:FindFirstChild(string.split(pathOf(folder), "/")[1]) :: Instance
	local source = if picked:IsA("Model") then picked else mode:FindFirstChildWhichIsA("Model", true)
	if not source then
		return say("No map in " .. mode.Name .. " to start from.")
	end
	record("Open map", function()
		local m = source:Clone()
		m.Name = if source == picked then source.Name else "NewMap"
		m:SetAttribute("TelhiMap", pathOf(folder))
		m.Parent = workspace
		Selection:Set({ m })
		say("Opened " .. m.Name .. " (" .. pathOf(folder) .. ") in Workspace. Clumps and nodes you place now go into it.")
	end)
end

-- A local-file save dialog for one instance (Studio's Explorer has no Save to File).
local function saveFile(target: Instance, where: string)
	Selection:Set({ target })
	local ok = plugin:PromptSaveSelection(target.Name)
	say(if ok then "Saved " .. target.Name .. ". It belongs in " .. where .. "; Rojo syncs it in." else "Save cancelled.")
end

local function saveMap()
	local m = openMap()
	if not m then
		return say("Open a map first.")
	end
	local path = m:GetAttribute("TelhiMap") or "Onslaught"
	if string.split(path, "/")[1] == "Onslaught" and not (m:FindFirstChild("FoodStash") and m:FindFirstChild("HeroSpawn", true)) then
		return say(m.Name .. " needs a part named FoodStash (directly inside it) and one named HeroSpawn.")
	end
	local mark = m:GetAttribute("TelhiMap")
	m:SetAttribute("TelhiMap", nil) -- the plugin's own note, kept out of the file
	saveFile(m, "src/shared/Models/Maps/" .. path .. "/" .. m.Name .. ".rbxmx (a city's own maps: Maps/Onslaught/<city id>/)")
	m:SetAttribute("TelhiMap", mark)
end

local function saveClumps()
	local store = ServerStorage:FindFirstChild("Clumps")
	if not store then
		return say("No saved clumps yet.")
	end
	saveFile(store, "src/shared/Models/Clumps.rbxmx")
end

-- --- layout
local refresh
local function title(s: string): string
	return s:sub(1, 1):upper() .. s:sub(2)
end
local kindButtons, typeButtons, typeRows = {}, {}, {}
local kindRow = row()
for _, kind in KIND_ORDER do
	kindButtons[kind] = button(kindRow, title(kind), 1 / #KIND_ORDER, function()
		setType(kind, KINDS[kind].order[1])
		refresh()
	end)
end
local spotRow = row()
button(spotRow, "Place spot (where the camera looks)", 1, placeSpot)
for _, kind in KIND_ORDER do
	typeRows[kind] = row()
	for _, name in KINDS[kind].order do
		typeButtons[name] = button(typeRows[kind], title(name), 1 / #KINDS[kind].order, function()
			setType(kind, name)
			refresh()
		end)
	end
end

local rangeRows = {}
local function stepper(key: string): (TextLabel, TextLabel)
	local r = row()
	table.insert(rangeRows, r)
	local name = label(r, "", 0.4)
	local value
	local function nudge(sign: number)
		local step = math.max(1, KINDS[params.kind].types[params.type][2] // 10)
		params[key] = math.clamp(params[key] + sign * step, 1, 300)
		params.min, params.max = math.min(params.min, params.max), math.max(params.min, params.max)
		refresh()
	end
	button(r, "-", 0.2, function()
		nudge(-1)
	end)
	value = label(r, "", 0.2)
	value.TextXAlignment = Enum.TextXAlignment.Center
	button(r, "+", 0.2, function()
		nudge(1)
	end)
	return name, value
end
local minName, minValue = stepper("min")
local maxName, maxValue = stepper("max")

local flagRow = row()
label(flagRow, "Flag", 0.4)
local flagButton = button(flagRow, "", 0.6, function()
	params.flag = not params.flag
	refresh()
end)

local goButton = button(row(30), "", 1, function()
	if params.kind == "roads" then
		makeRoads()
	else
		generate()
	end
end)
main(goButton, true)
local scatterRow = row()
local scatterButton = button(scatterRow, "", 0.6, scatter)
local function count(by: number)
	params.count = math.clamp(params.count + by, 5, 100)
	refresh()
end
button(scatterRow, "-", 0.2, function()
	count(-5)
end)
button(scatterRow, "+", 0.2, function()
	count(5)
end)
local saveRow = row()
button(saveRow, "Save as asset", 1, save)
local placeRow = row()
button(placeRow, "Place at spot", 0.5, placeHere)
local nodeButton = button(placeRow, "", 0.5, placeNode)
button(row(), "Save assets to file", 1, saveClumps)
local mapRow = row()
button(mapRow, "Edit map", 0.5, editMap)
button(mapRow, "Save map to file", 0.5, saveMap)
button(row(), "Clear parameters", 1, function()
	reset()
	refresh()
	say("Parameters back to defaults.")
end)

function refresh()
	local kind, unit = params.kind, KINDS[params.kind].unit
	for k, b in kindButtons do
		main(b, k == kind)
		typeRows[k].Visible = k == kind
	end
	for name, b in typeButtons do
		main(b, name == params.type)
	end
	for _, r in { spotRow, rangeRows[1], rangeRows[2], saveRow, placeRow } do
		r.Visible = kind ~= "roads"
	end
	flagRow.Visible = kind == "homes"
	scatterRow.Visible = Nature.KINDS[kind] ~= nil
	goButton.Text = if kind == "roads" then "Make roads (whole map)" else "Generate"
	scatterButton.Text = "Scatter " .. params.count .. " over the spot"
	minName.Text, maxName.Text = "Min " .. (unit or ""), "Max " .. (unit or "")
	minValue.Text, maxValue.Text = tostring(params.min), tostring(params.max)
	flagButton.Text = if params.flag then "On" else "Off"
	nodeButton.Text = "Place " .. params.type .. " node"
end
refresh()
