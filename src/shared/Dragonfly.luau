-- The Dragonfly's motion (tools/build-dragonfly.py): six legs in two sets of three, four wings that beat in two pairs, and a tail in
-- links that trails behind him. BugAnim.client.luau plays it on any model whose Walk value is "dragonfly".
-- All in the Body's space: +X his right, facing -Z. Lengths are studs at the model's own scale.
local Dragonfly = {}

local C, A = CFrame.new, CFrame.Angles
local sin, cos, pi = math.sin, math.cos, math.pi

local WALK = { stride = 2.7, stance = 0.6, top = 9, lift = 0.6, bob = 0.05, roll = 0.02 } -- studs a cycle, the share of it a foot is down, the speed his steps quicken up to, how high a foot goes
local BEAT = { hover = 24, fast = 30, up = 0.42, down = 0.62, feather = 0.4 } -- radians a second; radians up and down of where a wing rests, and how far it twists
local FAST = 22 -- studs a second: flat out
local OPEN = 3.5 -- how fast he goes from standing to flying and back
local LEAN = { hover = 0.1, fast = -0.2, climb = 0.025, bank = 0.35 } -- nose up; per stud a second of climbing; per radian a second of turning

local LEGS = { Leg = true, Shin = true, Foot = true }
local AIM = 1.5 -- seconds a gun stays on what it was last shot at

local function turn(at: Vector3, by: CFrame): CFrame -- `by`, about a point
	return C(at) * by * C(-at)
end

type Piece = { part: BasePart, rest: CFrame }
type Leg = { thigh: Piece, shin: Piece, foot: Piece, hip: Vector3, knee: Vector3, ankle: Vector3, side: number, phase: number }
type Wing = { pieces: { Piece }, root: Vector3, side: number, hind: boolean }
-- Who rides him and what he's fitted with (DragonflyCrew.luau). bench: sits at his side, fixed to him. legs: what stays put as it turns with its gun.
-- shotAt: when it, or the gun, last let go; aim: what a gun was last shot at, in the world, at aimedAt; yaw, pitch: how far it follows that.
type Rider = { pieces: { Piece }, legs: { Piece }, seat: Vector3, bench: boolean, shotAt: number }
type Gun = { pieces: { Piece }, at: CFrame, by: number?, free: Vector2, tail: boolean, shotAt: number, aim: Vector3?, aimedAt: number, yaw: number, pitch: number }
export type Rig = {
	body: { Piece }, legs: { Leg }, wings: { Wing }, tail: { { pieces: { Piece }, root: Vector3 } }, head: { Piece }, jaws: { { piece: Piece, root: Vector3, side: number } },
	riders: { Rider }, guns: { Gun }, hang: { fold: number, lift: number, beat: number }, horns: { piece: Piece, root: Vector3 }?, neck: Vector3, scale: number, seed: number,
	turn: number, beat: number, open: number, yaw: number, pitch: number, climb: number, last: CFrame?,
}

-- Measures the model as it stands. free(part): takes it off its weld, so it can be placed; false if the face has it already.
function Dragonfly.rig(m: Instance, body: BasePart, scale: number, free: (BasePart) -> boolean): Rig
	local r: Rig = {
		body = {}, legs = {}, wings = {}, tail = {}, head = {}, jaws = {}, riders = {}, guns = {},
		hang = { fold = m:GetAttribute("fold") or 1, lift = m:GetAttribute("lift") or 0, beat = m:GetAttribute("beat") or 1 }, neck = Vector3.zero, scale = scale, seed = math.random() * 2 * pi,
		turn = 0, beat = 0, open = 0, yaw = 0, pitch = 0, climb = 0,
	}
	local rests: { [Instance]: Piece } = {}
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") and p ~= body then
			local rest = body.CFrame:ToObjectSpace(p.CFrame)
			if free(p) then
				rests[p] = { part = p, rest = rest }
			end
		end
	end
	local function joint(p: Instance): Vector3
		local at = p:FindFirstChild("Joint") :: Attachment? -- (the tail's stub has none: it turns where it begins)
		return if at then body.CFrame:PointToObjectSpace(at.WorldPosition) else body.CFrame:ToObjectSpace((p :: BasePart).CFrame) * Vector3.new(0, 0, -(p :: BasePart).Size.Z / 2)
	end
	local function ends(piece: Piece): (Vector3, Vector3) -- a stick's: it lies along its X
		local half = Vector3.new(piece.part.Size.X / 2, 0, 0)
		return piece.rest * -half, piece.rest * half
	end
	local function take(p: Instance): { Piece } -- it, and all that hangs from it
		local all = {}
		for _, q in { p, table.unpack(p:GetDescendants()) } do
			if rests[q] then
				table.insert(all, rests[q])
				rests[q] = nil
			end
		end
		return all
	end
	for _, side in { 1, -1 } do
		for _, pair in { "Front", "Middle", "Hind" } do
			local name = (if side > 0 then "Right" else "Left") .. pair
			local leg = m:FindFirstChild(name .. "Leg") :: any
			local thigh, shin, foot = rests[leg.Leg], rests[leg.Shin], rests[leg.Foot]
			local hip, over = ends(thigh)
			local knee, ankle = ends(shin)
			if (hip - shin.rest.Position).Magnitude < (over - shin.rest.Position).Magnitude then
				hip = over
			end
			if (knee - thigh.rest.Position).Magnitude > (ankle - thigh.rest.Position).Magnitude then
				knee, ankle = ankle, knee
			end
			take(leg)
			table.insert(r.legs, { thigh = thigh, shin = shin, foot = foot, hip = hip, knee = knee, ankle = ankle, side = side, phase = if (side > 0) == (pair == "Middle") then 0 else 0.5 })
			local wing = m:FindFirstChild(name .. "Wing") :: any
			if wing then
				table.insert(r.wings, { root = joint(wing.Wing), pieces = take(wing), side = side, hind = pair == "Hind" })
			end
		end
	end
	local links = {}
	for _, p in (m :: any).Tail:GetChildren() do
		if p.Name == "Tail" then
			table.insert(links, { root = joint(p), pieces = take(p) })
		end
	end
	table.sort(links, function(a, b)
		return a.root.Z < b.root.Z
	end)
	r.tail = links
	local head = (m :: any).Head
	r.neck = rests[head].rest.Position + Vector3.new(0, 0, head.Size.Z / 2)
	for _, p in head:GetChildren() do
		local piece = rests[p]
		if piece and p.Name == "Mandible" then
			table.insert(r.jaws, { piece = piece, root = joint(p), side = math.sign(piece.rest.X) })
			rests[p] = nil
		elseif piece and p.Name == "Antenna" then
			r.horns = { piece = piece, root = piece.rest * Vector3.new(0, -p.Size.Y / 2, 0) }
			rests[p] = nil
		end
	end
	r.head = take(head)
	local riders = m:FindFirstChild("Riders")
	for _, ant in if riders then riders:GetChildren() else {} do
		local legs, rest = {}, {}
		for _, piece in take(ant) do
			local p = piece.part
			local low = LEGS[p.Name] or p.Parent and LEGS[p.Parent.Name]
			table.insert(if low then legs else rest, piece)
		end
		table.insert(r.riders, { seat = ant:GetAttribute("Seat"), bench = ant:GetAttribute("Bench") == true, pieces = rest, legs = legs, shotAt = -math.huge })
	end
	local guns = m:FindFirstChild("Guns")
	for _, gun in if guns then guns:GetChildren() else {} do
		table.insert(r.guns, {
			pieces = take(gun), at = gun:GetAttribute("At"), by = gun:GetAttribute("By"), free = gun:GetAttribute("Free"), tail = gun.Name == "Tail Gun",
			shotAt = -math.huge, aimedAt = -math.huge, yaw = 0, pitch = 0,
		})
	end
	for _, piece in rests do
		table.insert(r.body, piece)
	end
	return r
end

-- Places him for this frame: base, where his Body is; speed, studs a second along the ground. Returns the frame his face goes by.
function Dragonfly.pose(r: Rig, root: BasePart, base: CFrame, now: number, dt: number, speed: number, aloft: boolean, parts: { BasePart }, cframes: { CFrame }): CFrame
	local k = r.scale
	local function put(piece: Piece, at: CFrame)
		table.insert(parts, piece.part)
		table.insert(cframes, at * piece.rest)
	end
	local ease = math.min(1, dt * 5)
	local was = r.last or base
	r.last = base
	local gone = was:PointToObjectSpace(base.Position)
	local ahead = was:VectorToObjectSpace(base.LookVector)
	if gone.Magnitude < 20 * k then -- (further is a jump, not a flight)
		r.yaw += (math.clamp(math.atan2(-ahead.X, -ahead.Z) / math.max(dt, 1e-3), -2, 2) - r.yaw) * ease
		r.climb += (math.clamp(gone.Y / k / math.max(dt, 1e-3), -12, 12) - r.climb) * ease
	end
	r.open += ((if aloft then 1 else 0) - r.open) * math.min(1, dt * OPEN)
	local open, ground = r.open, 1 - r.open
	local walk = math.clamp(speed / k / 2, 0, 1) * ground
	local fast = math.clamp(speed / k / FAST, 0, 1)
	r.turn += dt * math.min(speed / k, WALK.top) / WALK.stride
	r.beat += dt * (BEAT.hover + (BEAT.fast - BEAT.hover) * fast)
	local t = now + r.seed

	-- The body: it breathes, bobs over its steps, and drifts, leans and banks in the air.
	local pitch = (LEAN.hover + (LEAN.fast - LEAN.hover) * fast + LEAN.climb * r.climb) * open
	r.pitch += (pitch - r.pitch) * ease
	local bank = LEAN.bank * r.yaw * (0.3 + 0.7 * fast) * open
	local cf = base
		* C(0.12 * k * sin(t * 0.9) * open, k * (0.03 * sin(t * 1.8) * ground * (1 - walk) + WALK.bob * cos(r.turn * 4 * pi) * walk + (0.18 * sin(t * 1.3) - 0.05 * sin(r.beat)) * open), 0)
		* A(r.pitch, 0, bank + WALK.roll * sin(r.turn * 2 * pi) * walk)
	table.insert(parts, root)
	table.insert(cframes, cf)
	for _, piece in r.body do
		put(piece, cf)
	end

	-- Those behind the one who steers keep upright as he leans, and rock with his steps, his beats and their shots; the others go with him.
	local seated = {}
	for i, ant in r.riders do
		local free = if i == 1 or ant.bench then 0 else 1
		local shot = math.max(0, 1 - (now - ant.shotAt) / 0.15)
		seated[i] = cf * turn(ant.seat, A(free * (-0.4 * r.pitch + 0.02 * sin(t * 1.7 + i) + 0.03 * walk * sin(r.turn * 4 * pi) + 0.05 * shot), 0, -0.4 * free * bank))
		for _, piece in ant.legs do
			put(piece, seated[i])
		end
	end
	-- A gun swings and tips after what it's shot at, as far as it's free to, and whoever holds it turns with it.
	for _, gun in r.guns do
		local at = if gun.by then seated[gun.by] else cf
		local yaw, tip = 0, 0
		if gun.aim and now - gun.aimedAt < AIM then
			local way = (at * gun.at):PointToObjectSpace(gun.aim)
			yaw = math.clamp(math.atan2(-way.X, -way.Z), -gun.free.X, gun.free.X)
			tip = math.clamp(math.atan2(way.Y, math.sqrt(way.X * way.X + way.Z * way.Z)), -gun.free.Y, gun.free.Y)
		end
		gun.yaw += (yaw - gun.yaw) * math.min(1, dt * 10)
		gun.pitch += (tip - gun.pitch) * math.min(1, dt * 10)
		if gun.by then
			at *= turn(r.riders[gun.by].seat, A(0, gun.yaw, 0))
			seated[gun.by] = at
		else
			at *= turn(gun.at.Position, A(0, gun.yaw, 0))
		end
		local kick = 0.1 * k * math.max(0, 1 - (now - gun.shotAt) / 0.1)
		at *= gun.at * A(gun.pitch, 0, 0) * C(0, 0, kick) * gun.at:Inverse()
		for _, piece in gun.pieces do
			put(piece, at)
		end
	end
	for i, ant in r.riders do
		for _, piece in ant.pieces do
			put(piece, seated[i])
		end
	end

	-- Three feet are always down: a side's front and hind, and the other's middle. In the air they fold back under him.
	local onto = cf:ToObjectSpace(base) -- from the ground's frame to the Body's
	for _, l in r.legs do
		local p, reach = (r.turn + l.phase) % 1, WALK.stride * WALK.stance / 2
		local step, tip = Vector3.zero, 0
		if p < WALK.stance then
			step = Vector3.new(0, 0, p * WALK.stride - reach)
		else
			local swing = (p - WALK.stance) / (1 - WALK.stance)
			step = Vector3.new(0, WALK.lift * sin(pi * swing), reach * cos(pi * swing))
			tip = -0.5 * sin(pi * swing)
		end
		local stand = onto * (l.ankle + step * walk * k)
		local dangle = 0.06 * sin(t * 2.3 + l.phase * 5 + l.hip.Z / k)
		local fold = r.hang.fold
		local hang = l.hip + Vector3.new(l.side * 0.3, -1.45 + 0.7 * fast * fold + dangle, (1 + 0.85 * fast) * fold) * k
		local ankle = stand:Lerp(hang, open)
		-- The knee: between the hip and the ankle, bent the way it rests.
		local upper, lower = (l.knee - l.hip).Magnitude, (l.ankle - l.knee).Magnitude
		local way = ankle - l.hip
		local far = math.clamp(way.Magnitude, math.abs(upper - lower) + 0.02 * k, upper + lower - 0.01 * k)
		way = way.Unit
		ankle = l.hip + way * far
		local along = (upper * upper - lower * lower + far * far) / (2 * far)
		local bend = l.knee - l.hip
		bend = (bend - way * bend:Dot(way)).Unit
		local knee = l.hip + way * along + bend * math.sqrt(math.max(0, upper * upper - along * along))
		local function swung(piece: Piece, from: Vector3, to: Vector3, at: Vector3, new: Vector3) -- its end `from` put at `at`, and turned from facing `to` to facing `new`
			put(piece, cf * C(at) * CFrame.fromRotationBetweenVectors((to - from).Unit, (new - at).Unit) * C(-from))
		end
		swung(l.thigh, l.hip, l.knee, l.hip, knee)
		swung(l.shin, l.knee, l.ankle, knee, ankle)
		put(l.foot, cf * C(ankle) * onto.Rotation:Lerp(CFrame.identity, open) * A(tip * walk - 0.9 * open, 0, 0) * C(-l.ankle))
	end

	-- The hind wings beat against the front ones hovering, and half that far behind them flying. Down leading edge first.
	local lag = pi * (1 - 0.5 * fast)
	local shiver = math.max(0, sin(t * 0.7)) ^ 40 * 0.09 * sin(t * 45)
	for _, w in r.wings do
		local phase = r.beat - (if w.hind then lag else 0)
		local s = sin(phase)
		local flap = (if s > 0 then BEAT.up else BEAT.down) * s * r.hang.beat
		local still = r.hang.lift - 0.1 + 0.025 * sin(t * 1.8) + shiver + 0.03 * walk * sin(r.turn * 4 * pi)
		local at = cf * turn(w.root, A(0, 0, w.side * (still * ground + (r.hang.lift + flap) * open)) * A(BEAT.feather * cos(phase) * open, 0, 0))
		for _, piece in w.pieces do
			put(piece, at)
		end
	end

	-- Each link of the tail turns on the one before: a wave down it, and it lags as he turns and climbs.
	local at = cf
	for i, link in r.tail do
		local yaw = 0.022 * sin(t * 1.1 - i * 0.45) * (1 - walk) + 0.045 * sin(r.turn * 2 * pi - i * 0.6) * walk - 0.05 * r.yaw * open
		local lift = 0.014 * sin(t * 0.8 - i * 0.4) + (0.02 * sin(t * 2.6 - i * 0.7) + 0.02 - 0.12 * r.pitch - 0.004 * r.climb) * open
		at *= turn(link.root, A(lift, yaw, 0))
		for _, piece in link.pieces do
			put(piece, at)
		end
	end

	-- The head keeps level as the body leans, and looks about, cocked now and then.
	local calm = 1 - 0.7 * math.max(walk, fast * open)
	local cock = math.max(0, sin(t * 0.61)) ^ 6 * sin(t * 0.23)
	local headCF = cf * turn(r.neck, A(-0.7 * r.pitch + 0.05 * sin(t * 0.77) * calm, (0.26 * sin(t * 0.43) + 0.1 * sin(t * 1.13)) * calm + 0.12 * r.yaw * open, -0.7 * bank + 0.35 * cock * calm))
	for _, piece in r.head do
		put(piece, headCF)
	end
	local chew = math.max(0, sin(t * 0.55 + 2)) ^ 4 * (0.5 + 0.5 * sin(t * 9))
	for _, jaw in r.jaws do
		put(jaw.piece, headCF * turn(jaw.root, A(0, -jaw.side * (0.04 + 0.3 * chew), 0)))
	end
	if r.horns then
		put(r.horns.piece, headCF * turn(r.horns.root, A(0.05 * sin(t * 1.9) + 0.06 * walk * sin(r.turn * 4 * pi) + 0.35 * fast * open, 0, 0)))
	end
	return headCF
end

return Dragonfly
