-- The armory (B, or click your Coin at the top right) and the Coin readout, in battle. It opens between waves, or
-- near the base or an outpost (Armory.canShop). Laid out pixel for pixel from
-- the armory mockup: every position below is the mockup's pixel, measured on its 1008x658 screen.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Catalog = require(ReplicatedStorage.Shared.Armory)

local player = Players.LocalPlayer
local buy = ReplicatedStorage:WaitForChild("ArmoryBuy") :: RemoteEvent

local ORANGE = Color3.fromRGB(254, 159, 77)
local BROWN = Color3.fromRGB(155, 74, 8)
local INK = Color3.fromRGB(26, 26, 26)
local FONT = Enum.Font.SourceSansBold
local BATTLE = { Onslaught = true, QuickMatch = true }
local SCREEN = 3 -- the mockup's screen starts 3 px in (its own border)

local gui = Instance.new("ScreenGui")
gui.Name = "Armory"
gui.ResetOnSpawn = false
gui.DisplayOrder = 5 -- over the HUD
gui.Parent = player:WaitForChild("PlayerGui")

-- A flat box at mockup pixels x0..x1, y0..y1 (inclusive). Children of a box use coordinates relative to it.
local function box(parent: Instance, x0: number, y0: number, x1: number, y1: number, color: Color3?, class: string?): GuiObject
	local f = Instance.new(class or "Frame") :: GuiObject
	f.Position = UDim2.fromOffset(x0, y0)
	f.Size = UDim2.fromOffset(x1 - x0 + 1, y1 - y0 + 1)
	f.BackgroundColor3 = color or ORANGE
	f.BackgroundTransparency = if color == nil and class == nil then 1 else 0
	f.BorderSizePixel = 0
	if f:IsA("TextButton") then
		f.Text = ""
		f.AutoButtonColor = false
	end
	f.Parent = parent
	return f
end

local function text(parent: Instance, value: string, size: number, align: Enum.TextXAlignment?): TextLabel
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.Text = value
	t.TextColor3 = INK
	t.Font = FONT
	t.TextSize = size
	t.TextXAlignment = align or Enum.TextXAlignment.Center
	t.Parent = parent
	return t
end

-- A triangle of 1 px rows, centred in its box: widths 2 to 14 over 10 rows, apex up or down (the mockup's arrows).
local function arrow(parent: GuiObject, up: boolean)
	for r = 0, 9 do
		local w = 2 + math.round(r * 12 / 9)
		local y = if up then 3 + r else 11 - r
		box(parent, 9 - w / 2, y, 9 - w / 2 + w - 1, y, INK)
	end
end

-- Everything in mockup coordinates.
local screen = box(gui, -SCREEN, -SCREEN, 1004, 654)
screen.Visible = false

local window = box(screen, 12, 17, 424, 479) -- its 2 px rim sits on x 11 / 425, y 16 / 480
local rim = Instance.new("UIStroke")
rim.Color, rim.Thickness = INK, 2
rim.Parent = window

-- Header: section box with its arrows, the brown bar, the Armory plate with its two rules.
local sectionBox = box(screen, 15, 20, 130, 86, ORANGE)
local sectionLabel = text(box(sectionBox, 14, 0, 115, 66), "", 33, Enum.TextXAlignment.Left)
local upButton = box(screen, 108, 25, 125, 40, BROWN, "TextButton")
arrow(upButton, true)
local downButton = box(screen, 108, 67, 125, 82, BROWN, "TextButton")
arrow(downButton, false)
box(screen, 15, 31, 21, 79, BROWN) -- the brown sliver over the section box's left edge
box(screen, 131, 29, 420, 75, BROWN)
text(box(screen, 140, 20, 327, 86, ORANGE), "Armory", 33)
box(screen, 131, 29, 318, 35, INK)
box(screen, 131, 69, 318, 75, INK)
-- Buy?: on the bar's right end while something is selected (the second mockup, scaled back by 1.406 to the first's pixels).
local buyButton = box(screen, 333, 37, 414, 69, INK, "TextButton") :: TextButton
local buyLabel = text(buyButton, "Buy?", 20)
buyLabel.TextColor3, buyLabel.Font = Color3.new(1, 1, 1), Enum.Font.SourceSans
buyButton.Visible = false

-- The shop: a scroll window of item cards, with its own scroll bar on the left.
local track = box(screen, 15, 87, 21, 472, BROWN)
local THUMB_TOP, THUMB_H = 96 - 87, 81 -- the thumb at rest, relative to the track
local thumb = box(track, 0, THUMB_TOP, 6, THUMB_TOP + THUMB_H - 1, ORANGE, "TextButton")
local shop = Instance.new("ScrollingFrame")
shop.Position = UDim2.fromOffset(23, 88)
shop.Size = UDim2.fromOffset(401, 391)
shop.BackgroundTransparency = 1
shop.BorderSizePixel = 0
shop.ScrollBarThickness = 0
shop.ScrollingDirection = Enum.ScrollingDirection.Y
shop.ElasticBehavior = Enum.ElasticBehavior.Never
shop.Parent = screen

local function thumbTravel(): (number, number)
	return track.AbsoluteSize.Y - THUMB_H - THUMB_TOP, math.max(0, shop.AbsoluteCanvasSize.Y - shop.AbsoluteWindowSize.Y)
end
shop:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
	local travel, range = thumbTravel()
	thumb.Position = UDim2.fromOffset(0, THUMB_TOP + (if range > 0 then shop.CanvasPosition.Y / range * travel else 0))
end)
local drag: number? = nil -- mouse y minus the thumb's offset, while dragging
thumb.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		drag = input.Position.Y - thumb.Position.Y.Offset
	end
end)
UserInputService.InputChanged:Connect(function(input)
	if drag and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
		local travel, range = thumbTravel()
		local at = math.clamp(input.Position.Y - drag - THUMB_TOP, 0, travel)
		shop.CanvasPosition = Vector2.new(0, if travel > 0 then at / travel * range else 0)
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		drag = nil
	end
end)

-- Aisle tabs and the rule under them.
local TABS = { { 11, 121 }, { 131, 269 }, { 280, 417 } }
local tabs = {}
for i, span in TABS do
	local b = box(screen, span[1], 486, span[2], 532, ORANGE, "TextButton") :: TextButton
	b.BorderColor3 = INK
	b.BorderMode = Enum.BorderMode.Inset
	tabs[i] = { button = b, label = text(b, "", 24) }
end
box(screen, 11, 538, 425, 544, INK)

local section, aisle = 1, 1
local selected: { [string]: boolean } = {} -- item ids ticked for Buy?, kept across aisles and sections

-- One stroke of the check mark: a white bar with round ends from (x0, y0) to (x1, y1), th thick.
local function stroke(parent: Instance, x0: number, y0: number, x1: number, y1: number, th: number)
	local dx, dy = x1 - x0, y1 - y0
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromOffset((x0 + x1) / 2, (y0 + y1) / 2)
	f.Size = UDim2.fromOffset(math.sqrt(dx * dx + dy * dy) + th, th)
	f.Rotation = math.deg(math.atan2(dy, dx))
	f.BackgroundColor3 = Color3.new(1, 1, 1)
	f.BorderSizePixel = 0
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0.5, 0)
	round.Parent = f
	f.Parent = parent
end

local function owned(): { [string]: boolean }
	local set = {}
	for id in string.gmatch(player:GetAttribute("ArmoryOwned") or "", "[^,]+") do
		set[id] = true
	end
	return set
end

local function draw()
	local s = Catalog.sections[section]
	sectionLabel.Text = s.name
	for i, t in tabs do
		t.label.Text = s.aisles[i]
		t.button.BorderSizePixel = if i == aisle then 2 else 0
	end
	for _, c in shop:GetChildren() do
		c:Destroy()
	end
	local have, n = owned(), 0
	for id in selected do
		if have[id] then
			selected[id] = nil -- bought
		end
	end
	buyButton.Visible = next(selected) ~= nil
	for _, item in Catalog.items do
		if item.section == s.name and item.aisle == s.aisles[aisle] then
			-- cards at x 107..405, 67 tall, every 77.25 px from y 98 (the mockup's 98, 175, 252, 330, 407)
			local top = 10 + math.round(77.25 * n)
			n += 1
			local card = box(shop, 84, top, 382, top + 66, ORANGE)
			-- The select box, 63 x 61 at x 33..95, 3 px below the card's top; a check mark when selected or owned.
			local tick = box(shop, 10, top + 3, 72, top + 63, INK, "TextButton") :: TextButton
			if selected[item.id] or have[item.id] then
				stroke(tick, 19.6, 29.2, 30.6, 37, 4.2)
				stroke(tick, 30.6, 37, 54.1, 16.4, 4.2)
			end
			tick.Activated:Connect(function()
				if not have[item.id] then
					selected[item.id] = not selected[item.id] or nil
					draw()
				end
			end)
			text(box(card, 15, 3, 298, 32), item.name, 26, Enum.TextXAlignment.Left)
			text(box(card, 0, 3, 288, 32), if have[item.id] then "Owned" else item.cost .. " Coin", 26, Enum.TextXAlignment.Right)
			box(card, 0, 30, 298, 36, INK) -- over the text, as the mockup's rules cut "Armory"'s y
			local col = 0
			for _, k in Catalog.statOrder do
				local v = item.stats[k]
				if v then
					text(box(card, 16 + 135 * col, 33, 16 + 135 * col + 134, 62), v .. " " .. Catalog.statNames[k], 19, Enum.TextXAlignment.Left)
					col += 1
				end
			end
		end
	end
	shop.CanvasSize = UDim2.fromOffset(0, 10 + math.round(77.25 * n))
end

-- Another aisle: redraw from the top.
local function showAisle()
	draw()
	shop.CanvasPosition = Vector2.zero
	thumb.Position = UDim2.fromOffset(0, THUMB_TOP)
end
buyButton.Activated:Connect(function()
	local ids = {}
	for id in selected do
		table.insert(ids, id)
	end
	buy:FireServer(ids)
end)

local function stepSection(by: number)
	section = (section - 1 + by) % #Catalog.sections + 1
	aisle = 1
	showAisle()
end
upButton.Activated:Connect(function()
	stepSection(-1)
end)
downButton.Activated:Connect(function()
	stepSection(1)
end)
for i, t in tabs do
	t.button.Activated:Connect(function()
		aisle = i
		showAisle()
	end)
end
player:GetAttributeChangedSignal("ArmoryOwned"):Connect(draw)

-- Coin, top right. Clicking it opens the armory too.
local coin = Instance.new("TextButton")
coin.AnchorPoint = Vector2.new(1, 0)
coin.Position = UDim2.new(1, -10, 0, 10)
coin.Size = UDim2.fromOffset(160, 40)
coin.BackgroundColor3 = ORANGE
coin.BorderSizePixel = 0
coin.AutoButtonColor = false
coin.TextColor3 = INK
coin.Font = FONT
coin.TextSize = 24
coin.Visible = false
coin.Parent = gui

local open = false
local function refresh()
	local inBattle = BATTLE[player:GetAttribute("Mode")] == true
	coin.Visible = inBattle
	coin.Text = "Coin: " .. (player:GetAttribute("Coin") or 0)
	screen.Visible = inBattle and open
	player:SetAttribute("ArmoryOpen", screen.Visible) -- local only; ShiftLock frees the mouse while it's set
end
local function toggle()
	open = not open and Catalog.canShop(player)
	refresh()
end
-- Shut it when the wave starts or you walk away from the base or outpost.
RunService.Heartbeat:Connect(function()
	if open and not Catalog.canShop(player) then
		open = false
		refresh()
	end
end)
coin.Activated:Connect(toggle)
UserInputService.InputBegan:Connect(function(input, processed)
	if not processed and input.KeyCode == Enum.KeyCode.B then
		toggle()
	end
end)
player:GetAttributeChangedSignal("Coin"):Connect(refresh)
player:GetAttributeChangedSignal("Mode"):Connect(refresh)
draw()
refresh()
