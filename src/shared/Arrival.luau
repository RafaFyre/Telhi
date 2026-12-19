-- Your arrival at a battle, timed the same on the server (server/Arrival.luau: the turtle, your troops, no harm done to
-- you meanwhile) and your client (client/Arrival.client.luau: your run to the stash and the camera). Times are seconds
-- from when your hero steps onto the ramp.
local TurtleRun = require(script.Parent.TurtleRun)

local Arrival = {}

Arrival.MODES = { Onslaught = true, QuickMatch = true, Campaign = true } -- the modes you arrive in
Arrival.LEAD = 1 -- the screen is black this long before you step off, while the ramp comes down

-- How long each shot lasts: down the ramp, the wide shot from touchdown, the frontline, across the map, back to you.
Arrival.SHOTS = { TurtleRun.DOWN, 3.5, 3.5, 4, 2.8 }
Arrival.LENGTH = 0
for _, s in Arrival.SHOTS do
	Arrival.LENGTH += s
end
Arrival.RUN_END = Arrival.LENGTH - 0.6 -- you reach the stash just before you get the controls back

-- The ramp's top and foot, for a turtle stopped at `stop`, its ramp side to the battle (-z).
function Arrival.ramp(stop: Vector3): (Vector3, Vector3)
	local h = TurtleRun.HINGE
	return stop + Vector3.new(0, h.Y, -h.Z), stop + Vector3.new(0, 0, -h.Z - TurtleRun.REACH)
end

return Arrival
