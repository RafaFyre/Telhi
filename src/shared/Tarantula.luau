-- The Spider Conclave's Lobby Beasts, Tarantula Morning and Tarantula Night: the animal under the Adult Shellrazer's towers.
-- Shellrazer.build(true, nil, lobby, false, nil, nil, name) puts the two together, for the hub and for battle, where the
-- Conclave's armies bring them (Sides.luau's beasts). Same units and axes: ten studs each, nose down -Z, feet on y = 0. The
-- meshes come from tools/tarantulas.py, which reads LEGS to pose its pictures.
local Tarantula = {}

Tarantula.kinds = { ["Tarantula Morning"] = "TarantulaMorning", ["Tarantula Night"] = "TarantulaNight" } -- to its key in TarantulaBounds
Tarantula.TOP = 14.73 -- the howdah's floor, just under the towers' beams

local V, C, A = Vector3.new, CFrame.new, CFrame.Angles
local sin, cos, pi = math.sin, math.cos, math.pi

-- Each pair, front to back: the hip's x (out to the side), y and z; where the toe stands, x and z; its length and its thickness.
local LEGS = {
	{ 3.3, 9.3, -7.0, 14.6, -13.6, 1.0, 1.0 },
	{ 3.9, 9.2, -5.0, 17.0, -6.2, 0.98, 0.98 },
	{ 4.0, 9.2, -2.9, 16.6, 2.6, 0.94, 0.95 },
	{ 3.6, 9.2, -1.0, 13.6, 13.2, 1.06, 1.0 },
	{ 2.5, 9.2, -8.6, 5.4, -13.5, 0.6, 0.78 }, -- the feelers by the jaws
}
local FEMUR, SHANK, FOOT = 8, 9.6, 8.2 -- hip to knee, knee to ankle, ankle to toe
local ANKLE = { back = 4.6, up = 6.79 } -- the ankle from the toe
assert(math.abs(ANKLE.back ^ 2 + ANKLE.up ^ 2 - FOOT ^ 2) < 0.1, "the foot is as long as its mesh")
local BRACE = V(-1.4, 0, 5.8) -- how far the back leg on the bridge's side stretches back, to let the boarding bridge down over its thigh
local STRIDE = 5 -- units walked per cycle
local STANCE = 0.62 -- the share of it a foot is down

-- Every moving piece -> its mesh, and how much longer (z) and thicker (x, y) than it.
Tarantula.pieces = {}
for _, id in { "body", "tail", "howdah", "jaw-1", "jaw1" } do
	Tarantula.pieces[id] = { mesh = id, scale = V(1, 1, 1) }
end
for i, l in LEGS do
	for _, side in { "L", "R" } do
		for _, mesh in { "hip", "shin", "foot" } do
			Tarantula.pieces[mesh .. side .. i] = { mesh = mesh, scale = V(l[7], l[7], l[6]) }
		end
	end
end

-- Plain parts: the howdah's floor, always, to walk on; and the animal, seen only when its meshes didn't load. put(group,
-- name, size, cframe, color, solid, ball)
function Tarantula.parts(put, name: string)
	local night = name == "Tarantula Night"
	local fur = if night then Color3.fromRGB(35, 36, 42) else Color3.fromRGB(51, 38, 31)
	local shell = if night then Color3.fromRGB(38, 52, 61) else Color3.fromRGB(138, 122, 102)
	local wood = Color3.fromRGB(147, 85, 43)
	-- (front, middle and back of tools/tarantulas.py's FLOOR)
	for _, f in { { -4.875, 2.95, 1.75 }, { 0.025, 6.85, 5.35 }, { 5.15, 3.4, 1.95 } } do
		put("howdah", "Howdah", V(2 * f[3], 0.35, f[2]), C(0, Tarantula.TOP - 0.175, f[1]), wood, true)
	end
	put("body", "Body", V(9.2, 4.4, 10.4), C(0, 10.1, -4.5), shell, true, true)
	put("tail", "Abdomen", V(10.6, 8.8, 13), C(0, 9.8, 6), fur, true, true)
	for _, s in { -1, 1 } do
		put("jaw" .. s, "Jaw", V(2.4, 3.6, 4), C(s * 1.2, 8.7, -11), fur, false, true)
	end
	for i, l in LEGS do
		for _, side in { "L", "R" } do
			for _, seg in { { "hip", FEMUR, 2 }, { "shin", SHANK, 1.6 }, { "foot", FOOT, 1.2 } } do
				put(seg[1] .. side .. i, "Leg", V(seg[3] * l[7], seg[3] * l[7], seg[2] * l[6]), C(0, 0, -seg[2] / 2 * l[6]), fur)
			end
		end
	end
end

-- Sets every piece's place in `motions`. body: the towers' sway; phase: radians, a full turn each STRIDE; moving: 0 to 1. deployed: how far
-- down the boarding bridge is, 0 to 1; it starts to fall at a quarter. flank: the side it's on, -1 (left) or 1.
function Tarantula.pose(motions, body: CFrame, distance: number, time: number, moving: number, deployed: number?, flank: number?)
	local breath = sin(time * 1.5)
	motions.body, motions.howdah = body, body
	motions.tail = body * C(0, 9.6, 0) * A(0.012 * breath + 0.02 * moving * sin(distance / STRIDE * 2 * pi), 0.02 * sin(time * 0.6), 0) * C(0, -9.6, 0)
	for _, s in { -1, 1 } do -- the jaws work against each other now and then
		local work = math.max(0, sin(time * 0.45)) ^ 4 * sin(time * 5 + s)
		motions["jaw" .. s] = body * C(s * 1.2, 9.8, -9.2) * A(0.07 * work, 0, 0) * C(-s * 1.2, -9.8, 9.2)
	end
	for i, l in LEGS do
		local k = l[6]
		for _, side in { "L", "R" } do
			local s = if side == "L" then -1 else 1
			local toe = V(s * l[4], 0.3 * l[7], l[5]) -- its middle: half as thick over the ground
			if i == 5 then -- the feelers tap the ground ahead by turns
				toe += V(0, 1.1 * math.max(0, sin(time * 2.1 + s * pi / 2)) ^ 3, 0)
			else
				if i == 4 and s == (flank or -1) then
					local step = math.min(1, (deployed or 0) * 4)
					toe += V(-s * BRACE.X, 0, BRACE.Z) * step + V(0, 2 * sin(pi * step), 0)
				end
				-- Legs next to each other, and across, take turns: four always stand. A foot that's down stays put on the road.
				local p = (distance / STRIDE + (i + (if s > 0 then 1 else 0)) % 2 * 0.5 + i * 0.04) % 1
				local reach = STRIDE * STANCE / 2
				if p < STANCE then
					toe += V(0, 0, (p * STRIDE - reach) * moving)
				else
					local swing = (p - STANCE) / (1 - STANCE)
					toe += V(0, 2.2 * sin(pi * swing) * moving, reach * cos(pi * swing) * moving)
				end
			end
			local hip = body * V(s * l[1], l[2], l[3])
			local out = vector.normalize(V(toe.X - hip.X, 0, toe.Z - hip.Z))
			local ankle = toe - out * (ANKLE.back * k) + V(0, ANKLE.up * k, 0)
			local d = ankle - hip
			local far = vector.magnitude(d)
			local a, b = FEMUR * k, SHANK * k
			local along = (a * a - b * b + far * far) / (2 * far)
			local up = vector.normalize(V(0, 1, 0) - d * (d.Y / (far * far)))
			local knee = hip + d * (along / far) + up * math.sqrt(math.max(0, a * a - along * along))
			motions["hip" .. side .. i] = CFrame.lookAt(hip, knee)
			motions["shin" .. side .. i] = CFrame.lookAt(knee, ankle)
			motions["foot" .. side .. i] = CFrame.lookAt(ankle, toe)
		end
	end
end

return Tarantula
