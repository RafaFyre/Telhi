-- The map camera's moves, kept apart from its input (MapCamera.client.luau) so they can be tested outside Roblox.
-- A view is a spot on the ground (focus), how far the camera stands from it (dist), and its turn and tilt.
local MapPan = {}

MapPan.NEAR = 40 -- closest it comes to the ground
local EASE = 12 -- how fast the shown view catches up with the wanted one, a second
local FLAT, STEEP = math.rad(40), math.rad(88) -- its tilt. Flatter than half the field of view (35) and the top of the screen has no ground to grab

-- From the focus toward the camera.
function MapPan.back(yaw: number, pitch: number): Vector3
	return CFrame.Angles(0, yaw, 0):VectorToWorldSpace(Vector3.new(0, math.sin(pitch), math.cos(pitch)))
end

-- Where the look direction `dir` meets the ground, from the focus, for each stud of dist.
function MapPan.under(back: Vector3, dir: Vector3): Vector3
	return back + dir * (back.Y / math.max(-dir.Y, 0.02))
end

-- How far off it must stand to see all of a map this wide and deep from above.
function MapPan.far(width: number, depth: number, fov: number, aspect: number): number
	return math.max(MapPan.NEAR, math.max(depth, width / aspect) / 2 / math.tan(math.rad(fov / 2)) * 1.1)
end

-- Zooms by `factor`, keeping the ground under the pointer (`under`) where it is on the screen.
function MapPan.zoom(goal, factor: number, under: Vector3, far: number)
	local dist = math.clamp(goal.dist * factor, MapPan.NEAR, far)
	goal.focus += under * (goal.dist - dist)
	goal.dist = dist
end

function MapPan.turn(goal, yaw: number, pitch: number)
	goal.yaw += yaw
	goal.pitch = math.clamp(goal.pitch + pitch, FLAT, STEEP)
end

-- Keeps the focus on the map.
function MapPan.keep(view, center: Vector3, width: number, depth: number)
	local f = view.focus
	view.focus = Vector3.new(
		math.clamp(f.X, center.X - width / 2, center.X + width / 2), f.Y,
		math.clamp(f.Z, center.Z - depth / 2, center.Z + depth / 2))
end

-- Eases the shown view toward the wanted one, the same at any frame rate. All by one share, so the ground under the
-- pointer also holds still through a zoom.
function MapPan.ease(shown, goal, dt: number)
	local a = 1 - math.exp(-EASE * dt)
	shown.focus += (goal.focus - shown.focus) * a
	for _, k in { "dist", "yaw", "pitch" } do
		shown[k] += (goal[k] - shown[k]) * a
	end
end

return MapPan
