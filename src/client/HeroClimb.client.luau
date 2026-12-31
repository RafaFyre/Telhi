-- Your hero on surfaces (docs/mobility-plan.md section 9): a hero that climbs (Keywords.climbs, as its bugs) and walks
-- into a wall goes up it, and walks walls, undersides and wires the way its bugs do, by the same surfaces and the
-- same stepping (Climb.step), at its own full speed. The camera tips over with it (HeroArm.up), so a wall is a floor:
-- forward into it goes up it, back goes down, and the hero faces where the camera looks, as on the ground.
-- While it's on one the Humanoid stands aside (PlatformStand) and two aligns hold the root on the surface, its up the
-- surface's normal. Back on the ground, or up onto a roof, the Humanoid
-- walks it again, upright. Jump to leap off. The server hears which surface it's on (HeroSurface: no fall damage).
-- Why aligns and not a ControllerManager (the plan's first idea): its ground controller still falls under world
-- gravity on a wall, so it would need this hold anyway, and stepping it like a bug keeps hero and bugs in agreement.
-- War beasts too (Scale.luau): a hero that climbs goes up a leg it walks into and over the hide, carried along as the beast
-- walks, the same way on it as on a wall; on a floor up there the Humanoid walks it again.
-- shortcut: on a surface your hero doesn't bump bugs (as bugs off the ground bump no one).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Surfaces = require(ReplicatedStorage.Shared.Surfaces)
local Climb = require(ReplicatedStorage.Shared.Climb)
local Scale = require(ReplicatedStorage.Shared.Scale)
local Keywords = require(ReplicatedStorage.Shared.Keywords)
local Heroes = require(ReplicatedStorage.Shared.Heroes)
local HeroArm = require(script.Parent.HeroArm)

local player = Players.LocalPlayer
local remote = ReplicatedStorage:WaitForChild("HeroSurface") :: RemoteEvent
local controls = require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule") :: any):GetControls()

local ROOT_Y = 3 -- HeroBody.ROOT_Y: the root's centre above the feet
local AHEAD = 8 -- studs ahead the step aims
local EASE = 0.06 -- seconds, about: how fast the body turns over onto a new surface
local LEAP = 30 -- studs/s off the surface when you jump

local st = nil -- on a surface: { s, u, v, x, z, radius, char, att, ap, ao, look, sent, at, off, on }: at is where the root was last put, off what's left of its turn onto surface `on`. On a beast (s = Scale.ID): beast, its id; e, the piece of its hide; l, ln: the feet and the normal there; n: the normal now

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Include
local filtered: any = false -- the Map the filter was last set for (setting it every ray is costly)
local function rays(): RaycastParams
	local map = workspace:FindFirstChild("Map")
	if map ~= filtered then
		filtered = map
		params.FilterDescendantsInstances = if map then { map, workspace.Terrain } else { workspace.Terrain }
	end
	return params
end

local function flat(v: Vector3): Vector3
	local f = Vector3.new(v.X, 0, v.Z)
	return if f.Magnitude > 1e-3 then f.Unit else Vector3.new(0, 0, -1)
end

-- At p, its up n, facing `look` along the surface, or `other` when that points straight off it.
local function facing(p: Vector3, n: Vector3, look: Vector3, other: Vector3): CFrame
	local l = look - n * look:Dot(n)
	if l.Magnitude < 0.05 then
		l = other
	end
	return CFrame.lookAt(p, p + l.Unit, n)
end

-- The root's CFrame on surface s at (u, v): ROOT_Y out from it, its up the normal, facing `look` along it.
local function frameOn(s: number, u: number, v: number, look: Vector3): CFrame
	local f = Surfaces.frame(s, u, v, ROOT_Y)
	return facing(f.Position, f.UpVector, look, f.LookVector)
end

local function start(char: Model, root: BasePart)
	return { s = 0, x = 0, z = 0, radius = 0.5, char = char, look = root.CFrame.LookVector, at = root.CFrame, off = CFrame.identity, on = 0 }
end
local function hold(b, char: Model, root: BasePart, hum: Humanoid)
	local att = Instance.new("Attachment")
	att.Parent = root
	local ap = Instance.new("AlignPosition")
	ap.Mode = Enum.PositionAlignmentMode.OneAttachment
	ap.Attachment0 = att
	ap.RigidityEnabled = true
	ap.Position = root.Position
	ap.Parent = root
	local ao = Instance.new("AlignOrientation")
	ao.Mode = Enum.OrientationAlignmentMode.OneAttachment
	ao.Attachment0 = att
	ao.RigidityEnabled = true
	ao.CFrame = root.CFrame
	ao.Parent = root
	b.att, b.ap, b.ao = att, ap, ao
	st = b
	hum.PlatformStand = true
	root.CanCollide = false -- it rounds edges through the corner; the aligns hold it
	char:SetAttribute("Climbing", true) -- ShiftLock and BugView leave the root alone
end

local function enter(char: Model, root: BasePart, hum: Humanoid, t, p: Vector3)
	local b = start(char, root)
	Climb.put(b, t, p)
	if b.s ~= 0 then
		hold(b, char, root, hum)
	end
end

-- The camera's up for surface s: its normal, but a wire's sides are no floor, so on one it stays upright.
local function tip(s)
	HeroArm.up(if s.kind == Surfaces.WIRE then Vector3.yAxis else s.cf.UpVector)
end

-- Off the surface: the Humanoid walks it again, its root at `pos` (upright), thrown with `push` if given.
local function leave(root: BasePart?, hum: Humanoid?, pos: Vector3?, push: Vector3?)
	local b = st
	st = nil
	if not b then
		return
	end
	b.att:Destroy()
	b.ap:Destroy()
	b.ao:Destroy()
	if b.char.Parent then
		b.char:SetAttribute("Climbing", nil)
	end
	if root and hum then
		HeroArm.up(Vector3.yAxis)
		hum.PlatformStand = false
		root.CanCollide = true
		local at = pos or root.Position
		root.CFrame = CFrame.lookAt(at, at + flat(HeroArm.turn().LookVector))
		root.AssemblyLinearVelocity = push or Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
		if pos then
			hum:ChangeState(if push then Enum.HumanoidStateType.Freefall else Enum.HumanoidStateType.Running)
		end
	else
		HeroArm.reset()
	end
	remote:FireServer(0)
end

-- Onto a surface, if the hero walks into a wall, or onto a wire's end (from a roof, or a pole's foot) it steps at.
local function tryEnter(char: Model, root: BasePart, hum: Humanoid, dir: Vector3, forward: boolean)
	local ahead = Vector3.new(dir.X, 0, dir.Z)
	if ahead.Magnitude > 0.1 then
		local hit = workspace:Raycast(root.Position, ahead.Unit * (root.Size.Z / 2 + 1), rays())
		if hit and math.abs(hit.Normal.Y) < 0.5 then
			local t = Surfaces.find(hit.Position, hit.Normal)
			if t and t.kind == Surfaces.WALL then
				enter(char, root, hum, t, hit.Position)
				return
			end
		end
	end
	-- A ray along its own down finds the surface it stands on (the ground if no face is there).
	local down = workspace:Raycast(root.Position, -root.CFrame.UpVector * (ROOT_Y + 1), rays())
	if not down then
		return
	end
	local t, u, v = Surfaces.find(down.Position, down.Normal)
	if not t then
		local g = Surfaces.list[1]
		if not (g and g.kind == Surfaces.GROUND) then
			return
		end
		local l = g.cf:PointToObjectSpace(down.Position)
		t, u, v = g, l.X, l.Z
	end
	for _, c in Surfaces.linksNear(t, u, v, 1.5) do
		local w = Surfaces.list[c[1][5]]
		if w.kind == Surfaces.WIRE then
			local p = Surfaces.point(t, c[3], c[4])
			local into = w.cf:PointToWorldSpace(Vector3.new(w.w / 2, 0, w.d / 2)) - p
			local level = Vector3.new(into.X, 0, into.Z)
			-- along the wire's way (a pole goes straight up: a step forward at its foot gets on)
			local steep = level.Magnitude < 0.3 * into.Magnitude
			if if steep then forward else ahead.Magnitude < 0.1 or level.Unit:Dot(ahead.Unit) > 0.5 then
				enter(char, root, hum, w, p)
				return
			end
		end
	end
end

local FLOORS = { Deck = true, Howdah = true, Landing = true, Drawbridge = true, Stairs = true } -- a beast's parts it stands on by itself
local floorRays = RaycastParams.new()
floorRays.FilterType = Enum.RaycastFilterType.Include
floorRays.RespectCanCollide = true

-- Puts the hero at p on the hide of beast t.
local function cling(b, t, p: Vector3, n: Vector3, e)
	local f = Scale.frame(e, t.rig.motions)
	b.e, b.l, b.ln, b.n = e, f:PointToObjectSpace(p), f:VectorToObjectSpace(n), n
end

-- Onto a war beast, if the hero walks into its leg or side, or falls onto its back.
local function tryScale(char: Model, root: BasePart, hum: Humanoid, dir: Vector3)
	local from = root.Position
	for id, t in Scale.beasts do
		if t.rig and t.base and (t.base.Position - from).Magnitude < t.rig.unit * 25 then
			floorRays.FilterDescendantsInstances = { t.model }
			local floor = workspace:Raycast(from, Vector3.yAxis * -12, floorRays)
			if floor and FLOORS[floor.Instance.Name] then
				return -- aboard: he walks and jumps about there, in and out of its rooms
			end
			local hide, motions = t.rig.hide, t.rig.motions
			local d, n = Scale.nearest(hide, motions, from)
			local falls = hum.FloorMaterial == Enum.Material.Air and root.AssemblyLinearVelocity.Y < -1 and n.Y > 0
			if d < root.Size.Z / 2 + 1 and (falls or n.Y < 0.7 and dir:Dot(n) < -0.3) then
				local b = start(char, root)
				b.s, b.beast = Scale.ID, id
				local p, out, e = Scale.onto(hide, motions, from)
				cling(b, t, p, out, e)
				hold(b, char, root, hum)
				return
			end
		end
	end
end

-- One frame on a beast: carried with the limb it's on, then on by itself along `dir`.
local function scale(root: BasePart, hum: Humanoid, dt: number, way: () -> Vector3)
	local t = Scale.beasts[st.beast]
	if not (t and t.rig) then
		leave(root, hum) -- it's gone from under him
		return
	end
	local hide, motions = t.rig.hide, t.rig.motions
	local f = Scale.frame(st.e, motions)
	st.n = f:VectorToWorldSpace(st.ln)
	HeroArm.up(st.n)
	if hum.Jump then
		hum.Jump = false
		leave(root, hum, root.Position, st.n * LEAP + Vector3.yAxis * 10)
		return
	end
	local dir = way()
	local p, n, e = Scale.onto(hide, motions, f * st.l) -- (limbs slide over each other)
	local down = false
	if dir.Magnitude > 0.1 then
		local was = p
		local over
		p, n, over = Scale.move(hide, motions, p, n, dir.Unit, hum.WalkSpeed * dt)
		e = over or e
		down = p.Y < was.Y
		st.look = dir
	end
	cling(st, t, p, n, e)
	if n.Y > Scale.TOP then
		local floor = workspace:Raycast(p + Vector3.yAxis * 2, Vector3.yAxis * -4, floorRays)
		if floor and FLOORS[floor.Instance.Name] and floor.Normal.Y > Scale.TOP then
			leave(root, hum, floor.Position + Vector3.yAxis * ROOT_Y)
			return
		end
	end
	local at = p + n * ROOT_Y
	local ground = workspace:Raycast(at + Vector3.yAxis * ROOT_Y, Vector3.yAxis * -2 * ROOT_Y, rays())
	if ground then
		if down then -- at its foot
			leave(root, hum, ground.Position + Vector3.yAxis * ROOT_Y)
			return
		end
		at += Vector3.yAxis * math.max(0, ground.Position.Y + 1 - at.Y) -- never under it, where the hide curves in at the foot
	end
	HeroArm.up(n)
	if not hum.AutoRotate then -- (ShiftLock has it face where the camera looks)
		st.look = HeroArm.turn().LookVector
	end
	local cf = facing(at, n, st.look, f.LookVector:Cross(n))
	if st.on ~= e then
		st.on, st.off = e, cf:Inverse() * st.at
	end
	st.off = st.off:Lerp(CFrame.identity, 1 - math.exp(-dt / EASE))
	st.at = cf * st.off
	st.ap.Position = st.at.Position
	st.ao.CFrame = st.at
end

RunService.Stepped:Connect(function(_, dt: number)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if st and (st.char ~= char or not (hum and root) or hum.Health <= 0 or hum:GetAttribute("Downed") or not (st.beast or Surfaces.list[st.s])) then
		leave(if st.char == char then root else nil, if st.char == char then hum else nil) -- a new body, death, or a new map
	end
	if not (char and hum and root) or hum.Health <= 0 or hum:GetAttribute("Downed") or #Surfaces.list == 0 and not next(Scale.beasts) then
		return
	end
	if not Keywords.climbs(Heroes.active(player)) or not player:GetAttribute("Mode") or player:GetAttribute("Strategic") or hum:GetAttribute("Aloft") then -- Aloft: flying (HeroFlight)
		if st then
			leave(root, hum)
		end
		return
	end
	local mv = controls:GetMoveVector()
	-- Where the move keys point along what it stands on, the camera being tipped onto that too.
	local function way(): Vector3
		local turn = HeroArm.turn()
		local look = turn.LookVector
		local n = if not st then Vector3.yAxis elseif st.beast then st.n elseif Surfaces.list[st.s].kind ~= Surfaces.WIRE then Surfaces.list[st.s].cf.UpVector else Vector3.yAxis
		look -= n * look:Dot(n)
		return turn.RightVector * mv.X - (if look.Magnitude > 1e-3 then look.Unit else Vector3.zero) * mv.Z
	end
	if not st then
		local dir = way()
		if dir.Magnitude > 0.1 and hum.WalkSpeed > 0 then
			if #Surfaces.list > 0 then
				tryEnter(char, root, hum, dir, mv.Z < -0.1)
			end
			if not st then
				tryScale(char, root, hum, dir.Unit)
			end
		end
		if not st then
			return
		end
		remote:FireServer(st.s)
		st.sent = st.s
	end
	if st.beast then
		scale(root, hum, dt, way)
		return
	end
	local was = Surfaces.list[st.s]
	local n = was.cf.UpVector
	tip(was)
	if hum.Jump then
		hum.Jump = false
		leave(root, hum, root.Position, n * LEAP + Vector3.yAxis * 10)
		return
	end
	local dir = way()
	if was.kind == Surfaces.WIRE and math.abs(was.cf.RightVector.Y) > 0.7 then
		dir = Vector3.yAxis * -mv.Z -- a pole: forward is up it, back down
	end
	Climb.tick() -- (wire single file: only your hero here)
	if dir.Magnitude > 0.1 then
		local here = Surfaces.frame(st.s, st.u, st.v, 0).Position
		local u0, v0 = st.u, st.v
		Climb.step(st, here + dir.Unit * AHEAD, hum.WalkSpeed * dt / Climb.SPEED[was.kind]) -- bugs slow down on walls, heroes don't
		if st.s == was.id and (st.u ~= u0 or st.v ~= v0) then
			st.look = was.cf:VectorToWorldSpace(Vector3.new(st.u - u0, 0, st.v - v0))
		end
	end
	local s = Surfaces.list[st.s]
	if st.s == 0 or s.kind == Surfaces.ROOF then
		-- Down on the ground or up on a roof: the Humanoid walks it from here, upright, its whole body clear of the
		-- wall it came down, or over the one it came up.
		local pos = if st.s == 0 then Surfaces.frame(0, st.x, st.z, ROOT_Y).Position else Surfaces.frame(st.s, st.u, st.v, ROOT_Y).Position
		if was.kind == Surfaces.WALL then
			local up = pos.Y > was.cf:PointToWorldSpace(Vector3.new(was.w / 2, 0, was.d / 2)).Y + ROOT_Y
			pos += flat(n) * (root.Size.Z / 2 + 0.1) * (if up then -1 else 1)
		end
		leave(root, hum, pos)
		return
	end
	tip(s)
	if s.kind ~= Surfaces.WIRE and not hum.AutoRotate then -- (ShiftLock has it face where the camera looks)
		st.look = HeroArm.turn().LookVector
	end
	local cf = frameOn(st.s, st.u, st.v, st.look)
	if st.on ~= st.s then
		st.on, st.off = st.s, cf:Inverse() * st.at
	end
	st.off = st.off:Lerp(CFrame.identity, 1 - math.exp(-dt / EASE))
	st.at = cf * st.off
	st.ap.Position = st.at.Position
	st.ao.CFrame = st.at
	if st.s ~= st.sent then
		remote:FireServer(st.s)
		st.sent = st.s
	end
end)
