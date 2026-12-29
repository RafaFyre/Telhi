-- The main menu's machinery: damaged billboards hung off a steel wire, and a claw that climbs its own wire on two gears,
-- pulls the chosen board off its pole and carries it to the middle, where it grows until the screen is black.
-- Everything is laid out in design pixels, 1080 to the screen's height, and scaled together.
local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local ART = require(script.Parent.MenuArt)

local Rig = {}

local INK = Color3.fromRGB(232, 232, 232)
local LOCKED = Color3.fromRGB(125, 130, 135)
local STEEL = Color3.fromRGB(70, 77, 83)
local FONT = Enum.Font.BuilderSansExtraBold
local WHITE = Color3.new(1, 1, 1)

local TOP, BOTTOM = 82, 1070 -- the title's top edge, and just under the last board
local GIRDER_Y = 200 -- the girder's and the title's middle
local ROPE_X = 114 -- the wire the boards hang from
local BOARD = Vector2.new(408, 100)
local BOARD_X, BOARD_Y, BOARD_GAP = 374, 392, 104 -- the first board's middle, and the drop to the next
local WIRE_X = 880 -- the claw's wire where it reaches for the boards: as far left as it goes
local REPEATS = 15 -- of the picture, down a wire
local LONG = 192 * REPEATS
local WIRE_Y = LONG / 2 - 192 -- a wire's middle: it starts above the stage, which sits lower on small screens
local CLAW, GEAR = .3, .17 -- picture scales
local HEAD = 95 -- from the wire to the claw's middle, drawn in
local LEAD = 226 -- the pointer goes this far left of the wire: just off the tips of the jaws
local KNUCKLE = Vector2.new(96, 84) * CLAW -- tools/ui-parts.js's CLAW.two, on its side
local GEAR_RADIUS = 192 * GEAR -- where the teeth meet the wire
local GEAR_Y = 58 -- each gear above or below the arm
local HOVER, GRIP, HOLD = 90, 140, 40 -- how far the claw reaches: near a board, round its end, and carrying it
local AJAR, READY, OPEN, SHUT = 6, 22, 45, 27 -- its digits' angles: at rest, near a board, wide, and round a board
local CARRY = BOARD_X - (WIRE_X - HEAD - GRIP) -- a held board's middle, from the claw's

local gui: ScreenGui, stage: Frame, scale: UIScale, fade: Frame
local wire, bracket, plate, gearTop, gearBottom, arm, base, digitTop, digitBottom
local width, height, unit = 1920, 1080, 1
local drop = 0 -- how far the stage is lowered to clear Roblox's own buttons
local boards: { any } = {}
local hovered, held = nil :: any, nil :: any
local busy = false -- from a board being clicked until the rig is reset
local sequence: thread? = nil
local pose = { x = WIRE_X, y = BOARD_Y, reach = 0, open = AJAR, zoom = 1, dark = 0 }

local function art(name: string, x: number, y: number, w: number, h: number, z: number, class: string?): any
	local i = Instance.new(class or "ImageLabel") :: any
	i.Name = name
	i.AnchorPoint = Vector2.new(.5, .5)
	i.Position = UDim2.fromOffset(x, y)
	i.Size = UDim2.fromOffset(w, h)
	i.BackgroundTransparency = 1
	i.BorderSizePixel = 0
	i.ZIndex = z
	i.Image = ART[name] or ""
	i.Parent = stage
	return i
end

-- Repeats a picture `count` times, across or down.
local function tiled(i: any, across: number, down: number)
	i.ScaleType = Enum.ScaleType.Tile
	i.TileSize = UDim2.fromScale(1 / across, 1 / down)
	return i
end

local function text(parent: Instance, value: string, size: UDim2, pos: UDim2, color: Color3): TextLabel
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = size
	t.Position = pos
	t.Text = value
	t.TextColor3 = color
	t.Font = FONT
	t.TextScaled = true
	t.Parent = parent
	return t
end

local function white(parent: Instance): Frame
	local f = Instance.new("Frame")
	f.Size = UDim2.fromScale(1, 1)
	f.BackgroundColor3 = WHITE
	f.BackgroundTransparency = 1
	f.BorderSizePixel = 0
	f.ZIndex = 3
	f.Parent = parent
	return f
end

-- A billboard with its lettering. A button's flashes white when pointed at.
local function billboard(name: string, x: number, y: number, w: number, h: number, z: number, class: string?): any
	local b = art(name, x, y, w, h, z, class)
	b.BackgroundColor3 = STEEL
	b.BackgroundTransparency = if ART[name] then 1 else 0
	return b
end
local function flashes(b: any)
	b.AutoButtonColor = false
	local flash = white(b)
	local function go()
		if not busy then
			flash.BackgroundTransparency = .15
			TweenService:Create(flash, TweenInfo.new(.35), { BackgroundTransparency = 1 }):Play()
		end
	end
	b.MouseEnter:Connect(go)
	b.SelectionGained:Connect(go)
end

local function draw()
	local x, y = pose.x, pose.y
	local head = x - HEAD - pose.reach
	wire.Position = UDim2.fromOffset(x, WIRE_Y)
	bracket.Position = UDim2.fromOffset(x, GIRDER_Y)
	plate.Position = UDim2.fromOffset(x - 22, y)
	gearTop.Position = UDim2.fromOffset(x - 12 - GEAR_RADIUS, y - GEAR_Y)
	gearBottom.Position = UDim2.fromOffset(x - 12 - GEAR_RADIUS, y + GEAR_Y)
	-- Both roll up the wire's left side without slipping, so climbing turns both clockwise.
	gearTop.Rotation = -math.deg(y / GEAR_RADIUS)
	gearBottom.Rotation = gearTop.Rotation
	arm.Position = UDim2.fromOffset((x - 12 + head + 8) / 2, y) -- from the wire's near edge, not over it
	arm.Size = UDim2.fromOffset(x - 12 - head - 8, 18)
	base.Position = UDim2.fromOffset(head, y)
	digitTop.Position = UDim2.fromOffset(head - KNUCKLE.X, y - KNUCKLE.Y)
	digitBottom.Position = UDim2.fromOffset(head - KNUCKLE.X, y + KNUCKLE.Y)
	digitTop.Rotation = 90 + pose.open
	digitBottom.Rotation = 90 - pose.open
	fade.BackgroundTransparency = 1 - pose.dark
	if held then
		held.face.Position = UDim2.fromOffset(head + CARRY, y)
		held.zoom.Scale = pose.zoom
	end
end

local function ease(seconds: number, goal: { [string]: number }, direction: Enum.EasingDirection?)
	local from, t = table.clone(pose), 0
	while t < seconds do
		t += RunService.RenderStepped:Wait()
		local a = TweenService:GetValue(math.min(t / seconds, 1), Enum.EasingStyle.Quad, direction or Enum.EasingDirection.InOut)
		for key, value in goal do
			pose[key] = from[key] + (value - from[key]) * a
		end
		draw()
	end
end

local function take(board: any)
	if busy then
		return
	end
	busy, sequence = true, coroutine.running()
	if not GuiService.ReducedMotionEnabled then
		ease(.18 + math.abs(pose.x - WIRE_X) / 3000, { x = WIRE_X, y = board.y, reach = HOVER, open = OPEN })
		ease(.14, { reach = GRIP })
		ease(.1, { open = SHUT })
		held = board
		board.face.ZIndex = 7 -- over the other boards and the title, under the claw
		ease(.25, { reach = HOLD })
		ease(.65, { x = width / 2 - CARRY + HEAD + HOLD, y = (height - drop) / 2 })
		board.face.ZIndex = 20
	end
	ease(.5, { zoom = 1.2 * math.max(width / BOARD.X, (height + drop) / BOARD.Y), dark = 1 }, Enum.EasingDirection.In)
	sequence = nil
	if gui.Enabled then -- else a campaign took the screen on the way
		board.onTaken()
	end
end

-- Puts everything back where it hangs.
function Rig.reset()
	if sequence then
		task.cancel(sequence)
		sequence = nil
	end
	if held then
		held.face.Position = UDim2.fromOffset(BOARD_X, held.y)
		held.face.ZIndex = 5
		held.zoom.Scale = 1
	end
	held, hovered, busy = nil, nil, false
	pose = { x = WIRE_X, y = pose.y, reach = 0, open = AJAR, zoom = 1, dark = 0 }
	draw()
end

function Rig.clear()
	Rig.reset()
	for _, b in boards do
		b.face:Destroy()
	end
	table.clear(boards)
end

-- Hangs the next board down. onTaken runs once the claw has it and the screen is black; the caller resets the rig on the way back.
function Rig.board(title: string, enabled: boolean, highlight: boolean?, onTaken: () -> ()): ImageButton
	local i = #boards + 1
	local y = BOARD_Y + (i - 1) * BOARD_GAP
	local face = billboard("menu-board-" .. (i - 1) % 5 + 1, BOARD_X, y, BOARD.X, BOARD.Y, 5, "ImageButton")
	local zoom = Instance.new("UIScale")
	zoom.Parent = face
	local board = { face = face, zoom = zoom, y = y, onTaken = onTaken }
	boards[i] = board
	face.Selectable = enabled
	text(face, string.upper(title), UDim2.fromScale(.8, .46), UDim2.fromScale(.1, .27), if enabled then INK else LOCKED)
	if not enabled then -- locked until the Tutorial is done
		face.AutoButtonColor = false
		face.ImageColor3 = Color3.fromRGB(115, 115, 115)
		return face
	end
	if highlight then
		text(face, ">", UDim2.fromScale(.12, .5), UDim2.fromScale(.05, .25), WHITE)
		TweenService:Create(white(face), TweenInfo.new(.65, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { BackgroundTransparency = .6 }):Play()
	end
	flashes(face)
	local function enter()
		hovered = board
	end
	local function leave()
		if hovered == board then
			hovered = nil
		end
	end
	face.MouseEnter:Connect(enter)
	face.SelectionGained:Connect(enter)
	face.MouseLeave:Connect(leave)
	face.SelectionLost:Connect(leave)
	face.Activated:Connect(function()
		take(board)
	end)
	return face
end

-- A small loose board in the bottom right corner, `right` from the edge.
function Rig.small(title: string, right: number, onClick: () -> ()): ImageButton
	local b = billboard("billboard-rough-border-rectangle-small", 0, 0, 204, 68, 14, "ImageButton")
	b.Position = UDim2.new(1, -right, 1, -64)
	text(b, title, UDim2.fromScale(.7, .42), UDim2.fromScale(.15, .29), INK)
	flashes(b)
	b.Activated:Connect(function()
		if not busy then
			onClick()
		end
	end)
	return b
end

-- An empty panel over the small boards, as wide as the two of them.
function Rig.panel(): Frame
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(1, 1)
	f.Position = UDim2.new(1, -32, 1, -110)
	f.Size = UDim2.fromOffset(424, 92)
	f.BackgroundTransparency = 1
	f.ZIndex = 14
	f.Parent = stage
	return f
end

-- A big board right of the claw that closes when clicked. Starts hidden.
function Rig.card(value: string): ImageButton
	local c = billboard("menu-title", 0, 0, 480, 186, 15, "ImageButton")
	c.Position = UDim2.new(1, -270, .5, 0)
	c.Visible = false
	text(c, value, UDim2.fromScale(.8, .6), UDim2.fromScale(.1, .2), INK)
	c.Activated:Connect(function()
		c.Visible = false
	end)
	return c
end

local function layout()
	local size = gui.AbsoluteSize
	if size.X < 1 or size.Y < 1 then
		return
	end
	-- Roblox's buttons keep their size in pixels on every screen, so the title starts under them, not at a share of the height.
	local clear = GuiService:GetGuiInset().Y + 10
	unit = math.min(size.Y / 1080, size.X / 1440, (size.Y - clear) / (BOTTOM - TOP))
	drop = math.max(0, clear / unit - TOP)
	width, height = size.X / unit, size.Y / unit - drop
	scale.Scale = unit
	stage.Position = UDim2.fromOffset(0, drop * unit)
	stage.Size = UDim2.fromOffset(width, height)
end

-- Follows the pointer along the girder and up and down the wire, or lines up with the board it's on and reaches for it.
local function follow(dt: number)
	if busy or not gui.Enabled then
		return
	end
	local mouse = UserInputService:GetMouseLocation()
	local x = if hovered then WIRE_X else math.clamp(mouse.X / unit + LEAD, WIRE_X, width - 60)
	local y = if hovered then hovered.y else math.clamp(mouse.Y / unit - drop, 350, height - 100)
	local a = 1 - math.exp(-12 * dt)
	pose.x += (x - pose.x) * a
	pose.y += (y - pose.y) * a
	pose.reach += ((if hovered then HOVER else 0) - pose.reach) * a
	pose.open += ((if hovered then READY else AJAR) - pose.open) * a
	draw()
end

function Rig.build(parent: ScreenGui)
	gui = parent
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	local black = Instance.new("Frame")
	black.Size = UDim2.fromScale(1, 1)
	black.BackgroundColor3 = Color3.new(0, 0, 0)
	black.BorderSizePixel = 0
	black.Parent = gui
	stage = Instance.new("Frame")
	stage.BackgroundTransparency = 1
	stage.ZIndex = 2
	scale = Instance.new("UIScale")
	scale.Parent = stage
	stage.Parent = gui
	fade = black:Clone()
	fade.ZIndex = 3
	fade.BackgroundTransparency = 1
	fade.Parent = gui

	tiled(art("girder", 2560, GIRDER_Y, 2560 * 2, 88, 1), 20, 1)
	for _, y in { 118, 282 } do -- the short pair on the left, screwed to the title
		tiled(art("girder", 32, y, 128, 44, 1), 1, 1)
		art("screw-phillips", 82, y, 34, 34, 7)
	end
	tiled(art("steel-cable-very-thick", ROPE_X, WIRE_Y, 64, LONG, 2), 1, REPEATS)
	for i = 0, 6 do
		art("pole", 150, BOARD_Y + i * BOARD_GAP, 100, 20, 3)
		art("screw-phillips", ROPE_X, BOARD_Y + i * BOARD_GAP, 42, 42, 4)
	end
	local title = billboard("menu-title", 368, GIRDER_Y, 608, 236, 6)
	text(title, "T E L H I", UDim2.fromScale(.8, .42), UDim2.fromScale(.1, .13), INK)
	local bar = Instance.new("Frame")
	bar.Position = UDim2.fromScale(.12, .59)
	bar.Size = UDim2.fromScale(.76, .025)
	bar.BackgroundColor3 = INK
	bar.BorderSizePixel = 0
	bar.Parent = title
	text(title, "EMPIRES BIG & SMALL", UDim2.fromScale(.76, .16), UDim2.fromScale(.12, .68), INK)

	plate = art("billboard-square-small", 0, 0, 68, 170, 8)
	wire = tiled(art("steel-cable-thick", 0, 0, 32, LONG, 9), 1, REPEATS)
	digitTop = art("claw-2-digit-left", 0, 0, 256 * CLAW, 564 * CLAW, 10)
	digitBottom = art("claw-2-digit-right", 0, 0, 256 * CLAW, 564 * CLAW, 10)
	base = art("claw-2-base-short", 0, 0, 288 * CLAW, 288 * CLAW, 11)
	base.Rotation = 90
	arm = art("pole", 0, 0, 0, 0, 12)
	gearTop = art("gear-heavy-small", 0, 0, 428 * GEAR, 428 * GEAR, 13)
	gearBottom = art("gear-heavy-small", 0, 0, 428 * GEAR, 428 * GEAR, 13)
	bracket = art("billboard-square-small", 0, 0, 72, 104, 14)

	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	layout()
	draw()
	RunService.RenderStepped:Connect(follow)
end

return Rig
