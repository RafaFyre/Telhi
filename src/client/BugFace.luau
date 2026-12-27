-- Bug faces, posed each frame by BugAnim for models that have them. Pupils look around; the mouth line curves (smile,
-- frown) and slants (smirk, scowl); a round mouth opens and shuts in its place while talking. A model needs an Eye per
-- side; each Pupil and Mouth are optional, a Pupil going with the nearest Eye.
-- Bugs with a walk of their own (BugAnim) blink: a ball lid swells down over the eyeball, so it can't clip through it,
-- and a lid shaped round the eyeball (it has a Joint) rolls down over it. A lid with a Roll (a number: radians, + down,
-- - up, a lower lid's) is hidden inside the head, unseen, until it rolls over the eye (Axe Mouse's). On other models the lids stay welded where the
-- model puts them. Faces don't move them: each face's close/tilt/flat below are unused.
-- Other code can drive a face through attributes on the bug's Body:
--   Face = "smile" | "smirk" | "frown" | "scowl" | "glare" | "squint" | "neutral"   holds that face until cleared
--   TalkUntil = workspace:GetServerTimeNow() + seconds                               talks until then
--   Hurt (BugView bumps it on each hit)                                              squints for a moment
-- Otherwise it scowls while fighting and idles neutral, with the odd smirk or smile.
local BugFace = {}

-- close: radians the lid rolls down over the eye. tilt: radians its inner corner drops (glare; - is sad).
-- flat: lid height vs rest; lower is a straighter edge. curve: mouth corners up (+) or down (-).
-- slant: right corner up, left down (with curve = slant, the left corner stays put: a smirk).
type Pose = { close: number, tilt: number, flat: number, curve: number, slant: number }
local FACES: { [string]: Pose } = {
	neutral = { close = 0, tilt = 0, flat = 1, curve = 0, slant = 0 },
	smile = { close = 0.1, tilt = -0.15, flat = 0.85, curve = 1, slant = 0 },
	smirk = { close = 0.25, tilt = 0.05, flat = 0.85, curve = 0.5, slant = 0.5 },
	frown = { close = 0.1, tilt = -0.25, flat = 1, curve = -1, slant = 0 },
	scowl = { close = 0.35, tilt = 0.3, flat = 0.75, curve = -0.6, slant = -0.4 },
	glare = { close = 0.45, tilt = 0.35, flat = 0.7, curve = -0.2, slant = 0 },
	squint = { close = 0.65, tilt = 0.1, flat = 0.6, curve = -0.5, slant = 0 },
}
local IDLE = { "neutral", "neutral", "smirk", "smile" }
local KEYS = { "close", "tilt", "flat", "curve", "slant" }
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

-- The mouth's height at x (-1 left corner .. 1 right), in units of its bend.
local function mouthY(p: Pose, x: number): number
	return p.curve * x * x + p.slant * x
end
assert(mouthY(FACES.smile, -1) > 0 and mouthY(FACES.smile, 1) > 0 and mouthY(FACES.smile, 0) == 0, "smile lifts both corners")
assert(mouthY(FACES.smirk, -1) == 0 and mouthY(FACES.smirk, 1) > 0, "smirk lifts one corner")

type Bit = { part: BasePart, rest: CFrame, eye: CFrame }
type Lid = { part: BasePart, rest: CFrame, eye: CFrame, size: Vector3, shut: Vector3, rolls: number?, hides: boolean } -- shut: its size when shut; rolls: how far (radians), if it does
export type Face = {
	body: BasePart,
	pupils: { Bit },
	lids: { Lid },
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
		if mine(p) and p.Name == "Eye" then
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
		body = body, pupils = {}, lids = {}, sink = BLINK.sink, shut = 0, blinkAt = os.clock() + math.random() * BLINK.vary, mouth = nil, mouthW = 0, segs = {}, segAt = {}, segCurve = math.huge, segSlant = math.huge, talking = false,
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
		elseif blinks and p.Name:find("Eyelid") then
			free(p)
			local eye, own = nearestEye(rest.Position), p:FindFirstChild("Roll") :: NumberValue?
			f.sink = if own then 0 else f.sink
			local rolls = if own then own.Value elseif p:FindFirstChild("Joint") then BLINK.roll * (if p.Name:find("Lower") then BLINK.lower else 1) else nil
			table.insert(f.lids, { part = p, rest = rest, eye = eye.at, size = p.Size, rolls = rolls, hides = own ~= nil,
				shut = if own then p.Size elseif rolls then p.Size * (1 + BLINK.swell) else eye.size * BLINK.cover })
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
	body:GetAttributeChangedSignal("Hurt"):Connect(function()
		f.hurtAt = os.clock()
	end)
	return f
end

-- A rotation about the eye's centre, in the eye's own axes (upright on the model, unlike the tilted Body).
local function aboutEye(eye: CFrame, rot: CFrame): CFrame
	return eye * rot * eye:Inverse()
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
				f.idle = IDLE[math.random(#IDLE)]
				f.idleUntil = now + 2 + math.random() * 4
			end
			name = f.idle
		end
	end
	local target = FACES[name :: string]
	local k = math.min(1, dt * 12)
	local p = f.pose
	p.curve += (target.curve - p.curve) * k -- only the mouth's: nothing draws the lids' (close, tilt, flat) yet
	p.slant += (target.slant - p.slant) * k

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
		local shut = shutAt(now - f.blinkAt)
		for _, b in f.lids do
			local at
			if b.rolls then
				local off = b.eye:ToObjectSpace(b.rest)
				at = b.eye * CFrame.Angles(-b.rolls * shut, 0, 0) * (off.Rotation + off.Position * (if b.hides then 1 else 1 + BLINK.swell * shut)) -- (hidden, it's as big as it need be all along)
			else
				at = b.rest.Rotation + b.rest.Position:Lerp(b.eye.Position, shut)
			end
			if shut ~= f.shut then
				b.part.Size = b.size:Lerp(b.shut, shut)
				if b.hides then
					b.part.Transparency = if shut > 0 then 0 else 1
				end
			end
			table.insert(parts, b.part)
			table.insert(cframes, cf * at)
		end
		f.shut = shut
	end
	for _, b in f.pupils do
		local rest = if f.shut > 0 then b.rest + (b.eye.Position - b.rest.Position) * f.sink * f.shut else b.rest
		table.insert(parts, b.part)
		table.insert(cframes, cf * aboutEye(b.eye, roll) * rest)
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
