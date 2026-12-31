-- What a Revelation's generals order, on the mega map: the marks, and the strikes. The armies themselves are the game's own soldiers and war beasts
-- (server MegaArmy.luau), which BugView and WarTurtles draw like any.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Layout = require(Shared.MegaLayout)
local Orders = require(Shared.Orders)
local TurtleModel = require(Shared.TurtleModel)
local HiveBattle = require(script.Parent.HiveBattle)
local Ui = require(script.Parent.Ui)

local HiveArmies = {}

local player = Players.LocalPlayer
local folder = Instance.new("Folder")
folder.Name = "HiveArmies"
folder.Parent = workspace

local army -- { config (the march's Configuration), taken (events so far), layout, base (the ground's Y), orders }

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
	local every = Orders.beat(o.order)
	local last = o.shots or math.max(0, (now - o.t) // every - 1)
	local over = (if o.order == "bombard" then o.ends else o.t + Orders.STRIKE) - o.t
	for k = last + 1, math.min((now - o.t) // every, over // every) do
		o.shots = k
		local rng = Random.new(o.id * 10007 + k)
		local to = Orders.shell(o, k)
		local from, time
		if o.order == "bomb" then -- straight down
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
		elseif o.ready then -- from the shooters in the ring, once they're there
			local a = rng:NextNumber() * 2 * math.pi
			local x, z = o.x + math.sin(a) * 1900, o.z + math.cos(a) * 1900
			from, time = Vector3.new(x, ground(x, z) + 8, z), 2.2
		end
		if from then
			HiveBattle.shell(from, Vector3.new(to.X, ground(to.X, to.Z), to.Z), now, now + time, if o.order == "bombard" then 90 else 220)
		end
	end
end

local function take(e) -- one event of the march's Configuration
	local o = army.orders[e.id]
	if e.kind == "order" then
		army.orders[e.id] = e
	elseif e.kind == "ready" and o then
		o.ready = true
	elseif e.kind == "go" and o then
		o.x, o.z, o.toX, o.go = e.x, e.z, nil, nil
	elseif e.kind == "end" and o then
		if o.mark then
			o.mark:Destroy()
		end
		army.orders[e.id] = nil
	end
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
		for _, o in army.orders do
			if o.mark then
				o.mark:Destroy()
			end
		end
		army = nil
	end
end

-- hulls: by number, { cf }.
function HiveArmies.step(map: Instance, now: number, hulls)
	local config = map:FindFirstChild("March")
	if army and army.config ~= config then
		HiveArmies.clear()
	end
	if not config then
		return
	end
	army = army or { config = config, taken = 0, layout = Layout.new(map:GetAttribute("Seed")), base = map:GetAttribute("Ground"), orders = {} }
	local nextOne = config:FindFirstChild(tostring(army.taken + 1))
	while nextOne do
		army.taken += 1
		take(nextOne:GetAttributes())
		nextOne = config:FindFirstChild(tostring(army.taken + 1))
	end
	orders(now, hulls)
end

return HiveArmies
