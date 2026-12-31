-- Draws the hives' gunfire: the guns turning and kicking, the shells, the CIWS' tracers, and what blows up where. The server
-- decides every shot (HiveGuns.luau in Shared) and says so a second ahead; this only plays them back by its clock.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HiveGuns = require(ReplicatedStorage.Shared.HiveGuns)
local HivelinerModel = require(script.Parent.HivelinerModel)
local Soundscape = require(script.Parent.Soundscape)

local HiveBattle = {}

local TURN = 1 -- seconds a gun takes to turn
local TRACERS = 21 -- to a burst, drawn over and over
local BLAST, SMOKE = 0.5, 1.6 -- seconds
local HEARD = 0.1 -- a hive's guns are heard as if they were this much of the way off: Soundscape ends at 1,000 studs
local AWAY = CFrame.new(0, -5000, 0)

local folder = Instance.new("Folder")
folder.Name = "HiveShots"
folder.Parent = workspace

local shots = {} -- { h, m, target, spot, fire, arrive, by, stop, killed, and what's drawn of it }
local loose = {} -- shells no hive fired (HiveBattle.shell): { from, to, fire, arrive, size, arc, shell }
local blasts = {} -- { at, size, start, fire, smoke }
local guns = {} -- by hull's model, then mount: { yaw, pitch (welds), y, p (now), from, to, start, fired }
local spare = { Block = {}, Ball = {} } -- parts to use again
local moved, frames = {}, {} -- this frame's parts and where they go: moved all at once
local look, tick = Vector3.zAxis, 0 -- the camera's way, and the frame's number

local function put(p: Part, cf: CFrame)
	moved[#moved + 1], frames[#frames + 1] = p, cf
end
-- Is something this size behind the camera? Nobody sees it, so it isn't moved; where it is comes from the clock, not from the frame before.
local function behind(at: Vector3, size: number, eye: Vector3): boolean
	return (at - eye):Dot(look) < -size
end

local function take(shape: string, color: Color3, neon: boolean): Part
	local p = table.remove(spare[shape])
	if not p then
		p = Instance.new("Part")
		p.Shape = (Enum.PartType :: any)[shape]
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.CFrame = AWAY -- one fired behind the camera isn't placed yet
		p.Parent = folder
	end
	p.Color, p.Material, p.Transparency = color, if neon then Enum.Material.Neon else Enum.Material.Concrete, 0
	return p
end

local function give(p: Part?)
	if p then
		p.CFrame = AWAY
		p.Transparency = 1
		table.insert(spare[p.Shape.Name], p)
	end
end

local function hear(kind: string, at: Vector3, eye: Vector3)
	Soundscape.play(kind, eye + (at - eye) * HEARD)
end

local function blast(at: Vector3, size: number, now: number, eye: Vector3, kind: string)
	local b = { at = at, size = size, start = now,
		fire = take("Ball", Color3.fromRGB(255, 170, 70), true), smoke = take("Ball", Color3.fromRGB(70, 68, 66), false) }
	b.fire.Size, b.fire.CFrame = Vector3.one * size * 0.35, CFrame.new(at)
	b.smoke.Size, b.smoke.CFrame, b.smoke.Transparency = Vector3.one * size * 0.3, b.fire.CFrame, 0.25
	table.insert(blasts, b)
	hear(kind, at, eye)
end
HiveBattle.blast = blast

local function gunOf(hull, m: number)
	local list = guns[hull.model]
	if not list then
		list = {}
		guns[hull.model] = list
	end
	local g = list[m]
	if not g then
		local parts = hull.model:FindFirstChild("Guns")
		local yaw, pitch = parts:FindFirstChild("Yaw" .. m), parts:FindFirstChild("Pitch" .. m)
		g = { yaw = yaw:FindFirstChildOfClass("Weld"), pitch = pitch:FindFirstChildOfClass("Weld"), y = 0, p = 0 }
		list[m] = g
	end
	return g
end

-- Turns gun m to `point`, k (0 to 1) of the way there from where it was at k = 0; returns its muzzle.
local function point(hull, m: number, at: Vector3, k: number, key: any, kick: number): Vector3
	local mount = HiveGuns.MOUNTS[m]
	local g = gunOf(hull, m)
	if g.key ~= key then
		g.key, g.y0, g.p0 = key, g.y, g.p
	end
	local y, p = HiveGuns.aim(hull.cf, mount, at)
	k = k * k * (3 - 2 * k)
	g.y = g.y0 + ((y - g.y0 + math.pi) % (2 * math.pi) - math.pi) * k -- the short way round
	g.p = g.p0 + (p - g.p0) * k
	local yaw, pitch = HivelinerModel.turned(mount.kind, g.y, g.p, kick)
	g.yaw.C0, g.pitch.C0 = mount.cf * yaw, pitch
	return hull.cf * (mount.cf * yaw * pitch * Vector3.new(0, 0, -HivelinerModel.LENGTH[mount.kind]))
end

local function drop(s)
	give(s.shell)
	give(s.flash)
	for _, p in s.tracers or {} do
		give(p)
	end
end

function HiveBattle.clear()
	for _, s in shots do
		drop(s)
	end
	for _, b in blasts do
		give(b.fire)
		give(b.smoke)
	end
	for _, s in loose do
		give(s.shell)
	end
	shots, loose, blasts, guns = {}, {}, {}, {}
	for _, list in spare do -- a big battle leaves hundreds
		for _, p in list do
			p:Destroy()
		end
		table.clear(list)
	end
end

(ReplicatedStorage:WaitForChild("HiveShots") :: RemoteEvent).OnClientEvent:Connect(function(list)
	local now = workspace:GetServerTimeNow()
	for _, s in list do
		if s[6] > now then -- arrive
			table.insert(shots, { h = s[1], m = s[2], target = s[3], spot = s[4], fire = s[5], arrive = s[6], by = s[7], stop = s[8], killed = s[9] })
		end
	end
end)

-- One shot at time `now`; true once it's over.
local function play(s, now: number, eye: Vector3, hulls): boolean
	local hull, other = hulls[s.h], hulls[s.target]
	if not hull or (s.target ~= 0 and not other) then
		return now > s.arrive -- its hive isn't built here yet
	end
	local broadside = s.target == 0
	local to = if broadside then s.spot else other.cf * s.spot
	local since = now - s.fire
	if since < 0.5 then -- turn, fire, kick
		local kick = if since > 0 then 38 * (1 - since / 0.5) else 0
		local muzzle = point(hull, s.m, to, math.clamp(1 + since / TURN, 0, 1), s, kick)
		if since >= 0 and not s.from then
			s.from = muzzle
			s.shell = take("Block", if broadside then Color3.fromRGB(255, 120, 60) else Color3.fromRGB(255, 225, 150), true)
			s.shell.Size = if broadside then Vector3.new(34, 34, 160) else Vector3.new(48, 48, 380)
			s.flash = take("Ball", Color3.fromRGB(255, 220, 140), true)
			s.flash.Size = Vector3.one * (if broadside then 80 else 160)
			hear("cannon", muzzle, eye)
		end
		if s.flash then
			put(s.flash, CFrame.new(muzzle))
			s.flash.Transparency = math.clamp(since / 0.15, 0, 1)
		end
	elseif s.flash then
		give(s.flash)
		s.flash = nil
	end
	if since < 0 then
		return false
	end
	if not s.from then -- its hive was built after it fired
		s.from = (hull.cf * HiveGuns.MOUNTS[s.m].cf).Position
	end
	local function at(t: number): Vector3
		return HiveGuns.path(s.from, to, math.clamp((t - s.fire) / (s.arrive - s.fire), 0, 1))
	end
	local here = at(now)
	if s.by ~= 0 and now > s.stop - HiveGuns.BURST - TURN then -- the CIWS
		if now < s.stop then
			local burst = now - (s.stop - HiveGuns.BURST)
			local g = gunOf(other, s.by)
			if burst > 0 then
				g.hold = s.stop
			elseif g.hold and now < g.hold then -- still shooting at the shell before
				g = nil
			end
			local muzzle = g and point(other, s.by, here, math.clamp(1 + burst / TURN, 0, 1), s, 0)
			if burst > 0 then
				if not s.tracers then
					s.tracers = {}
					for i = 1, TRACERS do
						s.tracers[i] = take("Block", Color3.fromRGB(255, 235, 120), true)
						s.tracers[i].Size = Vector3.new(9, 9, 130)
					end
				end
				for i, p in s.tracers do
					local k = (burst * 3 + i / TRACERS) % 1
					local wide = Vector3.new(math.noise(i, now * 9), math.noise(now * 9, i), 0) * 60 * k -- they spray a little
					local spot = muzzle:Lerp(here, k) + wide
					put(p, CFrame.lookAt(spot, here + wide * 1.01 + Vector3.new(0, 0, 0.01)))
				end
				if now - (s.heard or 0) > 0.25 then
					s.heard = now
					hear("turret", muzzle, eye)
				end
			end
		elseif s.tracers then
			for _, p in s.tracers do
				give(p)
			end
			s.tracers = nil
		end
	end
	if s.killed and now >= s.stop then -- hit in the air: it blows up there
		blast(at(s.stop), 330, now, eye, "boom")
		return true
	elseif now >= s.arrive then
		blast(to, if broadside then 170 else 420, now, eye, if broadside then "boom" else "quake")
		return true
	end
	if s.shell and not behind(here, 400, eye) then
		put(s.shell, CFrame.lookAt(here, at(now + 0.05) + Vector3.new(0, 0, 0.01)))
	end
	return false
end

-- A shell from one place to another, that blows up `size` studs wide. arc: as HiveGuns.path's.
function HiveBattle.shell(from: Vector3, to: Vector3, fire: number, arrive: number, size: number, arc: number?)
	local p = take("Block", Color3.fromRGB(255, 120, 60), true)
	p.Size = Vector3.new(size * 0.14, size * 0.14, size * 0.6)
	table.insert(loose, { from = from, to = to, fire = fire, arrive = arrive, size = size, arc = arc, shell = p })
end

-- Every frame. hulls: by number, { cf, model }, those that are built.
function HiveBattle.step(now: number, eye: Vector3, hulls)
	look, tick = workspace.CurrentCamera.CFrame.LookVector, tick + 1
	table.clear(moved)
	table.clear(frames)
	for i = #shots, 1, -1 do
		local s = shots[i]
		if play(s, now, eye, hulls) then
			drop(s)
			shots[i] = shots[#shots]
			shots[#shots] = nil
		end
	end
	for i = #loose, 1, -1 do
		local s = loose[i]
		local k = (now - s.fire) / (s.arrive - s.fire)
		if k >= 1 then
			blast(s.to, s.size, now, eye, "boom")
			give(s.shell)
			loose[i] = loose[#loose]
			loose[#loose] = nil
		else
			local here = HiveGuns.path(s.from, s.to, k, s.arc)
			if not behind(here, s.size, eye) then
				put(s.shell, CFrame.lookAt(here, HiveGuns.path(s.from, s.to, k + 0.01, s.arc) + Vector3.new(0, 0, 0.01)))
			end
		end
	end
	for i = #blasts, 1, -1 do
		local b = blasts[i]
		local t = now - b.start
		if t > SMOKE then
			give(b.fire)
			give(b.smoke)
			blasts[i] = blasts[#blasts]
			blasts[#blasts] = nil
			continue
		end
		if b.fire and t >= BLAST then -- burnt out: only the smoke is left
			give(b.fire)
			b.fire = nil
		end
		if behind(b.at, b.size, eye) then
			continue
		end
		if b.fire then
			local f = t / BLAST
			b.fire.Size = Vector3.one * b.size * (0.35 + 0.65 * math.sqrt(f))
			b.fire.Transparency = f * f
		elseif (i + tick) % 2 == 0 and (b.at - eye).Magnitude > 20 * b.size then
			continue -- a small puff far off: every other frame
		end
		local k = t / SMOKE
		b.smoke.Size = Vector3.one * b.size * (0.3 + 0.6 * math.sqrt(k)) -- inside the fire at first
		b.smoke.Transparency = 0.25 + 0.75 * k
		put(b.smoke, CFrame.new(b.at + Vector3.new(0, 40 * k, 0)))
	end
	if #moved > 0 then
		workspace:BulkMoveTo(moved, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

return HiveBattle
