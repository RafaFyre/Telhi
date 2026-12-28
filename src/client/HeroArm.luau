-- The camera behind your hero, on an arm fixed to it: the hero stands in the second quarter of the screen from the left
-- and fills three fifths of its height, whatever its size; a wide one stands further off, so it stays in its quarter. ShiftLock keeps the camera on it, Arrival's last shot ends on it.
local HeroArm = {}

local PITCH = math.rad(-20) -- how far down it looks to start with; the mouse turns it from there
local ACROSS, DOWN = 3 / 8, 0.53 -- where the hero's middle is on the screen (0 to 1, from the top left)
local TALL = 3 / 5 -- of the screen's height the hero fills
local WIDE = 1 / 4 -- of the screen's width it fills at most
local SMALL = 3.7 -- studs: the least height it frames for (the egg heroes' limbs reach past their bodies)
local ROOT_Y = 3 -- HeroBody.ROOT_Y: the root's centre above the feet
local THICK = 0.4 -- studs the camera keeps off walls and the ground

local skip: { Instance } = {}
local rays = RaycastParams.new()
rays.RespectCanCollide = true

-- The camera's frame, turned as `turn` is, or as it starts: behind the hero, looking down a little.
function HeroArm.frame(char: Model, root: BasePart, turn: CFrame?): CFrame
	local cam = workspace.CurrentCamera
	local model = char:FindFirstChild("HeroBody")
	local height = math.max(SMALL, model and model:GetAttribute("Height") or 0)
	local middle = root.CFrame * Vector3.new(0, height / 2 - ROOT_Y, 0)
	local tanY = math.tan(math.rad(cam.FieldOfView) / 2)
	local view = cam.ViewportSize
	local aspect = view.X / math.max(1, view.Y)
	local width = model and model:GetAttribute("Width") or 0
	local back = math.max(height / TALL, width / (WIDE * aspect)) / (2 * tanY)
	if not turn then
		local _, yaw = root.CFrame:ToOrientation()
		turn = CFrame.fromOrientation(PITCH, yaw, 0)
	end
	local arm = (turn :: CFrame).Rotation * Vector3.new(
		(1 - 2 * ACROSS) * back * tanY * aspect,
		(2 * DOWN - 1) * back * tanY,
		back
	)
	-- Something in the way shortens the whole arm, so the hero stays in its place on the screen.
	table.clear(skip)
	skip[1] = char
	for _ = 1, 8 do
		rays.FilterDescendantsInstances = skip
		local hit = workspace:Spherecast(middle, THICK, arm, rays)
		if not hit then
			break
		elseif hit.Instance.Transparency < 0.25 then
			arm = arm.Unit * hit.Distance
			break
		end
		table.insert(skip, hit.Instance) -- unseen: other heroes' roots, the map's edges
	end
	return turn.Rotation + middle + arm
end

return HeroArm
