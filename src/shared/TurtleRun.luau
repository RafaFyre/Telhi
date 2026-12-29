-- One war turtle's trip to the battle's edge (Config.Turtle), as a function of time, so the server (Turtles.luau) knows
-- when and where its troops come down and every client (Turtles.client.luau) draws it there with nothing more sent.
-- It walks straight in, turns left, stops side on with its right flank to the battle, lowers its ramp, raises it once
-- the last troop has had time to get down, turns left again and walks straight out beside the way it came.
-- Offsets are from where it stops, on the ground; the battle is toward -z.
local Config = require(script.Parent.Config)

local T = Config.Turtle
local TurtleRun = {}

local ramp=require(script.Parent.ShellrazerSpec).ramp
-- At the stop, model +Z is world +X and model +X faces the battlefield.
TurtleRun.HINGE = Vector3.new(ramp.rear,ramp.surface,-ramp.hinge)*ramp.scale
TurtleRun.REACH = ramp.reach*ramp.scale
TurtleRun.DOWN = 5
local platform = (ramp.hinge-ramp.edge)*ramp.scale
local slope = math.sqrt(TurtleRun.HINGE.Y^2+TurtleRun.REACH^2)
local crossing = platform/(platform+slope)

function TurtleRun.path(stop: Vector3, lane: number)
	local joint=stop+TurtleRun.HINGE+Vector3.new(lane,0,0)
	return joint+Vector3.new(0,0,platform),joint, joint-Vector3.new(0,TurtleRun.HINGE.Y,TurtleRun.REACH)
end

function TurtleRun.point(a: Vector3, joint: Vector3, b: Vector3, alpha: number): Vector3
	if alpha<crossing then return a:Lerp(joint,math.max(0,alpha)/crossing) end
	return joint:Lerp(b,math.min(1,(alpha-crossing)/(1-crossing)))
end

local ARC = math.pi / 2 * T.radius
local WALK = ARC + T.out + T.inset - T.radius -- studs walked each way
local TRAVEL = WALK / T.speed + T.brake / 2

TurtleRun.TRAVEL = TRAVEL
TurtleRun.OPEN = TRAVEL + T.ramp -- seconds in: the ramp is down, the first troop leaves
TurtleRun.SHUT = TurtleRun.OPEN + T.unload + TurtleRun.DOWN -- the ramp starts up
TurtleRun.LEAVE = TurtleRun.SHUT + T.ramp
TurtleRun.TOTAL = TurtleRun.LEAVE + TRAVEL + T.fade -- it walks on past where it came in from while it fades out

-- Studs from its stop, `u` seconds before it stops or after it sets off: it slows and starts over T.brake seconds.
local function away(u: number): number
	return if u < T.brake then T.speed * u * u / (2 * T.brake) else T.speed * (u - T.brake / 2)
end

-- t seconds in: where the model stands (it faces +x), how far it is from its stop, and how far the ramp is down (0-1).
function TurtleRun.at(t: number): (CFrame, number, number)
	local side = if t < TRAVEL then 1 else -1 -- it comes in on the +x side and leaves on the -x side
	local d = away(math.max(0, if side == 1 then TRAVEL - t else t - TurtleRun.LEAVE))
	local a = math.min(d, ARC) / T.radius
	local pos = Vector3.new(side * T.radius * math.sin(a), 0, T.radius * (1 - math.cos(a)) + math.max(0, d - ARC))
	local ahead = Vector3.new(-math.cos(a), 0, -side * math.sin(a))
	local ramp = math.clamp(math.min(t - TRAVEL, TurtleRun.LEAVE - t) / T.ramp, 0, 1)
	return CFrame.fromMatrix(pos, ahead, Vector3.yAxis), d, ramp
end

-- Beasts (Sides.luau) are bigger than a juvenile, tarantulas far wider and hogs longer: they need longer between them, and bring more.
-- shortcut: two tarantulas that pass each other still overlap by the tips of their legs; a wider turn (T.radius) if it shows.
TurtleRun.BEAST = { every = 34, load = math.ceil(T.load * 34 / T.every) }
-- Where one stops, from TurtleRun.at: its ramp is further back on it. unit, rear: its rig's (Shellrazer.build).
function TurtleRun.shift(unit: number, rear: number, size: number): CFrame
	return CFrame.new(0, 0, ramp.rear * ramp.scale * size - rear * unit)
end

-- An attackers' beast, `size` times a delivery's, that stands with its ramp's foot at `foot`, toward the defenders (+z).
-- Returns where it stands, and its ramp as path gives it.
function TurtleRun.camp(foot: Vector3, size: number): (Vector3, Vector3, Vector3, Vector3)
	local top, joint, down = TurtleRun.path(Vector3.zero, 0)
	local at = foot + Vector3.new(down.X, 0, down.Z) * size
	local function place(p: Vector3): Vector3
		return at + Vector3.new(-p.X, p.Y, -p.Z) * size
	end
	return at, place(top), place(joint), place(down)
end

-- Who gets a turtle's `load` troops, in the order they run down, `squad` at a time to whoever has the fewest for their
-- weight. list: { { n, weight, room } }; what's past everyone's room goes to the last. Adds what they get to n.
function TurtleRun.allot(list, load: number, squad: number): { any }
	local out = {}
	while #out < load do
		local best = nil
		for _, e in list do
			if e.room > 0 and (not best or e.n / e.weight < best.n / best.weight) then
				best = e
			end
		end
		best = best or list[#list]
		local take = math.min(squad, load - #out, if best.room > 0 then best.room else squad)
		for _ = 1, take do
			table.insert(out, best)
		end
		best.n += take
		best.room -= take
	end
	return out
end

function TurtleRun.selfTest()
	local function near(a: Vector3, b: Vector3): boolean
		return (a - b).Magnitude < 0.01
	end
	local edge = T.inset + T.out
	local first, last = TurtleRun.at(0), TurtleRun.at(TurtleRun.TOTAL - T.fade)
	assert(near(first.Position, Vector3.new(T.radius, 0, edge)) and near(first.RightVector, -Vector3.zAxis), "it walks in toward the battle")
	assert(near(last.Position, Vector3.new(-T.radius, 0, edge)) and near(last.RightVector, Vector3.zAxis), "it walks straight back out")
	local stop, d, ramp = TurtleRun.at(TurtleRun.OPEN)
	assert(near(stop.Position, Vector3.zero) and d == 0 and ramp > 0.999, "stopped, ramp down, when the troops leave")
	assert(near(stop:VectorToWorldSpace(Vector3.zAxis), -Vector3.zAxis), "its right flank, the ramp's side, faces the battle")
	assert(select(3, TurtleRun.at(TurtleRun.SHUT)) > 0.999 and select(3, TurtleRun.at(TurtleRun.LEAVE)) == 0, "ramp up before it leaves")
	for t = T.every, TurtleRun.TOTAL, 0.25 do -- allow for the longer juvenile silhouette
		local gap = (TurtleRun.at(t).Position - TurtleRun.at(t - T.every).Position).Magnitude
		assert(gap > 140, "Config.Turtle.every: the next turtle would walk into this one")
	end

	local hero, general = { n = 0, weight = 1, room = 30 }, { n = 0, weight = 2, room = 40 }
	local out = TurtleRun.allot({ hero, general }, 100, 20)
	assert(#out == 100 and hero.n == 30 and general.n == 70 and out[1] == hero, "a full load; what's past the caps goes to the General")
end

return TurtleRun
