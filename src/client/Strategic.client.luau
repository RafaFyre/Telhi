-- Strategic View: press ` in battle for a top-down camera, strategy-game style, and command your creeps and your hero.
-- Left-drag or click to select (Shift or Ctrl adds), on the ground or across the cards. Right-click the ground to move
-- the selection there; hold right-click and drag to lay out its front line (Total War style: the line's length sets
-- how wide the formation is, its direction which way it faces); right-click an enemy to attack it. After a move a
-- menu offers Hold, Patrol and Attack. The plate over the cards sets where in the creeps following you you fight (their
-- front line, middle or back line) and how wide their line is. G plants a rally flag that new platoons go to. WASD / arrows pan, Q / E turn,
-- Space / Shift raise and lower, wheel zooms, middle-drag tilts and turns. Press ` again to go back.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local SoundService = game:GetService("SoundService")
local Debris = game:GetService("Debris")

local player = Players.LocalPlayer
local command = ReplicatedStorage:WaitForChild("Command") :: RemoteEvent
local order = ReplicatedStorage:WaitForChild("Order") :: RemoteEvent
local Config = require(ReplicatedStorage.Shared.Config)
local Heroes = require(ReplicatedStorage.Shared.Heroes)
local BugView = require(script.Parent.BugView)
local Ui = require(script.Parent.Ui)
local HeroSelect = require(script.Parent.HeroSelect)
local Progression = require(ReplicatedStorage.Shared.Progression)
local Surfaces = require(ReplicatedStorage.Shared.Surfaces)
local Mega = require(ReplicatedStorage.Shared.MegaLayout)
local controls = require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule") :: any):GetControls()

local HIGHLIGHT = Color3.fromRGB(120, 255, 120) -- selected units, cards and move markers
local SP = Config.Platoon.spacing -- between creeps in a formation (the server lays them out the same way)
local F = Config.Field
local COL, ROW = F.files * F.spacing, F.size / F.files * F.spacing -- a block's width and depth in a king's units (Mass.luau)

local shot = Instance.new("Sound")
shot.SoundId = "rbxassetid://120199496780539" -- hero_fly_rifle: an attack order took
shot.Parent = script

local gui = Instance.new("ScreenGui")
gui.Name = "TelhiStrategic"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true -- frame positions are viewport pixels, same as WorldToViewportPoint
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling -- children draw over their parent (Global drew the portrait plate over its hero)
gui.Enabled = false
gui.Parent = player:WaitForChild("PlayerGui")

local box = Instance.new("Frame")
box.BackgroundColor3 = Color3.fromRGB(80, 160, 255)
box.BackgroundTransparency = 0.8
box.BorderSizePixel = 0
box.Visible = false
box.Parent = gui
local stroke = Instance.new("UIStroke")
stroke.Color = Color3.fromRGB(120, 190, 255)
stroke.Parent = box

local help = Instance.new("TextLabel")
help.Size = UDim2.new(1, 0, 0, 28)
help.Position = UDim2.new(0, 0, 1, -150) -- above the card track
help.BackgroundTransparency = 0.4
help.BackgroundColor3 = Ui.INK
help.TextColor3 = Ui.WHITE
help.Font = Enum.Font.BuilderSansBold
help.TextScaled = true
help.Parent = gui

-- Card track: your hero's card, then one per platoon you have out (the server's Platoons folder under you), then
-- empty slots. A king's army (Mereum's) has a card per unit instead: a block, big block or huge block (attribute Unit,
-- and Blocks, its blocks' ids; Wing.luau), picked and commanded whole.
-- Left of the track, bottom left, your hero in 3D, as on the Onslaught map.
local CARD_W, CARD_H, SLOTS = 66, 102, 8
local PORTRAIT_W = 120
Ui.girder(gui, UDim2.new(1, 0, 0, 50), UDim2.new(0, 0, 1, -50))
local track = Instance.new("ScrollingFrame")
track.AnchorPoint = Vector2.new(0, 1)
track.Position = UDim2.new(0, PORTRAIT_W + 30, 1, -18)
track.Size = UDim2.new(1, -(PORTRAIT_W + 60), 0, CARD_H + 8)
track.BackgroundTransparency = 1
track.BorderSizePixel = 0
track.ScrollingDirection = Enum.ScrollingDirection.X
track.AutomaticCanvasSize = Enum.AutomaticSize.X
track.CanvasSize = UDim2.new()
track.ScrollBarThickness = 4
track.Parent = gui
local layout = Instance.new("UIListLayout")
layout.FillDirection = Enum.FillDirection.Horizontal
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Padding = UDim.new(0, 12)
layout.Parent = track
local trackPad = Instance.new("UIPadding") -- room for the highlight around the cards
trackPad.PaddingLeft, trackPad.PaddingTop = UDim.new(0, 4), UDim.new(0, 4)
trackPad.Parent = track

local portrait = Ui.plate(gui, UDim2.fromOffset(PORTRAIT_W, 140), UDim2.new(0, 10, 1, -148), true) :: TextButton
local stage = Instance.new("Frame")
stage.BackgroundTransparency = 1
stage.Size = UDim2.fromScale(1, 0.8)
stage.Parent = portrait
local heroName = Ui.text(portrait, "", UDim2.new(1, -8, 0.2, 0), UDim2.new(0, 4, 0.8, 0), Ui.YELLOW)
heroName.TextXAlignment = Enum.TextXAlignment.Center

-- How the creeps following you form up (the server keeps it, as attributes: Follow.luau).
local PLACES = { "front", "middle", "back" }
local LINES = { 0, 5, 10, 20, 40 } -- how many across, 0 as many as suits their number
local formation = Ui.plate(gui, UDim2.fromOffset(292, 112), UDim2.new(1, -302, 1, -270), false, 0.2)
Ui.text(formation, "YOUR PLACE IN THE FORMATION", UDim2.new(1, -24, 0, 18), UDim2.fromOffset(12, 10), Ui.WHITE)
local function showFormation()
	local place, line = player:GetAttribute("FollowPlace") or "front", player:GetAttribute("FollowFiles") or 0
	for _, b in formation:GetChildren() do
		if b:IsA("GuiButton") then
			b:Destroy()
		end
	end
	for i, p in PLACES do
		Ui.button(formation, string.upper(p), UDim2.fromOffset(86, 32), UDim2.fromOffset(12 + (i - 1) * 91, 32), if p == place then Ui.YELLOW else Ui.WHITE, function()
			order:FireServer("formation", p, line)
		end)
	end
	Ui.button(formation, if line == 0 then "LINE: AUTO" else "LINE: " .. line .. " WIDE", UDim2.fromOffset(268, 32), UDim2.fromOffset(12, 70), Ui.WHITE, function()
		order:FireServer("formation", place, LINES[(table.find(LINES, line) or 0) % #LINES + 1])
	end)
end
showFormation()
player:GetAttributeChangedSignal("FollowPlace"):Connect(showFormation)
player:GetAttributeChangedSignal("FollowFiles"):Connect(showFormation)

local function cardText(parent: Instance, text: string, y: number, h: number, size: number)
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Position = UDim2.new(0, 2, 0, y)
	t.Size = UDim2.new(1, -4, 0, h)
	t.RichText = true
	t.Text = text
	t.TextColor3 = Ui.WHITE
	t.Font = Ui.FONT
	t.TextSize = size
	t.TextWrapped = true
	t.Parent = parent
	return t
end

local toggleCard: (data: Instance) -> () -- set below, once selection exists
local toggleHero: () -> ()
local cardOf = {} :: { [Instance]: GuiObject } -- platoon -> its card
local heroCard: GuiObject? = nil
local platoons: Instance? = nil
local cardsStale = false -- a platoon changed since the cards were drawn: the view redraws them on its next frame up
local function staleCards()
	cardsStale = true
end

local function hero()
	return Heroes.byId[player:GetAttribute("Hero")] or Heroes.byId[Heroes.default]
end

local function highlight(card: GuiObject)
	local s = Instance.new("UIStroke")
	s.Name = "Picked"
	s.Color, s.Thickness, s.Enabled = HIGHLIGHT, 2, false
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border -- on a TextButton it would outline the (empty) text
	s.Parent = card
end

local function redrawCards()
	cardsStale = false
	for _, c in track:GetChildren() do
		if c ~= layout and c ~= trackPad then -- ClearAllChildren would Destroy them, and a destroyed instance can't be re-parented
			c:Destroy()
		end
	end
	table.clear(cardOf)
	local h = Ui.plate(track, UDim2.fromOffset(CARD_W, CARD_H), UDim2.new(), true, 0.3) :: ImageButton
	h.BackgroundColor3 = Ui.YELLOW
	h.LayoutOrder = -1
	h.Activated:Connect(function()
		toggleHero()
	end)
	cardText(h, "<u>" .. string.upper(hero().name) .. "</u>", 2, 28, 12)
	cardText(h, "HERO", CARD_H - 22, 20, 14)
	highlight(h)
	heroCard = h
	local list = if platoons then platoons:GetChildren() else {}
	for i = 1, math.max(SLOTS, #list) do
		local data = list[i]
		local card = Ui.plate(track, UDim2.fromOffset(CARD_W, CARD_H), UDim2.new(), data ~= nil, 0.3)
		card.BackgroundColor3 = if data then Ui.STEEL else Ui.DARK
		card.LayoutOrder = if data then data:GetAttribute("Order") or 0 else 2 ^ 30 -- LayoutOrder is an int; math.huge wraps negative
		if data then
			(card :: ImageButton).Activated:Connect(function()
				toggleCard(data)
			end)
			cardText(card, "<u>" .. string.upper(data.Name) .. "</u>", 2, 28, 12)
			cardText(card, string.format("%d/%d", data:GetAttribute("Alive") or 0, data:GetAttribute("Total") or 0), CARD_H - 22, 20, 14)
			highlight(card)
			cardOf[data] = card
		end
	end
end
redrawCards()

local function showHero()
	local h = hero()
	stage:ClearAllChildren()
	local model = Heroes.buildModel(Progression.apply(player, Heroes.equipped(player, h))) -- with its banner
	Ui.viewport(stage, model, HeroSelect.fullCamera(model))
	heroName.Text = string.upper(h.name)
	redrawCards()
end
showHero()
player:GetAttributeChangedSignal("Hero"):Connect(showHero)

task.spawn(function()
	local folder = player:WaitForChild("Platoons")
	platoons = folder
	local function watch(card: Instance)
		-- (not redrawn here: a fight changes every platoon's attributes at once, each remaking the whole track, seen or not)
		card.AttributeChanged:Connect(function(name)
			if name ~= "Center" then staleCards() end
		end)
		staleCards()
	end
	folder.ChildAdded:Connect(watch)
	folder.ChildRemoved:Connect(staleCards)
	for _, c in folder:GetChildren() do
		watch(c)
	end
	redrawCards()
end)

local on = false
local focus, zoom = Vector3.zero, 90
local yaw, pitch = 0, math.rad(61) -- the camera's turn about the focus, and how steeply it looks down
local spinning: Vector2? = nil -- middle mouse held: where the mouse was last frame; moving it turns and tilts the camera
-- Your hero (its character, with a SelectionBox) and your creeps (BugView ids; BugView draws their highlight).
local selected: { [any]: SelectionBox | boolean | Instance } = {}
local picked = {} :: { [Instance]: { number } } -- selected units of a king's army, by card -> their blocks' ids
local dragStart: Vector2? = nil
local dragOnTrack = false -- a box drawn over the cards picks cards
local heroGoal: Vector3? = nil
local shape = setmetatable({}, { __mode = "k" }) :: { [Instance]: number } -- platoon -> files across, as last laid out

local function adding(): boolean
	return UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)
		or UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or UserInputService:IsKeyDown(Enum.KeyCode.RightControl)
end

local function myHum(): Humanoid?
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	return if hum and hum.Health > 0 then hum else nil
end

-- The hero model's Body, which the hero is drawn and picked by.
local function heroBody(): BasePart?
	local h = player.Character and player.Character:FindFirstChild("HeroBody")
	return h and h:FindFirstChild("Body") :: BasePart?
end

-- A unit card's blocks, by BugView id.
local function blocksOf(data: Instance): { number }
	local ids = {}
	for s in string.gmatch(data:GetAttribute("Blocks") or "", "%d+") do
		ids[#ids + 1] = tonumber(s) :: number
	end
	return ids
end

local function nonePicked(): boolean
	return next(selected) == nil and next(picked) == nil
end

-- The ground under every block of the picked units, in green.
local marks = {} :: { BasePart }
local markFolder = Instance.new("Folder")
markFolder.Name = "StrategicUnits"
markFolder.Parent = workspace
local function showMarks()
	local n, now = 0, os.clock()
	for _, ids in picked do
		for _, id in ids do
			local b = BugView.blocks[id]
			if b and (b.alive or 0) > 0 then
				n += 1
				local p = marks[n]
				if not p then
					p = Instance.new("Part")
					p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
					p.Material, p.Color, p.Transparency = Enum.Material.Neon, HIGHLIGHT, 0.65
					marks[n] = p
				end
				local cf, size = BugView.blockFrame(b, now)
				p.Size, p.CFrame = Vector3.new(size.X, 0.2, size.Z), cf * CFrame.new(0, -0.4, 0)
				p.Parent = markFolder
			end
		end
	end
	for i = n + 1, #marks do
		marks[i].Parent = nil
	end
end

local function clearSelection()
	table.clear(picked)
	for key, sb in selected do
		if typeof(key) == "number" then
			BugView.select(key, false)
		else
			(sb :: SelectionBox):Destroy()
		end
	end
	table.clear(selected)
end

local function pick(key: any, card: Instance?)
	if selected[key] then
		if card then selected[key] = card end
		return
	end
	if typeof(key) == "number" then
		BugView.select(key, true)
		selected[key] = card or true
		return
	end
	local body = heroBody()
	if body then
		local sb = Instance.new("SelectionBox")
		sb.Adornee = body
		sb.Color3 = HIGHLIGHT
		sb.LineThickness = 0.08
		sb.Parent = body
		selected[key] = sb
	end
end

local function unpick(key: any)
	local sb = selected[key]
	if typeof(key) == "number" then
		BugView.select(key, false)
	elseif sb then
		(sb :: SelectionBox):Destroy()
	end
	selected[key] = nil
end

-- A platoon's living units, by BugView id.
local function idsOf(data: Instance): { number }
	local ids = {}
	for s in string.gmatch(data:GetAttribute("Ids") or "", "%d+") do
		local id = tonumber(s) :: number
		if BugView.bugs[id] then
			ids[#ids + 1] = id
		end
	end
	return ids
end


-- A platoon card: select its living units (replacing the selection unless Shift or Ctrl), or deselect them if all already are.
toggleCard = function(data: Instance)
	if data:GetAttribute("Unit") then
		local was = picked[data] ~= nil
		if not was and not adding() then
			clearSelection()
		end
		picked[data] = if was then nil else blocksOf(data)
		return
	end
	local ids = idsOf(data)
	if picked[data] then
		picked[data] = nil
		for _, id in ids do
			unpick(id)
		end
		return
	end
	if not adding() then
		clearSelection()
	end
	picked[data] = {}
	for _, id in ids do
		pick(id, data)
	end
end

toggleHero = function()
	local char = player.Character
	if not char then
		return
	end
	if selected[char] then
		unpick(char)
		return
	end
	if not adding() then
		clearSelection()
	end
	pick(char)
end

local menu: Frame -- the command menu after a move (made below)

local function over(g: GuiObject, p: Vector2): boolean
	local lo, size = g.AbsolutePosition, g.AbsoluteSize
	return g.Visible and p.X >= lo.X and p.X <= lo.X + size.X and p.Y >= lo.Y and p.Y <= lo.Y + size.Y
end

local function overUi(p: Vector2): boolean
	return over(track, p) or over(portrait, p) or over(menu, p) or over(formation, p)
end

-- Your creeps (by BugView id) and your hero (by character), with where each is now.
local function myUnits(): { { key: any, pos: Vector3 } }
	local out = {}
	local now = os.clock()
	for id, v in BugView.bugs do
		if BugView.isMine(v) then
			table.insert(out, { key = id, pos = BugView.position(v, now) })
		end
	end
	local body = heroBody()
	if myHum() and body then
		table.insert(out, { key = player.Character, pos = body.Position })
	end
	return out
end

local ground: (screen: Vector2) -> (Vector3?, Vector3) -- where a click lands (below)

-- The units of your army (a king's) with a block whose middle is in the box on screen, or, for a click, under it.
local function pickUnits(lo: Vector2, hi: Vector2, click: boolean)
	local cam, now = workspace.CurrentCamera, os.clock()
	local at = click and ground(lo)
	for data in cardOf do
		if not data:GetAttribute("Unit") then
			continue
		end
		local ids = blocksOf(data)
		for _, id in ids do
			local b = BugView.blocks[id]
			if not b or (b.alive or 0) == 0 then
				continue
			end
			local cf, size = BugView.blockFrame(b, now)
			local hit
			if click then
				local l = at and cf:PointToObjectSpace(at)
				hit = l and math.abs(l.X) <= size.X / 2 + 2 and math.abs(l.Z) <= size.Z / 2 + 2
			else
				local sp, visible = cam:WorldToViewportPoint(cf.Position)
				hit = visible and sp.X >= lo.X and sp.X <= hi.X and sp.Y >= lo.Y and sp.Y <= hi.Y
			end
			if hit then
				picked[data] = ids
				break
			end
		end
	end
end

local function selectArea(a: Vector2, b: Vector2, add: boolean)
	if not add then
		clearSelection()
	end
	local cam = workspace.CurrentCamera
	local lo, hi = a:Min(b), a:Max(b)
	local click = (b - a).Magnitude < 6
	local best, bestDist = nil, 24 -- a click picks the nearest unit within this many pixels
	for _, u in myUnits() do
		local sp, visible = cam:WorldToViewportPoint(u.pos)
		if visible then
			local p = Vector2.new(sp.X, sp.Y)
			if click then
				local d = (p - a).Magnitude
				if d < bestDist then
					best, bestDist = u.key, d
				end
			elseif p.X >= lo.X and p.X <= hi.X and p.Y >= lo.Y and p.Y <= hi.Y then
				pick(u.key)
			end
		end
	end
	if best then pick(best) end
	if not best then pickUnits(lo, hi, click) end
	-- Expand a hit on any platoon member to its entire server-owned formation.
	for data in cardOf do
		if data:GetAttribute("Unit") then continue end
		local ids = idsOf(data)
		for _, id in ids do
			if selected[id] then
				picked[data] = {}
				for _, member in ids do pick(member, data) end
				break
			end
		end
	end
end

-- A box drawn over the track: every card it touches.
local function selectCards(a: Vector2, b: Vector2, add: boolean)
	if not add then
		clearSelection()
	end
	local lo, hi = a:Min(b), a:Max(b)
	local function touches(card: GuiObject): boolean
		local p, s = card.AbsolutePosition, card.AbsoluteSize
		return p.X <= hi.X and p.X + s.X >= lo.X and p.Y <= hi.Y and p.Y + s.Y >= lo.Y
	end
	for data, card in cardOf do
		if touches(card) then
			picked[data] = blocksOf(data)
			for _, id in idsOf(data) do
				pick(id, data)
			end
		end
	end
	if heroCard and touches(heroCard) and player.Character then
		pick(player.Character)
	end
end

-- Where a click lands, and the surface's normal there: the map's parts (roofs, walls) and Terrain, not bugs or heroes;
-- off the map, flat ground as high as where you look.
local hitParams = RaycastParams.new()
hitParams.FilterType = Enum.RaycastFilterType.Include
local filtered: any = false -- the Map the filter was last set for (setting it every ray is costly, as in HeroClimb)
ground = function(screen: Vector2): (Vector3?, Vector3)
	local ray = workspace.CurrentCamera:ViewportPointToRay(screen.X, screen.Y)
	local map = (if player:GetAttribute("Revelation") then workspace:FindFirstChild("MegaMap") else nil) or workspace:FindFirstChild("Map")
	if map ~= filtered then
		filtered = map
		hitParams.FilterDescendantsInstances = if map then { map, workspace.Terrain } else { workspace.Terrain }
	end
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 5000, hitParams)
	if hit then
		local pile, slope = Surfaces.pileOn(ray.Origin, hit.Position)
		return pile or hit.Position, slope or hit.Normal
	end
	if ray.Direction.Y >= -1e-3 then
		return nil, Vector3.yAxis
	end
	return ray.Origin + ray.Direction * ((Surfaces.ground(focus.X, focus.Z) - ray.Origin.Y) / ray.Direction.Y), Vector3.yAxis
end

-- Enemies you can see: live bugs, and blocks by their centre (as BugView moves them on between records).
local function enemies(): { { id: number, block: boolean, pos: Vector3 } }
	local out = {}
	local now = os.clock()
	local ours = player:GetAttribute("Revelation") ~= "defend" -- (a Revelation's defenders fight on the other side)
	for id, v in BugView.bugs do
		if v.ally ~= ours then
			out[#out + 1] = { id = id, block = false, pos = BugView.position(v, now) }
		end
	end
	for id, k in BugView.blocks do
		if k.ally ~= ours and (k.alive or 0) > 0 then
			local t = math.min(now - k.at, 35)
			local x, z = k.x + k.vx * t, k.z + k.vz * t
			out[#out + 1] = { id = id, block = true, pos = Vector3.new(x, Surfaces.ground(x, z), z) } -- shortcut: block centres on the ground
		end
	end
	return out
end

-- The enemy under the cursor: the nearest bug within 24 pixels, or block within 40.
local function enemyAt(screen: Vector2)
	local cam = workspace.CurrentCamera
	local best, bestDist = nil, math.huge
	for _, e in enemies() do
		local sp, visible = cam:WorldToViewportPoint(e.pos)
		local d = (Vector2.new(sp.X, sp.Y) - screen).Magnitude
		if visible and d < (if e.block then 40 else 24) and d < bestDist then
			best, bestDist = e, d
		end
	end
	return best
end

-- Humanoid:MoveTo gives up after 8 seconds, so keep re-issuing until the hero gets there or gets a new order.
local function moveHero(hum: Humanoid, pos: Vector3)
	heroGoal = pos
	hum:MoveTo(pos)
	hum.MoveToFinished:Once(function(reached)
		if not reached and heroGoal == pos and myHum() == hum then
			moveHero(hum, pos)
		end
	end)
end

-- A ring flat on the clicked surface (normal n), and an arrow over it that grows, its tip on the spot.
local function marker(pos: Vector3, n: Vector3, color: Color3?)
	color = color or HIGHLIGHT
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
	p.Shape = Enum.PartType.Cylinder
	p.Material = Enum.Material.Neon
	p.Color = color :: Color3
	p.Size = Vector3.new(0.2, 6, 6)
	local side = if math.abs(n.Y) < 0.9 then Vector3.yAxis else Vector3.xAxis
	p.CFrame = CFrame.fromMatrix(pos + n * 0.2, n, n:Cross(side).Unit) -- a cylinder's axis is its X: along the normal
	local arrow = Instance.new("BillboardGui")
	arrow.Adornee, arrow.AlwaysOnTop, arrow.LightInfluence = p, true, 0
	arrow.Size = UDim2.fromScale(1, 1) -- in studs
	arrow.StudsOffsetWorldSpace = Vector3.new(0, 0.5, 0)
	local glyph = Instance.new("TextLabel")
	glyph.BackgroundTransparency, glyph.Size, glyph.TextScaled = 1, UDim2.fromScale(1, 1), true
	glyph.Text, glyph.Font = "▼", Enum.Font.BuilderSansBold
	glyph.TextColor3, glyph.TextStrokeTransparency = color :: Color3, 0
	glyph.Parent = arrow
	arrow.Parent = p
	p.Parent = workspace
	TweenService:Create(p, TweenInfo.new(0.5), { Size = Vector3.new(0.2, 1, 1), Transparency = 1 }):Play()
	local grow = TweenInfo.new(0.6, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	TweenService:Create(arrow, grow, { Size = UDim2.fromScale(6, 6), StudsOffsetWorldSpace = Vector3.new(0, 3, 0) }):Play()
	TweenService:Create(glyph, TweenInfo.new(0.4, Enum.EasingStyle.Linear, Enum.EasingDirection.In, 0, false, 0.6), {
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	}):Play()
	Debris:AddItem(p, 1.1)
end

-- The selection split by platoon card, each with where it stands now; selected creeps on no card make one more group.
-- A king's unit is a group of its blocks: `files` and n count blocks, not creeps.
type Group = { ids: { number }, unit: number?, n: number, card: Instance?, at: Vector3, files: number?, front: Vector3? }
local function groups(): { Group }
	local out = {} :: { Group }
	local now = os.clock()
	local function add(ids: { number }, card: Instance?)
		local sum = Vector3.zero
		for _, id in ids do
			sum += BugView.position(BugView.bugs[id], now)
		end
		table.insert(out, { ids = ids, n = #ids, card = card, at = sum / #ids })
	end
	for data, blocks in picked do
		local unit = data:GetAttribute("Unit")
		local center = data:GetAttribute("Center") or focus
		if unit then
			local b = BugView.blocks[blocks[1]]
			if b then center = BugView.blockFrame(b, now).Position end
		end
		local n = if unit then #blocks else data:GetAttribute("Alive") or 0
		if n > 0 then
			table.insert(out, { ids = {}, unit = unit, n = n, card = data, at = center })
		end
	end
	local rest = {}
	for key in selected do
		if typeof(key) == "number" and selected[key] == true and BugView.bugs[key] then
			rest[#rest + 1] = key
		end
	end
	if #rest > 0 then
		add(rest)
	end
	return out
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- Which way a formation sent to pos faces: from where the selection stands now toward it; else away from the camera.
local function facingTo(pos: Vector3, gs: { Group }): Vector3
	local sum, n = Vector3.zero, 0
	for _, g in gs do
		sum += g.at * g.n
		n += g.n
	end
	local body = heroBody()
	if n == 0 and body and selected[player.Character] then
		sum, n = body.Position, 1
	end
	local d = if n > 0 then flat(pos - sum / n) else Vector3.zero
	if d.Magnitude > 1 then
		return d.Unit
	end
	local look = flat(workspace.CurrentCamera.CFrame.LookVector)
	return if look.Magnitude > 0.01 then look.Unit else Vector3.new(0, 0, -1)
end

local function widthOf(g: Group): number
	return if g.unit then (g.files :: number) * COL else ((g.files :: number) - 1) * SP
end

-- Lays groups out on a front line from a to b facing f. One group on a dragged line takes its width from the line
-- (Total War style: files across, ranks behind as many as it takes). Several groups each keep their own shape and
-- stand side by side along the line, spread to its length (packed close on a click), in their order along it.
local function plan(gs: { Group }, a: Vector3, b: Vector3, f: Vector3): { Group }
	local d = flat(b - a)
	local len = d.Magnitude
	local dir = if len > 0.5 then d / len else Vector3.new(-f.Z, 0, f.X)
	local mid = Surfaces.over((a + b) / 2, a)
	if #gs == 1 and len > 0.5 then
		local g = gs[1]
		g.files = math.clamp(if g.unit then math.round(len / COL) else math.floor(len / SP) + 1, 1, g.n)
		g.front = mid
		if g.card and not g.unit then
			shape[g.card] = g.files
		end
		return gs
	end
	table.sort(gs, function(x, y)
		return x.at:Dot(dir) < y.at:Dot(dir)
	end)
	local total = 0
	for _, g in gs do
		local card = g.card
		local files = if g.unit and card then card:GetAttribute("Across") or 1 else card and shape[card] or math.ceil(math.sqrt(g.n))
		g.files = math.min(files, g.n)
		total += widthOf(g)
	end
	local gap = if #gs > 1 then math.max(SP * 2, (len - total) / (#gs - 1)) else 0
	total += gap * (#gs - 1)
	local x = -total / 2
	for _, g in gs do
		local w = widthOf(g)
		g.front = Surfaces.over(mid + dir * (x + w / 2), a)
		x += w + gap
	end
	return gs
end

-- Each creep's place (or a unit's blocks'): `files` across a front line centred on front, facing f, ranks behind (as the
-- server places them), `col` apart across it and `row` back.
local function slots(n: number, files: number, front: Vector3, f: Vector3, out: { Vector3 }, col: number, row: number)
	local right = Vector3.new(-f.Z, 0, f.X)
	for k = 1, n do
		out[#out + 1] = Surfaces.over(front + right * (((k - 1) % files - (files - 1) / 2) * col) - f * (((k - 1) // files) * row), front)
	end
end

-- Sends the selection: kind "move", "hold" or "patrol" to the line a -> b facing f, or "attack" at enemy e.
local lastOrder: { a: Vector3, b: Vector3, f: Vector3 }? = nil
local function issue(kind: string, a: Vector3, b: Vector3, f: Vector3?, e: { id: number, block: boolean, pos: Vector3 }?)
	local gs = groups()
	local face = f or facingTo(a, gs)
	for _, g in plan(gs, a, b, face) do
		command:FireServer(g.ids, g.front, {
			kind = kind, fx = face.X, fz = face.Z, files = g.files,
			target = e and e.id, block = e and e.block, unit = g.unit,
			platoon = if g.unit then nil else g.card,
		})
	end
	local hum = myHum()
	if hum and selected[player.Character] then
		moveHero(hum, (a + b) / 2)
	end
	lastOrder = { a = a, b = b, f = face }
end

local function attack(e: { id: number, block: boolean, pos: Vector3 })
	if nonePicked() then
		return
	end
	issue("attack", e.pos, e.pos, nil, e)
	SoundService:PlayLocalSound(shot)
	marker(e.pos, Vector3.yAxis, Color3.fromRGB(255, 80, 60))
end

-- Command menu: pops up at a move order, for a few seconds. Hold, Patrol and Attack act on that order's spot.
menu = Ui.plate(gui, UDim2.fromOffset(110, 3 * 34 + 14), UDim2.new(), false, 0.2)
menu.Visible = false
menu.ZIndex = 3
local menuList = Instance.new("UIListLayout")
menuList.Padding = UDim.new(0, 2)
menuList.Parent = menu
local menuPad = Instance.new("UIPadding")
menuPad.PaddingTop, menuPad.PaddingLeft, menuPad.PaddingRight = UDim.new(0, 7), UDim.new(0, 7), UDim.new(0, 7)
menuPad.Parent = menu
local menuShown = 0
local function menuButton(text: string, fn: () -> ())
	Ui.button(menu, text, UDim2.new(1, 0, 0, 32), UDim2.new(), Ui.WHITE, function()
		menu.Visible = false
		fn()
	end)
end
menuButton("Hold", function()
	if lastOrder then
		issue("hold", lastOrder.a, lastOrder.b, lastOrder.f)
	end
end)
menuButton("Patrol", function()
	if lastOrder then
		issue("patrol", lastOrder.a, lastOrder.b, lastOrder.f)
	end
end)
menuButton("Attack", function()
	if not lastOrder then
		return
	end
	-- the nearest enemy within 30 studs of the spot
	local spot = (lastOrder.a + lastOrder.b) / 2
	local best, bestDist = nil, 30
	for _, e in enemies() do
		local d = (e.pos - spot).Magnitude
		if d < bestDist then
			best, bestDist = e, d
		end
	end
	if best then
		attack(best)
	end
end)
local function showMenu(at: Vector2)
	menu.Position = UDim2.fromOffset(at.X + 12, at.Y - 10)
	menu.Visible = true
	menuShown = os.clock()
end

-- Right-click: on an enemy, attack it; else a move, or held and dragged, a front line (previewed by ghosts).
local rDrag: { screen: Vector2, pos: Vector3, dragging: boolean }? = nil
local ghostFolder = Instance.new("Folder")
ghostFolder.Name = "StrategicGhosts"
ghostFolder.Parent = workspace
local ghosts = {} :: { BasePart }
local MAX_GHOSTS = 600
local function showGhosts(points: { Vector3 })
	for i = 1, math.min(#points, MAX_GHOSTS) do
		local g = ghosts[i]
		if not g then
			g = Instance.new("Part")
			g.Anchored, g.CanCollide, g.CanQuery, g.CanTouch = true, false, false, false
			g.Shape = Enum.PartType.Ball
			g.Material = Enum.Material.Neon
			g.Color = HIGHLIGHT
			g.Size = Vector3.one * 1.2
			g.Parent = ghostFolder
			ghosts[i] = g
		end
		g.Position = points[i] + Vector3.new(0, 0.6, 0)
		g.Transparency = 0.35
	end
	for i = math.min(#points, MAX_GHOSTS) + 1, #ghosts do
		ghosts[i].Transparency = 1
	end
end

-- The line from where right-click went down to the cursor, and the way a formation on it faces: away from the
-- camera when dragged left to right (to the line's right-hand side, seen from above).
local function dragLine(): (Vector3, Vector3, Vector3)
	local r = rDrag :: any
	local b = ground(UserInputService:GetMouseLocation()) or r.pos
	local d = flat(b - r.pos)
	local f = if d.Magnitude > 0.5 then Vector3.new(d.Z, 0, -d.X).Unit else facingTo(r.pos, groups())
	return r.pos, b, f
end

-- Entering, the camera glides from where it was to the strategy camera over GLIDE seconds.
local GLIDE = 1.5
local glideFrom: CFrame, glideAt = CFrame.identity, -math.huge

local function setOn(value: boolean)
	if on == value then
		return
	end
	on = value
	player:SetAttribute("Strategic", value or nil) -- local only; ShiftLock and Strike read it
	gui.Enabled = value
	local cam = workspace.CurrentCamera
	if value then
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		focus = if root then Vector3.new(root.Position.X, 0, root.Position.Z) else Vector3.zero
		controls:Disable() -- WASD pans the camera instead of walking
		cam.CameraType = Enum.CameraType.Scriptable
		glideFrom, glideAt = cam.CFrame, os.clock()
	else
		clearSelection()
		showMarks()
		dragStart, rDrag, spinning = nil, nil, nil
		heroGoal = nil -- your own controls take over
		box.Visible, menu.Visible = false, false
		showGhosts({})
		if not player:GetAttribute("Arriving") then -- an arrival has them, and gives them back itself
			controls:Enable()
		end
		cam.CameraType = Enum.CameraType.Custom
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if hum then
			cam.CameraSubject = hum
		end
	end
end

portrait.Activated:Connect(function()
	toggleHero()
	local body = heroBody()
	if body then
		focus = flat(body.Position)
	end
end)

-- Mouse clicks skip the `processed` check: Strike's ContextActionService binding on MouseButton1 can mark them processed.
UserInputService.InputBegan:Connect(function(input, processed)
	if input.KeyCode == Enum.KeyCode.Backquote then
		if not processed and (on or not player:GetAttribute("Strategic")) then -- not while typing in chat, or picking a leap (Leap.client)
			setOn(not on and player:GetAttribute("Mode") ~= "Tutorial" and player:GetAttribute("Mode") ~= nil and not player:GetAttribute("Arriving"))
		end
	elseif not on or player:GetAttribute("MapOpen") then
		return -- the battle map (M) is over the field
	elseif input.KeyCode == Enum.KeyCode.G then
		if processed then
			return
		end
		local pos, normal = ground(UserInputService:GetMouseLocation())
		if pos then
			order:FireServer("flag", pos, normal)
			marker(pos, normal)
		end
	elseif input.UserInputType == Enum.UserInputType.MouseButton3 then
		spinning = UserInputService:GetMouseLocation()
	elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
		local at = UserInputService:GetMouseLocation()
		if over(menu, at) or over(portrait, at) or over(formation, at) then
			return -- their buttons take it
		end
		menu.Visible = false
		dragStart, dragOnTrack = at, over(track, at)
	elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
		local at = UserInputService:GetMouseLocation()
		menu.Visible = false
		if overUi(at) or nonePicked() then
			return
		end
		local e = enemyAt(at)
		if e then
			attack(e)
			return
		end
		local pos = ground(at)
		if pos then
			rDrag = { screen = at, pos = pos, dragging = false }
		end
	end
end)

UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton3 then
		spinning = nil
	end
	if not on then
		return
	end
	if dragStart and input.UserInputType == Enum.UserInputType.MouseButton1 then
		local now = UserInputService:GetMouseLocation()
		if not dragOnTrack then
			selectArea(dragStart, now, adding())
		elseif (now - dragStart).Magnitude >= 6 then
			selectCards(dragStart, now, adding())
		end -- a click on a card is the card's own (Activated)
		dragStart = nil
		box.Visible = false
	elseif rDrag and input.UserInputType == Enum.UserInputType.MouseButton2 then
		if rDrag.dragging then
			local a, b, f = dragLine()
			issue("move", a, b, f)
			marker((a + b) / 2, Vector3.yAxis)
		else
			local _, normal = ground(rDrag.screen)
			issue("move", rDrag.pos, rDrag.pos)
			marker(rDrag.pos, normal)
			showMenu(rDrag.screen)
		end
		rDrag = nil
		showGhosts({})
	end
end)

UserInputService.InputChanged:Connect(function(input)
	if not on or player:GetAttribute("MapOpen") then
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseWheel then
		zoom = math.clamp(zoom * (1 - input.Position.Z * 0.12), 25, 320)
	end
end)

player:GetAttributeChangedSignal("Mode"):Connect(function()
	if not player:GetAttribute("Mode") then
		setOn(false) -- left the battle
	end
end)
for _, name in { "Arriving", "MatchOver" } do
	player:GetAttributeChangedSignal(name):Connect(function()
		if player:GetAttribute(name) then
			setOn(false)
		end
	end)
end

local PAN = {
	[Enum.KeyCode.W] = Vector3.new(0, 0, -1), [Enum.KeyCode.Up] = Vector3.new(0, 0, -1),
	[Enum.KeyCode.S] = Vector3.new(0, 0, 1), [Enum.KeyCode.Down] = Vector3.new(0, 0, 1),
	[Enum.KeyCode.A] = Vector3.new(-1, 0, 0), [Enum.KeyCode.Left] = Vector3.new(-1, 0, 0),
	[Enum.KeyCode.D] = Vector3.new(1, 0, 0), [Enum.KeyCode.Right] = Vector3.new(1, 0, 0),
}

local function key(k: Enum.KeyCode): number
	return if UserInputService:IsKeyDown(k) then 1 else 0
end

local cardsAt, ghostsAt, marksAt = 0, 0, 0 -- when card highlights and the drag preview last updated
local moved = {} :: { [Instance]: { number } } -- units to pick in place of those merged into them
local helpN = -1 -- the selected count the help line last showed (it's only re-made when that changes)
-- After the camera scripts, so nothing overrides our camera or frees/locks the mouse after us.
RunService:BindToRenderStep("TelhiStrategic", Enum.RenderPriority.Camera.Value + 2, function(dt)
	if not on then
		return
	end
	local move = Vector3.zero
	if not UserInputService:GetFocusedTextBox() then
		for k, dir in PAN do
			if UserInputService:IsKeyDown(k) then
				move += dir
			end
		end
		yaw += (key(Enum.KeyCode.Q) - key(Enum.KeyCode.E)) * 1.8 * dt
		-- Shift lowers, unless it's adding to a selection being drawn
		local lower = if dragStart or rDrag then 0 else math.max(key(Enum.KeyCode.LeftShift), key(Enum.KeyCode.RightShift))
		zoom = math.clamp(zoom * (1 + (key(Enum.KeyCode.Space) - lower) * 1.2 * dt), 25, 320)
	end
	if spinning then
		-- polled, not InputChanged's Delta, which can read zero while the mouse is free
		local at = UserInputService:GetMouseLocation()
		local d = at - spinning
		spinning = at
		yaw -= d.X * 0.006
		pitch = math.clamp(pitch + d.Y * 0.006, math.rad(20), math.rad(85))
	end
	local turn = CFrame.Angles(0, yaw, 0)
	focus += turn:VectorToWorldSpace(move) * zoom * 1.2 * dt
	if player:GetAttribute("Revelation") then
		focus = Vector3.new(math.clamp(focus.X, -Mega.WIDTH / 2, Mega.WIDTH / 2), 0, math.clamp(focus.Z, -Mega.DEPTH / 2, Mega.DEPTH / 2))
	elseif focus.Magnitude > 1300 then -- the map is 2400 x 2400
		focus = focus.Unit * 1300
	end
	local cam = workspace.CurrentCamera
	cam.CameraType = Enum.CameraType.Scriptable
	local at = focus + Vector3.new(0, Surfaces.ground(focus.X, focus.Z), 0)
	local goal = CFrame.lookAt(at + turn:VectorToWorldSpace(Vector3.new(0, math.sin(pitch), math.cos(pitch))) * zoom * 1.14, at)
	local t = (os.clock() - glideAt) / GLIDE
	cam.CFrame = if t < 1
		then glideFrom:Lerp(goal, TweenService:GetValue(t, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut))
		else goal
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default

	local n = 0
	for k, sb in selected do
		if typeof(k) == "number" then
			if BugView.bugs[k] then
				if sb == true then n += 1 end
			else
				selected[k] = nil -- died
			end
		elseif k == player.Character and myHum() then
			n += 1
		else
			(sb :: SelectionBox):Destroy()
			selected[k] = nil -- died
		end
	end
	if cardsStale then
		redrawCards()
	end
	for data, ids in picked do
		if cardOf[data] then
			n += data:GetAttribute("Alive") or 0
			continue
		end
		picked[data] = nil -- fallen, or merged into another unit: that one is picked instead
		for other in cardOf do
			if not picked[other] and other:GetAttribute("Unit") then
				for _, id in blocksOf(other) do
					if table.find(ids, id) then
						moved[other] = blocksOf(other)
						break
					end
				end
			end
		end
	end
	for data, ids in moved do
		picked[data] = ids
	end
	table.clear(moved)
	-- Card highlights parse every platoon's ids: a few times a second is plenty.
	local clock = os.clock()
	if clock - cardsAt > 0.2 then
		cardsAt = clock
		for data, card in cardOf do
			if picked[data] then
				if not data:GetAttribute("Unit") then
					for _, id in idsOf(data) do pick(id, data) end
				end
			end
			(card:FindFirstChild("Picked") :: UIStroke).Enabled = picked[data] ~= nil
		end
	end
	if clock - marksAt > 1 / 15 then
		marksAt = clock
		showMarks()
	end
	if heroCard then
		(heroCard:FindFirstChild("Picked") :: UIStroke).Enabled = player.Character ~= nil and selected[player.Character] ~= nil
	end
	if menu.Visible and os.clock() - menuShown > 4 then
		menu.Visible = false
	end
	if n ~= helpN then
		helpN = n
		help.Text = string.format(
			"STRATEGIC VIEW  |  %d selected  |  drag: select (Shift/Ctrl adds)  |  right-click: move, attack  |  right-drag: formation  |  G: rally flag  |  WASD, Q/E, Space/Shift, wheel, middle-drag: camera  |  `: back",
			n
		)
	end

	if dragStart then
		local now = UserInputService:GetMouseLocation()
		local lo, hi = dragStart:Min(now), dragStart:Max(now)
		box.Position = UDim2.fromOffset(lo.X, lo.Y)
		box.Size = UDim2.fromOffset(hi.X - lo.X, hi.Y - lo.Y)
		box.Visible = (hi - lo).Magnitude > 6
	end
	if rDrag then
		rDrag.dragging = rDrag.dragging or (UserInputService:GetMouseLocation() - rDrag.screen).Magnitude > 8
		if rDrag.dragging and clock - ghostsAt > 0.1 then -- the preview at 10 Hz, not every frame
			ghostsAt = clock
			local a, b, f = dragLine()
			local points = {}
			for _, g in plan(groups(), a, b, f) do
				slots(g.n, g.files :: number, g.front :: Vector3, f, points, if g.unit then COL else SP, if g.unit then ROW else SP)
			end
			showGhosts(points)
		end
	end
end)
