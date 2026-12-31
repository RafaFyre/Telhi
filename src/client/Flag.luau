-- A war flag's flapping: a model's Banner strips (tools/build-ant.py), each hinged on the one before, in a wave that runs
-- down them from the Pole, streaming downwind (Wind.luau). Whoever carries it (BugAnim), or planted in the ground (Wind.client).
local Flag = {}
local Wind = require(game:GetService("ReplicatedStorage").Shared.Wind)

-- The wave: radians its strips turn at the crest, radians a second, and radians of wave per stud along it.
local FLAP = { turn = 0.4, rate = 6, wave = 1.75 }

-- strips: from the pole out, each one's half length, how far it turns, and how far behind the pole the wave is at it.
-- hoist: the first one's edge at the pole, facing straight down the flag. marks: the emblem's parts, on the strip `on`.
export type Flag = { hoist: CFrame, strips: { { part: BasePart, band: BasePart?, offset: CFrame, edge: Vector3, turn: number, behind: number } }, on: BasePart, marks: { { part: BasePart, rest: CFrame } }, hidden: boolean? }

-- m's flag as it hangs now, measured from `space`; nil if it has none. m: a model, or a hero's BackBanner (Heroes.buildBanner), a pole with its cloth in it.
function Flag.new(m: Instance, space: CFrame): Flag?
	local cloth = {}
	for _, p in m:GetChildren() do
		if (p.Name == "Banner" or p.Name == "BackCloth") and p:IsA("BasePart") then
			table.insert(cloth, p)
		end
	end
	local pole = (if m:IsA("BasePart") then m else m:FindFirstChild("Pole", true)) :: BasePart?
	if #cloth == 0 or not pole then
		return nil
	end
	-- Parts from the server (a hero's, a planted flag's) come in any order: sort them from the pole out.
	local from = pole.Position
	table.sort(cloth, function(a, b)
		return (a.Position - from).Magnitude < (b.Position - from).Magnitude
	end)
	local scale = m:GetAttribute("Waves") or (if m:IsA("Model") then m:GetScale() else 1) -- Waves: how many times the size of a carried one it was modelled (an outpost's)
	local first, last = cloth[1], cloth[#cloth]
	local near, far = first.CFrame * Vector3.new(-first.Size.X / 2, 0, 0), last.CFrame * Vector3.new(last.Size.X / 2, 0, 0)
	local hoist = space:ToObjectSpace(CFrame.fromMatrix(near, (far - near).Unit, first.CFrame.YVector))
	local strips, along, widest, marks = {}, 0, first, {}
	if #cloth == 1 then -- all one piece, maybe long along its Z: out from the pole to its middle, whichever way that is
		local out = first.Position - from
		out -= first.CFrame.YVector * out:Dot(first.CFrame.YVector)
		local half = out.Magnitude
		if half < 0.01 then
			return nil
		end
		hoist = space:ToObjectSpace(CFrame.fromMatrix(first.Position - out, out.Unit, first.CFrame.YVector))
		strips[1] = { part = first, offset = hoist:ToObjectSpace(space:ToObjectSpace(first.CFrame)), edge = Vector3.zero, turn = FLAP.turn, behind = FLAP.wave * half / scale }
		cloth = {}
	end
	for _, p in cloth do
		local half = p.Size.X / 2 - 0.02 * scale -- they overlap a little
		local span = FLAP.wave * half / scale -- a long strip spans more of the wave, so it turns less
		table.insert(strips, { part = p, offset = CFrame.new(half, 0, 0), edge = Vector3.new(half, 0, 0), turn = FLAP.turn * math.sin(span) / span, behind = FLAP.wave * (along + half) / scale })
		along += 2 * half
		widest = if p.Size.X > widest.Size.X then p else widest
	end
	for _, p in m:GetChildren() do
		if p.Name == "Band" and p:IsA("BasePart") then -- a stripe, a piece to each strip, lying right in it
			for _, s in strips do
				if (s.part.Position - p.Position).Magnitude < 0.05 then
					s.band = p
				end
			end
		end
	end
	-- An emblem on a Weld stays welded, to the strip it lies on, so it follows at no cost here. (Any other, a hero's or a
	-- planted flag's, is placed with that strip each frame instead.)
	for _, p in m:GetChildren() do
		if p.Name ~= "Mark" or not p:IsA("BasePart") then
			continue
		end
		local w, on = p:FindFirstChildOfClass("Weld"), widest.CFrame:ToObjectSpace(p.CFrame)
		if w then
			w.C0 = on
			w.Part0 = widest
		else
			table.insert(marks, { part = p, rest = on })
		end
	end
	return { hoist = hoist, strips = strips, on = widest, marks = marks }
end

-- Adds where each of its parts is at `now` to parts and cframes, `space` being where the one it was measured from is.
function Flag.pose(flag: Flag, space: CFrame, now: number, phase: number, parts: { BasePart }, cframes: { CFrame })
	local hinge = Wind.turn(space * flag.hoist)
	local wave = now * FLAP.rate + phase
	for _, s in flag.strips do
		local strip = hinge * CFrame.Angles(0, s.turn * math.sin(wave - s.behind), 0) * s.offset
		table.insert(parts, s.part)
		table.insert(cframes, strip)
		if s.band then
			table.insert(parts, s.band)
			table.insert(cframes, strip)
		end
		if s.part == flag.on then
			for _, e in flag.marks do
				table.insert(parts, e.part)
				table.insert(cframes, strip * e.rest)
			end
		end
		hinge = hinge.Rotation + strip * s.edge
	end
end

-- Your own hero's flag, just posed (from parts[first] on): unseen on this screen while its cloth is over the middle of it, or anywhere on it but blown at the camera. space: as in Flag.pose. Only
-- while the camera is on the hero (Custom): from the Strategic View or the map it's in nobody's way.
local CLEAR, AGAIN = 0.35, 0.5 -- of the way from the screen's middle to its edges: what's kept clear, and how far off it is before it's back (so it doesn't flicker as it flaps)
local CLOSE, OFF = 0.6, 0.75 -- of the pole's depth in the picture: what's close, and how far it must be before it's back
function Flag.keepClear(flag: Flag, cam: Camera, space: CFrame, parts: { BasePart }, cframes: { CFrame }, first: number)
	local hide = false
	if cam.CameraType == Enum.CameraType.Custom then
		local zone = if flag.hidden then AGAIN else CLEAR
		local close = (if flag.hidden then OFF else CLOSE) * -cam.CFrame:PointToObjectSpace(space * flag.hoist.Position).Z
		local tall = math.tan(math.rad(cam.FieldOfView) / 2)
		local wide = tall * cam.ViewportSize.X / math.max(1, cam.ViewportSize.Y)
		for i = first, #parts do
			local half = parts[i].Size / 2
			local left, right, low, high, near = math.huge, -math.huge, math.huge, -math.huge, math.huge
			for _, x in { -1, 1 } do
				for _, y in { -1, 1 } do
					local q = cam.CFrame:PointToObjectSpace(cframes[i] * Vector3.new(x * half.X, y * half.Y, x * half.Z))
					if q.Z < -0.1 then -- ahead of the camera
						local across, up = q.X / (-q.Z * wide), q.Y / (-q.Z * tall)
						left, right, low, high = math.min(left, across), math.max(right, across), math.min(low, up), math.max(high, up)
						near = math.min(near, -q.Z)
					end
				end
			end
			local reach = if near < close then 1 else zone
			if left < reach and right > -reach and low < reach and high > -reach then
				hide = true
				break
			end
		end
	end
	if hide or flag.hidden then
		for i = first, #parts do
			parts[i].LocalTransparencyModifier = if hide then 1 else 0
		end
	end
	flag.hidden = hide
end

return Flag
