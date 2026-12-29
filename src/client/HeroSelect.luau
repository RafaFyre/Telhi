-- The hero screen (laid out after BH2's): on the left every hero three wide (scroll bar on the far left) over the Upgrades
-- button; in the middle the picked hero's level, name and stats, with Abilities, Skill Tree, Equipment, Weapons and Banners underneath; on
-- the right its model over the button that equips or buys it; Prestige and Coin at the top right.
-- Abilities, Equipment (the weapons it carries: Equipment.luau), Weapons (their permanent upgrades) and Banners slide all that left to make room for a window.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local MarketplaceService = game:GetService("MarketplaceService")

local Heroes = require(ReplicatedStorage.Shared.Heroes)
local Factions = require(ReplicatedStorage.Shared.Factions)
local Progression = require(ReplicatedStorage.Shared.Progression)
local WeaponUpgrades = require(ReplicatedStorage.Shared.WeaponUpgrades)
local AbilityText = require(ReplicatedStorage.Shared.AbilityText)
local Ui = require(script.Parent.Ui)
local SkillTree = require(script.Parent.SkillTree)
local Equipment = require(script.Parent.Equipment)
local pickHero = ReplicatedStorage:WaitForChild("PickHero") :: RemoteEvent
local heroCmd = ReplicatedStorage:WaitForChild("HeroCmd") :: RemoteEvent

local HeroSelect = {}

local ORANGE = Color3.fromRGB(230, 150, 60)
local BLUE = Color3.fromRGB(125, 175, 210)
local DARK = Color3.fromRGB(55, 55, 55)
local LOCKED = Color3.fromRGB(110, 110, 110) -- tints a locked hero's portrait
local ROMAN = { "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X" }
local SLIDE = 0.34 -- how far left the screen moves for the side window (of its width)
local SLIDE_TIME = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local STATS = {
	{ "hp", "Max HP" },
	{ "lightArmor", "Light Armor" },
	{ "heavyArmor", "Heavy Armor" },
	{ "speed", "Speed" },
}

-- 12345 -> "12,345"
local function commas(n: number): string
	local s = tostring(n):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
	return s
end
assert(commas(0) == "0" and commas(500) == "500" and commas(123456) == "123,456" and commas(1234567) == "1,234,567")

-- Camera on the hero's face, for portraits: square on its eyes, as far off as they are wide apart, whatever its size.
-- (A rider's Head is in a group of its own, and its mount has eyes too; the round heroes have no Head, just eyes.)
function HeroSelect.faceCamera(model: Model): CFrame
	local low, high = Vector3.one * math.huge, Vector3.one * -math.huge
	for _, p in (model:FindFirstChild("Head", true) or model):GetDescendants() do
		if p:IsA("BasePart") and (p.Name == "Eye" or p.Name == "Main Eye" or p.Name == "Secondary Eye") then
			low, high = low:Min(p.Position - p.Size / 2), high:Max(p.Position + p.Size / 2)
		end
	end
	assert(low.X < high.X, model.Name .. " has no eyes to point the camera at")
	local wide = high.X - low.X
	local face = (low + high) / 2 - Vector3.yAxis * wide * 0.08 -- the mouth is under them
	return CFrame.lookAt(face + Vector3.new(0.18, 0, -1).Unit * wide * 2.3, face)
end

-- A headshot of `model` filling `parent`, live: it breathes, blinks and looks around (BugAnim), so it never jumps as a loop would.
function HeroSelect.headshot(parent: Instance, model: Model): ViewportFrame
	model:SetAttribute("Still", true) -- facing the camera, not turning
	local vp = Ui.viewport(parent, model, HeroSelect.faceCamera(model))
	CollectionService:AddTag(model, "BugShow")
	return vp
end

-- Camera showing the whole hero from the front-left.
function HeroSelect.fullCamera(model: Model): CFrame
	local cf, size = model:GetBoundingBox()
	local dist = size.Magnitude * 1.5
	return CFrame.lookAt(cf.Position + Vector3.new(0.6, 0.45, -1).Unit * dist, cf.Position)
end

local function clear(parent: Instance, size: UDim2, pos: UDim2): Frame
	local f = Instance.new("Frame")
	f.BackgroundTransparency = 1
	f.Size = size
	f.Position = pos
	f.Parent = parent
	return f
end

local function centred(t: TextLabel): TextLabel
	t.TextXAlignment = Enum.TextXAlignment.Center
	return t
end

-- A round token with a glyph (the currencies' icons), `height` of its parent's height across.
local function token(parent: Instance, glyph: string, color: Color3, pos: UDim2, height: number): Frame
	local f = clear(parent, UDim2.fromScale(height, height), pos)
	f.SizeConstraint = Enum.SizeConstraint.RelativeYY
	f.BackgroundTransparency = 0
	f.BackgroundColor3 = color
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.5, 0)
	round.Parent = f
	local rim = Instance.new("UIStroke")
	rim.Color = Ui.INK
	rim.Thickness = 1
	rim.Parent = f
	centred(Ui.text(f, glyph, UDim2.fromScale(0.8, 0.8), UDim2.fromScale(0.1, 0.1), Ui.WHITE))
	return f
end

-- A scrolling column in `parent`, scroll bar on the left.
local function scroller(parent: Instance, size: UDim2, pos: UDim2): ScrollingFrame
	local s = Instance.new("ScrollingFrame")
	s.Size = size
	s.Position = pos
	s.BackgroundTransparency = 1
	s.BorderSizePixel = 0
	s.VerticalScrollBarPosition = Enum.VerticalScrollBarPosition.Left
	s.VerticalScrollBarInset = Enum.ScrollBarInset.Always
	s.ScrollBarThickness = 10
	s.ScrollBarImageColor3 = Ui.DIM
	s.AutomaticCanvasSize = Enum.AutomaticSize.Y
	s.CanvasSize = UDim2.new()
	local pad = Instance.new("UIPadding") -- room for the rims
	pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 8), UDim.new(0, 4)
	pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 4), UDim.new(0, 4)
	pad.Parent = s
	s.Parent = parent
	return s
end

-- Opens over everything, on hero currentId.
function HeroSelect.open(playerGui: PlayerGui, currentId: string)
	local player = Players.LocalPlayer
	local gui = Instance.new("ScreenGui")
	gui.Name = "HeroSelect"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 20
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	local bg = Ui.sheet(gui)
	bg.BackgroundTransparency = 0
	bg.Active = true
	bg.ClipsDescendants = true
	-- Everything is placed on a 16:9 canvas, so it keeps its proportions on any screen. `main` is what slides.
	local canvas = clear(bg, UDim2.fromScale(1, 1), UDim2.fromScale(0.5, 0.5))
	canvas.AnchorPoint = Vector2.new(0.5, 0.5)
	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.AspectRatio = 16 / 9
	aspect.Parent = canvas
	local main = clear(canvas, UDim2.fromScale(1, 1), UDim2.new())

	local conns: { RBXScriptConnection } = {}
	local spin: RBXScriptConnection? = nil
	local selectedId = currentId
	local sideKind: string? = nil -- "Abilities", "Equipment", "Weapons" or "Banners" while the side window is open
	local openSide: (string?) -> ()

	local function close()
		for _, c in conns do
			c:Disconnect()
		end
		if spin then
			spin:Disconnect()
		end
		gui:Destroy()
	end

	-- Right: the hero on a plate.
	local paper = Ui.plate(main, UDim2.fromScale(0.385, 0.87), UDim2.fromScale(0.595, 0.1), false)
	local disc = token(paper, "", Ui.INK, UDim2.fromScale(0.5, 0.42), 0.62)
	disc.AnchorPoint = Vector2.new(0.5, 0.5)
	disc.BackgroundTransparency = 0.6;
	(disc:FindFirstChildOfClass("UIStroke") :: UIStroke).Color = Ui.DIM
	local stage = clear(paper, UDim2.fromScale(1, 0.8), UDim2.fromScale(0, 0.02))

	-- Middle: level, name, title and stats, then the five buttons.
	local levelPlate = Ui.plate(main, UDim2.fromScale(0.07, 0.125), UDim2.fromScale(0.355, 0.1), false)
	levelPlate.BackgroundColor3 = BLUE
	centred(Ui.text(levelPlate, "LEVEL", UDim2.fromScale(0.8, 0.22), UDim2.fromScale(0.1, 0.08), Ui.WHITE))
	local levelLabel = centred(Ui.text(levelPlate, "", UDim2.fromScale(0.8, 0.6), UDim2.fromScale(0.1, 0.33), Ui.WHITE))
	local nameLabel = Ui.text(main, "", UDim2.fromScale(0.145, 0.075), UDim2.fromScale(0.437, 0.095), ORANGE)
	local titleLabel = Ui.text(main, "", UDim2.fromScale(0.145, 0.045), UDim2.fromScale(0.437, 0.175), Ui.WHITE)

	local statBox = Ui.plate(main, UDim2.fromScale(0.225, 0.29), UDim2.fromScale(0.355, 0.25), false)
	local statLabels = {}
	for i = 1, #STATS + 2 do -- and its two weapons
		local l = Ui.text(statBox, "", UDim2.fromScale(0.9, 0.13), UDim2.fromScale(0.05, 0.05 + (i - 1) * 0.155), Ui.WHITE)
		l.RichText = true
		statLabels[i] = l
	end

	local function menuButton(text: string, y: number, color: Color3, onClick: () -> ())
		Ui.button(main, text, UDim2.fromScale(0.165, 0.073), UDim2.fromScale(0.355, y), color, onClick)
	end
	menuButton("Abilities", 0.56, Ui.WHITE, function()
		openSide("Abilities")
	end)
	menuButton("Skill Tree", 0.64, BLUE, function()
		SkillTree.open(playerGui, Heroes.byId[selectedId])
	end)
	menuButton("Equipment", 0.72, Ui.GREEN, function()
		openSide("Equipment")
	end)
	menuButton("Weapons", 0.8, ORANGE, function()
		openSide("Weapons")
	end)
	menuButton("Banners", 0.88, Ui.YELLOW, function()
		openSide("Banners")
	end)

	-- Left: the hero window, and Upgrades under it: each one is a level, which is a point for the skill tree.
	Ui.text(main, "HERO SELECT", UDim2.fromScale(0.22, 0.05), UDim2.fromScale(0.055, 0.11), Ui.WHITE)
	local window = Ui.plate(main, UDim2.fromScale(0.29, 0.56), UDim2.fromScale(0.04, 0.17), false)
	local scroll = scroller(window, UDim2.new(1, -12, 1, -12), UDim2.fromOffset(6, 6))
	local grid = Instance.new("UIGridLayout")
	grid.CellPadding = UDim2.fromOffset(8, 8)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = scroll
	local function fitGrid()
		local cell = math.max(1, math.floor((scroll.AbsoluteSize.X - 10 - 12 - 16) / 3)) -- less the scroll bar, padding and gaps
		grid.CellSize = UDim2.fromOffset(cell, cell)
	end
	scroll:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitGrid)
	fitGrid()

	local upgrades = Ui.plate(main, UDim2.fromScale(0.2, 0.12), UDim2.fromScale(0.14, 0.775), true) :: TextButton
	Ui.text(upgrades, "Upgrades", UDim2.fromScale(0.7, 0.5), UDim2.fromScale(0.05, 0.08), Ui.WHITE)
	local upgradeCost = Ui.text(upgrades, "", UDim2.fromScale(0.9, 0.26), UDim2.fromScale(0.05, 0.65), Ui.WHITE)
	local upgradeCount = Ui.text(upgrades, "", UDim2.fromScale(0.18, 0.5), UDim2.fromScale(0.77, 0.08), Ui.YELLOW)
	upgradeCount.TextXAlignment = Enum.TextXAlignment.Right
	upgrades.Activated:Connect(function()
		heroCmd:FireServer("level", selectedId) -- the server checks the Coin
	end)

	-- Bottom right: equip the hero (a check, or its priority when several are equipped), or buy it.
	local caption = Ui.text(paper, "", UDim2.fromScale(0.62, 0.06), UDim2.fromScale(0.04, 0.875), Ui.WHITE)
	caption.TextXAlignment = Enum.TextXAlignment.Right
	local priceToken = token(paper, "C", Ui.YELLOW, UDim2.fromScale(0.7, 0.765), 0.055)
	local priceLabel = Ui.text(paper, "", UDim2.fromScale(0.17, 0.055), UDim2.fromScale(0.785, 0.765), Ui.WHITE)
	local action = Ui.plate(paper, UDim2.fromScale(0.25, 0.14), UDim2.fromScale(0.7, 0.835), true) :: TextButton
	local actionLabel = centred(Ui.text(action, "", UDim2.fromScale(0.8, 0.8), UDim2.fromScale(0.1, 0.1), Ui.WHITE))
	action.Activated:Connect(function()
		if Heroes.unlocked(Heroes.byId[selectedId], player) then
			pickHero:FireServer(selectedId)
		else
			heroCmd:FireServer("buy", selectedId) -- the server checks the price
		end
	end)

	-- Top: back, then Prestige and Coin. These stay put when the rest slides.
	local top = clear(canvas, UDim2.fromScale(1, 0.08), UDim2.new())
	Ui.button(top, "< BACK", UDim2.fromScale(0.12, 0.8), UDim2.fromScale(0.01, 0.12), Ui.YELLOW, function()
		if sideKind then
			openSide(nil)
		else
			close()
		end
	end)
	Ui.plate(top, UDim2.fromScale(0.59, 0.88), UDim2.fromScale(0.355, 0.08), false, 0.3) -- keeps the girder from behind the numbers
	local nextLabel = Ui.text(top, "", UDim2.fromScale(0.27, 0.55), UDim2.fromScale(0.36, 0.25), Ui.WHITE)
	nextLabel.TextXAlignment = Enum.TextXAlignment.Right
	nextLabel.RichText = true
	token(top, "★", BLUE, UDim2.fromScale(0.645, 0.15), 0.75)
	local bxpLabel = Ui.text(top, "", UDim2.fromScale(0.1, 0.6), UDim2.fromScale(0.688, 0.22), Ui.WHITE)
	token(top, "C", Ui.YELLOW, UDim2.fromScale(0.8, 0.15), 0.75)
	local coinLabel = Ui.text(top, "", UDim2.fromScale(0.1, 0.6), UDim2.fromScale(0.843, 0.22), Ui.WHITE)
	if Progression.COIN_PRODUCT.id ~= 0 then
		Ui.button(top, "+", UDim2.fromScale(0.035, 0.75), UDim2.fromScale(0.95, 0.15), Ui.YELLOW, function()
			MarketplaceService:PromptProductPurchase(player, Progression.COIN_PRODUCT.id)
		end)
	end

	-- The side window: a column of cards, off the right edge until it's opened.
	local side = Ui.plate(canvas, UDim2.fromScale(0.33, 0.87), UDim2.fromScale(1.4, 0.1), false)
	side.Visible = false
	local sideTitle = Ui.text(side, "", UDim2.fromScale(0.9, 0.07), UDim2.fromScale(0.05, 0.02), Ui.YELLOW)
	local cards = scroller(side, UDim2.new(1, -12, 0.89, 0), UDim2.new(0, 6, 0.1, 0))
	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 8)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = cards
	local equipment, showEquipment = Equipment.new(side)

	-- One card: an icon box on the left (returned first, to fill), the name at the top right of it, the text underneath.
	local function card(order: number, title: string, text: string, onClick: (() -> ())?): (Frame, GuiObject)
		local height = math.floor(canvas.AbsoluteSize.Y * 0.18)
		local c = Ui.plate(cards, UDim2.new(1, 0, 0, height), UDim2.new(), onClick ~= nil)
		c.LayoutOrder = order
		c.BackgroundColor3 = DARK
		local icon = clear(c, UDim2.fromScale(0.8, 0.8), UDim2.fromScale(0.03, 0.1))
		icon.SizeConstraint = Enum.SizeConstraint.RelativeYY
		icon.BackgroundTransparency = 0
		icon.BackgroundColor3 = Ui.STEEL
		Ui.text(c, string.upper(title), UDim2.new(0.95, -height, 0.24, 0), UDim2.new(0.02, height, 0.1, 0), Ui.YELLOW)
		local body = Ui.text(c, text, UDim2.new(0.95, -height, 0.54, 0), UDim2.new(0.02, height, 0.39, 0), Ui.WHITE, Enum.Font.BuilderSansMedium)
		body.TextWrapped = true
		body.TextYAlignment = Enum.TextYAlignment.Top;
		(body:FindFirstChildOfClass("UIStroke") :: UIStroke):Destroy() -- small text reads better plain
		local limit = Instance.new("UITextSizeConstraint")
		limit.MaxTextSize = 18
		limit.Parent = body
		if onClick then
			(c :: TextButton).Activated:Connect(onClick)
		end
		return icon, c
	end

	local function fillAbilities(hero)
		local n = 0
		local function add(icon: AbilityText.Icon, title: string, text: string)
			n += 1
			Ui.abilityIcon(card(n, title, text), icon)
		end
		for _, a in hero.abilities do
			local icon, text = AbilityText.ability(a)
			add(icon, a.name, text)
		end
		for _, p in hero.passives or {} do
			local icon, text = AbilityText.passive(p)
			add(icon, p.name, "Passive. " .. text)
		end
	end

	local function fillBanners(hero)
		local unlocked = Heroes.unlocked(hero, player)
		local rec = Progression.of(player)[hero.id]
		local worn = rec and rec.banner
		local function add(order: number, id: string?, title: string, text: string): Frame
			local box, c = card(order, if worn == id then title .. " ✔" else title, if unlocked then text else "Unlock this hero first.", function()
				if unlocked then
					heroCmd:FireServer("banner", hero.id, id)
				end
			end);
			(c:FindFirstChild("Rim") :: UIStroke).Color = if worn == id then Ui.YELLOW else Ui.INK
			return box
		end
		add(0, nil, "No Banner", "Nothing extra on the back.")
		for i, b in Progression.banners do
			local box = add(i, b.id, b.name, b.blurb)
			local model, cloth = Heroes.buildBanner(b.color)
			local cf, size = model:GetBoundingBox()
			-- The cloth is thin along its X: look straight at it.
			Ui.viewport(box, model, CFrame.lookAt(cf.Position + cloth.CFrame.RightVector * size.Y * 1.6, cf.Position))
		end
	end

	-- The permanent upgrades for its melee weapon's class, then for its ranged one's. A click buys the next level.
	local function fillWeapons(hero)
		local unlocked = Heroes.unlocked(hero, player)
		local rec = Progression.of(player)[hero.id] or Progression.newRecord()
		local coin = player:GetAttribute("Bank") or 0
		for i, u in WeaponUpgrades.list do
			if not WeaponUpgrades.fits(hero, u) then
				continue
			end
			local level = rec.weapons[u.id] or 0
			local cost = WeaponUpgrades.cost(hero, rec.weapons, u.id)
			local text = `{hero.arsenal[u.category]} ({if u.weapons then "its own upgrade" else hero.weaponTags[u.category] .. " " .. u.category})\n`
				.. (if level > 0 then `Now: {WeaponUpgrades.describe(u, level)}\n` else "")
				.. (if not unlocked then "Unlock this hero first."
					elseif cost then `{commas(cost)} Coin: {WeaponUpgrades.describe(u, level + 1)}`
					else "Top level")
			local canBuy = unlocked and cost ~= nil and coin >= cost
			local box, c = card(i, u.name .. (if level > 0 then " " .. ROMAN[level] else ""), text, function()
				if canBuy then
					heroCmd:FireServer("weapon", hero.id, u.id) -- the server checks the Coin
				end
			end)
			centred(Ui.text(box, u.icon, UDim2.fromScale(0.8, 0.8), UDim2.fromScale(0.1, 0.1), Ui.WHITE));
			(c :: TextButton).AutoButtonColor = canBuy;
			(c:FindFirstChild("Rim") :: UIStroke).Color = if canBuy then Ui.GREEN elseif cost then Ui.INK else Ui.YELLOW
		end
	end

	local function fillSide()
		if not sideKind then
			return
		end
		local focus = GuiService.SelectedObject
		local place = if focus and focus.Parent == cards then focus.LayoutOrder else nil
		for _, c in cards:GetChildren() do
			if c:IsA("GuiObject") then
				c:Destroy()
			end
		end
		sideTitle.Text = string.upper(sideKind)
		local hero = Heroes.equipped(player, Heroes.byId[selectedId])
		cards.Visible = sideKind ~= "Equipment"
		if sideKind == "Equipment" then
			showEquipment(hero, Heroes.unlocked(hero, player))
			return
		end
		equipment.Visible = false
		if sideKind == "Abilities" then
			fillAbilities(hero)
		elseif sideKind == "Weapons" then
			fillWeapons(hero)
		else
			fillBanners(hero)
		end
		for _, c in cards:GetChildren() do
			if place and c:IsA("GuiButton") and c.LayoutOrder == place then
				GuiService.SelectedObject = c -- keep a gamepad's place
			end
		end
	end

	-- Opens the side window on `kind`; nil, or the kind already open, closes it.
	function openSide(kind: string?)
		sideKind = if kind ~= sideKind then kind else nil
		local open = sideKind ~= nil
		if open then
			side.Visible = true
			fillSide()
		end
		TweenService:Create(main, SLIDE_TIME, { Position = UDim2.fromScale(if open then -SLIDE else 0, 0) }):Play()
		local t = TweenService:Create(side, SLIDE_TIME, { Position = UDim2.fromScale(if open then 0.66 else 1.4, 0.1) })
		t.Completed:Once(function()
			side.Visible = sideKind ~= nil
		end)
		t:Play()
	end

	local cells: { [string]: { button: TextButton, face: ViewportFrame, lock: TextLabel } } = {}
	local shown = "" -- what the model on the right was last built from

	-- Draws everything for the selected hero and what the player has now.
	local function render()
		local hero = Heroes.equipped(player, Heroes.byId[selectedId])
		local rec = Progression.of(player)[selectedId]
		local mine = Progression.with(hero, rec)
		local level = if rec then rec.level else 1
		local coin, bxp = player:GetAttribute("Bank") or 0, player:GetAttribute("Bxp") or 0
		local unlocked = Heroes.unlocked(hero, player)

		coinLabel.Text = commas(coin)
		bxpLabel.Text = commas(bxp)
		local nextAt = math.huge
		for _, h in Heroes.list do
			if h.bxp and h.bxp > bxp then
				nextAt = math.min(nextAt, h.bxp)
			end
		end
		nextLabel.Text = if nextAt < math.huge then `Next hero at <font color="#{Ui.YELLOW:ToHex()}">{commas(nextAt)}</font>` else ""

		for id, c in cells do
			local open = Heroes.unlocked(Heroes.byId[id], player)
			c.face.ImageColor3 = if open then Ui.WHITE else LOCKED
			c.lock.Visible = not open;
			(c.button:FindFirstChild("Rim") :: UIStroke).Color = if id == selectedId then Ui.WHITE else Ui.INK
		end

		levelLabel.Text = tostring(level)
		nameLabel.Text = string.upper(hero.name)
		titleLabel.Text = hero.title
		for i, s in STATS do
			local base = hero[s[1]]
			local more = mine[s[1]] - base
			statLabels[i].Text = string.format("%s: %g", s[2], base) .. (if more > 0 then string.format(' <font color="#%s">(+%g)</font>', Ui.GREEN:ToHex(), more) else "")
		end

		for i, h in { hero, hero.secondary } do
			local with = Progression.with(h, rec) -- skills and upgrades add to the weapon's own damage
			local function stat(key: string): string
				local more = with[key] - h[key]
				return string.format("%g", h[key]) .. (if more > 0 then string.format(' <font color="#%s">(+%g)</font>', Ui.GREEN:ToHex(), more) else "")
			end
			statLabels[#STATS + i].Text = `{h.weapon}: {stat("damage")} dmg, {stat("ap")} AP`
		end

		local n = if unlocked then Progression.affordable(level, coin) else 0
		upgrades.BackgroundColor3 = if n > 0 then ORANGE else Ui.STEEL
		upgrades.AutoButtonColor = n > 0
		upgradeCount.Text = if n > 0 then tostring(n) else ""
		upgradeCost.Text = if not unlocked then "Unlock this hero first"
			elseif level >= Progression.MAX_LEVEL then "Top level"
			else `Level {level + 1}: {commas(Progression.levelCost(level))} Coin`

		local faction = hero.faction and Factions.byId[hero.faction]
		local forSale = not unlocked and hero.price ~= nil
		priceToken.Visible, priceLabel.Visible = forSale, forSale
		if unlocked then
			local loadout = Heroes.loadout(player)
			local at = table.find(loadout, selectedId)
			actionLabel.Text = if at and #loadout > 1 then ROMAN[at] or tostring(at) else "✔"
			actionLabel.TextTransparency = if at then 0 else 0.5
			action.BackgroundColor3 = if at then Ui.GREEN else ORANGE
			action.AutoButtonColor = true
			caption.Text = if at then "Equipped" else "Equip"
		else
			local canBuy = forSale and bxp >= hero.bxp and coin >= hero.price
			actionLabel.Text = if forSale then "$" else "🔒"
			actionLabel.TextTransparency = 0
			action.BackgroundColor3 = if canBuy then Ui.GREEN else Ui.STEEL
			action.AutoButtonColor = canBuy
			priceLabel.Text = if forSale then commas(hero.price) else ""
			caption.Text = if not forSale then "Join " .. (if faction then faction.name else "its faction")
				elseif bxp < hero.bxp then `Needs {commas(hero.bxp)} Prestige`
				elseif coin < hero.price then "Not enough Coin"
				else "Unlock"
		end

		local key = `{selectedId} {mine.banner} {unlocked} {hero.weapon}`
		if key ~= shown then
			shown = key
			if spin then
				spin:Disconnect()
			end
			stage:ClearAllChildren()
			local model = Heroes.buildModel(mine)
			local pivot = model:GetPivot()
			local vp, cam = Ui.viewport(stage, model, CFrame.new())
			cam.CFrame = HeroSelect.fullCamera(model)
			if not unlocked then
				vp.ImageColor3 = Color3.new(0, 0, 0) -- a black silhouette
			end
			local angle = 0
			spin = RunService.RenderStepped:Connect(function(dt)
				angle += dt * 0.6
				model:PivotTo(pivot * CFrame.Angles(0, angle, 0))
			end)
		end
		fillSide()
	end

	for i, hero in Heroes.list do
		local cell = Ui.plate(scroll, UDim2.new(), UDim2.new(), true) :: TextButton
		cell.LayoutOrder = i
		local face = HeroSelect.headshot(cell, Heroes.buildModel(hero))
		local lock = Ui.text(cell, "🔒", UDim2.fromScale(0.36, 0.36), UDim2.fromScale(0.6, 0.6), Ui.WHITE, Enum.Font.BuilderSansBold)
		cells[hero.id] = { button = cell, face = face, lock = lock }
		cell.Activated:Connect(function()
			selectedId = hero.id
			render()
		end)
	end

	render()
	for _, name in { "Bank", "Bxp", "HeroProgress", "Hero", "HeroLoadout", "Faction" } do
		table.insert(conns, player:GetAttributeChangedSignal(name):Connect(render))
	end
	gui.Parent = playerGui
	if UserInputService.GamepadEnabled then
		GuiService.SelectedObject = cells[currentId].button
	end
	return close
end

-- The hero button (main menu and world map, bottom-left): the selected hero in 3D. Opens hero select.
-- Follows the player's "Hero" and "HeroProgress" attributes, so every copy updates when the server accepts a pick or banner.
function HeroSelect.button(parent: Instance, size: UDim2, pos: UDim2): TextButton
	local player = Players.LocalPlayer
	local b = Ui.plate(parent, size, pos, true) :: TextButton
	local stage = clear(b, UDim2.fromScale(1, 0.78), UDim2.new())
	local label = centred(Ui.text(b, "", UDim2.new(1, -16, 0.2, 0), UDim2.new(0, 8, 0.78, 0), Ui.YELLOW))

	local function refresh()
		local hero = Heroes.byId[player:GetAttribute("Hero")] or Heroes.byId[Heroes.default]
		stage:ClearAllChildren()
		local model = Heroes.buildModel(Progression.apply(player, Heroes.equipped(player, hero)))
		Ui.viewport(stage, model, HeroSelect.fullCamera(model))
		label.Text = string.upper(hero.name)
	end
	refresh()
	local conns = {
		player:GetAttributeChangedSignal("Hero"):Connect(refresh),
		player:GetAttributeChangedSignal("HeroProgress"):Connect(refresh),
	}
	b.Destroying:Connect(function()
		for _, c in conns do
			c:Disconnect()
		end
	end)

	b.Activated:Connect(function()
		HeroSelect.open(player:WaitForChild("PlayerGui") :: PlayerGui, player:GetAttribute("Hero") or Heroes.default)
	end)
	return b
end

return HeroSelect
