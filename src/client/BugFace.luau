-- Bug faces, posed each frame by BugAnim for models that have them. Pupils look around; the mouth line curves (smile,
-- frown) and slants (smirk, scowl); a round mouth opens and shuts in its place while talking. A model needs an Eye per
-- side; each Pupil and Mouth are optional, a Pupil going with the nearest Eye.
-- Bugs with a walk of their own (BugAnim) blink: a ball lid swells down over the eyeball, so it can't clip through it,
-- and a lid shaped round the eyeball (it has a Joint) rolls down over it. A lid with a Roll (a number: radians, + down,
-- - up, a lower lid's) takes part in the faces below, as do Brows: the rodents' (tools/build-axe-mouse.py, build-rabbits.py, axe-rat.py). If the
-- model has it clear, it is hidden inside the head, unseen, until it rolls over the eye. A Brow turns about its Joint, the middle of the head,
-- so it slides over the skin; its Roll is how far its inner end dips as modeled (radians). On other models the lids stay welded where the model puts them.
-- A cluster of eyes (the Spider Lord's: a Main Eye and some Secondary Eyes, each with its own Pupil and two Lids) works its own way: see CLUSTER.
-- Other code can drive a face through attributes on the bug's Body:
--   Pupils = 0 (slits) .. 1 (dots)                                                   holds a cluster's pupils so until cleared
--   Face = "smile" | "smirk" | "frown" | "scowl" | "glare" | "squint" | "neutral"   holds that face until cleared
--   TalkUntil = workspace:GetServerTimeNow() + seconds                               talks until then
--   Hurt (BugView bumps it on each hit)                                              squints for a moment
-- Otherwise it scowls while fighting and idles neutral, with the odd smirk or smile.
local BugFace = {}

-- close, lower: how far shut the upper and lower lids are, 0 to 1. tilt: radians the brows' inner ends dip (anger; - is sad); the upper lids' edges go part of the way.
-- raise: radians the brows slide up the forehead. cock: the right one goes this much higher, the left one lower.
-- curve: mouth corners up (+) or down (-). slant: right corner up, left down (with curve = slant, the left corner stays put: a smirk).
type Pose = { close: number, lower: number, tilt: number, raise: number, cock: number, curve: number, slant: number }
local FACES: { [string]: Pose } = {
	neutral = { close = 0, lower = 0, tilt = 0.05, raise = 0, cock = 0, curve = 0, slant = 0 },
	smile = { close = 0, lower = 0.45, tilt = -0.15, raise = 0.12, cock = 0, curve = 1, slant = 0 },
	smirk = { close = 0.3, lower = 0.2, tilt = 0.12, raise = 0.04, cock = 0.12, curve = 0.5, slant = 0.5 },
	frown = { close = 0.25, lower = 0, tilt = -0.5, raise = 0.05, cock = 0, curve = -1, slant = 0 },
	scowl = { close = 0.2, lower = 0.2, tilt = 0.55, raise = -0.04, cock = 0, curve = -0.6, slant = -0.4 },
	glare = { close = 0.4, lower = 0.3, tilt = 0.6, raise = -0.06, cock = 0, curve = -0.2, slant = 0 },
	squint = { close = 0.6, lower = 0.7, tilt = 0.35, raise = -0.08, cock = 0, curve = -0.5, slant = 0 },
}
local LID_TILT = 0.5 -- how much of the brows' tilt the upper lids' edges take
local PEEK = 0.25 -- how far a hidden lid rolls before it shows
local IDLE = { "neutral", "neutral", "smirk", "smile" }
local KEYS = { "close", "lower", "tilt", "raise", "cock", "curve", "slant" }
for name, p in FACES do
	for _, k in KEYS do
		assert(type((p :: any)[k]) == "number", name .. " needs " .. k)
	end
end

local SEGS = 4 -- the mouth line is drawn as this many short sticks along its curve
local LOOK_YAW, LOOK_PITCH = 0.45, 0.3 -- how far the pupils roll around the eye, radians

-- A blink: seconds to shut, stay shut and open; seconds from one to the next; how often a second follows at once.
-- cover: a shut ball lid's size, in eyeballs; roll, swell: how far a fitted lid rolls (radians), and how much it grows; lower: a lower lid's roll to an upper's, up to meet it; sink: how far the pupil draws in, out of the lid's way.
local BLINK = { shut = 0.07, hold = 0.04, open = 0.13, every = 2.5, vary = 4, twice = 0.2, cover = 1.15, roll = 1.25, lower = -0.3, swell = 0.07, sink = 0.14 }
local function shutAt(t: number): number -- 0 open .. 1 shut, t seconds into a blink
	if t <= 0 or t >= BLINK.shut + BLINK.hold + BLINK.open then
		return 0
	elseif t < BLINK.shut then
		return t / BLINK.shut
	end
	return math.min(1, 1 - (t - BLINK.shut - BLINK.hold) / BLINK.open)
end
assert(shutAt(0) == 0 and shutAt(BLINK.shut) == 1 and shutAt(BLINK.shut + BLINK.hold / 2) == 1 and shutAt(1) == 0, "a blink shuts and opens")

-- A cluster of eyes. The main one looks where the head does, bar a rare glance (rolls a glance: 1 in `glance`); the others wander, each by itself, never in pairs.
-- Their pupils go smoothly from slits to dots and back. A blink passes over them in a wave, from the left as you face him, `wave` seconds from one eye to the next; its two lids shut from the sides, or from above and below, wherever the model puts them.
-- Shares of an eye's half width or height: hole: how much of it the skin leaves bare; slit: a slit pupil's width and height; dot: a dot's, of the width; roam: how far a pupil goes.
local CLUSTER = { wave = 0.06, glance = 5, hole = Vector2.new(0.87, 0.95), slit = Vector2.new(0.17, 0.76), dot = 0.42, roam = Vector2.new(0.42, 0.3), over = 0.03 }
-- How far the eye's front stands out at a share x across and y up it (-1 to 1), as a share of its half depth: the low-poly almond of tools/build-spider-lord.py.
local function bulge(x: number, y: number): number
	local r = math.max(0, 1 - y * y) ^ 0.75
	return math.sqrt(math.max(0, r * r - x * x)) * 0.95
end
assert(bulge(0, 0) == 0.95 and bulge(1, 0) == 0 and bulge(0, 1) == 0, "an eye is flat at its edges")

-- The mouth's height at x (-1 left corner .. 1 right), in units of its bend.
local function mouthY(p: Pose, x: number): number
	return p.curve * x * x + p.slant * x
end
assert(mouthY(FACES.smile, -1) > 0 and mouthY(FACES.smile, 1) > 0 and mouthY(FACES.smile, 0) == 0, "smile lifts both corners")
assert(mouthY(FACES.smirk, -1) == 0 and mouthY(FACES.smirk, 1) > 0, "smirk lifts one corner")

type Bit = { part: BasePart, rest: CFrame, eye: CFrame }
type Lid = { part: BasePart, rest: CFrame, eye: CFrame, size: Vector3, shut: Vector3, rolls: number?, hides: boolean, emotes: boolean, lower: boolean, side: number, at: number } -- shut: its size when shut; rolls: how far (radians), if it does; at: how far shut it is
type Orb = { main: boolean, eye: CFrame, half: Vector3, pupil: BasePart, lids: { Lid }, look: Vector2, to: Vector2, nextAt: number } -- half: half the eye's size; look, to: shares of its roam
type Brow = { part: BasePart, pivot: CFrame, off: CFrame, side: number, tilt: number } -- pivot: the middle of the head, facing the brow (Body space); off: the brow from there; side: 1 on the right, -1 on the left; tilt: its own as modeled
export type Face = {
	body: BasePart,
	pupils: { Bit },
	lids: { Lid },
	brows: { Brow },
	orbs: { Orb }, -- a cluster, in the order a blink passes over them
	round: number, roundTo: number, roundAt: number, -- its pupils: 0 slits .. 1 dots
	sink: number, -- how far his pupils draw in as he blinks (BLINK.sink; hidden lids clear them)
	shut: number, -- how far, and when the blink it's in (or the next one) starts
	blinkAt: number,
	mouth: CFrame?,
	mouthW: number,
	segs: { BasePart },
	segAt: { CFrame }, -- the sticks' places off the Body, for the curve and slant they were last worked out at
	segCurve: number,
	segSlant: number,
	talk: BasePart?,
	talkMesh: SpecialMesh?,
	talking: boolean,
	pose: Pose,
	look: Vector2,
	lookTo: Vector2,
	lookAt: number,
	watch: Vector2?, -- set by BugAnim while the head follows something: the pupils go here instead (yaw, pitch)
	idle: string,
	idleUntil: number,
	hurtAt: number,
	seed: number,
}

local function free(part: BasePart)
	for _, w in part:GetChildren() do
		if w:IsA("JointInstance") or w:IsA("WeldConstraint") then
			w:Destroy() -- local only: from here this client places the part
		end
	end
	part.Anchored = true
end

-- skip (optional): a group of m with a face of its own (the Ant Captain's Snail), left out of this one. blinks: its lids move.
function BugFace.new(m: Instance, body: BasePart, skip: Instance?, blinks: boolean?): Face?
	local function mine(p: Instance): boolean
		return p:IsA("BasePart") and not (skip and p:IsDescendantOf(skip))
	end
	local eyes = {}
	for _, p in m:GetDescendants() do
		if mine(p) and (p.Name == "Eye" or p.Name == "Main Eye" or p.Name == "Secondary Eye") then
			table.insert(eyes, { at = body.CFrame:ToObjectSpace(p.CFrame), size = p.Size })
		end
	end
	if #eyes == 0 then
		return nil
	end
	local function nearestEye(at: Vector3): { at: CFrame, size: Vector3 }
		local best, d = eyes[1], math.huge
		for _, e in eyes do
			local dd = (e.at.Position - at).Magnitude
			if dd < d then
				best, d = e, dd
			end
		end
		return best
	end
	local f: Face = {
		body = body, pupils = {}, lids = {}, brows = {}, orbs = {}, round = 0, roundTo = 0, roundAt = 0, sink = BLINK.sink, shut = 0, blinkAt = os.clock() + math.random() * BLINK.vary, mouth = nil, mouthW = 0, segs = {}, segAt = {}, segCurve = math.huge, segSlant = math.huge, talking = false,
		pose = table.clone(FACES.neutral), look = Vector2.zero, lookTo = Vector2.zero, lookAt = 0,
		idle = "neutral", idleUntil = 0, hurtAt = -math.huge, seed = math.random() * 100,
	}
	for _, p in m:GetDescendants() do
		if not mine(p) then
			continue
		end
		local rest = body.CFrame:ToObjectSpace(p.CFrame)
		if p.Name == "Pupil" then
			free(p)
			table.insert(f.pupils, { part = p, rest = rest, eye = nearestEye(rest.Position).at })
		elseif p.Name == "Main Pupil" or p.Name == "Secondary Pupil" then
			free(p)
			local eye = nearestEye(rest.Position)
			table.insert(f.orbs, { main = p.Name == "Main Pupil", eye = eye.at, half = eye.size / 2, pupil = p, lids = {}, look = Vector2.zero, to = Vector2.zero, nextAt = 0 })
		elseif blinks and p.Name:find("Eyelid") then
			free(p)
			local eye, own = nearestEye(rest.Position), p:FindFirstChild("Roll") :: NumberValue?
			f.sink = if own then 0 else f.sink
			local rolls = if own then own.Value elseif p:FindFirstChild("Joint") then BLINK.roll * (if p.Name:find("Lower") then BLINK.lower else 1) else nil
			table.insert(f.lids, { part = p, rest = rest, eye = eye.at, size = p.Size, rolls = rolls, hides = own ~= nil and p.Transparency == 1,
				emotes = own ~= nil, lower = p.Name:find("Lower") ~= nil, side = if eye.at.X > 0 then 1 else -1, at = 0,
				shut = if own then p.Size elseif rolls then p.Size * (1 + BLINK.swell) else eye.size * BLINK.cover })
		elseif blinks and p.Name == "Brow" then
			local up = nearestEye(rest.Position).at.YVector
			local pivot = CFrame.lookAt((rest * (p:FindFirstChild("Joint") :: Attachment).CFrame).Position, rest.Position, up)
			free(p)
			table.insert(f.brows, { part = p, pivot = pivot, off = pivot:ToObjectSpace(rest), side = if rest.X > 0 then 1 else -1, tilt = (p:FindFirstChild("Roll") :: NumberValue).Value })
		elseif p.Name == "Mouth" and not f.mouth then
			f.mouth, f.mouthW = rest, p.Size.X
			p.Transparency = 1 -- stays as the rest pose; the sticks below draw the line
			for _ = 1, SEGS do
				local s = p:Clone()
				s:ClearAllChildren()
				s.Name, s.Transparency = "MouthLine", 0
				-- shortcut: fixed length that overlaps at rest and covers the bend up to slope ~1.2; resize per frame if gaps show
				s.Size = Vector3.new(p.Size.X / SEGS * 1.5, p.Size.Y, p.Size.Z)
				s.Anchored = true
				s.Parent = p.Parent
				table.insert(f.segs, s)
			end
			local t = Instance.new("Part")
			t.Name, t.Color, t.Material = "TalkMouth", Color3.fromRGB(40, 10, 10), Enum.Material.SmoothPlastic
			t.Size = Vector3.new(p.Size.X * 0.7, p.Size.X * 0.6, p.Size.Z * 0.6)
			t.Anchored, t.CanCollide, t.CanQuery, t.CanTouch, t.CastShadow = true, false, false, false, false
			t.Transparency = 1
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = t
			t.Parent = p.Parent
			f.talk, f.talkMesh = t, mesh
			free(p)
		end
	end
	table.sort(f.orbs, function(a, b)
		return a.eye.X > b.eye.X -- his right is your left
	end)
	for _, p in if #f.orbs > 0 then m:GetDescendants() else {} do
		if mine(p) and (p.Name == "Main Lid" or p.Name == "Secondary Lid") then
			free(p)
			local rest = body.CFrame:ToObjectSpace(p.CFrame)
			local eye = nearestEye(rest.Position).at
			for _, o in f.orbs do
				if o.eye == eye then
					local off = eye:ToObjectSpace(rest)
					table.insert(o.lids, { part = p, rest = off.Rotation, eye = eye, size = p.Size, shut = p.Size, hides = true, emotes = true, lower = false, side = math.sign(off.Y), at = 0 })
				end
			end
		end
	end
	body:GetAttributeChangedSignal("Hurt"):Connect(function()
		f.hurtAt = os.clock()
	end)
	return f
end

-- A rotation about the eye's centre, in the eye's own axes (upright on the model, unlike the tilted Body).
local function aboutEye(eye: CFrame, rot: CFrame): CFrame
	return eye * rot * eye:Inverse()
end

-- A cluster of eyes, on a Body at `cf`: where each looks, how wide its pupil is, and the wave of a blink.
local function poseOrbs(f: Face, cf: CFrame, now: number, dt: number, fighting: boolean, parts: { BasePart }, cframes: { CFrame })
	if now - f.blinkAt > BLINK.shut + BLINK.hold + BLINK.open + CLUSTER.wave * (#f.orbs - 1) then
		f.blinkAt = now + (if math.random() < BLINK.twice then 0.06 else BLINK.every + math.random() * BLINK.vary)
	end
	local held = f.body:GetAttribute("Pupils")
	if type(held) == "number" then
		f.roundTo = math.clamp(held, 0, 1)
	elseif fighting then
		f.roundTo = 0
	elseif now > f.roundAt then
		f.roundTo = if f.roundTo > 0 then 0 else 1
		f.roundAt = now + 2.5 + math.random() * 3.5
	end
	f.round += (f.roundTo - f.round) * math.min(1, dt * 3.5)
	for i, o in f.orbs do
		if o.main and f.watch then
			o.to = Vector2.new(-math.clamp(f.watch.X / LOOK_YAW, -1, 1), math.clamp(f.watch.Y / LOOK_PITCH, -1, 1))
		elseif now > o.nextAt then
			local glances = not o.main or not fighting and math.random(CLUSTER.glance) == 1
			o.to = if glances then Vector2.new(math.random() * 2 - 1, math.random() * 2 - 1) else Vector2.zero
			o.nextAt = now + (if o.main and glances then 0.7 else 0.4 + math.random() * 2.2)
		end
		o.look += (o.to - o.look) * math.min(1, dt * 18)
		local blink = shutAt(now - f.blinkAt - (i - 1) * CLUSTER.wave)
		local shut = math.max(blink, if f.pose.close > 0.02 then f.pose.close else 0)

		local w, h = o.half.X, o.half.Y
		local x, y = o.look.X * CLUSTER.roam.X, o.look.Y * CLUSTER.roam.Y
		local slit, dot = CLUSTER.slit, CLUSTER.dot * w / h
		local wide = slit.X + (CLUSTER.dot - slit.X) * f.round
		local room = CLUSTER.hole.Y * math.sqrt(math.max(0, 1 - (math.abs(x) + wide * 0.3) / CLUSTER.hole.X)) - math.abs(y) -- to the corners of the eye, from there
		local tall = math.min(slit.Y * (dot / slit.Y) ^ f.round, room)
		o.pupil.Size = Vector3.new(wide * w * 2, tall * h * 2, o.pupil.Size.Z)
		table.insert(parts, o.pupil)
		table.insert(cframes, cf * o.eye * CFrame.new(x * w, y * h, -bulge(x, y) * o.half.Z + 0.025 * blink) * CFrame.Angles(0, -x * 0.7, 0)) -- (it draws in as the lids reach it)

		for _, l in o.lids do
			if shut ~= l.at then
				l.at = shut
				l.part.Transparency = if shut > 0 then 0 else 1
				if shut > 0 then
					l.part.Size = Vector3.new(l.size.X * shut * (2 - shut), l.size.Y * shut, bulge(0, l.size.Y * (1 - shut) / h) * o.half.Z + CLUSTER.over)
				end
			end
			table.insert(parts, l.part)
			local off = (l.size - l.part.Size / 2) * l.side -- its outer edge stays put
			table.insert(cframes, cf * o.eye * (l.rest + Vector3.new(0, off.Y, -l.part.Size.Z / 2)))
		end
	end
end

-- Poses the face for this frame on a Body at `cf`, adding its parts to BulkMoveTo's lists.
function BugFace.pose(f: Face, cf: CFrame, now: number, dt: number, fighting: boolean, parts: { BasePart }, cframes: { CFrame })
	-- Pick the face: an attribute wins, then hurt, then fighting, then idle moods.
	local name = f.body:GetAttribute("Face")
	if type(name) ~= "string" or not FACES[name] then
		if now - f.hurtAt < 0.6 then
			name = "squint"
		elseif fighting then
			name = "scowl"
		else
			if now > f.idleUntil then
				f.idle = if #f.orbs > 0 then "neutral" else IDLE[math.random(#IDLE)] -- (a cluster only wakes, wanders and blinks)
				f.idleUntil = now + 2 + math.random() * 4
			end
			name = f.idle
		end
	end
	local target = FACES[name :: string]
	local k = math.min(1, dt * 12)
	local p = f.pose
	for _, key in KEYS do
		(p :: any)[key] += ((target :: any)[key] - (p :: any)[key]) * k
	end

	-- Pupils dart to a new spot now and then; in a fight they hold straight ahead.
	if f.watch then
		f.lookTo = Vector2.new(math.clamp(f.watch.X, -LOOK_YAW, LOOK_YAW), math.clamp(f.watch.Y, -LOOK_PITCH, LOOK_PITCH))
	elseif fighting then
		f.lookTo = Vector2.zero
	elseif now > f.lookAt then
		f.lookTo = Vector2.new((math.random() * 2 - 1) * LOOK_YAW, (math.random() * 2 - 1) * LOOK_PITCH)
		f.lookAt = now + 0.6 + math.random() * 2
	end
	f.look += (f.lookTo - f.look) * math.min(1, dt * 25)
	local roll = CFrame.Angles(f.look.Y, f.look.X, 0) -- + pitch looks up, + yaw looks to the model's left
	if #f.lids > 0 then
		if now - f.blinkAt > BLINK.shut + BLINK.hold + BLINK.open then
			f.blinkAt = now + (if math.random() < BLINK.twice then 0.06 else BLINK.every + math.random() * BLINK.vary)
		end
		local blink = shutAt(now - f.blinkAt)
		for _, b in f.lids do
			local at
			local shut, tilt = blink, 0
			if b.emotes then
				local close = if b.lower then p.lower else p.close
				if close > 0.02 then -- (it eases to nothing, but never gets there)
					shut += (if b.hides then PEEK + (1 - PEEK) * close else close) * (1 - blink)
				end
				tilt = if b.lower then 0 else p.tilt * LID_TILT * b.side * (1 - blink)
			end
			if b.rolls then
				local off = b.eye:ToObjectSpace(b.rest)
				at = b.eye * CFrame.Angles(0, 0, tilt) * CFrame.Angles(-b.rolls * shut, 0, 0) * (off.Rotation + off.Position * (if b.hides then 1 else 1 + BLINK.swell * shut)) -- (hidden, it's as big as it need be all along)
			else
				at = b.rest.Rotation + b.rest.Position:Lerp(b.eye.Position, shut)
			end
			if shut ~= b.at then
				b.at = shut
				b.part.Size = b.size:Lerp(b.shut, shut)
				if b.hides then
					b.part.Transparency = if shut > 0 then 0 else 1
				end
			end
			table.insert(parts, b.part)
			table.insert(cframes, cf * at)
		end
		f.shut = blink
	end
	for _, b in f.brows do
		table.insert(parts, b.part)
		table.insert(cframes, cf * b.pivot * CFrame.Angles(p.raise + p.cock * b.side, 0, (p.tilt - b.tilt) * b.side) * b.off)
	end
	for _, b in f.pupils do
		local rest = if f.shut > 0 then b.rest + (b.eye.Position - b.rest.Position) * f.sink * f.shut else b.rest
		table.insert(parts, b.part)
		table.insert(cframes, cf * aboutEye(b.eye, roll) * rest)
	end

	if #f.orbs > 0 then
		poseOrbs(f, cf, now, dt, fighting, parts, cframes)
	end

	local mouth = f.mouth
	if mouth and f.talk and f.talkMesh then
		local till = f.body:GetAttribute("TalkUntil")
		local talking = till ~= nil and till > workspace:GetServerTimeNow()
		if talking ~= f.talking then
			f.talking = talking
			f.talk.Transparency = if talking then 0 else 1
			for _, s in f.segs do
				s.Transparency = if talking then 1 else 0
			end
		end
		if talking then
			-- Chatter: a fast open-and-shut with a slower swell, so it doesn't look like a metronome.
			local open = 0.15 + 0.85 * math.abs(math.sin(now * 13 + f.seed)) * (0.6 + 0.4 * math.sin(now * 5.3 + f.seed))
			f.talkMesh.Scale = Vector3.new(1, open, 1)
			table.insert(parts, f.talk)
			table.insert(cframes, cf * mouth)
		else
			if math.abs(p.curve - f.segCurve) + math.abs(p.slant - f.segSlant) > 0.01 then -- a settled mouth keeps its shape
				f.segCurve, f.segSlant = p.curve, p.slant
				local half, amp = f.mouthW / 2, f.mouthW * 0.3
				for i = 1, SEGS do
					local x0, x1 = -1 + 2 * (i - 1) / SEGS, -1 + 2 * i / SEGS
					local y0, y1 = mouthY(p, x0) * amp, mouthY(p, x1) * amp
					local mx, my = (x0 + x1) / 2 * half, (y0 + y1) / 2
					f.segAt[i] = mouth * CFrame.new(mx, my, 0) * CFrame.Angles(0, 0, math.atan2(y1 - y0, (x1 - x0) * half))
				end
			end
			for i, s in f.segs do
				table.insert(parts, s)
				table.insert(cframes, cf * f.segAt[i])
			end
		end
	end
end

return BugFace
