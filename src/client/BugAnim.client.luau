-- Bug and hero animations, played on each client so they cost the server nothing.
-- Limbs are two sticks: an upper one (Leg, Arm, WeaponArm) that swings from the hip or shoulder, and a lower one
-- (Shin, Forearm, WeaponForearm) that also bends at the knee or elbow; Weapon parts ride on the weapon arm's lower
-- stick (its upper one if it has none), and a Shield part on the arm it sits beside. Walking swings legs and, opposite them, arms; knees lift the foot on the
-- forward swing. Creeps strike as heroes do: a weapon's own moves (Swings.luau), or its gun's kick. A model
-- with one straight stick per limb still works, without the bend. The FlagArm isn't animated: it holds the pole still.
-- A flag made of strips (the Ant Banner Bearer's) flaps (Flag.luau).
-- Running, the whole body moves too: it pops up at each stride and twists a little with the arms, which swing whole
-- from the shoulder. Standing, it breathes: a slow rise and swell of the body, the arms drifting with it.
-- Bug models are this client's own (BugView draws the nearest bugs as full models in workspace.Bugs and moves their
-- Body); heroes are the server's. Here every animated part drops its weld (locally) and is placed each frame from the
-- Body plus its pose, so nothing the server replicates can undo the pose. A hero's swing connects at its Swings
-- row's hit, a creep's at CREEP_HIT and its shot at Config.AttackWindup: the moments the server lands them.
-- Snails (a War Snail, or the Ant Captain's Snail group): walking, the soft body slithers side to side in a wave
-- from head to tail and the shell sways about its base, where it meets the body. A rider (the Ant Captain's Ant
-- group) sits on the shell, so it sways with it, and bounces a little instead of walking.
local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Heroes = require(ReplicatedStorage.Shared.Heroes)
local PoseSwing = require(ReplicatedStorage.Shared.PoseSwing)
local Walk = require(ReplicatedStorage.Shared.Walk)
local Mace = require(ReplicatedStorage.Shared.Mace)
local Swings = require(ReplicatedStorage.Shared.Swings)
local Executions = require(ReplicatedStorage.Shared.Executions)
local Gear = require(ReplicatedStorage.Shared.Gear)
local Units = require(ReplicatedStorage.Shared.Units)
local Moves = require(ReplicatedStorage.Shared.Moves)
local Clips = require(ReplicatedStorage.Shared.Clips)
local Web = require(ReplicatedStorage.Shared.Web)
local Dragonfly = require(ReplicatedStorage.Shared.Dragonfly)
local BugFace = require(script.Parent.BugFace)
local Flag = require(script.Parent.Flag)
local muzzleFlash = require(script.Parent.MuzzleFlash)
local Soundscape = require(script.Parent.Soundscape)
local Cape = require(script.Parent.Cape)
local BugView = require(script.Parent.BugView) -- also starts drawing the bugs this script animates

local UPPER = { Leg = "leg", Arm = "arm", WeaponArm = "weapon" }
local LOWER = { Shin = "leg", Forearm = "arm", WeaponForearm = "weapon" }
local RANGED = {}
for _, e in Config.Enemies do
	RANGED[e.name] = e.ranged == true
end
local HIT = Config.AttackWindup
local CREEP_HIT = 1 -- seconds into a creep's melee blow it lands (server/Bugs.luau), so there's time to parry it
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
-- along the hero's facing) and its muzzle up, as far as that gun does (Swings.kick), and eases back over RECOVER.
local HEAVY_BOB = 0.06 -- a heavy gun's walking dip at each step, as a fraction of the Body's height
local function gunKick(t: number): number
	return if t < 0 or t > RECOVER then 0 else 1 - t / RECOVER
end
assert(gunKick(0) == 1 and gunKick(RECOVER) == 0 and gunKick(-1) == 0)

-- A pump-action gun's Pump (tools/export-guns.py), t seconds after the shot: once the kick has settled it's racked back and forward again, before the next.
local RACK = { from = 0.3, time = 0.4, back = 0.16 } -- back: of the Pump's own length
local function racked(t: number): number
	local k = (t - RACK.from) / RACK.time
	return if k <= 0 or k >= 1 then 0 else math.sin(k * math.pi) * RACK.back
end
assert(racked(0) == 0 and math.abs(racked(0.5) - RACK.back) < 1e-9 and math.abs(racked(0.7)) < 1e-9 and racked(5) == 0)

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

-- How an arm strikes with the weapon it holds (Gear.holds' attack), t seconds into the blow: how far its upper stick swings
-- (+ forward) and its elbow folds. Both ease back by HIT + RECOVER. (Weapons drawn into a hero's model use swingAngle and
-- the rest above; the bare fists of a bug with a walk of its own, PUNCH.)
local function blow(t: number, back: number, hit: number): number -- to `back` on the windup, then `hit` at HIT
	if t < 0 or t > HIT + RECOVER then
		return 0
	elseif t < WINDUP then
		return back * t / WINDUP
	elseif t < HIT then
		return back + (hit - back) * (t - WINDUP) / (HIT - WINDUP)
	end
	return hit * (1 - (t - HIT) / RECOVER)
end
-- A bare-handed punch: how far forward of straight down the upper arm points, and how far the elbow is folded (radians),
-- drawn back and at the hit. (tools/walkrig.py reads them.)
local PUNCH = { back = { -0.5, 1.9 }, hit = { 1.4, 0.15 } }
local function punch(t: number, swung: number, bent: number): (number, number) -- off an arm that rests `swung` and `bent` already
	return blow(t, PUNCH.back[1] - swung, PUNCH.hit[1] - swung), blow(t, PUNCH.back[2] - bent, PUNCH.hit[2] - bent)
end
do
	local s, b = punch(HIT, 0.3, 0.2)
	assert(math.abs(s + 0.3 - PUNCH.hit[1]) < 1e-9 and math.abs(b + 0.2 - PUNCH.hit[2]) < 1e-9 and PUNCH.hit[1] > 0, "a punch lands out in front, wherever the arm rests")
end
local function heave(t: number, by: { back: { number }, hit: { number } }): (number, number) -- the body's part in it (a gait's punch, Walk.luau)
	return blow(t, by.back[1], by.hit[1]), blow(t, by.back[2], by.hit[2])
end
local ATTACKS: { [string]: (number) -> (number, number) } = {
	chop = function(t) -- up over the shoulder, then down in front
		return blow(t, 0.9, 0.6), blow(t, 0.7, -1.7)
	end,
	cleave = function(t) -- from back over the shoulder, all the way over and down in front, the arm straightening
		return blow(t, 0.3, 0.2), blow(t, 0.2, -2.95)
	end,
	jab = function(t) -- drawn back, then straight out: the elbow undoes the shoulder's turn, so the point stays level
		local a = blow(t, -0.5, 0.9)
		return a, -a
	end,
	kick = function(t)
		return recoilAngle(t) * 0.3, recoilBend(t) * 0.3
	end,
}
for name, h in Gear.holds do
	assert(not h.attack or ATTACKS[h.attack], "no such attack: " .. name)
end
assert(blow(HIT, 0.9, 0.6) == 0.6 and blow(0, 0.9, 0.6) == 0 and blow(HIT + RECOVER, 0.9, 0.6) == 0, "a blow lands at HIT")

-- Body motion, as fractions of the Body's height (so a hero at twice a flea's size moves twice as far).
local BOB = 0.07 -- running: how high the body pops at each stride
local TWIST, ROLL = 0.024, 0.008 -- running: radians the body turns with the arms and rocks side to side (heroes: their sway)
-- An officer thinking over the war room's map (RoomCreeps.luau's Thinks and Chin attributes): how far its head tips down to it, radians,
-- and how far and fast it nods; and which way its elbow points while its hand is on its chin.
local THINK = { down = 0.3, nod = 0.06, rate = 0.9, elbow = Vector3.new(0.5, -1, 0.1) }
local BREATH_RATE = 2.2 -- idle: radians a second (about one breath in 3 seconds)
local BREATH_RISE, BREATH_SWELL = 0.02, 0.03 -- idle: rise, and how much the body's mesh swells, at a full breath
-- Bugs with a walk of their own breathe deeper: rise and swell as above, and radians the chest heaves back and the arms
-- are pushed out from it.
local HEM = 0.4 -- studs his hips can sink before a robe's hem would touch the ground
local SKIRT = 0.4 -- how much of the chest's rise and lean a robe's skirt takes
local BUG_BREATH = { rise = 0.03, swell = 0.05, heave = 0.06, arms = 0.07 }
-- A bug in the air (its Body's Aloft, from BugView): how fast its wings beat (radians a second) and how far (radians), how far it
-- leans into its way at full speed, and how fast it opens and folds them.
local FLIGHT = { beat = 50, sweep = 0.6, lean = 0.45, open = 8 }
local RIDE_BOB = 0.1 -- a rider's bounce on its snail, as BOB
local SLITHER, SLITHER_WAVE = 0.12, 1.5 -- snails: studs the body sways side to side; radians of wave per stud along it
local SHELL_ROLL, SHELL_PITCH = 0.04, 0.015 -- snails: radians the shell rocks side to side and back and forth
-- A War Snail's blow, a headbutt with its tusks: how far it draws back and rams forward (studs, all of it; its head that much
-- further), how far its head tips up (radians) and its shell rocks back and then forward.
local BUTT = { back = 0.35, ram = 0.8, head = 0.45, tip = 0.22, rock = 0.05 }
local function smooth(k: number): number
	k = math.clamp(k, 0, 1)
	return k * k * (3 - 2 * k)
end
local function butt(t: number): number -- t seconds into it: -1 drawn back, 1 as it lands, at CREEP_HIT
	local drawn, off, stays, done = 0.6 * CREEP_HIT, 0.84 * CREEP_HIT, CREEP_HIT + 0.12, CREEP_HIT + 0.65
	if t <= 0 or t >= done then
		return 0
	elseif t < off then
		return -smooth(t / drawn)
	elseif t < CREEP_HIT then
		return -1 + 2 * ((t - off) / (CREEP_HIT - off)) ^ 2
	end
	return 1 - smooth((t - stays) / (done - stays))
end
assert(butt(CREEP_HIT) == 1 and butt(0.8 * CREEP_HIT) == -1 and butt(0) == 0 and butt(2) == 0, "a headbutt lands at CREEP_HIT")
-- Heads that look around, standing (hero.lookAround) or at a walk too (bugs with a walk of their own, BUG_LOOKS): where
-- each turn goes, in order, in radians: Y + his left, X + up, Z + cocked to his left, zero front. An empty one is a glance
-- of the eyes alone. turn seconds a turn (TURN), hold seconds held (HOLD). A bug's turns are times its gait's `look`.
type Looks = { to: { Vector3 }, turn: number?, hold: number? }
local FRONT = Vector3.zero
local LOOKS: { Looks } = {
	{ to = { Vector3.new(0, -0.6, 0), FRONT } }, { to = { Vector3.new(0, 0.6, 0), FRONT } },
	{ to = { Vector3.new(0, -0.6, 0), Vector3.new(0, 0.6, 0), FRONT } }, { to = {} },
}
local BUG_LOOKS: { Looks } = {
	{ to = { Vector3.new(0, -0.6, 0), FRONT } }, { to = { Vector3.new(0, 0.6, 0), FRONT } }, -- to one side
	{ to = { Vector3.new(-0.05, 0.6, 0), Vector3.new(0, -0.6, 0), FRONT } }, -- one, then the other
	{ to = { Vector3.new(0.22, -0.35, 0), FRONT } }, { to = { Vector3.new(-0.2, 0.3, 0), FRONT } }, -- up, and at the ground
	{ to = { Vector3.new(0, 0.15, 0.22), FRONT }, turn = 0.3 }, { to = { Vector3.new(0, -0.15, -0.22), FRONT }, turn = 0.3 }, -- cocked
	{ to = { Vector3.new(-0.18, 0, 0), Vector3.new(0.05, 0, 0), Vector3.new(-0.13, 0, 0), FRONT }, turn = 0.2, hold = 0 }, -- a nod
}
local TURN, HOLD = 0.5, 0.9

-- A keyed walk (Walk.luau; a hero's hero.walk, or a bug model's Walk value): radians his back leans back, how far his wings trail behind him (it
-- keeps their tips off the ground as his hips drop) and flutter with each step; his second pair of arms swings this much
-- as far as the first, this far behind it (of a cycle; a bug's keeps time with it); the scepter arm's swing, and how far forward it's held to clear
-- the ground; and the fastest he steps for (studs a second), so a leap doesn't spin his legs; and how far (radians of a cycle) his rocking (rock, Walk.luau) comes after a step.
local WALK = { lean = 0.035, trail = 0.2, flutter = 0.03, lowArms = 0.6, lowLag = 0.06, staff = 0.2, staffUp = 0.2, top = 24, rockLag = 0.6 }

-- A tail in links swings in a wave from his hips out: radians a link turns walking and standing, how far each trails the last, and standing's pace.
local TAIL = { walk = 0.1, idle = 0.075, lag = 0.6, rate = 1.6 }
local HAIR = 0.14 -- radians each link of long hair lifts, walking

local CHEW = { every = 1.1, rate = 7, apart = 0.5 } -- mandibles (gait.chew): radians a second from one bout of chewing to the next, and of the chewing; how far the two are out of step
local LEAP_DOWN = 0.35 -- radians a leaping bug looks down at where it will land
local WEB_BACK = 0.72 -- radians his open hand bends back from the web he shoots
local ARMED = { low = 0.5, air = 0.5 } -- an arm with a weapon keeps its hold in a keyed move (pose.arms), but is raised: radians a stud he's down, to clear the ground, and in the air
local MOVE_CUT = 0.15 -- seconds a keyed move (Moves.luau) takes to give way to the next one

local MACE_POLE = Vector3.new(0.6, -0.6, 0.5).Unit -- which way the elbow points through a mace swing: out, down and back

-- A keyed-walk hero's gaze (the user's, 2026-12-18): his head turns to the enemy he's fighting, the nearest within
-- `near` studs, those ahead of him first; standing with none near, he watches the battle: a bug or block within `far`,
-- mostly ones that are attacking, a few seconds each. yaw, up, down: how far his neck turns (radians); behind: past
-- this he doesn't look at it at all. His eyes get there first and cover what the neck can't.
local GAZE = { near = 35, far = 200, yaw = 1.2, up = 0.35, down = 0.28, behind = 1.8, rescan = 0.25 }
local DOWN = { pitch = -0.3, tilt = 0.15, eyes = -0.3 } -- a keyed move's look at the ground: radians his head tips down and to his left, and his eyes roll down
type Gaze = { yaw: number, pitch: number, bug: number?, block: number?, glance: number, fighting: boolean, nextAt: number, watchTill: number }

-- The turn (+ left) and tilt (+ up) that point a head looking down -Z at `to`, as seen from it.
local function aim(to: Vector3): (number, number)
	return math.atan2(-to.X, -to.Z), math.atan2(to.Y, math.sqrt(to.X ^ 2 + to.Z ^ 2))
end
do
	local yaw, pitch = aim(Vector3.new(-3, 2, -4))
	assert((CFrame.Angles(0, yaw, 0) * CFrame.Angles(pitch, 0, 0)).LookVector:Dot(Vector3.new(-3, 2, -4).Unit) > 0.9999, "aim points the head at it")
end

-- Picks what to look at, every GAZE.rescan seconds. `eye`: his head's place, facing the way he does.
local function pickGaze(g: Gaze, eye: CFrame, now: number, standing: boolean)
	local near, nearScore = nil, math.huge
	local bug, block, total = nil, nil, 0 -- the battle: one picked at random by weight, in one pass
	for id, v in BugView.bugs do
		local to = eye:PointToObjectSpace(v.at or BugView.position(v, now))
		local d = to.Magnitude
		if d < GAZE.far then
			local yaw = math.abs((aim(to)))
			if yaw < GAZE.behind then
				if not v.ally and d < GAZE.near then
					local score = d * (1 + yaw) * (if id == g.bug then 0.7 else 1) -- he sticks with the one he has
					if score < nearScore then
						near, nearScore = id, score
					end
				end
				local weight = if v.attackAt and now - v.attackAt < 2 then 8 else 1
				total += weight
				if math.random() * total < weight then
					bug = id
				end
			end
		end
	end
	g.nextAt = now + GAZE.rescan
	g.fighting = near ~= nil
	if near or not standing then -- on the move with no one near: eyes front
		g.bug, g.block, g.glance, g.watchTill = near, nil, 0, 0
		return
	end
	if now < g.watchTill and (not g.bug or BugView.bugs[g.bug]) and (not g.block or BugView.blocks[g.block]) then
		return -- still watching the last one
	end
	for id in BugView.gazeBlocks(eye.Position,GAZE.far,now) do
		local b=BugView.blocks[id]
		if (b.alive or 0) > 0 then
			local to = eye:PointToObjectSpace(BugView.blockFrame(b, now).Position)
			if to.Magnitude < GAZE.far and math.abs((aim(to))) < GAZE.behind then
				total += 8
				if math.random() * total < 8 then
					bug, block = nil, id
				end
			end
		end
	end
	g.bug, g.block, g.watchTill = bug, block, now + 1.5 + math.random() * 2.5
	g.glance = if bug or block then 0 else (math.random() * 2 - 1) * 0.7 -- nothing to watch: he just glances about
end

type Stick = { part: BasePart, rest: CFrame, size: Vector3?, straight: CFrame?, tall: number?, gathered: boolean? } -- tall: a robe's skirt's height, and whether it is folded up now
-- One limb: swings `swing` about the body's side (X) axis through `pivot`; its lower stick and extras also bend
-- about `hinge` through `elbow` (all in the body's space).
type Chain = { shotAt: number?, kind: string, upper: Stick?, lower: Stick?, extras: { Stick }, riders: { Stick }, pivot: Vector3, elbow: Vector3, hinge: Vector3, phase: number, back: boolean?,
	tip: Vector3?, -- its lower stick's far end
	fist: boolean?, -- a bare hand that punches (PUNCH)
	hold: Gear.Hold?, -- the weapon it was given (Gear.equip), each such arm a limb of its own
	support: boolean?, -- its hand is on the weapon in another's (hold.support)
	ready: { CFrame }?, -- and how its upper and lower sticks turn from there to strike, if they do (hold.ready)
	palm: Vector3?, -- the middle of its hand
	web: { hand: Stick, open: Stick, spinner: BasePart, shown: boolean }?, -- it shoots webs: its fist, the open hand that takes its place, and what they come out of
	wrist: boolean?, -- its hand turns at a wrist (a Joint of its own), so the arm must reach it
	point: Vector3?, -- which way the weapon in it points at rest (Body space), while it swings (Swings.luau)
	from: { CFrame }?, -- moving to a new weapon's hold: how its upper and lower sticks were turned before (Body space)
	muzzle: { part: BasePart, at: Vector3 }?, -- the tip of the gun in it (tipOf), once it has fired
	low: boolean?, pair: number?, ankle: Vector3?, heel: Vector3?, toe: Vector3?, -- a keyed walk's: a lower arm; how many pairs of arms are over it; where a foot turns, and its sole's ends
	swung: number, bent: number, -- a keyed walk's: how far forward the upper stick already is at rest, and its joint folded (0 for a hero with his own walk)
	thigh: CFrame?, shin: CFrame?, foot: CFrame?, -- and this frame's leg, in the Body's space
}
-- base: where the Body stands before this script's bob and twist (BugView places a bug's each frame; a hero's
-- follows its root). rigid: a hero's other parts, placed with the Body (a bug's are welded to it and follow).
type Anim = {
	body: BasePart, chains: { Chain }, ranged: boolean, gun: boolean?, heavyGun: boolean?, last: Vector3, speed: number, step: number, swingAt: number,
	face: BugFace.Face?, root: BasePart?, bodyRest: CFrame, downed: string?, downedAt: number?, rigid: { Stick }, mesh: SpecialMesh?, meshScale: Vector3,
	worn: { { part: BasePart, rest: CFrame, size: Vector3 } }, -- the armor on a Body that swells as it breathes: it swells too
	lungs: { { part: BasePart, size: Vector3 } }, -- a robed Body and its Robe: the chest fills as it breathes
	breath: number, twist: number, roll: number,
	voice: { attack: { string }?, idle: { string }? }?, nextIdle: number?, -- a hero's voice lines; when it next idles aloud
	-- A hero with keyframed attacks (hero.poses, PoseSwing): its timing, each posed part with its pose row, where
	-- it sat last frame and where it began this swing (Body space), and its Head's row (the face follows the Head).
	-- (timing is the slam's own if that's all it has: the Ant Captain, who swings by Swings.luau.) ease: this blow began mid-slam.
	timing: PoseSwing.Timing?, posed: { Posed }, head: Posed?, ease: boolean?,
	-- A hero that walks chest first (hero.chest): those parts, the point they turn about (the Core, else the
	-- Body's centre), and world up and forward in the Body's space, the axes of the swing and the sway.
	chest: { lean: number, swing: number, sway: number, tempo: number, parts: { [Instance]: boolean }, pivot: Vector3, up: Vector3, fwd: Vector3 }?,
	dragonfly: Dragonfly.Rig?, -- all of its motion is its own (Dragonfly.luau)
	tail: Chain?, -- its rear gun
	snail: Snail?, snailFace: BugFace.Face?, look: Look?,
	-- A keyed walk: studs a full cycle covers, how far his legs swing (1: as in Walk.luau), where his back leans from, his head's parts and the neck they turn about,
	-- and his wings' parts and the height and depth they hang from (Body space).
	-- tail: a hind part that stays with the legs as the rest leans and turns, and waist: the point that turns about (Stickbug 2's Tail and Waist; else its hips).
	-- skirt: a robe's parts under the belt, and what each swings with (see where it's filled); sway: how far (Walk.luau); thighs: radians each is forward of where it rests, now; heels: and each ankle of straight below its hip; bowed: how far back his leaning takes the hem.
	-- (hips, waist, ground and neck stand upright: `tilt` turns the Body's space, which leans with a bug's Body, to that). gaze: Mereum's only. run: the run it breaks into (Walk.gaits), if any; punch: its body's part in a bare-handed punch, if any; scale: the model's.
	walk: { chew: number?, jaws: { [Instance]: { at: Vector3, side: number } }, run: any, tuck: number?, rock: number?, tail: Instance?, waist: Vector3, punch: any, scale: number, stride: number, top: number, reach: number, lean: number, leg: { { number } }, arm: { { number } }, tilt: CFrame, hips: Vector3, ground: number, head: { [Instance]: boolean }, neck: Vector3?,
		wings: { [Instance]: boolean }, back: { number }?, wingRoot: Vector3, eye: Vector3, gaze: Gaze?, skirt: { [Instance]: number }, sway: number?, thighs: { left: number, right: number }, heels: { left: number, right: number }, bowed: number }?,
	slam: PoseSwing.Timing?, move: PoseSwing.Timing?, -- the hero's slam, and the keyframed move playing (nil: its swing)
	overhead: boolean?, -- its swing is the slow overhead blow of a hero without slam poses (Kingswrath)
	-- Keyed mace swings (hero.mace, Mace.luau): the one playing, the pose it's in (nil at rest), and the one it began from.
	-- Other weapons' swings (Swings.luau) play the same way: arms, the ones it swings; turn: -1 for a left one's, which is mirrored.
	-- hit: a creep's: when in the move it connects, which it draws out to CREEP_HIT.
	mace: { move: any, hit: number?, now: Mace.Pose?, from: any, parry: boolean?, kill: boolean?, arms: { [Chain]: boolean }?, turn: number?,
		combo: number?, hips: Vector3? }?, -- which move of its combo it is; what the torso of a hero without a keyed walk turns about
	kick: { back: number, flip: number }?, -- how its gun jumps
	guard: number, guards: Guard?, -- how far a hero is into blocking (0 to 1), and how he does it with what he holds (worked out as he first does)
	flies: boolean?, -- a hero who can fly (HeroFlight)
	pitch: number, -- how far up a hero's gun points (radians), easing to its Body's Aim attribute (OwnAim for your own)
	-- Keyed moves (Moves.luau) by name; the one playing since `at`, and the one it cut short, if any, fading out until `from`.
	moves: { [string]: Moves.Keys }?, playing: Playing?,
	striker: Chain?, strikes: number, flaps: { [Instance]: { root: Vector3, side: number, open: CFrame } }, open: number, -- of the arms that hold weapons, the one striking (they take turns), and blows so far
	flags: { Flag.Flag },
	clips: any, -- baked animations (Clips.luau), if its gait has any
	cloths: { any }, -- its cape and its long hair, if any (Cape.luau)
	owed: number?, -- a far hero's seconds since it was last posed
	crowdPhase: number?, crowdDt: number?,
	grip: Grip?, grips: { [string]: Grip }, heldAt: number, -- how a hero's arms hold its weapons now, since when, and each way it has held any (HeroBody's Held attribute)
	parked: boolean?, -- a rig BugView took out of workspace.Bugs to reuse: kept, not animated
	stand: CFrame?, stuck: { Weld }, -- on show in a menu: where its Body stands, and the parts no pose moves
}
-- How a hero's own arms hold what's in its hands: their pose, the weapon's parts and where those go, and what BugAnim plays.
type Grip = { chains: { Chain }, items: { [BasePart]: Instance }, timing: PoseSwing.Timing?, posed: { Posed }, head: Posed?, gun: boolean?, heavyGun: boolean?, mace: any, punch: any }
-- Blocking: each hand's pose (Mace's hand and dir, for a right hand), its elbow's way, and how its weapon points (or its shield faces) at rest.
-- lead: the limb that parries. grabs: this hand only helps hold the other's weapon. shield: the limb turns so it faces its way.
type Guard = { lead: Chain, hands: { [Chain]: { hand: Vector3, dir: Vector3?, bend: Vector3, point: Vector3?, grabs: boolean?, shield: boolean? } } }
type Playing = { keys: Moves.Keys, at: number, from: number, old: Playing?, shot: { [Chain]: boolean }? } -- shot: the arms whose webs are on their way
type Posed = { offset: number?, part: BasePart, row: PoseSwing.Row, last: CFrame, from: CFrame }
-- A snail's parts (slime: its soft body; shell: the shell and what sits on it), the shell's base (Body space), world
-- up and forward in the Body's space, how far forward its eyes sit, and whether something rides it.
type Snail = { all: { [Instance]: boolean }, slime: { [Instance]: boolean }, shell: { [Instance]: boolean }, pivot: Vector3, up: Vector3, fwd: Vector3, eye: number, rider: boolean }
-- A head that looks around: its parts, the neck it turns about (Body space), what stands the Body's space upright, and
-- how far it turns (nil: a hero's, standing only); the turn now, and the sequence it's in (LOOKS), at which step, turning
-- from where to where since when; when the next one starts.
type Look = { parts: { [Instance]: boolean }, neck: Vector3, tilt: CFrame, far: number?, turned: Vector3, seq: Looks?, i: number, from: Vector3, to: Vector3, at: number, nextAt: number }

-- A stick's two ends along its longest axis, the one nearest `to` first.
local function ends(s: Stick, to: Vector3): (Vector3, Vector3)
	return Gear.ends(s.part, s.rest, to)
end

-- A molded stick's joint and a point down it from there (its far end, if it has a Tip, or as far as its hand), if it has one.
local function jointed(s: Stick): (Vector3?, Vector3?)
	local at, down = Gear.joint(s.part, s.rest)
	local tip = s.part:FindFirstChild("Tip") :: Attachment?
	local hand = s.part:FindFirstChild("Hand")
	if at and down and not tip and hand and hand:IsA("BasePart") then
		-- (the sculpted rodents' arms are shorter than the stud down it is: a wrist turned there left the hand in the air)
		local wrist = hand:FindFirstChild("Joint") :: Attachment? -- (else it turns at its middle)
		return at, at + (down - at) * ((s.rest * s.part.CFrame:PointToObjectSpace(if wrist then hand.CFrame * wrist.Position else hand.Position)) - at):Dot(down - at)
	end
	return at, if at and tip then s.rest * tip.Position else down
end

-- The turn that takes direction a to c, and b as near d as it goes.
local function swap(a: Vector3, b: Vector3, c: Vector3, d: Vector3): CFrame
	local function frame(x: Vector3, y: Vector3): CFrame
		x = x.Unit
		return CFrame.fromMatrix(Vector3.zero, x, (y - x * x:Dot(y)).Unit)
	end
	return frame(c, d) * frame(a, b):Inverse()
end

-- The turn that stands a Body's space upright, `up` being up in it (it only leans about its side axis).
local function upright(up: Vector3): CFrame
	return CFrame.Angles(math.atan2(-up.Z, up.Y), 0, 0)
end

local function newLook(head: BasePart, body: BasePart, up: Vector3, far: number?): Look
	local set: { [Instance]: boolean } = { [head] = true }
	for _, p in head:GetDescendants() do
		set[p] = true
	end
	return {
		parts = set, neck = body.CFrame:PointToObjectSpace(head.Position) - up * head.Size.Y * 0.45, tilt = upright(up), far = far,
		turned = FRONT, seq = nil, i = 0, from = FRONT, to = FRONT, at = 0, nextAt = os.clock() + 1 + math.random() * 4,
	}
end

-- A rotation about an axis through a point.
local function turn(point: Vector3, rot: CFrame): CFrame
	return rot + (point - rot * point) -- rot is a pure rotation: one product, not two
end

local CLOTH = { ahead = 0.1, behind = 0.35 } -- radians a knee, or a heel, has inside the skirt before it pushes it along
-- How a part of a robe's skirt swings from the belt: with the leg under it (skirt, above), wherever that is.
local function swayOf(keyed: any, over: number): CFrame
	if not keyed.sway or over == 2 then
		return CFrame.identity
	end
	local right, left = keyed.thighs.right, keyed.thighs.left
	local heel = if over == 1 then keyed.heels.right elseif over == -1 then keyed.heels.left elseif over == 0 then 0 else math.min(keyed.heels.right, keyed.heels.left)
	local thigh = if over == 1 then right elseif over == -1 then left elseif over == 0 then math.max(right, left) else math.min(right, left)
	return turn(keyed.tilt:Inverse() * keyed.hips, CFrame.Angles(math.max(math.min(thigh * keyed.sway, heel + CLOTH.behind + keyed.bowed), thigh - CLOTH.ahead + keyed.bowed), 0, 0))
end

-- A snail's slither at `along` studs forward of its Body, `walk` of the full sway, `step` into the stride.
local function slither(along: number, step: number, walk: number): CFrame
	return CFrame.new(SLITHER * walk * math.sin(step - along * SLITHER_WAVE), 0, 0) -- Body space X is the snail's side
end

-- The turn that takes one direction to another.
local function along(from: Vector3, to: Vector3): CFrame
	return CFrame.fromRotationBetweenVectors(from.Unit, to.Unit)
end

-- A limb bent so its end (`tip`, at rest) goes to `to` from its pivot, its joint toward `pole`: how its upper and
-- lower sticks move, where the end got to (from the pivot) and the lower stick's turn. All in the Body's space.
local function bendTo(c: Chain, tip: Vector3, to: Vector3, pole: Vector3): (CFrame, CFrame, Vector3, CFrame)
	local elbow, hand = Mace.elbow(to, (c.elbow - c.pivot).Magnitude, (tip - c.elbow).Magnitude, pole)
	local fore = along(tip - c.elbow, hand - elbow)
	return CFrame.new(c.pivot) * along(c.elbow - c.pivot, elbow) * CFrame.new(-c.pivot),
		CFrame.new(c.pivot + elbow) * fore * CFrame.new(-c.elbow), hand, fore
end

local function mirror(p: Vector3, side: number): Vector3 -- Moves.luau's +X is outward
	return Vector3.new(p.X * side, p.Y, p.Z)
end

local GRIP = 0.25 -- seconds an arm takes to move from one weapon's hold to another's

-- Whether a part a limb carries is a weapon's, not the hand's own (a palm or finger sits inside the forearm).
local function isItem(c: Chain, p: BasePart): boolean
	return not (c.lower and p:IsDescendantOf(c.lower.part))
end

local BARREL = 0.22 -- how far above its middle a one-mesh gun's (Guns.luau) barrel is, of its height: all 68 are within 0.16 of it

-- The tip of the gun limb `c` holds, pointing about `look`: the front end of whichever of its parts reaches furthest that way.
local function tipOf(c: Chain, look: Vector3)
	local tip = c.muzzle
	if not tip then
		local best = -math.huge
		for _, e in c.extras do
			if isItem(c, e.part) then
				-- Along the part's own axis nearest to `look`: the arm may be mid-stride, and the tip is kept.
				local dir, half = e.part.CFrame:VectorToObjectSpace(look), e.part.Size / 2
				local x, y, z = math.abs(dir.X), math.abs(dir.Y), math.abs(dir.Z)
				local at = if z >= x and z >= y then Vector3.new(0, 0, half.Z * math.sign(dir.Z))
					elseif x >= y then Vector3.new(half.X * math.sign(dir.X), 0, 0)
					else Vector3.new(0, half.Y * math.sign(dir.Y), 0)
				if e.part.Name == "Weapon" and e.part:IsA("MeshPart") then
					at += Vector3.yAxis * BARREL * e.part.Size.Y
				end
				local along = (e.part.CFrame * at):Dot(look)
				if along > best then
					best, tip = along, { part = e.part, at = at }
				end
			end
		end
		c.muzzle = tip
	end
	return tip
end

-- Whether it fights with a gun now: a hero, or a bug with blades and guns both (the Spider Lord), as its Gun attribute says; else what it is.
local function shooting(a: Anim, m: Model): boolean
	local gun = m:GetAttribute("Gun")
	return if gun ~= nil then gun == true else a.ranged
end

-- The limb whose gun `a` (the model `m`) fires, if it's one: a fireball or a bomb is thrown.
local function gunLimb(a: Anim, m: Model): Chain?
	if not shooting(a, m) or m:GetAttribute("Weapon") == "Fireball" then
		return nil
	end
	local c = a.striker
	if not c then -- a gun it was drawn with, or it hasn't fired yet
		for _, o in a.chains do
			c = c or (if o.kind == "weapon" and (not o.hold or o.hold.ranged) then o else nil)
		end
	end
	return if c and c.hold ~= Gear.holds.carry then c else nil
end

-- The gun a melee bug has in another hand (Units.luau's sidearm): of two, the one that hasn't fired for longer.
local function sideGun(a: Anim): Chain?
	local gun: Chain?
	for _, c in if a.ranged then {} else a.chains do
		if c.hold and c.hold.ranged and (not gun or (c.shotAt or 0) < (gun.shotAt or 0)) then
			gun = c
		end
	end
	return gun
end

local function lookOf(a: Anim): Vector3 -- the way its gun points
	return ((a.root or a.body).CFrame * CFrame.Angles(a.pitch, 0, 0)).LookVector
end

-- How a rig track() has measured holds the weapon it was drawn with.
local function gripOf(a: Anim): Grip
	local grip: Grip = { chains = {}, items = {}, posed = a.posed, timing = a.timing, head = a.head, gun = a.gun, heavyGun = a.heavyGun, mace = a.mace, punch = a.walk and a.walk.punch }
	for _, c in a.chains do
		if c.kind ~= "leg" then
			table.insert(grip.chains, c)
			for _, s in c.extras do
				if isItem(c, s.part) and not s.part.Parent:IsA("BasePart") then -- (one inside another part goes along with it)
					grip.items[s.part] = s.part.Parent
				end
			end
		end
	end
	return grip
end

-- The pose `ref` (the same model, measured holding other weapons) has its arms in, for the arms in `own`: ref lends its
-- pose and its weapons, never its arms.
local function regrip(own: Grip, ref: Anim, m: Model): Grip
	local grip: Grip = { chains = {}, items = {}, posed = {}, punch = ref.walk and ref.walk.punch }
	for _, c in ref.chains do
		if c.kind == "leg" then
			continue
		end
		local extras, riders = {}, {}
		for _, s in c.extras do
			if isItem(c, s.part) then
				table.insert(extras, s)
				grip.items[s.part] = m
			end
		end
		if c.upper then
			-- The same arm hangs from the same shoulder however it's bent: the nearest (one that reaches over to a gun, "heft", moves its shoulder too).
			local arm: Chain?, near = nil, math.huge
			for _, o in own.chains do
				local off = if o.upper then (o.pivot - c.pivot).Magnitude else math.huge
				if off < near then
					arm, near = o, off
				end
			end
			assert(arm, m.Name .. " has no arm of its own for that weapon")
			local function follow(list: { Stick }, was: Stick, now: Stick, into: { Stick })
				local by = now.rest * was.rest:Inverse()
				for _, s in list do
					if into == riders or not isItem(arm, s.part) then
						table.insert(into, { part = s.part, rest = by * s.rest, straight = if s.straight then by * s.straight else nil })
					end
				end
			end
			follow(arm.riders, arm.upper, c.upper, riders)
			c.upper = { part = arm.upper.part, rest = c.upper.rest }
			if c.lower then
				follow(arm.extras, arm.lower, c.lower, extras)
				c.lower = { part = arm.lower.part, rest = c.lower.rest }
			end
		end
		-- A hand that turns at the wrist is closed on this weapon as ref's is, and as big; the open one that shoots webs lies as ref's does.
		local web = {}
		for _, s in if c.upper then extras else {} do
			for _, r in c.extras do
				if r.part.Name == s.part.Name and not isItem(c, r.part) and r.part:FindFirstChild("Joint") then
					s.rest, s.size = r.rest, r.part.Size
				end
			end
			web[s.part.Name] = s
		end
		if c.web then
			c.web = { hand = web.Hand, open = web["Web Hand"], spinner = web.Spinneret.part, shown = false }
		end
		c.extras, c.riders = extras, riders
		table.insert(grip.chains, c)
	end
	return grip
end

local smooth = PoseSwing.smooth
local anims: { [Model]: Anim } = {}
-- Where the tip of the gun in `m`'s hands is now, for FxView to draw its shots from. tail: its other gun, which kicks from now (FxView asks once a shot).
function BugView.muzzle(m: Model, tail: boolean?): Vector3?
	local a = anims[m]
	local c = a and (if tail then a.tail or sideGun(a) else gunLimb(a, m))
	if c and tail and not a.tail then
		c.shotAt = os.clock()
	end
	local tip = c and tipOf(c, lookOf(a))
	return if tip then tip.part.CFrame * tip.at else nil
end
local parked: { [Model]: Anim } = {}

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

-- The streak a hero's swing leaves: it covers what the swing hits (Swings.lands), as it connects.
local TRAIL = 0.07 -- seconds before and after that it takes
local function trail(root: BasePart, s: Swings.Swing, side: number, reach: number, down: boolean?) -- down: out to that side from the middle, once it's down
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Material, p.Color, p.Transparency = Enum.Material.Neon, Color3.fromRGB(255, 245, 200), 1
	p.Size = if s.lane then Vector3.new(root.Size.X + 2 * s.lane, 0.15, 0.6) else Vector3.new(0.6, 0.15, reach)
	p.Parent = workspace
	task.spawn(function()
		local from = os.clock() + s.hit - (if down then 0 else TRAIL)
		repeat
			local k = (os.clock() - from) / (2 * TRAIL)
			if k >= 0 then
				p.Transparency = 0.3 + 0.7 * k
				p.CFrame = root.CFrame * (if s.lane then CFrame.new(0, -1, -reach * math.min(k, 1))
					else CFrame.Angles(0, (if down then k / 2 else k - 0.5) * math.rad(s.arc :: number) * side, 0) * CFrame.new(0, -1, -reach / 2))
			end
			RunService.PreRender:Wait()
		until k >= 1 or not root.Parent
		p:Destroy()
	end)
end

-- Which way the weapon in limb `c` points from its hand at rest (Body space), if it holds one.
local function pointOf(c: Chain): Vector3?
	local sum, n = Vector3.zero, 0
	for _, e in c.extras do
		if isItem(c, e.part) then
			sum, n = sum + e.rest.Position, n + 1
		end
	end
	local out = if n > 0 then sum / n - c.tip :: Vector3 else Vector3.zero
	return if out.Magnitude > 0.05 then out.Unit else nil
end

-- The part of the weapon in `c` that reaches furthest from its hand along `point`, and how far.
local function farthest(c: Chain, point: Vector3): (Stick?, number)
	local item, far = nil :: Stick?, 0
	for _, e in c.extras do
		if isItem(c, e.part) then
			local dir, half = e.rest:VectorToObjectSpace(point), e.part.Size / 2
			local out = (e.rest.Position - c.tip :: Vector3):Dot(point) + math.abs(dir.X) * half.X + math.abs(dir.Y) * half.Y + math.abs(dir.Z) * half.Z
			if out > far then
				item, far = e, out
			end
		end
	end
	return item, far
end

-- How a hero blocks with what he holds (Swings.guards), if he has an arm on each side to do it with.
local function guardOf(a: Anim, m: Model): Guard?
	local top: { [number]: Chain } = {} -- the higher arm on each side
	local shield: Chain?, front = nil, nil :: Vector3?
	for _, c in a.chains do
		if c.kind ~= "leg" and c.upper and c.lower then
			local side = math.sign(c.pivot.X)
			if not top[side] or c.pivot.Y > top[side].pivot.Y then
				top[side] = c
			end
			if c.hold and c.hold.shield and not shield then
				shield, front = c, c.hold.aim * Vector3.new(side, 1, 1)
			end
			for _, e in c.extras do
				if e.part.Name == "Targe" and not shield then -- strapped on: it faces the way its first plate's thin side (Z) does
					shield, front = c, -e.rest.ZVector
				end
			end
		end
	end
	local right, left = top[1], top[-1]
	if not right or not left then
		return nil
	end
	local hero = Heroes.byId[m:GetAttribute("Hero")]
	local swing = Swings.list[m:GetAttribute("Weapon") or hero.arsenal.Melee]
	local up = a.bodyRest:Inverse().Rotation -- upright, in the space of a Body that leans
	local mid = (right.pivot + left.pivot) / 2
	local belly = a.body.Size / 2 * a.meshScale
	local head = m:FindFirstChild("Head", true)
	local face = if head and head:IsA("BasePart") then up:Inverse() * (a.body.CFrame:PointToObjectSpace(head.Position) - mid) else nil -- from between his shoulders
	local function hand(c: Chain, how, at: Vector3?, dir: Vector3?): any
		local side = math.sign(c.pivot.X)
		local long = (c.elbow - c.pivot).Magnitude + (c.tip - c.elbow).Magnitude
		local to = Vector3.zero
		for k = 0, 1, 0.1 do -- a short arm on a round body: as far across as leaves the hand in front of it, not inside
			local want = at
			if not want then
				local w = how.at * long
				want = mid + up * mirror(Vector3.new(w.X * (1 - k) + math.abs(c.pivot.X - mid.X) * 1.3 * k, if how.face and face then face.Y else w.Y, if how.face and face then math.min(w.Z, face.Z + w.Z * 0.25) else w.Z), side)
			end
			to = want - c.pivot
			if to.Magnitude > 0.98 * long then
				to = to.Unit * 0.98 * long
			end
			if at or ((c.pivot + to) / belly).Magnitude > 1.05 then
				break
			end
		end
		return { hand = mirror(to, side), dir = if dir or how.dir then mirror((dir or up * mirror(how.dir, side)).Unit, side) else nil, bend = mirror(up * mirror(how.bend, side), side), point = pointOf(c) }
	end
	if shield then
		local h = hand(shield, if shield.hold and shield.hold.shield then Swings.guards.raised.lead else Swings.guards.shield.lead)
		h.point, h.shield = front, true
		return { lead = shield, hands = { [shield] = h } }
	end
	local armed, other = pointOf(right) and right or left, pointOf(right) and left or right
	if swing and swing.arms or (pointOf(right) ~= nil) == (pointOf(left) ~= nil) then
		return { lead = right, hands = { [right] = hand(right, Swings.guards.cross.lead), [left] = hand(left, Swings.guards.cross.off) } }
	end
	local lead = hand(armed, Swings.guards.slant.lead)
	if a.mace and not a.mace.arms then
		lead.point = Vector3.yAxis -- (Mereum's scepter, as his sweeps have it)
	elseif a.gun then
		lead.point = up * -Vector3.zAxis -- held level (its middle can be behind his hand)
	end
	local side = math.sign(armed.pivot.X)
	local dir = mirror(lead.dir, side)
	local _, far = farthest(armed, lead.point)
	local off = hand(other, Swings.guards.slant.off, armed.pivot + mirror(lead.hand, side) + dir * math.min(0.6 * far, 0.7 * (other.elbow - other.pivot).Magnitude + 0.7 * (other.tip - other.elbow).Magnitude))
	off.grabs = true
	return { lead = armed, hands = { [armed] = lead, [other] = off } }
end

-- What a hero's next blow with `lead` starts from: the pose the last one had it in, or only that one's torso if it was the other arm's.
local function carry(last: any, lead: Chain): any
	if not last or not last.arms or not last.now then
		return nil
	end
	return if last.arms[lead] then last.now else { yaw = last.now.yaw, lean = last.now.lean, step = last.now.step }
end

local function hipsOf(a: Anim): Vector3
	local hips, legs = Vector3.zero, 0
	for _, c in a.chains do
		if c.kind == "leg" then
			hips, legs = hips + c.pivot, legs + 1
		end
	end
	return hips / math.max(1, legs)
end

-- The smear the weapon in `c` leaves behind its outer half, from `from` to `to` seconds from now.
local function smear(c: Chain, from: number, to: number)
	local point = c.point :: Vector3
	local item, far = farthest(c, point)
	if not item then
		return
	end
	local streak = Instance.new("Trail")
	local made: { Instance } = { streak }
	for i, k in { 1, 0.45 } do
		local at = Instance.new("Attachment")
		at.Position = item.rest:PointToObjectSpace(c.tip :: Vector3 + point * far * k)
		at.Parent = item.part
		streak[`Attachment{i - 1}`] = at
		table.insert(made, at)
	end
	streak.Enabled, streak.Lifetime, streak.LightEmission = false, 0.12, 0.6
	streak.Color, streak.Transparency = ColorSequence.new(Color3.fromRGB(255, 245, 200)), NumberSequence.new(0.35, 1)
	streak.Parent = item.part
	task.delay(from, function()
		streak.Enabled = true
		task.wait(to - from)
		streak.Enabled = false
		task.wait(streak.Lifetime)
		for _, p in made do
			p:Destroy()
		end
	end)
end

local function track(m: Instance)
	if not m:IsA("Model") then
		return
	end
	-- A hero's new body arrives piece by piece. Rigging half of it anchors parts still welded to the root (stuck in
	-- the air) or leaves limbs out, so wait for the count the server stamped on it (HeroBody.luau).
	local required = m:GetAttribute("Rig") or 0
	while required > 0 and #m:GetDescendants() < required do
		task.wait()
		if not m.Parent then
			return -- swapped again meanwhile
		end
	end
	local kept = anims[m] or parked[m]
	if kept then
		-- A reused rig (BugView): its limbs are already freed and measured, so pick up where it is now.
		if kept.parked then
			parked[m], anims[m] = nil, kept
			kept.parked, kept.last, kept.speed = nil, kept.body.Position, 0
			kept.crowdPhase, kept.crowdDt = nil, nil
		end
		return
	end
	local body = m:WaitForChild("Body", 5) :: BasePart?
	if not body or not m.Parent then
		return
	end
	local root = if m.Name == "HeroBody" and m.Parent then m.Parent:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
	local mesh = body:FindFirstChildOfClass("SpecialMesh")
	local a: Anim = {
		body = body, chains = {}, ranged = RANGED[m.Name] == true, last = body.Position, speed = 0, step = 0, swingAt = -math.huge,
		bodyRest = CFrame.identity, rigid = {}, worn = {}, lungs = {}, stuck = {}, mesh = mesh, meshScale = if mesh then mesh.Scale else Vector3.one,
		flags = {}, cloths = {},
		breath = math.random() * 2 * math.pi, -- so a crowd doesn't breathe in step
		twist = TWIST, roll = ROLL, posed = {}, grips = {}, heldAt = 0, strikes = 0, flaps = {}, open = 0, pitch = 0, guard = 0,
	}
	local hero = Heroes.byId[m:GetAttribute("Hero")]
	if hero then
		a.twist, a.roll, a.timing, a.voice, a.slam = hero.sway.twist, hero.sway.roll, hero.poses or hero.slam, hero.voice, hero.slam
		a.flies = hero.flight ~= nil or nil
		a.gun = hero.gun ~= nil -- shots kick the gun straight back (gunKick), not up
		a.mace = if hero.mace then { move = Mace.forehand } else nil
		a.moves = if hero.walk and hero.leap then { raise = Moves.raise, tap = Moves.tap, leap = Moves.leap(hero.leap) } else nil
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
	local walker = m:FindFirstChild("Walk")
	if walker and walker:IsA("StringValue") and walker.Value == "dragonfly" then
		a.face = BugFace.new(m, body, m:FindFirstChild("Riders"), true)
		local mount = Dragonfly.rig(m, body, m:GetScale(), function(p)
			local held = p:FindFirstChildWhichIsA("JointInstance") ~= nil
			if held then
				unweld(p)
			end
			return held
		end)
		a.dragonfly = mount
		for _, g in mount.guns do -- each main gun is a limb of his, which takes its turn to fire; the rear one fires by itself
			local gun: Chain = { kind = "weapon", extras = g.pieces, riders = {} } :: any
			local tip = tipOf(gun, body.CFrame:VectorToWorldSpace(g.at.LookVector))
			local function shot()
				g.shotAt = os.clock()
				if g.by then
					mount.riders[g.by].shotAt = g.shotAt
				end
			end
			if g.tail then
				a.tail = gun
				body:GetAttributeChangedSignal("Tail"):Connect(function() -- (FxView has its flash)
					g.aim, g.aimedAt = body:GetAttribute("TailAt"), os.clock()
					shot()
				end)
			else
				table.insert(a.chains, gun)
				local function aim()
					g.aim, g.aimedAt = body:GetAttribute("AimAt"), os.clock()
				end
				body:GetAttributeChangedSignal("AimAt"):Connect(aim)
				body:GetAttributeChangedSignal("Attack"):Connect(function()
					aim() -- (still there: the same place is no change)
					if a.chains[body:GetAttribute("Attack") % #a.chains + 1] == gun then
						a.striker = gun
						task.delay(HIT, function()
							shot()
							if m.Parent then
								local out = tip.part.CFrame * tip.at
								muzzleFlash(out, out - tip.part.Position, 0.8)
							end
						end)
					end
				end)
			end
		end
		local bombs = m:FindFirstChild("Bombs")
		if bombs then -- they go off the racks, and new ones are on by his next run
			body:GetAttributeChangedSignal("Attack"):Connect(function()
				task.delay(HIT, function()
					mount.riders[2].shotAt = os.clock() -- the flea throws his levers
				end)
				local all = bombs:GetChildren()
				for i, bomb in all do
					local turn = if i <= #all / 2 then i * 2 - 2 else i * 2 - #all - 1 -- (Bugs.fire: one from his right, one from his left)
					for on, after in { [1] = HIT + turn * 0.1, [0] = 2 } do
						task.delay(after, function()
							for _, p in bomb:GetChildren() do
								(p :: any).LocalTransparencyModifier = on
							end
						end)
					end
				end
			end)
		end
		local function benches() -- empty once he has set his troops down (Bugs.follow)
			for _, ant in mount.riders do
				if ant.bench then
					for _, piece in table.move(ant.legs, 1, #ant.legs, #ant.pieces + 1, table.clone(ant.pieces)) do
						piece.part.LocalTransparencyModifier = if (body:GetAttribute("Attack") or 0) > 0 then 1 else 0
					end
				end
			end
		end
		benches()
		body:GetAttributeChangedSignal("Attack"):Connect(benches)
		anims[m] = a
		m.Destroying:Once(function()
			parked[m] = nil
			anims[m] = nil
		end)
		return
	end
	local byKey: { [string]: Chain } = {}
	local riderOf: { [Instance]: Chain } = {} -- upper sticks (and their riders), to the limb they belong to
	local heldOf: { [Instance]: Chain } = {} -- the same for lower sticks (Mereum's hands and cuffs)
	local descendants = m:GetDescendants()
	for _, part in descendants do
		if snail and snail.all[part] then
			continue -- placed with the snail below
		end
		local name = part.Name
		-- A part inside the Weapon (the Ant Captain's hammer head and grip) is carried with it, and so is any part
		-- grouped with Weapon parts (the Pillbug's Heavy MG and its Top Barrel), unless that group is a whole bug (the Captain's Ant).
		local up = part.Parent
		local inWeapon = up and (up.Name == "Weapon" and up:IsA("BasePart") or up ~= m and up:IsA("Model") and up:FindFirstChild("Weapon") ~= nil and not up:FindFirstChild("Head"))
		local kind = UPPER[name] or LOWER[name]
			or (if name == "Weapon" or inWeapon then "weapon" elseif name == "Shield" then "arm" elseif name == "Foot" then "leg" else nil)
		if part:IsA("BasePart") and part ~= body and not kind and riderOf[part.Parent] then
			-- A part inside an upper stick (the Beetle's Bicep and Tricep) moves with it, as if welded to it.
			local c = riderOf[part.Parent]
			table.insert(c.riders, { part = part, rest = body.CFrame:ToObjectSpace(part.CFrame) })
			riderOf[part] = c
			unweld(part)
		elseif part:IsA("BasePart") and part ~= body and not kind and heldOf[part.Parent] then
			local c = heldOf[part.Parent]
			local rest = body.CFrame:ToObjectSpace(part.CFrame)
			local open = part:FindFirstChild("Straight") -- where it goes in an open, straight hand, which it runs with (tools/build-stickbug.py)
			table.insert(c.extras, { part = part, rest = rest, straight = if open and open:IsA("Attachment") then rest * open.CFrame else nil })
			heldOf[part] = c
			unweld(part)
		elseif part:IsA("BasePart") and part ~= body and kind then
			local rest = body.CFrame:ToObjectSpace(part.CFrame) -- where the server's weld holds it
			unweld(part)
			-- Each side's leg and arm is its own limb; there's one weapon arm. A limb grouped in its own Model (the
			-- Beetle's RightFrontLeg, RightBackLeg...) is one limb, so a side can have more than one leg.
			local group = part.Parent ~= m and part.Parent:IsA("Model") and part.Parent or nil
			local held = group and Gear.holds[group:GetAttribute("Hold")] -- an arm given a weapon (Gear.equip): a limb of its own
			local key = if kind == "weapon" and not held then kind elseif group then group:GetFullName() else kind .. (if rest.X < 0 then "L" else "R")
			local c = byKey[key]
			if not c then
				c = { kind = kind, extras = {}, riders = {}, pivot = Vector3.zero, elbow = Vector3.zero, hinge = Vector3.xAxis, phase = 0, swung = 0, bent = 0 }
				c.back = if group then group.Name:find("Back") ~= nil else nil
				c.low = group ~= nil and group.Name:find("LowerArm") ~= nil
				c.pair = if c.low then 2 elseif group and group.Name:find("MiddleArm") then 1 else 0
				c.hold, c.item = held, group and group:GetAttribute("Item")
				c.support = group ~= nil and group:GetAttribute("Support") == true
				byKey[key] = c
				table.insert(a.chains, c)
			end
			local s = { part = part, rest = rest }
			if UPPER[name] then
				c.upper = s
				riderOf[part] = c
			elseif LOWER[name] then
				c.lower = s
				heldOf[part] = c
			else
				table.insert(c.extras, s)
			end
		end
	end
	if hero and hero.chest then
		local set = {}
		local chestNames = {}
		for _, n in hero.chest.parts do chestNames[n] = true end
		for _, p in descendants do
			if p:IsA("BasePart") and chestNames[p.Name] then set[p] = true end
		end
		local core = m:FindFirstChild("Core", true) :: BasePart?
		local up = body.CFrame:VectorToObjectSpace(Vector3.yAxis)
		a.chest = {
			lean = hero.chest.lean, swing = hero.chest.swing, sway = hero.chest.sway, tempo = hero.chest.tempo or 1, parts = set,
			pivot = if core then body.CFrame:PointToObjectSpace(core.Position) else Vector3.zero,
			up = up, fwd = up:Cross(Vector3.xAxis), -- the Body only leans about its side (X) axis
		}
	end
	-- A keyed walk: a hero's own, or the one a bug's model names (Walk.gaits), whoever wears it.
	local named = m:FindFirstChild("Walk")
	local own = hero and hero.walk
	local gait = own or if named and named:IsA("StringValue") then Walk.gaits[named.Value] else nil
	-- A rider's snail has a face of its own.
	local rider = snail and snail.rider and snailGroup
	a.face = BugFace.new(m, body, if rider then rider else nil, gait ~= nil and not own or snail ~= nil and not rider)
	if rider then
		a.snailFace = BugFace.new(rider, body, nil, true)
	end
	if hero and hero.lookAround then
		local head = m:FindFirstChild("Head", true) :: BasePart?
		if head and head:IsA("BasePart") then
			a.look = newLook(head, body, body.CFrame:VectorToObjectSpace(Vector3.yAxis))
		end
	end
	if a.timing then
		-- Each part to its pose row: same name, nearest idle place (names repeat). The face's pupils and mouth stay
		-- BugFace's, moved with the Head below.
		local rows = PoseSwing.rows(a.timing, m:GetScale())
		local rowOf: { [Instance]: PoseSwing.Row } = {}
		local FACE = { Pupil = true, Mouth = true, MouthLine = true, TalkMouth = true }
		local byName: { [string]: { PoseSwing.Row } } = {}
		for _, row in rows do
			local group = byName[row.name]
			if not group then
				group = {}
				byName[row.name] = group
			end
			table.insert(group, row)
		end
		for _, p in m:GetDescendants() do
			if p:IsA("BasePart") and not FACE[p.Name] and not (snail and snail.all[p]) then
				local rest = body.CFrame:ToObjectSpace(p.CFrame)
				local best, d = nil, math.huge
				local candidates = byName[p.Name]
				if candidates then
					for _, r in candidates do
						local dd = (r.idle.Position - rest.Position).Magnitude
						if dd < d then best, d = r, dd end
					end
				end
				local shaft = p.Parent :: Instance
				if not best and shaft.Name == "Weapon" and rowOf[shaft] then -- part of a weapon it wasn't drawn with (Gear.redraw): goes along with the shaft
					local on = body.CFrame:ToObjectSpace((shaft :: BasePart).CFrame):ToObjectSpace(rest)
					best = {}
					for k, v in rowOf[shaft] do
						best[k] = if typeof(v) == "CFrame" then v * on else v
					end
				end
				if best then
					rowOf[p] = best
					local e: Posed = { part = p, row = best, last = rest, from = rest }
					table.insert(a.posed, e)
					a.head = if p.Name == "Head" then e else a.head
				end
			end
		end
	end
	local worn = m:FindFirstChild("BackBanner") -- a hero's back banner
	for _, flag in { Flag.new(m, body.CFrame) or false, worn and Flag.new(worn, body.CFrame) or false } do
		if not flag then
			continue
		end
		table.insert(a.flags, flag)
		for _, s in flag.strips do
			unweld(s.part)
		end
		for _, e in flag.marks do
			unweld(e.part)
		end
	end
	if #a.chains == 0 and not a.face and not snail then
		return
	end
	for _, p in if mesh then body:GetChildren() else {} do -- (before the hero's welded parts below, which don't swell)
		if p:IsA("BasePart") and (p.Name == "Armor" or Gear.armor[p.Name]) then
			table.insert(a.worn, { part = p, rest = body.CFrame:ToObjectSpace(p.CFrame), size = p.Size })
			unweld(p)
		end
	end
	-- A hero's parts are all welded to its root box (HeroBody.luau). Locally, the Body comes off it to bob, and every
	-- part still welded (not a limb or face part, which are freed above) is placed with the Body instead.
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
	for i, c in a.chains do -- a supporting arm goes last, once the weapon it reaches for is placed
		if c.support then
			table.insert(a.chains, table.remove(a.chains, i))
			break
		end
	end
	for _, c in a.chains do
		local upper = c.upper or c.lower
		if c.upper and c.lower then
			-- The hip or shoulder: the upper stick's end away from the lower one. (Nearest the Body's centre picked the
			-- elbow on the Beetle, whose Body sits low.)
			local _, far = ends(c.upper, c.lower.rest.Position)
			c.pivot = jointed(c.upper) or far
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
			local elbow, hand = jointed(c.lower)
			if not elbow then
				elbow, hand = ends(c.lower, c.pivot)
			end
			if (c.support or c.hold and c.hold.support) and jointed(c.lower) and not c.lower.part:FindFirstChild("Hand") then -- his fist, which may be further down than a stud
				hand = Gear.palm(c.lower.part, c.lower.rest)
			end
			c.tip = hand
			local hinge = (elbow - c.pivot):Cross(hand - elbow)
			c.elbow, c.hinge = elbow, if hinge.Magnitude > 1e-4 and not c.hold then hinge.Unit else Vector3.xAxis -- + about it folds the joint
		end
		local side = if upper then upper.rest.X else c.pivot.X
		local ready = c.hold and c.hold.ready
		if ready and c.tip then
			local out = Vector3.new(math.sign(side), 1, 1)
			c.ready = {
				CFrame.fromRotationBetweenVectors((c.elbow - c.pivot).Unit, (ready.upper * out).Unit),
				swap(c.tip - c.elbow, c.hold.aim * out, ready.fore * out, ready.aim * out),
			}
		end
		-- Legs alternate left and right (with four legs, diagonal pairs step together); each arm swings with the
		-- opposite leg. A grouped leg is a back leg by its Model's name, as a leaning Body skews the Z of its space.
		local back = if c.back ~= nil then c.back else (upper :: Stick).rest.Z > 0
		c.phase = if c.kind == "leg" then (if (side > 0) == back then 0 else math.pi)
			elseif side > 0 then 0
			else math.pi
	end
	-- Incomplete rigs still use the basic chain animation. A keyed gait
	-- needs a valid sole on every lower leg and at least one hip.
	local foot = nil
	if gait then
		for _, chain in a.chains do
			if chain.kind == "leg" and chain.lower then
				local sole = nil
				for _, extra in chain.extras do
					if extra.part.Name == "Foot" and extra.part:IsA("BasePart") then
						sole = extra.part
						break
					end
				end
				if not sole then
					foot = nil
					break
				end
				foot = foot or sole
			end
		end
	end
	local head = if gait then m:FindFirstChild("Head", true) else nil
	if gait and foot and (not head or head:IsA("BasePart")) then -- (the Stickbug has no Head: its face is on its Body)
		-- The knees and elbows fold straight back and forward, as in the walk it's read from. (Mereum's Body stands
		-- upright, so its axes are his own; a bug's may lean, about its side axis only.)
		-- (Its feet are flat on what it stands on, which may be a wall.)
		local up = body.CFrame:VectorToObjectSpace(foot.CFrame.YVector)
		local tilt = if own then CFrame.identity else upright(up)
		if not own then
			a.twist, a.roll = gait.twist, gait.roll
		end
		local hips, n, ground = Vector3.zero, 0, 0
		local bare = false -- it punches
		for _, c in a.chains do
			if not own and c.upper and c.lower then
				local u, l = tilt * (c.elbow - c.pivot), tilt * (c.tip - c.elbow)
				local fold = math.atan2(-l.Z, -l.Y) - math.atan2(-u.Z, -u.Y)
				c.swung, c.bent = math.atan2(-u.Z, -u.Y), if c.kind == "leg" then -fold else fold
			end
			if c.kind ~= "leg" then
				c.hinge = Vector3.xAxis
				c.phase -= (gait.ripple or 0) * 2 * math.pi * c.pair
				c.fist = not own and c.kind == "weapon" and not c.hold and c.upper ~= nil and c.lower ~= nil
				for _, s in c.extras do
					c.fist = c.fist and s.part.Name ~= "Weapon"
					c.palm = if s.part.Name == "Hand" then s.rest.Position else c.palm
					c.wrist = c.wrist or s.part.Name == "Hand" and s.part:FindFirstChild("Joint") ~= nil
				end
				bare = bare or c.fist == true
				local hand, open, spinner
				for _, s in c.extras do
					local name = s.part.Name
					hand, open, spinner = if name == "Hand" then s else hand, if name == "Web Hand" then s else open, if name == "Spinneret" then s.part else spinner
				end
				if hand and open and spinner then -- (Gear.equip may have turned the fist at the wrist)
					open.rest = hand.rest * (hand.part :: any).Joint.CFrame * (open.part :: any).Joint.CFrame:Inverse()
					c.web = { hand = hand, open = open, spinner = spinner, shown = false }
				end
			elseif c.kind == "leg" and c.lower then
				c.hinge = -Vector3.xAxis
				hips, n = hips + tilt * c.pivot, n + 1
				local ankle = c.tip
				if not own then
					c.phase = if c.pivot.X > 0 then math.pi else 0 -- the Beetle's two on a side step together: they'd cross
				end
				local sole, front, rear = math.huge, math.huge, -math.huge
				for _, s in c.extras do
					if s.part.Name == "Foot" then -- (not a knee or fur that rides the shin)
						local at, z = tilt * s.rest.Position, s.part.Size / 2
						sole, front, rear = math.min(sole, at.Y - z.Y), math.min(front, at.Z - z.Z), math.max(rear, at.Z + z.Z)
					end
				end
				ground = sole
				-- The feet are rounded, so they touch the ground a little short of their ends.
				local mid = if own then 0 else (tilt * ankle).Z * 0.2 -- short of them from the ankle; Mereum's is under his Body's middle
				c.ankle, c.toe, c.heel = ankle, tilt:Inverse() * Vector3.new(ankle.X, sole, front * 0.8 + mid), tilt:Inverse() * Vector3.new(ankle.X, sole, rear * 0.8 + mid)
			end
		end
		local headSet, wingSet = {}, {}
		if head then
			if not own then
				a.look = a.look or newLook(head, body, up, gait.look)
			end
			headSet[head] = true
			for _, p in head:GetDescendants() do
				headSet[p] = true
			end
		end
		for _, name in { "LeftWing", "RightWing" } do
			local wing = m:FindFirstChild(name)
			for _, p in if wing then wing:GetChildren() else {} do
				wingSet[p] = true
			end
			local blade = wing and wing:FindFirstChild("Wing")
			if not own and blade and blade:IsA("BasePart") then
				-- Hinged at the end by his shoulders, opened out to its side to fly.
				local rest = body.CFrame:ToObjectSpace(blade.CFrame)
				local side, back = math.sign(rest.X), math.sign(rest.Z)
				local root, tip = Gear.ends(blade, rest, Vector3.new(0, body.Size.Y, back * body.Size.Z) * 0.3)
				local flap = { root = root, side = side, open = CFrame.fromRotationBetweenVectors((tip - root).Unit, Vector3.new(side, 0.35, back * 0.35).Unit) }
				for _, p in (wing :: Instance):GetChildren() do
					a.flaps[p] = flap
				end
			end
		end
		if not root then
			-- A bug's head stays level and facing front, so it comes off the Body (its pupils and mouth already have).
			-- Wings come off it too: they swing back (gait.wings) and beat (FLIGHT).
			for _, set in { headSet, wingSet } do
				for p in set do
					if p:IsA("BasePart") and p:FindFirstChildWhichIsA("JointInstance") then
						table.insert(a.rigid, { part = p, rest = body.CFrame:ToObjectSpace(p.CFrame) })
						unweld(p)
					end
				end
			end
		end
		local tail, waist = m:FindFirstChild("Tail"), m:FindFirstChild("Waist")
		if not root and tail and tail:IsA("BasePart") then
			table.insert(a.rigid, { part = tail, rest = body.CFrame:ToObjectSpace(tail.CFrame) })
			unweld(tail)
		end
		local skirt = {} -- what hangs from a robe's belt: it goes with the hips, not the chest
		local robe = body:FindFirstChild("Robe")
		if robe and robe:IsA("BasePart") then
			a.lungs = { { part = body, size = body.Size }, { part = robe, size = robe.Size } }
			for _, name in { "Right Skirt", "Left Skirt", "Skirt Back", "Tabard", "Sash" } do
				local p = body:FindFirstChild(name)
				if p and p:IsA("BasePart") then
					skirt[p] = if name == "Right Skirt" then 1 elseif name == "Left Skirt" then -1 elseif name == "Tabard" then 0 elseif name == "Skirt Back" then 3 else 2 -- the leg it hangs over; the panel in front, whichever is forward; the one behind, whichever is back; the belt, none
					local hung = { part = p, rest = body.CFrame:ToObjectSpace(p.CFrame), tall = if skirt[p] ~= 2 then p.Size.Y else nil }
					local at = #a.rigid + 1
					for i, s in a.rigid do -- (a hero's came off its root above)
						at = if s.part == p then i else at
					end
					a.rigid[at] = hung
					unweld(p)
				end
			end
		end
		if gait.leap then
			a.moves = table.clone(Moves.webs)
			a.moves.bite = Moves.bite
			a.moves.leap = Moves.leap(hero and hero.leap or gait.leap, Moves.lord :: any)
		end
		-- What hangs in links: a tail (Axe Mouse's: Tail, Tail2, Tail3...), and long hair from the head (the Flea Blademaster's: Hair, Hair2...).
		local links: { [Instance]: { at: Vector3, i: number, hair: boolean } } = {}
		for _, name in { "Tail", "Hair" } do
			local link, count = m:FindFirstChild(name .. "2") and m:FindFirstChild(name), 1
			while link and link:IsA("BasePart") do
				links[link] = { at = body.CFrame:PointToObjectSpace((link :: any).Joint.WorldPosition), i = count, hair = name == "Hair" }
				if link ~= tail and not root then
					table.insert(a.rigid, { part = link, rest = body.CFrame:ToObjectSpace(link.CFrame) })
					unweld(link)
				end
				count += 1
				link = m:FindFirstChild(name .. count)
			end
		end
		local jaws: { [Instance]: { at: Vector3, side: number } } = {} -- each mandible and what hangs from it, and where it turns
		if gait.chew then
			for side, name in { [1] = "Right Mandible", [-1] = "Left Mandible" } do
				local jaw = m:FindFirstChild(name, true)
				local joint = jaw and jaw:FindFirstChild("Joint")
				if jaw and jaw:IsA("BasePart") then -- (one with no Joint, the Spider Lord's, turns near its thick end)
					local on = { at = body.CFrame:PointToObjectSpace(if joint and joint:IsA("Attachment") then joint.WorldPosition else jaw.CFrame * Vector3.new(0, jaw.Size.Y * 0.3, 0)), side = side }
					jaws[jaw] = on
					for _, p in jaw:GetDescendants() do
						jaws[p] = on
					end
				end
			end
		end
		a.walk = {
			chew = gait.chew, jaws = jaws, run = gait.run, tuck = gait.tuck, rock = gait.rock, tail = tail, links = links, skirt = skirt, sway = gait.sway, thighs = { left = 0, right = 0 }, heels = { left = 0, right = 0 }, bowed = 0, waist = if waist and waist:IsA("BasePart") then tilt * body.CFrame:PointToObjectSpace(waist.Position) else hips / n, punch = if bare and not a.ranged then gait.punch else nil, scale = if own then 1 else m:GetScale(),
			stride = gait.stride * (if own then 1 else m:GetScale()), top = gait.top or WALK.top, reach = gait.reach, lean = gait.lean or WALK.lean, leg = gait.leg or Walk.leg, arm = gait.arm or Walk.arm,
			tilt = tilt, hips = hips / n, ground = ground,
			head = headSet, neck = if head then tilt * body.CFrame:PointToObjectSpace(head.Position) - Vector3.yAxis * head.Size.Y * 0.45 else nil,
			wings = wingSet, back = gait.wings, wingRoot = if own or gait.wings then body.CFrame:PointToObjectSpace(m.LeftWing.WingRoot.Position) else Vector3.zero,
			eye = if head then body.CFrame:PointToObjectSpace(head.Position) else Vector3.zero,
			gaze = if own then { yaw = 0, pitch = 0, glance = 0, fighting = false, nextAt = 0, watchTill = 0 } else nil,
		}
		local hair = {}
		for p, link in links do
			if link.hair and p:IsA("MeshPart") then
				table.insert(hair, { part = p, rest = tilt * body.CFrame:ToObjectSpace(p.CFrame) })
			end
		end
		if #hair > 0 then
			table.insert(a.cloths, Cape.new(hair))
		end
		for _, p in descendants do
			if Cape.NAMES[p.Name] and p:IsA("MeshPart") then
				local wide = body.Size.X / 2 -- of him with his arms
				for _, c in a.chains do
					if c.kind ~= "leg" and c.upper then
						local z = c.upper.part.Size
						wide = math.max(wide, math.abs(c.upper.rest.Position.X) + math.min(z.X, z.Y, z.Z) / 2)
					end
				end
				table.insert(a.cloths, Cape.new({ { part = p, rest = tilt * body.CFrame:ToObjectSpace(p.CFrame) } }, wide, body.Size.Z / 2))
				break
			end
		end
	end
	a.clips = if gait and gait.clips then Clips.new(gait.clips) else nil
	-- Other heroes' swings and shots are heard from here; your own play at once from Hero.client's strike instead.
	local otherHero = m.Name == "HeroBody" and m.Parent ~= Players.LocalPlayer.Character
	local function start(move: PoseSwing.Timing?, parry: boolean?)
		for _, e in a.posed do
			e.from = e.last -- a keyframed swing starts from wherever each part is, mid-return included
		end
		a.ease = a.move ~= nil and os.clock() - a.swingAt < a.move.back
		a.move = move
		a.swingAt = os.clock()
		-- Whichever arm holds what it fights with now (a gun or a blade) strikes; with two, turn about.
		local shoots, arms = shooting(a, m), {}
		for _, c in a.chains do
			if c.hold and c.hold.attack and (c.hold.ranged == true) == shoots and (not c.item or c.item ~= m:GetAttribute("Resting")) then
				table.insert(arms, c)
			end
		end
		a.striker, a.strikes = arms[a.strikes % math.max(1, #arms) + 1], a.strikes + 1
		a.kick = if shoots then Swings.kick[m:GetAttribute("Weapon") or hero and hero.arsenal.Ranged or ""] else nil
		a.nextIdle = nil -- fighting: the idle chatter waits until it stands still again
		if otherHero and m:GetAttribute("Gun") and not parry then
			local w = Gear.stats[m:GetAttribute("Weapon")]
			Soundscape.play(w and w.gun and w.gun.sound or "rifle", body.Position)
		elseif otherHero then
			Soundscape.play("melee", body.Position)
			if a.voice and a.voice.attack then
				playAt(body, a.voice.attack, 1)
			end
		end
	end
	-- The arm that fights: the one striking, or the one that holds the weapon; and the top arm on its other side.
	local function fighting(): (Chain?, Chain?)
		local main, off = a.striker, nil :: Chain?
		for _, c in a.chains do
			main = main or (if c.kind == "weapon" and c.upper and c.lower then c else nil)
		end
		for _, c in if main then a.chains else {} do
			if c.kind ~= "leg" and c.tip and c.pivot.X * main.pivot.X < 0 and (not off or c.pivot.Y > off.pivot.Y) then
				off = c
			end
		end
		return main, off
	end
	-- The swing of what it has out (Swings.luau): which arms make it, and which of its moves.
	local function swing(count: number)
		local before
		a.mace, before = nil, a.mace
		if a.ranged and shooting(a, m) then
			return
		end
		local name = m:GetAttribute("Weapon") or hero and hero.arsenal.Melee
		if not name then -- a creep with what it was drawn with: bare hands, or the Ant Captain's hammer
			name = "Fists"
			for _, c in a.chains do
				name = if c.kind == "weapon" and pointOf(c) then "Hammer" else name
			end
		end
		local s = Swings.list[name]
		if not s or not s.moves or a.timing ~= nil and a.timing ~= a.slam then -- (keyframes: the pose swing has it)
			return
		end
		local main, off = fighting()
		if not main then
			return
		end
		local lead = if s.arms == "turn" and count % 2 == 0 and off then off else main
		local arms = { [lead] = true }
		if s.arms == "both" and off then
			arms[off] = true
		end
		for c in arms do
			c.point = pointOf(c)
		end
		local from = if s.arms ~= "turn" then carry(before, lead) else nil -- still in the last one: on with the combo
		local twoHanded = lead.hold and lead.hold.support
		local combo = if twoHanded then count elseif from then before.combo + 1 elseif s.moves[1].time <= Config.Hero.cooldown then count else 1 -- (quick moves always end first: they just take turns)
		local moves = if twoHanded then Swings.twoHanded else s.moves
		local move = moves[(combo - 1) % #moves + 1]
		local turn = if s.arms == "both" then 1 else math.sign(lead.pivot.X)
		if s == Swings.list.Fists and a.walk and a.walk.punch then
			turn = 1 -- a bug's own punch (PUNCH), always its right
		else
			a.mace = { move = move, hit = if a.root then nil else s.hit, from = from, arms = arms, turn = turn, combo = combo, hips = hipsOf(a) }
			for c in arms do
				if c.point then
					local lands = if a.root then s.hit else CREEP_HIT
					smear(c, lands - 0.05, lands + 0.07)
				end
			end
		end
		if s.reach > 0 and a.root then
			local owner = Players:GetPlayerFromCharacter(m.Parent)
			local reach = (s.reach + a.root.Size.Z / 2) * (owner and Heroes.mine(owner).reach or 1)
			trail(a.root, s, move.side * turn, reach, move.down)
			if s.arms == "both" or move.down then
				trail(a.root, s, -move.side * turn, reach, move.down)
			end
		end
	end
	body:GetAttributeChangedSignal("Attack"):Connect(function()
		a.overhead = nil
		start(nil)
		local c = gunLimb(a, m)
		if c then
			local function flash()
				local look = lookOf(a)
				local tip = if m.Parent then tipOf(c, look) else nil
				if tip then
					muzzleFlash(tip.part.CFrame * tip.at, look, math.clamp(tip.part.Size.Magnitude * 0.35, 0.4, 2))
				end
			end
			if a.root then flash() else task.delay(HIT, flash) end -- a hero's shot has left already; a bug's leaves at HIT
		end
		if a.mace and not a.mace.arms then
			a.mace.move, a.mace.from = Mace.sweep(body:GetAttribute("Attack")), a.mace.now
		else
			swing(body:GetAttribute("Attack"))
		end
	end)
	-- A blow he parried (server/Defense.luau): he beats it aside, as fast as any swing, and is back in his guard.
	body:GetAttributeChangedSignal("Parry"):Connect(function()
		a.guards = a.guards or guardOf(a, m)
		local by, last = a.guards, a.mace
		if not by then
			return
		end
		start(nil, true)
		if last and not last.arms then -- (Mereum's scepter sweeps)
			last.move, last.from = Mace.forehand, last.now
			return
		end
		local c = by.lead
		c.point = by.hands[c].point
		a.mace = { move = if by.hands[c].shield then Swings.bash else Swings.parry, from = carry(last, c), arms = { [c] = true }, turn = math.sign(c.pivot.X), combo = 0, hips = hipsOf(a), parry = true }
		if c.point and not by.hands[c].shield then
			smear(c, 0.05, 0.2)
		end
	end)
	-- An execution (Executions.luau): one long swing of what he holds.
	body:GetAttributeChangedSignal("Execute"):Connect(function()
		local ex, last = Executions.list[string.match(body:GetAttribute("Execute") or "", "%a+") or ""], a.mace
		start(nil, true)
		local main, off = fighting()
		if not ex or not main then
			return
		end
		local arms = { [main] = true }
		if ex.both and off then
			arms[off] = true
		end
		for c in arms do
			c.point = if ex.shots then a.bodyRest:Inverse().Rotation * -Vector3.zAxis -- held level (as in guardOf)
				elseif last and not last.arms then Vector3.yAxis -- (Mereum's scepter)
				else pointOf(c)
			for i, at in ex.beats do
				if c.point and not (ex.shots and i > 1) then
					smear(c, at - 0.06, at + 0.08)
				end
			end
		end
		local mine = { move = ex.move, from = carry(last, main), arms = arms, turn = if ex.both then 1 else math.sign(main.pivot.X), combo = 0, hips = hipsOf(a), kill = true }
		a.mace = mine
		for i, at in if ex.shots then ex.beats else {} do
			task.delay(at, function()
				local tip = if i > 1 and m.Parent and a.mace == mine then tipOf(main, lookOf(a)) else nil
				if tip then
					local out = tip.part.CFrame * tip.at
					muzzleFlash(out, out - tip.part.Position, 1.2)
				end
			end)
		end
		task.delay(ex.move.time, function()
			if a.mace == mine then
				a.mace = if last and not last.arms then last else nil
			end
		end)
	end)
	body:GetAttributeChangedSignal("Slam"):Connect(function()
		a.overhead = a.slam == nil
		if a.mace and a.mace.arms then
			a.mace = nil
		elseif a.mace then
			a.mace.move, a.mace.from = Mace.overhead, a.mace.now
		end
		start(a.slam)
	end)
	body:GetAttributeChangedSignal("Move"):Connect(function()
		local keys = a.moves and a.moves[string.match(body:GetAttribute("Move") or "", "%a+") or ""]
		if keys then
			local now, old = os.clock(), a.playing
			if old and Moves.at(old.keys, now - old.at) then
				old.old = nil
				a.playing = { keys = keys, at = now, from = now + MOVE_CUT, old = old }
			else
				a.playing = { keys = keys, at = now, from = now }
			end
			a.nextIdle = nil
		end
	end)
	anims[m] = a
	m.Destroying:Once(function()
		parked[m] = nil
		anims[m] = nil
	end)
	if not root and not (Units.byName[m.Name] and Units.byName[m.Name].swap) then
		return
	end
	-- What a hero holds decides how its body moves: its own arms go to the new weapon's hold and strike its way. Only the
	-- weapon itself is put away or taken in hand. Each hold is measured once, off a local model posed with that weapon.
	-- A bug with two weapons (Units.luau's swap) the same: its Held is the name of the unit it is with that one (BugView).
	a.grip = gripOf(a)
	a.grips[""] = a.grip -- as it was drawn
	if not root then
		a.grips[m.Name], a.grip.gun = a.grip, a.ranged
	end
	local function hold()
		local held = m:GetAttribute("Held") or ""
		local grip = a.grips[held]
		if not grip then
			local with: any = if root then table.clone(hero) else Units.byName[held]
			local kit = root and hero.kits and hero.kits[held]
			if root then
				with.weapons, with.holds = if kit then kit.weapons else HttpService:JSONDecode(held), if kit then kit.holds else hero.holds
			end
			local model = if root then Heroes.buildModel(with) else Units.build(with)
			if root then
				model.Name = "HeroBody"
				model:SetAttribute("Hero", hero.id)
				model:SetAttribute("Gun", hero.gun ~= nil)
			end
			model.Parent = Instance.new("Folder")
			track(model)
			grip = regrip(a.grips[""], anims[model], m)
			anims[model] = nil
			grip.gun = Gear.ranged(with.weapons)
			for p in grip.items do
				p.Parent = nil
				p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
				p.Anchored = p.Anchored or not root
			end
			model:Destroy()
			a.grips[held] = grip
		end
		if grip == a.grip then
			return
		end
		for p in a.grip.items do
			p.Parent = nil
		end
		for p, at in grip.items do
			p.Parent = at
		end
		local chains = table.clone(grip.chains)
		for _, c in grip.chains do
			for _, s in c.extras do
				s.part.Size = s.size or s.part.Size
			end
			if c.upper and c.lower then
				c.from = { body.CFrame:ToObjectSpace(c.upper.part.CFrame).Rotation, body.CFrame:ToObjectSpace(c.lower.part.CFrame).Rotation }
			end
		end
		for _, c in a.chains do
			if c.kind == "leg" then
				table.insert(chains, c)
			end
		end
		a.grip, a.chains, a.heldAt, a.guards = grip, chains, os.clock(), nil
		a.timing, a.posed, a.head, a.gun, a.heavyGun, a.mace = grip.timing, grip.posed, grip.head, grip.gun, grip.heavyGun, grip.mace
		if a.walk then
			a.walk.punch = grip.punch
		end
		if not root then
			a.ranged = grip.gun
			m:SetAttribute("Weapon", Units.byName[if held == "" then m.Name else held].weapons.right)
		end
		a.move, a.striker, a.overhead, a.swingAt = nil, nil, nil, -math.huge -- a blow begun with the last weapon ends
	end
	m:GetAttributeChangedSignal("Held"):Connect(hold)
	hold()
end

local folder = workspace:WaitForChild("Bugs")
-- Keep simulation bases separate from animated transforms. Never read a
-- previous frame's breathing or walking offset as motion on the next frame.
local bases: { [Model]: CFrame } = setmetatable({}, {__mode="k"}) :: any
function BugView.stageBase(model: Model, base: CFrame): boolean
	if not anims[model] then return false end
	bases[model]=base
	return true
end

folder.ChildAdded:Connect(track)
folder.ChildRemoved:Connect(function(m)
	bases[m :: Model]=nil
	local a = anims[m :: Model]
	if a then
		parked[m :: Model], anims[m :: Model] = a, nil
		a.parked = true -- BugView keeps it to reuse; Destroying (above) drops it for good
	end
end)
for _, m in folder:GetChildren() do
	task.spawn(track, m)
end

-- A model on show in a menu's ViewportFrame (tagged "BugShow"): it idles where it stands, turning slowly unless it's "Still".
local SHOW_TURN = 0.6 -- radians a second, as hero select's
local function show(m: Instance)
	local body = m:FindFirstChild("Body") :: BasePart
	for _, p in m:GetDescendants() do -- welded as BugView's rigs are, so track() frees the parts it poses
		if p:IsA("BasePart") and p ~= body then
			local w = Instance.new("Weld")
			w.Part0, w.Part1, w.C0 = body, p, body.CFrame:ToObjectSpace(p.CFrame)
			w.Parent = p
		end
	end
	local stand = body.CFrame
	track(m)
	local a = anims[m :: Model]
	if a then
		a.stand = stand
		a.list = m:FindFirstAncestorWhichIsA("ScrollingFrame") -- hero select's: most of its faces are scrolled out of sight
		for _, w in m:GetDescendants() do
			if w:IsA("Weld") then
				table.insert(a.stuck, w)
			end
		end
	end
end
CollectionService:GetInstanceAddedSignal("BugShow"):Connect(show)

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

-- Where a downed hero's body is off its root (HeroBody.hurt, Executions.fallen): it turns about its middle, and lies its own thickness off the ground.
local ROOT_Y = 3 -- HeroBody.ROOT_Y: the root's centre above the feet
local function fallen(m: Model, a: any, now: number): CFrame
	local hum = a.root.Parent and a.root.Parent:FindFirstChildOfClass("Humanoid")
	local state = hum and hum:GetAttribute("Downed")
	if not state then
		return CFrame.identity
	end
	if a.downed ~= state then
		a.downed, a.downedAt = state, now
	end
	local out, up, tip, low = Executions.fallen(state, now - a.downedAt)
	local tall = m:GetAttribute("Height") or 4
	local mid = tall / 2
	local y = mid + (math.min(mid, a.root.Size.Z / 2) - mid) * low + up * tall
	return CFrame.new(0, y - ROOT_Y, out * tall) * CFrame.Angles(tip, 0, 0) * CFrame.new(0, ROOT_Y - mid, 0)
end

local FAR, FAR_RATE = 150, 1 / 15 -- distant non-local heroes
local posePhase = 0
local parts, cframes = {}, {} -- reused each frame (cleared, not remade): less garbage
local index = {} -- part -> its entry, for the model being posed; reused too
RunService.PreRender:Connect(function(dt)
	posePhase = 1 - posePhase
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
		local dt = dt
		if a.list then
			local face, list = m.Parent :: GuiObject, a.list :: GuiObject
			local y = face.AbsolutePosition.Y - list.AbsolutePosition.Y
			if y >= list.AbsoluteSize.Y or y + face.AbsoluteSize.Y <= 0 then
				continue
			end
			if not a.owed and dt < 0.021 and m:GetAttribute("Still") then -- a small face, only breathing: every other frame
				a.owed = dt
				continue
			end
			dt += a.owed or 0
			a.owed = nil
		end
		-- (A hero's Body is placed here, so its root says where it is. Yours is always posed: it drives the camera.)
		local staged = bases[m]
		local position = if staged then staged.Position else (a.root or a.body).Position
		local to = position - eye
		local d = to.Magnitude
		local hidden = not a.stand and d > 12 and to:Dot(ahead) < cone * d
		if hidden and not a.root then
			a.crowdPhase, a.crowdDt = nil, nil
			if staged and a.body.CFrame~=staged then
				table.insert(parts,a.body)
				table.insert(cframes,staged)
			end
			a.last = position -- so its speed doesn't jump when it comes back on screen
			continue
		end
		-- Keep a rig together (including its body) between poses. Never
		-- defer a first pose, nearby fighter, attack, teleport or slow frame.
		if staged and not a.root and not a.stand then
			if a.crowdPhase == nil then
				a.crowdPhase = if a.breath < math.pi then 0 else 1
			elseif d > 16 and now-a.swingAt > CREEP_HIT+0.65 and dt < (if d > 60 then 0.034 else 0.021) -- (far off, 15 poses a second will do: as FAR_RATE)
				and a.crowdPhase ~= posePhase and not a.crowdDt and (position-a.last).Magnitude < 1 then
				a.crowdDt = dt
				continue
			end
			dt += a.crowdDt or 0
			a.crowdDt = nil
		end
		if a.root and d > FAR and a.root.Parent ~= Players.LocalPlayer.Character then
			dt += a.owed or 0
			if dt < (if hidden then 0.2 else FAR_RATE) then
				a.owed = dt
				continue
			end
			a.owed = nil
		end
		local base = if a.root then a.root.CFrame * fallen(m, a, now) * a.bodyRest
			elseif a.stand then CFrame.Angles(0, if m:GetAttribute("Still") then 0 else now * SHOW_TURN, 0) * a.stand.Rotation + a.stand.Position
			else staged or a.body.CFrame
		local pos = base.Position
		-- The server moves bugs in 10 Hz steps, so smooth the measured speed instead of reading it frame by frame.
		local up, flat = base.UpVector, pos - a.last
		flat -= up * flat:Dot(up) -- along what it stands on, which may be a wall
		a.last = pos
		a.speed += (flat.Magnitude / math.max(dt, 1e-3) - a.speed) * math.min(1, dt * 6)
		local walk = math.clamp(a.speed / 6, 0, 1)
		local snail = a.snail
		local keyed = a.walk
		local fast = keyed and keyed.run -- the run it breaks into, and how far it's into it
		local run = if fast then math.clamp((a.speed - fast.from) / (fast.to - fast.from), 0, 1) else 0
		a.step += if keyed and fast then dt * 2 * math.pi * math.min(a.speed, keyed.top + (fast.top - keyed.top) * run) / (keyed.stride + (fast.stride * keyed.scale - keyed.stride) * run)
			elseif keyed then dt * 2 * math.pi * math.min(a.speed, keyed.top) / keyed.stride
			else dt * 14 * walk * (if a.chest then a.chest.tempo elseif snail then 0.5 else 1) -- chest-first heroes, snails: their own pace
		local flier = a.flies and a.root and a.root.Parent and a.root.Parent:FindFirstChildOfClass("Humanoid")
		local aloft = a.body:GetAttribute("Aloft") == true or flier ~= nil and flier:GetAttribute("Flying") == true -- (a hero in flight doesn't run on air)
		a.open += ((if aloft then 1 else 0) - a.open) * math.min(1, dt * FLIGHT.open)
		if a.dragonfly then
			local from = #parts + 1
			local faceCF = Dragonfly.pose(a.dragonfly, a.body, base, now, dt, a.speed, aloft, parts, cframes)
			if a.face then
				BugFace.pose(a.face, faceCF, now, dt, false, parts, cframes)
			end
			if a.stand then -- (as below)
				for i = #parts, from, -1 do
					parts[i].CFrame = cframes[i]
					parts[i], cframes[i] = nil, nil
				end
			end
			continue
		end
		if aloft then
			walk, run = 0, 0 -- its legs hang
		end
		local limbWalk = if snail then 0 else walk -- a rider sits still on its snail
		local t = (now - a.swingAt) * (if a.overhead then HIT / Config.OverheadWindup else 1)
		if not a.root and not (a.ranged and shooting(a, m)) then
			local elapsed=now-a.swingAt
			t=if elapsed<CREEP_HIT then elapsed/CREEP_HIT*HIT else HIT+elapsed-CREEP_HIT
		end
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
		-- A keyed move (Moves.luau): its pose and how far he's in it. His legs stop walking for one that moves them.
		local pose, held = nil :: Moves.Pose?, 0
		local playing = a.playing
		if playing then
			local old = playing.old
			if old and now < playing.from then
				pose, held = Moves.at(old.keys, now - old.at)
				held *= (playing.from - now) / MOVE_CUT
			else
				pose, held = Moves.at(playing.keys, now - playing.at)
				if old then
					held *= math.min(1, (now - playing.from) / MOVE_CUT)
				end
				if not pose then
					a.playing = nil
				end
			end
			if pose and pose.legs then
				walk *= 1 - held
			end
		end
		local idle = 1 - walk
		local breath = math.sin(now * BREATH_RATE + a.breath) -- -1 out .. 1 in
		local deep = if keyed and not keyed.gaze then idle * (breath + 1) / 2 else 0 -- a bug's: 0 out .. 1 in
		local h = a.body.Size.Y
		local lift = h * ((if snail then RIDE_BOB else BOB) * walk * math.abs(math.cos(a.step)) + BREATH_RISE * idle * (breath + 1) / 2)
		-- A snail's shell sways about its base; whatever rides it (the Ant) sways with it, and bounces on top.
		local ram, nod = 0, CFrame.identity -- a War Snail's headbutt, and its head's part in it
		if snail and not snail.rider and not a.root then
			ram = butt(now - a.swingAt)
			if ram ~= 0 then
				local far = math.max(ram, 0)
				base *= CFrame.new(snail.fwd * (if ram > 0 then BUTT.ram else BUTT.back) * ram)
				nod = CFrame.new(snail.fwd * BUTT.head * ram) * turn(snail.pivot + snail.fwd * snail.eye * 0.55, CFrame.Angles(BUTT.tip * far, 0, 0))
			end
		end
		local ride = base
		if snail then
			ride = base * turn(snail.pivot, CFrame.fromAxisAngle(snail.fwd, SHELL_ROLL * walk * math.sin(a.step)) * CFrame.Angles(SHELL_PITCH * walk * math.cos(a.step) - BUTT.rock * ram, 0, 0))
		end
		local cf = if snail and not snail.rider then ride -- a War Snail's Body is its shell
			else ride * CFrame.new(0, lift, 0) * CFrame.Angles(0, a.twist * walk * math.sin(a.step), a.roll * walk * math.sin(a.step))
		local legs, headCF, wingCF = ride, cf, cf
		local gather = 0 -- studs a robe's skirt folds up, its hem kept off the ground
		local level = CFrame.identity -- a keyed move's directions, upright, to the leaning Body's space
		-- A mace swing: the torso's part of it here, the arm's with the limbs below.
		local mace, blow, cocked = a.mace, nil :: Mace.Pose?, 1
		local into = now - a.swingAt -- seconds into the move
		local free = 0 -- how far into it he is: his other hand lets go of the weapon
		local lunge = 0 -- how far his front thigh goes forward in it (+ the left one); walking legs just walk
		if mace then
			into = if mace.hit then Swings.drawn(mace.move, mace.hit, CREEP_HIT, into) else into
			if into >= 0 and into < mace.move.time then
				blow, cocked = Mace.at(mace.move, into), smooth(into / mace.move.cock)
				free = cocked * (1 - smooth((into - mace.move.back) / (mace.move.time - mace.move.back)))
				blow.yaw *= mace.turn or 1
				blow.step *= mace.turn or 1
				local from = mace.from
				if from then
					blow.yaw, blow.lean = from.yaw + (blow.yaw - from.yaw) * cocked, from.lean + (blow.lean - from.lean) * cocked
					blow.step = from.step + (blow.step - from.step) * cocked
				end
				lunge = if snail then 0 else blow.step * (1 - walk) * (1 - held)
				if not keyed then -- (a keyed walk's torso takes its part below)
					local drop = 0
					for _, c in a.chains do
						if c.kind == "leg" and c.upper and c.lower then
							local _, d = Mace.lunge(math.abs(lunge), (c.elbow - c.pivot).Magnitude, (c.tip - c.elbow).Magnitude)
							drop = math.max(drop, d)
						end
					end
					ride *= CFrame.new(0, -drop, 0)
					cf = ride * CFrame.new(0, lift, 0) * CFrame.Angles(0, a.twist * walk * math.sin(a.step), a.roll * walk * math.sin(a.step))
						* turn(mace.hips or Vector3.zero, CFrame.Angles(0, blow.yaw, 0) * CFrame.Angles(blow.lean, 0, 0))
					headCF, wingCF = cf, cf
				end
			else
				mace.now, mace.from = nil, nil
			end
		end
		if a.root and a.grip then
			local hum = (a.root :: BasePart).Parent and ((a.root :: BasePart).Parent :: Instance):FindFirstChildOfClass("Humanoid")
			local up = hum ~= nil and hum:GetAttribute("Guarding") == true and (blow ~= nil or t < 0 or t > HIT + RECOVER) -- (a shot, or a bug's own punch, drops it a moment)
			a.guard += ((if up then 1 else 0) - a.guard) * math.min(1, dt * 18)
			if a.guard < 0.01 then
				a.guard = 0
			elseif not a.guards then
				a.guards = guardOf(a, m)
			end
		end
		if keyed then
			-- The legs first: his hips ride at whatever height puts the lower foot on the ground. His back leans and his
			-- shoulders turn with the arms from there, his head staying level and facing front. He lists over the foot that
			-- carries him: all of him from the ground, and his back as much again from the hips.
			local sink = math.huge
			local legTo, reach = fast and fast.leg, keyed.reach + (1 - keyed.reach) * run
			for _, c in a.chains do
				if c.ankle then
					if walk == 0 and lunge == 0 then
						c.thigh, c.shin, c.foot = CFrame.identity, CFrame.identity, CFrame.identity
					else
						local p = (a.step + c.phase) / (2 * math.pi)
						local thigh, knee, foot = (Walk.mix(keyed.leg, legTo, 2, p, run) * reach - c.swung) * walk, (Walk.mix(keyed.leg, legTo, 3, p, run) - c.bent) * walk, Walk.mix(keyed.leg, legTo, 4, p, run) * walk
						if c.pivot.X * lunge < 0 then -- the front leg, its shin upright; the back one goes straight out behind
							thigh, knee = thigh + math.abs(lunge), knee + math.abs(lunge)
						else
							thigh -= Mace.lunge(math.abs(lunge), (c.elbow - c.pivot).Magnitude, (c.tip - c.elbow).Magnitude)
						end
						c.thigh = turn(c.pivot, CFrame.Angles(thigh, 0, 0))
						c.shin = c.thigh * turn(c.elbow, CFrame.Angles(-knee, 0, 0))
						c.foot = c.shin * turn(c.ankle, CFrame.Angles(foot - thigh + knee, 0, 0))
					end
					if pose and pose.legs then
						local side = math.sign(c.pivot.X)
						local to = if side > 0 then pose.legs.right else pose.legs.left
						local tilt = c.foot.Rotation:Lerp(CFrame.Angles(0, -side * to.toes, 0) * CFrame.Angles(to.point, 0, 0), held)
						local at
						c.thigh, c.shin, at = bendTo(c, c.ankle, (c.shin * c.ankle - c.pivot):Lerp(mirror(to.at, side) * keyed.scale, held),
							(c.thigh * c.elbow - c.pivot).Unit:Lerp(mirror(to.bend, side), held))
						c.foot = CFrame.new(c.pivot + at) * tilt * CFrame.new(-c.ankle)
					end
					if keyed.sway then
						local side = if c.pivot.X > 0 then "right" else "left"
						local d, e = keyed.tilt * (c.thigh * c.elbow - c.pivot), keyed.tilt * (c.shin * c.ankle - c.pivot)
						keyed.thighs[side], keyed.heels[side] = math.atan2(-d.Z, -d.Y) - c.swung, math.atan2(-e.Z, -e.Y)
					end
					sink = math.min(sink, (keyed.tilt * (c.foot * c.heel - c.heel)).Y,
						(keyed.tilt * (c.foot * c.toe - c.toe)).Y)
				end
			end
			if pose and pose.legs then
				sink *= 1 - held * (1 - pose.legs.ground) -- off the ground
			end
			local twist, tip, back = a.twist, a.roll, keyed.lean
			if fast and run > 0 then
				sink -= math.max(0, math.deg(Walk.at(fast.hop, 2, a.step / math.pi))) / 100 * keyed.scale * run * walk -- both feet off the ground
				twist, tip, back = twist + (fast.twist - twist) * run, tip + (fast.roll - tip) * run, back + (fast.lean - back) * run
			end
			gather = math.max(0, sink - HEM * keyed.scale)
			local list = CFrame.Angles(0, 0, tip * walk * math.sin(a.step)) -- + to his left, the left foot's turn
			legs = ride * keyed.tilt:Inverse() * CFrame.new(0, -sink, 0) * turn(Vector3.new(keyed.hips.X, keyed.ground, keyed.hips.Z), list)
			local yaw, lean = twist * walk * math.cos(a.step), back * walk + BUG_BREATH.heave * deep -- + brings the right shoulder forward
			if keyed.rock then
				lean -= (keyed.rock + (fast.rock - keyed.rock) * run) * walk * math.cos(a.step - WALK.rockLag)
			end
			if blow then
				yaw += blow.yaw * (1 - held)
				lean += blow.lean * (1 - held)
			end
			lean -= if a.root and a.gun then 0 else FLIGHT.lean * a.open * math.min(1, a.speed / 12) -- (a hero's gun stays on its aim)
			if keyed.punch and not a.overhead and not (mace and mace.arms) then
				local turned, leant = heave(t, keyed.punch)
				yaw, lean = yaw + turned, lean + leant
			end
			local roll = 0
			if pose then
				lean += pose.lean * held
				roll = pose.roll * held
			end
			cf = legs * CFrame.new(0, h * (if keyed.gaze then BREATH_RISE else BUG_BREATH.rise) * idle * (breath + 1) / 2, 0) * turn(keyed.waist, list * CFrame.Angles(0, 0, roll) * CFrame.Angles(lean, 0, 0) * CFrame.Angles(0, yaw, 0))
			keyed.bowed = -lean * SKIRT
			headCF = if keyed.neck then cf * turn(keyed.neck, CFrame.Angles(0, -yaw, 0) * CFrame.Angles(-lean, 0, 0) * CFrame.Angles(0, 0, -roll) * list:Inverse() * list:Inverse()) else cf
			legs, cf, headCF = legs * keyed.tilt, cf * keyed.tilt, headCF * keyed.tilt -- upright until here
			wingCF = cf
			if keyed.back then
				local back = keyed.back[1] + (keyed.back[2] - keyed.back[1]) * run
				wingCF *= turn(keyed.wingRoot, CFrame.Angles(-walk * (back + WALK.flutter * math.cos(2 * a.step)), 0, 0))
			end
		end
		if keyed and pose then
			level = (cf:Inverse() * legs).Rotation
		end
		if keyed and keyed.gaze then
			-- Then his gaze, from that level head.
			local g = keyed.gaze
			local eye = headCF * CFrame.new(keyed.eye)
			if now >= g.nextAt then
				pickGaze(g, eye, now, walk < 0.1)
			end
			local bug, block = g.bug and BugView.bugs[g.bug], g.block and BugView.blocks[g.block]
			local toYaw, toPitch = g.glance, 0
			if bug or block then
				toYaw, toPitch = aim(eye:PointToObjectSpace(if bug then BugView.position(bug, now) else BugView.blockFrame(block, now).Position))
				if math.abs(toYaw) > GAZE.behind then -- it went round behind him
					g.bug, g.block, g.watchTill, bug, block, toYaw, toPitch = nil, nil, 0, nil, nil, 0, 0
				end
			end
			local k = math.min(1, dt * (if g.fighting then 5 else 2.5)) -- how fast his head turns
			g.yaw += (math.clamp(toYaw, -GAZE.yaw, GAZE.yaw) - g.yaw) * k
			g.pitch += (math.clamp(toPitch, -GAZE.down, GAZE.up) - g.pitch) * k
			local down = if pose then pose.down * held else 0
			headCF *= turn(keyed.neck, CFrame.Angles(0, g.yaw * (1 - down), 0) * CFrame.Angles(g.pitch + (DOWN.pitch - g.pitch) * down, 0, 0) * CFrame.Angles(0, 0, DOWN.tilt * down))
			if a.face then
				a.face.watch = if bug or block then Vector2.new(toYaw - g.yaw, toPitch - g.pitch) else nil
				if down > 0 then
					a.face.watch = (a.face.watch or Vector2.zero):Lerp(Vector2.new(0, DOWN.eyes), down)
				end
			end
			wingCF = cf * turn(keyed.wingRoot, CFrame.Angles(-walk * (WALK.trail + WALK.flutter * math.cos(2 * a.step)) - (if pose then pose.wings * held else 0), 0, 0))
		end
		local swell = 1 + (if deep > 0 then BUG_BREATH.swell else BREATH_SWELL) * idle * (breath + 1) / 2
		if a.mesh then
			a.mesh.Scale = a.meshScale * swell
		end
		for _, l in a.lungs do
			local k = 1 + BUG_BREATH.swell * deep
			l.part.Size = Vector3.new(l.size.X * k, l.size.Y, l.size.Z * k)
		end
		local first = #parts + 1 -- this model's entries start here
		table.insert(parts, a.body)
		table.insert(cframes, cf)
		for _, w in a.worn do -- about the Body's middle, as its mesh does
			w.part.Size = w.size * swell
			table.insert(parts, w.part)
			table.insert(cframes, cf * (w.rest.Rotation + w.rest.Position * swell))
		end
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
		-- Looking around (not fighting; a hero standing, a bug walking too): runs through one of LOOKS now and then, the
		-- head turning about the neck, a bug's eyes getting there first; otherwise it eases back to the front.
		local look = a.look
		if look then
			local far, was = look.far or 1, look.at
			if (if look.far then run > 0.1 else walk > 0.1) or (t >= 0 and t < 1.5) then
				look.seq = nil
				look.turned -= look.turned * math.min(1, dt * 6)
				look.nextAt = now + 2 + math.random() * 3
			elseif look.seq then
				local turning = look.seq.turn or TURN
				look.turned = look.from:Lerp(look.to, smooth(math.min(1, (now - look.at) / turning)))
				if now - look.at >= turning + (look.seq.hold or HOLD) then
					look.i += 1
					local to = look.seq.to[look.i]
					if to then
						look.from, look.to, look.at = look.turned, to * far, now
					else
						look.seq, look.nextAt = nil, now + 3 + math.random() * 5
					end
				end
			elseif now >= look.nextAt then
				local looks = if look.far then BUG_LOOKS else LOOKS
				local pick = looks[math.random(#looks)]
				if #pick.to == 0 then -- a glance: the eyes alone, held to one side
					if a.face then
						a.face.lookTo = Vector2.new(if math.random() < 0.5 then -0.45 else 0.45, 0)
						a.face.lookAt = now + 1.5
					end
					look.nextAt = now + 3 + math.random() * 5
				else
					look.seq, look.i, look.from, look.to, look.at = pick, 1, look.turned, pick.to[1] * far, now
				end
			end
			if look.far and look.at ~= was and a.face then -- a new turn
				local way = look.to - look.from
				a.face.lookTo = Vector2.new(math.clamp(way.Y, -0.45, 0.45), math.clamp(way.X, -0.3, 0.3))
				a.face.lookAt = now + TURN
			end
			local r = look.turned
			local down = if m:GetAttribute("Thinks") then THINK.down + THINK.nod * math.sin(now * THINK.rate + a.breath) elseif pose and pose.arms then LEAP_DOWN * pose.down * held else 0
			headCF *= turn(look.neck, look.tilt:Inverse() * CFrame.Angles(0, r.Y, 0) * CFrame.Angles(r.X - down, 0, 0) * CFrame.Angles(0, 0, r.Z) * look.tilt)
		end
		local tailCF = legs
		for _, s in a.rigid do
			local p = s.part
			local link = keyed and keyed.links[p]
			if link then -- (they're in order, from his hips or his head out)
				if link.hair and link.i == 1 then
					tailCF = headCF
				end
				local wave = TAIL.walk * walk * math.sin(a.step + 1 - link.i * TAIL.lag) + TAIL.idle * idle * math.sin(now * TAIL.rate + a.breath - link.i * TAIL.lag)
				tailCF *= turn(link.at, CFrame.Angles(if link.hair then -HAIR * walk else 0, wave, 0)) -- (hair streams out behind)
			end
			local at = if link then tailCF
				elseif snail and snail.slime[p] then base * slither(s.rest.Position:Dot(snail.fwd), a.step, walk) * (if s.rest.Position:Dot(snail.fwd) > snail.eye * 0.7 then nod else CFrame.identity)
				elseif snail and snail.shell[p] then ride
				elseif keyed and keyed.jaws[p] then headCF * turn(keyed.jaws[p].at, CFrame.Angles(0, -keyed.jaws[p].side * keyed.chew
					* math.max(0, math.sin(now * CHEW.every + a.breath)) ^ 2 * (0.5 - 0.5 * math.cos(now * CHEW.rate + keyed.jaws[p].side * CHEW.apart)), 0))
				elseif look and look.parts[p] or keyed and keyed.head[p] then headCF
				elseif keyed and keyed.wings[p] then wingCF
				elseif keyed and p == keyed.tail then legs
				elseif keyed and keyed.skirt[p] then legs:Lerp(cf, SKIRT) * swayOf(keyed, keyed.skirt[p])
				elseif chest and chest.parts[p] then chestCF
				else cf
			local jaw = pose and pose.jaw and keyed and keyed.jaws[p]
			if jaw then -- his bite: wide open
				at *= turn(jaw.at, CFrame.Angles(0, -jaw.side * 0.6 * pose.jaw * held, 0))
			end
			if s.tall and (gather > 0 or s.gathered) then
				local up = math.clamp(at.UpVector:Dot(legs.UpVector), 0.2, 1) -- one swung out hangs less far down, but for its lower edge
				local fold = if gather > 0 then math.clamp(s.tall - (s.tall - gather - p.Size.Z / 2 * math.sqrt(1 - up * up)) / up, 0, s.tall * 0.6) else 0
				p.Size = Vector3.new(p.Size.X, s.tall - fold, p.Size.Z)
				at *= CFrame.new(0, fold / 2, 0)
				s.gathered = gather > 0
			end
			local flap = a.open > 0.01 and a.flaps[p]
			table.insert(parts, p)
			table.insert(cframes, if flap
				then (at * s.rest):Lerp(cf * turn(flap.root, CFrame.Angles(0, 0, flap.side * FLIGHT.sweep * math.sin(now * FLIGHT.beat + a.breath)) * flap.open) * s.rest, a.open)
				else at * s.rest)
		end
		for _, flag in a.flags do
			local first = #parts + 1
			local on = if a.root and snail and snail.rider then ride else cf -- a rider's flag stands on the snail
			Flag.pose(flag, on, now, a.breath, parts, cframes)
			if a.root and a.root.Parent == Players.LocalPlayer.Character then
				Flag.keepClear(flag, workspace.CurrentCamera, on, parts, cframes, first)
			end
		end
		if a.root then
			a.pitch += (math.clamp(a.body:GetAttribute("OwnAim") or a.body:GetAttribute("Aim") or 0, -1, 1) - a.pitch) * math.min(1, dt * 20)
		end
		local chin = m:GetAttribute("Chin") :: Vector3?
		local gripped: CFrame? = nil -- how far a weapon held in both hands has moved from where it rests
		for _, c in a.chains do
			local cyc = a.step + c.phase
			local swing, bend
			local swung = mace ~= nil and mace.arms ~= nil -- it strikes its weapon's way (Swings.luau), below
			local kicks = c.kind == "weapon" and a.gun and not c.hold and not swung -- a hero's gun, which slams straight back
			local apart = false -- its sidearm, which fires apart from its blows
			local wide = if c.low and not c.hold and fast and fast.lowOut then run * walk else 0 -- how far the lower arms are out at his sides
			local out = BUG_BREATH.arms * deep + (if fast and fast.lowOut then (if c.low then fast.lowOut else fast.upOut) * run * walk else 0) -- radians, any arm
			if c.kind == "leg" then
				-- The knee stays a little bent while running and bends more on the forward swing, lifting the foot.
				swing = math.sin(cyc) * 0.6 * limbWalk
				bend = limbWalk * (0.25 + 0.9 * math.max(0, math.cos(cyc)))
				if lunge ~= 0 and c.upper and c.lower then
					if c.pivot.X * lunge < 0 then
						swing, bend = swing + math.abs(lunge), bend + math.abs(lunge)
					else
						swing -= Mace.lunge(math.abs(lunge), (c.elbow - c.pivot).Magnitude, (c.tip - c.elbow).Magnitude)
					end
				end
			else
				-- Arms swing whole from the shoulder, opposite the legs, the elbow held nearly still; standing, they drift
				-- forward and out a little with each breath. Every arm, weapon arm included, swings the same.
				swing = math.sin(cyc) * 0.45 * limbWalk + 0.03 * idle * breath
				bend = limbWalk * (0.1 + 0.12 * math.max(0, math.sin(cyc))) + 0.05 * idle * (breath + 1) / 2
				if keyed then
					local p = cyc / (2 * math.pi) - (if c.low and keyed.gaze then WALK.lowLag else 0)
					local far = if not c.low then 1 elseif wide > 0 then WALK.lowArms + (fast.lowArms - WALK.lowArms) * run else WALK.lowArms
					swing = (Walk.mix(keyed.arm, fast and fast.arm, 2, p, run) * far - c.swung) * walk + 0.03 * idle * breath - BUG_BREATH.heave * deep -- (hanging still as the chest heaves)
					bend = (Walk.mix(keyed.arm, fast and fast.arm, 3, p, run) * far - c.bent) * walk + 0.05 * idle * (breath + 1) / 2
					if c.kind == "weapon" and mace and not swung then -- the scepter stays near upright, carried clear of the ground
						swing, bend = swing * WALK.staff + WALK.staffUp * walk, 0
					end
				end
				if c.hold then
					-- Held its weapon's way, which a walk only rocks; the striking arm eases out of that for the blow.
					local on = a.striker == c
					local stride = if keyed then Walk.mix(keyed.arm, fast and fast.arm, 2, cyc / (2 * math.pi), run) * walk else math.sin(cyc) * 0.45 * limbWalk
					swing = stride * c.hold.sway * (if on then 1 - fade else 1) + 0.03 * idle * breath - BUG_BREATH.heave * deep
					bend = 0.05 * idle * (breath + 1) / 2
					kicks = on and c.hold.ranged == true and c.hold ~= Gear.holds.carry -- (a bomb is let go with a flick)
					if on and not kicks and not swung then
						local s, b = ATTACKS[c.hold.attack :: string](t)
						swing, bend = swing + s, bend + b
					end
					apart = c.shotAt ~= nil and not kicks
					kicks = kicks or apart
				elseif c.kind == "weapon" and a.timing then
					-- Keyframed: the arm carries the branch on the back, folded; walking only rocks it a little.
					-- Its attack is the pose swing below.
					swing, bend = math.sin(cyc) * 0.1 * limbWalk, 0
				elseif c.kind == "weapon" and a.heavyGun then
					swing, bend = 0, 0 -- held level, walking or firing; it only bobs (below)
				elseif c.kind == "weapon" and a.gun then
					swing, bend = swing * (1 - fade), bend * (1 - fade) -- held level while firing; gunKick slides it back
				elseif c.fist and not a.ranged and not a.overhead and not swung then
					local s, b = punch(t, c.swung, c.bent)
					swing, bend = swing * (1 - fade) + s, bend * (1 - fade) + b
				elseif c.kind == "weapon" and not mace then
					swing = swing * (1 - fade) + (if a.ranged then recoilAngle(t) else swingAngle(t))
					if a.overhead and swing > 0 then
						swing *= 3 -- raised right up over his head
					end
					bend = bend * (1 - fade) + (if a.ranged then recoilBend(t) else swingBend(t))
				end
			end
			-- Arms hang from the chest, so they ride its swing and sway; legs stay on the unmoved frame (a rider's, on
			-- the swaying shell).
			local spread = CFrame.identity
			if keyed and keyed.tuck and not c.hold then
				out -= keyed.tuck * walk
			end
			if c.kind ~= "leg" and out ~= 0 then
				spread = keyed.tilt:Inverse() * CFrame.Angles(0, 0, math.sign(c.pivot.X) * out) * keyed.tilt
			end
			local upperCF = (if c.kind == "leg" then ride else chestCF) * turn(c.pivot, spread * CFrame.Angles(swing, 0, 0))
			local lowerCF = if c.upper and c.lower then upperCF * turn(c.elbow, CFrame.fromAxisAngle(c.hinge, bend)) else upperCF
			if c.ready and fade > 0 and a.striker == c then -- from how it carries its weapon to how it strikes with it
				local k = smooth(fade)
				upperCF *= turn(c.pivot, CFrame.identity:Lerp(c.ready[1], k))
				lowerCF = CFrame.new(upperCF * c.elbow) * chestCF.Rotation * CFrame.Angles(swing + bend, 0, 0) * CFrame.identity:Lerp(c.ready[2], k) * CFrame.new(-c.elbow)
			end
			if wide > 0 then
				-- The forearm, folded over the chest at rest, points straight ahead.
				local fore = c.tip - c.elbow
				lowerCF = CFrame.new(upperCF * c.elbow) * chestCF.Rotation * CFrame.Angles(swing + bend, 0, 0)
					* along(fore, fore * Vector3.new(1 - wide, 1, 1)) * CFrame.new(-c.elbow)
			end
			if c.ankle then
				upperCF, lowerCF = legs * c.thigh, legs * c.shin
			end
			if c.from then
				-- Moving to a new weapon's hold: each stick turns there from how it was, joined at the shoulder and elbow.
				local k = smooth((now - a.heldAt) / GRIP)
				local inv, upper, lower = cf:Inverse(), c.upper.rest.Rotation, c.lower.rest.Rotation
				local at, bent = inv * upperCF, (inv * lowerCF).Rotation
				at = CFrame.new(at * c.pivot) * c.from[1]:Lerp(at.Rotation * upper, k) * upper:Inverse() * CFrame.new(-c.pivot)
				upperCF = cf * at
				lowerCF = cf * CFrame.new(at * c.elbow) * c.from[2]:Lerp(bent * lower, k) * lower:Inverse() * CFrame.new(-c.elbow)
				if k >= 1 then
					c.from = nil
				end
			end
			if a.pitch ~= 0 and (if c.hold then c.hold.ranged == true else c.kind == "weapon" and a.gun == true) then
				-- The whole arm tilts at the shoulder, so the gun points where its shots go.
				local at = upperCF * c.pivot
				local tilt = CFrame.new(at) * CFrame.fromAxisAngle(cf.RightVector, a.pitch) * CFrame.new(-at)
				upperCF, lowerCF = tilt * upperCF, tilt * lowerCF
			end
			local maceCF, slide = nil, Vector3.zero
			local struck = blow and (if swung then mace.arms[c] else c.kind == "weapon")
			local block = if a.guards and (a.guard > 0 or blow and mace.parry) then a.guards.hands[c] else nil
			if (struck or block or pose and pose.staff and c.kind == "weapon") and c.upper and c.lower then
				-- The hand goes where the swing has it and the elbow follows; the mace turns in his grip. All in the Body's
				-- space, out of the walk's pose (or the last swing's) and back into it.
				local own = swung or block ~= nil
				local aimed = if block then block.point else c.point -- which way its weapon points at rest
				local grip = c.tip
				local inv = cf:Inverse()
				local upper0, lower0 = inv * upperCF, inv * lowerCF
				local side = if own then math.sign(c.pivot.X) else 1 -- worked out for a right hand, and mirrored for a left one
				local point = if own then aimed or (grip - c.elbow).Unit else Vector3.yAxis -- (bare hands: along the forearm)
				local p: Mace.Pose = { yaw = 0, lean = 0, hand = mirror(lower0 * grip - c.pivot, side), dir = mirror(lower0:VectorToWorldSpace(point), side), slide = 0, step = 0 }
				local pole = mirror((upper0 * c.elbow - c.pivot).Unit, side)
				if block then
					local k = a.guard * (if block.grabs then 1 - free else 1)
					p = Mace.mix(p, { yaw = 0, lean = 0, hand = block.hand, dir = block.dir or p.dir, slide = 0, step = 0 }, k)
					pole = pole:Lerp(block.bend, k)
				end
				if struck then
					local rest = p
					local blow = blow
					if swung then -- its reach is in arm's lengths
						blow = table.clone(blow)
						blow.hand *= (c.elbow - c.pivot).Magnitude + (grip - c.elbow).Magnitude
					end
					local settle = smooth((into - mace.move.back) / (mace.move.time - mace.move.back))
					p = Mace.mix(Mace.mix(if mace.from and mace.from.hand then mace.from else rest, blow, cocked), rest, settle)
					p.yaw, p.lean, p.step = blow.yaw, blow.lean, blow.step -- (the torso's, blended above)
					mace.now = p
					pole = (mace.from and mace.from.pole or pole):Lerp(if block and block.shield then block.bend else MACE_POLE, cocked):Lerp(pole, settle)
					p.pole = pole
				end
				if pose and pose.staff then -- a keyed move plays over a swing
					local staff = pose.staff
					p = Mace.mix(p, { yaw = 0, lean = 0, hand = level * staff.at, dir = level * staff.dir.Unit, slide = staff.slide, step = 0 }, held)
					pole = pole:Lerp(level * staff.bend, held)
				end
				local upper, lower, hand, fore = bendTo(c, grip, mirror(p.hand, side), mirror(pole, side))
				local strapped = block and block.shield and not (c.hold and c.hold.shield) -- (one he grips turns at the wrist)
				if strapped then -- rolled about the forearm, until it faces its way
					local elbow = lower * c.elbow
					fore = swap(grip - c.elbow, point, c.pivot + hand - elbow, mirror(p.dir, side))
					lower = CFrame.new(elbow) * fore * CFrame.new(-c.elbow)
				end
				local wrist = if own and not aimed or strapped then fore else along(fore * point, mirror(p.dir, side)) * fore
				upperCF, lowerCF = cf * upper, cf * lower
				maceCF = cf * (CFrame.new(c.pivot + hand) * wrist * CFrame.new(-grip))
				slide = Vector3.yAxis * p.slide
			end
			local side = math.sign(c.pivot.X)
			local to = if not pose or c.kind == "leg" then nil
				elseif pose.arms then pose.arms[c.pair + 1] and (if side > 0 then pose.arms[c.pair + 1].right else pose.arms[c.pair + 1].left)
				elseif c.kind ~= "arm" then nil
				elseif not c.low then pose.hand
				elseif pose.low then (if side > 0 then pose.low.right else pose.low.left)
				else nil
			if c.web and c.web.shown ~= (to ~= nil and pose.aim ~= nil and held > 0.5) then -- his hand opens to shoot
				c.web.shown = not c.web.shown
				c.web.hand.part.Transparency, c.web.open.part.Transparency = if c.web.shown then 1 else 0, if c.web.shown then 0 else 1
			end
			if to and pose.arms and c.hold and not pose.aim and not pose.grab then
				local at = upperCF * c.pivot
				local tilt = CFrame.new(at) * CFrame.fromAxisAngle(cf.RightVector, keyed.bowed / SKIRT + ARMED.low * gather + ARMED.air * pose.down * held) * CFrame.new(-at)
				upperCF, lowerCF, maceCF = tilt * upperCF, tilt * lowerCF, maceCF and tilt * maceCF
			elseif to and c.upper and c.lower then
				local wrist = c.tip
				local inv = cf:Inverse()
				local at = level * mirror(to.at, side) * keyed.scale
				local target = pose.aim and a.body:GetAttribute("WebAt")
				if target then
					at = at:Lerp((inv * target - c.pivot).Unit * at.Magnitude, pose.aim)
				end
				local upper, lower = bendTo(c, wrist, (inv * lowerCF * wrist - c.pivot):Lerp(at, held),
					(inv * upperCF * c.elbow - c.pivot).Unit:Lerp(level * mirror(to.bend, side), held))
				if to.palm and c.web and not c.hold then -- rolled about the forearm (one with a weapon keeps that as it was)
					local along = (lower * wrist - lower * c.elbow).Unit
					local now, want = lower:VectorToWorldSpace(c.web.open.rest.LookVector), level * mirror(to.palm, side)
					local turned = math.atan2(along:Dot(now:Cross(want)), now:Dot(want) - now:Dot(along) * want:Dot(along))
					lower = turn(lower * c.elbow, CFrame.fromAxisAngle(along, turned * held)) * lower
				end
				maceCF = maceCF and cf * lower * lowerCF:Inverse() * maceCF -- (what it's striking with goes along)
				upperCF, lowerCF = cf * upper, cf * lower
			end
			if c.support and gripped and c.tip then
				local upper, lower = bendTo(c, c.tip, chestCF:Inverse() * gripped * c.tip - c.pivot, (c.elbow - c.pivot).Unit)
				upperCF, lowerCF = chestCF * upper, chestCF * lower
			end
			if chin and c.kind ~= "leg" and not c.low and c.upper and c.lower and c.tip and c.pivot.X > 0 then -- the hand to the chin, wherever the head has it
				local upper, lower = bendTo(c, c.tip, cf:Inverse() * headCF * chin - c.pivot, THINK.elbow)
				upperCF, lowerCF = cf * upper, cf * lower
			end
			if to and c.web and pose.aim and playing and not (playing.shot and playing.shot[c]) and now - playing.at >= Moves.WEB and a.body:GetAttribute("WebAt") then
				playing.shot = playing.shot or {}
				playing.shot[c] = true
				Web.shoot(c.web.spinner, a.body:GetAttribute("WebAt"), now, a.body:GetAttribute("WebHold"))
				Soundscape.play("web", c.web.spinner.Position)
			end
			local fist = if pose and c.palm and c.kind == "arm" and not c.low then pose.fist * held elseif c.fist and keyed and keyed.punch and not a.overhead then fade else 0
			local gunCF = if c.ankle then legs * c.foot else lowerCF
			local fired = if apart then now - c.shotAt :: number elseif a.root then t else t - HIT -- seconds since its shot
			if kicks then
				local look = cf.LookVector
				local back = Vector3.new(-look.X, 0, -look.Z)
				if back.Magnitude > 1e-3 then
					local jump, k = if apart then Swings.kick[c.item] else a.kick or Swings.kick["Heavy MG"], gunKick(fired)
					gunCF = (if c.tip then lowerCF * turn(c.tip, CFrame.Angles(jump.flip * k, 0, 0)) else lowerCF) + back.Unit * jump.back * k * (if c.wrist then 0.4 * (c.tip - c.elbow).Magnitude else a.body.Size.Y)
				end
				if a.heavyGun then
					gunCF -= Vector3.yAxis * HEAVY_BOB * limbWalk * math.abs(math.sin(a.step)) * a.body.Size.Y -- dips as each foot lands
				end
				if c.wrist and c.upper and c.lower then -- his arm gives with it
					local upper, lower = bendTo(c, c.tip, chestCF:Inverse() * gunCF * c.tip - c.pivot, chestCF:VectorToObjectSpace(upperCF * c.elbow - upperCF * c.pivot).Unit)
					upperCF, lowerCF = chestCF * upper, chestCF * lower
				end
			end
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
			if c.hold and c.hold.support then
				gripped = maceCF or gunCF -- (a hammer turns in his fist as it swings)
			end
			for _, s in c.extras do
				table.insert(parts, s.part)
				if s.part.Name == "Armor" or s.part.Name == "Sleeve" then -- worn on the forearm (or shin): it doesn't turn or kick with the hand
					table.insert(cframes, lowerCF * s.rest)
				elseif maceCF and s.part.Name ~= "Cuff" then -- the cuff stays on the forearm; the hand doesn't slide with the shaft
					local gripping = s.part.Name == "Hand" or s.part.Name == "Finger"
					table.insert(cframes, if gripping then maceCF * s.rest else maceCF * (s.rest + slide))
				elseif c.web and s == c.web.open and c.web.shown and not c.hold and a.body:GetAttribute("WebAt") then
					-- Bent back at the wrist, so the web passes over his palm, not through it.
					local joint = (s.part :: any).Joint.CFrame
					local flat = gunCF * s.rest
					local at = flat * joint.Position
					local ahead = (a.body:GetAttribute("WebAt") - at).Unit
					local palm = (flat.LookVector - ahead * flat.LookVector:Dot(ahead)).Unit
					local fingers = ahead * math.cos(WEB_BACK) - palm * math.sin(WEB_BACK)
					palm = palm * math.cos(WEB_BACK) + ahead * math.sin(WEB_BACK)
					table.insert(cframes, CFrame.fromMatrix(at, fingers:Cross(palm), -fingers, -palm) * CFrame.new(-joint.Position))
				elseif s.straight and run > 0 and not c.hold then
					table.insert(cframes, lowerCF * s.rest:Lerp(s.straight, run * walk))
				elseif c.ankle and s.part.Name ~= "Foot" then -- a knee or fur, on the shin
					table.insert(cframes, lowerCF * s.rest)
				elseif fist > 0 and s.part.Name == "Finger" then -- drawn in to the palm
					table.insert(cframes, gunCF * (s.rest.Rotation + s.rest.Position:Lerp(c.palm, 0.65 * fist)))
				elseif kicks and s.part.Name == "Pump" then
					table.insert(cframes, gunCF * s.rest * CFrame.new(0, 0, racked(fired) * s.part.Size.Z))
				else
					table.insert(cframes, gunCF * s.rest)
				end
			end
		end
		local faceCF = headCF
		if a.timing then
			-- The keyframed swing (PoseSwing) takes over each posed part from its walk or idle animation, blending
			-- back out as it returns to idle. Every part remembers where it was, so a new swing starts from there.
			local timing = a.move or (if a.timing ~= a.slam and not (mace and (mace.parry or mace.kill)) then a.timing else nil)
			-- Offsets are relative to this rig. Rebuild only if the authored
			-- part order changes, including a regrip or weapon swap.
			local indexed = false
			local active = timing and t>=0 and t<timing.back
			local ease = if not timing and a.ease then 1 - smooth(t / 0.12) else 0
			local inv = cf:Inverse()
			for _, e in a.posed do
				local i = e.offset and first + e.offset
				if not i or parts[i] ~= e.part then
					if not indexed then
						table.clear(index)
						for j = first, #parts do index[parts[j]] = j end
						indexed = true
					end
					i = index[e.part]
					e.offset = if i then i-first else nil
				end
				if i then
					local target, w = e.from, ease
					if active then
						target, w = PoseSwing.at(e.row, t, timing, e.from)
					end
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
			faceCF = base * slither(snail.eye, a.step, walk) * nod -- a War Snail's eyes are on its soft body
		end
		if a.clips then -- baked animations (Clips.luau) for all they cover
			local made = if mace and mace.arms and not mace.parry and not mace.kill then mace else nil
			faceCF = Clips.pose(a.clips, a, {
				held = m:GetAttribute("Weapon"), walk = math.clamp(a.speed / 2, 0, 1) * (if aloft then 0 else 1), run = run, phase = a.step / (2 * math.pi), guard = a.guard,
				strike = made and ((if a.root then made.combo else a.strikes) - 1) % 3 + 1, -- (a creep's blows are too far apart to be a combo: they just take turns)
				 into = now - a.swingAt, chained = a.root ~= nil and made ~= nil and made.combo > 1, lands = if a.root then 0.34 else CREEP_HIT,
				off = pose ~= nil or aloft or a.overhead or mace ~= nil and made == nil and blow ~= nil,
			}, base, now, dt, parts, cframes, first, faceCF)
		end
		local cloths = a.cloths
		for n = 1, if a.stand or hidden then 0 else #cloths do
			local cloth = cloths[n]
			local yours = a.root ~= nil and a.root.Parent == Players.LocalPlayer.Character
			if not (cloth.shape or yours or d < Cape.NEAR) then
				continue
			end
			local c0 = os.clock() -- PROF
			local upright = (if cloth.side then cframes[first] else faceCF) * a.walk.tilt:Inverse()
			if Cape.step(cloth, upright, now, dt, d, yours) then
				for _, e in cloth.pieces do
					local i = first + (e.offset or 0)
					if parts[i] ~= e.part then -- (it's nearly always where it was last frame)
						i = table.find(parts, e.part, first)
						e.offset = if i then i - first else nil
					end
					if i then
						cframes[i] = upright * e.rest -- it hangs from him now, whatever a clip or his run does with a stiff one
					end
				end
			end
			if _G.cprofAdd then _G.cprofAdd("Capes", os.clock() - c0) end -- PROF
		end
		if a.face then
			BugFace.pose(a.face, faceCF, now, dt, t >= 0 and t < 2, parts, cframes) -- scowls for 2s after each attack
		end
		if a.snailFace and snail then
			BugFace.pose(a.snailFace, base * slither(snail.eye, a.step, walk), now, dt, t >= 0 and t < 2, parts, cframes)
		end
		if a.stand then -- outside the workspace, so neither BulkMoveTo nor its welds move it
			for i = #parts, first, -1 do
				parts[i].CFrame = cframes[i]
				parts[i], cframes[i] = nil, nil
			end
			for _, w in a.stuck do
				(w.Part1 :: BasePart).CFrame = (w.Part0 :: BasePart).CFrame * w.C0
			end
		end
	end
	Web.step(os.clock())
	if #parts > 0 then
		workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end
	if _G.cprofAdd then _G.cprofAdd("BugAnim", os.clock() - p0) end -- PROF
end)
