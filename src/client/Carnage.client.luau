-- Carnage's capture bar across the top (both scores, the time, the five flags), the flags on their poles and the letters over them. The server's Carnage.luau keeps it all as
-- attributes on workspace.CarnagePoints, which is there only while a battle runs.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Config = require(ReplicatedStorage.Shared.Config)
local Factions = require(ReplicatedStorage.Shared.Factions)
local WarFlag = require(ReplicatedStorage.Shared.WarFlag)
local Flag = require(script.Parent.Flag)
local Ui = require(script.Parent.Ui)

local player = Players.LocalPlayer
local OURS, THEIRS = Color3.fromRGB(70, 125, 245), Color3.fromRGB(215, 60, 50)
local WIN = Config.Carnage.win
local CENTER = Enum.TextXAlignment.Center

local gui = Instance.new("ScreenGui")
gui.Name, gui.ResetOnSpawn, gui.IgnoreGuiInset, gui.DisplayOrder, gui.Enabled = "CarnageHud", false, true, 45, false
gui.Parent = player:WaitForChild("PlayerGui")

local function box(parent: Instance, size: UDim2, pos: UDim2, color: Color3): Frame
	local f = Instance.new("Frame")
	f.Size, f.Position, f.BackgroundColor3, f.BorderSizePixel = size, pos, color, 0
	f.Parent = parent
	return f
end

local bar = box(gui, UDim2.new(0.44, 0, 0, 26), UDim2.fromScale(0.28, 0.025), Ui.INK)
local edge = Instance.new("UIStroke")
edge.Color = Ui.STEEL
edge.Parent = bar
-- Each side's score fills its half, from its end in to the clock.
local halves = {}
for i, color in { OURS, THEIRS } do
	local half = box(bar, UDim2.new(0.5, -40, 1, 0), if i == 1 then UDim2.new() else UDim2.new(0.5, 40, 0, 0), Ui.DARK)
	local fill = box(half, UDim2.fromScale(0, 1), UDim2.fromScale(i - 1, 0), color)
	fill.AnchorPoint = Vector2.new(i - 1, 0)
	local score = Ui.text(half, "0", UDim2.new(1, -16, 0.8, 0), UDim2.new(0, 8, 0.1, 0), Ui.WHITE)
	score.TextXAlignment = if i == 1 then Enum.TextXAlignment.Left else Enum.TextXAlignment.Right
	halves[i] = { fill = fill, score = score }
end
local clock = Ui.text(bar, "", UDim2.new(0, 72, 0.9, 0), UDim2.new(0.5, -36, 0.05, 0), Ui.WHITE)
clock.TextXAlignment = CENTER

local squares = {} -- one a flag: its letter over how much of it a side has, from the bottom up
for i = 1, #Config.Carnage.points do
	local square = box(bar, UDim2.fromOffset(34, 34), UDim2.new(0.5, (i - (#Config.Carnage.points + 1) / 2) * 42 - 17, 1, 8), Ui.DARK)
	local rim = Instance.new("UIStroke")
	rim.Thickness = 2
	rim.Parent = square
	local fill = box(square, UDim2.fromScale(1, 0), UDim2.fromScale(0, 1), OURS)
	fill.AnchorPoint = Vector2.new(0, 1)
	local letter = Ui.text(square, string.char(64 + i), UDim2.fromScale(0.8, 0.8), UDim2.fromScale(0.1, 0.1), Ui.WHITE)
	letter.TextXAlignment = CENTER
	squares[i] = { rim = rim, fill = fill }
end

local function colorOf(flag: BasePart): Color3
	return if flag.Color == Config.Flags.ally then OURS elseif flag.Color == Config.Flags.enemy then THEIRS else Ui.WHITE
end

local function letterOver(flag: BasePart, letter: string): TextLabel
	local g = Instance.new("BillboardGui")
	g.Name = "Letter"
	g.Size, g.StudsOffsetWorldSpace = UDim2.fromOffset(44, 44), Vector3.new(0, 44, 0)
	g.AlwaysOnTop, g.LightInfluence, g.MaxDistance = true, 0, math.huge
	g.Parent = flag
	local t = Ui.text(g, letter, UDim2.fromScale(1, 1), UDim2.fromScale(0, 0), Ui.WHITE)
	t.Name, t.TextXAlignment = "Label", CENTER
	return t
end

-- The flags: each side's war flag, up its pole as far as it holds the point. The holder's comes down as it's taken, then the taker's goes up.
local CLOTH = 48 -- studs from the top of the cloth to its foot
local LOW = 60 -- studs the top of the cloth stops short of the pole's foot
local PACE = 0.5 -- of the flapping of a flag that's carried: it's far bigger
local CATCH = 1.5 -- how fast it follows Hold, which the server moves once a second

local poles = {} -- the server's marker -> { shown (Hold, smoothed), flags = { [1] ours, [-1] theirs, made when first flown } }

local function hoist(pole: BasePart, side: number)
	local id = ReplicatedStorage:GetAttribute(if side == 1 then "BattleFaction" else "BattleEnemy")
	local m, own = WarFlag.build(id, if side == 1 then Config.Flags.ally else Config.Flags.enemy)
	local shaft = m.PrimaryPart :: BasePart
	m:ScaleTo(CLOTH / (m:FindFirstChild("Banner") :: BasePart).Size.Y)
	m:PivotTo(CFrame.new(pole.Position + Vector3.yAxis * (pole.Size.Y - shaft.Size.X) / 2) * CFrame.Angles(0, 0, math.pi / 2))
	local flag = assert(Flag.new(m, CFrame.identity))
	for _, p in m:GetChildren() do
		if p.Name == "Pole" then
			p:Destroy() -- it flies from the server's
		end
	end
	if not own then -- shortcut: the faction's symbol stands in for its emblem, until it has a flag of its own
		for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
			local g = Instance.new("SurfaceGui")
			g.Face, g.SizingMode, g.PixelsPerStud, g.LightInfluence, g.MaxDistance = face, Enum.SurfaceGuiSizingMode.PixelsPerStud, 8, 1, math.huge
			Ui.text(g, Factions.byId[id].symbol, UDim2.fromScale(0.9, 0.9), UDim2.fromScale(0.05, 0.05), Ui.WHITE).TextXAlignment = CENTER
			g.Parent = flag.on
		end
	end
	return { model = m, flag = flag }
end

local parts, frames = {}, {}
RunService.PreRender:Connect(function(dt)
	local now = os.clock() * PACE
	for marker, p in poles do
		local pole = marker:FindFirstChild("Pole") :: BasePart?
		if not pole then
			continue
		end
		p.shown += ((marker:GetAttribute("Hold") or 0) - p.shown) * math.min(1, dt * CATCH)
		local up = math.abs(p.shown)
		local flying = if up < 0.01 then 0 else math.sign(p.shown) -- nobody's: a bare pole
		if flying ~= 0 and not p.flags[flying] then
			p.flags[flying] = hoist(pole, flying)
		end
		for side, f in p.flags do
			f.model.Parent = if side == flying then workspace else nil
		end
		if flying ~= 0 then
			Flag.pose(p.flags[flying].flag, CFrame.new(0, -(1 - up) * (pole.Size.Y - LOW), 0), now, pole.Position.X, parts, frames)
		end
	end
	if #parts > 0 then
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
		table.clear(parts)
		table.clear(frames)
	end
end)

while true do
	task.wait(0.2)
	local folder = workspace:FindFirstChild("CarnagePoints")
	for marker, p in poles do
		if marker.Parent ~= folder or not folder then
			for _, f in p.flags do
				f.model:Destroy()
			end
			poles[marker] = nil
		end
	end
	for _, marker in if folder then folder:GetChildren() else {} do
		poles[marker] = poles[marker] or { shown = marker:GetAttribute("Hold") or 0, flags = {} }
	end
	local mode = player:GetAttribute("Mode")
	gui.Enabled = folder ~= nil and mode ~= nil and mode ~= "ProvingGrounds" and mode ~= "Revelation" and not player:GetAttribute("MapOpen")
	if not folder then
		continue
	end
	for i, name in { "Ours", "Theirs" } do
		local score = folder:GetAttribute(name) or 0
		halves[i].fill.Size = UDim2.fromScale(math.min(1, score / WIN), 1)
		halves[i].score.Text = `{score // 1} / {WIN}`
	end
	local left = math.clamp(math.ceil((folder:GetAttribute("Ends") or 0) - workspace:GetServerTimeNow()), 0, Config.Carnage.maxTime)
	clock.Text = string.format("%d:%02d", left // 60, left % 60)
	for _, flag in folder:GetChildren() do
		local letter, hold = flag:GetAttribute("Letter"), flag:GetAttribute("Hold")
		local square = letter and hold and squares[string.byte(letter) - 64]
		if not square then
			continue -- a side's own outpost: nobody takes it
		end
		local over = flag:FindFirstChild("Letter")
		local label = if over then over:FindFirstChild("Label") else letterOver(flag, letter)
		label.TextColor3 = colorOf(flag)
		square.rim.Color = colorOf(flag)
		square.fill.Size = UDim2.fromScale(1, math.abs(hold))
		square.fill.BackgroundColor3 = if hold > 0 then OURS else THEIRS
	end
end
