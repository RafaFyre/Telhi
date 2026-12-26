-- Arrivals (Shared/Arrival.luau): at the start of each battle, and when you join one, your own turtle sets you and your
-- warband's first slots down at the map's edge and you run to the stash. Your client moves your hero and the camera; here
-- is the turtle, the way to the stash, and keeping you from harm until you have the controls.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Shared = require(ReplicatedStorage.Shared.Arrival)
local Bugs = require(script.Parent.Bugs)
local Nav = require(script.Parent.Nav)
local Turtles = require(script.Parent.Turtles)
local remote = require(script.Parent.Remote)("Arrival")

local Arrival = {}

-- Players' turtles stop beside the delivery turtles' spot, each in the next of these, so they don't stand in each other.
local FIRST, APART, SPOTS = 260, 155, 10 -- studs from the middle to the nearest, between two on a side, and how many
local nextSpot = 0

-- A client says once that it's ready to show an arrival; until then its hero waits where it spawned.
local ready: { [Player]: boolean } = {}
remote.OnServerEvent:Connect(function(plr)
	ready[plr] = true
end)
Players.PlayerRemoving:Connect(function(plr)
	ready[plr] = nil
end)
function Arrival.ready(plr: Player): boolean
	return ready[plr] == true
end

-- The corners of the way from `from` to beside the stash, as loose troops go (Nav's field), from first to last.
local function wayToStash(from: Vector3): { Vector3 }
	local stash = (Bugs.stash :: any).pos
	local x, z = Nav.free(from.X, from.Z)
	local steps = { Vector3.new(x, 0, z) }
	local walker: any = { x = x, z = z }
	for k = 0, 2000 do -- (cells: far more than any map is across)
		if k % 8 == 0 then
			walker.navAt = nil -- look for the stash again: a whole line across the map, so not from every cell
		end
		local to = Nav.toStash(walker, stash)
		if walker.navClear or to == stash then
			break
		end
		walker.x, walker.z = to.X, to.Z
		table.insert(steps, to)
	end
	local last = steps[#steps]
	local off = Vector3.new(last.X - stash.X, 0, last.Z - stash.Z)
	local stand = Config.Stash.radius + 8
	if off.Magnitude > stand then
		table.insert(steps, stash + off.Unit * stand)
	end
	-- Only the corners: from each, straight on until a step is out of sight.
	local path, i = { steps[1] }, 1
	while i < #steps do
		local j = i + 1
		while j < #steps and Nav.clear(steps[i].X, steps[i].Z, steps[j + 1].X, steps[j + 1].Z) do
			j += 1
		end
		table.insert(path, steps[j])
		i = j
	end
	return path
end

-- troops: who comes down the ramp after the player, as Turtles.send takes them.
function Arrival.start(plr: Player, hum: Humanoid, troops: { any }, destination: Vector3?)
	local k = nextSpot
	nextSpot = (nextSpot + 1) % SPOTS
	local stop = Turtles.stop() + Vector3.new((if k % 2 == 0 then 1 else -1) * (FIRST + k // 2 * APART), 0, 0)
	if destination then
		stop = Vector3.new(destination.X + (k%3-1)*130,0,stop.Z)
		Turtles.reassign(plr,destination)
		for _,e in troops do e.destination=destination end
	end
	local _, foot = Shared.ramp(stop)
	local shield = Instance.new("ForceField") -- stops TakeDamage, so nothing hurts you while you can't act
	shield.Visible = false
	shield.Parent = hum.Parent
	hum:SetAttribute("Arriving", true) -- no fall damage off the ramp (HeroBody.falls)
	task.delay(Shared.LEAD + Shared.LENGTH + 1, function()
		shield:Destroy()
		hum:SetAttribute("Arriving", nil)
	end)
	local path = if destination then {Vector3.new(foot.X,0,foot.Z),destination} else wayToStash(foot)
	remote:FireClient(plr, stop, workspace:GetServerTimeNow() + Shared.LEAD, path)
	task.spawn(Turtles.send, stop, troops, Shared.LEAD)
end

return Arrival
