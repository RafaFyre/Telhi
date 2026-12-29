-- The armory (B, or click your Requisition at the top right) and the Requisition readout, in battle. It opens between waves, or
-- near the base or an outpost (Armory.canShop). Laid out pixel for pixel from
-- the armory mockup: every position below is the mockup's pixel, measured on its 1008x658 screen.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Catalog = require(ReplicatedStorage.Shared.Armory)
local WeaponRoomView = require(script.Parent.WeaponRoomView)
local ArmoryUi = require(script.Parent.ArmoryUi)
local Ui = require(script.Parent.Ui)

local player = Players.LocalPlayer
local buy = ReplicatedStorage:WaitForChild("ArmoryBuy") :: RemoteEvent

local CARD, BAR, INK, TEXT, FONT = ArmoryUi.CARD, ArmoryUi.BAR, ArmoryUi.INK, ArmoryUi.TEXT, ArmoryUi.FONT
local box, text = ArmoryUi.box, ArmoryUi.text
local BATTLE = { Onslaught = true, QuickMatch = true }
local SCREEN = 3 -- the mockup's screen starts 3 px in (its own border)

local gui = Instance.new("ScreenGui")
gui.Name = "Armory"
gui.ResetOnSpawn = false
gui.DisplayOrder = 5 -- over the HUD
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling -- the weapon rooms open over the rest
gui.Parent = player:WaitForChild("PlayerGui")

-- A triangle of 1 px rows, centred in its box: widths 2 to 14 over 10 rows, apex up or down (the mockup's arrows).
local function arrow(parent: GuiObject, up: boolean)
	for r = 0, 9 do
		local w = 2 + math.round(r * 12 / 9)
		local y = if up then 3 + r else 11 - r
		box(parent, 9 - w / 2, y, 9 - w / 2 + w - 1, y, TEXT)
	end
end

-- Everything in mockup coordinates.
local screen = box(gui, -SCREEN, -SCREEN, 1004, 654)
screen.Visible = false

local window = box(screen, 6, 14, 430, 540, INK)
window.BackgroundTransparency = 0.25
local rim = Instance.new("UIStroke")
rim.Color, rim.Thickness = CARD, 1
rim.Parent = window

-- Header: section box with its arrows, the dark bar, the Armory plate.
local sectionBox = box(screen, 15, 20, 130, 86, CARD)
local sectionLabel = text(box(sectionBox, 14, 0, 115, 66), "", 33, Enum.TextXAlignment.Left)
local upButton = box(screen, 108, 25, 125, 40, BAR, "TextButton")
arrow(upButton, true)
local downButton = box(screen, 108, 67, 125, 82, BAR, "TextButton")
arrow(downButton, false)
box(screen, 131, 29, 420, 75, BAR)
text(box(screen, 140, 20, 327, 86, CARD), "ARMORY", 33)
-- Buy?: on the bar's right end while something is selected (the second mockup, scaled back by 1.406 to the first's pixels).
local buyButton = box(screen, 333, 37, 414, 69, INK, "TextButton") :: TextButton
local buyLabel = text(buyButton, "Buy?", 20)
buyLabel.TextColor3 = Ui.YELLOW
buyButton.Visible = false

-- The shop: a scroll window of item cards, with its own scroll bar on the left.
local track = box(screen, 15, 87, 21, 472, BAR)
local THUMB_TOP, THUMB_H = 96 - 87, 81 -- the thumb at rest, relative to the track
local thumb = box(track, 0, THUMB_TOP, 6, THUMB_TOP + THUMB_H - 1, Ui.DIM, "TextButton")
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

-- Aisle tabs.
local TABS = { { 11, 121 }, { 131, 269 }, { 280, 417 } }
local TABS4 = { { 11, 104 }, { 115, 208 }, { 219, 312 }, { 323, 417 } } -- a section with four aisles (Base)
local tabs = {}
for i, span in TABS4 do
	local b = box(screen, span[1], 486, span[2], 532, CARD, "TextButton") :: TextButton
	local label = text(b, "", 24)
	label.Size, label.Position = UDim2.fromScale(0.84, 1), UDim2.fromScale(0.08, 0)
	tabs[i] = { button = b, label = label }
end

local section, aisle = 1, 1
local selected: { [string]: boolean } = {} -- item ids ticked for Buy?, kept across aisles and sections

local function owned(): { [string]: boolean }
	local set = {}
	for id in string.gmatch(player:GetAttribute("ArmoryOwned") or "", "[^,]+") do
		set[id] = true
	end
	return set
end

local function draw()
	if Catalog.sections[section].name == "Base" and not Catalog.available({section="Base"}) then
		section, aisle = 1, 1
	end
	local s = Catalog.sections[section]
	sectionLabel.Text = string.upper(s.name)
	for i, t in tabs do
		local span = (if #s.aisles == 4 then TABS4 else TABS)[i]
		t.button.Visible = span ~= nil
		if span then
			t.button.Position = UDim2.fromOffset(span[1], 486)
			t.button.Size = UDim2.fromOffset(span[2] - span[1] + 1, 47)
		end
		t.label.Text = s.aisles[i] or ""
		t.button.BackgroundColor3 = if i == aisle then ArmoryUi.PICKED else CARD
	end
	for _, c in shop:GetChildren() do
		c:Destroy()
	end
	local have, n = owned(), 0
	for id in selected do
		if have[id] or not Catalog.available(Catalog.byId[id]) then
			selected[id] = nil -- bought
		end
	end
	buyButton.Visible = next(selected) ~= nil
	for _, item in Catalog.items do
		if Catalog.available(item) and item.section == s.name and item.aisle == s.aisles[aisle] then
			-- cards at x 107..405, 67 tall, every 77.25 px from y 98 (the mockup's 98, 175, 252, 330, 407)
			local top = 10 + math.round(77.25 * n)
			n += 1
			local card = box(shop, 84, top, 382, top + 66, CARD)
			-- The select box, 63 x 61 at x 33..95, 3 px below the card's top; a check mark when selected or owned.
			local tick = box(shop, 10, top + 3, 72, top + 63, BAR, "TextButton") :: TextButton
			if selected[item.id] or have[item.id] then
				ArmoryUi.check(tick, 1)
			end
			tick.Activated:Connect(function()
				if item.id=="PersonalShellrazer" and have[item.id] then
					WeaponRoomView.open(gui,player,true)
				elseif not have[item.id] then
					selected[item.id] = not selected[item.id] or nil
					draw()
				end
			end)
			if item.id=="PersonalShellrazer" then
				text(box(card,6,2,212,30),item.name,18,Enum.TextXAlignment.Left)
				text(box(card,198,2,294,30),have[item.id] and "Owned" or "1,000 Gold",16,Enum.TextXAlignment.Right)
				local edit=box(card,5,33,293,63,INK,"TextButton") :: TextButton
				edit.Text=have[item.id] and "Customize loadout" or item.blurb
				edit.TextColor3=TEXT
				edit.TextSize=16
				edit.Font=FONT
				edit.Activated:Connect(function()
					if have[item.id] then WeaponRoomView.open(gui,player,true)
					else selected[item.id]=not selected[item.id] or nil draw() end
				end)
			else
				text(box(card,15,3,298,32),item.name,26,Enum.TextXAlignment.Left)
				text(box(card,0,3,288,32),if have[item.id] then "Owned" else item.cost.." Req",26,Enum.TextXAlignment.Right)
				if item.blurb then text(box(card,16,33,290,62),item.blurb,19,Enum.TextXAlignment.Left) end
			end
			box(card,6,32,292,33,INK)
			local col = 0
			for _, k in Catalog.statOrder do
				local v = item.stats[k]
				if v then
					local guns = if k == "damage" then item.stats.gunDamage else nil
					local line = v .. " " .. Catalog.statNames[k] .. (if guns then string.format("\nGuns: +%d%%", math.round(guns * 100)) else "")
					text(box(card, 16 + 135 * col, 33, 16 + 135 * col + 134, 62), line, if guns then 14 else 19, Enum.TextXAlignment.Left)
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
	repeat
		section = (section - 1 + by) % #Catalog.sections + 1
	until Catalog.available({section=Catalog.sections[section].name})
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
ReplicatedStorage:GetAttributeChangedSignal("BattleType"):Connect(draw)

-- Requisition, top right. Clicking it opens the armory too.
local requisition = Ui.button(gui, "", UDim2.fromOffset(240, 40), UDim2.new(1, -10, 0, 10), Ui.YELLOW)
requisition.AnchorPoint = Vector2.new(1, 0)
requisition.Visible = false

local open = false
local function refresh()
	local inBattle = BATTLE[player:GetAttribute("Mode")] == true
	requisition.Visible = inBattle
	requisition.Label.Text = "Requisition: " .. (player:GetAttribute("Requisition") or 0)
	screen.Visible = inBattle and open
	if not screen.Visible and gui:FindFirstChild("WeaponRooms") then gui.WeaponRooms:Destroy() end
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
requisition.Activated:Connect(toggle)
UserInputService.InputBegan:Connect(function(input, processed)
	if not processed and input.KeyCode == Enum.KeyCode.B then
		toggle()
	end
end)
player:GetAttributeChangedSignal("Requisition"):Connect(refresh)
player:GetAttributeChangedSignal("Mode"):Connect(refresh)
draw()
refresh()
