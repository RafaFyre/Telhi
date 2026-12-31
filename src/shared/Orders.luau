-- The orders a Revelation's generals put on the map (docs/revelation-plan.md section 5), and what following one pays. The AI general of the
-- wing answers with troops (March.luau) or a strike from the hives (client/HiveArmies.luau); Revelation.luau takes and checks them.
local Layout = require(script.Parent.MegaLayout)

local Orders = {}

Orders.EVERY = 6 -- seconds between one general's orders
Orders.LAST = 180 -- seconds an order stands (one to form up: this long after the push begins)
Orders.MOST = 4 -- standing at once for a wing; the oldest makes way
Orders.WAITS = { 30, 60, 120, 180 } -- seconds until the push, to pick from
Orders.STRIKE = 20 -- seconds a strike lasts

-- What following one pays: Coin and Prestige for each PAY seconds, at most CAP times for one order. shortcut: guesses, to be tuned.
Orders.PAY, Orders.CAP, Orders.COIN, Orders.XP = 20, 5, 25, 5

-- share: how much of the wing the AI general sends. from, to: how near the spot, in studs, a hero follows it.
Orders.LIST = {
	{ id = "capture", name = "CAPTURE THIS POINT", share = 0.2, to = 600 },
	{ id = "hold", name = "HOLD HERE", share = 0.25, to = 600 },
	{ id = "gap", name = "LET THEM BREAK THROUGH", share = 0.2, from = 400, to = 1800 }, -- the troops stand aside
	{ id = "encircle", name = "ENCIRCLE", share = 0.3, to = 1300 },
	{ id = "hide", name = "HIDE HERE", share = 0.1, to = 600 },
	{ id = "attack", name = "ATTACK HERE", share = 0.4, to = 600 },
	{ id = "bombard", name = "ENCIRCLE AND BOMBARD", share = 0.3, from = 500, to = 1700, strike = true }, -- shooters outside, melee between them and the enemy
	{ id = "form", name = "FORM UP TO PUSH", share = 0.3, to = 600 }, -- then on to a second spot
	{ id = "bomb", name = "BOMB HERE", strike = true },
	{ id = "artillery", name = "ARTILLERY STRIKE", strike = true },
	{ id = "deep", name = "DEEP STRIKE", share = 0.08, to = 800 }, -- dropped behind the enemy's lines
}
Orders.byId = {}
for _, o in Orders.LIST do
	Orders.byId[o.id] = o
end

-- A strike's shells: the seconds between them, and where number k of order o lands, the same on the server and every client.
function Orders.beat(order: string): number
	return if order == "bombard" then 0.6 else 0.45
end
function Orders.shell(o, k: number): Vector3
	if o.order == "bomb" then -- in lines across the spot
		return Vector3.new(o.x + (k % 15 - 7) * 70, 0, o.z + (k // 15 % 3 - 1) * 160)
	end
	local rng = Random.new(o.id * 10007 + k)
	local a, r = rng:NextNumber() * 2 * math.pi, math.sqrt(rng:NextNumber()) * (if o.order == "bombard" then 450 else 320)
	return Vector3.new(o.x + math.sin(a) * r, 0, o.z + math.cos(a) * r)
end

local function real(v: any): boolean
	return typeof(v) == "Vector3" and v == v and v.Magnitude < 1e6
end

-- Why an order can't go there (nil: it can). front: whose wing. A side orders troops over its live sector and the one behind it; a
-- deep strike and shells also reach the one ahead.
local function reach(o, side: string, front: number, live: { number }, at: Vector3): string?
	local mid = Layout.middle(front, 1)
	if math.abs(at.X - mid) > Layout.FRONT / 2 then
		return "That's outside your wing."
	end
	local sector = math.floor((Layout.DEPTH / 2 - at.Z) / Layout.SECTOR) + 1
	local ahead = (sector - math.min(live[front], Layout.SECTORS)) * (if side == "attack" then 1 else -1)
	if sector < 1 or sector > Layout.SECTORS then
		return "That's off the map."
	elseif ahead < -1 then
		return "That's too far behind your lines."
	elseif ahead > (if o.id == "deep" or not o.share then 1 else 0) then
		return "That sector isn't open yet. Only a deep strike or shells reach it."
	end
	return nil
end

-- From a client, so anything at all. Returns the order's row, or nil and why not.
function Orders.check(id: any, at: any, to: any, wait: any, side: string, front: number, live: { number }): (any, string?)
	local o = typeof(id) == "string" and Orders.byId[id]
	if not o or not real(at) or (o.id == "form" and not (real(to) and table.find(Orders.WAITS, wait))) then
		return nil, "That isn't an order."
	end
	local no = reach(o, side, front, live, at) or (o.id == "form" and reach(o, side, front, live, to)) or nil
	return if no then nil else o, no
end

-- Which front's wing a spot is in.
function Orders.frontAt(x: number): number
	return math.clamp(math.floor((x + Layout.WIDTH / 2) / Layout.FRONT) + 1, 1, Layout.FRONTS)
end

-- Is a hero at `p` following it? at: the spot it's about now. aboard: he's in a landed hiveliner's hold, where the guns are loaded.
function Orders.follows(o, at: Vector3, p: Vector3, aboard: boolean): boolean
	if not o.to then
		return aboard
	end
	local d = ((p - at) * Vector3.new(1, 0, 1)).Magnitude
	return not aboard and d <= o.to and d >= (o.from or 0)
end

return Orders
