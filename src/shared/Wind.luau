-- The one wind every flag blows in: it goes slowly round the compass, by the server's clock, so it's the same for every player.
local Wind = {}

local AROUND = 300 -- seconds to go all the way round

-- The way it blows, as the yaw of a model facing that way (models face -Z).
function Wind.yaw(): number
	return workspace:GetServerTimeNow() % AROUND / AROUND * 2 * math.pi
end

function Wind.direction(): Vector3
	local yaw = Wind.yaw()
	return Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
end

-- A flag's hoist (at its pole, +Y up it, +X out along the cloth) turned round the pole to stream downwind.
function Wind.turn(hoist: CFrame): CFrame
	local to = hoist:VectorToObjectSpace(Wind.direction())
	return hoist * CFrame.Angles(0, math.atan2(-to.Z, to.X), 0)
end

-- Has Wind.client.luau turn a stiff flag. pole: where its hoist is, in the cloth's own space.
function Wind.fly(cloth: BasePart, pole: CFrame)
	cloth.PivotOffset = pole
	cloth:AddTag("WindFlag")
end

return Wind
