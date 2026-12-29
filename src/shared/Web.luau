-- The Spider Lord's web shot, timed off Tobey Maguire's in No Way Home (youtube.com/watch?v=bbwiJtcR9Yg, 6.9 to 7.6 seconds): a thread straight out of the
-- skin inside his wrist, there almost at once, that bursts into a net where it hits. His arm's part in it is Moves.webs; BugAnim shoots it and calls Web.step.
local Web = {}

Web.SPEED = 300 -- studs a second: the clip's crosses about three times his height in an eighth of a second
Web.STUN = 2.5 -- seconds what it hits is stuck, and the net stays
local OPEN = 0.12 -- seconds the net takes to spread
local NET = 3.3 -- studs from its middle to its ends
local CUT = 0.35 -- seconds after it hits that he lets the thread go
local REEL = 0.15 -- and it takes to whip over to the net
local FADE = 0.4
local THREADS, BENDS, SPOKES, RINGS = 3, 8, 9, { 0.3, 0.6, 0.9 }
local WHITE = Color3.fromRGB(226, 226, 232)

local function rough(n: number): number -- 0 to 1, the same for the same n
	return math.sin(n * 127.1) * 43758.5453 % 1
end

-- Its strands t seconds after it left his wrist at `from` for `to`: { from, to, width } each, always as many. hold: how much longer he keeps the thread.
function Web.shape(t: number, from: Vector3, to: Vector3, seed: number, hold: number?): { { any } }
	local cut = CUT + (hold or 0)
	local out, way = {}, to - from
	local long, ahead = way.Magnitude, way.Unit
	local side = if math.abs(ahead.Y) > 0.99 then Vector3.xAxis else ahead:Cross(Vector3.yAxis).Unit
	local up = side:Cross(ahead)
	local since = t - long / Web.SPEED -- it hits at 0
	local tip = math.min(1, t * Web.SPEED / long)
	local tail = math.clamp((since - cut) / REEL, 0, 1)
	for i = 1, THREADS do
		local function at(k: number): Vector3
			local a = i / THREADS * 2 * math.pi + k * 9 + seed
			local wide = 0.13 * math.sin(math.pi * math.min(k * 4, 0.5)) + 0.5 * k ^ 8 -- twisted together from his wrist, apart just before the net
			local sag = 1.2 * math.clamp(since / cut, 0, 1) ^ 2 * 4 * k * (1 - k)
			return from + way * k + (side * math.cos(a) + up * math.sin(a)) * wide - Vector3.yAxis * sag
		end
		for j = 1, BENDS do
			local a, b = tail + (tip - tail) * (j - 1) / BENDS, tail + (tip - tail) * j / BENDS
			table.insert(out, { at(a), at(b), if tail >= 1 then 0 else 0.13 })
		end
	end
	local grown = 1 - (1 - math.clamp(since / OPEN, 0, 1)) ^ 2
	local function knot(i: number, r: number): Vector3 -- on spoke i, wrapped round what it hit
		i = (i - 1) % SPOKES + 1
		local a = (i + 0.5 * rough(i + seed)) / SPOKES * 2 * math.pi
		local far = NET * grown * r * (0.75 + 0.4 * rough(i * 3 + seed))
		return to + (side * math.cos(a) + up * math.sin(a)) * far + ahead * far * far * 0.11
	end
	for i = 1, SPOKES do
		local last = 0
		for _, r in { 0.35, 0.7, 1 } do
			table.insert(out, { knot(i, last), knot(i, r), 0.15 * grown })
			last = r
		end
		for n, r in RINGS do
			table.insert(out, { knot(i, r), knot(i + 1, r * (0.92 + 0.16 * rough(i + n * 7 + seed))), 0.09 * grown })
		end
	end
	return out
end

-- A web lying on the ground at `at`, `radius` wide each way (Webspinner's trap).
function Web.trap(at: Vector3, radius: number): Model
	local m = Instance.new("Model")
	m.Name = "WebTrap"
	local function knot(i: number, r: number): Vector3
		local a = i / SPOKES * 2 * math.pi
		return at + Vector3.new(math.cos(a), 0, math.sin(a)) * radius * r + Vector3.yAxis * 0.15
	end
	local function thread(a: Vector3, b: Vector3)
		local p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Material, p.Color = Enum.Material.Fabric, WHITE
		p.Size = Vector3.new(0.14, 0.14, (b - a).Magnitude + 0.1)
		p.CFrame = CFrame.lookAt((a + b) / 2, b)
		p.Parent = m
	end
	for i = 1, SPOKES do
		thread(at + Vector3.yAxis * 0.15, knot(i, 1))
		for _, r in RINGS do
			thread(knot(i, r), knot(i + 1, r))
		end
	end
	return m
end

local shots, folder = {}, nil :: Folder?

-- From `spinner`, a part of him it stays on until he lets go, to the point `to`, now.
function Web.shoot(spinner: BasePart, to: Vector3, now: number, hold: number?)
	if not folder then
		folder = Instance.new("Folder");
		(folder :: Folder).Name = "Webs";
		(folder :: Folder).Parent = workspace
	end
	local s = { spinner = spinner, from = spinner.Position, to = to, at = now, seed = now % 10 + #shots, parts = {}, hold = hold }
	for _ in Web.shape(0.01, s.from, to, s.seed) do
		local p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Material, p.Color, p.Transparency, p.Parent = Enum.Material.Fabric, WHITE, 1, folder
		table.insert(s.parts, p)
	end
	table.insert(shots, s)
end

function Web.step(now: number)
	for n = #shots, 1, -1 do
		local s = shots[n]
		local t = now - s.at
		local left = (s.to - s.from).Magnitude / Web.SPEED + Web.STUN + FADE - t
		if left <= 0 then
			for _, p in s.parts do
				p:Destroy()
			end
			table.remove(shots, n)
			continue
		end
		if s.spinner.Parent then
			s.from = s.spinner.Position
		end
		for i, line in Web.shape(math.max(t, 0.01), s.from, s.to, s.seed, s.hold) do
			local a, b, wide = line[1], line[2], line[3]
			local long, p = (b - a).Magnitude, s.parts[i]
			local shown = wide > 0.01 and long > 0.01
			p.Transparency = if shown then 1 - math.min(1, left / FADE) else 1
			if shown then
				p.Size = Vector3.new(wide, wide, long + wide * 0.5)
				p.CFrame = CFrame.lookAt((a + b) / 2, b)
			end
		end
	end
end

do -- self-check: out of his wrist, there on time, the net spread after, always as many strands
	local from, to = Vector3.zero, Vector3.new(0, 0, -30)
	local early, late = Web.shape(0.05, from, to, 1), Web.shape(0.1 + OPEN, from, to, 1)
	assert(#early == #late and early[1][1].Magnitude < 1e-3 and math.abs(early[BENDS][2].Z + 15) < 0.1, "half way there")
	assert(early[#early][3] == 0 and late[#late][3] > 0.08 and math.abs(late[BENDS][2].Z + 30) < 0.1, "a net once it hits")
end

return Web
