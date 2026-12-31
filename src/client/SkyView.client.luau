-- Draws a Revelation's air battle: thousands of dragonflies between the hives (SkyArmy.luau; server MegaArmy.luau says once a second where each swarm of up to
-- two hundred is). A swarm is flights of up to twenty, each one card of their photos turned to the camera, weaving round the swarm's middle.
-- Those near a hero in the air are real ones (server AirFight.luau), and have no card.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local SkyArmy = require(ReplicatedStorage.Shared.SkyArmy)
local BugView = require(script.Parent.BugView) :: any

local remote = ReplicatedStorage:WaitForChild("SkyArmy") :: RemoteEvent

local FLIGHT, PAIRS = SkyArmy.FLIGHT, 10 -- dragonflies to a card, two by two
local CARD = Vector3.new(560, 340, 0.05) -- studs
local GROWN = 1.5 -- times their own size, to be seen from a hive
local PIXELS = 2 -- of its canvas to a stud
local SEEN = 12000 -- studs from the camera
local MADE, STYLED = 6, 40 -- cards made anew, and given other photos, at most a frame
local STREAKS = 40 -- tracers at a time
local RED = Color3.fromRGB(255, 165, 150) -- shortcut: the red dragonflies have no photos of their own yet (tools/photo.mjs): till then their black twins', tinted
local AWAY = CFrame.new(0, -5000, 0)

local folder = Instance.new("Folder") -- (its cards)
folder.Name = "SkyArmy"
folder.Parent = workspace

local swarms = {} -- by id: the last news of it (SkyArmy.unpack), with x0, z0, t (where and when that found it), cards
local spare = {}
local heard = 0

local function drop(card)
	card.part.CFrame = AWAY
	table.insert(spare, card)
end

local function make()
	local card = table.remove(spare)
	if card then
		return card
	end
	local part = BugView.card(1, true)
	part.Size, part.CFrame = CARD, AWAY
	local g = part.SurfaceGui
	g.MaxDistance = math.huge
	g.SizingMode, g.CanvasSize = Enum.SurfaceGuiSizingMode.FixedSize, Vector2.new(CARD.X, CARD.Y) * PIXELS
	local one = g.Sprite
	one.ScaleType, one.AnchorPoint = Enum.ScaleType.Tile, Vector2.new(0.5, 0.5)
	local labels = { one }
	for i = 2, PAIRS do
		labels[i] = one:Clone()
	end
	for i, l in labels do -- strewn evenly, in no rows (as Traits.drift)
		l.Position = UDim2.fromScale(0.12 + (i * 0.7548777 % 1) * 0.76, 0.1 + (i * 0.5698403 % 1) * 0.8)
		l.Parent = g
	end
	part.Parent = folder
	return { part = part, labels = labels }
end

remote.OnClientEvent:Connect(function(buf: buffer)
	local now, here = os.clock(), {}
	heard = now
	for _, s in SkyArmy.unpack(buf) do
		here[s.id] = true
		local was = swarms[s.id] :: any
		if was and was.attacks == s.attacks then
			local k = math.clamp(now - was.t, 0, 1)
			was.x0, was.z0 = was.x0 + (was.x - was.x0) * k, was.z0 + (was.z - was.z0) * k
			if (was.x0 - s.x) ^ 2 + (was.z0 - s.z) ^ 2 > 3000 ^ 2 then
				was.x0, was.z0 = s.x, s.z
			end
			was.x, was.z, was.men, was.kind, was.fights, was.out, was.t = s.x, s.z, s.men, s.kind, s.fights, s.out, now
		else
			local new = s :: any
			new.x0, new.z0, new.t, new.cards = s.x, s.z, now, if was then was.cards else {}
			swarms[s.id] = new
		end
	end
	for id, s in swarms do
		if not here[id] then
			for _, c in s.cards do
				drop(c)
			end
			swarms[id] = nil
		end
	end
	SkyArmy.reckon(swarms)
end)

local function clear()
	for _, s in swarms do
		for _, c in s.cards do
			c.part:Destroy()
		end
	end
	for _, c in spare do
		c.part:Destroy()
	end
	table.clear(swarms)
	table.clear(spare)
end

local base = 0 -- the mega map's ground
local function middle(s, now: number): Vector3
	local k = math.clamp(now - s.t, 0, 1)
	local x, z = s.x0 + (s.x - s.x0) * k, s.z0 + (s.z - s.z0) * k
	return SkyArmy.middle(s, x, z) + Vector3.new(0, base, 0)
end

local streaks = {} -- { part, from, to, at }
local function shoot(from: Vector3, to: Vector3, now: number)
	local s
	for _, one in streaks do
		if now > one.at + 0.5 then
			s = one
			break
		end
	end
	if not s then
		if #streaks >= STREAKS then
			return
		end
		local p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Material, p.Color, p.Size = Enum.Material.Neon, Color3.fromRGB(255, 225, 130), Vector3.new(3, 3, 90)
		p.Parent = folder
		s = { part = p }
		table.insert(streaks, s)
	end
	s.from, s.to, s.at = from, to, now
end

local moved, frames = {}, {}
local frame = 0
RunService.RenderStepped:Connect(function()
	if not next(swarms) then
		return
	end
	local now, camera = os.clock(), workspace.CurrentCamera.CFrame
	local eye, look = camera.Position, camera.LookVector
	if now - heard > 4 then -- the assault is over, or you left it
		clear()
		for _, s in streaks do
			s.part.CFrame = AWAY
		end
		return
	end
	local map = workspace:FindFirstChild("MegaMap")
	base = map and map:GetAttribute("Ground") or base
	frame += 1
	local clock = workspace:GetServerTimeNow()
	table.clear(moved)
	table.clear(frames)
	local makes, styles = MADE, STYLED
	local shooter, mark = nil, nil
	local pick, seen = math.random(1, 60), 0
	for id, s in swarms do
		local far = (s.x - eye.X) ^ 2 + (s.z - eye.Z) ^ 2
		local want = if far < SEEN * SEEN then math.ceil(s.men / FLIGHT) else 0
		for i = #s.cards, want + 1, -1 do
			drop(s.cards[i])
			s.cards[i] = nil
		end
		while #s.cards < want and makes > 0 do
			makes -= 1
			local c = make()
			c.frame, c.kind = nil, nil
			table.insert(s.cards, c)
		end
		if want == 0 or far > 3000 ^ 2 and (id + frame) % 2 == 0 then
			continue
		end
		local at = middle(s, now)
		local vx, vz = s.x - s.x0, s.z - s.z0
		for i, c in s.cards do
			if bit32.extract(s.out, i - 1) == 1 then -- real ones: BugView draws them
				moved[#moved + 1], frames[#frames + 1] = c.part, AWAY
				continue
			end
			local seed = id * 11 + i
			local round, rx, rz = SkyArmy.weave(s, i, clock)
			local p = at + round
			local to = eye - p
			if to:Dot(look) > CARD.X then
				continue -- behind you
			elseif to.Magnitude > 1 then
				moved[#moved + 1], frames[#frames + 1] = c.part, CFrame.lookAt(p, p - to) -- its back to the camera
			end
			if styles > 0 and (c.kind ~= s.kind or now > c.next) then
				styles -= 1
				c.next = now + (if to.Magnitude < 2500 then 0.12 else 0.6) + math.random() * 0.05 -- far off nobody sees wings
				local hx, hz = vx + rx, vz + rz
				local photo, size, borrowed = BugView.flying(s.kind, s.attacks, math.atan2(-hx, -hz), to.X, to.Z, math.floor(now * 12 + seed) % 4)
				if c.frame ~= photo or c.kind ~= s.kind or c.attacks ~= s.attacks then
					local px = size * GROWN * PIXELS
					for _, l in c.labels do
						if c.kind ~= s.kind or c.attacks ~= s.attacks then
							l.Size, l.TileSize = UDim2.fromOffset(px * 2, px), UDim2.fromOffset(px, px)
							l.ImageColor3 = if borrowed then RED else Color3.new(1, 1, 1)
						end
						l.Image = photo
					end
					c.frame, c.kind, c.attacks = photo, s.kind, s.attacks
				end
			end
			if s.fights and i == 1 then
				seen += 1
				if seen == pick then
					shooter = { p, s.attacks }
				elseif shooter and not mark and s.attacks ~= shooter[2] and (p - shooter[1]).Magnitude < 2500 then
					mark = p
				end
			end
		end
	end
	if shooter and mark then
		shoot(shooter[1], mark, now)
	end
	for _, s in streaks do
		local k = (now - s.at) / 0.5
		moved[#moved + 1] = s.part
		frames[#frames + 1] = if k < 1 then CFrame.lookAt(s.from:Lerp(s.to, k), s.to) else AWAY
	end
	if #moved > 0 then
		workspace:BulkMoveTo(moved, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end)
