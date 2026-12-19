-- Draws every bug on this client from the server's snapshots (shared/BugNet.luau), in the design doc's render tiers.
-- The RIGS bugs nearest the camera are full models, put in workspace.Bugs for BugAnim to animate and moved every frame.
-- Every other bug with frames is a flipbook: a camera-facing decal card that swaps between that kind's frame images
-- (BugFrames.luau) to show it walking or attacking, seen from its front, side or back, FLIP_RATE times a second.
-- The rest (kinds with no frames yet) are sprites: a clear card with the decal on both faces, moved DOT_RATE times a second (or when the
-- camera turns).
-- shortcut: three of the doc's five tiers; simple rigs and regiment blobs slot in later.
-- The band plan (docs/band-plan.md section 7): the server sends live bugs one by one and blocks as layouts. A block's
-- members without a live record are drawn at their places in its ranks (layout entries, in BugView.bugs under
-- negative keys) up to the Model distance cap, nearest blocks first; past it, and past band 4, a block draws whole as
-- one block mesh, and a regiment (band 6) as one card along its front line.
-- shortcut: the bug and block meshes aren't baked yet (Blender); layout entries use the flipbooks and sprites, block
-- meshes are a slab with the team's sprite tiled on top, cards a wall of it. Swap in the MeshParts when they exist.
-- Strategic View reads BugView.bugs to select your creeps.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ContentProvider = game:GetService("ContentProvider")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local BugNet = require(ReplicatedStorage.Shared.BugNet)
local Rules = require(ReplicatedStorage.Shared.Rules)
local Heroes = require(ReplicatedStorage.Shared.Heroes)
local Surfaces = require(ReplicatedStorage.Shared.Surfaces) -- filled by SurfaceView once the server's boxes arrive

-- Full models at once: your Nearby detail setting (Settings.client.luau, the bugs the server sends at 10 Hz), but
-- never more than MAX_RIGS (the user's call, 2026-12-17); the rest of the 10 Hz bugs draw as flipbooks.
local MAX_RIGS = 30
local DETAIL = Config.Bands.detail
local UserInputService = game:GetService("UserInputService")
local function defaultDetail(): number
	return if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then DETAIL.phone else DETAIL.pc
end
local RIGS = math.min(MAX_RIGS, defaultDetail())
-- Flipbooks past the rigs, nearest first; the rest draw as dots. Capped (2026-12-17, was uncapped): each is a Part and
-- Decal Roblox can't batch, and 1,601 of them held a PC at 11 FPS.
local FLIPS = if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then 300 else 800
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
	a.Position = Vector3.new(x, Surfaces.ground(x, z) + 2, z) -- Terrain sits at the origin, so this is world space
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

-- The camera, read once a frame (Heartbeat below), not once per bug.
local camCF = workspace.CurrentCamera.CFrame
local camRot = camCF.Rotation

-- Faces the camera's way, like a billboard (the quad is double-sided and faces +Z).
local function dotFrame(v, now: number): CFrame
	return CFrame.new(BugView.position(v, now)) * camRot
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
-- at: where it is now, if the caller has it already.
local function cellOf(v, now: number, at: Vector3?): (number, number)
	local p = at or BugView.position(v, now)
	local cam = camCF.Position
	local view = viewOf(v.yaw, cam.X - p.X, cam.Z - p.Z)
	if v.attackAt and now - v.attackAt < ATTACK_TIME then
		return math.floor((now - v.attackAt) / ATTACK_TIME * COLS), view * 2 + 1
	end
	local walking
	if v.layout then -- a layout entry walks while its block marches
		walking = v.layout.vx * v.layout.vx + v.layout.vz * v.layout.vz > 0.01
	else
		local mx, mz = v.x1 - v.x0, v.z1 - v.z0
		walking = now < v.t1 and mx * mx + mz * mz > 0.01
	end
	local col = if walking then math.floor(now * WALK_FPS + v.id) % COLS else 0
	return col, view * 2
end

local function showCell(v, now: number, p: Vector3?)
	local col, row = cellOf(v, now, p)
	local cell = row * COLS + col
	if cell ~= v.cell then
		v.cell = cell
		v.flipDecal.Texture = looks[v.kind].frames[if v.ally then "ally" else "enemy"][cell + 1]
	end
end

local function takeFlip(v)
	local p = table.remove(freeFlips) or flipBase:Clone()
	local s = looks[v.kind].dot * 1.5
	p.Size = Vector3.new(s, s, 0.05)
	v.flip, v.flipDecal, v.cell = p, p.Decal, nil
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
		v.flip, v.flipDecal = nil, nil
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

-- Rigs put down are kept, per kind and team, and reused: no clone and welding each time a bug becomes a rig. BugAnim
-- keeps a kept rig's animation state while it's out of workspace.Bugs.
local freeRigs = {} :: { [number]: { Model } }
local RIG_POOL = 10 -- most kept per kind and team
local function rigKey(v): number
	return v.kind * 2 + (if v.ally then 1 else 0)
end

local rigFrame -- (v, now) -> CFrame, with the surface helpers below
local function makeRig(v)
	local look = looks[v.kind]
	local m = table.remove(freeRigs[rigKey(v)] or {})
	local body
	if m then
		body = m.Body :: BasePart
	else
		m = look.model:Clone()
		m.Name = look.stats.name -- a borrowed model goes by its unit's name: BugAnim reads it (the Ant Gunner shoots)
		body = m.Body :: BasePart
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
	end
	v.model, v.body = m, body
	if v.hp < 1 then
		v.bar = healthBar(v)
		v.bar.Size = UDim2.fromScale(v.hp, 1)
	end
	if v.selected then
		BugView.select(v.id, true)
	end
	-- Stand it where the bug is before BugAnim sees it, so it doesn't read the jump from the origin as walking.
	m:PivotTo(rigFrame(v, os.clock()) * body.CFrame:Inverse() * m:GetPivot())
	m.Parent = folder -- BugAnim picks it up from here
end

local function dropRig(v)
	if v.model then
		local pool = freeRigs[rigKey(v)] or {}
		freeRigs[rigKey(v)] = pool
		if #pool < RIG_POOL then
			local body = v.body
			mark(body, false)
			local bar = body:FindFirstChildOfClass("BillboardGui") -- its health bar: the next bug starts unhurt
			if bar then
				bar:Destroy()
			end
			body.Color = looks[v.kind].color -- in case it went mid hit-flash
			v.model.Parent = nil
			table.insert(pool, v.model)
		else
			v.model:Destroy()
		end
		v.model, v.body, v.bar = nil, nil, nil
	end
end

local liveBySlot = {} :: { [number]: { [number]: number } } -- block id -> slot -> live bug id: those slots aren't laid out

local function unclaim(v)
	if v.block and v.block ~= 0 then
		local slots = liveBySlot[v.block]
		if slots and slots[v.slot] == v.id then
			slots[v.slot] = nil
		end
	end
end

local function claim(v)
	if v.block and v.block ~= 0 then
		local slots = liveBySlot[v.block] or {}
		liveBySlot[v.block] = slots
		slots[v.slot] = v.id
	end
end

local function remove(id: number)
	local v = BugView.bugs[id]
	if v then
		dropRig(v)
		dropFlip(v)
		dropDot(v)
		if not v.layout then
			unclaim(v)
		end
		BugView.bugs[id] = nil
	end
end

-- Blocks, by id: their last record (BugNet) and when it came (os.clock), moved on by their velocity in between.
-- { id, ally, alive, kind, kind2, x, z, vx, vz, facing, state, at, synth = { [slot]: key }, mesh: Part? }
BugView.blocks = {} :: { [number]: any }
-- Regiments, by id: { ..., at, card: Part? }.
BugView.regiments = {} :: { [number]: any }
local STALE_BLOCK = 35 -- seconds without a record: a block the server stopped telling us about (refreshes are 30 s)
local F = Config.Field

local function blockXZ(b, now: number): (number, number)
	local t = math.min(now - b.at, STALE_BLOCK)
	return b.x + b.vx * t, b.z + b.vz * t
end

-- A slot's place in a block's ranks, as Bugs.spot on the server (Surfaces.place: wrapped over edges, single file on a
-- wire): its surface (0 the ground) and u, v there (world x, z on the ground).
-- Cached per block until it moves or turns (a block standing still is placed once, not every frame).
local function spotOf(b, slot: number, now: number): (number, number, number)
	local x, z = blockXZ(b, now)
	local c = b.spots
	if not c or c.list ~= Surfaces.list or c.x ~= x or c.z ~= z or c.facing ~= b.facing or c.s ~= b.s then
		c = c or {}
		table.clear(c) -- a marching block comes here every move: the same table again, not a new one
		c.list, c.x, c.z, c.facing, c.s = Surfaces.list, x, z, b.facing, b.s
		b.spots = c
	end
	local i = slot * 3
	local s = c[i - 2]
	if s == nil then
		local u, v
		s, u, v = Surfaces.place(b.s or 0, x, z, math.sin(b.facing), math.cos(b.facing), slot, F.files, F.spacing)
		c[i - 2], c[i - 1], c[i] = s, u, v
		return s, u, v
	end
	return s, c[i - 1], c[i]
end

-- The same, world x, z.
local function placeOf(b, slot: number, now: number): (number, number)
	local s, u, v = spotOf(b, slot, now)
	if s == 0 then
		return u, v
	end
	local p = Surfaces.frame(s, u, v, 0).Position
	return p.X, p.Z
end

-- Where v is on its surface now: x, z (u, v off the ground) and its height off it, between its last two records.
local function glide(v, now: number): (number, number, number)
	local a = math.clamp((now - v.t0) / (v.t1 - v.t0), 0, 1)
	return v.x0 + (v.x1 - v.x0) * a, v.z0 + (v.z1 - v.z0) * a, v.h0 + (v.h1 - v.h0) * a
end

-- Where v stands, as a CFrame turned to its surface (Surfaces.frame), blending over TURN from the turn it had
-- when it last crossed onto another surface.
local TURN = 0.15
local function surfaceFrame(v, now: number): CFrame
	local cf
	if v.layout then
		local s, x, z = spotOf(v.layout, v.slot, now)
		cf = Surfaces.frame(s, x, z, looks[v.kind].y)
	else
		local x, z, h = glide(v, now)
		cf = Surfaces.frame(v.s, x, z, looks[v.kind].y + h)
	end
	if v.turnAt and now - v.turnAt < TURN then
		cf = CFrame.new(cf.Position) * v.turn0:Lerp(cf.Rotation, (now - v.turnAt) / TURN)
	end
	return cf
end

function BugView.position(v, now: number): Vector3
	return surfaceFrame(v, now).Position
end

-- A rig's body: on its surface, turned to its heading there.
function rigFrame(v, now: number): CFrame
	return surfaceFrame(v, now) * CFrame.Angles(0, v.yaw, 0) * looks[v.kind].tilt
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

-- Block meshes and regiment cards: pooled Parts with the team's sprite tiled on them.
-- shortcut: stand-ins for the baked block meshes and crowd cards of the plan's asset list.
local meshFolder = Instance.new("Folder")
meshFolder.Name = "BugBlocks"
meshFolder.Parent = workspace
local function tiled(part: BasePart, faces: { Enum.NormalId }, tex: string, size: number)
	for _, face in faces do
		local t = Instance.new("Texture")
		t.Face, t.Texture = face, tex
		t.StudsPerTileU, t.StudsPerTileV = size, size
		t.Parent = part
	end
end
local function slab(ally: boolean): Part
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Material = Enum.Material.SmoothPlastic
	p.Color = (if ally then Config.Flags.ally else Config.Flags.enemy):Lerp(Color3.fromRGB(70, 50, 35), 0.6)
	return p
end
local freeMeshes = { [true] = {}, [false] = {} }
local function takeMesh(b)
	local p = table.remove(freeMeshes[b.ally])
	if not p then
		p = slab(b.ally)
		tiled(p, { Enum.NormalId.Top }, if b.ally then SPRITES.ally else SPRITES.enemy, F.spacing)
	end
	p.Parent = meshFolder
	b.mesh = p
end
local function dropMesh(b)
	if b.mesh then
		b.mesh.Parent = nil
		table.insert(freeMeshes[b.ally], b.mesh)
		b.mesh = nil
	end
end
local function meshFrame(b, now: number): (CFrame, Vector3)
	local s = Surfaces.list[b.s or 0]
	local wire = s ~= nil and s.kind == Surfaces.WIRE
	local ranks = if wire then math.max(1, b.alive) else math.max(1, math.ceil(b.alive / F.files))
	local depth, width = ranks * F.spacing, if wire then 0.6 else math.min(b.alive, F.files) * F.spacing
	local x, z = blockXZ(b, now)
	local fx, fz = math.sin(b.facing), math.cos(b.facing)
	local cx, cz = x - fx * (depth - F.spacing) / 2, z - fz * (depth - F.spacing) / 2
	local cf = CFrame.lookAt(Vector3.new(cx, 0.6, cz), Vector3.new(cx + fx, 0.6, cz + fz))
	if s and s.kind ~= Surfaces.GROUND then
		cf = s.cf * cf -- in its surface's plane (shortcut: a slab doesn't bend over an edge as its members do)
	else -- on the ground, leaning as its slope does
		cf = Surfaces.frame(0, cx, cz, 0) * CFrame.new(-cx, 0, -cz) * cf
	end
	return cf, Vector3.new(width, if wire then 0.6 else 1.2, depth)
end

BugView.blockFrame = meshFrame -- (block, now) -> the CFrame and size it covers: Strategic View picks and marks a king's blocks by it

local function cardFrame(r, now: number): (CFrame, Vector3)
	local t = math.min(now - r.at, STALE_BLOCK)
	local x1, z1, x2, z2 = r.x1 + r.vx * t, r.z1 + r.vz * t, r.x2 + r.vx * t, r.z2 + r.vz * t
	local mx, mz = (x1 + x2) / 2, (z1 + z2) / 2
	local len = math.max(4, math.sqrt((x2 - x1) ^ 2 + (z2 - z1) ^ 2))
	local along = if len > 4 then Vector3.new(x2 - x1, 0, z2 - z1).Unit else Vector3.xAxis
	local at = Vector3.new(mx, Surfaces.ground(mx, mz) + 2.5, mz)
	-- shortcut: stands along its front line, not turned to the camera as the plan has it.
	return CFrame.fromMatrix(at, along, Vector3.yAxis), Vector3.new(len, 5, 0.2)
end

local function dropBlock(id: number)
	local b = BugView.blocks[id]
	if b then
		for _, key in b.synth do
			remove(key)
		end
		dropMesh(b)
		BugView.blocks[id] = nil
		liveBySlot[id] = nil
	end
end

local function dropRegiment(id: number)
	local r = BugView.regiments[id]
	if r then
		if r.card then
			r.card:Destroy()
		end
		BugView.regiments[id] = nil
	end
end

-- Volleys from blocks drawn as tracers, at most VOLLEY_MAX a second (section 4).
local VOLLEY_MAX = 12
local volleysLeft, volleyAt = VOLLEY_MAX, 0
local function tracer(a: Vector3, b: Vector3)
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Material, p.Color = Enum.Material.Neon, Color3.fromRGB(255, 220, 120)
	local len = (b - a).Magnitude
	p.Size = Vector3.new(0.15, 0.15, math.max(0.5, len))
	p.CFrame = CFrame.lookAt((a + b) / 2, b)
	p.Parent = meshFolder
	game:GetService("Debris"):AddItem(p, 0.12)
end

BugView.bytes = 0 -- snapshot bytes received, for the stress-test readout
local snapshot = ReplicatedStorage:WaitForChild("BugSnapshot") :: RemoteEvent
snapshot.OnClientEvent:Connect(function(buf: buffer)
	BugView.bytes += buffer.len(buf)
	local now = os.clock()
	local p = BugNet.unpack(buf)
	for _, id in p.dead do
		remove(id)
	end
	for _, id in p.goneB do
		dropBlock(id)
	end
	for _, id in p.goneR do
		dropRegiment(id)
	end
	for _, r in p.blocks do
		local b = BugView.blocks[r.id]
		r.at, r.synth = now, {}
		if b then
			r.synth, r.mesh = b.synth, b.mesh
			if b.ally ~= r.ally then -- the id went to a block of the other side
				for _, key in b.synth do
					remove(key)
				end
				dropMesh(b)
				r.synth, r.mesh = {}, nil
			end
		end
		BugView.blocks[r.id] = r
	end
	for _, r in p.moved do -- short records: only where it is, how fast, how many (unknown blocks wait for a full one)
		local b = BugView.blocks[r.id]
		if b then
			b.x, b.z, b.vx, b.vz, b.alive, b.at = r.x, r.z, r.vx, r.vz, r.alive, now
		end
	end
	for _, r in p.regiments do
		local old = BugView.regiments[r.id]
		r.at = now
		r.card = old and old.card
		BugView.regiments[r.id] = r
	end
	if now - volleyAt >= 1 then
		volleyAt, volleysLeft = now, VOLLEY_MAX
	end
	for _, v in p.volleys do
		local from, at = BugView.blocks[v.from], BugView.blocks[v.at]
		if from and at then
			for _ = 1, math.min(v.shells, 3) do
				if volleysLeft <= 0 then
					break
				end
				volleysLeft -= 1
				local ax, az = placeOf(from, math.random(1, math.max(1, from.alive)), now)
				local bx, bz = placeOf(at, math.random(1, math.max(1, at.alive)), now)
				tracer(Vector3.new(ax, Surfaces.ground(ax, az) + 2, az), Vector3.new(bx, Surfaces.ground(bx, bz) + 1.5, bz))
			end
			attackSound(looks[v.kind] or looks[1], from.x, from.z, false, now)
		end
	end
	local ontoB = {}
	for _, o in p.ontoB do
		ontoB[o.id] = o.s
	end
	for _, list in { p.blocks, p.moved } do
		for _, r in list do
			local b = BugView.blocks[r.id]
			if b then
				b.s = ontoB[r.id] or 0
			end
		end
	end
	local onto = {}
	for _, o in p.onto do
		onto[o.id] = o.s
	end
	for _, r in p.live do
		local id, kind, owner, ally, x, z, hp, attacks, h = r.id, r.kind, r.owner, r.ally, r.x, r.z, r.hp, r.attacks, r.h
		local s = onto[id] or 0
		local v = BugView.bugs[id]
		if v and v.kind ~= kind then
			remove(id) -- the id was reused by a bug of another kind
			v = nil
		end
		-- Glide to the record over about the time the next one should take (10 Hz near, 2 Hz further).
		local gap = if v then math.clamp(now - v.recvAt, 0.1, 1) else 0.1
		if not v then
			v = { id = id, kind = kind, owner = owner, ally = ally, s = s, x0 = x, z0 = z, h0 = h, t0 = now, x1 = x, z1 = z, h1 = h, t1 = now + gap, yaw = 0, hp = hp, attacks = attacks, block = r.block, slot = r.slot }
			-- Taking over from its layout entry: start where that one stood, facing its block's way.
			local b = BugView.blocks[r.block]
			if b then
				v.yaw = math.atan2(-math.sin(b.facing), -math.cos(b.facing))
			end
			BugView.bugs[id] = v
			claim(v)
			if not looks[kind].stats.girth then
				takeDot(v) -- the next tier pass may promote it
			end
		else
			local qx, qz, qh = glide(v, now)
			if s ~= v.s then
				-- Onto another surface: its u, v don't carry over, so it starts there, rolling over to its new up.
				v.turn0, v.turnAt = surfaceFrame(v, now).Rotation, now
				v.s, qx, qz, qh = s, x, z, h
			end
			local mx, mz = x - qx, z - qz
			if mx * mx + mz * mz > 0.01 and h == 0 and v.h1 == 0 then
				v.yaw = math.atan2(-mx, -mz) -- face where it's walking; models face -Z (not where it's thrown)
			end
			v.x0, v.z0, v.h0, v.t0, v.x1, v.z1, v.h1, v.t1 = qx, qz, qh, now, x, z, h, now + gap
			v.owner = owner
			if v.block ~= r.block or v.slot ~= r.slot then
				unclaim(v)
				v.block, v.slot = r.block, r.slot
				claim(v)
			end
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
			local near = gap < 0.2
			if attacks ~= v.attacks then
				v.attackAt = now -- a flipbook plays its attack from here
				attackSound(looks[kind], x, z, near, now)
			end
			if hp < v.hp and looks[kind].flea and near and ouches < OUCH_MAX then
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
		v.recvAt = now
		if v.bar then
			v.bar.Size = UDim2.fromScale(hp, 1)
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

-- Settings (Settings.client.luau writes these player attributes): Nearby detail goes to the server, which has the
-- final say on how many bugs we get at 10 Hz; Model distance is ours alone.
local detailRemote = ReplicatedStorage:WaitForChild("BugDetail") :: RemoteEvent
local meshCap = Config.Bands.meshCap.Medium
local function readSettings()
	local detail = math.clamp(player:GetAttribute("NearbyDetail") or defaultDetail(), DETAIL.min, DETAIL.max)
	detailRemote:FireServer(detail)
	RIGS = math.min(MAX_RIGS, detail)
	meshCap = Config.Bands.meshCap[player:GetAttribute("ModelDistance") or "Medium"] or Config.Bands.meshCap.Medium
end
player:GetAttributeChangedSignal("NearbyDetail"):Connect(readSettings)
player:GetAttributeChangedSignal("ModelDistance"):Connect(readSettings)
readSettings()

-- Tiers: the RIGS live bugs nearest the camera become rigs, the rest flipbooks if their kind has frames, else dots.
-- Layout entries never become rigs: rigs are exactly the bugs the server picked for us.
local bumpable = {} -- bugs near your hero, for its hitbox (Heartbeat below); refreshed with the tiers
local BUMP_NEAR = 15 -- studs: covers a hero and a bug closing on each other until the next refresh
local LIVE_NEAR = Config.Bands.edges[2][1]
local MESH_NEAR = Config.Bands.edges[3][2] -- past band 4: block meshes only
local WORN = F.size / 4 -- a block this worn draws as members if the cap has room

-- Which blocks draw their members one by one (nearest first, up to meshCap members), and which draw whole.
local function layoutBlocks(now: number)
	local cam = workspace.CurrentCamera.CFrame.Position
	local order, dist = {}, {}
	for id, b in BugView.blocks do
		if now - b.at > STALE_BLOCK then
			dropBlock(id)
			continue
		end
		local x, z = placeOf(b, 1, now) -- world x, z (a block on a surface has u, v)
		dist[b] = (x - cam.X) ^ 2 + (z - cam.Z) ^ 2
		order[#order + 1] = b
	end
	table.sort(order, function(a, b)
		return dist[a] < dist[b]
	end)
	local used = 0
	local function wantMembers(b): boolean
		return dist[b] < MESH_NEAR * MESH_NEAR and used + b.alive <= meshCap
	end
	local whole = {}
	for _, b in order do
		local members = wantMembers(b)
		if members then
			used += b.alive
		end
		b.members = members
		if not members and b.alive > WORN then
			whole[#whole + 1] = b
		end
	end
	for _, b in order do
		if not b.members and b.alive <= WORN and wantMembers(b) then
			used += b.alive
			b.members = true -- worn blocks come back to members once there's room (no worn block meshes yet)
		end
	end
	for _, b in order do
		local slots = liveBySlot[b.id]
		if b.members then
			dropMesh(b)
			local top = b.alive
			for slot in b.synth do
				top = math.max(top, slot)
			end
			for slot = 1, top do
				local key = b.synth[slot]
				local want = slot <= b.alive and not (slots and slots[slot])
				if want and not key then
					key = -(b.id * 256 + slot)
					local kind = if b.kind2 ~= 0 and slot % 2 == 0 then b.kind2 else b.kind
					if looks[kind] then
						local v = {
							id = key, kind = kind, owner = 0, ally = b.ally, layout = b, slot = slot, hp = 1, attacks = 0,
							x0 = 0, z0 = 0, h0 = 0, t0 = now, x1 = 0, z1 = 0, h1 = 0, t1 = now,
							yaw = math.atan2(-math.sin(b.facing), -math.cos(b.facing)),
						}
						BugView.bugs[key] = v
						b.synth[slot] = key
						takeDot(v)
					end
				elseif key and not want then
					remove(key)
					b.synth[slot] = nil
				elseif key then
					local v = BugView.bugs[key]
					if v then
						v.layout = b -- the newest record
						v.yaw = math.atan2(-math.sin(b.facing), -math.cos(b.facing))
					end
				end
			end
		else
			for slot, key in b.synth do
				remove(key)
				b.synth[slot] = nil
			end
			if b.alive > 0 then
				if not b.mesh then
					takeMesh(b)
				end
			else
				dropMesh(b)
			end
		end
	end
	for id, r in BugView.regiments do
		if now - r.at > STALE_BLOCK then
			dropRegiment(id)
		elseif not r.card then
			local p = slab(r.ally)
			tiled(p, { Enum.NormalId.Front, Enum.NormalId.Back }, if r.ally then SPRITES.ally else SPRITES.enemy, 4)
			p.Parent = meshFolder
			r.card = p
		end
	end
end

-- Whether p is on screen, give or take MARGIN of the screen's width on each side (just-off-screen bugs keep their
-- tier, so panning doesn't pop them in at the edge). Plain CFrame maths, not Camera:WorldToViewportPoint per bug.
-- tanY: tan of half the camera's vertical field of view; aspect: width / height.
local MARGIN = 0.15
local function onScreen(cf: CFrame, tanY: number, aspect: number, p: Vector3): boolean
	local q = cf:PointToObjectSpace(p)
	local depth = -q.Z -- the camera looks down its -Z
	if depth <= 0 then
		return false
	end
	local nx, ny = q.X / (depth * tanY * aspect), q.Y / (depth * tanY) -- -1..1 across the screen
	return math.abs(nx) <= 1 + 2 * MARGIN and math.abs(ny) <= 1 + 2 * MARGIN * aspect
end
do
	local t = math.tan(math.rad(35))
	assert(onScreen(CFrame.identity, t, 16 / 9, Vector3.new(0, 0, -10)), "ahead is on screen")
	assert(not onScreen(CFrame.identity, t, 16 / 9, Vector3.new(0, 0, 10)), "behind is off screen")
	assert(not onScreen(CFrame.identity, t, 16 / 9, Vector3.new(100, 0, -10)), "far right is off screen")
	assert(onScreen(CFrame.identity, t, 16 / 9, Vector3.new(13, 0, -10)), "just past the right edge keeps its tier")
end

local function sortTiers()
	local camera = workspace.CurrentCamera
	local cf = camera.CFrame
	local cam = cf.Position
	local vp = camera.ViewportSize
	local tanY, aspect = math.tan(math.rad(camera.FieldOfView) / 2), vp.X / math.max(1, vp.Y)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hx, hz = if root then root.Position.X else math.huge, if root then root.Position.Z else math.huge
	local now = os.clock()
	local live, laid, dist = {}, {}, {} -- live bugs, and layout entries: those rank after every live one, never a rig
	table.clear(bumpable)
	for id, v in BugView.bugs do
		local p = BugView.position(v, now)
		-- A live bug the server stopped sending: dead to us once its records are this late (past band 3 sooner,
		-- where its block's layout takes over).
		if not v.layout and v.recvAt then
			local fx, fz = p.X - focus.X, p.Z - focus.Z
			local late = if fx * fx + fz * fz > (LIVE_NEAR + 10) ^ 2 then 1.2 else 2.5
			if v.block == 0 then
				late = 2.5 -- loose bugs far out come once a second
			end
			if now - v.recvAt > late then
				remove(id)
				continue
			end
		end
		if looks[v.kind].stats.girth then
			continue -- a War Turtle: WarTurtles.client draws it, and it's solid
		end
		local d = p - cam
		-- A rig holds against flipbooks and a flipbook against dots by KEEP (squared distances, so rigs' KEEP^2).
		dist[v] = d:Dot(d) * (if v.model then KEEP * KEEP elseif v.flip then KEEP else 1)
		-- Off-screen bugs rank after every visible one, so they can't take the rig and flipbook slots.
		v.off = not onScreen(cf, tanY, aspect, p) -- its card isn't moved meanwhile (Heartbeat below)
		if v.off then
			dist[v] += 1e12
		end
		local list = if v.layout then laid else live
		list[#list + 1] = v
		local bx, bz = p.X - hx, p.Z - hz
		if bx * bx + bz * bz < BUMP_NEAR * BUMP_NEAR then
			bumpable[#bumpable + 1] = v
		end
	end
	local function nearer(a, b)
		return dist[a] < dist[b]
	end
	-- Each list is sorted only if a tier's cut falls inside it.
	if #live > RIGS then
		table.sort(live, nearer)
	end
	if #live < RIGS + FLIPS and #live + #laid > RIGS + FLIPS then
		table.sort(laid, nearer)
	end
	local order = table.move(laid, 1, #laid, #live + 1, live)
	for rank, v in order do
		local want = if rank <= RIGS and not v.layout then "rig" elseif rank <= RIGS + FLIPS and looks[v.kind].frames then "flip" else "dot"
		local have = if v.model then "rig" elseif v.flip then "flip" else "dot"
		if want ~= have then
			if have == "rig" then dropRig(v) elseif have == "flip" then dropFlip(v) else dropDot(v) end
			if want == "rig" then makeRig(v) elseif want == "flip" then takeFlip(v) else takeDot(v) end
		end
	end
end

BugView.rigs, BugView.flips = 0, 0
local tierAt, dotAt, dotLook, flipAt, flipLook = 0, 0, Vector3.zero, 0, Vector3.zero
local meshAt, farAt = 0, 0
local MESH_RATE, FAR_RATE = 1 / 15, 1 / 3 -- block meshes in band 4, and past it (and cards)
local parts, cframes = {}, {} -- reused each frame (cleared, not remade): less garbage
-- Heartbeat, so bodies are placed before BugAnim poses their limbs in the next frame's PreRender.
RunService.Heartbeat:Connect(function()
	if player:GetAttribute("InHub") then
		return -- the battle is out of sight from the hub: don't place its bugs
	end
	local now = os.clock()
	camCF = workspace.CurrentCamera.CFrame
	camRot = camCF.Rotation
	if now >= tierAt then
		tierAt = now + TIER_RATE
		layoutBlocks(now)
		sortTiers()
	end
	table.clear(parts)
	table.clear(cframes)
	local look = camCF.LookVector
	-- Turning the camera re-faces the sprites at once, off-screen ones too; else those wait until they're on screen.
	local turnDots = look:Dot(dotLook) < 0.999
	local moveDots = now >= dotAt or turnDots
	if moveDots then
		dotAt, dotLook = now + DOT_RATE, look
	end
	local turnFlips = look:Dot(flipLook) < 0.999
	local moveFlips = now >= flipAt or turnFlips
	if moveFlips then
		flipAt, flipLook = now + FLIP_RATE, look
	end
	local rigs, flips = 0, 0
	for _, v in BugView.bugs do
		if v.body then
			rigs += 1
			parts[#parts + 1] = v.body
			cframes[#cframes + 1] = rigFrame(v, now)
		elseif v.flip then
			flips += 1
			if moveFlips and (turnFlips or not v.off) then
				local p = BugView.position(v, now) -- once, for both its cell and its place
				showCell(v, now, p)
				parts[#parts + 1] = v.flip
				cframes[#cframes + 1] = CFrame.new(p) * camRot
			end
		elseif moveDots and v.dot and (turnDots or not v.off) then
			parts[#parts + 1] = v.dot
			cframes[#cframes + 1] = dotFrame(v, now)
		end
	end
	BugView.rigs, BugView.flips = rigs, flips
	-- Block meshes: band 4 at 15 Hz, further out (and regiment cards) at 3 Hz, gliding along their velocity.
	local near, far = now >= meshAt, now >= farAt
	if near then
		meshAt = now + MESH_RATE
	end
	if far then
		farAt = now + FAR_RATE
	end
	if near or far then
		local cam = workspace.CurrentCamera.CFrame.Position
		for _, b in BugView.blocks do
			if b.mesh then
				local x, z = placeOf(b, 1, now)
				local close = (x - cam.X) ^ 2 + (z - cam.Z) ^ 2 < MESH_NEAR * MESH_NEAR
				if (close and near) or (not close and far) then
					local cf, size = meshFrame(b, now)
					if b.mesh.Size ~= size then
						b.mesh.Size = size
					end
					parts[#parts + 1] = b.mesh
					cframes[#cframes + 1] = cf
				end
			end
		end
		if far then
			for _, r in BugView.regiments do
				if r.card then
					local cf, size = cardFrame(r, now)
					if r.card.Size ~= size then
						r.card.Size = size
					end
					parts[#parts + 1] = r.card
					cframes[#cframes + 1] = cf
				end
			end
		end
	end
	workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)

	-- Hitbox: your hero and a bug it walks into split the overlap by mass (your hero's halved against enemies), so a
	-- heavy hero shoulders through troops. Your share is moved here because your client walks your hero; the bug's
	-- share, and AI heroes', on the server (Bugs.step). Bugs in the air don't block.
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root and not (player.Character :: Model):GetAttribute("Climbing") then -- on a wall it bumps no one (HeroClimb)
		local p = root.Position
		local hit = math.max(root.Size.X, root.Size.Z) / 2
		local mass = Heroes.active(player).mass
		local x, z = p.X, p.Z
		for _, v in bumpable do
			if BugView.bugs[v.id] == v and v.h1 == 0 and (v.s or 0) == 0 then -- still alive, and on the ground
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
	if _G.cprofAdd then _G.cprofAdd("BugView", os.clock() - now) end -- PROF
end)

return BugView
