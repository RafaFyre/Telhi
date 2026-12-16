-- Bug faces, posed each frame by BugAnim for models that have them. Eyelids close (squint), tilt (glare) and flatten
-- (bending their edge straighter); pupils look around; the mouth line curves (smile, frown) and slants (smirk,
-- scowl); a round mouth opens and shuts in its place while talking. A model needs an Eye per side; each Pupil, any
-- part named "... Eyelid", and Mouth are optional, each going with the nearest Eye.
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

-- The mouth's height at x (-1 left corner .. 1 right), in units of its bend.
local function mouthY(p: Pose, x: number): number
	return p.curve * x * x + p.slant * x
end
assert(mouthY(FACES.smile, -1) > 0 and mouthY(FACES.smile, 1) > 0 and mouthY(FACES.smile, 0) == 0, "smile lifts both corners")
assert(mouthY(FACES.smirk, -1) == 0 and mouthY(FACES.smirk, 1) > 0, "smirk lifts one corner")

type Bit = { part: BasePart, rest: CFrame, eye: CFrame }
export type Face = {
	body: BasePart,
	pupils: { Bit },
	lids: { Bit & { side: number, size: Vector3, height: number } },
	mouth: CFrame?,
	mouthW: number,
	segs: { BasePart },
	talk: BasePart?,
	talkMesh: SpecialMesh?,
	talking: boolean,
	pose: Pose,
	look: Vector2,
	lookTo: Vector2,
	lookAt: number,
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

function BugFace.new(m: Model, body: BasePart): Face?
	local eyes = {}
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") and p.Name == "Eye" then
			table.insert(eyes, body.CFrame:ToObjectSpace(p.CFrame))
		end
	end
	if #eyes == 0 then
		return nil
	end
	local function nearestEye(at: Vector3): CFrame
		local best, d = eyes[1], math.huge
		for _, e in eyes do
			local dd = (e.Position - at).Magnitude
			if dd < d then
				best, d = e, dd
			end
		end
		return best
	end
	local f: Face = {
		body = body, pupils = {}, lids = {}, mouth = nil, mouthW = 0, segs = {}, talking = false,
		pose = table.clone(FACES.neutral), look = Vector2.zero, lookTo = Vector2.zero, lookAt = 0,
		idle = "neutral", idleUntil = 0, hurtAt = -math.huge, seed = math.random() * 100,
	}
	for _, p in m:GetDescendants() do
		if not p:IsA("BasePart") then
			continue
		end
		local rest = body.CFrame:ToObjectSpace(p.CFrame)
		if p.Name == "Pupil" then
			free(p)
			table.insert(f.pupils, { part = p, rest = rest, eye = nearestEye(rest.Position) })
		elseif p.Name:find("Eyelid") then
			free(p)
			local eye = nearestEye(rest.Position)
			-- Height of the lid's centre above the eye's, so flattening can keep its lower edge where it was.
			local height = eye:ToObjectSpace(rest).Position.Y
			table.insert(f.lids, { part = p, rest = rest, eye = eye, side = math.sign(eye.Position.X), size = p.Size, height = height })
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
	for _, key in KEYS do
		(f.pose :: any)[key] += ((target :: any)[key] - (f.pose :: any)[key]) * k
	end
	local p = f.pose

	-- Pupils dart to a new spot now and then; in a fight they hold straight ahead.
	if fighting then
		f.lookTo = Vector2.zero
	elseif now > f.lookAt then
		f.lookTo = Vector2.new((math.random() * 2 - 1) * LOOK_YAW, (math.random() * 2 - 1) * LOOK_PITCH)
		f.lookAt = now + 0.6 + math.random() * 2
	end
	f.look += (f.lookTo - f.look) * math.min(1, dt * 25)
	local roll = CFrame.Angles(f.look.Y, f.look.X, 0) -- + pitch looks up, + yaw looks to the model's left
	for _, b in f.pupils do
		table.insert(parts, b.part)
		table.insert(cframes, cf * aboutEye(b.eye, roll) * b.rest)
	end

	for _, l in f.lids do
		-- Roll down over the eye (- about X sends the lid's front edge down), and drop the inner corner by rolling
		-- about the forward axis toward the outer side, which the rest pose already does a little.
		local rot = CFrame.Angles(0, 0, l.side * p.tilt) * CFrame.Angles(-p.close, 0, 0)
		local h = l.size.Y * p.flat
		if math.abs(l.part.Size.Y - h) > 0.005 then
			l.part.Size = Vector3.new(l.size.X, h, l.size.Z)
		end
		-- Flattening shrinks the lid about its centre; slide it down so its lower edge stays put.
		local drop = CFrame.new(0, -(l.size.Y - h) / 2, 0)
		table.insert(parts, l.part)
		table.insert(cframes, cf * aboutEye(l.eye, rot) * l.rest * drop)
	end

	local mouth = f.mouth
	if mouth and f.talk and f.talkMesh then
		local talking = (f.body:GetAttribute("TalkUntil") or 0) > workspace:GetServerTimeNow()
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
			local half, amp = f.mouthW / 2, f.mouthW * 0.3
			for i, s in f.segs do
				local x0, x1 = -1 + 2 * (i - 1) / SEGS, -1 + 2 * i / SEGS
				local y0, y1 = mouthY(p, x0) * amp, mouthY(p, x1) * amp
				local mx, my = (x0 + x1) / 2 * half, (y0 + y1) / 2
				table.insert(parts, s)
				table.insert(cframes, cf * mouth * CFrame.new(mx, my, 0) * CFrame.Angles(0, 0, math.atan2(y1 - y0, (x1 - x0) * half)))
			end
		end
	end
end

return BugFace
