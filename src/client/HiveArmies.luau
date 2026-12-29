-- Draws Revelation's armies on the mega map, and what their generals order. Where every block and beast is comes from March.luau; here each
-- block is one flat part, the nearest are rows of soldiers (BugView.crowds), and the nearest lobby beasts are the real, walking ones.
-- Who fights, how many are left and who has fallen is the server's to say (Fight.luau).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local BugNet = require(Shared.BugNet)
local Config = require(Shared.Config)
local Fight = require(Shared.Fight)
local Layout = require(Shared.MegaLayout)
local March = require(Shared.March)
local Orders = require(Shared.Orders)
local Sides = require(Shared.Sides)
local TurtleModel = require(Shared.TurtleModel)
local BugView = require(script.Parent.BugView) :: any
local HiveBattle = require(script.Parent.HiveBattle)
local Ui = require(script.Parent.Ui)

local HiveArmies = {}

local ROWS = { { 12, 10 }, { 48, 3 } } -- the nearest 12 blocks in ten rows, and up to the 48th in three over their flat part
local NEAR = 1800 -- studs a block's rows are drawn
local FAR, STRIDE = 2500, 6 -- past FAR a block moves every sixth frame
local MADE = 60 -- parts made a frame at most
local REAL, SEEN = 3, 4500 -- the nearest beasts that are real, within so many studs. shortcut: each is about 1,000 parts
-- shortcut: black ants attack and red ants defend, as in RoomCreeps, and their beasts are the Shellrazers; the Conclave's tarantulas and the rodents' hogs come
-- when hiveliners have nations
local ARMY = { attack = "ant", defend = "redant" }
local COLOR = { attack = Color3.fromRGB(52, 47, 45), defend = Color3.fromRGB(128, 56, 34) }
local BEASTS = { { name = "Elder Shellrazer", long = 360 }, { name = "Adult Shellrazer", long = 280 }, { name = "Juvenile Shellrazer", long = 140 } }
local SHELL, SKIN, WOOD = Color3.fromRGB(86, 82, 58), Color3.fromRGB(112, 116, 78), Color3.fromRGB(120, 78, 44)

local player = Players.LocalPlayer
local folder = Instance.new("Folder")
folder.Name = "HiveArmies"
folder.Parent = workspace

local army -- March's, and on it: config (the Configuration it's from), taken (events so far), base (the ground's Y), orders, i (the frame)
local rigs = {} -- by kind: real beasts, in use or not
local parts, frames = {}, {}

local function flag(side: string): Color3
	return if side == "attack" then Config.Flags.ally else Config.Flags.enemy
end

-- A real one: { model, rig, frames }.
function HiveArmies.beast(name: string, color: Color3)
	local model, _, rig = TurtleModel.fortress(name)
	for _, p in rig.parts do
		p.Anchored = true
	end
	local b = { model = model, rig = rig, frames = {} }
	HiveArmies.dye(b, color)
	return b
end
function HiveArmies.dye(b, color: Color3)
	if b.color ~= color then
		b.color = color
		for _, p in b.rig.parts do
			if p.Name == "Banner" then
				p.Color = color
			end
		end
	end
end

local function part(size: Vector3, color: Color3): Part
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Material, p.Size, p.Color = Enum.Material.Concrete, size, color
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	return p
end

-- A beast from afar: { size, offset, colour, round }, for a length of 1, nose along -z.
local function far(side: string)
	local out = {
		{ Vector3.new(0.52, 0.34, 0.6), CFrame.new(0, 0.36, 0), SHELL, true },
		{ Vector3.new(0.13, 0.13, 0.3), CFrame.new(0, 0.34, -0.4), SKIN },
		{ Vector3.new(0.2, 0.2, 0.24), CFrame.new(0, 0.58, 0), WOOD },
		{ Vector3.new(0.01, 0.12, 0.16), CFrame.new(0, 0.76, 0.05), flag(side) },
	}
	for _, x in { -0.18, 0.18 } do
		for _, z in { -0.19, 0.19 } do
			table.insert(out, { Vector3.new(0.1, 0.3, 0.12), CFrame.new(x, 0.15, z), SKIN })
		end
	end
	return out
end

local function make(b)
	b.parts = {}
	if b.beast then
		b.kind = BEASTS[b.beast % #BEASTS + 1]
		for i, e in far(b.side) do
			local p = part(e[1] * b.kind.long, e[3])
			if e[4] then
				local mesh = Instance.new("SpecialMesh")
				mesh.MeshType = Enum.MeshType.Sphere
				mesh.Parent = p
			end
			b.parts[i] = { p = p, at = e[2].Rotation + e[2].Position * b.kind.long }
		end
	else
		b.parts[1] = { p = part(Vector3.new(March.WIDE, 6, March.DEEP * (b.left or 1)), COLOR[b.side]:Lerp(flag(b.side), if b.n % 5 == 0 then 0.45 else 0.12)), at = CFrame.new(0, 2, 0) }
	end
end

local function show(b, on: boolean)
	if b.shown ~= on then
		b.shown = on
		for _, e in b.parts do
			e.p.Parent = if on then folder else nil
		end
	end
end

-- The rows of soldiers a near block is.
local function soldiers(b, cf: CFrame, moving: boolean, rows: number)
	local c = b.crowd
	if not c or c.arm ~= b.arm then
		if c then
			c.count = 0
		end
		local line, rng = {}, Random.new(b.n + b.front * 1000)
		for _, u in Sides.byId[ARMY[b.side]].line do
			if not b.arm or (u.ranged == true) == (b.arm == "ranged") then
				table.insert(line, u)
			end
		end
		c = { id = b.n, kind = 0, kind2 = 0, ally = b.side == "attack", flag = 1, vx = 0, vz = 0, state = 0, rows = {}, flags = {}, aloft = false,
			arm = b.arm, count = 0 }
		c.kind = BugNet.kindOf[Sides.pick({}, line, 5, rng:NextNumber()).name]
		c.kind2 = if b.n % 5 == 0 then BugNet.kindOf[Sides.byId[ARMY[b.side]].line[1].name] else c.kind -- a flagbearer to every fifth
		b.crowd = c
	end
	local left = b.left or 1
	c.count, c.cf, c.most = math.max(1, math.floor(March.SOLDIERS * left)), cf * CFrame.new(0, 0.6, 0), rows
	c.size = Vector3.new(March.WIDE, 1.2, March.DEEP * left)
	local v = if moving then cf.LookVector * March.SPEED else Vector3.zero
	c.vx, c.vz, c.state = v.X, v.Z, if moving then BugNet.STATE.marching elseif b.fights then BugNet.STATE.fighting else BugNet.STATE.holding
	BugView.crowds[c] = true
end
local function calm(b) -- no longer near
	if b.crowd then
		b.crowd.count = 0
		b.crowd = nil
	end
end
local function bury(b, now: number) -- it has fallen
	calm(b)
	if b.beast and b.cf and b.d and b.d < SEEN then -- it goes up with its powder
		HiveBattle.shell(b.cf.Position + Vector3.new(0, 80, 0), b.cf.Position + Vector3.new(0, 60, 0), now, now + 0.2, 400)
	end
	for _, e in b.parts do
		e.p:Destroy()
	end
	b.parts, b.d, b.near, b.rich = nil, nil, nil, nil
end
-- How strong each block is, from the server's last word.
local function count(men: string)
	army.men = men
	for i, b in army.blocks do
		local left, fights = Fight.read(men, i)
		b.fights = fights
		if left > 0 and left ~= b.left then
			b.left = left
			if b.parts and not b.beast then
				b.parts[1].p.Size = Vector3.new(March.WIDE, 6, March.DEEP * left)
			end
		end
	end
end

------------------------------------------------------------------ the orders: their marks, and the strikes

local function mark(o)
	local p = part(Vector3.one, Ui.YELLOW)
	p.Transparency = 1
	local g = Instance.new("BillboardGui")
	g.Size, g.StudsOffsetWorldSpace = UDim2.fromOffset(240, 46), Vector3.new(0, 60, 0)
	g.AlwaysOnTop, g.LightInfluence, g.MaxDistance = true, 0, math.huge
	g.Parent = p
	local text = Ui.text(g, "", UDim2.fromScale(1, 1), UDim2.fromScale(0, 0), Ui.YELLOW, Enum.Font.BuilderSansBold)
	text.TextXAlignment = Enum.TextXAlignment.Center
	p.Parent = folder
	o.mark, o.text = p, text
end

local function ground(x: number, z: number): number
	return army.base + Layout.height(army.layout, x, z)
end

-- Shells that are due since the last frame. Every client draws the same ones, by their number.
local function strike(o, now: number, hulls)
	local every = if o.order == "bombard" then 0.6 else 0.45
	local last = o.shots or math.max(0, (now - o.t) // every - 1)
	local over = (if o.order == "bombard" then o.ends else o.t + Orders.STRIKE) - o.t
	for k = last + 1, math.min((now - o.t) // every, over // every) do
		o.shots = k
		local rng = Random.new(o.id * 10007 + k)
		local a, r = rng:NextNumber() * 2 * math.pi, math.sqrt(rng:NextNumber()) * (if o.order == "bombard" then 450 else 320)
		local to = Vector3.new(o.x + math.sin(a) * r, 0, o.z + math.cos(a) * r)
		local from, time
		if o.order == "bomb" then -- in lines across the spot, straight down
			local pass = k % 15
			to = Vector3.new(o.x + (pass - 7) * 70, 0, o.z + (k // 15 % 3 - 1) * 160)
			from, time = Vector3.new(to.X - 300, army.base + 3000, to.Z), 3.5
		elseif o.order == "artillery" then -- from the side's nearest hive
			local best = math.huge
			for i = if o.side == "attack" then 1 else 6, if o.side == "attack" then 5 else 10 do
				local at = hulls[i] and hulls[i].cf.Position
				local d = at and ((at - to) * Vector3.new(1, 0, 1)).Magnitude or math.huge
				if d < best then
					from, best = at, d
				end
			end
			time = math.clamp(best / 2500, 1.5, 5)
		else -- from the shooters in the ring, once they're there
			local ring = {}
			for _, b in army.blocks do
				if b.order == o.id and b.arm == "ranged" and b.settled then
					table.insert(ring, b)
				end
			end
			local b = ring[rng:NextInteger(1, math.max(1, #ring))]
			from, time = b and b.cf.Position + Vector3.new(0, 8, 0), 2.2
		end
		if from then
			HiveBattle.shell(from, Vector3.new(to.X, ground(to.X, to.Z), to.Z), now, now + time, if o.order == "bombard" then 90 else 220)
		end
	end
end

local function take(e) -- one event of the march's Configuration
	if e.kind == "push" then
		e.live = { e.live.X, e.live.Y, e.live.Z }
	end
	local o = army.orders[e.id]
	if e.kind == "order" then
		e.share = e.share or 0
		army.orders[e.id] = e
		if e.share == 0 then
			return -- a strike: nobody marches
		end
	elseif e.kind == "go" and o then
		o.x, o.z, o.toX, o.go = e.x, e.z, nil, nil
	elseif e.kind == "end" and o then
		if o.mark then
			o.mark:Destroy()
		end
		army.orders[e.id] = nil
	end
	March.event(army, e)
end

local function orders(now: number, hulls)
	local mine = player:GetAttribute("Revelation")
	local root = player.Character and player.Character.PrimaryPart
	for _, o in army.orders do
		local row = Orders.byId[o.order]
		if row.strike then
			strike(o, now, hulls)
		end
		if o.side == mine then -- shortcut: the other side's orders are hidden, not kept from its clients
			if not o.mark then
				mark(o)
			end
			local at = Vector3.new(o.x, ground(o.x, o.z), o.z)
			o.mark.CFrame = CFrame.new(at)
			local word = row.name
			if o.go then
				word ..= `, PUSH IN {math.max(0, math.ceil(o.go - now))}`
			end
			local far = if root then math.floor((root.Position - at).Magnitude) else 0
			local text = `{word}\n{if row.to then `{far} studs, bonus pay` else "Aboard a landed hive: bonus pay"}`
			if o.text.Text ~= text then
				o.text.Text = text
			end
		end
	end
end

------------------------------------------------------------------ every frame

function HiveArmies.clear()
	if army then
		for _, b in army.blocks do
			calm(b)
			for _, e in b.parts or {} do
				e.p:Destroy()
			end
		end
		for _, o in army.orders do
			if o.mark then
				o.mark:Destroy()
			end
		end
		army = nil
	end
	for _, list in rigs do
		for _, r in list do
			r.model:Destroy()
		end
	end
	rigs = {}
end

-- busy: another big model was made this frame. hulls: by number, { cf }.
function HiveArmies.step(map: Instance, now: number, eye: Vector3, hulls, busy: boolean)
	local config = map:FindFirstChild("March")
	if army and army.config ~= config then
		HiveArmies.clear()
	end
	if not config then
		return
	end
	if not army then
		local function list(name: string): { number }
			local v = config:GetAttribute(name)
			return { v.X, v.Y, v.Z }
		end
		army = March.new(Layout.new(map:GetAttribute("Seed")), list("live"), { attack = list("attack"), defend = list("defend") }, config:GetAttribute("start"))
		army.config, army.taken, army.orders, army.base, army.i, army.sorted = config, 0, {}, map:GetAttribute("Ground"), 0, 0
	end
	local nextOne = config:FindFirstChild(tostring(army.taken + 1))
	while nextOne do
		army.taken += 1
		take(nextOne:GetAttributes())
		nextOne = config:FindFirstChild(tostring(army.taken + 1))
	end
	orders(now, hulls)
	local men = config:GetAttribute("men")
	if men and men ~= army.men then
		count(men)
	end

	army.i += 1
	local made = 0
	local base = Vector3.new(0, army.base, 0)
	local mine = player:GetAttribute("Revelation")
	table.clear(parts)
	table.clear(frames)
	for i, b in army.blocks do
		if b.dead then
			if b.parts then
				bury(b, now)
			end
			continue
		end
		local close = b.d and b.d < FAR
		if now < b.out or (not close and (i + army.i) % STRIDE ~= 0) then
			continue
		end
		if not b.parts then
			if made >= MADE then
				continue
			end
			make(b)
			made += #b.parts
		end
		if not b.settled or b.drawn ~= b.leg then -- (it has been sent elsewhere)
			local cf, walked, moving = March.at(army, b, now)
			if not cf then
				continue
			end
			b.cf, b.walked, b.moving, b.settled, b.drawn = cf + base, walked, moving, not moving and now >= b.leg.start, b.leg
			for _, e in b.parts do
				parts[#parts + 1], frames[#frames + 1] = e.p, b.cf * e.at
			end
		end
		b.d = (b.cf.Position - eye).Magnitude
		show(b, not b.rich and not (b.hides and b.settled and mine and mine ~= b.side)) -- those in hiding are only seen by their own
		if b.near then
			soldiers(b, b.cf, b.moving, b.near)
		end
	end
	if #parts > 0 then
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end

	if now - army.sorted > 0.25 then -- who's nearest
		army.sorted = now
		local near, beasts = {}, {}
		for _, b in army.blocks do
			if b.d and b.cf and b.d < (if b.beast then SEEN else NEAR) and (b.beast or not (b.hides and mine and mine ~= b.side)) then
				table.insert(if b.beast then beasts else near, b)
			end
		end
		for _, list in { near, beasts } do
			table.sort(list, function(a, b) return a.d < b.d end)
		end
		local firing = {}
		for i = 1, math.min(#near, ROWS[2][1]) do
			if near[i].fights and not near[i].moving then
				table.insert(firing, near[i])
			end
		end
		local gun = firing[math.random(1, math.max(1, #firing))]
		if gun then -- one of them lobs a shell across
			local p = gun.cf * Vector3.new(math.random(-80, 80), 8, -40)
			local to = p + gun.cf.LookVector * math.random(180, 320)
			HiveBattle.shell(p, Vector3.new(to.X, ground(to.X, to.Z), to.Z), now, now + 1.2, 30)
		end
		local was = army.near or {}
		army.near = {}
		for i = 1, math.min(#near, ROWS[2][1]) do
			local b = near[i]
			b.near, b.rich = if i <= ROWS[1][1] then ROWS[1][2] else ROWS[2][2], i <= ROWS[1][1]
			army.near[b] = true
		end
		for b in was do
			if not army.near[b] then
				b.near, b.rich = nil, nil
				calm(b)
			end
		end
		army.real = {}
		for i = 1, math.min(#beasts, REAL) do
			army.real[beasts[i]] = true
		end
		for _, b in army.blocks do
			if b.rig and not army.real[b] then
				b.rig.model.Parent = nil
				b.rig.of, b.rig, b.rich = nil, nil, nil
			end
		end
	end
	for b in army.real or {} do
		if not b.rig then
			rigs[b.kind.name] = rigs[b.kind.name] or {}
			for _, r in rigs[b.kind.name] do
				b.rig = b.rig or (if not r.of then r else nil)
			end
			if not b.rig and not busy then
				busy = true
				b.rig = HiveArmies.beast(b.kind.name, flag(b.side))
				table.insert(rigs[b.kind.name], b.rig)
			end
			if not b.rig then
				continue
			end
			b.rig.of, b.rich = b, true
			HiveArmies.dye(b.rig, flag(b.side))
		end
		local r = b.rig
		r.rig.pose(b.cf, r.frames, now % 3600 + b.n * 7, b.walked, if b.moving then 1 else 0, -1e6, 0)
		r.model.Parent = folder
		workspace:BulkMoveTo(r.rig.parts, r.frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

return HiveArmies
