-- Draws every bug on this client from the server's snapshots (shared/BugNet.luau), in the design doc's render tiers.
-- The RIGS bugs nearest the camera are full models, put in workspace.Bugs for BugAnim to animate and moved every frame.
-- Every other bug with frames is a flipbook: a camera-facing decal card that swaps between that kind's frame images
-- (BugFrames.luau) to show it walking or attacking, seen from its front, side or back, FLIP_RATE times a second.
-- The rest (kinds with no frames yet) are sprites: a clear card with the decal on both faces, moved DOT_RATE times a second (or when the
-- camera turns).
-- shortcut: three of the doc's five tiers; simple rigs and regiment blobs slot in later.
-- Strategic View reads BugView.bugs to select your creeps.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ContentProvider = game:GetService("ContentProvider")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local BugNet = require(ReplicatedStorage.Shared.BugNet)
local Rules = require(ReplicatedStorage.Shared.Rules)
local Heroes = require(ReplicatedStorage.Shared.Heroes)

local RIGS = 30 -- full models at once (design doc budget)
-- No cap on flipbooks: every bug past the rigs whose kind has frames draws as one (the user's call, 2026-12-16).
local FLIPS = math.huge
local FLIP_RATE = 1 / 15 -- seconds between flipbook moves and frame changes
local DOT_RATE = 0.2 -- seconds between dot moves (5x a second)
local TIER_RATE = 0.2 -- seconds between re-sorting bugs into tiers
local KEEP = 0.8 -- a bug drawn as a rig keeps it unless another is this much closer (no flicker at the edge)

local player = Players.LocalPlayer
local folder = workspace:WaitForChild("Bugs")
local templates = ReplicatedStorage.Shared.Models.Bugs
local WHITE = Color3.new(1, 1, 1)

-- Flipbook frames: one uploaded image per kind, team, view, animation and frame, ids in BugFrames.luau.
-- Cells count as the old sheets did: COLS frames per animation; per view (front, left, back, right) a walk row, then
-- an attack row. Not one SurfaceGui per card clipping a sheet: past a few hundred, Roblox stopped drawing them.
local FRAMES = require(script.Parent.BugFrames)
local VIEWS = { "front", "left", "back", "right" } -- viewOf's order
local COLS = 4
local WALK_FPS = 8 -- walk frames a second: one cycle in half a second, about BugAnim's stride
local ATTACK_TIME = 0.4 -- seconds an attack takes to play through its four frames

-- A kind's frame ids per team, by cell + 1; nil if any is missing, so the kind draws as a dot in the flipbook band.
local function framesOf(name: string): { [string]: { string } }?
	local base = name:gsub(" ", "_")
	local out = {}
	for _, team in { "ally", "enemy" } do
		local list = {}
		for row = 0, 2 * #VIEWS - 1 do
			for col = 0, COLS - 1 do
				local key = `{base}_{team}_{VIEWS[row // 2 + 1]}_{if row % 2 == 0 then "walk" else "attack"}_{col}`
				local id = FRAMES[key] or FRAMES[key:gsub("_enemy_", "_ally_")] -- a kind with no flag shares one set
				if not id then
					return nil
				end
				list[row * COLS + col + 1] = id
			end
		end
		out[team] = list
	end
	return out
end

-- Per kind: model, height its Body stands at, color and dot size.
local looks = {}
for i, s in BugNet.kinds do
	local m = templates:WaitForChild(s.model or s.name) :: Model
	local body = m:WaitForChild("Body") :: BasePart
	local ext = m:GetExtentsSize()
	looks[i] = {
		-- tilt: the Body's own lean in its model (the Ant's tips forward), kept when it's turned to face its way
		model = m, stats = s, y = body.Position.Y + (s.platform or 0), tilt = body.CFrame.Rotation, color = body.Color, dot = math.max(ext.X, ext.Y, ext.Z) * 0.6,
		radius = math.max(body.Size.X, body.Size.Z) / 2 + Config.Field.hitboxPad, -- its hitbox, as on the server (Bugs.spawn)
		ranged = s.ranged == true, flea = (s.model or s.name):find("Flea") ~= nil,
		-- Not for a kind with its own flag (the General): its frames would fly the team's.
		frames = if s.flag then nil else framesOf(s.model or s.name),
	}
end

-- Battle sounds, from each bug's attack count: rifle shots from ranged bugs, and a flea war cry when fleas engage.
local RIFLE = "rbxassetid://120199496780539" -- hero_fly_rifle
local SHOUTS = {
	"rbxassetid://108687908796543", -- flea_charge
}
local OUCH = { -- flea_gethit1-3
	"rbxassetid://96067817061293",
	"rbxassetid://70380631188566",
	"rbxassetid://107654580648316",
}
local OUCH_MAX = 8 -- at most this many yelps at once; each is its own Sound, so repeats overlay instead of restarting
local ouches = 0
local SHOT_GAP = 0.06 -- at most ~16 shots a second across the field, so a big battle crackles instead of roaring
local SHOUT_COOLDOWN = 90
local lastShot, shoutReady = 0, 0

local function playAt(id: string, x: number, z: number, volume: number, reach: number)
	local a = Instance.new("Attachment")
	a.Position = Vector3.new(x, 2, z) -- Terrain sits at the origin, so this is world space
	local s = Instance.new("Sound")
	s.SoundId, s.Volume = id, volume
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance, s.RollOffMaxDistance = 15, reach
	s.Parent = a
	a.Parent = workspace.Terrain
	s:Play()
	game:GetService("Debris"):AddItem(a, 4)
	return s
end

local function attackSound(look, x: number, z: number, near: boolean, now: number)
	if look.ranged and now - lastShot > SHOT_GAP then
		lastShot = now
		playAt(RIFLE, x, z, 0.25, 250) -- half the usual 0.5
	end
	if look.flea and near and now >= shoutReady then
		shoutReady = now + SHOUT_COOLDOWN
		playAt(SHOUTS[math.random(#SHOUTS)], x, z, 0.7, 200)
	end
end

local BugView = {}
-- id -> { id, kind, owner, ally, x0, z0, h0, t0, x1, z1, h1, t1, yaw, hp, attacks, model?, body?, bar?, dot?, selected? }
-- A bug slides from (x0, z0) at t0 to (x1, z1) at t1, the time its next update should arrive. h: its height off the
-- ground, above 0 while knocked back through the air.
-- shortcut: the arc is drawn from 10 Hz samples, straight between them; simulate it here if it looks too jagged.
BugView.bugs = {} :: { [number]: any }

-- Dots: clones of one clear thin Part with the sprite as a Decal on each side, reused as bugs come and go.
-- Not the uploaded quad MeshPart (assets/meshes/Quad.obj, mesh 116403310533656): it drew the sprite's clear pixels as
-- a black box, even slightly transparent. shortcut: decal parts aren't instanced; revisit if far bugs cost too much.
local dotFolder = Instance.new("Folder")
dotFolder.Name = "BugDots"
dotFolder.Parent = workspace
local quad = Instance.new("Part")
for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
	local d = Instance.new("Decal")
	d.Face = face
	d.Parent = quad
end
quad.Transparency = 1
quad.Anchored, quad.CanCollide, quad.CanQuery, quad.CanTouch, quad.CastShadow = true, false, false, false, false
local freeDots = {}
local SELECT_COLOR = Color3.fromRGB(120, 255, 120)
-- Renders of the Flea (tools/render-bug.js), one per team flag. Upload assets/sprites/Flea_*.png
-- (Studio: Asset Manager > Bulk Import) and paste each image's id here.
-- shortcut: every kind draws as the Flea; render the others and key this by kind when they need to differ.
local SPRITES = {
	ally = "rbxassetid://81894306400900",
	enemy = "rbxassetid://140573071914517",
}
-- Fetch every sprite and frame now, so a bug entering a band isn't blank while its image downloads.
task.spawn(function()
	local ids = { SPRITES.ally, SPRITES.enemy }
	for _, id in FRAMES do
		table.insert(ids, id)
	end
	local decals = {}
	for _, id in ids do
		if id ~= "" then
			local d = Instance.new("Decal")
			d.Texture = id
			table.insert(decals, d)
		end
	end
	ContentProvider:PreloadAsync(decals)
end)

-- Strategic View's selection: a green box around a dot's quad or a rig's body.
local function mark(part: BasePart, on: boolean)
	local sb = part:FindFirstChild("Selected")
	if sb then
		sb:Destroy()
	end
	if on then
		local box = Instance.new("SelectionBox")
		box.Name = "Selected"
		box.Adornee, box.Color3, box.LineThickness = part, SELECT_COLOR, 0.08
		box.Parent = part
	end
end

-- Faces the camera's way, like a billboard (the quad is double-sided and faces +Z).
local function dotFrame(v, now: number): CFrame
	return CFrame.new(BugView.position(v, now)) * workspace.CurrentCamera.CFrame.Rotation
end

local function takeDot(v)
	local p = table.remove(freeDots) or quad:Clone()
	local s = looks[v.kind].dot * 1.5
	p.Size = Vector3.new(s, s, 0.05)
	local tex = if v.ally then SPRITES.ally else SPRITES.enemy
	for _, d in p:GetChildren() do
		if d:IsA("Decal") then
			d.Texture = tex
		end
	end
	p.CFrame = dotFrame(v, os.clock())
	mark(p, v.selected == true)
	p.Parent = dotFolder
	v.dot = p
end

local function dropDot(v)
	if v.dot then
		mark(v.dot, false)
		v.dot.Parent = nil
		table.insert(freeDots, v.dot)
		v.dot = nil
	end
end

-- Flipbooks: a clear thin Part with one Decal on its Back face, the side facing the camera (dotFrame), its Texture
-- swapped to the frame to show. Not a Texture with tile offsets: Roblox drew nothing for those on these cards.
local flipBase = Instance.new("Part")
flipBase.Transparency = 1
flipBase.Anchored, flipBase.CanCollide, flipBase.CanQuery, flipBase.CanTouch, flipBase.CastShadow = true, false, false, false, false
local flipDecal = Instance.new("Decal")
flipDecal.Face = Enum.NormalId.Back
flipDecal.Parent = flipBase
local freeFlips = {}

-- Which way the camera sees a bug: 0 front, 1 left, 2 back, 3 right (its sheet's view order). yaw is the bug's
-- (models face -Z); dx, dz run from the bug to the camera.
local function viewOf(yaw: number, dx: number, dz: number): number
	local ahead = -dx * math.sin(yaw) - dz * math.cos(yaw) -- along its facing
	local right = dx * math.cos(yaw) - dz * math.sin(yaw) -- along its right (+X turned by yaw)
	if math.abs(ahead) >= math.abs(right) then
		return if ahead >= 0 then 0 else 2
	end
	return if right > 0 then 3 else 1
end
assert(viewOf(0, 0, -10) == 0 and viewOf(0, 0, 10) == 2 and viewOf(0, 10, 0) == 3 and viewOf(0, -10, 0) == 1)
assert(viewOf(math.pi / 2, -10, 0) == 0) -- turned to face -X, seen from -X: its front

-- The sheet cell a flipbook shows now: an attack plays once from its start, a moving bug walks, a still one stands.
local function cellOf(v, now: number): (number, number)
	local p = BugView.position(v, now)
	local cam = workspace.CurrentCamera.CFrame.Position
	local view = viewOf(v.yaw, cam.X - p.X, cam.Z - p.Z)
	if v.attackAt and now - v.attackAt < ATTACK_TIME then
		return math.floor((now - v.attackAt) / ATTACK_TIME * COLS), view * 2 + 1
	end
	local mx, mz = v.x1 - v.x0, v.z1 - v.z0
	local col = if now < v.t1 and mx * mx + mz * mz > 0.01 then math.floor(now * WALK_FPS + v.id) % COLS else 0
	return col, view * 2
end

local function showCell(v, now: number)
	local col, row = cellOf(v, now)
	local cell = row * COLS + col
	if cell ~= v.cell then
		v.cell = cell
		v.flip.Decal.Texture = looks[v.kind].frames[if v.ally then "ally" else "enemy"][cell + 1]
	end
end

local function takeFlip(v)
	local p = table.remove(freeFlips) or flipBase:Clone()
	local s = looks[v.kind].dot * 1.5
	p.Size = Vector3.new(s, s, 0.05)
	v.flip, v.cell = p, nil
	showCell(v, os.clock())
	p.CFrame = dotFrame(v, os.clock())
	mark(p, v.selected == true)
	p.Parent = dotFolder
end

local function dropFlip(v)
	if v.flip then
		mark(v.flip, false)
		v.flip.Parent = nil
		table.insert(freeFlips, v.flip)
		v.flip = nil
	end
end

-- Health bar over a rig, from its first hit on.
local function healthBar(v): Frame
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(36, 5)
	gui.StudsOffset = Vector3.new(0, v.body.Size.Y / 2 + 0.8, 0)
	gui.MaxDistance = 120
	local back = Instance.new("Frame")
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = Color3.new(0, 0, 0)
	back.BorderSizePixel = 0
	back.Parent = gui
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = if v.ally then Color3.fromRGB(110, 220, 70) else Color3.fromRGB(230, 70, 50)
	fill.BorderSizePixel = 0
	fill.Parent = back
	gui.Parent = v.body
	return fill
end

local function makeRig(v)
	local look = looks[v.kind]
	local m = look.model:Clone()
	local body = m.Body :: BasePart
	-- Weld every part to Body so the model moves as one (welds, not WeldConstraints: BugAnim poses legs and weapons).
	for _, q in m:GetDescendants() do
		if q:IsA("BasePart") and q ~= body then
			if q.Name == "Banner" then
				q.Color = look.stats.flag or if v.ally then Config.Flags.ally else Config.Flags.enemy
			end
			q.Anchored, q.CanCollide, q.Massless = false, false, true
			local w = Instance.new("Weld")
			w.Part0, w.Part1 = body, q
			w.C0 = body.CFrame:ToObjectSpace(q.CFrame)
			w.Parent = q
		end
	end
	body.Anchored = true
	v.model, v.body = m, body
	if v.hp < 1 then
		v.bar = healthBar(v)
		v.bar.Size = UDim2.fromScale(v.hp, 1)
	end
	if v.selected then
		BugView.select(v.id, true)
	end
	-- Stand it where the bug is before BugAnim sees it, so it doesn't read the jump from the origin as walking.
	local at = CFrame.new(BugView.position(v, os.clock())) * CFrame.Angles(0, v.yaw, 0) * look.tilt
	m:PivotTo(at * body.CFrame:Inverse() * m:GetPivot())
	m.Parent = folder -- BugAnim picks it up from here
end

local function dropRig(v)
	if v.model then
		v.model:Destroy()
		v.model, v.body, v.bar = nil, nil, nil
	end
end

local function remove(id: number)
	local v = BugView.bugs[id]
	if v then
		dropRig(v)
		dropFlip(v)
		dropDot(v)
		BugView.bugs[id] = nil
	end
end

function BugView.position(v, now: number): Vector3
	local a = math.clamp((now - v.t0) / (v.t1 - v.t0), 0, 1)
	return Vector3.new(v.x0 + (v.x1 - v.x0) * a, looks[v.kind].y + v.h0 + (v.h1 - v.h0) * a, v.z0 + (v.z1 - v.z0) * a)
end

function BugView.select(id: number, on: boolean)
	local v = BugView.bugs[id]
	if not v then
		return
	end
	v.selected = on or nil
	if v.dot then
		mark(v.dot, on)
	end
	if v.flip then
		mark(v.flip, on)
	end
	if v.body then
		mark(v.body, on)
	end
end

-- Your own creeps: the server numbers each player for snapshots.
function BugView.isMine(v): boolean
	return v.owner ~= 0 and v.owner == player:GetAttribute("BugOwner")
end

-- Where the camera looks on the ground: the server sends us the bugs near it every tick.
local function focusPoint(): Vector3
	local cf = workspace.CurrentCamera.CFrame
	local look = cf.LookVector
	if look.Y < -0.05 then
		return cf.Position + look * math.min(-cf.Position.Y / look.Y, 400)
	end
	return cf.Position
end
local focus = Vector3.zero

BugView.bytes = 0 -- snapshot bytes received, for the stress-test readout
local snapshot = ReplicatedStorage:WaitForChild("BugSnapshot") :: RemoteEvent
snapshot.OnClientEvent:Connect(function(buf: buffer)
	BugView.bytes += buffer.len(buf)
	local now = os.clock()
	local full = buffer.readu8(buf, 0) == 1
	local deadCount = buffer.readu16(buf, 1)
	for i = 1, deadCount do
		remove(buffer.readu16(buf, 1 + 2 * i))
	end
	local seen = if full then {} else nil
	local r2 = BugNet.NEAR * BugNet.NEAR
	for at = 3 + 2 * deadCount, buffer.len(buf) - 1, BugNet.RECORD do
		local id, kind, owner, ally, x, z, hp, attacks, h = BugNet.read(buf, at)
		local v = BugView.bugs[id]
		if v and v.kind ~= kind then
			remove(id) -- the id was reused by a bug of another kind
			v = nil
		end
		-- Near bugs update every tick, the rest with each full snapshot.
		local dx, dz = x - focus.X, z - focus.Z
		local gap = if dx * dx + dz * dz < r2 then 0.1 else 0.1 * BugNet.FULL_EVERY
		if not v then
			v = { id = id, kind = kind, owner = owner, ally = ally, x0 = x, z0 = z, h0 = h, t0 = now, x1 = x, z1 = z, h1 = h, t1 = now + gap, yaw = 0, hp = hp, attacks = attacks }
			BugView.bugs[id] = v
			takeDot(v) -- the next tier pass may promote it
		else
			local p = BugView.position(v, now)
			local mx, mz = x - p.X, z - p.Z
			if mx * mx + mz * mz > 0.01 and h == 0 and v.h1 == 0 then
				v.yaw = math.atan2(-mx, -mz) -- face where it's walking; models face -Z (not where it's thrown)
			end
			v.x0, v.z0, v.h0, v.t0, v.x1, v.z1, v.h1, v.t1 = p.X, p.Z, p.Y - looks[kind].y, now, x, z, h, now + gap
			v.owner = owner
			if v.body then
				if attacks ~= v.attacks then
					v.body:SetAttribute("Attack", (v.body:GetAttribute("Attack") or 0) + 1) -- BugAnim swings
				end
				if hp < v.hp then
					v.bar = v.bar or healthBar(v)
					local body = v.body
					body:SetAttribute("Hurt", (body:GetAttribute("Hurt") or 0) + 1) -- BugFace squints
					body.Color = WHITE
					task.delay(0.08, function()
						if body.Parent then
							body.Color = looks[kind].color
						end
					end)
				end
			end
			if attacks ~= v.attacks then
				v.attackAt = now -- a flipbook plays its attack from here
				attackSound(looks[kind], x, z, gap == 0.1, now)
			end
			if hp < v.hp and looks[kind].flea and gap == 0.1 and ouches < OUCH_MAX then
				ouches += 1
				local s = playAt(OUCH[math.random(#OUCH)], x, z, 0.5, 120) -- each of the three equally likely
				local freed = false
				local function free() -- on finishing, or at Debris' 4s cleanup if it never loads; once either way
					if not freed then
						freed = true
						ouches -= 1
					end
				end
				s.Ended:Once(free)
				s.Destroying:Once(free)
			end
			v.hp, v.attacks = hp, attacks
		end
		if v.bar then
			v.bar.Size = UDim2.fromScale(hp, 1)
		end
		if seen then
			seen[id] = true
		end
	end
	if seen then
		for id in BugView.bugs do
			if not seen[id] then
				remove(id)
			end
		end
	end
end)

local focusRemote = ReplicatedStorage:WaitForChild("BugFocus") :: UnreliableRemoteEvent
task.spawn(function()
	while true do
		focus = focusPoint()
		focusRemote:FireServer(focus)
		task.wait(0.5)
	end
end)

-- Tiers: the RIGS bugs nearest the camera become rigs, the rest flipbooks if their kind has frames, else dots.
local bumpable = {} -- bugs near your hero, for its hitbox (Heartbeat below); refreshed with the tiers
local BUMP_NEAR = 15 -- studs: covers a hero and a bug closing on each other until the next refresh

local function sortTiers()
	local camera = workspace.CurrentCamera
	local cam = camera.CFrame.Position
	local vp = camera.ViewportSize
	local margin = vp.X * 0.15 -- just-off-screen bugs keep their tier, so panning doesn't pop them in at the edge
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hx, hz = if root then root.Position.X else math.huge, if root then root.Position.Z else math.huge
	local order, dist = {}, {}
	table.clear(bumpable)
	for _, v in BugView.bugs do
		local p = BugView.position(v, os.clock())
		local d = p - cam
		-- A rig holds against flipbooks and a flipbook against dots by KEEP (squared distances, so rigs' KEEP^2).
		dist[v] = d:Dot(d) * (if v.model then KEEP * KEEP elseif v.flip then KEEP else 1)
		-- Off-screen bugs rank after every visible one, so they can't take the rig and flipbook slots.
		local s = camera:WorldToViewportPoint(p)
		if s.Z <= 0 or s.X < -margin or s.X > vp.X + margin or s.Y < -margin or s.Y > vp.Y + margin then
			dist[v] += 1e12
		end
		order[#order + 1] = v
		local bx, bz = p.X - hx, p.Z - hz
		if bx * bx + bz * bz < BUMP_NEAR * BUMP_NEAR then
			bumpable[#bumpable + 1] = v
		end
	end
	if #order > RIGS then
		table.sort(order, function(a, b)
			return dist[a] < dist[b]
		end)
	end
	for rank, v in order do
		local want = if rank <= RIGS then "rig" elseif rank <= RIGS + FLIPS and looks[v.kind].frames then "flip" else "dot"
		local have = if v.model then "rig" elseif v.flip then "flip" else "dot"
		if want ~= have then
			if have == "rig" then dropRig(v) elseif have == "flip" then dropFlip(v) else dropDot(v) end
			if want == "rig" then makeRig(v) elseif want == "flip" then takeFlip(v) else takeDot(v) end
		end
	end
end

BugView.rigs, BugView.flips = 0, 0
local tierAt, dotAt, dotLook, flipAt, flipLook = 0, 0, Vector3.zero, 0, Vector3.zero
-- Heartbeat, so bodies are placed before BugAnim poses their limbs in the next frame's PreRender.
RunService.Heartbeat:Connect(function()
	local now = os.clock()
	if now >= tierAt then
		tierAt = now + TIER_RATE
		sortTiers()
	end
	local parts, cframes = {}, {}
	local look = workspace.CurrentCamera.CFrame.LookVector
	local moveDots = now >= dotAt or look:Dot(dotLook) < 0.999 -- turning the camera re-faces the sprites at once
	if moveDots then
		dotAt, dotLook = now + DOT_RATE, look
	end
	local moveFlips = now >= flipAt or look:Dot(flipLook) < 0.999
	if moveFlips then
		flipAt, flipLook = now + FLIP_RATE, look
	end
	local rigs, flips = 0, 0
	for _, v in BugView.bugs do
		if v.body then
			rigs += 1
			parts[#parts + 1] = v.body
			cframes[#cframes + 1] = CFrame.new(BugView.position(v, now)) * CFrame.Angles(0, v.yaw, 0) * looks[v.kind].tilt
		elseif v.flip then
			flips += 1
			if moveFlips then
				showCell(v, now)
				parts[#parts + 1] = v.flip
				cframes[#cframes + 1] = dotFrame(v, now)
			end
		elseif moveDots and v.dot then
			parts[#parts + 1] = v.dot
			cframes[#cframes + 1] = dotFrame(v, now)
		end
	end
	BugView.rigs, BugView.flips = rigs, flips
	workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)

	-- Hitbox: your hero and a bug it walks into split the overlap by mass (your hero's halved against enemies), so a
	-- heavy hero shoulders through troops. Your share is moved here because your client walks your hero; the bug's
	-- share, and AI heroes', on the server (Bugs.step). Bugs in the air don't block.
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		local p = root.Position
		local hit = math.max(root.Size.X, root.Size.Z) / 2
		local mass = Heroes.active(player).mass
		local x, z = p.X, p.Z
		for _, v in bumpable do
			if BugView.bugs[v.id] == v and v.h1 == 0 then -- still alive, and on the ground
				local b = BugView.position(v, now)
				local look = looks[v.kind]
				local sep = hit + look.radius
				local dx, dz = x - b.X, z - b.Z
				local d2 = dx * dx + dz * dz
				if d2 < sep * sep and d2 > 1e-6 then
					local d = math.sqrt(d2)
					-- shortcut: Proving Grounds dummies never move, but this side can't tell them apart, so a hero leans into
					-- them a little; send a static flag in the snapshot if that bothers testers.
					local share = Rules.share(if v.ally then mass else mass / 2, look.stats.mass)
					x += dx / d * (sep - d) * share
					z += dz / d * (sep - d) * share
				end
			end
		end
		if x ~= p.X or z ~= p.Z then
			root.CFrame += Vector3.new(x - p.X, 0, z - p.Z)
		end
	end
end)

return BugView
