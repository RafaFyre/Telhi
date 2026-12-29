-- Draws a Revelation's capture points: a flag, a ring and a letter on the mega map, and the front's three points on your screen. Capture.luau
-- on the server keeps them, as attributes on Configurations.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Layout = require(Shared.MegaLayout)
local Orders = require(Shared.Orders)
local Points = require(Shared.Points)
local Ui = require(script.Parent.Ui)

local PointsView = {}

local COLOR = { attack = Config.Flags.ally, defend = Config.Flags.enemy }
local BRIGHT = { attack = Color3.fromRGB(110, 160, 255), defend = Color3.fromRGB(255, 95, 85) } -- to read
local FRONTS = { "LEFT FRONT", "MIDDLE FRONT", "RIGHT FRONT" }
local POLE = 150
local BOLD = Enum.Font.BuilderSansBold

local player = Players.LocalPlayer
local marks = {} -- Configuration -> { folder, flag, ring, letter }

local function other(side: string): string
	return if side == "attack" then "defend" else "attack"
end

local function part(parent: Instance, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material): Part
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Size, p.CFrame, p.Color, p.Material = size, cf, color, material
	p.Parent = parent
	return p
end

local function raise(c: Configuration)
	local at = c:GetAttribute("At")
	local folder = Instance.new("Folder")
	folder.Name = "Point " .. c.Name
	local upright = CFrame.Angles(0, 0, math.pi / 2)
	local pole = part(folder, Vector3.new(POLE, 5, 5), CFrame.new(at + Vector3.new(0, POLE / 2, 0)) * upright, Color3.fromRGB(70, 74, 80), Enum.Material.Concrete)
	pole.Shape = Enum.PartType.Cylinder
	local base = part(folder, Vector3.new(12, 26, 26), CFrame.new(at + Vector3.new(0, 2, 0)) * upright, Color3.fromRGB(46, 50, 56), Enum.Material.Concrete)
	base.Shape, base.CanCollide = Enum.PartType.Cylinder, true
	local flag = part(folder, Vector3.new(56, 32, 1.5), CFrame.new(at + Vector3.new(30, POLE - 20, 0)), COLOR.defend, Enum.Material.Fabric)
	local posts = {} -- round the edge of where you take it: a flat ring would sink into a hill
	for i = 1, 24 do
		local a = i / 24 * 2 * math.pi
		local spot = at + Vector3.new(math.sin(a), 0, math.cos(a)) * Points.RADIUS
		posts[i] = part(folder, Vector3.new(4, 60, 4), CFrame.new(spot), COLOR.defend, Enum.Material.Neon)
	end
	local g = Instance.new("BillboardGui")
	g.Size, g.StudsOffsetWorldSpace = UDim2.fromOffset(120, 54), Vector3.new(0, POLE / 2 + 30, 0)
	g.AlwaysOnTop, g.LightInfluence, g.MaxDistance = true, 0, 9000
	g.Parent = pole
	local letter = Ui.text(g, "", UDim2.fromScale(1, 1), UDim2.fromScale(0, 0), Ui.WHITE)
	letter.TextXAlignment = Enum.TextXAlignment.Center
	folder.Parent = workspace
	marks[c] = { folder = folder, flag = flag, posts = posts, letter = letter }
end

-- The three points of the front you're in, and what's going on at the one you stand at.
local gui = Instance.new("ScreenGui")
gui.Name, gui.ResetOnSpawn, gui.Enabled = "RevelationPoints", false, false
gui.Parent = player:WaitForChild("PlayerGui")
local boxes = {}
for i, name in Points.NAMES do
	local box = Instance.new("Frame")
	box.Size, box.Position = UDim2.new(0, 46, 0, 46), UDim2.new(0.5, (i - 2) * 56 - 23, 0.075, 6)
	box.BorderSizePixel, box.ClipsDescendants = 0, true
	box.Parent = gui
	local fill = Instance.new("Frame") -- how much of it the other side has, from the bottom up
	fill.BorderSizePixel = 0
	fill.Parent = box
	local letter = Ui.text(box, name, UDim2.fromScale(0.8, 0.7), UDim2.fromScale(0.1, 0.15), Ui.WHITE)
	letter.TextXAlignment = Enum.TextXAlignment.Center
	local edge = Instance.new("UIStroke")
	edge.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	edge.Parent = box
	boxes[i] = { box = box, fill = fill, edge = edge }
end
local where = Ui.text(gui, "", UDim2.new(0.5, 0, 0, 20), UDim2.new(0.25, 0, 0.075, 58), Ui.WHITE, BOLD)
local doing = Ui.text(gui, "", UDim2.new(0.5, 0, 0, 24), UDim2.new(0.25, 0, 0.075, 80), Ui.YELLOW, BOLD)
local result = Ui.text(gui, "", UDim2.fromScale(0.8, 0.12), UDim2.fromScale(0.1, 0.36), Ui.YELLOW)
for _, t in { where, doing, result } do
	t.TextXAlignment = Enum.TextXAlignment.Center
end

-- What to say to a hero at a point. mine: his side.
local function word(c: Configuration, mine: string): string
	local name = Points.NAMES[c:GetAttribute("Index")]
	local owner, take = c:GetAttribute("Owner"), c:GetAttribute("Take") or 0
	local ours, theirs = c:GetAttribute(mine) or 0, c:GetAttribute(other(mine)) or 0
	local strength = `strength {ours} against {theirs}`
	if owner == mine then
		return if take > 0 then `{name} is {math.floor(take * 100)}% lost, {strength}` else `{name} is held, {strength}`
	elseif ours > theirs then
		return `Taking {name}: {math.floor(take * 100)}%, {strength}`
	end
	return `{name}: {strength}. Bring more heroes, or a general's order here.`
end

-- Five times a second. state: what the server last said (Revelation.client.luau), or nil outside a Revelation.
function PointsView.step(state: any)
	local map = workspace:FindFirstChild("MegaMap")
	local folder = state and map and map:FindFirstChild("Points")
	for c, m in marks do
		if not folder or c.Parent ~= folder then
			m.folder:Destroy()
			marks[c] = nil
		end
	end
	gui.Enabled = state ~= nil and state.phase ~= "council"
	if not gui.Enabled then
		return
	end
	local over = state.phase == "over"
	result.Text = if not over then "" else `{if state.winner == state.side then "VICTORY" else "DEFEAT"}: {if state.winner == "attack" then "THE CAPITAL HAS FALLEN" else "THE CAPITAL STANDS"}`
	result.TextColor3 = if state.winner == state.side then Ui.YELLOW else Ui.RED
	local root = player.Character and player.Character.PrimaryPart
	local p = if root then root.Position else nil
	local front = if p then Orders.frontAt(p.X) else state.front
	local drawn, at, open = {}, nil, true
	for _, c in if folder then folder:GetChildren() else {} do
		local owner = c:GetAttribute("Owner")
		if not owner then
			continue
		end
		if not marks[c] then
			raise(c)
		end
		local m, take = marks[c], c:GetAttribute("Take")
		local spot = c:GetAttribute("At")
		m.flag.Color = COLOR[owner]
		for i, post in m.posts do -- they change colour one by one as it's taken
			post.Color = COLOR[if i / #m.posts <= take then other(owner) else owner]
		end
		m.letter.Text = Points.NAMES[c:GetAttribute("Index")] .. (if take > 0 then ` {math.floor(take * 100)}%` else "")
		m.letter.TextColor3 = BRIGHT[owner]
		if c:GetAttribute("Front") == front then
			local i = c:GetAttribute("Index")
			local b = boxes[i]
			drawn[i], open = true, c:GetAttribute("Open")
			b.box.BackgroundColor3, b.fill.BackgroundColor3 = COLOR[owner], COLOR[other(owner)]
			b.fill.Position, b.fill.Size = UDim2.fromScale(0, 1 - take), UDim2.fromScale(1, take)
			local here = p ~= nil and math.abs(p.Y - spot.Y) < Points.RADIUS and ((p - spot) * Vector3.new(1, 0, 1)).Magnitude < Points.RADIUS
			b.edge.Color, b.edge.Thickness = if here then Ui.YELLOW else Ui.INK, if here then 3 else 1.5
			at = if here then c else at
		end
	end
	for i, b in boxes do
		b.box.Visible = drawn[i] == true and not over
	end
	local sector = state.live[front]
	where.Text = if over then "" elseif sector > Layout.SECTORS then `{FRONTS[front]}: through to the capital. Press M for another front.`
		elseif not open then `{FRONTS[front]}, sector {sector} of {Layout.SECTORS}: waiting for the other fronts`
		else `{FRONTS[front]}, sector {sector} of {Layout.SECTORS}: {if state.side == "attack" then "take all three" else "don't let them have all three"}`
	local march = map and map:FindFirstChild("March")
	local left, theirs = march and march:GetAttribute(state.side .. "Left"), march and march:GetAttribute(other(state.side) .. "Left")
	if left and theirs and not over then
		local function men(v: Vector3): string
			return `{math.ceil((if front == 1 then v.X elseif front == 2 then v.Y else v.Z) / 1000)}k`
		end
		where.Text ..= `. Soldiers left: {men(left)} of yours, {men(theirs)} of theirs`
	end
	doing.Text = if over or not at then "" elseif not open then "Nothing changes hands here until the other fronts catch up." else word(at, state.side)
end

return PointsView
