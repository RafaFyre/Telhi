-- A war flag's flapping: a model's Banner strips (tools/build-ant.py), each hinged on the one before, in a wave that runs
-- down them from the Pole. Whoever carries it (BugAnim), or planted in the ground (Wind.client).
local Flag = {}

-- The wave: radians its strips turn at the crest, radians a second, and radians of wave per stud along it.
local FLAP = { turn = 0.4, rate = 6, wave = 1.75 }

-- strips: from the pole out, each one's half length, how far it turns, and how far behind the pole the wave is at it.
-- hoist: the first one's edge at the pole, facing straight down the flag. marks: the emblem's parts, on the strip `on`.
export type Flag = { hoist: CFrame, strips: { { part: BasePart, offset: CFrame, edge: Vector3, turn: number, behind: number } }, on: BasePart, marks: { { part: BasePart, rest: CFrame } } }

-- m's flag as it hangs now, measured from `space`; nil if it has none made of strips.
function Flag.new(m: Model, space: CFrame): Flag?
	local cloth = {}
	for _, p in m:GetChildren() do
		if p.Name == "Banner" and p:IsA("BasePart") then
			table.insert(cloth, p)
		end
	end
	local pole = m:FindFirstChild("Pole", true) :: BasePart?
	if #cloth < 2 or not pole then
		return nil
	end
	-- Parts from the server (a hero's, a planted flag's) come in any order: sort them from the pole out.
	local from = pole.Position
	table.sort(cloth, function(a, b)
		return (a.Position - from).Magnitude < (b.Position - from).Magnitude
	end)
	local scale = m:GetScale()
	local first, last = cloth[1], cloth[#cloth]
	local near, far = first.CFrame * Vector3.new(-first.Size.X / 2, 0, 0), last.CFrame * Vector3.new(last.Size.X / 2, 0, 0)
	local hoist = space:ToObjectSpace(CFrame.fromMatrix(near, (far - near).Unit, first.CFrame.YVector))
	local strips, along, widest, marks = {}, 0, first, {}
	for _, p in cloth do
		local half = p.Size.X / 2 - 0.02 * scale -- they overlap a little
		local span = FLAP.wave * half / scale -- a long strip spans more of the wave, so it turns less
		table.insert(strips, { part = p, offset = CFrame.new(half, 0, 0), edge = Vector3.new(half, 0, 0), turn = FLAP.turn * math.sin(span) / span, behind = FLAP.wave * (along + half) / scale })
		along += 2 * half
		widest = if p.Size.X > widest.Size.X then p else widest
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
	local hinge = space * flag.hoist
	local wave = now * FLAP.rate + phase
	for _, s in flag.strips do
		local strip = hinge * CFrame.Angles(0, s.turn * math.sin(wave - s.behind), 0) * s.offset
		table.insert(parts, s.part)
		table.insert(cframes, strip)
		if s.part == flag.on then
			for _, e in flag.marks do
				table.insert(parts, e.part)
				table.insert(cframes, strip * e.rest)
			end
		end
		hinge = hinge.Rotation + strip * s.edge
	end
end

return Flag
