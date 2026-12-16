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
local joinCity = ReplicatedStorage:WaitForChild("JoinCity") :: RemoteEvent
local joinResult = ReplicatedStorage:WaitForChild("JoinResult") :: RemoteEvent

local ORIGIN = Vector3.new(0, 3000, 0) -- well above the battle map, so the two never overlap
-- Close and steep enough that the top of the view still lands on the (520 x 340) ground: no sky showing.
local OVERVIEW = CFrame.lookAt(ORIGIN + Vector3.new(0, 80, 44), ORIGIN)
local PAN_SPEED = 80 -- studs per second
local TURN_SPEED = math.rad(90) -- per second

local WorldMapView = {}

-- The 3D map with a clickable label per POI. Shared by Onslaught's map and the campaign map.
-- onSelect(poi) runs when a label is tapped. Returns the labels by POI id and a destroy function.
function WorldMapView.scene(onSelect: (any) -> ()): ({ [string]: TextButton }, () -> ())
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui
	local camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = OVERVIEW

	-- Models/Maps/WorldMap is built around the origin: Terrain, plus Pois with one model per POI id.
	local map = ReplicatedStorage.Shared.Models.Maps.WorldMap:Clone()
	map.Name = "WorldMap"
	map:TranslateBy(ORIGIN)
	map.Parent = workspace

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
		for _, l in labels do
			l:Destroy()
		end
		map:Destroy()
	end
	return buttons, destroy
end

-- A POI info panel: name, a detail line, blurb, a message line and one action button.
function WorldMapView.panel(parent: Instance)
	local panel = Ui.plate(parent, UDim2.fromScale(0.18, 0.19), UDim2.fromScale(0.8, 0.78), false) -- bottom-right corner
	panel.Visible = false
	local p = { frame = panel }
	p.name = Ui.text(panel, "", UDim2.new(1, -24, 0.2, 0), UDim2.new(0, 12, 0.04, 0), Ui.GREEN)
	p.detail = Ui.text(panel, "", UDim2.new(1, -24, 0.1, 0), UDim2.new(0, 12, 0.25, 0), Ui.YELLOW, Enum.Font.GothamBold)
	p.blurb = Ui.text(panel, "", UDim2.new(1, -24, 0.26, 0), UDim2.new(0, 12, 0.37, 0), Ui.WHITE, Enum.Font.Gotham)
	p.blurb.TextWrapped = true
	p.blurb.TextYAlignment = Enum.TextYAlignment.Top
	p.message = Ui.text(panel, "", UDim2.new(0.5, -12, 0.14, 0), UDim2.new(0, 12, 0.8, 0), Ui.WHITE, Enum.Font.GothamBold)
	p.message.TextWrapped = true
	p.button = Ui.plate(panel, UDim2.fromScale(0.44, 0.24), UDim2.fromScale(0.53, 0.71), true) :: TextButton
	p.buttonLabel = Ui.text(p.button, "", UDim2.fromScale(0.9, 0.7), UDim2.fromScale(0.05, 0.15), Ui.GREEN)
	p.buttonLabel.TextXAlignment = Enum.TextXAlignment.Center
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
	local _, destroyScene = WorldMapView.scene(function(poi)
		selected = poi
		panel.name.Text = poi.name
		panel.detail.Text = (if poi.kind == "city" then "City" else "Hive") .. "  |  bring " .. poi.heroes .. (if poi.heroes == 1 then " hero" else " heroes")
		panel.blurb.Text = poi.blurb
		panel.message.Text = ""
		panel.frame.Visible = true
	end)

	local function close(after: (() -> ())?)
		for _, c in conns do
			c:Disconnect()
		end
		destroyScene()
		gui:Destroy()
		;(after or onClose)()
	end

	local back = Ui.plate(gui, UDim2.fromScale(0.07, 0.035), UDim2.fromScale(0.03, 0.03), true) :: TextButton
	Ui.text(back, "< BACK", UDim2.fromScale(0.8, 0.7), UDim2.fromScale(0.1, 0.15), Ui.YELLOW)
	back.Activated:Connect(function()
		close()
	end)
	local title = Ui.text(gui, "ONSLAUGHT: CHOOSE A BATTLE", UDim2.fromScale(0.25, 0.035), UDim2.fromScale(0.72, 0.03), Ui.YELLOW)
	title.TextXAlignment = Enum.TextXAlignment.Right
	-- Bottom-left: faction symbol, your hero, then its name and title. Tap it to change hero.
	local DARK = Color3.fromRGB(28, 28, 28)
	local card = Instance.new("TextButton")
	card.Text = ""
	card.BackgroundTransparency = 1
	card.Size = UDim2.fromScale(0.9, 0.28)
	card.Position = UDim2.fromScale(0.07, 0.7)
	card.Parent = gui
	local cardShape = Instance.new("UIAspectRatioConstraint") -- the mockup's shape, so wide screens don't stretch it
	cardShape.AspectRatio = 2.42
	cardShape.Parent = card
	-- shortcut: no faction data or emblem art yet; a drawn crosshair stands in. Swap in an ImageLabel per faction.
	local emblem = Instance.new("Frame")
	emblem.Size = UDim2.fromScale(0.71 / 2.42, 0.71) -- square: 0.71 of the card's height on each side
	emblem.Position = UDim2.fromScale(0, 0.24)
	emblem.BackgroundColor3 = DARK
	emblem.BorderSizePixel = 0
	emblem.Parent = card
	local function piece(w: number, h: number): Frame
		local f = Instance.new("Frame")
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = UDim2.fromScale(0.5, 0.5)
		f.Size = UDim2.fromScale(w, h)
		f.BackgroundColor3 = Color3.new(1, 1, 1)
		f.BorderSizePixel = 0
		f.Parent = emblem
		return f
	end
	local ring = piece(0.5, 0.5)
	ring.BackgroundTransparency = 1
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.5, 0)
	round.Parent = ring
	local ringLine = Instance.new("UIStroke")
	ringLine.Color, ringLine.Thickness = Color3.new(1, 1, 1), 3
	ringLine.Parent = ring
	piece(0.05, 0.8)
	piece(0.8, 0.05)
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
		t.Font = Enum.Font.SourceSans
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
		local model = Heroes.buildModel(hero)
		-- Models face -Z, toward the camera below: turn 45 degrees to screen right and tilt up a little.
		model:PivotTo(CFrame.Angles(0, math.rad(45), 0) * CFrame.Angles(math.rad(12), 0, 0))
		local cf, size = model:GetBoundingBox()
		-- Half the old distance doubles the hero; aiming above its middle drops it so the frame cuts off its legs.
		local aim = cf.Position + Vector3.new(0, size.Y * 0.2, 0)
		Ui.viewport(stage, model, CFrame.lookAt(aim + Vector3.new(0, 0, -size.Magnitude * 0.8), aim))
	end
	showHero()
	table.insert(conns, player:GetAttributeChangedSignal("Hero"):Connect(showHero))
	card.Activated:Connect(function()
		HeroSelect.open(playerGui, player:GetAttribute("Hero") or Heroes.default)
	end)

	panel.button.Activated:Connect(function()
		if selected and not marching then
			marching = true
			panel.message.Text = "Asking for orders..."
			joinCity:FireServer(selected.id)
		end
	end)
	table.insert(conns, joinResult.OnClientEvent:Connect(function(ok: boolean, text: string, fallback: boolean?)
		panel.message.Text = text
		marching = ok or fallback == true -- stays locked while the teleport runs; unlocks on failure
		if fallback then
			task.delay(1.5, close, onFallback)
		end
	end))

	gui.Parent = playerGui
end

return WorldMapView
