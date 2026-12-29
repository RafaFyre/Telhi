-- Who rides each kind of dragonfly (Rafa, 2026-12-28) and what he is fitted with: the Gunship's minigun, the Fighter's two harness guns, the Dive
-- Bomber's bomb belt, the Dropship's benches. Units.build puts them on the saddled model (tools/build-dragonfly.py), which has Seat 1 to 3 and Ankle 1
-- to 3 in its Body, front to back, and a Grip. Dragonfly.luau moves them all.
-- All in the Body's space: +X his right, facing -Z, in studs. A seat's hands and a gun's grip are measured from the seat, before he turns.
local Gear = require(script.Parent.Gear)
local Mace = require(script.Parent.Mace)

local Crew = {}

local C, A, v = CFrame.new, CFrame.Angles, Vector3.new
local pi = math.pi
local STEEL, IRON, HIDE, LEATHER = Color3.fromRGB(104, 108, 112), Color3.fromRGB(44, 46, 50), Color3.fromRGB(100, 62, 26), Color3.fromRGB(150, 98, 38)
local BRASS, OLIVE, RED, YELLOW = Color3.fromRGB(196, 150, 60), Color3.fromRGB(70, 76, 52), Color3.fromRGB(150, 40, 32), Color3.fromRGB(226, 184, 44)

-- seat: 1 to 3, or at: a place of its own (then foot is where its right foot goes, from there). face: which way it sits, radians, + to his left;
-- twist: how far it turns at the hips from that. right, left: what its hands reach for; grip: the reins.
-- guns: weapon and size; at: its grip; by: the rider (as listed) whose hands are on it, which it turns with; none: it's fixed to him. tail: the rear gunner's.
-- free: how far it swings and tips to follow what it's shot at, radians. fold, lift, beat: how his legs hang and his wings beat (Dragonfly.pose).
type Seat = { seat: number?, at: Vector3?, foot: Vector3?, face: number?, twist: number?, right: Vector3?, left: Vector3?, grip: boolean? }
type Gun = { weapon: string, size: number, at: CFrame, by: number?, tail: boolean?, free: Vector2 }

local PILOT: Seat = { seat = 1, grip = true }
local REAR: Seat = { seat = 3, face = pi, right = v(0.05, 1.02, -0.68), left = v(-0.06, 1.1, -1.1) }
local function rearGun(by: number): Gun
	return { weapon = "MG4", size = 1, at = C(0, 1.12, -0.7), by = by, tail = true, free = Vector2.new(0.7, 0.4) }
end

local function both(rows: { any }): { any } -- each on his right, and again on his left
	for i = 1, #rows do
		local r = table.clone(rows[i])
		local p, x, y, z = r.at.Position, r.at.XVector, r.at.YVector, r.at.ZVector
		r.at = CFrame.fromMatrix(p * v(-1, 1, 1), x * v(1, -1, -1), y * v(-1, 1, 1), z * v(-1, 1, 1))
		table.insert(rows, r)
	end
	return rows
end
local function bar(a: Vector3, b: Vector3, thick: number, color: Color3)
	return { size = v(thick, thick, (b - a).Magnitude), at = CFrame.lookAt((a + b) / 2, b, if math.abs((b - a).Unit.Y) > 0.99 then Vector3.xAxis else Vector3.yAxis), color = color }
end
local function join(...: { any }): { any }
	local out = {}
	for _, rows in { ... } do
		table.move(rows, 1, #rows, #out + 1, out)
	end
	return out
end

-- What the rear gun's bipod stands on: a plate over the root of his tail, stayed to the saddle. top: how high seat 3 is.
local function deck(top: number)
	return join({
		{ size = v(1.1, 0.1, 0.7), at = C(0, top + 0.3, 2.95), color = STEEL },
		{ size = v(1.1, 0.14, 0.1), at = C(0, top + 0.4, 3.26), color = IRON },
	}, both({
		bar(v(0.45, top + 0.28, 2.8), v(0.42, top - 0.1, 2.15), 0.12, STEEL),
		bar(v(0.32, top + 0.34, 3), v(0.05, top + 1.12, 2.78), 0.08, IRON), -- the bipod
	}))
end

local MINIGUN_TILT = -0.42
Crew.of = {
	["Dragonfly Gunship"] = {
		seats = {
			PILOT,
			{ seat = 2, twist = pi / 2, right = v(-0.8, 0.95, -0.12), left = v(-0.8, 0.95, 0.14) }, -- fires
			{ seat = 3, twist = 0.7, right = v(-0.75, 0.62, -0.9), left = v(-0.95, 0.72, -0.6) }, -- loads
		},
		guns = { { weapon = "Minigun", size = 0.8, at = C(-0.8, 1.05, 0.02) * A(0, pi / 2, 0) * A(MINIGUN_TILT, 0, 0), by = 2, free = Vector2.new(0.03, 0.5) } },
		parts = {
			-- the swivel it stands on, off his left flank between the wings
			bar(v(-1.25, 0.45, -0.1), v(-1.45, 1.4, -0.1), 0.24, STEEL),
			{ size = v(0.5, 0.12, 0.9), at = C(-1.22, 0.5, -0.1) * A(0, 0, 0.6), color = IRON },
			{ size = v(0.42, 0.14, 0.42), at = C(-1.45, 1.42, -0.1), color = IRON },
			-- its ammunition: a chest by the loader's knee, and the belt over to the gun
			{ size = v(0.62, 0.55, 0.72), at = C(-0.98, 1.38, 0.98), color = OLIVE },
			{ size = v(0.66, 0.08, 0.76), at = C(-0.98, 1.68, 0.98) * A(0.5, 0, 0) * C(0, 0.12, 0.1), color = OLIVE },
			{ size = v(0.64, 0.1, 0.74), at = C(-0.98, 1.3, 0.98), color = YELLOW },
			{ size = v(0.3, 0.09, 0.32), at = C(-1.02, 1.74, 0.66) * A(0.5, 0, 0), color = BRASS },
			{ size = v(0.3, 0.09, 0.32), at = C(-1.08, 1.84, 0.42) * A(0.1, 0, 0), color = BRASS },
			{ size = v(0.3, 0.09, 0.32), at = C(-1.14, 1.8, 0.18) * A(-0.45, 0, 0), color = BRASS },
			bar(v(-1, 0.6, 1.2), v(-0.98, 1.12, 1.05), 0.2, STEEL),
		},
	},
	["Dragonfly Fighter"] = {
		seats = { PILOT, REAR },
		guns = {
			{ weapon = "M60E4", size = 1, at = C(1.42, 0.86, -2.4), free = Vector2.new(0.08, 0.25) },
			{ weapon = "M60E4", size = 1, at = C(-1.42, 0.86, -2.4), free = Vector2.new(0.08, 0.25) },
			rearGun(2),
		},
		parts = join(deck(1.06), {
			{ size = v(3, 0.16, 0.24), at = C(0, 0.72, -2.62), color = STEEL }, -- the harness: a yoke over his neck, one gun at each end
			{ size = v(0.8, 0.1, 0.5), at = C(0, 0.62, -2.62), color = HIDE },
		}, both({
			bar(v(1.05, 0.68, -2.6), v(0.72, -0.1, -2.05), 0.16, LEATHER),
			bar(v(0.72, -0.1, -2.05), v(0.2, -0.72, -1.95), 0.16, LEATHER),
			{ size = v(0.34, 0.14, 0.9), at = C(1.42, 0.7, -2.5), color = IRON },
			{ size = v(0.32, 0.42, 0.5), at = C(1.72, 0.6, -2.35), color = OLIVE }, -- its box of rounds
			{ size = v(0.34, 0.08, 0.2), at = C(1.62, 0.86, -2.35) * A(0, 0, 0.5), color = BRASS },
		})),
	},
	["Dragonfly Dive Bomber"] = {
		seats = { PILOT, { seat = 2, right = v(0.5, 0.42, -0.62), left = v(-0.5, 0.42, -0.62) }, REAR },
		guns = { rearGun(3) },
		-- the belt round his middle, a rail out at each side with three bombs under it, and the flea's two levers
		parts = join(deck(1.06), {
			{ size = v(1.5, 0.1, 0.42), at = C(0, 0.86, -0.75), color = HIDE },
			{ size = v(0.5, 0.14, 0.5), at = C(0, 0.92, -0.75), color = STEEL },
		}, both({
			bar(v(0.7, 0.84, -0.75), v(0.92, 0.1, -0.4), 0.2, HIDE),
			bar(v(0.92, 0.1, -0.4), v(0.72, -0.66, -0.3), 0.2, HIDE),
			bar(v(0.86, 0.1, -0.42), v(1.9, 0.12, -0.45), 0.16, STEEL),
			bar(v(0.86, 0.1, 0.45), v(1.9, 0.12, 0.45), 0.16, STEEL),
			{ size = v(0.18, 0.2, 3), at = C(1.9, 0.1, 0), color = STEEL },
			bar(v(0.5, 0.86, -0.75), v(0.5, 1.5, -0.74), 0.1, IRON),
			{ size = v(0.18, 0.18, 0.18), at = C(0.5, 1.54, -0.74), color = RED },
		})),
		bombs = { v(1.9, -0.3, -1), v(1.9, -0.3, 0), v(1.9, -0.3, 1) },
	},
	["Dragonfly Dropship"] = {
		-- the troops face out, a seat before and behind each middle leg
		seats = {
			PILOT,
			{ at = v(2.15, -1.5, -0.86), foot = v(0.27, -0.55, -0.62), face = -pi / 2 },
			{ at = v(2.15, -1.5, 0.84), foot = v(0.27, -0.55, -0.62), face = -pi / 2 },
			{ at = v(-2.15, -1.5, -0.86), foot = v(0.27, -0.55, -0.62), face = pi / 2 },
			{ at = v(-2.15, -1.5, 0.84), foot = v(0.27, -0.55, -0.62), face = pi / 2 },
		},
		guns = {},
		parts = both({
			{ size = v(0.95, 0.12, 3), at = C(1.5, 0.42, 0) * A(0, 0, -0.75), color = HIDE }, -- the saddle's skirt, down his flank
			{ size = v(0.14, 0.3, 3.1), at = C(1.72, 0.06, 0), color = STEEL },
			bar(v(1.72, 0.1, -1.42), v(1.72, -1.6, -1.42), 0.12, STEEL),
			bar(v(1.72, 0.1, 1.4), v(1.72, -1.6, 1.4), 0.12, STEEL),
			bar(v(1.72, -1.5, -1.45), v(1.72, -1.5, 1.43), 0.12, STEEL),
			{ size = v(0.9, 0.14, 1.05), at = C(2.12, -1.58, -0.86), color = LEATHER },
			{ size = v(0.9, 0.14, 1.05), at = C(2.12, -1.58, 0.84), color = LEATHER },
			{ size = v(0.1, 1.05, 0.95), at = C(1.72, -0.86, -0.86), color = LEATHER },
			{ size = v(0.1, 1.05, 0.95), at = C(1.72, -0.86, 0.84), color = LEATHER },
			{ size = v(0.12, 0.1, 1.05), at = C(2.6, -1.56, -0.86), color = YELLOW },
			{ size = v(0.12, 0.1, 1.05), at = C(2.6, -1.56, 0.84), color = YELLOW },
		}),
		fold = 0, lift = 0.55, beat = 0.45, -- his legs hang straight and his wings keep high, clear of the troops
	},
} :: { [string]: any }

local function turn(at: Vector3, by: CFrame): CFrame -- `by`, about a point
	return C(at) * by * C(-at)
end

local LOW = { Leg = true, Shin = true, Foot = true }
local MOST_LEAN = 0.7 -- radians
-- Sits an ant, a flea or any other rider (Units.build's, standing at the origin) on `to`, the seat's place in the world, turned `face`; feet: where its right ankle
-- goes, and mirrored its left, from the Body's middle line or, facing out, from the seat's.
-- hands: what each reaches for, by hand.
local function sit(ant: Model, s: Seat, to: CFrame, hands: { [string]: Vector3 }, ankle: (number) -> Vector3)
	local limbs: { [string]: { BasePart } } = { Leg = {}, Shin = {}, Foot = {} }
	for _, p in ant:GetDescendants() do
		if limbs[p.Name] and p:IsA("BasePart") then
			table.insert(limbs[p.Name], p)
		end
	end
	local function mine(name: string, side: number): { BasePart }
		local out = {}
		for _, p in limbs[name] do
			if math.sign(p.Position.X) == side then
				table.insert(out, p)
			end
		end
		return out
	end
	local legs = {}
	local high = 0
	for _, side in { 1, -1 } do
		local thigh, shin = mine("Leg", side)[1], mine("Shin", side)[1]
		legs[side] = { thigh = thigh, shin = shin, feet = mine("Foot", side) }
		high = select(2, Gear.ends(thigh, thigh.CFrame, shin.Position)).Y
	end
	local by = to * C(0, -high, 0)
	local upper, lean = nil, 0
	local head = (ant:FindFirstChild("Head") :: BasePart).Position
	if s.at and head.Z > -0.1 then
		lean = (head.Z + 0.6) / (head.Y - high) -- on a bench one who sits bolt upright (a rabbit) leans out, or a wing would catch his ears
	end
	repeat -- a short-armed one (a rabbit) leans forward until his hands get there
		upper = turn(to.Position, A(0, s.twist or 0, 0) * A(-lean, 0, 0)) * by
		local short = 0
		for hand, at in hands do
			short = math.max(short, Gear.short(ant, hand, upper:PointToObjectSpace(at)))
		end
		lean += 0.05
	until short < 0.28 or lean > MOST_LEAN
	for hand, at in hands do -- (while it still faces -Z: Gear knows its hands apart by that)
		Gear.reach(ant, hand, upper:PointToObjectSpace(at), v(if hand == "right" then 1 else -1, -0.6, 0))
	end
	for _, p in ant:GetDescendants() do
		if p:IsA("BasePart") then
			local low = LOW[p.Name] or p.Parent and LOW[p.Parent.Name] -- (and what a leg wears)
			p.CFrame = (if low then by else upper) * p.CFrame
		end
	end
	local function move(p: BasePart, how: CFrame) -- with what it wears
		p.CFrame = how * p.CFrame
		for _, q in p:GetDescendants() do
			if q:IsA("BasePart") then
				q.CFrame = how * q.CFrame
			end
		end
	end
	for side, l in legs do
		local _, hip = Gear.ends(l.thigh, l.thigh.CFrame, l.shin.Position)
		local knee, foot = Gear.ends(l.shin, l.shin.CFrame, l.thigh.Position)
		local bent, tip = Mace.elbow(ankle(side) - hip, (knee - hip).Magnitude, (foot - knee).Magnitude, to:VectorToWorldSpace(v(if s.at then side * 0.2 else side, 0.8, -0.8)))
		local function about(at: Vector3, from: Vector3, way: Vector3): CFrame
			return C(at) * CFrame.fromRotationBetweenVectors(from.Unit, way.Unit) * C(-at)
		end
		move(l.thigh, about(hip, knee - hip, bent))
		move(l.shin, C(hip + bent - knee) * about(knee, foot - knee, tip - bent))
		for _, f in l.feet do
			move(f, C(hip + tip - foot))
		end
	end
end

local function wear(p: BasePart, parent: Instance)
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Parent = parent
end

-- The gun by itself, pointing down -Z from its grip.
local function gunParts(name: string): { BasePart }
	if name ~= "Minigun" then
		return Gear.model(name):GetChildren() :: any
	end
	return ((script.Parent :: any).Models.Bugs.Weapons.Minigun:Clone()):GetChildren()
end

-- Fits a saddled dragonfly out and seats `riders`, front to back, as Crew.of has them. Everyone goes in a Riders model, each with where it sits (its
-- Seat); each gun in one of its own in Guns; the bombs in Bombs, his right ones before his left; the rest in Mounts.
function Crew.board(m: Model, riders: { Model })
	local body = (m :: any).Body :: any
	local crew = assert(Crew.of[m.Name], m.Name .. " has no crew (DragonflyCrew.luau)")
	assert(#riders == #crew.seats, m.Name .. " has " .. #crew.seats .. " seats")
	local home = body.CFrame
	local function group(name: string): Model
		local g = Instance.new("Model")
		g.Name, g.Parent = name, m
		return g
	end
	local all, guns, mounts = group("Riders"), group("Guns"), group("Mounts")
	local placeOf = {}
	for i, s: Seat in crew.seats do
		local place = home * C(if s.seat then body["Seat " .. s.seat].Position else s.at) * A(0, s.face or 0, 0)
		local ant = riders[i]
		placeOf[i] = place
		local hands = {
			right = if s.grip then home * body.Grip.Position elseif s.right then place * s.right else nil,
			left = if s.grip then home * (body.Grip.Position * v(-1, 1, 1)) elseif s.left then place * s.left else nil,
		}
		sit(ant, s, place, hands, function(side)
			if s.foot then
				return place * (s.foot * v(side, 1, 1))
			end
			return home * (body["Ankle " .. s.seat].Position * v(if s.face then -side else side, 1, 1))
		end)
		ant:SetAttribute("Seat", home:PointToObjectSpace(place.Position))
		ant:SetAttribute("Bench", s.at ~= nil)
		ant.Parent = all
	end
	for _, g: Gun in crew.guns do
		local one = Instance.new("Model")
		one.Name, one.Parent = if g.tail then "Tail Gun" else "Gun", guns
		local at = (if g.by then placeOf[g.by] else home) * g.at
		for _, p in gunParts(g.weapon) do
			if p:IsA("BasePart") then
				p.Size *= g.size
				p.CFrame = at * (p.CFrame.Rotation + p.Position * g.size)
				wear(p, one)
			end
		end
		one:SetAttribute("At", home:ToObjectSpace(at))
		one:SetAttribute("By", g.by)
		one:SetAttribute("Free", g.free)
	end
	for _, row in crew.parts do
		local p = Gear.block({ size = row.size, at = Vector3.zero, color = row.color, shape = row.shape })
		p.Name, p.CFrame = "Mount", home * row.at * p.CFrame
		wear(p, mounts)
	end
	if crew.bombs then
		local bombs = group("Bombs")
		for _, side in { 1, -1 } do
			for _, at in crew.bombs do
				local bomb = Instance.new("Model")
				bomb.Name, bomb.Parent = "Bomb", bombs
				for _, row in {
					{ size = v(0.46, 0.46, 1.05), at = v(0, 0, 0), color = OLIVE, shape = "ball" },
					{ size = v(0.4, 0.4, 0.55), at = v(0, 0, 0), color = OLIVE, shape = "disc" },
					{ size = v(0.42, 0.42, 0.08), at = v(0, 0, -0.24), color = YELLOW, shape = "disc" },
					{ size = v(0.5, 0.06, 0.26), at = v(0, 0, 0.5), color = IRON },
					{ size = v(0.06, 0.5, 0.26), at = v(0, 0, 0.5), color = IRON },
				} do
					local p = Gear.block(row)
					p.Name, p.CFrame = "Bomb", home * C(at * v(side, 1, 1)) * p.CFrame
					wear(p, bomb)
				end
			end
		end
	end
	for _, k in { "fold", "lift", "beat" } do
		m:SetAttribute(k, crew[k])
	end
end

return Crew
