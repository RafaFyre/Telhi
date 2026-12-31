-- Draws every bug on this client from the server's snapshots (shared/BugNet.luau), in the design doc's render tiers.
-- The RIGS bugs nearest the camera are full models, put in workspace.Bugs for BugAnim to animate and moved every frame.
-- Every other bug with frames is a flipbook: a camera-facing image card that swaps between that kind's frame images
-- (BugFrames.luau) to show it walking or attacking, seen from its front, side or back, FLIP_RATE times a second.
-- Cards move every frame while visible. Sprite animation stays throttled.
-- shortcut: the doc's simple rigs tier slots in later.
-- The band plan (docs/band-plan.md section 7): the server sends live bugs one by one and blocks as layouts. A block's
-- members without a live record are drawn at their places in its ranks (layout entries, in BugView.bugs under
-- negative keys) up to the Model distance cap, nearest blocks first; past it, and past band 4, a block draws whole, and
-- so does a regiment (band 6): as rows of soldiers, the flipbook frames tiled (drawRows).
-- Strategic View reads BugView.bugs to select your creeps.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ContentProvider = game:GetService("ContentProvider")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local BugNet = require(ReplicatedStorage.Shared.BugNet)
local Rules = require(ReplicatedStorage.Shared.Rules)
local Heroes = require(ReplicatedStorage.Shared.Heroes)
local Units = require(ReplicatedStorage.Shared.Units)
local Traits = require(ReplicatedStorage.Shared.Traits)
local Sides = require(ReplicatedStorage.Shared.Sides)
local Soundscape = require(script.Parent.Soundscape)
local Gore = require(script.Parent.Gore)
local Wind = require(ReplicatedStorage.Shared.Wind)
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
local FLIP_RATE = 1 / 15 -- seconds between sprite updates
local TIER_RATE = 0.2 -- seconds between re-sorting bugs into tiers
local KEEP = 0.8 -- a bug drawn as a rig keeps it unless another is this much closer (no flicker at the edge)

local player = Players.LocalPlayer
local folder = workspace:WaitForChild("Bugs")
local templates = ReplicatedStorage.Shared.Models.Bugs
local WHITE = Color3.new(1, 1, 1)

-- Flipbook frames: one uploaded image per kind, team, view, animation and frame, ids in BugFrames.luau.
-- Cells count as the old sheets did: COLS frames per animation; per view (front, left, back, right) a walk row, then
-- an attack row. Not one SurfaceGui per card clipping a sheet: past a few hundred, Roblox stopped drawing them.
local Scale = require(ReplicatedStorage.Shared.Scale)
local FRAMES = require(script.Parent.BugFrames)
local VIEWS = { "front", "left", "back", "right" } -- viewOf's order
local COLS = 4
local WALK_FPS = 8 -- walk frames a second: one cycle in half a second, about BugAnim's stride
local FLAG_FPS = COLS * 6 / (2 * math.pi) -- a flag's frames a second: its wave at Flag.luau's FLAP.rate
local ATTACK_TIME = 0.4 -- seconds an attack takes to play through its four frames

-- A kind's frame ids per team, by cell + 1 (a flag's, under <team>Flag, by view * COLS + frame + 1); nil if any is missing, so the kind draws as a dot in the flipbook band.
local function framesOf(name: string, flag: boolean): { [string]: { string } }?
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
		if flag then
			local cloth = {}
			for i = 0, #VIEWS * COLS - 1 do
				local id = FRAMES[`{base:gsub("^Red_", "")}_{team}_{VIEWS[i // COLS + 1]}_flag_{i % COLS}`] -- (the red ants fly the black ones' cloth)
				if not id then
					return nil
				end
				cloth[i + 1] = id
			end
			out[team .. "Flag"] = cloth
		end
	end
	return out
end

-- Cards that don't just cover the bug: studs across its frames, and how far over its Body their middle is. Printed by
-- tools/render-frames.py, for each bug with a walk of its own.
-- flies: its walk frames are a wingbeat, its legs hanging.
-- flag (optional): the cloth, on a card of its own so it flaps at its own pace: studs across its frames, and where its middle
-- goes on the bug's card, a row a view: for each walk frame, then standing (a flyer's: each attack frame): studs right, studs up, radians turned.
type Card = { size: number, lift: number, flies: boolean?, flag: { size: number, at: { { { number } } } }? }
local CARDS: { [string]: Card } = {
	["Ant"] = { size = 5.10, lift = 0.06 },
	["Ant Banner Bearer"] = {
		size = 11.82, lift = 3.79,
		flag = { size = 6.81, at = {
			{ { 0.65, 2.63, -0.045 }, { 0.82, 2.61, -0.089 }, { 0.15, 2.21, -0.020 }, { 0.03, 2.57, 0.016 }, { 0.36, 3.33, 0.000 } }, -- front
			{ { -0.01, 2.50, 0.141 }, { -0.44, 2.64, 0.198 }, { -0.77, 2.82, 0.222 }, { -0.39, 3.03, 0.173 }, { 0.87, 2.75, 0.000 } }, -- left
			{ { -0.56, 2.33, 0.006 }, { -0.64, 2.59, 0.028 }, { -0.14, 2.48, -0.034 }, { -0.09, 2.60, -0.051 }, { -0.36, 2.46, 0.000 } }, -- back
			{ { -0.25, 3.00, -0.103 }, { 0.07, 3.19, -0.138 }, { 0.36, 2.87, -0.176 }, { 0.07, 3.06, -0.143 }, { -0.87, 3.11, 0.000 } }, -- right
		} },
	},
	["Ant Major"] = { size = 8.46, lift = -0.44 },
	["Beetle"] = { size = 7.27, lift = -0.39 },
	["Flea"] = { size = 3.38, lift = -0.39 },
	["Roach"] = { size = 6.78, lift = -0.50 },
	["Bee"] = { size = 8.45, lift = 1.35, flies = true },
	["Bee Banner Bearer"] = {
		size = 12.45, lift = 4.27, flies = true,
		flag = { size = 6.93, at = {
			{ { 0.94, 2.26, 0.000 }, { 0.94, 2.26, 0.000 }, { 0.94, 2.26, 0.000 }, { 0.94, 2.26, 0.000 }, { 0.94, 2.26, 0.000 }, { -0.23, 1.76, 0.104 }, { 1.42, 2.71, -0.037 }, { 1.36, 2.46, -0.037 } }, -- front
			{ { -1.05, 2.31, 0.000 }, { -1.05, 2.31, 0.000 }, { -1.05, 2.31, 0.000 }, { -1.05, 2.31, 0.000 }, { -1.05, 2.31, 0.000 }, { -1.69, 2.83, 0.018 }, { -0.44, 2.19, 0.005 }, { -0.77, 2.15, 0.010 } }, -- left
			{ { -0.94, 3.36, 0.000 }, { -0.94, 3.36, 0.000 }, { -0.94, 3.36, 0.000 }, { -0.94, 3.36, 0.000 }, { -0.94, 3.36, 0.000 }, { 0.01, 3.52, -0.080 }, { -1.34, 3.17, 0.027 }, { -1.28, 3.25, 0.026 } }, -- back
			{ { 1.05, 3.35, 0.000 }, { 1.05, 3.35, 0.000 }, { 1.05, 3.35, 0.000 }, { 1.05, 3.35, 0.000 }, { 1.05, 3.35, 0.000 }, { 1.67, 2.98, -0.049 }, { 0.43, 3.61, 0.007 }, { 0.76, 3.50, 0.004 } }, -- right
		} },
	},
	["Bumblebee"] = { size = 7.39, lift = 0.23, flies = true },
	-- Units photographed in Studio as themselves, gear, flag and all (tools/photo.mjs prints these).
	["Unit Ant Warrior"] = { size = 5.00, lift = 0.16 },
	["Unit Ant Gunner"] = { size = 4.96, lift = 0.14 },
	["Unit Queensguard"] = { size = 8.34, lift = 0.72 },
	["Unit Beetle Warrior"] = { size = 18.73, lift = 0.98 },
	["Unit War Snail"] = { size = 8.10, lift = 0.78 },
	["Unit Ant Captain"] = { size = 13.86, lift = 1.71 },
	["Unit Ant Major"] = { size = 19.78, lift = -0.63 },
	["Unit Ant Engineer"] = { size = 7.04, lift = 0.66 },
	["Unit Axe Mouse"] = { size = 15.14, lift = 0.59 },
	["Unit Axe Rat"] = { size = 12.59, lift = 0.97 },
	["Unit Bloater"] = { size = 9.89, lift = 0.62 },
	["Unit Dragonfly Dive Bomber"] = { size = 31.88, lift = -0.27, flies = true },
	["Unit Dragonfly Dropship"] = { size = 31.91, lift = 0.64, flies = true },
	["Unit Dragonfly Fighter"] = { size = 31.89, lift = 0.18, flies = true },
	["Unit Dragonfly Gunship"] = { size = 32.00, lift = -0.25, flies = true },
	["Unit Flea Blademaster"] = { size = 9.45, lift = 0.07 },
	["Unit Flea Captain"] = { size = 8.85, lift = 2.75 },
	["Unit Fungal Brute"] = { size = 15.72, lift = -0.25 },
	["Unit Giant Rabbit"] = { size = 21.31, lift = 1.42 },
	["Unit Hare"] = { size = 11.78, lift = 0.96 },
	["Unit Infected Beetle"] = { size = 7.20, lift = -0.22 },
	["Unit Infected Gunner"] = { size = 5.02, lift = 0.25 },
	["Unit Pack Roach"] = { size = 10.06, lift = 1.59 },
	["Unit Rabbit Berserker"] = { size = 4.91, lift = 0.28 },
	["Unit Rabbit Gunner"] = { size = 4.75, lift = 0.76 },
	["Unit Rabbit Mauler"] = { size = 5.30, lift = 0.75 },
	["Unit Enemy Rodent Hero"] = { size = 5.30, lift = 0.74 },
	["Unit Rabbit Swordsman"] = { size = 7.77, lift = 0.69 },
	["Unit Rat Trooper"] = { size = 4.78, lift = 0.65 },
	["Unit Red Super Major Gunner"] = { size = 17.04, lift = -1.01 },
	["Unit Red Super Major"] = { size = 20.85, lift = 1.12 },
	["Unit Roach Warrior"] = { size = 8.92, lift = 1.41 },
	["Unit Rodent Engineer"] = { size = 6.37, lift = 0.96 },
	["Unit Rumblebee Shotgunner"] = { size = 14.64, lift = 0.32 },
	["Unit Rumblebee"] = { size = 18.53, lift = 1.12 },
	["Unit Shambler"] = { size = 5.03, lift = 0.26 },
	["Unit Spider Assassin"] = { size = 7.27, lift = 0.75 },
	["Unit Spider Cutter"] = { size = 7.81, lift = 0.84 },
	["Unit Spider Loader"] = { size = 4.42, lift = 0.23 },
	["Unit Spider Lord"] = { size = 21.33, lift = -1.63 },
	["Unit Spider Machinegunner"] = { size = 8.82, lift = -0.38 },
	["Unit Spider Sniper"] = { size = 13.78, lift = -0.84 },
	["Unit Spider Trooper"] = { size = 6.25, lift = -0.07 },
	["Unit Spider Web Sniper"] = { size = 13.35, lift = -0.67 },
	["Unit Spider Webber"] = { size = 8.24, lift = -0.10 },
	["Unit Spore Runner"] = { size = 3.39, lift = -0.17 },
	["Unit Super Major Gunner"] = { size = 17.04, lift = -0.99 },
	["Unit Super Major"] = { size = 20.85, lift = 1.09 },
	["Unit Thrall"] = { size = 3.13, lift = 0.00 },
}

-- Whose frames a character model without any of its own is drawn with, far off.
local DRAWN_AS = {
	["War Snail"] = "Beetle", ["Ant Captain"] = "Ant Major", ["Rumblebee"] = "Bumblebee", ["Rumblebee Shotgunner"] = "Bumblebee", ["Super Major"] = "Ant Major", ["Flea Blademaster"] = "Flea",
}
-- The frames a unit is drawn with far off, and their card. (The ant's feet stay on the ground, whoever borrows it.)
-- Third: they're red ants' for whom the black ones' photos stand in.
local function drawnAs(s, bodyY: number): ({ [string]: { string } }?, Card?, boolean?)
	local own = "Unit " .. s.name -- its own photos, once they're all uploaded
	local kind = "Unit " .. s.model -- a dragonfly's: its kind's, whoever its crew, till then
	local photos, card = framesOf(own, false), CARDS[own] or s.riders and CARDS[kind]
	if photos and card then
		return photos, card
	end
	photos = s.riders and framesOf(kind, false)
	if photos and card then
		return photos, card, s.look == Units.RED
	end
	local model: string = s.model
	if s.flag then -- one with a flag of his own (a general): without it, as a frame's would be the team's
		model = model:gsub(" Banner Bearer", "")
	end
	-- (without its photos a dragonfly is drawn as its pilot)
	for _, name in { if table.find(s.armor or {}, "War Banner") then "Ant Banner Bearer" else model, if s.riders then Units.byName[s.riders[1]].model else DRAWN_AS[model] } do
		local card = CARDS[name]
		local flagged = card ~= nil and card.flag ~= nil
		-- (the red ants' own, or the black ones' until theirs are uploaded)
		local frames = s.look and s.look.frames and framesOf(s.look.frames .. name, flagged) or framesOf(name, flagged)
		if frames then
			if card and name ~= s.model then
				card = table.clone(card)
				card.lift += ((templates:WaitForChild(name) :: Model):WaitForChild("Body") :: BasePart).Position.Y - bodyY
			end
			return frames, card
		end
	end
	return nil, nil
end

-- Per kind: model, height its Body stands at, color and dot size.
local looks = {}
for i, s in BugNet.kinds do
	local character = templates:WaitForChild(s.model) :: Model -- (the War Turtles' come from the server)
	character:WaitForChild("Body")
	local ext = character:GetExtentsSize() -- without its gear: a long spear doesn't make a bigger dot
	local m = Units.build(s)
	local body = m.Body :: BasePart
	local frames, card, borrowed = drawnAs(s, body.Position.Y)
	looks[i] = {
		-- tilt: the Body's own lean in its model (the Ant's tips forward), kept when it's turned to face its way
		model = m, stats = s, y = body.Position.Y + (s.platform or 0), tilt = body.CFrame.Rotation, color = body.Color, dot = s.dot or math.max(ext.X, ext.Y, ext.Z) * 0.6,
		radius = math.max(body.Size.X, body.Size.Z) / 2 + Config.Field.hitboxPad, -- its hitbox, as on the server (Bugs.spawn)
		sound = if s.ranged then Soundscape.shotOf(s) else "melee", -- its attack's
		ranged = s.ranged == true, flea = s.model:find("Flea") ~= nil,
		frames = frames, card = card, borrowed = borrowed,
		fly = s.traits.fly, -- studs up it flies, when it does (Traits)
	}
end

-- Battle sounds, from each bug's attack count: its shot or blow (Soundscape), and a flea war cry when fleas engage.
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
local SHOUT_COOLDOWN = 90
local shoutReady = 0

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
	if look.sound then
		Soundscape.play(look.sound, Vector3.new(x, Surfaces.ground(x, z) + 2, z))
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

-- Use baked shading while retaining depth occlusion.
local function addSprite(part: BasePart, face: Enum.NormalId)
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(128, 128)
	gui.LightInfluence = 0
	gui.Brightness = 1
	gui.AlwaysOnTop = false
	gui.Active = false
	local sprite = Instance.new("ImageLabel")
	sprite.Name = "Sprite"
	sprite.BackgroundTransparency = 1
	sprite.Size = UDim2.fromScale(1, 1)
	sprite.Parent = gui
	gui.Parent = part
end

-- Distant dots show the sprite on both sides.
local dotFolder = Instance.new("Folder")
dotFolder.Name = "BugDots"
dotFolder.Parent = workspace
local quad = Instance.new("Part")
for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
	addSprite(quad, face)
end
quad.Transparency = 1
quad.Anchored, quad.CanCollide, quad.CanQuery, quad.CanTouch, quad.CastShadow = true, false, false, false, false
local freeDots = {}
local SELECT_COLOR = Color3.fromRGB(120, 255, 120)
-- Renders of the Flea (tools/render-bug.js), one per team flag. Upload assets/sprites/Flea_*.png
-- (Studio: Asset Manager > Bulk Import) and paste each image's id here.
-- Only a kind with no frames draws as the Flea (spriteOf).
local SPRITES = {
	ally = "rbxassetid://81894306400900",
	enemy = "rbxassetid://140573071914517",
}
local function spriteOf(ally: boolean, kind: number?): string -- a kind standing, from the front
	local team = if ally then "ally" else "enemy"
	local frames = kind and looks[kind] and looks[kind].frames
	return if frames then frames[team][COLS + 1] else SPRITES[team]
end
-- Visible cards request their images directly. Warm the rest gradually instead
-- of constructing and submitting the entire animation library on the first frame.
task.spawn(function()
	local batch, seen = {}, {}
	local function flush()
		ContentProvider:PreloadAsync(batch)
		for _, image in batch do image:Destroy() end
		table.clear(batch)
		task.wait(0.1)
	end
	local function warm(id)
		if id ~= "" and not seen[id] then
			seen[id] = true
			local image = Instance.new("ImageLabel")
			image.Image = id
			table.insert(batch, image)
			if #batch == 16 then flush() end
		end
	end
	warm(SPRITES.ally)
	warm(SPRITES.enemy)
	-- Preload standing images used for dots. Animation frames load on demand.
	for name, id in FRAMES do
		if name:match("_front_attack_0$") then warm(id) end
	end
	if #batch > 0 then flush() end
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
-- Tiny cards share a facing until either screen axis rotates enough to
-- matter. Translation and the animation clock still advance every frame.
local distantRot = camRot
local function refreshFacing(old, current)
	local dx,dy = old.RightVector-current.RightVector,old.UpVector-current.UpVector
	return dx:Dot(dx)+dy:Dot(dy) >= 0.0001
end
-- The other cards without a flag share one of three facings, by id: each is renewed in its own frame of three, or at once when the camera
-- has swung further than FAST (a card that far off its facing is still under a pixel out at its edges). So a camera turning
-- gently moves a third of them a frame.
local FAST = 0.0025 -- radians, squared
local shared = {} :: { CFrame }
local function shareFacing(current: CFrame, frame: number)
	for g = 1, 3 do
		local old = shared[g]
		if not old then
			shared[g] = current
		elseif old ~= current then
			local dx,dy = old.RightVector-current.RightVector,old.UpVector-current.UpVector
			local d = dx:Dot(dx)+dy:Dot(dy)
			if d >= FAST or (d >= 0.0001 and frame % 3 == g - 1) then shared[g] = current end
		end
	end
end
local function useDistantFacing(v, depth, focal)
	return not v.flag and not v.selected and depth > 100 and depth*32 > v.spriteSize*focal
end

-- Where a card (a dot's or a flipbook's) goes for a bug at p: facing the camera's way, like a billboard (the quad is
-- double-sided and faces +Z).
local function flipFrame(v, p: Vector3, rotation: CFrame?): CFrame
	local card = looks[v.kind].card
	return (rotation or camRot) + (if card then p + Vector3.yAxis * card.lift else p)
end
local function dotFrame(v, now: number): CFrame
	return flipFrame(v, BugView.position(v, now))
end

-- Only individual sprites enter this set. Formation flags travel with their rows.
local sprites = {}
local function takeDot(v)
	sprites[v] = true
	local p = table.remove(freeDots) or quad:Clone()
	local look = looks[v.kind]
	local s = if look.card then look.card.size else look.dot * 1.5
	p.Size = Vector3.new(s, s, 0.05)
	v.spriteSize = s
	local tex = spriteOf(v.ally, v.kind)
	for _, d in p:GetChildren() do
		if d:IsA("SurfaceGui") then
			d.Sprite.Image = tex
		end
	end
	p.CFrame = dotFrame(v, os.clock())
	mark(p, v.selected == true)
	p.Parent = dotFolder
	v.dot = p
end

local function dropDot(v)
	if v.dot then
		sprites[v] = nil
		mark(v.dot, false)
		v.dot.Parent = nil
		table.insert(freeDots, v.dot)
		v.spriteFrame = nil
		v.dot = nil
	end
end

-- Flipbooks and flags use the camera-facing back face.
local flipBase = Instance.new("Part")
flipBase.Transparency = 1
flipBase.Anchored, flipBase.CanCollide, flipBase.CanQuery, flipBase.CanTouch, flipBase.CastShadow = true, false, false, false, false
addSprite(flipBase, Enum.NormalId.Back)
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

-- Which way a bug faces: the way it walks. Once it has stood in its block's ranks a second it faces the block's way: a
-- block that shuffles back to make room would leave everyone showing the enemy their backs. Not one still striking what
-- it walked up to; a shooter fires from its place in the ranks.
local function yawOf(v, now: number): number
	local b = not v.layout and BugView.blocks[v.block]
	if not b or v.s == Scale.ID or now - (v.walkedAt or 0) < 1 or (now - (v.attackAt or 0) < 2 and not looks[v.kind].stats.ranged) then
		return v.yaw
	end
	return math.atan2(-math.sin(b.facing), -math.cos(b.facing))
end

-- The sheet cell a flipbook shows now: an attack plays once from its start, a moving bug walks, a still one stands (the
-- attack's first frame: a walk's may be mid-run). A flyer with frames of its own
-- beats its wings (its walk) in the air and, with no frames of it walking, on the march.
-- at: where it is now, if the caller has it already.
local function cellOf(v, now: number, at: Vector3?): (number, number)
	local p = at or BugView.position(v, now)
	local cam = camCF.Position
	local view = viewOf(yawOf(v, now), cam.X - p.X, cam.Z - p.Z)
	if v.attackAt and now - v.attackAt < ATTACK_TIME then
		return math.floor((now - v.attackAt) / ATTACK_TIME * COLS), view * 2 + 1
	end
	local walking
	local look = looks[v.kind]
	local up = look.fly ~= nil and (if v.layout then v.layout.aloft == true else v.h1 > 1)
	if v.layout then -- a layout entry walks while its block marches
		walking = v.layout.vx * v.layout.vx + v.layout.vz * v.layout.vz > 0.01
	else
		local mx, mz = v.x1 - v.x0, v.z1 - v.z0
		walking = if v.s == Scale.ID then now - (v.walkedAt or 0) < 0.3 else now < v.t1 and mx * mx + mz * mz > 0.01
	end
	if look.card and look.card.flies and (up or walking) then
		return math.floor(now / FLIP_RATE + v.id) % COLS, view * 2 -- as fast as cards change: wings blur
	elseif up then
		walking = false -- in a walker's frames: its legs hang still
	end
	if not walking then
		return 0, view * 2 + 1
	end
	return math.floor(now * WALK_FPS + v.id) % COLS, view * 2
end

local function showCell(v, now: number, p: Vector3?)
	local col, row = cellOf(v, now, p)
	local cell = row * COLS + col
	if cell ~= v.cell then
		v.cell = cell
		v.flipImage.Image = looks[v.kind].frames[if v.ally then "ally" else "enemy"][cell + 1]
	end
end

-- The cloth in the bearers' flag frames (both kinds carry the same one): the yaw it streams at on a bug of yaw 0, and by view, from
-- its edge at the pole to the frame's middle: studs right, studs up; and radians the pole leans.
local CLOTH_YAW = -2.499
local CLOTH = { { -1.825, 1.780, -0.302 }, { 2.368, 1.542, 0.167 }, { 1.825, -0.587, 0.263 }, { -2.368, -0.277, -0.125 } }
-- By the view of the bearer, then of the cloth: from where the bearer's own view of it goes to where this one does, on the same pole.
local BLOWN = {}
for i, own in CLOTH do
	BLOWN[i] = {}
	for j, c in CLOTH do
		BLOWN[i][j] = CFrame.new(-own[1], -own[2], 0) * CFrame.Angles(0, 0, own[3] - c[3]) * CFrame.new(c[1], c[2], 0)
	end
end

-- Shows a flag's frame for now, the one nearest to how it looks streaming downwind, and says where it goes: on its bearer's card (at cf, showing v.cell), just behind the pole.
local function flagFrame(v, now: number, cf: CFrame): CFrame
	local look = looks[v.kind]
	local row, col = v.cell // COLS, v.cell % COLS
	local view = row // 2
	local blown = viewOf(Wind.yaw() - CLOTH_YAW, camCF.X - cf.X, camCF.Z - cf.Z)
	local cell = blown * COLS + math.floor(now * FLAG_FPS + v.id * 0.37) % COLS -- (so a crowd's don't flap in step)
	if cell ~= v.flagCell then
		v.flagCell = cell
		v.flagImage.Image = look.frames[if v.ally then "allyFlag" else "enemyFlag"][cell + 1]
	end
	local grow = v.grow or 1
	local spots = look.card.flag.at[view + 1]
	local at = if row % 2 == 0 then spots[col + 1] else spots[COLS + 1 + col] or spots[COLS + 1]
	local to = BLOWN[view + 1][blown + 1]
	return cf * CFrame.new(at[1] * grow, at[2] * grow, -0.1) * CFrame.Angles(0, 0, at[3]) * (to.Rotation + to.Position * grow)
end

local function takeFlip(v, at: Vector3?)
	if not at then sprites[v] = true end
	local p = table.remove(freeFlips) or flipBase:Clone()
	local look = looks[v.kind]
	local s = if look.card then look.card.size else look.dot * 1.5
	p.Size = Vector3.new(s, s, 0.05)
	v.spriteSize = s
	v.flip, v.flipImage, v.cell = p, p.SurfaceGui.Sprite, nil
	at = at or BugView.position(v, os.clock())
	showCell(v, os.clock(), at)
	p.CFrame = flipFrame(v, at)
	mark(p, v.selected == true)
	p.Parent = dotFolder
	if look.card and look.card.flag then
		local f = table.remove(freeFlips) or flipBase:Clone()
		f.Size = Vector3.new(look.card.flag.size, look.card.flag.size, 0.05)
		v.flag, v.flagImage, v.flagCell = f, f.SurfaceGui.Sprite, nil
		f.CFrame = flagFrame(v, os.clock(), p.CFrame)
		f.Parent = dotFolder
	end
end

local function dropFlip(v)
	if v.flip then
		sprites[v] = nil
		mark(v.flip, false)
		v.flip.Parent = nil
		table.insert(freeFlips, v.flip)
		v.spriteFrame, v.flagFrame = nil, nil
		v.flip, v.flipImage = nil, nil
		if v.flag then
			v.flag.Parent = nil
			table.insert(freeFlips, v.flag)
			v.flag, v.flagImage = nil, nil
		end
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

local welded = {} :: { [number]: Model } -- by rigKey: a rig put together once, for the rest to be copied from
local rigged = {} -- the bugs drawn as rigs now, as keys: the only ones moved every frame
local rigFrame -- (v, now) -> CFrame, with the surface helpers below
local function inColors(q: BasePart, look, ally: boolean)
	if q.Name == "Banner" then
		q.Color = look.stats.flag or if ally then Config.Flags.ally else Config.Flags.enemy
	elseif q.Name == "TeamBand" then -- the ants' arm bands: always the team's, a general's too
		q.Color = if ally then Config.Flags.ally else Config.Flags.enemy
	end
end
local function makeRig(v)
	local look = looks[v.kind]
	local pool = freeRigs[rigKey(v)]
	local m = pool and table.remove(pool)
	local body
	if m then
		body = m.Body :: BasePart
	elseif welded[rigKey(v)] then
		m = welded[rigKey(v)]:Clone()
		body = m.Body :: BasePart
	else
		m = look.model:Clone()
		body = m.Body :: BasePart
		-- Weld every part to Body so the model moves as one (welds, not WeldConstraints: BugAnim poses legs and weapons).
		for _, q in m:GetDescendants() do
			if q:IsA("BasePart") and q ~= body then
				inColors(q, look, v.ally)
				q.Anchored, q.CanCollide, q.Massless = false, false, true
				local w = Instance.new("Weld")
				w.Part0, w.Part1 = body, q
				w.C0 = body.CFrame:ToObjectSpace(q.CFrame)
				w.Parent = q
			end
		end
		body.Anchored = true
		welded[rigKey(v)] = m:Clone()
	end
	v.model, v.body, v.aloft = m, body, nil
	rigged[v] = true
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
		rigged[v] = nil
	end
end

-- For Corpses.luau: a kind's model, not welded, and a part of it in its team's colours; and its picture, standing, on a card of its own (faces its Back).
function BugView.dead(kind: number): Model
	return looks[kind].model:Clone()
end
function BugView.tint(q: BasePart, kind: number, ally: boolean)
	inColors(q, looks[kind], ally)
end
function BugView.card(kind: number, ally: boolean): Part
	local look, p = looks[kind], flipBase:Clone()
	local s = if look.card then look.card.size else look.dot * 1.5
	p.Size = Vector3.new(s, s, 0.05)
	p.SurfaceGui.Sprite.Image = spriteOf(ally, kind)
	return p
end
-- Kind's photo flying `yaw`'s way, seen from dx, dz of it, at frame col (0 to 3) of its wingbeat; studs across it; and whether it's its black twin's, for want of its own.
function BugView.flying(kind: number, ally: boolean, yaw: number, dx: number, dz: number, col: number): (string, number, boolean)
	local look = looks[kind]
	local size = if look.card then look.card.size else look.dot * 1.5
	if not look.frames then
		return spriteOf(ally, kind), size, look.borrowed == true
	end
	return look.frames[if ally then "ally" else "enemy"][viewOf(yaw, dx, dz) * 2 * COLS + col + 1], size, look.borrowed == true
end
-- Where the Body of a bug that has just died was drawn, if it was a rig: the word that it's gone may come before or after Fx.die.
local fell = {} :: { [number]: CFrame }
function BugView.fallen(id: number): CFrame?
	local v = BugView.bugs[id]
	if v and v.body then
		v.posed = function() -- out of sight till it's removed: its corpse is there now
			return CFrame.new(0, -500, 0)
		end
		return v.body.CFrame
	end
	return fell[id]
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
-- { id, ally, alive, kind, kind2, x, z, vx, vz, facing, state, at, synth = { [slot]: key }, rows = drawn whole: { part, sprite }, flags = its flagbearers then }
BugView.blocks = {} :: { [number]: any }
-- Regiments, by id: { ..., at, rows, flags, kind: its commonest troop's, kind2: its flagbearers' or 0 }.
BugView.regiments = {} :: { [number]: any }
local STALE_BLOCK = 35 -- seconds without a record: a block the server stopped telling us about (refreshes are 30 s)
local F = Config.Field

-- Anchor motion is independent of terrain, row layout and animation updates.
-- Keep ownership separate from scheduling. Resting rows stay addressable
-- by packet handlers but have no per-frame work. Strides are 1, 2 or 4.
local movingRows = {}
local rowGroups = {{},{},{},{},{},{},{}}
local function forgetRows(rows)
	local m = movingRows[rows]
	if m then
		m.group[rows] = nil
		movingRows[rows] = nil
	end
end
local function wakeRows(rows, c)
	local m = movingRows[rows]
	if not m then return end
	m.c = c
	if m.restAt then
		m.restAt = nil
		m.group[rows] = m
	end
end
local function blockXZ(b, now: number): (number, number)
	local t = math.min(now - b.at + (b.transit or 0), STALE_BLOCK)
	local x = b.x or (b.x1 + b.x2) * 0.5
	local z = b.z or (b.z1 + b.z2) * 0.5
	local weight = math.max(0, 1 - (now - b.at) / 0.15)
	return x + b.vx * t + (b.errX or 0) * weight, z + b.vz * t + (b.errZ or 0) * weight
end

local function reconcile(old, nextRecord, now, transit)
	local x, z = blockXZ(old, now)
	local dx = x - (nextRecord.x or (nextRecord.x1 + nextRecord.x2) * 0.5) - nextRecord.vx * transit
	local dz = z - (nextRecord.z or (nextRecord.z1 + nextRecord.z2) * 0.5) - nextRecord.vz * transit
	-- Short movement records inherit the side and surface.
	local changed = nextRecord.ally ~= nil and (old.s ~= nextRecord.s or old.ally ~= nextRecord.ally)
	if changed or dx*dx + dz*dz > 32*32 then
		dx, dz = 0, 0
	end
	old.errX, old.errZ = dx, dz
end

-- A slot's place in a block's ranks, as Bugs.spot on the server (Surfaces.place: wrapped over edges, single file on a
-- wire): its surface (0 the ground) and u, v there (world x, z on the ground).
-- A block in the air is a swarm: each is off its place by its Traits.drift. One on foot keeps its ranks.
-- A miniboss's own block (BugNet.RETINUE): how many abreast a block stands, and which slot of his is him.
local function filesOf(b): number
	return if BugNet.leads[b.kind] then BugNet.RETINUE else F.files
end
local function bossSlot(b): number
	return if b.alive >= BugNet.RETINUE then 2 else 1
end
local function seedOf(b, slot: number): number
	return b.id * F.size + slot
end
-- Cached per block until it moves or turns (a block standing still is placed once, not every frame).
local function spotOf(b, slot: number, now: number): (number, number, number)
	local c = b.spots
	-- Extrapolate once per formation and frame, independent of rank count.
	if not c or c.now ~= now or c.list ~= Surfaces.list then
		local x, z = blockXZ(b, now)
		if not c or c.list ~= Surfaces.list or c.x ~= x or c.z ~= z or c.facing ~= b.facing or c.s ~= b.s or c.aloft ~= b.aloft then
			c = c or {}
			table.clear(c)
			c.list, c.x, c.z, c.facing, c.s, c.aloft = Surfaces.list, x, z, b.facing, b.s, b.aloft
			c.fx, c.fz = math.sin(b.facing), math.cos(b.facing)
			b.spots = c
		end
		c.now = now
	end
	local i = slot * 3
	local s = c[i - 2]
	if s == nil then
		local u, v
		s, u, v = Surfaces.place(b.s or 0, c.x, c.z, c.fx, c.fz, slot, filesOf(b), F.spacing)
		if s == 0 and b.aloft then
			local dx, _, dz = Traits.drift(seedOf(b, slot))
			u, v = u + dx, v + dz
		end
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

-- How high the middle of a block of flyers is drawn: up at its cruise, or on the ground while it's on foot (as
-- Bugs.step has live ones), going from one to the other at RISE studs a second. 0 for a block on foot.
-- shortcut: not over roofs, which only live bugs rise for; a far block goes through one taller than it flies.
local RISE = 24
local function altOf(b, now: number): number
	local look = looks[b.kind]
	local fly = look and look.fly
	if not fly then
		return 0
	end
	local want = if b.aloft then fly else 0 -- (a regiment has no aloft: far off, all march)
	local up = b.alt or want
	local most = RISE * math.max(0, now - (b.altAt or now)) -- the clock can step back a little
	b.alt, b.altAt = up + math.clamp(want - up, -most, most), now
	return b.alt
end
-- A layout entry's: at its own height in the swarm, bobbing at its own time.
local function flightOf(v, now: number): number
	local up = altOf(v.layout, now)
	return if up > 0 then math.max(0, up + select(2, Traits.drift(seedOf(v.layout, v.slot))) + 0.5 * math.sin(now * 2.2 + v.slot * 1.7)) else 0
end

-- Where v is on its surface now: x, z (u, v off the ground) and its height off it, between its last two records.
local function glide(v, now: number): (number, number, number)
	local a = math.clamp((now - v.t0) / (v.t1 - v.t0), 0, 1)
	return v.x0 + (v.x1 - v.x0) * a, v.z0 + (v.z1 - v.z0) * a, v.h0 + (v.h1 - v.h0) * a
end

-- One on a war beast (Scale.ID; server Scaling.luau), at world x, z and h over the ground: on the hide as it's drawn, facing
-- the way it last went over it (v.way).
local function onHide(v, x: number, z: number, h: number): CFrame
	local p, n = Scale.skin(Vector3.new(x, Surfaces.ground(x, z) + h, z))
	p += n * looks[v.kind].y
	local way = v.way or Vector3.zAxis
	way -= n * way:Dot(n)
	if way.Magnitude < 0.05 then
		way = if math.abs(n.X) < 0.7 then Vector3.xAxis - n * n.X else Vector3.zAxis - n * n.Z
	end
	return CFrame.lookAt(p, p + way, n)
end

-- Where v stands, as a CFrame turned to its surface (Surfaces.frame), blending over TURN from the turn it had
-- when it last crossed onto another surface.
local TURN = 0.15
local function surfaceFrame(v, now: number): CFrame
	local cf
	if v.layout then
		local s, x, z = spotOf(v.layout, v.slot, now)
		cf = Surfaces.frame(s, x, z, looks[v.kind].y + flightOf(v, now))
	else
		local x, z, h = glide(v, now)
		cf = if v.s == Scale.ID then onHide(v, x, z, h) else Surfaces.frame(v.s, x, z, looks[v.kind].y + h)
	end
	if v.turnAt and now - v.turnAt < TURN then
		cf = CFrame.new(cf.Position) * v.turn0:Lerp(cf.Rotation, (now - v.turnAt) / TURN)
	end
	return cf
end

-- Only reuse fixed terrain samples. Cinderveil refines heights with
-- camera-dependent raycasts, so its detailed surface remains live.
local moundsAt = 0
local function standAt(v, id, x, z, h)
	if moundsAt ~= Surfaces.moundTurn then -- only those by the mounds that changed read the ground again
		local all = Surfaces.moundTurn > moundsAt + 1
		moundsAt = Surfaces.moundTurn
		for _, o in BugView.bugs do
			local c = o.floorSample
			if c and (all or Surfaces.moundMoved(c.x, c.z)) then
				c.ground = nil
			end
		end
	end
	local ground = Surfaces.list[id] or Surfaces.list[1]
	if not ground or not ground.heights or ground.detail or ground.kind~=Surfaces.GROUND then
		return Surfaces.stand(id,x,z,h)
	end
	local cached = v.floorSample
	if cached and cached.ground==ground and cached.heights==ground.heights
		and cached.x==x and cached.z==z and cached.h==h then
		return cached.p
	end
	local p = Surfaces.stand(id,x,z,h)
	cached = cached or {}
	cached.ground,cached.heights = ground,ground.heights
	cached.x,cached.z,cached.h,cached.p = x,z,h,p
	v.floorSample = cached
	return p
end

-- surfaceFrame's Position, without working out which way it's turned: asked for every bug.
function BugView.position(v, now: number): Vector3
	if v.layout then
		local s, x, z = spotOf(v.layout, v.slot, now)
		return standAt(v, s, x, z, looks[v.kind].y + flightOf(v, now))
	end
	local x, z, h = glide(v, now)
	if v.s == Scale.ID then
		return onHide(v, x, z, h).Position
	end
	return standAt(v, v.s, x, z, looks[v.kind].y + h)
end

-- How far along a ray from `from` (`way`: a unit vector) the first enemy is, or nil past `reach`: what the cursor is on.
-- Most bugs are drawn as pictures, which raycasts go through.
function BugView.pointed(from: Vector3, way: Vector3, reach: number): number?
	local now, first = os.clock(), nil
	for _, v in BugView.bugs do
		if not v.ally then
			local off = BugView.position(v, now) - from
			local along = off:Dot(way)
			if along > 0 and along < reach and (off - way * along).Magnitude <= looks[v.kind].radius then
				first, reach = along, along
			end
		end
	end
	return first
end

-- What a bug has just shot at (with tail: with its second gun). One in no block turns to it, until it next walks. A
-- dragonfly's rig has it too: BugAnim turns the gun to it (the rear one with tail).
function BugView.aim(v, at: Vector3, tail: boolean)
	if not looks[v.kind].stats.riders then
		if not tail and not BugView.blocks[v.block] and v.s ~= Scale.ID then
			local way = surfaceFrame(v, os.clock()):PointToObjectSpace(at)
			v.yaw = math.atan2(-way.X, -way.Z)
		end
	elseif v.body then
		v.body:SetAttribute(if tail then "TailAt" else "AimAt", at)
		if tail then
			v.body:SetAttribute("Tail", (v.body:GetAttribute("Tail") or 0) + 1)
		else
			v.aimAt, v.aimed = at, os.clock()
		end
	end
end

-- A rig's body: on its surface, turned to its heading there.
local TURN = 3.5 -- radians a second a dragonfly turns at the most
function rigFrame(v, now: number): CFrame
	local look = looks[v.kind]
	local yaw = if v.s == Scale.ID then 0 else yawOf(v, now) -- (onHide has turned it)
	if look.stats.riders then
		if look.stats.flight == "orbit" and v.aimAt and now - v.aimed < 2 then -- its left side square to the enemy it circles: its gun hardly turns
			local p = BugView.position(v, now)
			yaw = math.atan2(v.aimAt.Z - p.Z, p.X - v.aimAt.X)
		end
		local by = (yaw - (v.turned or yaw) + math.pi) % (2 * math.pi) - math.pi
		local most = TURN * math.clamp(now - (v.turnedAt or now), 0, 0.1)
		yaw -= by - math.clamp(by, -most, most)
		v.turned, v.turnedAt = yaw, now
	end
	local cf = surfaceFrame(v, now) * CFrame.Angles(0, yaw, 0) * look.tilt
	return if v.posed then v.posed(look, cf, now) else cf -- staggered, or being executed (Execution.luau)
end

-- The record a bug goes by now: a block's member gets a new one when the server starts sending it by itself. nil: it's dead or gone.
function BugView.current(v)
	if BugView.bugs[v.id] == v then
		return v
	end
	local slots = v.layout and liveBySlot[v.layout.id]
	local id = slots and slots[v.slot]
	return id and BugView.bugs[id]
end

function BugView.look(v)
	return looks[v.kind]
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

-- Blocks and regiments drawn whole: rows of soldiers, each row one clear Part with the kind's flipbook frame tiled along
-- it, a bug a tile. The rows stand across the camera's view (ranks from the front or back, files from the side), lean to
-- face it like the flipbooks, and walk or fight as they do.
-- Its flagbearers stand among them, so the team shows from afar: the one of a block that has him, a regiment's one in F.big.
local REGIMENT_FLAGS = 10 -- most in one regiment
local detailScale, focalPixels = 1,800
local BLOCK_ROWS, REGIMENT_ROWS = 5, 24 -- most rows drawn for one: past that a deep one is thinned, not cut short
local meshFolder = Instance.new("Folder")
meshFolder.Name = "BugBlocks"
meshFolder.Parent = workspace
local parts, cframes = {}, {} -- what to move this frame; reused each frame (cleared, not remade): less garbage
local rowBase = flipBase:Clone()
-- Repeat a single frame across the row using one GUI.
rowBase.SurfaceGui.Sprite.ScaleType = Enum.ScaleType.Tile
rowBase.SurfaceGui.Sprite.TileSize = UDim2.fromOffset(128, 128)
local freeRows = {}
local function dropRows(c, keep: number)
	for i = #c.rows, keep + 1, -1 do
		local row = table.remove(c.rows)
		row.part.Parent = nil
		table.insert(freeRows, row)
	end
	if keep == 0 then
		c.drawCache = nil
		forgetRows(c.rows)
		for _, v in c.flags do
			dropFlip(v)
		end
		table.clear(c.flags)
	end
end

-- How many bugs side by side fill `across` studs, and how many such rows `count` bugs make.
local function rowsOf(count: number, across: number, size: number, most: number): (number, number)
	local n = math.max(1, math.round(across / size))
	return n, math.clamp(math.ceil(count / n), 1, most)
end
do
	local n, rows = rowsOf(20, 50, 5.1, 5)
	assert(n == 10 and rows == 2, "a block of ants: its two ranks")
	n, rows = rowsOf(20, 50, 8.45, 5)
	assert(n == 6 and rows == 4, "bees are wider: fewer a row, more rows")
	n, rows = rowsOf(20, 10, 5.1, 5)
	assert(n == 2 and rows == 5, "from the side: its files, thinned")
end

-- The kinds its rows take turns at. Not a flagbearer's: a block has one (drawFlags), not a row of them.
local function rowKinds(c): (number, number)
	local a = if looks[c.kind] then c.kind else BugNet.kindOf["Flea"]
	return a, if looks[c.kind2] and not BugNet.bears[c.kind2] then c.kind2 else a
end

-- The frame a row shows now (as cellOf for one bug). i: so the rows aren't in step.
local function rowFrame(c, look, kind: number, view: number, i: number, now: number): string
	if not look.frames then
		return spriteOf(c.ally, kind)
	end
	local col, row = 0, view * 2 + 1 -- standing
	local phase = c.id + i * 1.3
	if c.state == BugNet.STATE.fighting and (now + phase * 0.37) % 1 < ATTACK_TIME then
		col = math.floor((now + phase * 0.37) % 1 / ATTACK_TIME * COLS)
	elseif look.card and look.card.flies and (c.aloft or c.vx * c.vx + c.vz * c.vz > 0.01) then
		col, row = math.floor(now / FLIP_RATE + phase) % COLS, view * 2
	elseif not c.aloft and c.vx * c.vx + c.vz * c.vz > 0.01 then
		col, row = math.floor(now * WALK_FPS + phase) % COLS, view * 2
	end
	return look.frames[if c.ally then "ally" else "enemy"][row * COLS + col + 1]
end

-- The same for a miniboss's two, at his sides. They're drawn bigger the farther off they are, so that he can be found from across the field.
local GROW_FROM, GROW_MOST = 250, 5 -- studs off up to which they're their own size; times it at most
local function drawRetinue(c, cf: CFrame, turn: CFrame, now: number)
	local look, n = looks[c.kind2], c.alive - 1
	if not (BugNet.bears[c.kind2] and look and look.card and look.card.flag) then
		n = 0
	end
	for i = #c.flags, n + 1, -1 do
		dropFlip(table.remove(c.flags))
	end
	local grow = math.clamp(math.ceil((camCF.Position - cf.Position).Magnitude / GROW_FROM * 2) / 2, 1, GROW_MOST) -- (by halves: they aren't resized every frame)
	local face = cf.LookVector
	for i = 1, n do
		local v = c.flags[i]
		if v and (v.kind ~= c.kind2 or v.ally ~= c.ally) then
			dropFlip(v)
			v = nil
		end
		if not v then
			v = { id = c.id + i, kind = c.kind2, ally = c.ally, layout = c }
			c.flags[i] = v
		end
		v.layout, v.yaw = c, math.atan2(-face.X, -face.Z)
		local p = cf * Vector3.new((if i == 1 then -1 else 1) * F.spacing * grow, look.y * grow - 0.6, 0)
		if not v.flip then
			v.grow = nil
			takeFlip(v, p)
		end
		if v.grow ~= grow then
			v.grow = grow
			local s, f = look.card.size * grow, look.card.flag.size * grow
			v.flip.Size, v.flag.Size = Vector3.new(s, s, 0.05), Vector3.new(f, f, 0.05)
		end
		showCell(v, now, p)
		local at = turn + (p + Vector3.yAxis * look.card.lift * grow)
		v.cardBase, v.flagBase = at, flagFrame(v, now, at)
		if v.spriteFrame ~= at then
			v.spriteFrame = at
			parts[#parts + 1], cframes[#cframes + 1] = v.flip, at
		end
		if v.flagFrame ~= v.flagBase then
			v.flagFrame = v.flagBase
			parts[#parts + 1], cframes[#cframes + 1] = v.flag, v.flagBase
		end
	end
end

-- Draws c's flagbearers among its rows, turned as they are: the flipbook's card and flag, for a bug without a record.
local function drawFlags(c, count: number, cf: CFrame, size: Vector3, turn: CFrame, drape: boolean, alt: number, now: number)
	if BugNet.leads[c.kind] and c.alive then
		drawRetinue(c, cf, turn, now)
		return
	end
	local look = looks[c.kind2]
	if not (BugNet.bears[c.kind2] and (drape or c.flag > 0) and look and look.card and look.card.flag) then
		for _, v in c.flags do
			dropFlip(v)
		end
		table.clear(c.flags)
		return
	end
	local n = if drape then math.clamp(math.round(count / F.big), 1, REGIMENT_FLAGS) else 1
	for i = #c.flags, n + 1, -1 do
		dropFlip(table.remove(c.flags))
	end
	local face = cf.LookVector
	for i = 1, n do
		local p
		if drape then -- down the middle, each at the centre of his 200
			p = cf * Vector3.new(0, 0, ((i - 0.5) / n - 0.5) * size.Z)
			p = Vector3.new(p.X, Surfaces.ground(p.X, p.Z) + 0.6 + alt, p.Z)
		else
			local file, rank = (c.flag - 1) % F.files, (c.flag - 1) // F.files -- as spotOf has him up close
			p = cf * Vector3.new((file - (F.files - 1) / 2) * F.spacing, 0, (rank + 0.5) * F.spacing - size.Z / 2)
		end
		if c.aloft then
			p += Vector3.new(Traits.drift(seedOf(c, if drape then i else c.flag)))
		end
		p += cf.UpVector * (look.y - 0.6)
		local v = c.flags[i]
		if v and (v.kind ~= c.kind2 or v.ally ~= c.ally) then
			dropFlip(v)
			v = nil
		end
		if not v then
			v = { id = c.id + i, kind = c.kind2, ally = c.ally, layout = c }
			c.flags[i] = v
		end
		v.layout, v.yaw = c, math.atan2(-face.X, -face.Z) -- the newest record
		if not v.flip then
			takeFlip(v, p)
		end
		showCell(v, now, p)
		local at = turn + (p + Vector3.yAxis * look.card.lift)
		v.cardBase, v.flagBase = at, flagFrame(v, now, at)
		-- Sliding also updates these transforms. dropFlip clears both on pool return.
		if v.spriteFrame ~= at then
			v.spriteFrame = at
			parts[#parts + 1], cframes[#cframes + 1] = v.flip, at
		end
		if v.flagFrame ~= v.flagBase then
			v.flagFrame = v.flagBase
			parts[#parts + 1], cframes[#cframes + 1] = v.flag, v.flagBase
		end
	end
end

local NEW_ROWS = 40 -- rows made from nothing a frame, about: the rest of a sweep waits for the next one
local newRows = 0
-- A row's right, in its block's space, by the view of it (viewOf).
local ROW_RIGHT = { -Vector3.xAxis, Vector3.zAxis, Vector3.xAxis, -Vector3.zAxis }
-- Draws c (a block or regiment) over the ground cf and size cover, cf 0.6 over it and facing c's way.
-- drape: each row stands on the ground under it (a regiment is deep enough to span a hill).
local function drawRows(c, count: number, cf: CFrame, size: Vector3, most: number, drape: boolean, now: number)
	-- For still ground formations, keep the actual row parts in place.
	-- Re-evaluate flag animation even when the rest of the rank is asleep.
	local static = not drape and not c.aloft and c.vx==0 and c.vz==0 and c.state~=BugNet.STATE.fighting
	local last = c.drawCache
	if static and last and #c.rows>0 and c.rows[1].at==c.rows[1].base and last.cf==cf and last.size==size and last.cam==camCF.Position
		and last.pixels==focalPixels and last.scale==detailScale and last.count==count
		and last.kind==c.kind and last.kind2==c.kind2 and last.ally==c.ally and last.flag==c.flag then
		drawFlags(c,count,cf,size,last.turn,false,0,now)
		return
	end
	local toCam = camCF.Position - cf.Position
	local l = cf:VectorToObjectSpace(toCam)
	local view = viewOf(0, l.X, l.Z)
	local right = cf:VectorToWorldSpace(ROW_RIGHT[view + 1])
	local back = (toCam - right * toCam:Dot(right)).Unit
	local turn = CFrame.fromMatrix(Vector3.zero, right, back:Cross(right), back)
	if static then
		last = last or {}
		last.cf,last.size,last.cam,last.turn = cf,size,camCF.Position,turn
		last.pixels,last.scale,last.count = focalPixels,detailScale,count
		last.kind,last.kind2,last.ally,last.flag = c.kind,c.kind2,c.ally,c.flag
		c.drawCache = last
	else
		c.drawCache = nil
	end
	local ranks = view % 2 == 0
	local across, deep = if ranks then size.X else size.Z, if ranks then size.Z else size.X
	local away = cf:VectorToWorldSpace(if ranks then Vector3.zAxis else Vector3.xAxis)
	local kindA, kindB = rowKinds(c)
	local function sizeOf(look): number
		return if look.card then look.card.size else look.dot * 1.5
	end
	-- Thin overlapping cards when each soldier spans only a few pixels.
	local sizeA = sizeOf(looks[kindA])
	local pixels = sizeA*focalPixels/math.max(1,toCam.Magnitude)
	if pixels < 2/detailScale then
		most = if drape then math.max(4,math.floor(most*detailScale)) else 1
	elseif pixels < 6/detailScale and not drape then
		most = math.min(2,most)
	end
	-- At low FPS every wall-clock deadline can expire in the same frame.
	-- Spread very small sprites across frames as well as time.
	c.slideHz = if pixels < 2 then 10 elseif pixels < 5 then 20 else nil
	c.slideStride = if detailScale>=0.8 then 1 elseif pixels<2 then 4 elseif pixels<5 then 2 else 1
	c.minShift = if pixels<5 then math.min(3,0.65*toCam.Magnitude/focalPixels) else 0
	local nA, rows = rowsOf(count, across, sizeA, most)
	local sizeB, nB = sizeA, nA
	if rows > 1 and kindB ~= kindA then
		sizeB = sizeOf(looks[kindB])
		nB = rowsOf(count, across, sizeB, most)
	end
	local wantA = Vector3.new(nA * sizeA, sizeA, 0.05)
	local wantB = if sizeA == sizeB then wantA else Vector3.new(nB * sizeB, sizeB, 0.05)
	local alt = if drape then altOf(c, now) else 0 -- (a block's is in its cf)
	dropRows(c, rows)
	drawFlags(c, count, cf, size, turn, drape, alt, now)
	for i = 1, rows do
		local kind = if i % 2 == 1 then kindA else kindB
		local look = looks[kind]
		local s = if kind == kindA then sizeA else sizeB
		local p = cf.Position + away * ((i - 0.5) / rows - 0.5) * deep
		if rows > 1 then -- each row in the gaps of the one before
			p += right * (if i % 2 == 1 then -s / 4 else s / 4)
		end
		if drape then
			p = Vector3.new(p.X, Surfaces.ground(p.X, p.Z) + 0.6 + alt, p.Z)
		end
		if c.aloft then -- a swarm: each row at its own height (shortcut: level along the row; only far blocks draw as rows)
			p += Vector3.yAxis * select(2, Traits.drift(c.id * F.size + i))
		end
		p += cf.UpVector * (look.y - 0.6) + Vector3.yAxis * (if look.card then look.card.lift else 0)
		local at = turn + p
		local row = c.rows[i]
		if not row then
			row = table.remove(freeRows)
			if not row then
				local part = rowBase:Clone()
				row = { part = part, sprite = part.SurfaceGui.Sprite }
				newRows += 1
			end
			row.part.CFrame = at
			row.at = at
			row.part.Parent = meshFolder
			c.rows[i] = row
		end
		local n = if kind == kindA then nA else nB
		local want = if kind == kindA then wantA else wantB
		if row.size ~= want then
			row.size, row.part.Size = want, want
			row.part.SurfaceGui.CanvasSize = Vector2.new(128 * n, 128)
		end
		local frame = rowFrame(c, look, kind, view, i, now)
		if row.frame ~= frame then
			row.frame, row.sprite.Image = frame, frame
		end
		row.base = at
		if row.at ~= at then
			row.at = at
			parts[#parts + 1], cframes[#cframes + 1] = row.part, at
		end
	end
end

-- Keep only drawn formations in the per-frame pass. Base poses stay fixed
-- between layout sweeps to avoid accumulating floating point drift.
local function trackRows(c, now)
	if #c.rows==0 and #c.flags==0 then forgetRows(c.rows); return end
	local m = movingRows[c.rows] or {}
	m.x, m.z = blockXZ(c, now)
	m.hz = c.slideHz
	m.stride,m.minShift = c.slideStride,c.minShift
	local group = rowGroups[m.stride + c.id%m.stride]
	if m.group and m.group ~= group then m.group[c.rows] = nil end
	m.group = group
	group[c.rows] = m
	m.restAt = nil
	m.nextMove = if m.hz then now + ((c.id%17)+1)/(17*m.hz) else now
	m.c, m.drawn, m.delta = c, now, Vector3.zero
	movingRows[c.rows] = m
end

local slideFrame = 0
local function slideGroup(group, now)
	for rows, m in group do
		if m.drawn == now or now < m.nextMove then continue end
		if m.hz then m.nextMove = now + 1/m.hz end
		local c = m.c
		if (c.vx==0 and c.vz==0 and now-c.at>=.15) or now-c.at>=STALE_BLOCK then
			m.restAt=c.at
			group[rows]=nil
		end
		local x, z = blockXZ(c, now)
		local delta = Vector3.new(x - m.x, 0, z - m.z)
		local surface = Surfaces.list[c.s or 0]
		if surface and surface.kind ~= Surfaces.GROUND then
			delta = surface.cf:VectorToWorldSpace(delta)
		end
		if delta == m.delta then continue end
		if not m.restAt and m.minShift>0 and (delta-m.delta).Magnitude<m.minShift then continue end
		m.delta = delta
		for _, row in rows do
			row.at = row.base + delta
			parts[#parts + 1], cframes[#cframes + 1] = row.part, row.at
		end
		for _, v in c.flags do
			v.spriteFrame, v.flagFrame = v.cardBase + delta, v.flagBase + delta
			parts[#parts + 1], cframes[#cframes + 1] = v.flip, v.spriteFrame
			parts[#parts + 1], cframes[#cframes + 1] = v.flag, v.flagFrame
		end
	end
end

local function slideRows(now)
	slideFrame += 1
	slideGroup(rowGroups[1],now)
	slideGroup(rowGroups[2+slideFrame%2],now)
	slideGroup(rowGroups[4+slideFrame%4],now)
end

local function meshFrame(b, now: number): (CFrame, Vector3)
	local s = Surfaces.list[b.s or 0]
	local wire = s ~= nil and s.kind == Surfaces.WIRE
	local ranks = if wire then math.max(1, b.alive) else math.max(1, math.ceil(b.alive / F.files))
	local depth, width = ranks * F.spacing, if wire then 0.6 else math.min(b.alive, filesOf(b)) * F.spacing
	local x, z = blockXZ(b, now)
	local fx, fz = math.sin(b.facing), math.cos(b.facing)
	local cx, cz = x - fx * (depth - F.spacing) / 2, z - fz * (depth - F.spacing) / 2
	local cf = CFrame.lookAt(Vector3.new(cx, 0.6, cz), Vector3.new(cx + fx, 0.6, cz + fz))
	if s and s.kind ~= Surfaces.GROUND then
		cf = s.cf * cf -- in its surface's plane (shortcut: its rows don't bend over an edge as its members do)
	else -- on the ground, leaning as its slope does
		cf = Surfaces.frame(0, cx, cz, altOf(b, now)) * CFrame.new(-cx, 0, -cz) * cf
	end
	return cf, Vector3.new(width, if wire then 0.6 else 1.2, depth)
end

BugView.blockFrame = meshFrame -- (block, now) -> the CFrame and size it covers: Strategic View picks and marks a king's blocks by it

-- The ground a regiment covers: its blocks as Blocks.split would lay them out behind its front line.
local function regimentFrame(r, now: number): (CFrame, Vector3)
	local x, z = blockXZ(r, now)
	local a, b = Vector3.new(r.x1, 0, r.z1), Vector3.new(r.x2, 0, r.z2)
	local len = (b - a).Magnitude
	local along = if len > 4 then (b - a).Unit else Vector3.xAxis -- its right: files go left to right (Field.army)
	local deep = math.ceil(r.count / (F.size * F.filesPerWing)) * F.lineGap
	local cf = CFrame.fromMatrix(Vector3.new(x, 0, z), along, Vector3.yAxis) * CFrame.new(0, 0, deep / 2)
	cf += Vector3.yAxis * (Surfaces.ground(cf.X, cf.Z) + 0.6)
	if r.state == BugNet.STATE.routed then -- running for home
		cf *= CFrame.Angles(0, math.pi, 0)
	end
	return cf, Vector3.new(len + F.files * F.spacing, 1.2, deep)
end

-- Maintain far sweep membership on packet arrival. Only the local cells and
-- last layout's close ranks need individual tier checks after a camera jump.
local distantIds, farSlot, regions, regionOf = {}, {}, {}, {}
local function setFar(id,yes)
	local i=farSlot[id]
	if yes then
		if i then return end
		distantIds[#distantIds+1]=id
		farSlot[id]=#distantIds
	elseif i then
		local last=distantIds[#distantIds]
		distantIds[i]=last
		farSlot[last]=i
		distantIds[#distantIds]=nil
		farSlot[id]=nil
	end
end
local function locate(id,b)
	local key
	if b then
		-- Faster, airborne and surface-local records always get exact checks.
		key=if b.s==0 and not b.aloft and math.abs(b.vx)<=20 and math.abs(b.vz)<=20
			then (b.x//512)*100003+b.z//512 else "special"
	end
	local prev=regionOf[id]
	if key==prev then return end
	if prev then
		local cell=regions[prev]
		cell[id]=nil
		if not next(cell) then regions[prev]=nil end
	end
	regionOf[id]=key
	if key then
		local cell=regions[key] or {}
		regions[key]=cell
		cell[id]=true
	end
end

local function dropBlock(id: number)
	locate(id,nil)
	setFar(id,false)
	local b = BugView.blocks[id]
	if b then
		for _, key in b.synth do
			remove(key)
		end
		dropRows(b, 0)
		BugView.blocks[id] = nil
		liveBySlot[id] = nil
	end
end

local function dropRegiment(id: number)
	local r = BugView.regiments[id]
	if r then
		dropRows(r, 0)
		BugView.regiments[id] = nil
	end
end

-- Volleys from blocks drawn as tracers, at most VOLLEY_MAX a second (section 4).
local VOLLEY_MAX = 12
local volleysLeft, volleyAt = VOLLEY_MAX, 0
local freeTracers = {}
local function retireTracer(p)
	p.Parent = nil
	if #freeTracers < VOLLEY_MAX then
		freeTracers[#freeTracers+1] = p
	else
		p:Destroy()
	end
end
local function tracer(a: Vector3, b: Vector3)
	local p = table.remove(freeTracers)
	if not p then
		p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Material, p.Color = Enum.Material.Neon, Color3.fromRGB(255, 220, 120)
	end
	local len = (b - a).Magnitude
	p.Size = Vector3.new(0.15, 0.15, math.max(0.5, len))
	p.CFrame = CFrame.lookAt((a + b) / 2, b)
	p.Parent = meshFolder
	task.delay(0.12, retireTracer, p)
end

-- Transfer the existing visual when the same slot becomes individually
-- replicated. Its old queue entry is invalidated by the identity check.
local function inheritSprite(v, b)
	local key = b and b.synth[v.slot]
	local old = key and BugView.bugs[key]
	if not old or old.kind ~= v.kind or old.ally ~= v.ally or not (old.dot or old.flip) then
		return false
	end
	v.spriteSize = old.spriteSize
	v.dot, v.flip, v.flipImage, v.cell = old.dot, old.flip, old.flipImage, old.cell
	v.flag, v.flagImage, v.flagCell = old.flag, old.flagImage, old.flagCell
	if old.selected then mark(v.dot or v.flip, false) end
	sprites[old], sprites[v] = nil, true
	old.dot, old.flip, old.flipImage, old.flag, old.flagImage = nil, nil, nil, nil, nil
	b.synth[v.slot], BugView.bugs[key] = nil, nil
	return true
end

BugView.bytes = 0 -- snapshot bytes received, for the stress-test readout
local snapshot = ReplicatedStorage:WaitForChild("BugSnapshot") :: RemoteEvent
snapshot.OnClientEvent:Connect(function(buf: buffer)
	BugView.bytes += buffer.len(buf)
	local now = os.clock()
	local p = BugNet.unpack(buf)
	-- Base extrapolation on capture time, including deferred delivery.
	-- Keep expiry on the local arrival clock and bound network spikes.
	local transit = math.clamp(workspace:GetServerTimeNow() - p.time, 0, 0.35)
	for _, id in p.dead do
		local v = BugView.bugs[id]
		if v and v.body then
			local cf = v.body.CFrame
			fell[id] = cf
			task.delay(1, function()
				if fell[id] == cf then
					fell[id] = nil
				end
			end)
		end
		remove(id)
	end
	for _, id in p.goneB do
		dropBlock(id)
	end
	for _, id in p.goneR do
		dropRegiment(id)
	end
	for _, r in p.blocks do
		r.transit = transit
		local b = BugView.blocks[r.id]
		r.at = now
		if b then
			reconcile(b, r, now, transit)
			r.errX, r.errZ = b.errX, b.errZ
			wakeRows(b.rows,r)
			r.synth, r.rows, r.flags, r.members, r.alt, r.altAt = b.synth, b.rows, b.flags, b.members, b.alt, b.altAt
			if b.ally ~= r.ally then -- the id went to a block of the other side
				for _, key in b.synth do
					remove(key)
				end
				r.synth = {}
			end
		else
			r.synth, r.rows, r.flags = {}, {}, {}
			r.members=false
			setFar(r.id,true)
		end
		BugView.blocks[r.id] = r
	end
	for _, r in p.moved do -- short records: only where it is, how fast, how many (unknown blocks wait for a full one)
		local b = BugView.blocks[r.id]
		if b then
			reconcile(b, r, now, transit)
			wakeRows(b.rows,b)
			b.transit = transit
			b.x, b.z, b.vx, b.vz, b.alive, b.at = r.x, r.z, r.vx, r.vz, r.alive, now
		end
	end
	for _, r in p.regiments do
		r.transit = transit
		local old = BugView.regiments[r.id]
		r.at, r.rows, r.flags = now, {}, {}
		if old then
			reconcile(old, r, now, transit)
			r.errX, r.errZ = old.errX, old.errZ
			wakeRows(old.rows,r)
			r.rows, r.flags, r.kind, r.kind2, r.alt, r.altAt = old.rows, old.flags, old.kind, old.kind2, old.alt, old.altAt
		end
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
				tracer(Vector3.new(ax, Surfaces.ground(ax, az) + 2 + altOf(from, now), az), Vector3.new(bx, Surfaces.ground(bx, bz) + 1.5 + altOf(at, now), bz))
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
				locate(r.id,b)
				if b.alive==0 then dropRows(b,0) end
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
		local swap = v and v.kind ~= kind and looks[kind].stats.swap
		if swap and swap.to == looks[v.kind].stats.name then -- the same bug, with its other weapon in hand
			v.kind = kind
			if v.model then
				v.model:SetAttribute("Held", looks[kind].stats.name) -- BugAnim changes it over
			end
		end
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
			if not looks[kind].stats.girth and not inheritSprite(v, b) then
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
			if s == Scale.ID then -- its way over the beast, whatever way that walks
				local p, _, t = Scale.skin(Vector3.new(x, Surfaces.ground(x, z) + h, z))
				local at = if t then t.base:PointToObjectSpace(p) else nil
				if at and v.held and v.heldBy == t and (at - v.held).Magnitude > 0.4 then
					v.way, v.walkedAt = t.base:VectorToWorldSpace(at - v.held), now
				end
				v.way = v.way or Vector3.new(-math.sin(v.yaw), 0, -math.cos(v.yaw))
				v.held, v.heldBy, v.yaw = at, t, math.atan2(-v.way.X, -v.way.Z)
			elseif mx * mx + mz * mz > 0.01 and (looks[kind].fly or h == 0 and v.h1 == 0) then
				v.yaw, v.walkedAt = math.atan2(-mx, -mz), now -- face where it's walking; models face -Z (not where it's thrown)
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
					Gore.burst(body.Position, 5)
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
local function applyBudget()
	local detail = math.clamp(player:GetAttribute("NearbyDetail") or defaultDetail(), DETAIL.min, DETAIL.max)
	RIGS = math.floor(math.min(MAX_RIGS,detail)*detailScale)
	local limit = Config.Bands.meshCap[player:GetAttribute("ModelDistance") or "Medium"] or Config.Bands.meshCap.Medium
	meshCap = math.floor(limit*detailScale)
end
local function readSettings()
	local detail = math.clamp(player:GetAttribute("NearbyDetail") or defaultDetail(), DETAIL.min, DETAIL.max)
	detailRemote:FireServer(detail)
	applyBudget()
end
player:GetAttributeChangedSignal("NearbyDetail"):Connect(readSettings)
player:GetAttributeChangedSignal("ModelDistance"):Connect(readSettings)
readSettings()

-- Tiers: the RIGS live bugs nearest the camera become rigs, the rest flipbooks if their kind has frames, else dots.
-- Layout entries never become rigs: rigs are exactly the bugs the server picked for us.
local bumpable = {} -- bugs near your hero, for its hitbox (Heartbeat below); refreshed with the tiers
local BUMP_NEAR = 15 -- studs: covers a hero and a bug closing on each other until the next refresh
local LIVE_NEAR = Config.Bands.edges[2][1]
local MESH_NEAR = Config.Bands.edges[3][2] -- past band 4: blocks only draw whole
-- Queue IDs because snapshots replace records between layout and draw.
local closeIds, regimentIds = {}, {}
local checkIds, previousClose = {}, {}
local function gather(cell,out)
	if cell then
		for id in cell do out[id]=true end
	end
end
local candidates, distances, layouts = {}, {}, {}

local function nearby(cam,radius,out)
	gather(regions.special,out)
	-- Include the maximum extrapolation and reconciliation displacement per axis.
	local reach=radius+20*STALE_BLOCK+32
	for gx=(cam.X-reach)//512,(cam.X+reach)//512 do
		for gz=(cam.Z-reach)//512,(cam.Z+reach)//512 do
			gather(regions[gx*100003+gz],out)
		end
	end
end

-- Head tracking only needs terrain frames for formations that can be in sight.
local gazeIds = {}
function BugView.gazeBlocks(eye,radius,now)
	table.clear(gazeIds)
	nearby(eye,radius+128,gazeIds)
	for id in gazeIds do
		local b=BugView.blocks[id]
		if b.s==0 then
			local x,z=blockXZ(b,now)
			local reach=radius+math.ceil(b.alive/F.files)*F.spacing*.5
			if (x-eye.X)^2+(z-eye.Z)^2>reach*reach then gazeIds[id]=nil end
		end
	end
	return gazeIds
end

local farTanX, farTanY = math.huge, math.huge
local function outside(p: Vector3, radius: number): boolean
	local q = camCF:PointToObjectSpace(p)
	-- Sphere against frustum side planes. Adding the full radius to both
	-- depth and width overdraws especially heavily in wide Studio viewports.
	return q.Z > radius
		or math.abs(q.X)+q.Z*farTanX > radius*math.sqrt(1+farTanX*farTanX)
		or math.abs(q.Y)+q.Z*farTanY > radius*math.sqrt(1+farTanY*farTanY)
end
local function layoutBlocks(now: number)
	local cam = workspace.CurrentCamera.CFrame.Position
	table.clear(closeIds)
	table.clear(checkIds)
	gather(previousClose,checkIds)
	table.clear(previousClose)
	nearby(cam,MESH_NEAR+F.files*F.spacing,checkIds)
	table.clear(regimentIds)
	table.clear(candidates)
	table.clear(layouts)
	table.clear(distances)
	local demand = 0
	for id in checkIds do
		local b=BugView.blocks[id]
		if not b then continue end
		if now - b.at > STALE_BLOCK then
			dropBlock(id)
			continue
		end
		b.members = false
		if b.alive > 0 then
			local x, z
			-- A ground rank cannot reach the mesh band if its centre is
			-- outside the band plus its full half-width and drift margin.
			if b.s == 0 and not b.aloft then
				x,z = blockXZ(b,now)
				if (x-cam.X)^2+(z-cam.Z)^2 > (MESH_NEAR+F.files*F.spacing)^2 then
					setFar(id,true)
					if next(b.synth) then layouts[#layouts+1]=b end
					continue
				end
			end
			x,z = placeOf(b, 1, now)
			-- Keep off-screen ranks out of the individual model budget.
			-- Include their entire footprint and a margin for camera turns.
			if b.s==0 and not b.aloft and outside(Vector3.new(x,Surfaces.ground(x,z),z),
				64+(F.files+math.ceil(b.alive/F.files))*F.spacing) then
				if #b.rows>0 or #b.flags>0 then dropRows(b,0) end
				setFar(id,true)
				if next(b.synth) then layouts[#layouts+1]=b end
				continue
			end
			local d = (x - cam.X) ^ 2 + (z - cam.Z) ^ 2
			if d < MESH_NEAR * MESH_NEAR then
				layouts[#layouts+1] = b
				distances[id] = d
				previousClose[id]=true
				setFar(id,false)
				candidates[#candidates + 1] = b
				demand += b.alive
			else
				setFar(id,true)
				if next(b.synth) then layouts[#layouts+1]=b end
			end
		else
			setFar(id,true)
			layouts[#layouts+1]=b
		end
	end
	local capacity = math.min(meshCap, (BugView.layoutCount or 0) + math.max(200,F.size or 0))
	-- At overview scale, keep the closest animated ranks and let tiled
	-- formations stand in for the thousands of tiny static dots behind them.
	local cards = math.min(capacity, RIGS + math.floor(FLIPS * detailScale))
	local individualRange = F.spacing*focalPixels/8
	if demand > cards then
		table.sort(candidates, function(a, b)
			return distances[a.id] < distances[b.id]
		end)
	end
	-- Grow individual layouts gradually during deployment.
	-- The remaining formations keep their tiled rows while the queue drains.
	local used = 0
	for _, b in candidates do
		local height = if b.s == 0 and not b.aloft then cam.Y - Surfaces.ground(b.x,b.z) else 0
		local small = distances[b.id] + height*height > individualRange*individualRange
		if used + b.alive <= capacity and (used < cards or not small) then
			used += b.alive
			b.members = true
		else
			closeIds[#closeIds + 1] = b.id
		end
	end
	BugView.layoutCount = used
	for _, b in layouts do
		if not b.members and b.alive > 0 and next(b.synth) == nil then
			continue
		end
		local slots = liveBySlot[b.id]
		if b.members then
			dropRows(b, 0)
			local yaw
			local mixed = b.kind2 ~= 0 and not BugNet.bears[b.kind2]
			local boss = if BugNet.leads[b.kind] then bossSlot(b) else nil
			local top = b.alive
			for slot in b.synth do
				top = math.max(top, slot)
			end
			for slot = 1, top do
				local key = b.synth[slot]
				local want = slot <= b.alive and not (slots and slots[slot])
				local kind = if boss then (if slot == boss or b.kind2 == 0 then b.kind else b.kind2) elseif slot == b.flag or (mixed and slot % 2 == 0) then b.kind2 else b.kind
				local was = key and BugView.bugs[key]
				if was and BugNet.bears[was.kind] ~= BugNet.bears[kind] then -- the flagbearer moved
					remove(key)
					b.synth[slot], key = nil, nil
				end
				if want and not key then
					key = -(b.id * 256 + slot)
					if looks[kind] then
						yaw = yaw or math.atan2(-math.sin(b.facing), -math.cos(b.facing))
						local v = {
							id = key, kind = kind, owner = 0, ally = b.ally, layout = b, slot = slot, hp = 1, attacks = 0,
							x0 = 0, z0 = 0, h0 = 0, t0 = now, x1 = 0, z1 = 0, h1 = 0, t1 = now,
							yaw = yaw,
						}
						BugView.bugs[key] = v
						b.synth[slot] = key
						-- startSort queues its first visual this frame, and sortTiers settles which it keeps.
					end
				elseif key and not want then
					remove(key)
					b.synth[slot] = nil
				elseif key then
					local v = BugView.bugs[key]
					if v then
						v.layout = b -- the newest record
						yaw = yaw or math.atan2(-math.sin(b.facing), -math.cos(b.facing))
						v.yaw = yaw
					end
				end
			end
		else
			for slot, key in b.synth do
				remove(key)
				b.synth[slot] = nil
			end
			if b.alive == 0 then
				dropRows(b, 0)
			end
		end
	end
	local allies, enemies
	for id, r in BugView.regiments do
		if now - r.at > STALE_BLOCK then
			dropRegiment(id)
		else
			regimentIds[#regimentIds + 1] = id
			if r.kind then continue end
			-- (its record doesn't say who's in it: its faction's commonest troop)
			local cached = if r.ally then allies else enemies
			if cached then
				r.kind, r.kind2 = cached.kind, cached.kind2
				continue
			end
			if r.ally then allies = r else enemies = r end
			local side = Sides.byId[ReplicatedStorage:GetAttribute(if r.ally then "BattleFaction" else "BattleEnemy") or ""]
			local most = nil
			r.kind2 = 0
			for _, s in if side then side.line else {} do
				most = if most and most.weight >= s.weight then most else s
				if BugNet.bears[BugNet.kindOf[s.name]] then
					r.kind2 = BugNet.kindOf[s.name]
				end
			end
			r.kind = most and BugNet.kindOf[most.name] or BugNet.kindOf["Flea"]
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
	return math.abs(nx) <= 1 + 2 * MARGIN and math.abs(ny) <= 1 + 2 * MARGIN * math.min(1.8,aspect)
end
do
	local t = math.tan(math.rad(35))
	assert(onScreen(CFrame.identity, t, 16 / 9, Vector3.new(0, 0, -10)), "ahead is on screen")
	assert(not onScreen(CFrame.identity, t, 16 / 9, Vector3.new(0, 0, 10)), "behind is off screen")
	assert(not onScreen(CFrame.identity, t, 16 / 9, Vector3.new(100, 0, -10)), "far right is off screen")
	assert(onScreen(CFrame.identity, t, 16 / 9, Vector3.new(13, 0, -10)), "just past the right edge keeps its tier")
end

-- Partition scratch only. Keep every tie, and bound work on bad pivots.
local tierScratch = {}
local function threshold(n, high)
	local a = tierScratch
	local low, budget = 1, high*4
	while low < high do
		budget -= high-low+1
		if budget < 0 then
			table.sort(a)
			return a[n]
		end
		local pivot = a[(low+high)//2]
		if n-low < (high-low)*0.25 then
			pivot = math.min(pivot,a[low],a[high])
		elseif high-n < (high-low)*0.25 then
			pivot = math.max(pivot,a[low],a[high])
		end
		local i,j = low,high
		while i <= j do
			while a[i] < pivot do i += 1 end
			while a[j] > pivot do j -= 1 end
			if i <= j then
				a[i],a[j] = a[j],a[i]
				i += 1
				j -= 1
			end
		end
		if n <= j then high = j
		elseif n >= i then low = i
		else return pivot end
	end
	return a[n]
end
local function cut(dists, n)
	if #dists <= n then return math.huge end
	if n <= 0 then return -math.huge end
	table.clear(tierScratch)
	table.move(dists,1,#dists,1,tierScratch)
	return threshold(n,#dists)
end
local function liveCuts(dists, rigs, cards)
	if #dists <= cards then return cut(dists,rigs), math.huge end
	local far = cut(dists,cards)
	if rigs <= 0 then return -math.huge, far end
	return threshold(rigs,cards), far
end
assert(cut({ 5, 1, 3 }, 2) == 3 and cut({ 5, 1 }, 2) == math.huge and cut({ 5 }, 0) == -math.huge, "cut: the nth nearest")

local order, placed = {}, nil -- every bug as the sort began, and how many it has been over (nil: no sort is on)
local live, liveD, laid, laidD = {}, {}, {}, {} -- sortTiers' scratch: live bugs, layout entries, and how far each is
-- Retarget queued changes in place so camera turns cannot starve the tail.
local transitions = {first=1,last=0}
local function setTier(v, want: string)
	-- Static dots omit the separate flag. Keep visible bearers between rig and row ranges.
	if want == "dot" and not v.off then
		local look = looks[v.kind]
		if look.frames and look.card and look.card.flag then
			want = "flip"
		end
	end
	if v.queuedTier then
		v.queuedTier = want
		return
	end
	local have = if v.model then "rig" elseif v.flip then "flip" elseif v.dot then "dot" else "hidden"
	if want ~= have then
		v.queuedTier = want
		transitions.last += 1
		transitions[transitions.last] = v
	end
end
function transitions.drain()
	local deadline = os.clock()+0.00085
	local changes = 0
	while transitions.first <= transitions.last do
		local i = transitions.first
		local v = transitions[i]
		transitions[i] = nil
		transitions.first = i+1
		local want = v.queuedTier
		v.queuedTier = nil
		if BugView.bugs[v.id] ~= v then continue end
		local have = if v.model then "rig" elseif v.flip then "flip" elseif v.dot then "dot" else "hidden"
		if want == have then continue end
		if have == "rig" then dropRig(v) elseif have == "flip" then dropFlip(v) else dropDot(v) end
		if want == "rig" then makeRig(v) elseif want == "flip" then takeFlip(v) elseif want=="dot" then takeDot(v) end
		-- Instance parenting also queues renderer work outside this callback.
		changes += if want == "rig" then 12 else 1 -- (a rig is over a hundred parts)
		if changes >= 24 or os.clock() >= deadline then return end
	end
	transitions.first,transitions.last = 1,0
end
-- A sort takes three frames, so that thousands of bugs aren't all looked at in one: the layout and this, then sortTiers twice.
local bumping = {}
local function startSort()
	table.clear(order)
	table.clear(live)
	table.clear(liveD)
	table.clear(laid)
	table.clear(laidD)
	table.clear(bumping)
	placed = 0
	for _, v in BugView.bugs do
		order[#order + 1] = v
		if v.off == nil and v.layout and not v.queuedTier then -- new, and its block's rows are gone: something to see at once
			setTier(v, if looks[v.kind].frames then "flip" else "dot")
		end
	end
end
-- Looks at the next of them, up to the last-th; after the very last, everyone gets their tier.
local function sortTiers(now: number, last: number)
	local camera = workspace.CurrentCamera
	local cf = camera.CFrame
	local cam = cf.Position
	local vp = camera.ViewportSize
	local tanY, aspect = math.tan(math.rad(camera.FieldOfView) / 2), vp.X / math.max(1, vp.Y)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local hx, hz = if root then root.Position.X else math.huge, if root then root.Position.Z else math.huge
	for i = placed + 1, last do
		local v = order[i]
		local id = v.id
		if BugView.bugs[id] ~= v then continue end -- gone since the sort began
		local p = BugView.position(v, now)
		v.at, v.placedAt = p, now -- for a hero's gaze (BugAnim), which needn't be exact
		-- A live bug the server stopped sending: dead to us once its records are this late (past band 3 sooner,
		-- where its block's layout takes over).
		if not v.layout and v.recvAt and now - v.recvAt > 1.2 then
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
		v.off = not onScreen(cf, tanY, aspect, p)
		if v.off then
			if v.queuedTier or v.model or v.flip or v.dot then setTier(v,"hidden") end
		else
			local d = p - cam
			local dist = d:Dot(d) * (if v.posed then 0 elseif v.model then KEEP * KEEP elseif v.flip then KEEP else 1)
			if v.layout then
				laid[#laid + 1] = v
				laidD[#laidD + 1] = dist
			else
				live[#live + 1] = v
				liveD[#liveD + 1] = dist
			end
		end
		local bx, bz = p.X - hx, p.Z - hz
		if bx * bx + bz * bz < BUMP_NEAR * BUMP_NEAR then
			bumping[#bumping + 1] = v
		end
	end
	placed = last
	if last < #order then return end
	placed = nil
	bumpable, bumping = bumping, bumpable
	-- Layout entries get the flipbooks every live bug has left over, and never a rig.
	local cards = RIGS + math.floor(FLIPS*detailScale)
	local rigCut, flipCut = liveCuts(liveD,RIGS,cards)
	local laidCut = cut(laidD,cards-#live)
	for i, v in live do
		local d = liveD[i]
		if d <= rigCut then
			if not v.model or v.queuedTier then setTier(v, "rig") end
		elseif d <= flipCut and looks[v.kind].frames then
			if not v.flip or v.model or v.queuedTier then setTier(v, "flip") end
		else
			setTier(v, "dot")
		end
	end
	for i, v in laid do
		if laidD[i] > laidCut or not looks[v.kind].frames then
			setTier(v, "dot")
		elseif not v.flip or v.queuedTier then -- (most have theirs already)
			setTier(v, "flip")
		end
	end
end

BugView.rigs, BugView.flips = 0, 0
local tierAt, flipAt, flipLook = 0, 0, Vector3.zero
local meshAt, farAt = 0, 0
local MESH_RATE, FAR_RATE = 1 / 15, 1 / 3
local pendingBlocks, pendingRegiments = {}, {}
local cursor = 1

local function drawBlock(id: number, now: number, close: boolean)
	local b = BugView.blocks[id]
	if b and now-b.at>STALE_BLOCK then dropBlock(id); return end
	if b and b.members == false and b.alive > 0 and (distances[id] ~= nil) == close then
		local cf, size = meshFrame(b, now)
		if camCF then
			-- Cull the whole formation only when its padded bounds are outside
			-- the camera. Release pooled rows so stale poses cannot linger.
			if outside(cf.Position,size.Magnitude*0.5+64) then
				if #b.rows > 0 or #b.flags > 0 then dropRows(b, 0) end
				return
			end
		end
		drawRows(b, if BugNet.leads[b.kind] then 1 else b.alive, cf, size, BLOCK_ROWS, false, now) -- (a miniboss once: drawRetinue has his bearers)
		trackRows(b, now)
	end
end

local function updateMeshes(now: number)
	if now >= meshAt then
		meshAt = now + MESH_RATE
		for _, id in closeIds do
			drawBlock(id, now, true)
		end
	end
	-- Finish each sweep even if layout runs every frame. Never catch up in bursts.
	if cursor > #pendingBlocks + #pendingRegiments then
		if now < farAt then return end
		farAt = now + FAR_RATE
		table.clear(pendingBlocks)
		table.clear(pendingRegiments)
		table.move(distantIds,1,#distantIds,1,pendingBlocks)
		table.move(regimentIds,1,#regimentIds,1,pendingRegiments)
		cursor = 1
	end
	local total = #pendingBlocks + #pendingRegiments
	local deadline = os.clock() + 0.002
	newRows = 0
	local first = cursor
	while cursor <= total and cursor - first < 800 do
		if cursor <= #pendingBlocks then
			drawBlock(pendingBlocks[cursor], now, false)
		else
			local r = BugView.regiments[pendingRegiments[cursor - #pendingBlocks]]
			if r and r.kind and r.count > 0 then
				local cf, size = regimentFrame(r, now)
				if outside(cf.Position,size.Magnitude*0.5+128) then
					if #r.rows>0 or #r.flags>0 then dropRows(r,0) end
				else
					drawRows(r, r.count, cf, size, REGIMENT_ROWS, true, now)
					trackRows(r, now)
				end
			end
		end
		cursor += 1
		if newRows >= NEW_ROWS or (cursor - first) % 8 == 0 and os.clock() >= deadline then break end
	end
end

-- Heartbeat, so bodies are placed before BugAnim poses their limbs in the next frame's PreRender.
-- A large battle can leave thousands of detached parts in these free lists.
-- Keep a small warm reserve after returning to the hub. Never touch active
-- visuals, and spread destruction over idle frames instead of a single spike.
local nextPoolCheck = 0
local function trimHubPools()
	if os.clock() < nextPoolCheck then return end
	local deadline = os.clock() + 0.0004
	for _ = 1, 24 do
		if #freeRows > 128 then
			local row = table.remove(freeRows)
			row.part:Destroy()
		elseif #freeFlips > 128 then
			local flip = table.remove(freeFlips)
			flip:Destroy()
		elseif #freeDots > 128 then
			local dot = table.remove(freeDots)
			dot:Destroy()
		else
			for _, pool in freeRigs do
				if #pool > 2 then
					local rig = table.remove(pool)
					rig:Destroy()
					return
				end
			end
			nextPoolCheck = os.clock() + 1
			return
		end
		if os.clock() >= deadline then return end
	end
end

local sampleTime, sampleFrames = 0,0
RunService.Heartbeat:Connect(function(dt)
	if player:GetAttribute("InHub") then
		trimHubPools()
		return -- the battle is out of sight from the hub: don't place its bugs
	end
	local now = os.clock()
	sampleTime += dt
	sampleFrames += 1
	if sampleTime >= 1 then
		local average = sampleTime/sampleFrames
		local old = detailScale
		if average>0.019 then detailScale=math.max(0.3,detailScale-0.175)
		elseif average<0.0175 then detailScale=math.min(1,detailScale+0.05) end
		if old~=detailScale then applyBudget() end
		sampleTime,sampleFrames=0,0
	end
	camCF = workspace.CurrentCamera.CFrame
	local camera = workspace.CurrentCamera
	farTanY = math.tan(math.rad(camera.FieldOfView * 0.5)) * 1.2
	focalPixels = math.max(1,camera.ViewportSize.Y)*0.6/farTanY
	farTanX = farTanY * camera.ViewportSize.X / math.max(1, camera.ViewportSize.Y)
	camRot = camCF.Rotation
	if placed then
		local tierStart=os.clock()
		debug.profilebegin("Telhi.Tiers")
		sortTiers(now, if placed == 0 then #order // 2 else #order)
		debug.profileend()
		if _G.cprofAdd then _G.cprofAdd("Tiers",os.clock()-tierStart) end
	elseif now >= tierAt then
		tierAt = now + TIER_RATE
		debug.profilebegin("Telhi.Layout")
		layoutBlocks(now)
		startSort()
		debug.profileend()
		if _G.cprofAdd then _G.cprofAdd("Layout",os.clock()-now) end
	end
	local transitionStart = os.clock()
	debug.profilebegin("Telhi.TierChanges")
	transitions.drain()
	debug.profileend()
	if _G.cprofAdd then _G.cprofAdd("TierChanges",os.clock()-transitionStart) end
	table.clear(parts)
	table.clear(cframes)
	local look = camCF.LookVector
	-- Turning the camera re-faces the sprites at once, off-screen ones too; else those wait until they're on screen.
	local turnFlips = look:Dot(flipLook) < 0.999
	local stepFlips = now >= flipAt -- which side of a bug you see changes with where you are, not with where you look
	local moveFlips = stepFlips or turnFlips
	if moveFlips then
		flipAt, flipLook = now + FLIP_RATE, look
	end
	local rigs = 0
	for v in rigged do
		rigs += 1
		-- Tracked bodies have one transform writer. BugAnim composes this
		-- base with the pose before submitting the body and all its limbs.
		local base = rigFrame(v,now)
		if not BugView.stageBase or not BugView.stageBase(v.model,base) then
			parts[#parts + 1] = v.body
			cframes[#cframes + 1] = base
		end
		local aloft = looks[v.kind].fly ~= nil and v.h1 > 1
		if aloft ~= v.aloft then
			v.aloft = aloft
			v.body:SetAttribute("Aloft", aloft) -- BugAnim beats its wings
		end
	end
	BugView.rigs = rigs
	local flips = 0
	if refreshFacing(distantRot,camRot) then distantRot = camRot end
	local eye, ahead = camCF.Position, camCF.LookVector
	-- Tiny sprites (under 32 pixels) take turns: over three frames at 60 fps, two at 30, so each still moves 15 times a second.
	-- They do while the camera turns too: at that size a facing two frames old can't be seen. Formation sprites under 64 pixels
	-- take turns over two frames at 60 fps, but turn with the camera at once.
	local turns = if dt < 0.022 then 3 elseif dt < 0.034 then 2 else 1
	BugView.spritePhase = ((BugView.spritePhase or 0)+1)%6
	local turn = BugView.spritePhase%turns
	shareFacing(camRot,BugView.spritePhase)
	for v in sprites do
		if v.flip then flips += 1 end
		if v.off and not turnFlips then continue end
		-- Never skip a first placement, one coming on screen or an animation tick.
		if v.spriteFrame and not v.off and v.drawKind == v.kind and not (v.flip and stepFlips) then
			local depth = (v.drawPoint-eye):Dot(ahead)
			if useDistantFacing(v,depth,focalPixels) then
				if v.id%turns ~= turn then continue end
			elseif turns == 3 and v.layout and (v.drawRotation == camRot or v.drawRotation == shared[v.id%3+1]) and v.id%2 ~= BugView.spritePhase%2
				and useDistantFacing(v,depth,focalPixels*0.5) then
				continue
			end
		end
		local p = if v.placedAt == now then v.at else BugView.position(v,now)
		if v.flip and moveFlips then showCell(v,now,p) end
		local rotation = camRot
		if distantRot ~= camRot and useDistantFacing(v,(p-eye):Dot(ahead),focalPixels) then
			rotation = distantRot
		elseif not v.flag and not v.selected then
			rotation = shared[v.id%3+1]
		end
		local cf = v.spriteFrame
		-- Measure from the last submitted position so tiny steps accumulate.
		-- The animation cell above still updates even if placement can wait.
		if cf and not v.flag and not v.selected and v.drawRotation==rotation and v.drawKind==v.kind then
			local depth = (p-eye):Dot(ahead)
			if depth > 50 then
				local drift = p-v.drawPoint
				local tolerance = math.min(0.35,0.3*depth/focalPixels)
				if drift:Dot(drift) < tolerance*tolerance then continue end
			end
		end
		if not cf or v.drawPoint~=p or v.drawRotation~=rotation or v.drawKind~=v.kind then
			cf = flipFrame(v,p,rotation)
			v.spriteFrame,v.drawPoint,v.drawRotation,v.drawKind = cf,p,rotation,v.kind
			parts[#parts+1], cframes[#cframes+1] = v.flip or v.dot, cf
		end
		if v.flag then
			local flag = flagFrame(v, now, cf)
			if v.flagFrame ~= flag then
				v.flagFrame = flag
				parts[#parts+1], cframes[#cframes+1] = v.flag, flag
			end
		end
	end
	BugView.flips = flips
	local meshStart=os.clock()
	debug.profilebegin("Telhi.Rows")
	updateMeshes(now)
	slideRows(now)
	debug.profileend()
	if _G.cprofAdd then _G.cprofAdd("Rows",os.clock()-meshStart) end
	local bulkStart=os.clock()
	debug.profilebegin("Telhi.BulkMove")
	if #parts>0 then workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged) end
	debug.profileend()

	if _G.cprofAdd then _G.cprofAdd("BulkMove",os.clock()-bulkStart) end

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
			if BugView.bugs[v.id] == v and not v.posed and v.h1 == 0 and (v.s or 0) == 0 then -- still alive, and on the ground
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
