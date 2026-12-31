-- War turtles: how creeps reach the battle (Config.Turtle). While any are wanted, a turtle walks in to the map's edge on
-- the defenders' side every T.every seconds, T.load troops run down its ramp and on to the stash, and it walks off.
-- The turtle itself is only timings here (TurtleRun): a Configuration in workspace.Turtles that each client draws from.
-- Who the troops are for, and what they do at the stash, is Main's (the hooks).
-- The attackers come off turtles too: dragons that stand at the opposite edge for the whole battle, ramps down (stand, pour).
-- The Spider Conclave's are tarantulas and the rodents' are hogs, on either side (Sides.luau's beasts; standBeast).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local TurtleModel = require(ReplicatedStorage.Shared.TurtleModel)
local TurtleRun = require(ReplicatedStorage.Shared.TurtleRun)
local Sides = require(ReplicatedStorage.Shared.Sides)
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
local destinations = {}
local due = 0 -- troops still aboard turtles on their way
local generation=0
function Turtles.cancel()
	generation+=1
	due=0
	table.clear(runners)
	table.clear(destinations)
	folder:ClearAllChildren()
end

-- A wing reassignment also redirects troops still aboard or descending the ramp.
function Turtles.reassign(plr, destination)
	destinations[plr] = destination
	for _, r in runners do
		if r.e.owner == plr and r.e.destination then
			r.e.destination, r.b.march = destination, destination
		end
	end
end

-- The z of the map's edge on one side: 1 the defenders', -1 the attackers'.
function Turtles.edge(side: number): number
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
	return Vector3.new(Bugs.stash.pos.X, 0, Turtles.edge(1) - T.inset)
end

-- Stands a dragon turtle (a name in TurtleModel.dragons) just off the attackers' edge, `x` studs along it from the stash,
-- its ramps ending on the map. Returns it ({ at, ramps, s, next }, for pour), where its troops gather, and its model, to parent.
function Turtles.stand(name: string, x: number): (any, Vector3, Model)
	local d, R = TurtleModel.dragons[name], TurtleModel.RAMP
	local foot = Vector3.new(Bugs.stash.pos.X + x, 0, Turtles.edge(-1) + Config.War.inset)
	local at = foot - Vector3.new(0, 0, (R.z + R.reach) * d.scale)
	local model = TurtleModel.dragon(name)
	model:TranslateBy(at) -- it's made side on already, its ramps toward +z
	local campX, campZ = Nav.free(foot.X, foot.Z)
	return { at = at, ramps = d.ramps, s = d.scale, next = 0 }, Vector3.new(campX, 0, campZ), model
end

-- A Lobby Beast (a name in Beasts.kinds) in a dragon's place, as big as an Adult Shellrazer, until the next cancel. Clients
-- draw it. Returns it, for pour. camp: stand's second.
local SIZE = 2 -- times a delivery's
function Turtles.standBeast(name: string, camp: Vector3): any
	local at, top, joint, foot = TurtleRun.camp(camp, SIZE)
	local run = Instance.new("Configuration")
	run.Name = "Turtle"
	run:SetAttribute("Beast", name)
	run:SetAttribute("Size", SIZE)
	run:SetAttribute("Start", workspace:GetServerTimeNow())
	run:SetAttribute("Stop", at)
	run.Parent = folder
	return { top = top, joint = joint, foot = foot }
end

-- The next attacker off a dragon, its ramps taking turns. land(bug) runs once it's down, unless it dies first.
function Turtles.pour(dragon, stats, land: (any) -> ())
	if dragon.joint then
		local lane = Vector3.new((math.random() - 0.5) * 18, 0, 0) -- (its ramp is 24 wide)
		local top, foot = dragon.top + lane, dragon.foot + lane
		local x, z = Nav.free(foot.X, foot.Z)
		local b, now = Bugs.spawn("Enemy", stats, top), os.clock()
		b.hover, b.stun = top.Y, now + 1
		table.insert(runners, { b = b, e = {}, from = top, joint = dragon.joint + lane, to = Vector3.new(x, 0, z), down = 2.2 * top.Y / 18, t0 = now, land = land })
		return
	end
	local R, s = TurtleModel.RAMP, dragon.s
	dragon.next = dragon.next % #dragon.ramps + 1
	local top = dragon.at + Vector3.new(dragon.ramps[dragon.next], R.y, R.z) * s + Vector3.new((math.random() - 0.5) * R.width * 0.8, 0, 0)
	local x, z = Nav.free(top.X, top.Z + R.reach * s)
	local b = Bugs.spawn("Enemy", stats, top)
	local now = os.clock()
	b.hover, b.stun = top.Y, now + 1
	-- Down at the same pace as off a delivery turtle, whose ramp is as steep.
	table.insert(runners, { b = b, e = {}, from = top, to = Vector3.new(x, 0, z), down = 2.2 * top.Y / 18, t0 = now, land = land })
end

local sent = 0 -- turtles so far: a side's beasts take turns
local function beast(): string?
	local beasts = Sides.ours.beasts
	sent += 1
	return beasts and beasts[sent % #beasts + 1]
end

local BEHIND = 1.2 -- seconds after a player the first of their troops follows them down the ramp

-- troops: who they're for, an entry each, on a Warband Turtle; nil: a delivery's, allotted once its ramp is down.
-- lead: it's a player's own turtle (Arrival.luau), already there, its ramp down in this many seconds; the player goes first.
function Turtles.send(stop: Vector3, troops: { any }?, lead: number?)
	local trip=generation
	local ahead = if lead then TurtleRun.OPEN - lead else 0 -- how far into its trip it starts
	local kind = beast()
	local load = if troops then #troops elseif kind then TurtleRun.BEAST.load else T.load
	if not troops then
		due += load
	end
	local run = Instance.new("Configuration")
	run.Name = "Turtle"
	run:SetAttribute("Start", workspace:GetServerTimeNow() - ahead)
	run:SetAttribute("Stop", stop)
	run:SetAttribute("Beast", kind)
	run.Parent = folder
	task.delay(TurtleRun.TOTAL - ahead, run.Destroy, run)

	task.wait(TurtleRun.OPEN - ahead + if lead then BEHIND else 0)
	if trip~=generation then return end
	local began = os.clock()
	local dispatch = T.unload - .35 - (if lead then BEHIND else 0)
	local list = troops or hooks.allot(load)
	for i = 1, load do
		while os.clock() < began + (i - 1) * dispatch / math.max(load, T.load) do -- a bigger load goes faster: the ramp comes up on time
			task.wait()
		end
		if trip~=generation then return end
		if not troops then
			due -= 1
		end
		local from,joint,foot = TurtleRun.path(stop,((i-1)%5-2)*2.1)
		local b = hooks.raise(list[i], i, from)
		if b then
			b.running = true -- it makes for the stash at a run, whatever its orders (Bugs.step)
			if list[i].destination and destinations[list[i].owner] then
				list[i].destination = destinations[list[i].owner]
			end
			if list[i].destination then b.march=list[i].destination end
			b.hover, b.stun = from.Y, os.clock() + 1
			table.insert(runners, { b = b, e = list[i], from = from, joint=joint, to = foot, down = TurtleRun.DOWN, t0 = os.clock() })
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
		local trip=generation
		local deadline=os.clock()+(if not sent then 1 elseif Sides.ours.beasts then TurtleRun.BEAST.every else T.every)
		repeat
			task.wait(math.clamp(deadline-os.clock(),0,1))
		until trip~=generation or os.clock()>=deadline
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
			local flies = b.stats.flight ~= nil -- a dragonfly flies straight off the top of the ramp
			local a = if flies then 1 else (now - r.t0) / r.down
			if a < 1 and not b.air then
				local p = if r.joint then TurtleRun.point(r.from,r.joint,r.to,a) else r.from:Lerp(r.to,a)
				b.x, b.z, b.hover = p.X, p.Z, p.Y
				b.stun = now + 1 -- Bugs.step leaves it to us
			else
				if r.joint and not b.air and not flies then b.x,b.z=r.to.X,r.to.Z end
				b.hover, b.stun, r.t0 = if flies then b.hover else nil, nil, nil
				if r.land then
					table.remove(runners, i)
					r.land(b)
				end
			end
		else
			local dst = r.e.destination or Bugs.stash.pos
			local dx, dz = b.x - dst.X, b.z - dst.Z
			local near = if b.stats.flight then math.max(ARRIVED, 90) else ARRIVED -- (a dragonfly can't turn tight enough to hit the spot)
			if dx * dx + dz * dz < near * near then
				table.remove(runners, i)
				b.running = nil
				if r.e.destination then b.march=nil end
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
