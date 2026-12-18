-- Hero select: a scrolling three-wide portrait grid on the left (scroll bar on the far left), the chosen hero in 3D on the right.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")

local Heroes = require(ReplicatedStorage.Shared.Heroes)
local Factions = require(ReplicatedStorage.Shared.Factions)
local Ui = require(script.Parent.Ui)
local pickHero = ReplicatedStorage:WaitForChild("PickHero") :: RemoteEvent

local HeroSelect = {}

local TIER_NOTE = {
	free = "Free",
	grind = "Earned by playing",
	pass = "Game pass",
}

-- Camera on the hero's face, for portraits.
function HeroSelect.faceCamera(model: Model): CFrame
	local head = ((model:FindFirstChild("Head") or model:FindFirstChild("Body")) :: BasePart).Position
	return CFrame.lookAt(head + Vector3.new(0.8, 0.6, -4.5), head)
end

-- Camera showing the whole hero from the front-left.
function HeroSelect.fullCamera(model: Model): CFrame
	local cf, size = model:GetBoundingBox()
	local dist = size.Magnitude * 1.5
	return CFrame.lookAt(cf.Position + Vector3.new(0.6, 0.45, -1).Unit * dist, cf.Position)
end

-- Opens over everything; calls onConfirm(heroId), if given, when the player locks a hero in.
function HeroSelect.open(playerGui: PlayerGui, currentId: string, onConfirm: ((string) -> ())?)
	local gui = Instance.new("ScreenGui")
	gui.Name = "HeroSelect"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 20
	local bg = Ui.sheet(gui)
	local spin: RBXScriptConnection? = nil

	local function close()
		if spin then
			spin:Disconnect()
		end
		gui:Destroy()
	end

	local back = Ui.plate(bg, UDim2.fromScale(0.14, 0.07), UDim2.fromScale(0.03, 0.03), true) :: TextButton
	Ui.text(back, "< BACK", UDim2.fromScale(0.8, 0.7), UDim2.fromScale(0.1, 0.15), Ui.YELLOW)
	back.Activated:Connect(close)
	local heading = Ui.text(bg, "CHOOSE YOUR HERO", UDim2.fromScale(0.5, 0.07), UDim2.fromScale(0.47, 0.03), Ui.YELLOW)
	heading.TextXAlignment = Enum.TextXAlignment.Right

	-- Right panel: the selected hero.
	local right = Ui.plate(bg, UDim2.fromScale(0.5, 0.84), UDim2.fromScale(0.47, 0.13), false)
	local stage = Instance.new("Frame")
	stage.BackgroundTransparency = 1
	stage.Size = UDim2.fromScale(1, 0.6)
	stage.Parent = right
	local nameLabel = Ui.text(right, "", UDim2.new(1, -24, 0.09, 0), UDim2.new(0, 12, 0.6, 0), Ui.GREEN)
	local titleLabel = Ui.text(right, "", UDim2.new(1, -24, 0.05, 0), UDim2.new(0, 12, 0.69, 0), Ui.WHITE, Enum.Font.GothamBold)
	local statsLabel = Ui.text(right, "", UDim2.new(1, -24, 0.1, 0), UDim2.new(0, 12, 0.75, 0), Ui.WHITE, Enum.Font.GothamBold)
	statsLabel.TextWrapped = true
	local confirm = Ui.plate(right, UDim2.fromScale(0.34, 0.11), UDim2.fromScale(0.63, 0.87), true) :: TextButton
	local confirmLabel = Ui.text(confirm, "", UDim2.fromScale(0.86, 0.7), UDim2.fromScale(0.07, 0.15), Ui.GREEN)
	confirmLabel.TextXAlignment = Enum.TextXAlignment.Center
	local tierLabel = Ui.text(right, "", UDim2.new(0.58, 0, 0.06, 0), UDim2.new(0, 12, 0.9, 0), Ui.YELLOW, Enum.Font.GothamBold)

	-- Left panel: the roster.
	local left = Ui.plate(bg, UDim2.fromScale(0.42, 0.84), UDim2.fromScale(0.03, 0.13), false)
	local scroll = Instance.new("ScrollingFrame")
	scroll.Size = UDim2.new(1, -12, 1, -12)
	scroll.Position = UDim2.fromOffset(6, 6)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.VerticalScrollBarPosition = Enum.VerticalScrollBarPosition.Left
	scroll.ScrollBarThickness = 10
	scroll.ScrollBarImageColor3 = Ui.INK
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.new()
	scroll.Parent = left
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 18) -- room for the scroll bar
	pad.PaddingTop = UDim.new(0, 4)
	pad.Parent = scroll
	local grid = Instance.new("UIGridLayout")
	grid.CellPadding = UDim2.fromOffset(8, 8)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = scroll
	local function fitGrid()
		local cell = math.floor((scroll.AbsoluteSize.X - 18 - 16 - 12) / 3)
		grid.CellSize = UDim2.fromOffset(cell, math.floor(cell * 1.15))
	end
	scroll:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitGrid)
	fitGrid()

	local selectedId = currentId
	local cells: { [string]: GuiObject } = {}

	local function show(id: string)
		selectedId = id
		local hero = Heroes.byId[id]
		for cid, cell in cells do
			(cell:FindFirstChild("Rim") :: UIStroke).Color = if cid == id then Ui.YELLOW else Ui.INK
		end

		if spin then
			spin:Disconnect()
		end
		stage:ClearAllChildren()
		local model = Heroes.buildModel(hero)
		local pivot = model:GetPivot()
		local _, cam = Ui.viewport(stage, model, CFrame.new())
		cam.CFrame = HeroSelect.fullCamera(model)
		local angle = 0
		spin = RunService.RenderStepped:Connect(function(dt)
			angle += dt * 0.6
			model:PivotTo(pivot * CFrame.Angles(0, angle, 0))
		end)

		local unlocked = Heroes.unlocked(hero, Players.LocalPlayer)
		nameLabel.Text = hero.name
		titleLabel.Text = hero.title
		statsLabel.Text = string.format(
			"Max HP %d   Damage %d   Armor Piercing %d   Light Armor %d   Heavy Armor %d",
			hero.hp, hero.damage, hero.ap, hero.lightArmor, hero.heavyArmor
		)
		local faction = hero.faction and Factions.byId[hero.faction]
		tierLabel.Text = (if faction then faction.name .. " members" else TIER_NOTE[hero.tier]) .. (if unlocked then "" else "  (locked)")
		confirmLabel.Text = if id == currentId then "SELECTED" elseif unlocked then "CHOOSE" else "LOCKED"
		confirmLabel.TextColor3 = if unlocked then Ui.GREEN else Ui.DIM
		confirm.AutoButtonColor = unlocked
	end

	confirm.Activated:Connect(function()
		local hero = Heroes.byId[selectedId]
		if not Heroes.unlocked(hero, Players.LocalPlayer) then
			return
		end
		pickHero:FireServer(selectedId)
		if onConfirm then
			onConfirm(selectedId)
		end
		close()
	end)

	for i, hero in Heroes.list do
		local cell = Ui.plate(scroll, UDim2.new(), UDim2.new(), true) :: TextButton
		cell.LayoutOrder = i
		cell.BackgroundColor3 = Ui.STEEL:Lerp(Ui.WHITE, 0.25)
		cells[hero.id] = cell

		local face = Instance.new("Frame")
		face.BackgroundTransparency = 1
		face.Size = UDim2.fromScale(1, 0.8)
		face.Parent = cell
		local model = Heroes.buildModel(hero)
		local vp = Ui.viewport(face, model, HeroSelect.faceCamera(model))

		local label = Ui.text(cell, hero.name, UDim2.fromScale(0.9, 0.18), UDim2.fromScale(0.05, 0.8), Ui.WHITE)
		label.TextXAlignment = Enum.TextXAlignment.Center
		if not Heroes.unlocked(hero, Players.LocalPlayer) then
			vp.ImageColor3 = Color3.fromRGB(90, 90, 90)
			Ui.text(cell, "🔒", UDim2.fromScale(0.3, 0.25), UDim2.fromScale(0.66, 0.04), Ui.WHITE, Enum.Font.GothamBold)
		end
		cell.Activated:Connect(function()
			show(hero.id)
		end)
	end

	show(currentId)
	gui.Parent = playerGui
	if UserInputService.GamepadEnabled then
		GuiService.SelectedObject = cells[currentId]
	end
	return close
end

-- The hero button (main menu and world map, bottom-left): the selected hero in 3D. Opens hero select.
-- Follows the player's "Hero" attribute, so every copy updates when the server accepts a pick.
function HeroSelect.button(parent: Instance, size: UDim2, pos: UDim2): TextButton
	local player = Players.LocalPlayer
	local b = Ui.plate(parent, size, pos, true) :: TextButton
	local stage = Instance.new("Frame")
	stage.BackgroundTransparency = 1
	stage.Size = UDim2.fromScale(1, 0.78)
	stage.Parent = b
	local label = Ui.text(b, "", UDim2.new(1, -16, 0.2, 0), UDim2.new(0, 8, 0.78, 0), Ui.YELLOW)
	label.TextXAlignment = Enum.TextXAlignment.Center

	local function refresh()
		local hero = Heroes.byId[player:GetAttribute("Hero")] or Heroes.byId[Heroes.default]
		stage:ClearAllChildren()
		local model = Heroes.buildModel(hero)
		Ui.viewport(stage, model, HeroSelect.fullCamera(model))
		label.Text = hero.name
	end
	refresh()
	local conn = player:GetAttributeChangedSignal("Hero"):Connect(refresh)
	b.Destroying:Connect(function()
		conn:Disconnect()
	end)

	b.Activated:Connect(function()
		HeroSelect.open(player:WaitForChild("PlayerGui") :: PlayerGui, player:GetAttribute("Hero") or Heroes.default)
	end)
	return b
end

return HeroSelect
