-- Whole-body animations baked frame by frame in Blender (tools/mauler_anims.py, "bake"), for a rig whose gait names them
-- (Walk.gaits' clips): idle, walk, run, three blows by turns (in step with Swings' three heavy moves) and a block, both
-- fists on the weapon. BugAnim lays them over its own pose, and takes that back for whatever they don't have: guns,
-- parries, executions, jumps.
-- shortcut: getting hit and dying are filmed but not here, as nothing in the game plays either; bake them once it does.
local Clips = {}

-- What moves as one, in the order of a baked frame's sixes: { where (thousandths of a stud), turn (axis times thousandths of a radian) },
-- in the space of the Body at rest.
local GROUPS = { "body", "head", "wing", "earr", "earl", "mace", "armr", "arml", "forer", "forel", "handr", "handl", "thighr", "thighl", "shinr", "shinl", "footr", "footl" }
local LEGS = 13 -- from here on
local BLEND = 0.15 -- seconds from one thing into the next

local decoded = {}
local function load(name: string)
	local data = decoded[name]
	if data then
		return data
	end
	data = { clips = {}, height = 0, strikes = nil }
	decoded[name] = data
	local baked = require(script.Parent.Poses[name]) :: any
	data.height, data.strikes, data.weapon = baked.height, baked.strikes, baked.weapon
	for clip, c in baked.clips do
		local frames = {}
		for _, row in c.frames do
			local pose = table.create(#GROUPS)
			for g = 1, #GROUPS do
				local i = g * 6 - 5
				local turn = Vector3.new(row[i + 3], row[i + 4], row[i + 5]) / 1000
				pose[g] = CFrame.new(row[i] / 1000, row[i + 1] / 1000, row[i + 2] / 1000)
					* (if turn.Magnitude > 1e-4 then CFrame.fromAxisAngle(turn.Unit, turn.Magnitude) else CFrame.identity)
			end
			table.insert(frames, pose)
		end
		data.clips[clip] = { fps = c.fps, loops = c.loops, frames = frames }
	end
	return data
end

local function at(clip, t: number): { CFrame }
	local n = #clip.frames
	local f = t * clip.fps
	f = if clip.loops then f % n else math.clamp(f, 0, n - 1)
	local i = math.min(math.floor(f), n - 1)
	local a, b, k = clip.frames[i + 1], clip.frames[if clip.loops then (i + 1) % n + 1 else math.min(i + 2, n)], f - i
	local out = table.create(#GROUPS)
	for g = 1, #GROUPS do
		out[g] = a[g]:Lerp(b[g], k)
	end
	return out
end

local function mix(a: { CFrame }, b: { CFrame }, k: number): { CFrame }
	if k <= 0 then return a elseif k >= 1 then return b end
	local out = table.create(#GROUPS)
	for g = 1, #GROUPS do
		out[g] = a[g]:Lerp(b[g], k)
	end
	return out
end

-- `over`, `k` of the way, on a body whose legs go their own way by `free` (0 to 1): from the hips up it's all `over`'s, hung on those legs.
local function lay(under: { CFrame }, over: { CFrame }, k: number, free: number, hips: Vector3): { CFrame }
	if k <= 0 then return under end
	local legs = k * (1 - free)
	local trunk = under[1]:Lerp(over[1], k)
	trunk = CFrame.new((under[1] * hips):Lerp(over[1] * hips, legs) - trunk.Rotation * hips) * trunk.Rotation
	local out = { trunk }
	for g = 2, #GROUPS do
		out[g] = if g < LEGS then trunk * under[1]:ToObjectSpace(under[g]):Lerp(over[1]:ToObjectSpace(over[g]), k) else under[g]:Lerp(over[g], legs)
	end
	return out
end

-- Seconds into a blow's own clip, `t` after it began: drawn back in whatever time there is, and landing `lands` seconds in.
local function drawn(s, t: number, lands: number, chained: boolean?): number
	local from = if chained then s.chain else s.from
	local swing = math.min(s.hit - s.wound, lands * 0.6)
	return if t < lands - swing then from + (s.wound - from) * t / (lands - swing)
		elseif t < lands then s.wound + (s.hit - s.wound) * (t - lands + swing) / swing
		else s.hit + t - lands
end

function Clips.new(name: string)
	return { data = load(name), on = nil, last = nil, from = nil, since = -math.huge, was = nil }
end

-- Which group each of the rig's parts goes with, and how it sits on that group's main part, the biggest it was baked by.
local function fit(c, a)
	local set, mains, hips, n = {}, {}, Vector3.zero, 0
	local function put(part: BasePart, rest: CFrame, group: string, main: boolean?)
		set[part] = { group = group, rest = rest }
		if main and (not mains[group] or part.Size.Magnitude > mains[group].size) then
			mains[group] = { rest = rest, size = part.Size.Magnitude }
		end
	end
	put(a.body, CFrame.identity, "body", true)
	for _, s in a.worn do
		put(s.part, s.rest, "body")
	end
	for _, s in a.rigid do
		local p, side = s.part, if s.rest.Position.X > 0 then "r" else "l"
		if p.Name == "Ear" or p.Name == "EarInner" then
			put(p, s.rest, "ear" .. side, p.Name == "Ear")
		elseif a.walk.wings[p] then
			put(p, s.rest, "wing", p.Name == "Cloak")
		elseif a.walk.head[p] then
			put(p, s.rest, "head", p.Name == "Head")
		else
			put(p, s.rest, "body")
		end
	end
	for _, l in a.chains do
		local side, leg = if l.pivot.X > 0 then "r" else "l", l.kind == "leg"
		if leg then
			hips, n = hips + l.pivot, n + 1
		end
		if l.upper then
			put(l.upper.part, l.upper.rest, (if leg then "thigh" else "arm") .. side, true)
		end
		for _, s in l.riders do
			put(s.part, s.rest, (if leg then "thigh" else "arm") .. side)
		end
		local low = (if leg then "shin" else "fore") .. side
		if l.lower then
			put(l.lower.part, l.lower.rest, low, true)
		end
		for _, s in l.extras do
			local p = s.part.Name
			if p == "Weapon" then
				put(s.part, s.rest, "mace", true)
			elseif p == "Hand" or p == "Finger" or p == "Foot" then
				put(s.part, s.rest, string.lower(p == "Foot" and p or "Hand") .. side, p ~= "Finger")
			else
				put(s.part, s.rest, low)
			end
		end
	end
	c.set, c.chains, c.hips, c.whole = {}, a.chains, hips / math.max(n, 1), true
	for i, g in GROUPS do
		if not mains[g] and g ~= "wing" then -- (not all have a cloak)
			c.whole = false -- (he's holding something else)
		end
		for part, s in set do
			if s.group == g and mains[g] then
				c.set[part] = { i, mains[g].rest:ToObjectSpace(s.rest) }
			end
		end
	end
	c.head = mains.head and mains.head.rest:Inverse()
end

-- Lays the clips over the pose BugAnim has in cframes[first ..]. s: { held (his weapon), walk, run (0 to 1), phase (steps, in turns), guard (0 to 1),
-- strike (1 to 3, or nil), into (seconds into it), lands (when it hits), chained (straight on from the last), off (something the clips don't have) }.
-- Returns where a face goes, if they have the head.
function Clips.pose(c, a, s, base: CFrame, now: number, dt: number, parts: { BasePart }, cframes: { CFrame }, first: number, faceCF: CFrame): CFrame
	if c.chains ~= a.chains then
		fit(c, a)
	end
	local to = if s.off or not c.whole or s.held ~= c.data.weapon then -1 else 1
	c.on = math.clamp((c.on or to) + to * dt / BLEND, 0, 1)
	if c.on == 0 then
		c.last, c.from = nil, nil
		return faceCF
	end
	local clips = c.data.clips
	local pose = mix(at(clips.idle, now + a.breath), mix(at(clips.walk, s.phase * #clips.walk.frames / clips.walk.fps), at(clips.run, s.phase * #clips.run.frames / clips.run.fps), s.run), s.walk)
	local blow = s.strike and c.data.strikes[s.strike]
	local t = if blow then drawn(blow, s.into, s.lands, s.chained) else 0
	local playing = if blow and s.into >= 0 and t < blow.to then a.swingAt else nil
	if playing then
		pose = lay(pose, at(clips[blow.clip], t), 1, s.walk, c.hips)
	end
	pose = lay(pose, at(clips.block, 0), s.guard, s.walk, c.hips)
	if playing ~= c.was then -- into a blow, out of it, or on to the next: from wherever he is
		c.was, c.from, c.since = playing, c.last, now
	end
	if c.from then
		local k = (now - c.since) / BLEND
		pose = mix(c.from, pose, k * k * (3 - 2 * k))
		c.from = if k >= 1 then nil else c.from
	end
	c.last = pose
	local scale = a.body.Size.Y / c.data.height
	local world = table.create(#GROUPS)
	for g = 1, #GROUPS do
		world[g] = base * (CFrame.new(pose[g].Position * scale) * pose[g].Rotation)
	end
	for i = first, #parts do
		local e = c.set[parts[i]]
		if e then
			cframes[i] = cframes[i]:Lerp(world[e[1]] * e[2], c.on)
		end
	end
	return faceCF:Lerp(world[2] * c.head, c.on)
end

do -- self-check: a blow is drawn back to begin with and lands on time, a creep's and a hero's; free legs carry the trunk by the hips
	local s = { from = 1, wound = 1.5, hit = 1.7, to = 3 }
	for _, lands in { 1, 0.34 } do
		assert(drawn(s, 0, lands) == 1 and math.abs(drawn(s, lands, lands) - 1.7) < 1e-9 and math.abs(drawn(s, lands + 0.2, lands) - 1.9) < 1e-9 and math.abs(drawn(s, lands - 1e-6, lands) - 1.7) < 1e-4, "a clip's blow lands on time")
	end
	local under, over, hips = table.create(#GROUPS, CFrame.identity), table.create(#GROUPS, CFrame.new(0, 0, -1) * CFrame.Angles(0, 1, 0)), Vector3.new(0, -1, 0.3)
	local out = lay(under, over, 1, 1, hips)
	assert((out[1] * hips - hips).Magnitude < 1e-4 and (out[LEGS].Position).Magnitude < 1e-4, "walking legs keep his hips")
	assert((lay(under, over, 1, 0, hips)[1].Position - over[1].Position).Magnitude < 1e-4, "standing, it's all the blow's")
end

return Clips
