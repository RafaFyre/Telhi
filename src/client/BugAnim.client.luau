-- Bug and hero animations, played on each client so they cost the server nothing.
-- Limbs are two sticks: an upper one (Leg, Arm, WeaponArm) that swings from the hip or shoulder, and a lower one
-- (Shin, Forearm, WeaponForearm) that also bends at the knee or elbow; Weapon parts ride on the weapon arm's lower
-- stick (its upper one if it has none), and a Shield part on the arm it sits beside. Walking swings legs and, opposite them, arms; knees lift the foot on the
-- forward swing. On each attack the weapon arm chops, straightening at the hit and folding on the follow-through, or
-- for ranged units (ranged = true in Config.Enemies) kicks up while the elbow folds back with the recoil. A model
-- with one straight stick per limb still works, without the bend. The FlagArm isn't animated: it holds the pole still.
-- Running, the whole body moves too: it pops up at each stride and twists a little with the arms, which swing whole
-- from the shoulder. Standing, it breathes: a slow rise and swell of the body, the arms drifting with it.
-- Bug models are this client's own (BugView draws the nearest bugs as full models in workspace.Bugs and moves their
-- Body); heroes are the server's. Here every animated part drops its weld (locally) and is placed each frame from the
-- Body plus its pose, so nothing the server replicates can undo the pose. The swing connects at
-- Config.AttackWindup, the same moment the server lands the hit.
-- Snails (a War Snail, or the Ant Captain's Snail group): walking, the soft body slithers side to side in a wave
-- from head to tail and the shell sways about its base, where it meets the body. A rider (the Ant Captain's Ant
-- group) sits on the shell, so it sways with it, and bounces a little instead of walking.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Heroes = require(ReplicatedStorage.Shared.Heroes)
local PoseSwing = require(ReplicatedStorage.Shared.PoseSwing)
local SWING_SOUNDS = Heroes.SWING_SOUNDS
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

-- Ranged heroes: a shot leaves the moment the server fires it, so at t = 0 the gun slams straight back (level,
-- along the hero's facing) by this fraction of the Body's height, and eases forward again over RECOVER.
local GUN_KICK = 0.3
local HEAVY_BOB = 0.06 -- a heavy gun's walking dip at each step, as a fraction of the Body's height
local function gunKick(t: number): number
	return if t < 0 or t > RECOVER then 0 else GUN_KICK * (1 - t / RECOVER)
end
assert(gunKick(0) == GUN_KICK and gunKick(RECOVER) == 0 and gunKick(-1) == 0)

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
local TWIST, ROLL = 0.024, 0.008 -- running: radians the body turns with the arms and rocks side to side (heroes: their sway)
local BREATH_RATE = 2.2 -- idle: radians a second (about one breath in 3 seconds)
local BREATH_RISE, BREATH_SWELL = 0.02, 0.03 -- idle: rise, and how much the body's mesh swells, at a full breath
local RIDE_BOB = 0.1 -- a rider's bounce on its snail, as BOB
local SLITHER, SLITHER_WAVE = 0.12, 1.5 -- snails: studs the body sways side to side; radians of wave per stud along it
local SHELL_ROLL, SHELL_PITCH = 0.04, 0.015 -- snails: radians the shell rocks side to side and back and forth
-- Heads that look around (hero.lookAround), standing: radians each turn goes to (+ his left, - his right, 0 front),
-- in order; an empty one is a glance of the eyes alone. TURN seconds a turn, HOLD seconds held.
local LOOKS = { { -0.6, 0 }, { 0.6, 0 }, { -0.6, 0.6, 0 }, {} }
local TURN, HOLD = 0.5, 0.9

type Stick = { part: BasePart, rest: CFrame }
-- One limb: swings `swing` about the body's side (X) axis through `pivot`; its lower stick and extras also bend
-- about `hinge` through `elbow` (all in the body's space).
type Chain = { kind: string, upper: Stick?, lower: Stick?, extras: { Stick }, riders: { Stick }, pivot: Vector3, elbow: Vector3, hinge: Vector3, phase: number, back: boolean? }
-- base: where the Body stands before this script's bob and twist (BugView places a bug's each frame; a hero's
-- follows its root). rigid: a hero's other parts, placed with the Body (a bug's are welded to it and follow).
type Anim = {
	body: BasePart, chains: { Chain }, ranged: boolean, gun: boolean?, heavyGun: boolean?, last: Vector3, speed: number, step: number, swingAt: number,
	face: BugFace.Face?, root: BasePart?, bodyRest: CFrame, rigid: { Stick }, mesh: SpecialMesh?, meshScale: Vector3,
	breath: number, twist: number, roll: number,
	voice: { attack: { string }?, idle: { string }? }?, nextIdle: number?, -- a hero's voice lines; when it next idles aloud
	-- A hero with keyframed attacks (hero.poses, PoseSwing): its timing, each posed part with its pose row, where
	-- it sat last frame and where it began this swing (Body space), and its Head's row (the face follows the Head).
	timing: PoseSwing.Timing?, posed: { Posed }, head: Posed?,
	-- A hero that walks chest first (hero.chest): those parts, the point they turn about (the Core, else the
	-- Body's centre), and world up and forward in the Body's space, the axes of the swing and the sway.
	chest: { lean: number, swing: number, sway: number, tempo: number, parts: { [Instance]: boolean }, pivot: Vector3, up: Vector3, fwd: Vector3 }?,
	snail: Snail?, snailFace: BugFace.Face?, look: Look?,
	slam: PoseSwing.Timing?, move: PoseSwing.Timing?, -- the hero's slam, and the keyframed move playing (nil: its swing)
	overhead: boolean?, -- its swing is the slow overhead blow of a hero without slam poses (Kingswrath)
	parked: boolean?, -- a rig BugView took out of workspace.Bugs to reuse: kept, not animated
}
type Posed = { part: BasePart, row: PoseSwing.Row, last: CFrame, from: CFrame }
-- A snail's parts (slime: its soft body; shell: the shell and what sits on it), the shell's base (Body space), world
-- up and forward in the Body's space, how far forward its eyes sit, and whether something rides it.
type Snail = { all: { [Instance]: boolean }, slime: { [Instance]: boolean }, shell: { [Instance]: boolean }, pivot: Vector3, up: Vector3, fwd: Vector3, eye: number, rider: boolean }
-- A head that looks around: its parts, the neck it turns about, world up (Body space); the turn now, and the
-- sequence it's in (LOOKS), at which step, turning from where to where since when; when the next one starts.
type Look = { parts: { [Instance]: boolean }, neck: Vector3, up: Vector3, yaw: number, seq: { number }?, i: number, from: number, to: number, at: number, nextAt: number }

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
	return rot + (point - rot * point) -- rot is a pure rotation: one product, not two
end

-- A snail's slither at `along` studs forward of its Body, `walk` of the full sway, `step` into the stride.
local function slither(along: number, step: number, walk: number): CFrame
	return CFrame.new(SLITHER * walk * math.sin(step - along * SLITHER_WAVE), 0, 0) -- Body space X is the snail's side
end

local smooth = PoseSwing.smooth
local anims: { [Model]: Anim } = {}

-- One of `ids`, heard from `part` (fading out past 150 studs), freed once it's done.
local function playAt(part: BasePart, ids: { string }, volume: number)
	local s = Instance.new("Sound")
	s.SoundId, s.Volume = ids[math.random(#ids)], volume
	s.RollOffMaxDistance = 150
	s.Parent = part
	s:Play()
	s.Ended:Once(function()
		s:Destroy()
	end)
end

local function track(m: Instance)
	if not m:IsA("Model") then
		return
	end
	local kept = anims[m]
	if kept then
		-- A reused rig (BugView): its limbs are already freed and measured, so pick up where it is now.
		if kept.parked then
			kept.parked, kept.last, kept.speed = nil, kept.body.Position, 0
		end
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
		twist = TWIST, roll = ROLL, posed = {},
	}
	local hero = Heroes.byId[m:GetAttribute("Hero")]
	if hero then
		a.twist, a.roll, a.timing, a.voice, a.slam = hero.sway.twist, hero.sway.roll, hero.poses, hero.voice, hero.slam
		a.gun = hero.gun ~= nil -- shots kick the gun straight back (gunKick), not up
		a.heavyGun = hero.heavyGun -- walking bobs the gun (HEAVY_BOB) instead of swinging it
	end
	-- A snail: the Ant Captain's Snail group, or a War Snail itself (its Shell group sits in the model). The shell
	-- sways about its lowest point, under its middle.
	local snailGroup = m:FindFirstChild("Snail") or (if m:FindFirstChild("Shell") then m else nil)
	if snailGroup then
		local up = body.CFrame:VectorToObjectSpace(Vector3.yAxis)
		local sn: Snail = { all = {}, slime = {}, shell = {}, pivot = Vector3.zero, up = up, fwd = up:Cross(Vector3.xAxis), eye = 0, rider = snailGroup ~= m }
		local shellModel = snailGroup:FindFirstChild("Shell")
		local low, sum, n, eyes, eyeAlong = math.huge, Vector3.zero, 0, 0, 0
		for _, p in snailGroup:GetDescendants() do
			if p:IsA("BasePart") and p ~= body then -- a War Snail's Body is its shell, and moves as the Body
				sn.all[p] = true
				if shellModel and p:IsDescendantOf(shellModel) then
					sn.shell[p] = true
					if p.Name ~= "Saddle" then
						local c, z = p.CFrame, p.Size / 2
						low = math.min(low, c.Y - math.abs(c.XVector.Y) * z.X - math.abs(c.YVector.Y) * z.Y - math.abs(c.ZVector.Y) * z.Z)
						sum, n = sum + p.Position, n + 1
					end
				else
					sn.slime[p] = true
				end
				if p.Name == "Eye" then
					eyes, eyeAlong = eyes + 1, eyeAlong + body.CFrame:PointToObjectSpace(p.Position):Dot(sn.fwd)
				end
			end
		end
		if n > 0 then
			local mid = sum / n
			sn.pivot = body.CFrame:PointToObjectSpace(Vector3.new(mid.X, low, mid.Z))
		end
		sn.eye = if eyes > 0 then eyeAlong / eyes else 0
		a.snail = sn
	end
	local snail = a.snail
	local function unweld(p: BasePart)
		for _, w in p:GetChildren() do
			if w:IsA("JointInstance") or w:IsA("WeldConstraint") then
				w:Destroy() -- local only: from here this client places the part
			end
		end
		p.Anchored = true
	end
	local byKey: { [string]: Chain } = {}
	local riderOf: { [Instance]: Chain } = {} -- upper sticks (and their riders), to the limb they belong to
	for _, part in m:GetDescendants() do
		if snail and snail.all[part] then
			continue -- placed with the snail below
		end
		local name = part.Name
		-- A part inside the Weapon (the Ant Captain's hammer head and grip) is carried with it, and so is any part
		-- grouped with Weapon parts (the Pillbug's Heavy MG and its Top Barrel).
		local up = part.Parent
		local inWeapon = up and (up.Name == "Weapon" and up:IsA("BasePart") or up ~= m and up:IsA("Model") and up:FindFirstChild("Weapon") ~= nil)
		local kind = UPPER[name] or LOWER[name]
			or (if name == "Weapon" or inWeapon then "weapon" elseif name == "Shield" then "arm" elseif name == "Foot" then "leg" else nil)
		if part:IsA("BasePart") and part ~= body and not kind and riderOf[part.Parent] then
			-- A part inside an upper stick (the Beetle's Bicep and Tricep) moves with it, as if welded to it.
			local c = riderOf[part.Parent]
			table.insert(c.riders, { part = part, rest = body.CFrame:ToObjectSpace(part.CFrame) })
			riderOf[part] = c
			unweld(part)
		elseif part:IsA("BasePart") and part ~= body and kind then
			local rest = body.CFrame:ToObjectSpace(part.CFrame) -- where the server's weld holds it
			unweld(part)
			-- Each side's leg and arm is its own limb; there's one weapon arm. A limb grouped in its own Model (the
			-- Beetle's RightFrontLeg, RightBackLeg...) is one limb, so a side can have more than one leg.
			local group = part.Parent ~= m and part.Parent:IsA("Model") and part.Parent or nil
			local key = if kind == "weapon" then kind elseif group then group:GetFullName() else kind .. (if rest.X < 0 then "L" else "R")
			local c = byKey[key]
			if not c then
				c = { kind = kind, extras = {}, riders = {}, pivot = Vector3.zero, elbow = Vector3.zero, hinge = Vector3.xAxis, phase = 0 }
				c.back = if group then group.Name:find("Back") ~= nil else nil
				byKey[key] = c
				table.insert(a.chains, c)
			end
			local s = { part = part, rest = rest }
			if UPPER[name] then
				c.upper = s
				riderOf[part] = c
			elseif LOWER[name] then
				c.lower = s
			else
				table.insert(c.extras, s)
			end
		end
	end
	if hero and hero.chest then
		local set = {}
		for _, n in hero.chest.parts do
			for _, p in m:GetDescendants() do
				if p:IsA("BasePart") and p.Name == n then
					set[p] = true
				end
			end
		end
		local core = m:FindFirstChild("Core", true) :: BasePart?
		local up = body.CFrame:VectorToObjectSpace(Vector3.yAxis)
		a.chest = {
			lean = hero.chest.lean, swing = hero.chest.swing, sway = hero.chest.sway, tempo = hero.chest.tempo or 1, parts = set,
			pivot = if core then body.CFrame:PointToObjectSpace(core.Position) else Vector3.zero,
			up = up, fwd = up:Cross(Vector3.xAxis), -- the Body only leans about its side (X) axis
		}
	end
	-- A rider's snail has a face of its own.
	local rider = snail and snail.rider and snailGroup
	a.face = BugFace.new(m, body, if rider then rider else nil)
	if rider then
		a.snailFace = BugFace.new(rider, body)
	end
	if hero and hero.lookAround then
		local head = m:FindFirstChild("Head", true) :: BasePart?
		if head and head:IsA("BasePart") then
			local set = { [head] = true }
			for _, p in head:GetDescendants() do
				set[p] = true
			end
			local up = body.CFrame:VectorToObjectSpace(Vector3.yAxis)
			local neck = body.CFrame:PointToObjectSpace(head.Position) - up * head.Size.Y * 0.45
			a.look = { parts = set, neck = neck, up = up, yaw = 0, seq = nil, i = 0, from = 0, to = 0, at = 0, nextAt = os.clock() + 3 }
		end
	end
	if a.timing then
		-- Each part to its pose row: same name, nearest idle place (names repeat). The face's pupils and mouth stay
		-- BugFace's, moved with the Head below.
		local rows = PoseSwing.rows(a.timing, m:GetScale())
		local FACE = { Pupil = true, Mouth = true, MouthLine = true, TalkMouth = true }
		for _, p in m:GetDescendants() do
			if p:IsA("BasePart") and not FACE[p.Name] and not (snail and snail.all[p]) then
				local rest = body.CFrame:ToObjectSpace(p.CFrame)
				local best, d = nil, math.huge
				for _, r in rows do
					local dd = (r.idle.Position - rest.Position).Magnitude
					if r.name == p.Name and dd < d then
						best, d = r, dd
					end
				end
				if best then
					local e: Posed = { part = p, row = best, last = rest, from = rest }
					table.insert(a.posed, e)
					a.head = if p.Name == "Head" then e else a.head
				end
			end
		end
	end
	if #a.chains == 0 and not a.face and not snail then
		return
	end
	-- A hero's parts are all welded to its root box (HeroBody.luau). Locally, the Body comes off it to bob, and every
	-- part still welded (not a limb or face part, which are freed above) is placed with the Body instead.
	local root = if m.Name == "HeroBody" and m.Parent then m.Parent:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
	if root then
		a.root, a.bodyRest = root, root.CFrame:ToObjectSpace(body.CFrame)
		for _, p in m:GetDescendants() do
			if p:IsA("BasePart") and p ~= body and (p:FindFirstChildWhichIsA("WeldConstraint") or p:FindFirstChildWhichIsA("JointInstance")) then
				table.insert(a.rigid, { part = p, rest = body.CFrame:ToObjectSpace(p.CFrame) })
				unweld(p)
			end
		end
		unweld(body)
	elseif snail then
		-- A War Snail's shell is its Body, so the shell follows it; its soft body comes off to slither.
		for p in snail.slime do
			table.insert(a.rigid, { part = p :: BasePart, rest = body.CFrame:ToObjectSpace((p :: BasePart).CFrame) })
			unweld(p :: BasePart)
		end
	end
	for _, c in a.chains do
		local upper = c.upper or c.lower
		if c.upper and c.lower then
			-- The hip or shoulder: the upper stick's end away from the lower one. (Nearest the Body's centre picked the
			-- elbow on the Beetle, whose Body sits low.)
			local _, far = ends(c.upper, c.lower.rest.Position)
			c.pivot = far
		elseif upper then
			c.pivot = ends(upper, Vector3.zero) -- one stick: the end nearest the body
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
		-- opposite leg. A grouped leg is a back leg by its Model's name, as a leaning Body skews the Z of its space.
		local back = if c.back ~= nil then c.back else (upper :: Stick).rest.Z > 0
		c.phase = if c.kind == "leg" then (if (side > 0) == back then 0 else math.pi)
			elseif side > 0 then 0
			else math.pi
	end
	-- Other heroes' swings get the sword sound here; your own plays at once from Hero.client's strike instead.
	-- Ranged heroes (Gun) shoot instead, so they get none.
	local otherHero = m.Name == "HeroBody" and m.Parent ~= Players.LocalPlayer.Character and not m:GetAttribute("Gun")
	local function start(move: PoseSwing.Timing?)
		for _, e in a.posed do
			e.from = e.last -- a keyframed swing starts from wherever each part is, mid-return included
		end
		a.move = move
		a.swingAt = os.clock()
		a.nextIdle = nil -- fighting: the idle chatter waits until it stands still again
		if otherHero then
			playAt(body, SWING_SOUNDS, 0.5)
			if a.voice and a.voice.attack then
				playAt(body, a.voice.attack, 1)
			end
		end
	end
	body:GetAttributeChangedSignal("Attack"):Connect(function()
		a.overhead = nil
		start(nil)
	end)
	body:GetAttributeChangedSignal("Slam"):Connect(function()
		a.overhead = a.slam == nil
		start(a.slam)
	end)
	anims[m] = a
	m.Destroying:Once(function()
		anims[m] = nil
	end)
end

local folder = workspace:WaitForChild("Bugs")
folder.ChildAdded:Connect(track)
folder.ChildRemoved:Connect(function(m)
	local a = anims[m :: Model]
	if a then
		a.parked = true -- BugView keeps it to reuse; Destroying (above) drops it for good
	end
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

local parts, cframes = {}, {} -- reused each frame (cleared, not remade): less garbage
local index = {} -- part -> its entry, for the model being posed; reused too
RunService.PreRender:Connect(function(dt)
	local now = os.clock()
	local p0 = now -- PROF
	table.clear(parts)
	table.clear(cframes)
	-- Off-screen rigs aren't posed: the view cone's half-diagonal plus a margin (for shadows and the camera turning).
	local cam = workspace.CurrentCamera
	local eye, ahead = cam.CFrame.Position, cam.CFrame.LookVector
	local view = cam.ViewportSize
	local tanV = math.tan(math.rad(cam.FieldOfView) / 2)
	local cone = math.cos(math.min(math.atan(tanV * math.sqrt(1 + (view.X / math.max(view.Y, 1)) ^ 2)) + 0.35, math.pi))
	for m, a in anims do
		if not a.body.Parent then
			anims[m] = nil
			continue
		end
		if a.parked then
			continue
		end
		-- (A hero's Body is placed here, so its root says where it is. Yours is always posed: it drives the camera.)
		local to = (a.root or a.body).Position - eye
		local d = to.Magnitude
		local hidden = d > 12 and to:Dot(ahead) < cone * d
		if hidden and not a.root then
			a.last = a.body.Position -- so its speed doesn't jump when it comes back on screen
			continue
		end
		local base = if a.root then a.root.CFrame * a.bodyRest else a.body.CFrame
		local pos = base.Position
		-- The server moves bugs in 10 Hz steps, so smooth the measured speed instead of reading it frame by frame.
		local flat = Vector3.new(pos.X - a.last.X, 0, pos.Z - a.last.Z)
		a.last = pos
		a.speed += (flat.Magnitude / math.max(dt, 1e-3) - a.speed) * math.min(1, dt * 6)
		local walk = math.clamp(a.speed / 6, 0, 1)
		local snail = a.snail
		a.step += dt * 14 * walk * (if a.chest then a.chest.tempo elseif snail then 0.5 else 1) -- chest-first heroes, snails: their own pace
		local limbWalk = if snail then 0 else walk -- a rider sits still on its snail
		local t = (now - a.swingAt) * (if a.overhead then HIT / Config.OverheadWindup else 1)
		-- Standing still, a hero with idle lines says one every Heroes.idleDelay seconds; walking restarts the wait.
		if a.voice and a.voice.idle then
			if walk > 0.1 then
				a.nextIdle = nil
			elseif not a.nextIdle then
				a.nextIdle = now + Heroes.idleDelay(math.random())
			elseif now >= a.nextIdle then
				a.nextIdle = nil
				playAt(a.body, a.voice.idle, 0.8)
			end
		end
		if hidden and (a.root :: BasePart).Parent ~= Players.LocalPlayer.Character then
			continue -- another hero off screen: it still walks and talks above, only its pose is skipped
		end
		-- The weapon arm eases out of its walking swing for the attack and back into it after.
		local fade = if t >= 0 and t <= HIT + RECOVER then math.clamp(math.min(t, HIT + RECOVER - t) / 0.1, 0, 1) else 0
		-- Running pops the body up as each leg passes under it (twice a stride) and twists it with the arms; standing,
		-- it breathes. Legs stay on the unmoved frame so the feet keep to the ground.
		local idle = 1 - walk
		local breath = math.sin(now * BREATH_RATE + a.breath) -- -1 out .. 1 in
		local h = a.body.Size.Y
		local lift = h * ((if snail then RIDE_BOB else BOB) * walk * math.abs(math.cos(a.step)) + BREATH_RISE * idle * (breath + 1) / 2)
		-- A snail's shell sways about its base; whatever rides it (the Ant) sways with it, and bounces on top.
		local ride = base
		if snail then
			ride = base * turn(snail.pivot, CFrame.fromAxisAngle(snail.fwd, SHELL_ROLL * walk * math.sin(a.step)) * CFrame.Angles(SHELL_PITCH * walk * math.cos(a.step), 0, 0))
		end
		local cf = if snail and not snail.rider then ride -- a War Snail's Body is its shell
			else ride * CFrame.new(0, lift, 0) * CFrame.Angles(0, a.twist * walk * math.sin(a.step), a.roll * walk * math.sin(a.step))
		if a.mesh then
			a.mesh.Scale = a.meshScale * (1 + BREATH_SWELL * idle * (breath + 1) / 2)
		end
		local first = #parts + 1 -- this model's entries start here
		table.insert(parts, a.body)
		table.insert(cframes, cf)
		-- Chest first: the chest parts lean forward while walking and, all together in step with the legs, swing
		-- the shoulders back and forth and sway left and right, turning about the Core. The arms ride it (below).
		local chestCF = cf
		local chest = a.chest
		if chest then
			local s = math.sin(a.step)
			local rot = CFrame.fromAxisAngle(chest.up, chest.swing * walk * s) -- + brings the right shoulder forward
				* CFrame.fromAxisAngle(chest.fwd, chest.sway * walk * s)
				* CFrame.Angles(-chest.lean * walk, 0, 0) -- - about the side axis tips the top forward
			chestCF = cf * turn(chest.pivot, rot)
		end
		-- Looking around (standing, not fighting): runs through one of LOOKS now and then, the head turning about
		-- the neck; walking or fighting it eases back to the front.
		local look = a.look
		local headCF = cf
		if look then
			if walk > 0.1 or (t >= 0 and t < 1.5) then
				look.seq = nil
				look.yaw -= look.yaw * math.min(1, dt * 6)
				look.nextAt = now + 2 + math.random() * 3
			elseif look.seq then
				look.yaw = look.from + (look.to - look.from) * smooth((now - look.at) / TURN)
				if now - look.at >= TURN + HOLD then
					look.i += 1
					local to = look.seq[look.i]
					if to then
						look.from, look.to, look.at = look.yaw, to, now
					else
						look.seq, look.nextAt = nil, now + 3 + math.random() * 5
					end
				end
			elseif now >= look.nextAt then
				local pick = LOOKS[math.random(#LOOKS)]
				if #pick == 0 then -- a glance: the eyes alone, held to one side
					if a.face then
						a.face.lookTo = Vector2.new(if math.random() < 0.5 then -0.45 else 0.45, 0)
						a.face.lookAt = now + 1.5
					end
					look.nextAt = now + 3 + math.random() * 5
				else
					look.seq, look.i, look.from, look.to, look.at = pick, 1, look.yaw, pick[1], now
				end
			end
			headCF = cf * turn(look.neck, CFrame.fromAxisAngle(look.up, look.yaw))
		end
		for _, s in a.rigid do
			local p = s.part
			local at = if snail and snail.slime[p] then base * slither(s.rest.Position:Dot(snail.fwd), a.step, walk)
				elseif snail and snail.shell[p] then ride
				elseif look and look.parts[p] then headCF
				elseif chest and chest.parts[p] then chestCF
				else cf
			table.insert(parts, p)
			table.insert(cframes, at * s.rest)
		end
		for _, c in a.chains do
			local cyc = a.step + c.phase
			local swing, bend
			if c.kind == "leg" then
				-- The knee stays a little bent while running and bends more on the forward swing, lifting the foot.
				swing = math.sin(cyc) * 0.6 * limbWalk
				bend = limbWalk * (0.25 + 0.9 * math.max(0, math.cos(cyc)))
			else
				-- Arms swing whole from the shoulder, opposite the legs, the elbow held nearly still; standing, they drift
				-- forward and out a little with each breath. Every arm, weapon arm included, swings the same.
				swing = math.sin(cyc) * 0.45 * limbWalk + 0.03 * idle * breath
				bend = limbWalk * (0.1 + 0.12 * math.max(0, math.sin(cyc))) + 0.05 * idle * (breath + 1) / 2
				if c.kind == "weapon" and a.timing then
					-- Keyframed: the arm carries the branch on the back, folded; walking only rocks it a little.
					-- Its attack is the pose swing below.
					swing, bend = math.sin(cyc) * 0.1 * limbWalk, 0
				elseif c.kind == "weapon" and a.heavyGun then
					swing, bend = 0, 0 -- held level, walking or firing; it only bobs (below)
				elseif c.kind == "weapon" and a.gun then
					swing, bend = swing * (1 - fade), bend * (1 - fade) -- held level while firing; gunKick slides it back
				elseif c.kind == "weapon" then
					swing = swing * (1 - fade) + (if a.ranged then recoilAngle(t) else swingAngle(t))
					if a.overhead and swing > 0 then
						swing *= 3 -- raised right up over his head
					end
					bend = bend * (1 - fade) + (if a.ranged then recoilBend(t) else swingBend(t))
				end
			end
			-- Arms hang from the chest, so they ride its swing and sway; legs stay on the unmoved frame (a rider's, on
			-- the swaying shell).
			local upperCF = (if c.kind == "leg" then ride else chestCF) * turn(c.pivot, CFrame.Angles(swing, 0, 0))
			local lowerCF = if c.upper and c.lower then upperCF * turn(c.elbow, CFrame.fromAxisAngle(c.hinge, bend)) else upperCF
			if c.upper then
				table.insert(parts, c.upper.part)
				table.insert(cframes, upperCF * c.upper.rest)
			end
			for _, s in c.riders do
				table.insert(parts, s.part)
				table.insert(cframes, upperCF * s.rest)
			end
			if c.lower then
				table.insert(parts, c.lower.part)
				table.insert(cframes, lowerCF * c.lower.rest)
			end
			local gunCF = lowerCF
			if c.kind == "weapon" and a.gun then
				local look = cf.LookVector
				local back = Vector3.new(-look.X, 0, -look.Z)
				if back.Magnitude > 1e-3 then
					gunCF = lowerCF + back.Unit * gunKick(t) * a.body.Size.Y
				end
				if a.heavyGun then
					gunCF -= Vector3.yAxis * HEAVY_BOB * limbWalk * math.abs(math.sin(a.step)) * a.body.Size.Y -- dips as each foot lands
				end
			end
			for _, s in c.extras do
				table.insert(parts, s.part)
				table.insert(cframes, gunCF * s.rest)
			end
		end
		local faceCF = cf
		if a.timing then
			-- The keyframed swing (PoseSwing) takes over each posed part from its walk or idle animation, blending
			-- back out as it returns to idle. Every part remembers where it was, so a new swing starts from there.
			local timing = (a.move or a.timing) :: PoseSwing.Timing
			table.clear(index)
			for i = first, #parts do
				index[parts[i]] = i
			end
			local inv = cf:Inverse()
			for _, e in a.posed do
				local i = index[e.part]
				if i then
					local target, w = PoseSwing.at(e.row, t, timing, e.from)
					if w > 0 then
						cframes[i] = cframes[i]:Lerp(cf * target, w)
					end
					e.last = inv * cframes[i]
				end
			end
			if a.head then -- pupils and mouth follow the Head wherever the pose takes it
				faceCF = cf * a.head.last * a.head.row.idle:Inverse()
			end
		end
		if snail and not snail.rider then
			faceCF = base * slither(snail.eye, a.step, walk) -- a War Snail's eyes are on its soft body
		end
		if a.face then
			BugFace.pose(a.face, faceCF, now, dt, t >= 0 and t < 2, parts, cframes) -- scowls for 2s after each attack
		end
		if a.snailFace and snail then
			BugFace.pose(a.snailFace, base * slither(snail.eye, a.step, walk), now, dt, t >= 0 and t < 2, parts, cframes)
		end
	end
	workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	if _G.cprofAdd then _G.cprofAdd("BugAnim", os.clock() - p0) end -- PROF
end)
