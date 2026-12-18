-- Clump Tool, a Studio plugin. Mark a spot, pick a type and home range, Generate until the shape is right, then
-- Save it as an asset (ServerStorage.Clumps.<type>). Place saved clumps by hand, or drop nodes that the server fills
-- with a random saved clump of their type at match start (World.luau). Maps: open one for editing, place clumps and
-- nodes into it, save it to a file in src/shared/Models/Maps; Config.Map picks the one the game loads.
-- Build: see plugin.project.json.
local ChangeHistoryService = game:GetService("ChangeHistoryService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Selection = game:GetService("Selection")
local ServerStorage = game:GetService("ServerStorage")
local Generator = require(script.Generator)

local NODE_COLORS = { small = Color3.fromRGB(90, 200, 120), medium = Color3.fromRGB(80, 160, 230), large = Color3.fromRGB(230, 170, 60), huge = Color3.fromRGB(220, 70, 70) }

local params
local function reset()
	params = { type = "medium", min = Generator.TYPES.medium[1], max = Generator.TYPES.medium[2], flag = true }
end
reset()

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
widget.Title = "Clump Tool"
local toolbar = plugin:CreateToolbar("Clumps")
local toggle = toolbar:CreateButton("Clump Tool", "Generate, save and place home clumps", "")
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
	record("Generate clump", function()
		local old = preview()
		if old then
			old:Destroy()
		end
		local seed = Random.new():NextInteger(1, 999999)
		local model = Generator.build(params.type, params.min, params.max, params.flag, seed)
		model:PivotTo(ground(s))
		model.Parent = work()
		say(("%s: %d homes, seed %d. Generate again for another, or Save."):format(params.type, model:GetAttribute("Homes"), seed))
	end)
end

local function save()
	local p = preview()
	if not p then
		return say("Generate a clump first.")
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
	record("Place clump node", function()
		local node = Instance.new("Part")
		node.Name, node.Anchored, node.CanCollide, node.CanQuery = "ClumpNode", true, false, false
		node.Size, node.Material, node.Color, node.Transparency = Vector3.new(16, 1, 16), Enum.Material.Neon, NODE_COLORS[params.type], 0.4
		node.CFrame = ground(s) * CFrame.new(0, 0.5, 0)
		node:SetAttribute("Type", params.type)
		local tag = Instance.new("BillboardGui")
		tag.Size, tag.StudsOffset, tag.AlwaysOnTop = UDim2.fromOffset(120, 30), Vector3.new(0, 4, 0), true
		local text = Instance.new("TextLabel")
		text.Size, text.BackgroundTransparency, text.TextScaled = UDim2.fromScale(1, 1), 1, true
		text.Text, text.TextColor3, text.Font = params.type .. " clump", NODE_COLORS[params.type], Enum.Font.SourceSansBold
		text.Parent = tag
		tag.Parent = node
		node.Parent = placeInto()
		Selection:Set({ node })
		say("Node placed: a random saved " .. params.type .. " clump goes here each match.")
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
button(row(), "Place clump spot (where the camera looks)", 1, placeSpot)

local typeButtons = {}
local typeRow = row()
local refresh
for _, kind in Generator.ORDER do
	typeButtons[kind] = button(typeRow, kind:sub(1, 1):upper() .. kind:sub(2), 0.25, function()
		params.type, params.min, params.max = kind, Generator.TYPES[kind][1], Generator.TYPES[kind][2]
		refresh()
	end)
end

local function stepper(name: string, key: string): TextLabel
	local r = row()
	label(r, name, 0.4)
	local value
	local function nudge(sign: number)
		local step = math.max(1, Generator.TYPES[params.type][2] // 10)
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
	return value
end
local minValue = stepper("Min homes", "min")
local maxValue = stepper("Max homes", "max")

local flagRow = row()
label(flagRow, "Flag", 0.4)
local flagButton = button(flagRow, "", 0.6, function()
	params.flag = not params.flag
	refresh()
end)

main(button(row(30), "Generate", 1, generate), true)
button(row(), "Save as asset", 1, save)
local placeRow = row()
button(placeRow, "Place at spot", 0.5, placeHere)
local nodeButton = button(placeRow, "", 0.5, placeNode)
button(row(), "Save clumps to file", 1, saveClumps)
local mapRow = row()
button(mapRow, "Edit map", 0.5, editMap)
button(mapRow, "Save map to file", 0.5, saveMap)
button(row(), "Clear parameters", 1, function()
	reset()
	refresh()
	say("Parameters back to defaults.")
end)

function refresh()
	for kind, b in typeButtons do
		main(b, kind == params.type)
	end
	minValue.Text, maxValue.Text = tostring(params.min), tostring(params.max)
	flagButton.Text = if params.flag then "On" else "Off"
	nodeButton.Text = "Place " .. params.type .. " node"
end
refresh()
