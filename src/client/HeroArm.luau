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

-- On a wall the whole camera is tipped so the wall is its floor: Roblox's own camera only turns upright, so it keeps
-- turning upright (`own`), and what's on screen is that, tipped onto the surface (`onto`), less what is still easing (`lag`).
local EASE = 0.15 -- seconds, about: how fast it swings over to a new surface
HeroArm.close = 0 -- 0 to 1: how far it has closed in on an execution (Execution.luau), from the hero's right
local CLOSE, ROUND = 0.35, math.rad(40) -- how much nearer, and how far round
local onto, lag = CFrame.identity, CFrame.identity
local tipped = false -- on a surface, or still swinging back from one
local own: CFrame? = nil
local slip = Vector3.zero -- from the hero's middle to where the arm still holds, after a jump from surface to surface
local eye = Vector3.zero -- from the hero's root to the camera, last frame
local held: Vector3?, from: Vector3? = nil, nil -- the arm's middle last frame, and when it was put on a new surface

-- How the camera is turned once it's done swinging: what the move keys go by.
function HeroArm.turn(): CFrame
	return onto * (own or workspace.CurrentCamera.CFrame.Rotation)
end

-- The hero stands on a surface with this normal now. The picture doesn't jump: it swings over from where it is.
function HeroArm.up(n: Vector3)
	local was = onto.UpVector
	if was:Dot(n) > 0.99999 then
		return
	end
	local axis = was:Cross(n)
	local by = CFrame.fromAxisAngle(if axis.Magnitude > 1e-3 then axis.Unit else HeroArm.turn().RightVector, math.atan2(axis.Magnitude, was:Dot(n)))
	own = own or workspace.CurrentCamera.CFrame.Rotation
	onto, lag = by * onto, lag * by:Inverse()
	if n.Y > 0.99999 then -- upright again: all that's left is which way it faces, which is Roblox's camera's to keep
		own, onto = onto * own :: CFrame, CFrame.identity
	end
	tipped, from = true, from or held
end

-- Upright at once: a new body, or another camera has the screen.
function HeroArm.reset()
	onto, lag, tipped, own, slip, held, from = CFrame.identity, CFrame.identity, false, nil, Vector3.zero, nil, nil
end

-- Before the controls and Roblox's camera read the camera: gives them back their upright one.
function HeroArm.before()
	local cam = workspace.CurrentCamera
	if (tipped or HeroArm.close > 0) and own and cam.CameraType == Enum.CameraType.Custom then
		cam.CFrame = own + cam.CFrame.Position
	end
end

-- Before `tip`: turns Roblox's camera to bring `at` under the crosshair, which is `y` down the screen (LockOn).
local TURN = 0.04 -- seconds, about: how fast it gets there
local STEEP = math.rad(80) -- as far up or down as Roblox's own camera goes
function HeroArm.face(root: BasePart, at: Vector3, y: number, dt: number)
	local cam = workspace.CurrentCamera
	local d = onto:VectorToObjectSpace(at - root.CFrame.Position - eye)
	if d.Magnitude < 1 then
		return
	end
	d = d.Unit
	local up = math.atan((1 - 2 * y) * math.tan(math.rad(cam.FieldOfView) / 2)) -- the crosshair's angle above the screen's middle
	local pitch, yaw = cam.CFrame:ToOrientation()
	local k = 1 - math.exp(-dt / TURN)
	local round = (math.atan2(-d.X, -d.Z) - yaw + math.pi) % (2 * math.pi) - math.pi
	pitch += (math.clamp(math.asin(d.Y) - up, -STEEP, STEEP) - pitch) * k
	cam.CFrame = CFrame.fromOrientation(pitch, yaw + round * k, 0) + cam.CFrame.Position
end

-- After Roblox's camera has turned: how to turn the one on screen.
function HeroArm.tip(dt: number): CFrame
	own = workspace.CurrentCamera.CFrame.Rotation
	if tipped then
		local k = 1 - math.exp(-dt / EASE)
		lag, slip = lag:Lerp(CFrame.identity, k), slip * (1 - k)
		local _, left = lag:ToAxisAngle()
		if math.abs(left) < 0.002 and slip.Magnitude < 0.01 and not from then
			lag, slip = CFrame.identity, Vector3.zero
			tipped = onto.UpVector.Y < 0.99999
		end
	end
	return CFrame.Angles(0, ROUND * HeroArm.close, 0) * lag * onto * own :: CFrame
end

local skip: { Instance } = {}
local rays = RaycastParams.new()
rays.RespectCanCollide = true

-- The camera's frame, turned as `turn` is, or as it starts: behind the hero, looking down a little.
function HeroArm.frame(char: Model, root: BasePart, turn: CFrame?): CFrame
	local cam = workspace.CurrentCamera
	local model = char:FindFirstChild("HeroBody")
	local height = math.max(SMALL, model and model:GetAttribute("Height") or 0)
	local middle = root.CFrame * Vector3.new(0, height / 2 - ROOT_Y, 0)
	if turn then
		if from then
			slip, from = from - middle, nil
		end
		middle += slip
		held = middle
	end
	local tanY = math.tan(math.rad(cam.FieldOfView) / 2)
	local view = cam.ViewportSize
	local aspect = view.X / math.max(1, view.Y)
	local width = model and model:GetAttribute("Width") or 0
	local back = math.max(height / TALL, width / (WIDE * aspect)) / (2 * tanY) * (1 - CLOSE * HeroArm.close)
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
	skip[1] = root -- all of the hero that's solid (HeroBody's mount): setting the filter to its whole model each frame is costly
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
	eye = middle + arm - root.CFrame.Position
	return turn.Rotation + middle + arm
end

return HeroArm
