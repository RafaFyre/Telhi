-- How an elevator (tools/build-huge-fort.py's, tagged Elevator) goes: the doors shut, the car travels, the doors open. The server only says from which
-- height to which, and when it set off (attributes From, To and Start); every client works out the rest, so all see the same.
local Lift = {}

Lift.DOORS = 1.2 -- seconds the doors take to open, or shut
Lift.REACH = 14 -- studs from its button a hero can call it

function Lift.time(from: number, to: number): number -- seconds, doors and all
	return if from == to then 0 else 2 * Lift.DOORS + 1.5 + math.abs(to - from) / 30
end

-- t: seconds since it set off -> the car's height, the stop whose doors aren't shut, and how far those are open (0 to 1)
function Lift.at(from: number, to: number, t: number): (number, number, number)
	local whole = Lift.time(from, to)
	if t >= whole then
		return to, to, 1
	end
	local k = math.clamp((t - Lift.DOORS) / (whole - 2 * Lift.DOORS), 0, 1)
	local open = math.max(1 - t / Lift.DOORS, 1 - (whole - t) / Lift.DOORS)
	return from + (to - from) * k * k * (3 - 2 * k), if k < 0.5 then from else to, math.clamp(open, 0, 1)
end

-- A model's stops, from the bottom up, by their names: "Stop 425 MAGAZINE".
function Lift.stops(model: Instance): { { height: number, name: string, model: Instance } }
	local stops = {}
	for _, m in model:GetChildren() do
		local height, name = m.Name:match("^Stop (%d+) (.+)$")
		if height then
			table.insert(stops, { height = tonumber(height) :: number, name = name :: string, model = m })
		end
	end
	table.sort(stops, function(a, b) return a.height < b.height end)
	return stops
end

return Lift
