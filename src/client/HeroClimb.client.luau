-- Your hero on surfaces (docs/mobility-plan.md section 9): a hero that climbs (Keywords.climbs, as its bugs) and walks
-- into a wall goes up it, and walks walls, undersides and wires the way its bugs do, by the same surfaces and the
-- same stepping (Climb.step): pushing toward the wall goes up it, away from it down, so the controls turn with it.
-- While it's on one the Humanoid stands aside (PlatformStand) and two aligns hold the root on the surface, its up the
-- surface's normal; the camera rolls part of the way with it. Back on the ground, or up onto a roof, the Humanoid
-- walks it again, upright. Jump to leap off. The server hears which surface it's on (HeroSurface: no fall damage).
-- Why aligns and not a ControllerManager (the plan's first idea): its ground controller still falls under world
-- gravity on a wall, so it would need this hold anyway, and stepping it like a bug keeps hero and bugs in agreement.
-- shortcut: on a surface your hero doesn't bump bugs (as bugs off the ground bump no one).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Surfaces = require(ReplicatedStorage.Shared.Surfaces)
local Climb = require(ReplicatedStorage.Shared.Climb)
local Keywords = require(ReplicatedStorage.Shared.Keywords)
local Heroes = require(ReplicatedStorage.Shared.Heroes)

local player = Players.LocalPlayer
local remote = ReplicatedStorage:WaitForChild("HeroSurface") :: RemoteEvent
local controls = require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule") :: any):GetControls()

local ROOT_Y = 3 -- HeroBody.ROOT_Y: the root's centre above the feet
local AHEAD = 8 -- studs ahead the step aims
local ROLL = 0.35 -- share of the way the camera rolls toward the surface's up
local ROLL_TIME = 0.3 -- seconds it takes to roll
local LEAP = 30 -- studs/s off the surface when you jump

local st = nil -- on a surface: { s, u, v, x, z, radius, char, att, ap, ao, look, sent }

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

-- The root's CFrame on surface s at (u, v): ROOT_Y out from it, its up the normal, facing `look` along it.
local function frameOn(s: number, u: number, v: number, look: Vector3): CFrame
	local f = Surfaces.frame(s, u, v, ROOT_Y)
	local n = f.UpVector
	local l = look - n * look:Dot(n)
	if l.Magnitude < 0.05 then
		l = f.LookVector
	end
	return CFrame.lookAt(f.Position, f.Position + l.Unit, n)
end

local function enter(char: Model, root: BasePart, hum: Humanoid, t, p: Vector3)
	local b = { s = 0, x = 0, z = 0, radius = 0.5, char = char, look = root.CFrame.LookVector }
	Climb.put(b, t, p)
	if b.s == 0 then
		return
	end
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

-- Off the surface: the Humanoid walks it again, its root at `cf` (upright), thrown with `push` if given.
local function leave(root: BasePart?, hum: Humanoid?, cf: CFrame?, push: Vector3?)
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
		hum.PlatformStand = false
		root.CanCollide = true
		if cf then
			root.CFrame = cf
		end
		root.AssemblyLinearVelocity = push or Vector3.zero
		if push then
			hum:ChangeState(Enum.HumanoidStateType.Freefall)
		end
	end
	remote:FireServer(0)
end

-- Onto a surface, if the hero walks into a wall, or onto a wire's end (from a roof, or a pole's foot) it steps at.
local function tryEnter(char: Model, root: BasePart, hum: Humanoid, dir: Vector3)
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
			local p = t.cf:PointToWorldSpace(Vector3.new(c[3], 0, c[4]))
			local into = w.cf:PointToWorldSpace(Vector3.new(w.w / 2, 0, w.d / 2)) - p
			local level = Vector3.new(into.X, 0, into.Z)
			-- along the wire's way (a pole goes straight up: any step at its foot gets on)
			if level.Magnitude < 0.3 * into.Magnitude or ahead.Magnitude < 0.1 or level.Unit:Dot(ahead.Unit) > 0.5 then
				enter(char, root, hum, w, p)
				return
			end
		end
	end
end

RunService.Stepped:Connect(function(_, dt: number)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if st and (st.char ~= char or not (hum and root) or hum.Health <= 0 or not Surfaces.list[st.s]) then
		leave(if st.char == char then root else nil, if st.char == char then hum else nil) -- a new body, death, or a new map
	end
	if not (char and hum and root) or hum.Health <= 0 or #Surfaces.list == 0 then
		return
	end
	if not Keywords.climbs(Heroes.active(player)) or player:GetAttribute("Strategic") or hum:GetAttribute("Aloft") then -- Aloft: flying (HeroFlight)
		if st then
			leave(root, hum)
		end
		return
	end
	local cam = workspace.CurrentCamera.CFrame
	local mv = controls:GetMoveVector()
	-- Toward where the camera looks: into a wall is up it, away from it down (Climb.step).
	local dir = cam.RightVector * mv.X - cam.LookVector * mv.Z
	if not st then
		if dir.Magnitude > 0.1 and hum.WalkSpeed > 0 then
			tryEnter(char, root, hum, dir)
		end
		if not st then
			return
		end
		remote:FireServer(st.s)
		st.sent = st.s
	end
	local n = Surfaces.list[st.s].cf.UpVector
	if hum.Jump then
		hum.Jump = false
		leave(root, hum, CFrame.lookAt(root.Position, root.Position + flat(cam.LookVector)), n * LEAP + Vector3.yAxis * 10)
		return
	end
	Climb.tick() -- (wire single file: only your hero here)
	if dir.Magnitude > 0.1 then
		local here = Surfaces.frame(st.s, st.u, st.v, 0).Position
		local u0, v0, s0 = st.u, st.v, st.s
		Climb.step(st, here + dir.Unit * AHEAD, hum.WalkSpeed * dt)
		if st.s == s0 and st.u and (st.u ~= u0 or st.v ~= v0) then
			st.look = Surfaces.list[st.s].cf:VectorToWorldSpace(Vector3.new(st.u - u0, 0, st.v - v0))
		end
	end
	if st.s == 0 or Surfaces.list[st.s].kind == Surfaces.ROOF then
		-- Down on the ground or up on a roof: the Humanoid walks it from here, upright.
		local pos = if st.s == 0 then Surfaces.frame(0, st.x, st.z, ROOT_Y).Position else Surfaces.frame(st.s, st.u, st.v, ROOT_Y).Position
		leave(root, hum, CFrame.lookAt(pos, pos + flat(if dir.Magnitude > 0.1 then dir else cam.LookVector)))
		return
	end
	local cf = frameOn(st.s, st.u, st.v, st.look)
	st.ap.Position = cf.Position
	st.ao.CFrame = cf
	if st.s ~= st.sent then
		remote:FireServer(st.s)
		st.sent = st.s
	end
end)

-- The camera rolls ROLL of the way toward the surface's up while on one, after the camera scripts (and ShiftLock).
local roll = 0
RunService:BindToRenderStep("TelhiClimbCamera", Enum.RenderPriority.Camera.Value + 2, function(dt: number)
	local cam = workspace.CurrentCamera
	local cf = cam.CFrame
	local target = 0
	local s = st and Surfaces.list[st.s]
	if s then
		local n = s.cf.UpVector
		local np = n - cf.LookVector * n:Dot(cf.LookVector) -- its up, as seen on screen
		if np.Magnitude > 0.1 then
			np = np.Unit
			target = math.atan2(cf.UpVector:Cross(np):Dot(cf.LookVector), cf.UpVector:Dot(np)) * ROLL
		end
	end
	roll += (target - roll) * math.min(1, dt / ROLL_TIME)
	if math.abs(roll) > 1e-3 then
		cam.CFrame = cf * CFrame.Angles(0, 0, -roll)
	end
end)
