-- The hog Lobby Beasts: War Boar, Warthog and two Cargo Pigs, under the Adult Shellrazer's towers. Used just as Tarantula.luau
-- is (Beasts.luau picks between them). Same units and axes: ten studs each, nose down -Z, feet on y = 0. The meshes come from
-- tools/hogs.py, which reads LEGS to pose its pictures.
local Hog = {}

Hog.kinds = { -- to its key in HogBounds
	["War Boar"] = "HogWarBoar", ["Warthog"] = "HogWarthog",
	["Black Cargo Pig"] = "HogBlackPig", ["Saddleback Cargo Pig"] = "HogSaddleback",
}
local TOP = 14.73 -- the howdah's floor, just under the towers' beams

local V, C, A = Vector3.new, CFrame.new, CFrame.Angles
local sin, cos, pi = math.sin, math.cos, math.pi

-- The front leg, then the back one: the hip's x (out to the side), y and z; where the hoof stands, x and z; hip to knee, knee
-- to ankle, ankle to ground.
local LEGS = {
	HogWarBoar = { { 2.8, 8.2, -5.7, 2.7, -6.2, 4.25, 3.05, 1.6 }, { 2.7, 8.6, 7.7, 2.6, 8.3, 5.0, 3.5, 1.6 } },
	HogWarthog = { { 2.6, 8.8, -5.5, 2.5, -6.0, 4.65, 3.25, 1.6 }, { 2.5, 9.0, 7.6, 2.4, 8.2, 5.2, 3.8, 1.6 } },
	HogBlackPig = { { 3.6, 6.3, -6.2, 3.5, -6.7, 3.25, 2.45, 1.5 }, { 3.5, 6.6, 7.8, 3.4, 8.2, 3.8, 2.7, 1.5 } },
	HogSaddleback = { { 3.1, 7.9, -5.8, 3.0, -6.3, 4.1, 3.0, 1.6 }, { 3.0, 8.3, 7.9, 2.9, 8.5, 4.8, 3.4, 1.6 } },
}
local STRIDE = 4.6 -- units walked per cycle
local STANCE = 0.66 -- the share of it a hoof is down
local MESHES = { { "arm", "cane", "hoof" }, { "ham", "shank", "trotter" } } -- each leg's, hip to ground
-- What turns with the head, and about where, by key: x (front), y
local NECK = { HogWarBoar = { 8.6, 10 }, HogWarthog = { 8.4, 10.4 }, HogBlackPig = { 8.8, 8.8 }, HogSaddleback = { 8.8, 10.2 } }
local EARS = { HogWarBoar = { 9.6, 12.3, 1.7 }, HogWarthog = { 9.0, 12.6, 1.7 }, HogBlackPig = { 9.8, 11.6, 2.4 }, HogSaddleback = { 10.2, 12.3, 1.8 } } -- an ear's root: x (front), y, out to the side

-- Every moving piece -> its mesh, and its size next to it.
Hog.pieces = {}
for _, id in { "body", "tail", "howdah", "head", "ear-1", "ear1" } do
	Hog.pieces[id] = { mesh = id, scale = V(1, 1, 1) }
end
for _, leg in MESHES do
	for _, mesh in leg do
		for _, side in { "L", "R" } do
			Hog.pieces[mesh .. side] = { mesh = mesh, scale = V(1, 1, 1) }
		end
	end
end

-- Plain parts: the howdah's floor, always, to walk on; and the animal, seen only when its meshes didn't load. put(group,
-- name, size, cframe, color, solid, ball)
local SKIN = {
	HogWarBoar = Color3.fromRGB(62, 50, 40), HogWarthog = Color3.fromRGB(112, 92, 74),
	HogBlackPig = Color3.fromRGB(44, 45, 52), HogSaddleback = Color3.fromRGB(168, 116, 68),
}
function Hog.parts(put, name: string)
	local key = Hog.kinds[name]
	local skin = SKIN[key]
	-- (front, middle and back of tools/beast_mesh.py's FLOOR)
	for _, f in { { -4.875, 2.95, 1.75 }, { 0.025, 6.85, 5.35 }, { 5.15, 3.4, 1.95 } } do
		put("howdah", "Howdah", V(2 * f[3], 0.35, f[2]), C(0, TOP - 0.175, f[1]), Color3.fromRGB(147, 85, 43), true)
	end
	put("body", "Body", V(8.6, 8.4, 20), C(0, 9.4, 1.5), skin, true, true)
	put("head", "Head", V(4.4, 4.6, 8), C(0, NECK[key][2] - 0.6, -12), skin, false, true)
	for i, leg in MESHES do
		local l = LEGS[key][i]
		for k, thick in { 2.2, 1.4, 1.5 } do
			for _, side in { "L", "R" } do
				put(leg[k] .. side, "Leg", V(thick, thick, l[5 + k]), C(0, 0, -l[5 + k] / 2), skin)
			end
		end
	end
end

-- Sets every piece's place in `motions`; as Tarantula.pose, but its legs keep clear of the bridge by themselves.
function Hog.pose(motions, body: CFrame, distance: number, time: number, moving: number, _deployed: number?, _flank: number?, name: string)
	local key = Hog.kinds[name]
	local turn = distance / STRIDE * 2 * pi
	motions.body, motions.howdah = body, body
	motions.tail = body * C(0, 10.6, 11.6) * A(0.05 * sin(time * 1.1), 0.35 * sin(time * 1.7) * math.max(0.25, sin(time * 0.5)), 0) * C(0, -10.6, -11.6)
	local n = NECK[key]
	local root = math.max(0, sin(time * 0.37)) ^ 6 -- now and then it lowers its snout and roots about
	local head = body * C(0, n[2], -n[1])
		* A(-0.2 * root + 0.035 * sin(turn * 2) * moving + 0.02 * sin(time * 1.5), 0.09 * sin(time * 0.43) + 0.05 * root * sin(time * 4), 0) * C(0, -n[2], n[1])
	motions.head = head
	local e = EARS[key]
	for _, s in { -1, 1 } do
		local flick = math.max(0, sin(time * 0.9 + s * 1.3)) ^ 12 * sin(time * 16)
		motions["ear" .. s] = head * C(s * e[3], e[2], -e[1]) * A(0.05 * sin(turn * 2) * moving, 0, s * 0.3 * flick) * C(-s * e[3], -e[2], e[1])
	end
	for i, leg in MESHES do
		local l = LEGS[key][i]
		for _, side in { "L", "R" } do
			local s = if side == "L" then -1 else 1
			-- Left back, left front, right back, right front: two or three hooves always stand. One that's down stays put on the road.
			local p = (distance / STRIDE + (if s > 0 then 0.5 else 0) + (if i == 1 then 0.75 else 0)) % 1
			local reach = STRIDE * STANCE / 2
			local toe, pitch = V(s * l[4], 0, l[5]), 0
			if p < STANCE then
				toe += V(0, 0, (p * STRIDE - reach) * moving)
			else
				local swing = (p - STANCE) / (1 - STANCE)
				toe += V(0, 1.1 * sin(pi * swing) * moving, reach * cos(pi * swing) * moving)
				pitch = 0.7 * sin(pi * swing) * moving
			end
			local hip = body * V(s * l[1], l[2], l[3])
			local ankle = toe + V(0, l[8], 0)
			local d = ankle - hip
			local far = math.min(vector.magnitude(d), l[6] + l[7] - 0.01)
			local along = (l[6] ^ 2 - l[7] ^ 2 + far * far) / (2 * far)
			d = vector.normalize(d)
			local bend = V(0, 0, if i == 1 then -1 else 1) -- the front knee bends forward, the hock back
			bend = vector.normalize(bend - d * vector.dot(bend, d))
			local knee = hip + d * along + bend * math.sqrt(math.max(0, l[6] ^ 2 - along * along))
			local nose = V(0, 0, -1)
			motions[leg[1] .. side] = CFrame.lookAt(hip, knee, nose)
			motions[leg[2] .. side] = CFrame.lookAt(knee, ankle, nose)
			motions[leg[3] .. side] = CFrame.lookAt(ankle, ankle + V(0, -cos(pitch), sin(pitch)), nose)
		end
	end
end

return Hog
