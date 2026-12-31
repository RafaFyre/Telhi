-- Draws Revelation's war council: the map overview (also laid on the war room's table) and the council screen with its cards, roles
-- and timer. `state` is what server/Revelation.luau tells a player; Revelation.client.luau opens and updates these.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Council = require(ReplicatedStorage.Shared.Council)
local Layout = require(ReplicatedStorage.Shared.MegaLayout)
local Points = require(ReplicatedStorage.Shared.Points)
local Ui = require(script.Parent.Ui)

local WarRoom = {}

local BOLD = Enum.Font.BuilderSansBold
local FRONTS = { "LEFT", "MIDDLE", "RIGHT" }
local BLUE, RED = Config.Flags.ally:Lerp(Color3.new(1, 1, 1), 0.35), Config.Flags.enemy:Lerp(Color3.new(1, 1, 1), 0.2) -- attackers, defenders
local GROUND = { taken = Color3.fromRGB(62, 78, 104), live = Color3.fromRGB(112, 114, 112), later = Color3.fromRGB(54, 56, 58) }
local HILL = Color3.fromRGB(136, 138, 134)
local FORT = { light = 0.012, medium = 0.02, large = 0.03, huge = 0.05 } -- as shares of the map's width: to scale they'd be specks

local function box(parent: Instance, x: number, y: number, w: number, h: number, color: Color3, clear: number?): Frame
	local f = Instance.new("Frame")
	f.Position, f.Size = UDim2.fromScale(x, y), UDim2.fromScale(w, h)
	f.BackgroundColor3, f.BackgroundTransparency = color, clear or 0
	f.BorderSizePixel = 0
	f.Parent = parent
	return f
end
local function text(parent: Instance, value: string, x: number, y: number, w: number, h: number, color: Color3, font: Enum.Font?, centred: boolean?): TextLabel
	local t = Ui.text(parent, value, UDim2.fromScale(w, h), UDim2.fromScale(x, y), color, font)
	if centred then
		t.TextXAlignment = Enum.TextXAlignment.Center
	end
	return t
end
local function rim(f: GuiObject, color: Color3, thickness: number): UIStroke
	local s = Instance.new("UIStroke")
	s.Color, s.Thickness = color, thickness
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = f
	return s
end

-- The whole mega map, capital on top, filling `parent`. pick: called with the front (1 to 3) clicked. Returns its update(state).
function WarRoom.map(parent: GuiObject, seed: number, pick: ((number) -> ())?): (any) -> ()
	local layout = Layout.new(seed)
	local W, D = Layout.WIDTH, Layout.DEPTH
	local function at(x: number, z: number): (number, number)
		return x / W + 0.5, z / D + 0.5
	end
	local function mark(x: number, z: number, w: number, h: number, color: Color3): Frame
		local u, v = at(x, z)
		return box(parent, u - w / 2, v - h / 2, w, h, color)
	end
	local tiles = {}
	for front = 1, Layout.FRONTS do
		tiles[front] = {}
		for sector = 1, Layout.SECTORS do
			local x, z = Layout.middle(front, sector)
			tiles[front][sector] = mark(x, z, 1 / Layout.FRONTS - 0.002, 1 / Layout.SECTORS - 0.002, GROUND.later)
		end
	end
	for _, h in layout.hills do
		local r = math.sqrt(Layout.HILL_R ^ 2 - (Layout.HILL_R - h.h) ^ 2)
		local f = mark(h.x, h.z, 2 * r / W, 2 * r / D, HILL)
		f.BackgroundTransparency = 0.72
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = f
	end
	for _, f in layout.forts do
		local s = FORT[f.kind]
		rim(mark(f.x, f.z, s, s * W / D, RED), Ui.INK, 1)
	end
	local hulls = {}
	for i in Layout.posts({ 1, 1, 1 }) do
		local hull = mark(0, 0, 0, 0, Ui.DARK)
		rim(hull, if i <= 5 then BLUE else RED, 2)
		hulls[i] = hull
	end
	local signs, troops = {}, {}
	for front = 1, Layout.FRONTS do
		local x = (front - 1) / Layout.FRONTS
		troops[front] = text(parent, "", x + 0.02, 0, 1 / Layout.FRONTS - 0.04, 0.055, Ui.WHITE, nil, true)
		local sign = Instance.new(if pick then "TextButton" else "Frame") :: any
		sign.Position, sign.Size = UDim2.fromScale(x + 0.004, 0.005), UDim2.fromScale(1 / Layout.FRONTS - 0.008, 0.99)
		sign.BackgroundTransparency = 1
		if pick then
			sign.Text = ""
			sign.Activated:Connect(function()
				pick(front)
			end)
		end
		box(sign, 0, 0, 1, 0.055, Ui.INK, 0.35)
		local edge = rim(sign, Ui.YELLOW, 3)
		sign.Parent = parent
		signs[front] = { edge = edge, name = text(sign, "", 0.04, 0.01, 0.92, 0.04, Ui.WHITE, BOLD, true) }
	end
	local flags = {} -- the capture points of each front's live sector, in the colour of who has them (Capture.luau)
	for front = 1, Layout.FRONTS do
		flags[front] = {}
		for i, name in Points.NAMES do
			local f = mark(0, 0, 0.022, 0.022 * W / D, RED)
			rim(f, Ui.INK, 1)
			text(f, name, 0.1, 0.05, 0.8, 0.9, Ui.WHITE, BOLD, true)
			flags[front][i] = f
		end
	end
	return function(state)
		local map = workspace:FindFirstChild("MegaMap")
		local held = map and map:FindFirstChild("Points")
		for front, live in state.live do
			local spots = if live <= Layout.SECTORS then Layout.points(layout, front, live) else {}
			for i, f in flags[front] do
				f.Visible = spots[i] ~= nil
				if spots[i] then
					local u, v = at(spots[i].X, spots[i].Z)
					f.Position = UDim2.fromScale(u - 0.011 + (i - 2) * 0.026, v + 0.034) -- wider apart than they are, and under the troops' number
					local c = held and held:FindFirstChild(front .. Points.NAMES[i])
					f.BackgroundColor3 = if c and c:GetAttribute("Owner") == "attack" then BLUE else RED
				end
			end
			for sector, tile in tiles[front] do
				tile.BackgroundColor3 = if sector < live then GROUND.taken elseif sector == live then GROUND.live else GROUND.later
			end
			local mine = state.role == "ground" and state.front == front
			signs[front].edge.Enabled = mine
			signs[front].name.TextColor3 = if mine then Ui.YELLOW else Ui.WHITE
			signs[front].name.Text = `{FRONTS[front]} FRONT  {state.fronts[front]} HEROES`
			local card = state.chosen and Council.CARDS[state.chosen]
			local _, z = Layout.middle(front, math.min(live, Layout.SECTORS))
			local _, v = at(0, z)
			troops[front].Position = UDim2.fromScale((front - 1) / Layout.FRONTS + 0.02, v - 0.0275)
			troops[front].Text = if card then `{card.split[front]},000` else ""
		end
		for i, p in Layout.posts(state.live) do
			local u, v = at(p.X, p.Z)
			local w, d = 2 * Layout.HULL.radius, Layout.HULL.length
			if p.Y == Layout.HULL.radius then -- landed ones lie across
				w, d = d, w
			end
			hulls[i].Size = UDim2.fromScale(w / W, d / D)
			hulls[i].Position = UDim2.fromScale(u - w / W / 2, v - d / D / 2)
		end
	end
end

-- What the council is waiting for, in a line.
function WarRoom.word(state): string
	if state.phase == "assault" then
		return if state.side == "attack" then "Take A, B and C on a front to break its sector. A new role or front counts from your next respawn." else "Don't let them hold A, B and C on any front. A new role or front counts from your next respawn."
	elseif state.voting then
		return if state.vote then "Your vote is in. You can change it until time runs out." else "Vote for a card. The most votes wins, and the general breaks a tie."
	end
	local left = 0
	for _, gone in state.out do
		left += if gone then 0 else 1
	end
	left -= Council.KEEP
	return if state.isGeneral then `You are the Supreme General. Discard {left} more {if left == 1 then "card" else "cards"}.`
		else `{state.general or "The general"} is discarding cards: {left} to go, then you vote.`
end

-- What the ready button says, and its colour. Once both sides are all ready the assault starts.
function WarRoom.ready(state): (string, Color3)
	return `{if state.isReady then "READY" else "READY UP"}  {state.ready}/{state.players}`, if state.isReady then Ui.YELLOW else Ui.GREEN
end

-- One card: its split as bars, the reserve under them.
local function drawCard(b: GuiObject, card, color: Color3, note: string): TextLabel
	text(b, string.upper(card.name), 0.06, 0.05, 0.88, 0.11, Ui.WHITE, nil, true)
	for front = 1, 3 do
		local x = 0.08 + (front - 1) * 0.29
		local h = card.split[front] / 700 * 0.4
		box(b, x, 0.29, 0.26, 0.4, Ui.INK, 0.45)
		box(b, x, 0.69 - h, 0.26, h, color)
		text(b, card.split[front] .. "k", x, 0.195, 0.26, 0.085, Ui.WHITE, BOLD, true)
	end
	text(b, `Reserve {Council.reserve(card)}k`, 0.06, 0.72, 0.88, 0.085, Ui.DIM, BOLD, true)
	return text(b, note, 0.06, 0.83, 0.88, 0.1, Ui.YELLOW, nil, true)
end

-- The council screen. send(action, value) goes to the server; buttons: { hero, warband, ready, walk, leave }, what each does.
-- Returns its update(state) and the clock's label, which the caller keeps ticking.
function WarRoom.screen(gui: ScreenGui, first: any, send: (string, any) -> (), buttons: { [string]: () -> () }): ((any) -> (), TextLabel, Frame)
	local bg = Ui.sheet(gui)
	bg.Active = true
	Ui.button(bg, "< LEAVE", UDim2.fromScale(0.12, 0.07), UDim2.fromScale(0.03, 0.03), Ui.YELLOW, buttons.leave)
	local title = Ui.sign(bg, "", UDim2.fromScale(0.38, 0.08), UDim2.fromScale(0.31, 0.025))
	local clock = Ui.sign(bg, "", UDim2.fromScale(0.13, 0.1), UDim2.fromScale(0.81, 0.015)) -- clear of the settings gear
	local word = text(bg, "", 0.485, 0.122, 0.485, 0.034, Ui.WHITE, BOLD)
	local general = text(bg, "", 0.03, 0.122, 0.44, 0.034, Ui.YELLOW, BOLD)

	-- the map, 60 by 52
	local left = Ui.plate(bg, UDim2.fromScale(0.44, 0.8), UDim2.fromScale(0.03, 0.17), false)
	local sheet = box(left, 0.5, 0.075, 0.96, 0.86, Ui.INK)
	sheet.AnchorPoint = Vector2.new(0.5, 0)
	local shape = Instance.new("UIAspectRatioConstraint")
	shape.AspectRatio = Layout.WIDTH / Layout.DEPTH
	shape.Parent = sheet
	text(left, "CAPITAL", 0.3, 0.02, 0.4, 0.045, RED, nil, true)
	local pickHint = text(left, "", 0.04, 0.945, 0.92, 0.036, Ui.DIM, BOLD, true)
	local drawMap = WarRoom.map(sheet, first.seed, function(front)
		send("front", front)
	end)

	local right = Ui.plate(bg, UDim2.fromScale(0.485, 0.37), UDim2.fromScale(0.485, 0.17), false)
	local heading = text(right, "", 0.03, 0.03, 0.94, 0.075, Ui.GREEN)
	local cards, laid = {}, nil -- card -> { b, note }; which ones are on the table
	local holder: Frame? = nil
	local function drawCards(state)
		local show = {}
		if state.phase == "assault" then
			show = { state.chosen, state.theirs }
		else
			for i in Council.CARDS do
				if not (state.voting and state.out[i]) then
					table.insert(show, i)
				end
			end
		end
		local key = state.phase .. table.concat(show, ",")
		if key ~= laid then -- else only what's written on them changes, so a press isn't lost under your finger
			laid = key
			if holder then
				holder:Destroy()
			end
			table.clear(cards)
			holder = box(right, 0.02, 0.13, 0.96, 0.84, Ui.INK, 1)
			local across, down = if #show > Council.KEEP then 6 else 3, if state.phase == "assault" then 1 else 2
			for n, i in show do
				local x, y = (n - 1) % across / across, (n - 1) // across / down
				local b = Ui.plate(holder, UDim2.fromScale(1 / across - 0.012, 1 / down - 0.02), UDim2.fromScale(x + 0.006, y + 0.01), state.phase ~= "assault", 0.3) :: any
				local note = drawCard(b, Council.CARDS[i], if (state.side == "attack") == (state.phase ~= "assault" or n == 1) then BLUE else RED, if state.phase ~= "assault" then "" elseif n == 1 then "YOURS" else "THEIRS")
				if state.phase ~= "assault" then
					cards[i] = { b = b, note = note }
					b.Activated:Connect(function()
						send(if state.voting then "vote" else "discard", i)
					end)
				end
			end
		end
		heading.Text = if state.phase == "assault" then "THIS ASSAULT, IN THOUSANDS OF SOLDIERS" elseif state.voting then "VOTE" else "TACTIC CARDS"
		for i, c in cards do
			local gone, mine = state.out[i], state.vote == i
			c.b.BackgroundColor3 = if gone then Ui.INK else Ui.STEEL
			c.b.AutoButtonColor = state.voting or (state.isGeneral and not gone)
			local edge = c.b:FindFirstChild("Rim") :: UIStroke
			edge.Color, edge.Thickness = if mine then Ui.YELLOW else Ui.INK, if mine then 3 else 1.5
			c.note.TextColor3 = if gone then Ui.RED else Ui.YELLOW
			c.note.Text = if gone then "DISCARDED" elseif state.voting then `{state.votes[i]} {if state.votes[i] == 1 then "VOTE" else "VOTES"}` elseif state.isGeneral then "DISCARD" else ""
		end
	end

	-- The wing generals' seats: press an empty one to take it, your own to give it up; the Supreme General presses a taken one to put someone
	-- else in it, from a list laid over the cards.
	local wings = Ui.plate(bg, UDim2.fromScale(0.485, 0.125), UDim2.fromScale(0.485, 0.55), false)
	local wingNote = text(wings, "", 0.03, 0.07, 0.94, 0.24, Ui.GREEN)
	local now, list = first, nil -- the last state; the list while it's open, { frame, front, key }
	local function shutList()
		if list then
			list.frame:Destroy()
			list = nil
		end
	end
	local function openList(front: number)
		shutList()
		local frame = Ui.plate(bg, right.Size, right.Position, false)
		frame.Active, frame.ZIndex = true, 5
		text(frame, `NEW {string.upper(Council.WINGS[front])}`, 0.03, 0.03, 0.7, 0.09, Ui.GREEN)
		Ui.button(frame, "CANCEL", UDim2.fromScale(0.2, 0.11), UDim2.fromScale(0.77, 0.025), Ui.YELLOW, shutList)
		for n, mate in now.mates or {} do
			local x, y = (n - 1) % 4, (n - 1) // 4
			if mate.name ~= now.wings[front] and y < 8 then
				Ui.button(frame, string.upper(mate.name), UDim2.fromScale(0.23, 0.095), UDim2.fromScale(0.03 + x * 0.24, 0.16 + y * 0.103), Ui.WHITE, function()
					shutList()
					send("replace", { front = front, id = mate.id })
				end)
			end
		end
		list = { frame = frame }
	end
	local seats = {}
	for front = 1, 3 do
		seats[front] = Ui.button(wings, "", UDim2.fromScale(0.31, 0.55), UDim2.fromScale(0.025 + (front - 1) * 0.32, 0.36), Ui.WHITE, function()
			if not now.isGeneral then
				send("wing", front)
			elseif now.wings[front] ~= "" and now.swaps > 0 then
				openList(front)
			end
		end)
	end
	local function drawWings(state)
		now = state
		if list and not (state.isGeneral and state.swaps > 0) then
			shutList()
		end
		wingNote.Text = if state.isGeneral then `YOUR WING GENERALS. Press one to replace them: {state.swaps} left.`
			elseif state.wing then "WING GENERAL. In the assault press V and place your orders." else "WING GENERALS. First come, first served."
		for front, seat in seats do
			local label = seat:FindFirstChild("Label") :: TextLabel
			local name = state.wings[front]
			label.Text = `{({ "LEFT", "CENTRE", "RIGHT" })[front]}: {if name ~= "" then string.upper(name) elseif state.isGeneral then "OPEN" else "VOLUNTEER"}`
			label.TextColor3 = if state.wing == front then Ui.YELLOW elseif name == "" and not state.isGeneral then Ui.GREEN else Ui.WHITE
		end
	end

	local lower = Ui.plate(bg, UDim2.fromScale(0.485, 0.19), UDim2.fromScale(0.485, 0.685), false)
	text(lower, "YOUR ROLE", 0.03, 0.05, 0.3, 0.13, Ui.GREEN)
	local job = text(lower, "", 0.03, 0.84, 0.94, 0.11, Ui.WHITE, BOLD)
	local roles = {}
	for n, r in Council.ROLES do
		local x, y = (n - 1) % 3, (n - 1) // 3
		roles[r.id] = Ui.button(lower, "", UDim2.fromScale(0.31, 0.29), UDim2.fromScale(0.025 + x * 0.32, 0.21 + y * 0.31), Ui.WHITE, function()
			send("role", r.id)
		end)
	end
	local council = {}
	for n, k in { { "hero", "HERO AND WEAPONS" }, { "warband", "CREEPS" }, { "ready", "" }, { "walk", "WALK THE ROOM" } } do
		council[n] = Ui.button(bg, k[2], UDim2.fromScale(0.1175, 0.075), UDim2.fromScale(0.485 + (n - 1) * 0.1225, 0.892), Ui.GREEN, buttons[k[1]])
	end

	return function(state)
		title:FindFirstChild("Label").Text = `{if state.phase == "council" then "WAR COUNCIL" else "ASSAULT"} {state.assault} OF {Council.ASSAULTS}`
		general.Text = `YOU {if state.side == "attack" then "ATTACK" else "DEFEND"}.  SUPREME GENERAL: {string.upper(state.general or "NONE")}`
		general.TextColor3 = if state.side == "attack" then BLUE else RED
		word.Text = WarRoom.word(state)
		local role = Council.roleById[state.role]
		pickHint.Text = if role.aboard then "Your role starts aboard a hiveliner" else "Click the front to fight on.  Squares: forts.  Bars: hiveliners."
		drawMap(state)
		drawCards(state)
		drawWings(state)
		for id, b in roles do
			local label = b:FindFirstChild("Label") :: TextLabel
			label.Text = `{string.upper(Council.roleById[id].name)}  {state.roles[id]}`
			label.TextColor3 = if id == state.role then Ui.YELLOW else Ui.DIM
		end
		job.Text = role.job .. (if role.aboard then " No craft to fly yet: you start aboard, on foot." else "")
		-- equipment can't change once the assault is on
		for n = 1, 3 do
			council[n].Visible = state.phase == "council"
		end
		local ready = council[3]:FindFirstChild("Label") :: TextLabel
		ready.Text, ready.TextColor3 = WarRoom.ready(state)
		council[4]:FindFirstChild("Label").Text = if state.phase == "council" then "WALK THE ROOM" else "BACK TO BATTLE"
	end, clock:FindFirstChild("Label") :: TextLabel, sheet
end

return WarRoom
