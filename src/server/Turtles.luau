-- War turtles: how creeps reach the battle (Config.Turtle). While any are wanted, a turtle walks in to the map's edge on
-- the defenders' side every T.every seconds, T.load troops run down its ramp and on to the stash, and it walks off.
-- The turtle itself is only timings here (TurtleRun): a Configuration in workspace.Turtles that each client draws from.
-- Who the troops are for, and what they do at the stash, is Main's (the hooks).
-- The attackers come off turtles too: dragons that stand at the opposite edge for the whole battle, ramps down (stand, pour).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local TurtleModel = require(ReplicatedStorage.Shared.TurtleModel)
local TurtleRun = require(ReplicatedStorage.Shared.TurtleRun)
local Bugs = require(script.Parent.Bugs)
local Nav = require(script.Parent.Nav)

local T = Config.Turtle
local ARRIVED = Config.Stash.radius + Config.Platoon.muster + 10 -- studs from the stash a troop's run ends

local Turtles = {}

local folder = Instance.new("Folder")
folder.Name = "Turtles"
folder.Parent = workspace

local hooks = nil
-- Troops on their way: { b, e, from, to (the ramp's top and foot), down (seconds it takes), t0 (when it left the top; nil: it's
-- off the ramp) }. A dragon's have land (called once it's off the ramp) and an empty e.
local runners = {}
local due = 0 -- troops still aboard turtles on their way

-- The z of the map's edge on one side: 1 the defenders', -1 the attackers'.
local function edge(side: number): number
	local map = workspace:FindFirstChild("Map") :: Model
	local ground = map:FindFirstChild("Ground") :: BasePart?
	local cf, size
	if ground then
		cf, size = ground.CFrame, ground.Size
	else
		cf, size = map:GetBoundingBox()
	end
	return cf.Z + side * size.Z / 2
end

-- Where a turtle stops: in line with the stash, T.inset inside the defenders' edge.
function Turtles.stop(): Vector3
	return Vector3.new(Bugs.stash.pos.X, 0, edge(1) - T.inset)
end

-- Stands a dragon turtle (a name in TurtleModel.dragons) just off the attackers' edge, `x` studs along it from the stash,
-- its ramps ending on the map. Returns it ({ at, ramps, s, next }, for pour), where its troops gather, and its model, to parent.
function Turtles.stand(name: string, x: number): (any, Vector3, Model)
	local d, R = TurtleModel.dragons[name], TurtleModel.RAMP
	local foot = Vector3.new(Bugs.stash.pos.X + x, 0, edge(-1) + Config.War.inset)
	local at = foot - Vector3.new(0, 0, (R.z + R.reach) * d.scale)
	local model = TurtleModel.dragon(name)
	model:TranslateBy(at) -- it's made side on already, its ramps toward +z
	local campX, campZ = Nav.free(foot.X, foot.Z)
	return { at = at, ramps = d.ramps, s = d.scale, next = 0 }, Vector3.new(campX, 0, campZ), model
end

-- The next attacker off a dragon, its ramps taking turns. land(bug) runs once it's down, unless it dies first.
function Turtles.pour(dragon, stats, land: (any) -> ())
	local R, s = TurtleModel.RAMP, dragon.s
	dragon.next = dragon.next % #dragon.ramps + 1
	local top = dragon.at + Vector3.new(dragon.ramps[dragon.next], R.y, R.z) * s + Vector3.new((math.random() - 0.5) * R.width * 0.8, 0, 0)
	local x, z = Nav.free(top.X, top.Z + R.reach * s)
	local b = Bugs.spawn("Enemy", stats, top)
	local now = os.clock()
	b.hover, b.stun = top.Y, now + 1
	-- Down at the same pace as off a delivery turtle, whose ramp is as steep.
	table.insert(runners, { b = b, e = {}, from = top, to = Vector3.new(x, 0, z), down = TurtleRun.DOWN * top.Y / TurtleRun.HINGE.Y, t0 = now, land = land })
end

local BEHIND = 1.2 -- seconds after a player the first of their troops follows them down the ramp

-- troops: who they're for, an entry each, on a Warband Turtle; nil: a delivery's, allotted once its ramp is down.
-- lead: it's a player's own turtle (Arrival.luau), already there, its ramp down in this many seconds; the player goes first.
function Turtles.send(stop: Vector3, troops: { any }?, lead: number?)
	local ahead = if lead then TurtleRun.OPEN - lead else 0 -- how far into its trip it starts
	local load = if troops then #troops else T.load
	if not troops then
		due += load
	end
	local run = Instance.new("Configuration")
	run.Name = "Turtle"
	run:SetAttribute("Start", workspace:GetServerTimeNow() - ahead)
	run:SetAttribute("Stop", stop)
	run:SetAttribute("Warband", troops ~= nil and not lead)
	run.Parent = folder
	task.delay(TurtleRun.TOTAL - ahead, run.Destroy, run)

	task.wait(TurtleRun.OPEN - ahead + if lead then BEHIND else 0)
	local began = os.clock()
	local list = troops or hooks.allot(load)
	local hinge = TurtleRun.HINGE
	for i = 1, load do
		while os.clock() < began + (i - 1) * T.unload / math.max(load, T.load) do -- a bigger load goes faster: the ramp comes up on time
			task.wait()
		end
		if not troops then
			due -= 1
		end
		local from = stop + Vector3.new(math.random() * 10 - 5, hinge.Y, -hinge.Z)
		local b = hooks.raise(list[i], i, from)
		if b then
			b.running = true -- it makes for the stash at a run, whatever its orders (Bugs.step)
			b.hover, b.stun = from.Y, os.clock() + 1
			table.insert(runners, { b = b, e = list[i], from = from, to = Vector3.new(from.X, 0, from.Z - TurtleRun.REACH), down = TurtleRun.DOWN, t0 = os.clock() })
		end
	end
end

-- War Turtle creeps (WarTurtle.luau) wait in the same line: one takes a delivery's turn, and walks straight on into battle.
-- h.fortress(): whether one is due. h.enter(stop): sends it in, past where deliveries stop.
-- h.board(n): who the next Warband Turtle's troops are for, an entry each, at most about n; none: no warband is waiting.
-- Each of the three with something to send takes its turn.
-- h.wanted(): troops the battle has room and reserves for. h.allot(n): who the next n are for, an entry each.
-- h.raise(entry, i, at): spawns the i-th, or nil if there's none left. h.arrive(entry, bug, more): it reached the
-- stash; more: others for that entry's owner are still on their way. Doesn't return.
function Turtles.run(h)
	hooks = h
	local stop = Turtles.stop()
	-- Each sends its turtle if it has one to send, and says whether it did.
	local line = {
		function(): boolean
			if hooks.fortress() then
				hooks.enter(stop)
				return true
			end
			return false
		end,
		function(): boolean
			local troops = hooks.board(Config.Warband.load)
			if #troops > 0 then
				task.spawn(Turtles.send, stop, troops)
			end
			return #troops > 0
		end,
		function(): boolean
			if hooks.wanted() > due then
				task.spawn(Turtles.send, stop)
				return true
			end
			return false
		end,
	}
	local last = 0 -- whose turn the last one was
	while true do
		local sent = false
		for i = 1, #line do
			local k = (last + i - 1) % #line + 1
			if line[k]() then
				last, sent = k, true
				break
			end
		end
		task.wait(if sent then T.every else 1)
	end
end

-- Every simulation tick, before Bugs.step: troops down the ramp, then off to the hooks once they reach the stash.
function Turtles.tick(now: number)
	for i = #runners, 1, -1 do
		local r = runners[i]
		local b = r.b
		if b.hp <= 0 then
			table.remove(runners, i)
		elseif r.t0 then
			local a = (now - r.t0) / r.down
			if a < 1 and not b.air then
				local p = r.from:Lerp(r.to, a)
				b.x, b.z, b.hover = p.X, p.Z, p.Y
				b.stun = now + 1 -- Bugs.step leaves it to us
			else
				b.hover, b.stun, r.t0 = nil, nil, nil
				if r.land then
					table.remove(runners, i)
					r.land(b)
				end
			end
		else
			local dx, dz = b.x - Bugs.stash.pos.X, b.z - Bugs.stash.pos.Z
			if dx * dx + dz * dz < ARRIVED * ARRIVED then
				table.remove(runners, i)
				b.running = nil
				local more = false
				for _, o in runners do
					more = more or (o.e.owner == r.e.owner and o.b.hp > 0)
				end
				hooks.arrive(r.e, b, more)
			end
		end
	end
end

return Turtles
