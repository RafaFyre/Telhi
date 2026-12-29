-- The warband screen, opened in the hub's creep room. The left 2/5, in the armory's style: the equipped creeps (slots
-- 1 to 8) over the creep inventory (everyone you've hired; tick to equip). Right of it one creep of each equipped kind
-- stands at its slot's place on a girder floor; click it, or its row, to pick that slot, and the next creep you tick
-- goes there. The turtle (top right, under the tent) slides in the Caravan Fortress: which turtle the hub rides.
-- The tent (top right) slides the mercenary market in from the right: every creep and how to hire it.
-- The server (server/Warband.luau) checks every command and updates the Warband and At attributes this is drawn from.
local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Heroes = require(ReplicatedStorage.Shared.Heroes)
local TurtleModel = require(ReplicatedStorage.Shared.TurtleModel)
local Warband = require(ReplicatedStorage.Shared.Warband)
local WorldMap = require(ReplicatedStorage.Shared.OnslaughtAtlas)
local ArmoryUi = require(script.Parent.ArmoryUi)
local Ui = require(script.Parent.Ui)

local CARD, BAR, INK = ArmoryUi.CARD, ArmoryUi.BAR, ArmoryUi.INK
local box, text = ArmoryUi.box, ArmoryUi.text
local LEFT, RIGHT = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right
local WHITE = Color3.new(1, 1, 1)

local W = 413 -- a panel's width in its own pixels (the armory's window); UIScale fits that to SHARE of the screen
local SHARE = 0.4
local HEAD = 72 -- the header's height
local ROW = 58 -- a row, its gap included

local WarbandView = {}

-- Where each slot stands on the girder, in studs: 1 to 4 in front, left to right, 5 to 8 behind, between them. The
-- camera looks toward +z, so the screen's left is +x.
local function spot(slot: number): Vector3
	local back = slot > 4
	local col = (slot - 1) % 4
	return Vector3.new(10.2 - col * 6 - (if back then 3 else 0), 0, if back then 7 else 0)
end
local MOST = 6 -- studs across the biggest creep may stand, so it fits its place

-- The floor: a slab on two rows of crossed braces between beams.
local function girder(parent: Instance)
	local function bar(size: Vector3, cf: CFrame, color: Color3)
		local p = Instance.new("Part")
		p.Anchored, p.Material = true, Enum.Material.Metal
		p.Size, p.CFrame, p.Color = size, cf, color
		p.Parent = parent
	end
	local STEEL, DARK = Color3.fromRGB(125, 130, 138), Color3.fromRGB(85, 88, 96)
	local front = -4
	bar(Vector3.new(60, 0.6, 16), CFrame.new(0, -0.3, front + 8), STEEL)
	for row = 0, 1 do
		local top = -0.6 - row * 3
		bar(Vector3.new(60, 0.5, 0.8), CFrame.new(0, top - 2.9, front), STEEL)
		for x = -28.5, 28.5, 3 do
			for _, lean in { -1, 1 } do
				bar(Vector3.new(0.35, 4, 0.35), CFrame.new(x, top - 1.4, front) * CFrame.Angles(0, 0, lean * math.rad(47)), DARK)
			end
		end
	end
end

local FOV = 46
local HALF = math.tan(math.rad(FOV / 2)) -- half the view's height, a stud away

-- The camera, far enough back that the front row (14.5 studs either side) fits a view this wide for its height.
local function cameraAt(aspect: number): CFrame
	local middle = Vector3.new(0, 2, 2)
	return CFrame.lookAt(middle + Vector3.new(0, 7, -29).Unit * math.max(30, 14.5 / (HALF * aspect)), middle)
end

-- Where a point of the scene falls in the viewport, as scales. (Camera:WorldToViewportPoint only knows the real screen.)
local function project(p: Vector3, aspect: number): (number, number)
	local c = cameraAt(aspect):PointToObjectSpace(p)
	local half = HALF * -c.Z -- half the view's height there
	return 0.5 + c.X / (2 * half * aspect), 0.5 - c.Y / (2 * half)
end

-- A creep's stats on two lines: x, y its card's inner corner.
local function statLines(card: Instance, band, creep, x: number, y: number, right: number)
	local s = creep.stats
	local line = string.format("Creeps %d  HP %d  L Armor %d  H Armor %d  Attack %d", Warband.count(band, creep.unit), s.hp, s.light, s.heavy, s.damage)
	text(box(card, x, y, right, y + 14), line, 14, LEFT)
	text(box(card, x, y + 14, right, y + 28), "Abilities: " .. Warband.abilities(s), 14, LEFT)
end

local function superTag(card: Instance, x0: number, x1: number)
	text(box(card, x0, 1, x1, 20), "SUPER CREEP", 14, RIGHT).TextColor3 = Ui.YELLOW
end

local function scroller(parent: Instance, pos: UDim2, size: UDim2): ScrollingFrame
	local s = Instance.new("ScrollingFrame")
	s.Position, s.Size = pos, size
	s.BackgroundTransparency, s.BorderSizePixel = 1, 0
	s.ScrollBarThickness = 7
	s.ScrollBarImageColor3 = Ui.DIM
	s.VerticalScrollBarPosition = Enum.VerticalScrollBarPosition.Left
	s.ScrollingDirection = Enum.ScrollingDirection.Y
	s.CanvasSize = UDim2.new()
	s.Parent = parent
	return s
end

-- A panel SHARE of the screen wide and its full height: the dark bar with its title plate, as the armory's.
local function panel(gui: ScreenGui, title: string, size: number?): (Frame, UIScale)
	local p = Instance.new("Frame")
	p.BackgroundColor3 = Color3.fromRGB(22, 25, 28)
	p.BorderSizePixel = 0
	local scale = Instance.new("UIScale")
	scale.Parent = p
	box(p, 0, 17, W - 1, 57, BAR)
	text(box(p, 15, 8, 215, 66, CARD), title, size or 33)
	p.Parent = gui
	return p, scale
end

local function inkButton(parent: Instance, x0: number, y0: number, x1: number, y1: number, label: string, onClick: () -> ()): TextButton
	local b = box(parent, x0, y0, x1, y1, INK, "TextButton") :: TextButton
	text(b, label, 18).TextColor3 = WHITE
	b.Activated:Connect(onClick)
	return b
end

-- The fortresses side by side at their actual sizes, smallest first, walking toward the screen's right. Returns the
-- model, the middle of it, its length and height, and each one's own length.
local function lineup(): (Model, Vector3, number, number, { number })
	local all, x, high, lengths = Instance.new("Model"), 0, 0, {}
	for i, name in Warband.FORTRESSES do
		local m
		if TurtleModel.dragons[name] then
			m = TurtleModel.dragon(name)
		else
			m = TurtleModel.fortress(name)
			m.WorldPivot = CFrame.identity
			m:PivotTo(CFrame.Angles(0, -math.pi / 2, 0)) -- from facing -Z, as bugs do, to +X
		end
		m.WorldPivot = CFrame.identity
		local cf, size = m:GetBoundingBox()
		m:TranslateBy(Vector3.new(x + size.X / 2 - cf.X, 0, 0))
		m.Parent = all
		x += size.X + 20
		high = math.max(high, cf.Y + size.Y / 2)
		lengths[i] = size.X
	end
	return all, Vector3.new((x - 20) / 2, high / 2, 0), x - 20, high, lengths
end

-- Returns what closes it again.
function WarbandView.open(playerGui: PlayerGui): (() -> ())?
	if playerGui:FindFirstChild("Warband") then
		return nil -- already up (the prompt still works behind it)
	end
	local player = Players.LocalPlayer
	local cmd = ReplicatedStorage:WaitForChild("WarbandCmd") :: RemoteEvent
	local conns: { RBXScriptConnection } = {}

	local gui = Instance.new("ScreenGui")
	gui.Name = "Warband"
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 20

	local function close()
		for _, c in conns do
			c:Disconnect()
		end
		gui:Destroy()
	end

	------------------------------------------------------------------ the creeps on the girder

	local stage = Instance.new("Frame")
	stage.Position, stage.Size = UDim2.fromScale(SHARE, 0), UDim2.fromScale(1 - SHARE, 1)
	stage.BackgroundColor3 = Color3.fromRGB(60, 66, 78)
	stage.BorderSizePixel = 0
	stage.Active = true -- clicks don't fall through to the hub
	stage.Parent = gui
	local floor = Instance.new("Model")
	girder(floor)
	local view, cam = Ui.viewport(stage, floor, CFrame.new())
	cam.FieldOfView = FOV
	-- Lit from over the camera's shoulder: the default light comes from behind the creeps, which left them flat.
	view.LightDirection = Vector3.new(-0.6, -1, 0.9)
	view.Ambient = Color3.fromRGB(100, 98, 105)
	local troupe = Instance.new("Model")
	troupe.Parent = view
	local places: { TextButton } = {} -- a button over each slot's place

	------------------------------------------------------------------ the panels

	local left, leftScale = panel(gui, "WARBAND")
	inkButton(left, W - 88, 22, W - 12, 52, "Back", close)
	local GAP = 30 -- between the two windows: the inventory's heading
	local equipList = scroller(left, UDim2.fromOffset(4, HEAD), UDim2.new(1, -8, 0.6, -HEAD))
	local heading = box(left, 0, 0, W - 1, GAP - 5, BAR)
	heading.Position = UDim2.new(0, 0, 0.6, 2)
	local headingText = text(heading, "CREEP INVENTORY", 18)
	headingText.TextColor3 = WHITE
	local ownedList = scroller(left, UDim2.new(0, 4, 0.6, GAP), UDim2.new(1, -8, 0.4, -GAP - 4))

	local market, marketScale = panel(gui, "MERCENARIES")
	market.AnchorPoint = Vector2.new(1, 0)
	market.Position = UDim2.fromScale(1 + SHARE, 0)
	market.Visible = false
	market.ZIndex = 3 -- over the tent
	local whereabouts = text(box(market, 220, 17, W - 8, 57), "", 16, RIGHT)
	whereabouts.TextColor3, whereabouts.TextWrapped = WHITE, true
	local FOOT = 52
	local hireList = scroller(market, UDim2.fromOffset(4, HEAD), UDim2.new(1, -8, 1, -HEAD - FOOT))

	local caravan, caravanScale = panel(gui, "CARAVAN FORTRESS", 25)
	caravan.AnchorPoint = Vector2.new(1, 0)
	caravan.Position = UDim2.fromScale(1 + SHARE, 0)
	caravan.Visible = false
	caravan.ZIndex = 3

	-- The panels on the right, the market and the caravan, slide in and out.
	local opened: { [Frame]: boolean } = {}
	local function slide(p: Frame, open: boolean)
		opened[p] = open
		p.Visible = true
		local t = TweenService:Create(p, TweenInfo.new(0.25), { Position = UDim2.fromScale(if open then 1 else 1 + SHARE, 0) })
		t.Completed:Once(function()
			p.Visible = opened[p]
		end)
		t:Play()
	end
	for _, p in { market, caravan } do
		local b = inkButton(p, 12, 0, W - 13, 35, "Back", function()
			slide(p, false)
		end)
		b.Position = UDim2.new(0, 12, 1, -FOOT + 8)
	end

	-- A button at the top right, `row` down.
	-- shortcut: an emoji for the icon, like the factions' symbols; swap in art when it exists
	local function corner(icon: string, row: number, onClick: () -> ())
		local b = Ui.plate(gui, UDim2.fromOffset(64, 64), UDim2.new(1, -16, 0, 16 + row * 80), true, 0.4)
		b.AnchorPoint = Vector2.new(1, 0)
		b.ZIndex = 2
		Ui.text(b, icon, UDim2.fromScale(0.7, 0.7), UDim2.fromScale(0.15, 0.15), Ui.WHITE).TextXAlignment = Enum.TextXAlignment.Center
		b.Activated:Connect(onClick)
	end
	local drawMarket, drawCaravan
	corner("⛺", 0, function()
		drawMarket()
		slide(market, true)
	end)
	corner("🐢", 1, function()
		drawCaravan()
		slide(caravan, true)
	end)

	------------------------------------------------------------------ drawing it

	local band = Warband.new()
	local picked: number? = nil -- the slot picked
	local draw

	local function pick(slot: number)
		picked = if picked == slot then nil else slot
		draw()
		if picked then -- bring its row into view
			local top, height = (slot - 1) * ROW * leftScale.Scale, equipList.AbsoluteWindowSize.Y
			local at = equipList.CanvasPosition.Y
			local bottom = top + ROW * leftScale.Scale
			if top < at or bottom > at + height then
				equipList.CanvasPosition = Vector2.new(0, if top < at then top else bottom - height)
			end
		end
	end

	for slot = 1, Warband.SLOTS do
		local b = Instance.new("TextButton")
		b.Name = "Slot" .. slot
		b.AnchorPoint = Vector2.new(0.5, 1)
		b.BackgroundTransparency = 1
		b.Text = ""
		b.ZIndex = if slot > 4 then 2 else 3 -- the front row's are over the back's
		local rim = Instance.new("UIStroke")
		rim.Name = "Rim"
		rim.Color, rim.Thickness = Ui.YELLOW, 2
		rim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		rim.Enabled = false
		rim.Parent = b
		local tag = text(b, "", 16)
		tag.Name = "Tag"
		tag.Size, tag.Position = UDim2.new(1, 0, 0, 18), UDim2.fromScale(0, 1)
		tag.TextColor3, tag.TextStrokeTransparency = WHITE, 0.3
		b.Activated:Connect(function()
			pick(slot)
		end)
		b.Parent = stage
		places[slot] = b
	end

	local tall = table.create(Warband.SLOTS, 4) -- studs high the creep in each slot is
	local function fit()
		local size = gui.AbsoluteSize
		local scale = size.X * SHARE / W
		if scale <= 0 then
			return
		end
		leftScale.Scale, marketScale.Scale, caravanScale.Scale = scale, scale, scale
		left.Size = UDim2.fromOffset(W, size.Y / scale)
		market.Size, caravan.Size = left.Size, left.Size
		local aspect = size.X * (1 - SHARE) / size.Y
		cam.CFrame = cameraAt(aspect)
		for slot, b in places do
			local at = spot(slot)
			local x, y = project(at, aspect)
			local _, top = project(at + Vector3.new(0, tall[slot], 0), aspect)
			local side = project(at - Vector3.new(3, 0, 0), aspect)
			b.Position = UDim2.fromScale(x, y)
			b.Size = UDim2.fromScale(2 * math.abs(side - x), y - top)
		end
	end
	table.insert(conns, gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit))

	local standing = {} -- slot -> the unit standing there
	local function stand()
		for slot, id in band.equipped do
			if standing[slot] == id then
				continue
			end
			standing[slot] = id
			local old = troupe:FindFirstChild(tostring(slot))
			if old then
				old:Destroy()
			end
			tall[slot] = 4
			if id ~= "" then
				local model = Heroes.buildModel(Warband.byId[id].stats)
				model.Name = tostring(slot)
				local size = model:GetExtentsSize()
				local s = math.min(1, MOST / math.max(size.X, size.Y, size.Z))
				-- Its Body is over the origin and its feet on y = 0: keep both at the new size.
				local pivot = model:GetPivot()
				model:ScaleTo(model:GetScale() * s)
				model:PivotTo(pivot.Rotation + pivot.Position * s + spot(slot))
				model.Parent = troupe
				CollectionService:AddTag(model, "BugShow") -- BugAnim idles and turns it
				tall[slot] = math.max(2, size.Y * s)
			end
		end
	end

	local function clear(list: ScrollingFrame)
		for _, c in list:GetChildren() do
			c:Destroy()
		end
	end

	function draw()
		stand()
		fit()
		for slot, b in places do
			local id = band.equipped[slot];
			(b:FindFirstChild("Rim") :: UIStroke).Enabled = slot == picked;
			(b:FindFirstChild("Tag") :: TextLabel).Text = if id == "" then tostring(slot) else slot .. "  " .. id
		end

		clear(equipList)
		for slot, id in band.equipped do
			local y = (slot - 1) * ROW
			local row = box(equipList, 12, y, 400, y + ROW - 5, if slot == picked then ArmoryUi.PICKED else CARD, "TextButton") :: TextButton
			row.Activated:Connect(function()
				pick(slot)
			end)
			text(box(row, 0, 0, 37, ROW - 5, BAR), tostring(slot), 26).TextColor3 = WHITE
			if id ~= "" then
				text(box(row, 46, 1, 240, 20), if Warband.byId[id].super then id .. "  Lv " .. Warband.count(band, id) else id, 20, LEFT)
				box(row, 38, 21, 388, 23, INK)
				text(box(row, 245, 1, 380, 20), if slot <= Config.Warband.withYou then "Arrives with you" else "Arrives by turtle", 14, RIGHT)
				statLines(row, band, Warband.byId[id], 46, 24, 386)
			else
				text(box(row, 46, 0, 380, ROW - 5), if slot == picked then "Tick a creep below" else "Empty", 18, LEFT)
			end
		end
		equipList.CanvasSize = UDim2.fromOffset(0, Warband.SLOTS * ROW)

		clear(ownedList)
		local n = 0
		local full = not table.find(band.equipped, "") and not picked
		for _, creep in Warband.list do
			local id = creep.unit
			if Warband.owns(band, id) then
				local y = n * ROW
				n += 1
				local tick = box(ownedList, 12, y + 4, 56, y + 48, BAR, "TextButton") :: TextButton
				local on = table.find(band.equipped, id) ~= nil
				if on then
					ArmoryUi.check(tick, 0.7)
				end
				tick.Activated:Connect(function()
					if on then
						cmd:FireServer("unequip", id)
					elseif not full then
						cmd:FireServer("equip", id, picked)
						picked = nil
					end
				end)
				local card = box(ownedList, 64, y, 400, y + ROW - 5, CARD)
				text(box(card, 8, 1, if creep.super then 150 else 328, 20), id, 20, LEFT)
				if creep.super then
					local level = Warband.count(band, id)
					superTag(card, 152, 232)
					if level > 1 then
						inkButton(card, 238, 1, 262, 20, "-", function()
							cmd:FireServer("level", id, -1)
						end)
					end
					text(box(card, 263, 1, 303, 20), "Lv " .. level, 16)
					if level < Warband.LEVELS then
						inkButton(card, 304, 1, 328, 20, "+", function()
							cmd:FireServer("level", id, 1)
						end)
					end
				end
				box(card, 0, 21, 336, 23, INK)
				statLines(card, band, creep, 8, 24, 334)
			end
		end
		headingText.Text = if full and n > 0 then "CREEP INVENTORY (PICK A SLOT TO SWAP)" else "CREEP INVENTORY"
		if n == 0 then
			text(box(ownedList, 12, 8, 400, 60), "Nobody yet. The tent at the top right is where you hire.", 18).TextWrapped = true
		end
		ownedList.CanvasSize = UDim2.fromOffset(0, math.max(1, n) * ROW)
	end

	-- Hundreds of labels: only while it's open, or opening.
	function drawMarket()
		clear(hireList)
		local at, faction, coin = player:GetAttribute("At"), player:GetAttribute("Faction"), player:GetAttribute("Bank") or 0
		whereabouts.Text = if at and WorldMap.byId[at] then "You're at " .. WorldMap.byId[at].name else "You're on the road"
		local y = 0
		for _, creep in Warband.list do
			local id = creep.unit
			local needs = Warband.needs(band, id, at, faction, coin)
			local height = 74 + 16 * #needs
			local card = box(hireList, 12, y, 400, y + height - 1, CARD)
			text(box(card, 8, 1, 380, 20), id, 20, LEFT)
			box(card, 0, 21, 388, 23, INK)
			if creep.super then
				superTag(card, 270, 380)
			end
			statLines(card, band, creep, 8, 24, 386)
			text(box(card, 8, 54, 290, 69), "How to hire:", 14, LEFT)
			for i, need in needs do
				local line = text(box(card, 16, 54 + 16 * i, 300, 69 + 16 * i), (if need.ok then "✓ " else "✗ ") .. need.text, 14, LEFT)
				line.TextColor3 = if need.ok or Warband.owns(band, id) then Ui.GREEN else Ui.RED
			end
			if Warband.owns(band, id) then
				text(box(card, 306, 56, 380, 84), "Hired", 18, RIGHT)
			elseif Warband.canHire(band, id, at, faction, coin) then
				inkButton(card, 306, 56, 380, 84, "Hire", function()
					cmd:FireServer("hire", id)
				end)
			end
			y += height + 5
		end
		hireList.CanvasSize = UDim2.fromOffset(0, y)
	end

	-- The picture is made the first time it's opened: the dragons' clumps take a moment.
	local PICTURE = 170 -- its height
	local rowsTop = HEAD + PICTURE + 8
	local rows = scroller(caravan, UDim2.fromOffset(4, rowsTop), UDim2.new(1, -8, 1, -rowsTop - FOOT))
	rows.CanvasSize = UDim2.fromOffset(0, #Warband.FORTRESSES * ROW)
	local lengths: { number }? = nil
	function drawCaravan()
		if not lengths then
			local all, middle, long, high, each = lineup()
			lengths = each
			local frame = box(caravan, 12, HEAD, 400, HEAD + PICTURE - 1, Color3.fromRGB(60, 66, 78))
			local _, lens = Ui.viewport(frame, all, CFrame.new())
			lens.FieldOfView = 20
			local aspect = 389 / PICTURE
			-- From their ramps' side (+z), where +x is the screen's right, back far enough for all of them.
			local back = math.max(long / aspect, high) * 0.53 / math.tan(math.rad(10)) + 440 -- 440: the great dragon's ramps come this near
			lens.CFrame = CFrame.lookAt(middle + Vector3.new(0, 0.15 * back, back), middle)
		end
		clear(rows)
		for i, name in Warband.FORTRESSES do
			local y = (i - 1) * ROW
			local tick = box(rows, 12, y + 4, 56, y + 48, BAR, "TextButton") :: TextButton
			if band.fortress == name then
				ArmoryUi.check(tick, 0.7)
			end
			tick.Activated:Connect(function()
				if band.fortress ~= name then
					cmd:FireServer("fortress", name)
				end
			end)
			local card = box(rows, 64, y, 400, y + ROW - 5, CARD)
			text(box(card, 8, 1, 328, 20), name, 20, LEFT)
			box(card, 0, 21, 336, 23, INK)
			text(box(card, 8, 28, 334, 46), string.format("%d studs long", math.round(lengths[i])), 14, LEFT)
		end
	end

	local function update()
		local saved = player:GetAttribute("Warband")
		band = Warband.clean(saved and HttpService:JSONDecode(saved))
		draw()
		if opened[market] then
			drawMarket()
		end
		if opened[caravan] then
			drawCaravan()
		end
	end
	for _, name in { "Warband", "At", "Faction", "Bank" } do
		table.insert(conns, player:GetAttributeChangedSignal(name):Connect(update))
	end
	gui.Parent = playerGui
	update()
	return close
end

return WarbandView
