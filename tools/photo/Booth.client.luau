-- The photo scene (tools/photo.mjs): poses every unit on List with the game's own BugAnim, keeps a statue of each of its eight
-- frames, then shows them from four sides, for both teams, on black and on white, over and over, for photo.mjs to capture.
local ContentProvider = game:GetService("ContentProvider")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Units = require(Shared.Units)
local Layout = require(script.Parent.Layout)
local LIST: { string } = require(script.Parent.List)

local PITCH = math.rad(30) -- how far down the camera looks, as at the old frames (tools/render-frames.py)
local YAWS = { math.pi, -math.pi / 2, 0, math.pi / 2 } -- the camera's, to see the front, left, back and right of a bug facing -Z
local FAR = 200 -- studs to the bugs: flat as a drawing, but near enough for their full meshes (under 250)
local HOLD = 0.45 -- seconds a page stays up
local REST, STRIKE, WALK, DONE = 2, 2, 6, 9.5 -- seconds in: stands ready, strikes, walks at full speed, finished

local gui = Instance.new("ScreenGui")
gui.IgnoreGuiInset = true
gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
local note = Instance.new("TextLabel")
note.Size = UDim2.fromScale(1, 1)
note.BackgroundColor3, note.TextColor3, note.TextSize = Color3.new(0.1, 0.1, 0.1), Color3.new(1, 1, 1), 28
note.Text = "Posing the bugs. Keep this window in front."
note.Parent = gui
task.spawn(function()
	while not pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, false)
		StarterGui:SetCore("TopbarEnabled", false)
	end) do
		task.wait(0.2)
	end
end)

local cam = workspace.CurrentCamera
cam.CameraType = Enum.CameraType.Scriptable

type Pose = { { cf: CFrame, size: Vector3, clear: number } }
local posing = {}
for i, name in LIST do
	local u = Units.byName[name] or (if name == "Ant General" then Config.Generals.ant else nil)
	assert(u, "no such unit: " .. name)
	local m = Units.build(u)
	local body = m.Body :: BasePart
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") and p ~= body then -- as BugView's rigs
			p.Anchored, p.CanCollide, p.Massless = false, false, true
			local w = Instance.new("Weld")
			w.Part0, w.Part1, w.C0 = body, p, body.CFrame:ToObjectSpace(p.CFrame)
			w.Parent = p
		end
	end
	body.Anchored = true
	local home = CFrame.new((i - (#LIST + 1) / 2) * 30, body.Position.Y, 0) * body.CFrame.Rotation
	m:PivotTo(home * body.CFrame:Inverse() * m:GetPivot()) -- all of it: welds don't carry the rest along till it's in the workspace, and BugAnim measures it as it comes in
	body:SetAttribute("Aloft", u.traits ~= nil and u.traits.soars == true) -- a dragonfly beats its wings
	m.Parent = workspace.Bugs
	table.insert(posing, { unit = u, model = m, body = body, parts = {} :: { BasePart }, at = home, strikes = {} :: { Pose }, walk = {} :: { { t: number, pose: Pose } } })
end
cam.FieldOfView = 70
cam.CFrame = CFrame.lookAt(Vector3.new(0, 60, -150 - #LIST * 20), Vector3.new(0, 0, -30)) -- (BugAnim only poses what's in view, and they walk towards it)

local function poseOf(b): Pose
	local pose = {}
	for i, p in b.parts do
		pose[i] = { cf = b.at:ToObjectSpace(p.CFrame), size = p.Size, clear = p.Transparency }
	end
	return pose
end

-- BugAnim poses in PreRender; what it made is read after it, and the bug put where the next frame has it.
local from, posedAt = os.clock(), os.clock()
local posed, struck = 0, false
local before = RunService.PreRender:Connect(function()
	posedAt = os.clock()
end)
while posedAt - from < DONE do
	local dt = RunService.PostSimulation:Wait()
	local t = posedAt - from
	for _, b in posing do
		if #b.parts == 0 and t >= 1 then -- (by now BugAnim has added its own: eyelids)
			for _, p in b.model:GetDescendants() do
				if p:IsA("BasePart") then
					table.insert(b.parts, p)
					p:SetAttribute("Shot", #b.parts)
				end
			end
		end
		local times = if b.unit.ranged then { 0, 0.15, Config.AttackWindup + 0.03, 0.35 } else { 0, 0.6, 1, 1.25 }
		local n = #b.strikes + 1
		if times[n] and t >= STRIKE + times[n] and (n == 1 or struck) then
			b.strikes[n] = poseOf(b)
		end
		if t >= WALK then
			table.insert(b.walk, { t = t, pose = poseOf(b) })
		end
		if t >= WALK - 1.5 then
			b.at = CFrame.new(0, 0, -math.min(b.unit.speed, 22) * dt) * b.at -- (a faster one would pass the camera)
		end
		b.body.CFrame = b.at
	end
	if t >= STRIKE and not struck then
		struck, from = true, posedAt - STRIKE
		for _, b in posing do
			b.body:SetAttribute("Attack", 1)
		end
	end
	posed += if t >= WALK then 1 else 0
end
before:Disconnect()
if posed < 40 * (DONE - WALK) then
	warn(`Studio drew only {posed // (DONE - WALK)} frames a second, so the walks may be uneven. Keep it in front and try again.`)
end

-- Eight statues of each: its walk, then its attack.
note.Text = "Loading the models..."
local function corners(pose: Pose, see: (Vector3) -> ())
	for _, p in pose do
		if p.clear < 1 then
			for i = 0, 7 do
				see(p.cf * (p.size / 2 * Vector3.new(i % 2 * 2 - 1, i // 2 % 2 * 2 - 1, i // 4 * 2 - 1)))
			end
		end
	end
end
local bugs = {}
for _, b in posing do
	local shots = {}
	for i, w in b.walk do
		local at = {}
		for k, p in w.pose do
			at[k] = if p.clear < 1 then p.cf.Position else Vector3.zero -- (a hidden mouth is left behind)
		end
		shots[i] = { t = w.t, at = at }
	end
	local picks, period = Layout.stride(shots)
	local poses = {}
	for _, i in picks do
		table.insert(poses, b.walk[i].pose)
	end
	for i = 1, 4 do
		poses[4 + i] = assert(b.strikes[i], b.unit.name .. " never struck")
	end
	-- One scale for all of it, and one point over its Body in the middle: turn is its Body's own lean.
	local turn = b.at.Rotation
	local low, high, wide = math.huge, -math.huge, 0
	for _, pose in poses do
		corners(pose, function(at)
			for _, yaw in YAWS do
				local seen = (CFrame.Angles(0, yaw, 0) * CFrame.Angles(-PITCH, 0, 0)):VectorToObjectSpace(turn * at)
				low, high, wide = math.min(low, seen.Y), math.max(high, seen.Y), math.max(wide, math.abs(seen.X))
			end
		end)
	end
	local bug = { size = math.max(high - low, 2 * wide) * (1.06 + wide / FAR), -- (what of it is nearer the camera looks bigger)
		 lift = (low + high) / 2 / math.cos(PITCH), turn = turn, flag = b.unit.flag, statues = {} }
	print(string.format("%s: a stride in %.2f s, %.1f studs across", b.unit.name, period, bug.size))
	for k, pose in poses do
		local m = b.model:Clone()
		local parts = {}
		for _, p in m:GetDescendants() do
			if p:IsA("BasePart") then
				local i = assert(p:GetAttribute("Shot"), b.unit.name .. " grew a new part: " .. p.Name) :: number
				p.Anchored, p.Size, p.Transparency = true, pose[i].size, pose[i].clear
				parts[i] = p
			end
		end
		for _, w in m:GetDescendants() do
			if w:IsA("JointInstance") or w:IsA("WeldConstraint") then
				w:Destroy()
			end
		end
		m.Parent = workspace.Statues
		bug.statues[k] = { model = m, parts = parts, pose = pose }
	end
	table.insert(bugs, bug)
end
workspace.Bugs:ClearAllChildren()

-- The camera, with the sun over its left shoulder; a backdrop, and the bugs not in the picture waiting behind it, near enough to stay loaded.
local sun = Lighting:GetSunDirection()
local eye = CFrame.new(0, 500, 0) * CFrame.Angles(0, math.atan2(sun.X, sun.Z) + math.rad(40), 0) * CFrame.Angles(-PITCH, 0, 0)
cam.CFrame = eye
local wall = Instance.new("Part")
wall.Anchored, wall.CastShadow = true, false
wall.Size = Vector3.new(400, 400, 1)
wall.CFrame = eye * CFrame.new(0, 0, -FAR - 40)
wall.Parent = workspace
local cover = Instance.new("SurfaceGui") -- (Neon would glow over the bugs, and anything lit would shade)
cover.Face, cover.LightInfluence, cover.CanvasSize = Enum.NormalId.Back, 0, Vector2.new(100, 100)
cover.Adornee = wall
local paint = Instance.new("Frame")
paint.Size, paint.BorderSizePixel = UDim2.fromScale(1, 1), 0
paint.Parent = cover
cover.Parent = Players.LocalPlayer.PlayerGui

local function place(s, at: CFrame)
	local cfs = table.create(#s.parts)
	for i, p in s.pose do
		cfs[i] = at * p.cf
	end
	workspace:BulkMoveTo(s.parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
end
local function away(bug)
	for k, s in bug.statues do
		place(s, eye * CFrame.new((k - 4.5) * 8, 0, -FAR - 80))
	end
end
for _, bug in bugs do
	away(bug)
end
local broken = false
ContentProvider:PreloadAsync({ workspace.Statues }, function(id, status)
	if status ~= Enum.AssetFetchStatus.Success then
		broken = true
		warn("Didn't load: " .. id)
	end
end)

local strip = {}
local function draw(x: number, y: number, c: number, bits: { boolean })
	for i = 0, #bits + 1 do
		local f = strip[i]
		if not f then
			f = Instance.new("Frame")
			f.BorderSizePixel = 0
			f.Parent = gui
			strip[i] = f
		end
		local w = 4 * c // (#bits + 2)
		f.Position, f.Size = UDim2.fromOffset(x + i * w, y - Layout.BAR), UDim2.fromOffset(w, Layout.BAR)
		local on = bits[i]
		f.BackgroundColor3 = if on == nil then Color3.new(1, 0, 1) elseif on then Color3.new(1, 1, 1) else Color3.new(0, 0, 0)
	end
end

local function show(bug, n: number, enemy: boolean, view: number, white: boolean, warm: boolean)
	local screen = cam.ViewportSize
	local x, y, c = Layout.grid(screen.X, screen.Y)
	local k = bug.size / c -- studs a pixel
	cam.CFrame = eye
	cam.FieldOfView = math.deg(2 * math.atan(screen.Y / 2 * k / FAR))
	paint.BackgroundColor3 = if white then Color3.new(1, 1, 1) else Color3.new(0, 0, 0)
	local seen = CFrame.Angles(0, YAWS[view + 1], 0) * CFrame.Angles(-PITCH, 0, 0)
	for i, s in bug.statues do
		local to = Vector3.new((x + ((i - 1) % 4 + 0.5) * c - screen.X / 2) * k, (screen.Y / 2 - y - ((i - 1) // 4 + 0.5) * c) * k, -FAR)
		-- as if the camera looked straight at this one, though it stands to the side
		local straight = eye * CFrame.new(to) * CFrame.lookAt(Vector3.zero, to).Rotation
		place(s, straight * seen:Inverse() * CFrame.new(0, -bug.lift, 0) * bug.turn)
		for _, p in s.parts do
			if p.Name == "TeamBand" then
				p.Color = if enemy then Config.Flags.enemy else Config.Flags.ally
			elseif p.Name == "Banner" then
				p.Color = bug.flag or if enemy then Config.Flags.enemy else Config.Flags.ally
			end
		end
	end
	draw(x, y, c, Layout.bits({ warm = warm, white = white, broken = broken, unit = n - 1, enemy = enemy, view = view, size = bug.size, lift = bug.lift }))
end

note:Destroy()
local warm = false -- the first time round only loads the pictures
while true do
	for n, bug in bugs do
		for _, enemy in { false, true } do
			for view = 0, 3 do
				for _, white in { false, true } do
					show(bug, n, enemy, view, white, warm)
					task.wait(if warm then HOLD else 0.15)
				end
			end
		end
		away(bug)
	end
	warm = true
end
