-- Bug and hero animations, played on each client so they cost the server nothing.
-- Limbs are two sticks: an upper one (Leg, Arm, WeaponArm) that swings from the hip or shoulder, and a lower one
-- (Shin, Forearm, WeaponForearm) that also bends at the knee or elbow; Weapon parts ride on the weapon arm's lower
-- stick (its upper one if it has none). Walking swings legs and, opposite them, arms; knees lift the foot on the
-- forward swing. On each attack the weapon arm chops, straightening at the hit and folding on the follow-through, or
-- for ranged units (ranged = true in Config.Enemies) kicks up while the elbow folds back with the recoil. A model
-- with one straight stick per limb still works, without the bend. The FlagArm isn't animated: it holds the pole still.
-- Running, the whole body moves too: it pops up at each stride and twists a little with the arms, which swing whole
-- from the shoulder. Standing, it breathes: a slow rise and swell of the body, the arms drifting with it.
-- Bug models are this client's own (BugView draws the nearest bugs as full models in workspace.Bugs and moves their
-- Body); heroes are the server's. Here every animated part drops its weld (locally) and is placed each frame from the
-- Body plus its pose, so nothing the server replicates can undo the pose. The swing connects at
-- Config.AttackWindup, the same moment the server lands the hit.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local SWING_SOUNDS = require(ReplicatedStorage.Shared.Heroes).SWING_SOUNDS
local BugFace = require(script.Parent.BugFace)
require(script.Parent.BugView) -- starts drawing the bugs this script animates

local UPPER = { Leg = "leg", Arm = "arm", WeaponArm = "weapon" }
local LOWER = { Shin = "leg", Forearm = "arm", WeaponForearm = "weapon" }
local RANGED = {}
for _, e in Config.Enemies do
	RANGED[e.name] = e.ranged == true
end
local HIT = Config.AttackWindup
local WINDUP, RECOVER = HIT * 0.6, 0.25 -- raise the weapon back, chop down by HIT, settle over RECOVER

-- Weapon tilt (radians about the bug's side axis) t seconds into a swing: back (+), then a chop forward (-) that
-- bottoms out exactly at HIT.
local function swingAngle(t: number): number
	if t < 0 or t > HIT + RECOVER then
		return 0
	elseif t < WINDUP then
		return 0.6 * t / WINDUP
	elseif t < HIT then
		return 0.6 - 2 * (t - WINDUP) / (HIT - WINDUP)
	end
	return -1.4 * (1 - (t - HIT) / RECOVER)
end
assert(swingAngle(HIT) == -1.4 and swingAngle(0) == 0 and swingAngle(HIT + RECOVER) == 0, "swing must connect at HIT")

-- Ranged units hold steady while aiming, then the muzzle kicks up (+) as the shot fires at HIT.
local function recoilAngle(t: number): number
	if t < HIT or t > HIT + RECOVER then
		return 0
	end
	return 0.45 * (1 - (t - HIT) / RECOVER)
end

-- Extra elbow bend (+ folds it) t seconds into a melee swing: cocked on the windup, nearly straight as the blade
-- connects at HIT, then folded on the follow-through, settling by HIT + RECOVER.
local FOLLOW = RECOVER * 0.4
local function swingBend(t: number): number
	if t < 0 or t > HIT + RECOVER then
		return 0
	elseif t < WINDUP then
		return 0.5 * t / WINDUP
	elseif t < HIT then
		return 0.5 - (t - WINDUP) / (HIT - WINDUP)
	elseif t < HIT + FOLLOW then
		return -0.5 + 1.3 * (t - HIT) / FOLLOW
	end
	return 0.8 * (1 - (t - HIT - FOLLOW) / (RECOVER - FOLLOW))
end
assert(
	math.abs(swingBend(HIT) + 0.5) < 1e-9 and math.abs(swingBend(HIT + FOLLOW) - 0.8) < 1e-9 and math.abs(swingBend(HIT + RECOVER)) < 1e-9,
	"elbow straightens at the hit and settles by the end"
)

-- Ranged units: the shot folds the elbow, pulling the gun back toward the shoulder.
local function recoilBend(t: number): number
	return recoilAngle(t) / 0.45 * 0.6
end

-- Body motion, as fractions of the Body's height (so a hero at twice a flea's size moves twice as far).
local BOB = 0.07 -- running: how high the body pops at each stride
local TWIST, ROLL = 0.12, 0.04 -- running: radians the body turns with the arms and rocks side to side
local BREATH_RATE = 2.2 -- idle: radians a second (about one breath in 3 seconds)
local BREATH_RISE, BREATH_SWELL = 0.02, 0.03 -- idle: rise, and how much the body's mesh swells, at a full breath

type Stick = { part: BasePart, rest: CFrame }
-- One limb: swings `swing` about the body's side (X) axis through `pivot`; its lower stick and extras also bend
-- about `hinge` through `elbow` (all in the body's space).
type Chain = { kind: string, upper: Stick?, lower: Stick?, extras: { Stick }, pivot: Vector3, elbow: Vector3, hinge: Vector3, phase: number }
-- base: where the Body stands before this script's bob and twist (BugView places a bug's each frame; a hero's
-- follows its root). rigid: a hero's other parts, placed with the Body (a bug's are welded to it and follow).
type Anim = {
	body: BasePart, chains: { Chain }, ranged: boolean, last: Vector3, speed: number, step: number, swingAt: number,
	face: BugFace.Face?, root: BasePart?, bodyRest: CFrame, rigid: { Stick }, mesh: SpecialMesh?, meshScale: Vector3,
	breath: number,
}

-- A stick's two ends along its longest axis, the one nearest `to` first.
local function ends(s: Stick, to: Vector3): (Vector3, Vector3)
	local z = s.part.Size
	local h = if z.X >= z.Y and z.X >= z.Z then Vector3.new(z.X / 2, 0, 0) elseif z.Y >= z.Z then Vector3.new(0, z.Y / 2, 0) else Vector3.new(0, 0, z.Z / 2)
	local e1, e2 = (s.rest * CFrame.new(h)).Position, (s.rest * CFrame.new(-h)).Position
	if (e1 - to).Magnitude <= (e2 - to).Magnitude then
		return e1, e2
	end
	return e2, e1
end

-- A rotation about an axis through a point.
local function turn(point: Vector3, rot: CFrame): CFrame
	return CFrame.new(point) * rot * CFrame.new(-point)
end
local anims: { [Model]: Anim } = {}

local function track(m: Instance)
	if not m:IsA("Model") or anims[m] then
		return
	end
	local body = m:WaitForChild("Body", 5) :: BasePart?
	if not body or not m.Parent then
		return
	end
	local mesh = body:FindFirstChildOfClass("SpecialMesh")
	local a: Anim = {
		body = body, chains = {}, ranged = RANGED[m.Name] == true, last = body.Position, speed = 0, step = 0, swingAt = -math.huge,
		bodyRest = CFrame.identity, rigid = {}, mesh = mesh, meshScale = if mesh then mesh.Scale else Vector3.one,
		breath = math.random() * 2 * math.pi, -- so a crowd doesn't breathe in step
	}
	local byKey: { [string]: Chain } = {}
	for _, part in m:GetDescendants() do
		local name = part.Name
		local kind = UPPER[name] or LOWER[name] or (if name == "Weapon" then "weapon" else nil)
		if part:IsA("BasePart") and part ~= body and kind then
			local rest = body.CFrame:ToObjectSpace(part.CFrame) -- where the server's weld holds it
			for _, w in part:GetChildren() do
				if w:IsA("JointInstance") or w:IsA("WeldConstraint") then
					w:Destroy() -- local only: from here this client places the part
				end
			end
			part.Anchored = true
			-- Each side's leg and arm is its own limb; there's one weapon arm.
			local key = if kind == "weapon" then kind else kind .. (if rest.X < 0 then "L" else "R")
			local c = byKey[key]
			if not c then
				c = { kind = kind, extras = {}, pivot = Vector3.zero, elbow = Vector3.zero, hinge = Vector3.xAxis, phase = 0 }
				byKey[key] = c
				table.insert(a.chains, c)
			end
			local s = { part = part, rest = rest }
			if UPPER[name] then
				c.upper = s
			elseif LOWER[name] then
				c.lower = s
			else
				table.insert(c.extras, s)
			end
		end
	end
	a.face = BugFace.new(m, body)
	if #a.chains == 0 and not a.face then
		return
	end
	-- A hero's parts are all welded to its root box (HeroBody.luau). Locally, the Body comes off it to bob, and every
	-- part still welded (not a limb or face part, which are freed above) is placed with the Body instead.
	local root = if m.Name == "HeroBody" and m.Parent then m.Parent:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
	if root then
		a.root, a.bodyRest = root, root.CFrame:ToObjectSpace(body.CFrame)
		local function unweld(p: BasePart)
			for _, w in p:GetChildren() do
				if w:IsA("JointInstance") or w:IsA("WeldConstraint") then
					w:Destroy() -- local only, like the limbs
				end
			end
			p.Anchored = true
		end
		for _, p in m:GetDescendants() do
			if p:IsA("BasePart") and p ~= body and (p:FindFirstChildWhichIsA("WeldConstraint") or p:FindFirstChildWhichIsA("JointInstance")) then
				table.insert(a.rigid, { part = p, rest = body.CFrame:ToObjectSpace(p.CFrame) })
				unweld(p)
			end
		end
		unweld(body)
	end
	for _, c in a.chains do
		local upper = c.upper or c.lower
		if upper then
			c.pivot = ends(upper, Vector3.zero) -- the hip or shoulder: the end nearest the body
		else -- weapon parts with no arm swing from the body's edge on their side
			local side = 0
			for _, s in c.extras do
				side += s.rest.X
			end
			c.pivot = Vector3.new(math.sign(side) * body.Size.X / 2, 0, 0)
		end
		if c.upper and c.lower then
			local elbow, hand = ends(c.lower, c.pivot)
			local hinge = (elbow - c.pivot):Cross(hand - elbow)
			c.elbow, c.hinge = elbow, if hinge.Magnitude > 1e-4 then hinge.Unit else Vector3.xAxis -- + about it folds the joint
		end
		local side = if upper then upper.rest.X else c.pivot.X
		-- Legs alternate left and right (with four legs, diagonal pairs step together); each arm swings with the
		-- opposite leg.
		c.phase = if c.kind == "leg" then (if (side > 0) == ((upper :: Stick).rest.Z > 0) then 0 else math.pi)
			elseif side > 0 then 0
			else math.pi
	end
	-- Other heroes' swings get the sword sound here; your own plays at once from Hero.client's strike instead.
	-- Ranged heroes (Gun) shoot instead, so they get none.
	local otherHero = m.Name == "HeroBody" and m.Parent ~= Players.LocalPlayer.Character and not m:GetAttribute("Gun")
	body:GetAttributeChangedSignal("Attack"):Connect(function()
		a.swingAt = os.clock()
		if otherHero then
			local s = Instance.new("Sound")
			s.SoundId, s.Volume = SWING_SOUNDS[math.random(#SWING_SOUNDS)], 0.5
			s.RollOffMaxDistance = 150
			s.Parent = body
			s:Play()
			game:GetService("Debris"):AddItem(s, 2)
		end
	end)
	anims[m] = a
end

local folder = workspace:WaitForChild("Bugs")
folder.ChildAdded:Connect(track)
folder.ChildRemoved:Connect(function(m)
	anims[m :: Model] = nil
end)
for _, m in folder:GetChildren() do
	task.spawn(track, m)
end

-- Heroes are bugs too: each character wears its hero model as a child named HeroBody (src/server/HeroBody.luau), and
-- Proving Grounds swaps it for a new one when you try another hero.
local function trackHero(char: Model)
	char.ChildAdded:Connect(function(c)
		if c.Name == "HeroBody" then
			track(c)
		end
	end)
	local body = char:FindFirstChild("HeroBody")
	if body then
		task.spawn(track, body)
	end
end
local function trackPlayer(plr: Player)
	plr.CharacterAdded:Connect(trackHero)
	if plr.Character then
		task.spawn(trackHero, plr.Character)
	end
end
Players.PlayerAdded:Connect(trackPlayer)
for _, plr in Players:GetPlayers() do
	trackPlayer(plr)
end
-- AI heroes (src/server/AiHeroes.luau) have no Player; the server tags their characters.
local function trackAi(c: Instance)
	if c:IsA("Model") and c:GetAttribute("AiHero") then
		trackHero(c)
	end
end
workspace.ChildAdded:Connect(trackAi)
for _, c in workspace:GetChildren() do
	trackAi(c)
end

RunService.PreRender:Connect(function(dt)
	local now = os.clock()
	local parts, cframes = {}, {}
	for m, a in anims do
		if not a.body.Parent then
			anims[m] = nil
			continue
		end
		local base = if a.root then a.root.CFrame * a.bodyRest else a.body.CFrame
		local pos = base.Position
		-- The server moves bugs in 10 Hz steps, so smooth the measured speed instead of reading it frame by frame.
		local flat = Vector3.new(pos.X - a.last.X, 0, pos.Z - a.last.Z)
		a.last = pos
		a.speed += (flat.Magnitude / math.max(dt, 1e-3) - a.speed) * math.min(1, dt * 6)
		local walk = math.clamp(a.speed / 6, 0, 1)
		a.step += dt * 14 * walk
		local t = now - a.swingAt
		-- The weapon arm eases out of its walking swing for the attack and back into it after.
		local fade = if t >= 0 and t <= HIT + RECOVER then math.clamp(math.min(t, HIT + RECOVER - t) / 0.1, 0, 1) else 0
		-- Running pops the body up as each leg passes under it (twice a stride) and twists it with the arms; standing,
		-- it breathes. Legs stay on the unmoved frame so the feet keep to the ground.
		local idle = 1 - walk
		local breath = math.sin(now * BREATH_RATE + a.breath) -- -1 out .. 1 in
		local h = a.body.Size.Y
		local lift = h * (BOB * walk * math.abs(math.cos(a.step)) + BREATH_RISE * idle * (breath + 1) / 2)
		local cf = base * CFrame.new(0, lift, 0) * CFrame.Angles(0, TWIST * walk * math.sin(a.step), ROLL * walk * math.sin(a.step))
		if a.mesh then
			a.mesh.Scale = a.meshScale * (1 + BREATH_SWELL * idle * (breath + 1) / 2)
		end
		table.insert(parts, a.body)
		table.insert(cframes, cf)
		for _, s in a.rigid do
			table.insert(parts, s.part)
			table.insert(cframes, cf * s.rest)
		end
		for _, c in a.chains do
			local cyc = a.step + c.phase
			local swing, bend
			if c.kind == "leg" then
				-- The knee stays a little bent while running and bends more on the forward swing, lifting the foot.
				swing = math.sin(cyc) * 0.6 * walk
				bend = walk * (0.25 + 0.9 * math.max(0, math.cos(cyc)))
			else
				-- Arms swing whole from the shoulder, opposite the legs, the elbow held nearly still; standing, they drift
				-- forward and out a little with each breath.
				swing = math.sin(cyc) * 0.9 * walk + 0.06 * idle * breath
				bend = walk * (0.1 + 0.12 * math.max(0, math.sin(cyc))) + 0.05 * idle * (breath + 1) / 2
				if c.kind == "weapon" then
					swing = swing * 0.5 * (1 - fade) + (if a.ranged then recoilAngle(t) else swingAngle(t))
					bend = bend * (1 - fade) + (if a.ranged then recoilBend(t) else swingBend(t))
				end
			end
			local upperCF = (if c.kind == "leg" then base else cf) * turn(c.pivot, CFrame.Angles(swing, 0, 0))
			local lowerCF = if c.upper and c.lower then upperCF * turn(c.elbow, CFrame.fromAxisAngle(c.hinge, bend)) else upperCF
			if c.upper then
				table.insert(parts, c.upper.part)
				table.insert(cframes, upperCF * c.upper.rest)
			end
			if c.lower then
				table.insert(parts, c.lower.part)
				table.insert(cframes, lowerCF * c.lower.rest)
			end
			for _, s in c.extras do
				table.insert(parts, s.part)
				table.insert(cframes, lowerCF * s.rest)
			end
		end
		if a.face then
			BugFace.pose(a.face, cf, now, dt, t >= 0 and t < 2, parts, cframes) -- scowls for 2s after each attack
		end
	end
	workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
end)
