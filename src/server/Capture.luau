-- Runs a Revelation's capture points on the mega map: who is at each, whose troops are, and which sectors fall. The rules are
-- Shared/Points.luau. Each point is a Configuration in the map's Points folder, which PointsView.luau draws.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Layout = require(ReplicatedStorage.Shared.MegaLayout)
local Points = require(ReplicatedStorage.Shared.Points)
local March = require(ReplicatedStorage.Shared.March)
local MegaMap = require(script.Parent.MegaMap)

local Capture = {}

local SIDES = { "attack", "defend" }
local fronts -- front -> { sector, points = { rule's state, config, at } }; nil between assaults

-- Takes a front's points away.
function Capture.clear(front: number)
	for _, p in fronts[front].points do
		p.config:Destroy()
	end
	fronts[front] = { sector = 0, points = {} }
end

-- An assault begins: every live sector's points are the defenders'.
function Capture.open()
	Capture.close()
	fronts = {}
	for front = 1, Layout.FRONTS do
		fronts[front] = { sector = 0, points = {} }
	end
end
function Capture.close()
	if fronts then
		for front in fronts do
			Capture.clear(front)
		end
		fronts = nil
	end
end

local function lay(front: number, sector: number)
	Capture.clear(front)
	fronts[front].sector = sector
	if sector > Layout.SECTORS then
		return
	end
	for i, at in Layout.points(MegaMap.layout(), front, sector) do
		local c = Instance.new("Configuration")
		c.Name = front .. Points.NAMES[i]
		c:SetAttribute("Front", front)
		c:SetAttribute("Index", i)
		c:SetAttribute("At", at + Vector3.new(0, MegaMap.Y, 0))
		c.Parent = MegaMap.folder("Points")
		fronts[front].points[i] = { rule = Points.new(), config = c, at = at }
	end
end

-- dt seconds more. heroes: { side, at (Vector3), owner }, those alive. orders: the generals' (Revelation.luau).
-- Returns the fronts whose sector the attackers now hold whole and may move on from, and the points that changed hands:
-- { front, name, side, by = the owners of the heroes who took it }.
function Capture.step(dt: number, heroes, orders)
	local arrived, standing = MegaMap.troops()
	local live = MegaMap.live()
	local fallen, taken = {}, {}
	for front, f in fronts do
		if f.sector ~= live[front] then
			lay(front, live[front])
			f = fronts[front]
		end
		-- One ahead of another front, it waits: nothing to take there, and nothing to lose.
		local open = Layout.mayTake(live, front)
		local whole = open and #f.points > 0
		for i, p in f.points do
			local men, troops, by = { attack = 0, defend = 0 }, { attack = 0, defend = 0 }, { attack = {}, defend = {} }
			for _, h in heroes do
				local d = h.at - p.at - Vector3.new(0, MegaMap.Y, 0)
				if math.abs(d.Y) < Points.RADIUS and d.X * d.X + d.Z * d.Z < Points.RADIUS ^ 2 then
					men[h.side] += 1
					table.insert(by[h.side], h.owner)
				end
			end
			for _, b in standing[front] do
				-- As much of it as faces the point, however deep they stand: the ones behind are what holds it.
				local wide = March.WIDE
				troops[b.side] += b.men * math.max(0, math.min(b.x + wide / 2, p.at.X + Points.NEAR) - math.max(b.x - wide / 2, p.at.X - Points.NEAR)) / wide
			end
			for _, o in orders do
				if o.front == front and o.o.share and ((o.at - p.at) * Vector3.new(1, 0, 1)).Magnitude < Points.NEAR then
					troops[o.side] += arrived[o.id] or 0
				end
			end
			if open and Points.step(p.rule, men, troops, dt) then
				table.insert(taken, { front = front, name = Points.NAMES[i], side = p.rule.owner, by = by[p.rule.owner] })
			end
			whole = whole and p.rule.owner == "attack"
			local c = p.config
			c:SetAttribute("Owner", p.rule.owner)
			c:SetAttribute("Take", p.rule.take)
			c:SetAttribute("Open", open)
			for _, side in SIDES do
				c:SetAttribute(side, men[side] * Points.HERO + troops[side])
				c:SetAttribute(side .. "Heroes", men[side])
			end
		end
		if whole then
			table.insert(fallen, front)
		end
	end
	return fallen, taken
end

return Capture
