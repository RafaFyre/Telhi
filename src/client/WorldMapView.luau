-- The Onslaught world map: a 3D overworld of cities and hives, built locally far above the battle map.
-- Tap a city or hive to see it, then Join Battle to go to that city's server.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local WorldMap = require(ReplicatedStorage.Shared.WorldMap)
local Heroes = require(ReplicatedStorage.Shared.Heroes)
local Ui = require(script.Parent.Ui)
local HeroSelect = require(script.Parent.HeroSelect)
local Progression = require(ReplicatedStorage.Shared.Progression)
local FactionPanel = require(script.Parent.FactionPanel)
local LoreBook = require(script.Parent.LoreBook)
local Journey = require(script.Parent.Journey)
local Factions = require(ReplicatedStorage.Shared.Factions)
local joinCity = ReplicatedStorage:WaitForChild("JoinCity") :: RemoteEvent
local joinResult = ReplicatedStorage:WaitForChild("JoinResult") :: RemoteEvent

-- Keep the miniature map clear of the hub's full-size skyline and moving caravan.
local ORIGIN = Vector3.new(0, 12000, 0)
-- Close and steep enough that the top of the view still lands on the (520 x 340) ground: no sky showing.
local OVERVIEW = CFrame.lookAt(ORIGIN + Vector3.new(0, 80, 44), ORIGIN)
local PAN_SPEED = 80 -- studs per second
local TURN_SPEED = math.rad(90) -- per second

local WorldMapView = {}

-- Models/Maps/WorldMap, with each city's toppled skyscrapers (its Tower parts) buried in the core of a hive city: a
-- Clump Tool superstructure (Generator.stack, no wires) of thousands of homes piled over them into one steep mass,
-- with single homes scattered round its foot. Done once, on first use, to this client's copy of the template (it
-- takes a moment); the same seed per city every time, so it always looks the same. Each Hive model's Radius and
-- Height attributes (map studs) size the ships' flights (WorldMapView.ship).
local CITY_SIZE = 0.5 -- the whole city, towers too, at this size of the map model's towers (they stay buried)
local HIVE_SCALE = 0.1 * CITY_SIZE -- map studs per Clump Tool stud: its 8-16 stud homes against towers 3-4 studs wide at full size
local template = ReplicatedStorage.Shared.Models.Maps.WorldMap
local coated = false
function WorldMapView.template(): Model
	if coated then
		return template
	end
	coated = true
	local Generator = require(ReplicatedStorage.Shared.ClumpGenerator)
	for _, poi in WorldMap.list do
		local model = template.Pois:FindFirstChild(poi.id)
		local towers = {}
		for _, p in if poi.kind == "city" and model then model:GetChildren() else {} do
			if p:IsA("BasePart") and p.Name == "Tower" then
				table.insert(towers, p)
			end
		end
		if #towers > 0 then
			local centre = Vector3.zero
			for _, t in towers do
				centre += t.Position / #towers
			end
			local foot = Vector3.new(centre.X, 0, centre.Z)
			for _, t in towers do -- shrink toward the city's foot, standing on the ground still
				local cf = t.CFrame
				t.Size *= CITY_SIZE
				t.CFrame = cf.Rotation + foot + (cf.Position - foot) * CITY_SIZE
			end
			centre = foot + (centre - foot) * CITY_SIZE
			local obstacles = {}
			for _, t in towers do
				local _, yaw = t.CFrame:ToOrientation()
				local at = (t.Position - centre) / HIVE_SCALE
				table.insert(obstacles, { x = at.X, z = at.Z, w = t.Size.X / HIVE_SCALE, d = t.Size.Z / HIVE_SCALE, h = (t.Position.Y + t.Size.Y / 2) / HIVE_SCALE, yaw = yaw }) -- the map's ground is y = 0
			end
			local seed = 0
			for i = 1, #poi.id do
				seed = seed * 31 + string.byte(poi.id, i)
			end
			local range = Generator.TYPES.mega
			local hive = Generator.build("mega", range[1], range[2], false, seed % 1000003, { wires = false, obstacles = obstacles, stack = true })
			hive:ScaleTo(HIVE_SCALE)
			hive:PivotTo(CFrame.new(centre.X, 0, centre.Z))
			hive.Name = "Hive"
			local _, size = hive:GetBoundingBox()
			hive:SetAttribute("Radius", math.max(size.X, size.Z) / 2 / 1.7) -- the core, inside the scatter round its foot
			hive:SetAttribute("Height", size.Y)
			hive.Parent = model
		end
	end
	return template
end

-- Ships flying in and out of a hive city: ship i's place at time t, relative to the city's foot (its Hive pivot),
-- in map studs, facing the way it flies. Each leaves from a dock in the city's side, flies out along its own bearing
-- to well past the city, and comes back. Shared by the map and the hub, so both show the same traffic.
WorldMapView.SHIPS = 10
WorldMapView.SHIP_SIZE = Vector3.new(0.8, 0.4, 1.8) -- long along z, the way it faces
function WorldMapView.ship(i: number, t: number, radius: number, height: number): CFrame
	local bearing = i * 2.39996 -- the golden angle, so the routes spread evenly round the city
	local w = 0.06 + (i % 4) * 0.015 -- radians per second through the trip
	local phase = t * w + i * 1.7
	local out = (1 - math.cos(phase)) / 2 -- 0 at the dock, 1 at the far end
	local dir = Vector3.new(math.cos(bearing), 0, math.sin(bearing))
	local pos = dir * radius * (0.6 + out * 2.5) + Vector3.new(0, height * (0.35 + 0.3 * ((i * 0.37) % 1)) + out * height * 0.25, 0)
	return CFrame.lookAt(pos, pos + dir * (if math.sin(phase) >= 0 then 1 else -1))
end

-- The 3D map with a clickable label per POI. Shared by Onslaught's map and the campaign map.
-- onSelect(poi) runs when a label is tapped. Returns the labels by POI id and a destroy function.
function WorldMapView.scene(onSelect: (any) -> ()): ({ [string]: TextButton }, () -> ())
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui
	local camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = OVERVIEW

	-- Models/Maps/WorldMap is built around the origin: Terrain, plus Pois with one model per POI id.
	local map = WorldMapView.template():Clone()
	map.Name = "WorldMap"
	map:TranslateBy(ORIGIN)
	-- Back the map edges during pans without depending on the lobby floor.
	local backing = Instance.new("Part")
	backing.Name = "MapBacking"
	backing.Anchored, backing.CanCollide, backing.CanTouch, backing.CanQuery = true, false, false, false
	backing.CastShadow = false
	backing.Size = Vector3.new(2048, 1, 2048)
	backing.Position = ORIGIN - Vector3.new(0, 2.5, 0)
	backing.Color = Color3.fromRGB(110, 150, 70)
	backing.Material = Enum.Material.Grass
	backing.Parent = map
	map.Parent = workspace

	-- Each hive city's ships (see WorldMapView.ship).
	local fleets = {}
	local shipParts: { BasePart } = {}
	for _, hive in map.Pois:GetDescendants() do
		if hive:IsA("Model") and hive.Name == "Hive" then
			local fleet = { foot = hive:GetPivot(), radius = hive:GetAttribute("Radius"), height = hive:GetAttribute("Height"), parts = {} }
			for i = 1, WorldMapView.SHIPS do
				local p = Instance.new("Part")
				p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
				p.Size = WorldMapView.SHIP_SIZE
				p.Color = Color3.fromRGB(90, 70, 55)
				p.Parent = map
				fleet.parts[i] = p
				shipParts[#shipParts+1]=p
			end
			table.insert(fleets, fleet)
		end
	end
	local shipCFrames: { CFrame } = {}
	local nextShip=0
	RunService:BindToRenderStep("WorldMapShips", Enum.RenderPriority.Last.Value, function()
		local t = os.clock()
		if t<nextShip or #shipParts==0 then return end
		nextShip=t+1/30
		local n=0
		for _, f in fleets do
			for i=1,#f.parts do
				n+=1
				shipCFrames[n]=f.foot * WorldMapView.ship(i, t, f.radius, f.height)
			end
		end
		workspace:BulkMoveTo(shipParts, shipCFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end)

	local labels: { BillboardGui } = {}
	local buttons: { [string]: TextButton } = {}
	local tween: Tween? = nil
	for _, poi in WorldMap.list do
		local poiModel = map.Pois:FindFirstChild(poi.id) :: Model?
		assert(poiModel, "world map model has no Pois/" .. poi.id)
		local center, size = poiModel:GetBoundingBox()
		local focus = Vector3.new(center.X, ORIGIN.Y, center.Z)
		local anchorPart = Instance.new("Part")
		anchorPart.Anchored = true
		anchorPart.CanCollide = false
		anchorPart.Transparency = 1
		anchorPart.Size = Vector3.one
		anchorPart.Position = center.Position + Vector3.new(0, size.Y / 2 + 2, 0) -- label floats just above it
		anchorPart.Parent = map

		local label = Instance.new("BillboardGui")
		label.Name = "Poi_" .. poi.id
		label.Adornee = anchorPart
		label.Size = UDim2.fromOffset(85, 24)
		label.AlwaysOnTop = true
		label.Active = true -- without it the label's button never gets clicks
		label.ResetOnSpawn = false
		local b = Ui.plate(label, UDim2.fromScale(1, 1), UDim2.new(), true) :: TextButton
		b.BackgroundColor3 = if poi.kind == "city" then Ui.STEEL else Color3.fromRGB(150, 105, 60)
		local t = Ui.text(b, poi.name, UDim2.new(1, -12, 0.8, 0), UDim2.new(0, 6, 0.1, 0), Ui.WHITE)
		t.Name = "Name"
		t.TextXAlignment = Enum.TextXAlignment.Center
		b.Activated:Connect(function()
			for id, other in buttons do
				(other:FindFirstChild("Rim") :: UIStroke).Color = if id == poi.id then Ui.YELLOW else Ui.INK
			end
			onSelect(poi)
			tween = TweenService:Create(camera, TweenInfo.new(0.6, Enum.EasingStyle.Quad), {
				CFrame = CFrame.lookAt(focus + Vector3.new(0, 70, 60), focus),
			})
			tween:Play()
		end)
		buttons[poi.id] = b
		label.Parent = playerGui -- billboards only take clicks and taps when they live in PlayerGui
		table.insert(labels, label)
	end

	if UserInputService.GamepadEnabled then
		GuiService.SelectedObject = buttons[WorldMap.list[1].id]
	end

	-- WASD pans across the ground, Q/E orbit left/right around the ground point in view.
	RunService:BindToRenderStep("WorldMapCamera", Enum.RenderPriority.Camera.Value, function(dt)
		if UserInputService:GetFocusedTextBox() then
			return
		end
		local function key(k: Enum.KeyCode): number
			return if UserInputService:IsKeyDown(k) then 1 else 0
		end
		local forward = key(Enum.KeyCode.W) - key(Enum.KeyCode.S)
		local strafe = key(Enum.KeyCode.D) - key(Enum.KeyCode.A)
		local turn = key(Enum.KeyCode.Q) - key(Enum.KeyCode.E)
		if forward == 0 and strafe == 0 and turn == 0 then
			return
		end
		if tween then
			tween:Cancel() -- player input wins over a POI fly-to
			tween = nil
		end
		local cf = camera.CFrame
		local look, right = cf.LookVector, cf.RightVector
		local flatLook = Vector3.new(look.X, 0, look.Z).Unit
		local flatRight = Vector3.new(right.X, 0, right.Z).Unit
		local pos = cf.Position + (flatLook * forward + flatRight * strafe) * PAN_SPEED * dt
		local pivot = pos + look * ((ORIGIN.Y - pos.Y) / look.Y) -- where the view ray meets the map
		local spin = CFrame.new(pivot) * CFrame.Angles(0, turn * TURN_SPEED * dt, 0) * CFrame.new(-pivot)
		camera.CFrame = spin * (cf.Rotation + pos)
	end)

	local function destroy()
		RunService:UnbindFromRenderStep("WorldMapCamera")
		RunService:UnbindFromRenderStep("WorldMapShips")
		for _, l in labels do
			l:Destroy()
		end
		map:Destroy()
	end
	return buttons, destroy
end

-- A POI info panel: name, a detail line, blurb, a message line and one action button.
function WorldMapView.panel(parent: Instance)
	local panel = Ui.plate(parent, UDim2.fromScale(0.18, 0.19), UDim2.fromScale(0.8, 0.66), false) -- bottom right, above the lore book
	panel.Visible = false
	local p = { frame = panel }
	p.name = Ui.text(panel, "", UDim2.new(1, -36, 0.2, 0), UDim2.new(0, 18, 0.04, 0), Ui.GREEN)
	p.detail = Ui.text(panel, "", UDim2.new(1, -36, 0.1, 0), UDim2.new(0, 18, 0.25, 0), Ui.YELLOW, Enum.Font.BuilderSansBold)
	p.blurb = Ui.text(panel, "", UDim2.new(1, -36, 0.26, 0), UDim2.new(0, 18, 0.37, 0), Ui.WHITE, Enum.Font.BuilderSans)
	p.blurb.TextWrapped = true
	p.blurb.TextYAlignment = Enum.TextYAlignment.Top
	p.message = Ui.text(panel, "", UDim2.new(0.5, -12, 0.14, 0), UDim2.new(0, 18, 0.8, 0), Ui.WHITE, Enum.Font.BuilderSansBold)
	p.message.TextWrapped = true
	p.button = Ui.button(panel, "", UDim2.fromScale(0.44, 0.24), UDim2.fromScale(0.53, 0.71), Ui.GREEN) -- the caller connects it
	p.buttonLabel = p.button.Label
	return p
end

-- Onslaught's map: pick a city or hive and join its server. onClose runs after the player backs out;
-- onFallback runs instead when the server says to play the lobby's own battle (Studio can't join cities).
function WorldMapView.open(onClose: () -> (), onFallback: () -> ())
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui
	local gui = Instance.new("ScreenGui")
	gui.Name = "WorldMapHud"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 10
	local conns: { RBXScriptConnection } = {}

	local panel = WorldMapView.panel(gui)
	panel.buttonLabel.Text = "JOIN BATTLE"
	local selected = nil
	local marching = false
	local guided=Players.LocalPlayer:GetAttribute("Tour")==true
	local confirmMode=false
	local guide=Ui.text(gui,"EXPLORE THE SHELLRAZER   5 / 5    |    Click Glasshollow",UDim2.fromScale(.48,.055),UDim2.fromScale(.23,.08),Ui.YELLOW)
	guide.Visible=guided
	guide.TextXAlignment=Enum.TextXAlignment.Center
	guide.BackgroundColor3=Ui.INK
	guide.BackgroundTransparency=.1
	local labels, destroyScene = WorldMapView.scene(function(poi)
		if guided then
			if poi.id~="glasshollow" then return end
			panel.buttonLabel.Text="ONSLAUGHT"
			guide.Text="Click Onslaught"
			confirmMode=true
		end
		selected = poi
		panel.name.Text = string.upper(poi.name)
		panel.detail.Text = (if poi.kind == "city" then "City" else "Hive") .. "  |  bring " .. poi.heroes .. (if poi.heroes == 1 then " hero" else " heroes")
		panel.blurb.Text = poi.blurb
		panel.message.Text = ""
		panel.frame.Visible = true
		Journey.goTo(poi.id) -- the turtle sets off for it (after the panel, so the join button shows whatever happens here)
	end)

	if guided and labels.glasshollow then
		game:GetService("TweenService"):Create(labels.glasshollow,TweenInfo.new(.65,Enum.EasingStyle.Sine,Enum.EasingDirection.InOut,-1,true),{BackgroundColor3=Color3.fromRGB(201,142,28)}):Play()
	end
	-- The hub's turtle: where you are. A shell and a head, crawling over the ground toward the place you picked.
	local turtle = Instance.new("Model")
	turtle.Name = "WorldMapTurtle"
	local function blob(size: Vector3, at: Vector3, color: Color3): Part
		local p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery = true, false, false
		p.Size = size
		p.Color = color
		p.CFrame = CFrame.new(at)
		Instance.new("SpecialMesh").Parent = p -- a sphere mesh by default
		p.Parent = turtle
		return p
	end
	turtle.PrimaryPart = blob(Vector3.new(5, 2.5, 4), Vector3.zero, Color3.fromRGB(95, 120, 60))
	blob(Vector3.new(2, 1.5, 1.5), Vector3.new(3, -0.4, 0), Color3.fromRGB(130, 170, 80)) -- head, facing +x
	turtle.Parent = workspace
	local ground = RaycastParams.new()
	ground.FilterType = Enum.RaycastFilterType.Include
	ground.FilterDescendantsInstances = { (workspace:FindFirstChild("WorldMap") :: Model):FindFirstChild("Terrain") :: Instance } -- the ground, not up the cities
	RunService:BindToRenderStep("WorldMapTurtle", Enum.RenderPriority.Last.Value, function()
		local pos, heading = Journey.now()
		local top = ORIGIN + Vector3.new(pos.X, 100, pos.Y)
		local hit = workspace:Raycast(top, Vector3.new(0, -200, 0), ground)
		local at = (if hit then hit.Position else Vector3.new(top.X, ORIGIN.Y, top.Z)) + Vector3.new(0, 1, 0)
		turtle:PivotTo(CFrame.lookAt(at, at + Vector3.new(heading.X, 0, heading.Y)) * CFrame.Angles(0, math.pi / 2, 0)) -- lookAt faces -z; the head is at +x
	end)

	local function close(after: (() -> ())?)
		for _, c in conns do
			c:Disconnect()
		end
		RunService:UnbindFromRenderStep("WorldMapTurtle")
		turtle:Destroy()
		destroyScene()
		gui:Destroy()
		;(after or onClose)()
	end

	Ui.button(gui, "< BACK", UDim2.fromScale(0.09, 0.05), UDim2.fromScale(0.03, 0.025), Ui.YELLOW, function()
		close()
	end)
	Ui.sign(gui, "ONSLAUGHT: CHOOSE A BATTLE", UDim2.fromScale(0.25, 0.05), UDim2.fromScale(0.72, 0.025))
	-- Bottom-left: faction symbol, your hero, then its name and title. Tap it to change hero.
	local DARK = Ui.INK
	local card = Instance.new("TextButton")
	card.Text = ""
	card.BackgroundTransparency = 1
	card.Size = UDim2.fromScale(0.9, 0.28)
	card.Position = UDim2.fromScale(0.07, 0.7)
	card.Parent = gui
	local cardShape = Instance.new("UIAspectRatioConstraint") -- the mockup's shape, so wide screens don't stretch it
	cardShape.AspectRatio = 2.42
	cardShape.Parent = card
	-- The faction button: your faction's symbol (a "?" in none). Opens the faction panel.
	local emblem = Ui.plate(card, UDim2.fromScale(0.71 / 2.42, 0.71), UDim2.fromScale(0, 0.24), true) -- square: 0.71 of the card's height on each side
	local symbol = Ui.text(emblem, "", UDim2.fromScale(0.7, 0.7), UDim2.fromScale(0.15, 0.15), Ui.WHITE)
	symbol.TextXAlignment = Enum.TextXAlignment.Center
	local function showFaction()
		local f = Factions.byId[Players.LocalPlayer:GetAttribute("Faction") or ""]
		symbol.Text = if f then f.symbol else "?"
		emblem.BackgroundColor3 = if f then f.color else Ui.STEEL
	end
	showFaction()
	table.insert(conns, Players.LocalPlayer:GetAttributeChangedSignal("Faction"):Connect(showFaction))
	emblem.Activated:Connect(function()
		FactionPanel.open(playerGui)
	end)
	-- Bottom-right: the lore book.
	local book = Ui.button(gui, "📖", UDim2.fromScale(0.05, 0.08), UDim2.fromScale(0.93, 0.89), Ui.WHITE, function()
		LoreBook.open(playerGui)
	end)
	Instance.new("UIAspectRatioConstraint").Parent = book
	local stage = Instance.new("Frame")
	stage.BackgroundTransparency = 1
	stage.ClipsDescendants = true
	stage.Size = UDim2.fromScale(0.2, 1)
	stage.Position = UDim2.fromScale(0.303, 0)
	stage.Parent = card
	local function tag(y: number, w: number, h: number): TextLabel
		local t = Instance.new("TextLabel")
		t.Position = UDim2.fromScale(0.513, y)
		t.Size = UDim2.fromScale(w, h)
		t.BackgroundColor3 = DARK
		t.BorderSizePixel = 0
		t.TextColor3 = Color3.new(1, 1, 1)
		t.Font = Enum.Font.BuilderSansBold
		t.TextScaled = true
		t.TextXAlignment = Enum.TextXAlignment.Left
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft, pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 3), UDim.new(0.12, 0), UDim.new(0.12, 0)
		pad.Parent = t
		t.Parent = card
		return t
	end
	local nameTag = tag(0.51, 0.25, 0.14)
	local titleTag = tag(0.68, 0.4, 0.22)
	local player = Players.LocalPlayer
	local function showHero()
		local hero = Heroes.byId[player:GetAttribute("Hero")] or Heroes.byId[Heroes.default]
		nameTag.Text = string.upper(hero.name)
		titleTag.Text = string.upper(hero.title)
		stage:ClearAllChildren()
		local model = Heroes.buildModel(Progression.apply(player, Heroes.equipped(player, hero))) -- with its banner
		-- Models face -Z, toward the camera below: turn 45 degrees to screen right and tilt up a little.
		model:PivotTo(CFrame.Angles(0, math.rad(45), 0) * CFrame.Angles(math.rad(12), 0, 0))
		local cf, size = model:GetBoundingBox()
		-- Half the old distance doubles the hero; aiming above its middle drops it so the frame cuts off its legs.
		local aim = cf.Position + Vector3.new(0, size.Y * 0.2, 0)
		Ui.viewport(stage, model, CFrame.lookAt(aim + Vector3.new(0, 0, -size.Magnitude * 0.8), aim))
	end
	showHero()
	table.insert(conns, player:GetAttributeChangedSignal("Hero"):Connect(showHero))
	table.insert(conns, player:GetAttributeChangedSignal("HeroProgress"):Connect(showHero))
	card.Activated:Connect(function()
		HeroSelect.open(playerGui, player:GetAttribute("Hero") or Heroes.default)
	end)

	panel.button.Activated:Connect(function()
		if selected and not marching then
			if confirmMode then
				confirmMode=false
				panel.buttonLabel.Text="JOIN"
				guide.Text="Click Join"
				return
			end
			marching = true
			panel.message.Text = "Asking for orders..."
			joinCity:FireServer(selected.id)
		end
	end)
	table.insert(conns, joinResult.OnClientEvent:Connect(function(ok: boolean, text: string, fallback: boolean?)
		panel.message.Text = text
		marching = ok or fallback == true -- stays locked while the teleport runs; unlocks on failure
		if fallback then
			close(onFallback)
		end
	end))

	gui.Parent = playerGui
end

return WorldMapView
