-- Lock-on (middle mouse, Hero.client): the camera holds the enemy nearest the crosshair under it, and your shots go
-- ahead of it, to where it'll be when they get there. Pressing again lets go; so does its death, or its getting away.
-- ShiftLock turns the camera and colors the crosshair.
-- shortcut: only bugs drawn one by one; a block so far off that it's drawn whole has nobody to lock on to.
local Players = game:GetService("Players")
local Surfaces = require(game:GetService("ReplicatedStorage").Shared.Surfaces)

local LockOn = {}

local REACH = 500 -- studs: how far off you can lock on
local LOSE = 600 -- studs: how far it has to get to shake you off
local CONE = 0.2 -- how far from the crosshair it may be, as a share of its distance (about 11 degrees)
local STEADY = 0.1 -- seconds, about: its velocity is smoothed over this
local LATE = 0.1 -- seconds behind the server everything is drawn, besides the ping (BugView glides between 10 Hz records)

local player = Players.LocalPlayer
local BugView -- required at the first lock: by then a battle has loaded it
local bug, body = nil, nil :: BasePart? -- what's locked on: a BugView record, or an enemy hero's root
local at: Vector3?, velocity = nil, Vector3.zero

local rays = RaycastParams.new()
rays.RespectCanCollide = true

local function alive(root: BasePart): boolean
	local hum = root.Parent and root.Parent:FindFirstChildOfClass("Humanoid")
	return hum ~= nil and hum.Health > 0
end

-- The living enemy heroes' roots (PVP). Those of a Revelation wear their side's color over their heads (HeroBody.tag), as you do.
function LockOn.rivals(): { BasePart }
	local function colorOf(char: Instance?): Color3?
		local tag = char and char:FindFirstChild("SideTag", true)
		local text = tag and tag:FindFirstChildOfClass("TextLabel")
		return text and text.TextColor3
	end
	local mine, out = colorOf(player.Character), {}
	for _, m in workspace:GetChildren() do
		local root = m:IsA("Model") and m ~= player.Character and m:FindFirstChild("HumanoidRootPart")
		if root and alive(root) then
			local color = colorOf(m)
			if m:GetAttribute("Foe") or mine and color and color ~= mine then
				table.insert(out, root)
			end
		end
	end
	return out
end

function LockOn.clear()
	bug, body, at, velocity = nil, nil, nil, Vector3.zero
end

-- Locks on to the enemy nearest the crosshair's ray (`way`: a unit vector) that's in sight, or lets go of the one there is.
function LockOn.toggle(from: Vector3, way: Vector3, root: BasePart)
	if at then
		LockOn.clear()
		return
	end
	BugView = BugView or require(script.Parent.BugView)
	rays.FilterDescendantsInstances = { root, workspace:FindFirstChild("Bugs") }
	local best = CONE
	local function try(p: Vector3, radius: number): boolean
		local off = p - from
		local along = off:Dot(way)
		if along <= 0 or along > REACH then
			return false
		end
		local wide = ((off - way * along).Magnitude - radius) / along
		if wide >= best then
			return false
		end
		local hit = workspace:Raycast(from, off, rays)
		local first = Surfaces.pileOn(from, if hit then hit.Position else p) or hit and hit.Position
		if first and (first - p).Magnitude > radius + 3 then
			return false -- behind something
		end
		best, at = wide, p
		return true
	end
	local now = os.clock()
	local defends = player:GetAttribute("Revelation") == "defend" -- the enemies' side everywhere else
	for _, v in BugView.bugs do
		if (v.ally == true) == defends and try(BugView.position(v, now), BugView.look(v).radius) then
			bug = v
		end
	end
	for _, r in LockOn.rivals() do
		if try(r.Position, 2) then
			bug, body = nil, r
		end
	end
end

-- Once a frame. Where the locked enemy is now, or nil: none, or it's dead or gone.
function LockOn.step(from: Vector3, dt: number): Vector3?
	if not at then
		return nil
	end
	local was, p = bug, nil
	if body then
		p = if alive(body) then body.Position else nil
	else
		bug = BugView.current(bug)
		p = bug and BugView.position(bug, os.clock())
	end
	if not p or (p - from).Magnitude > LOSE then
		LockOn.clear()
		return nil
	end
	if bug == was and dt > 0 then -- (a new record of it stands a little off the old one)
		velocity = velocity:Lerp((p - at) / dt, 1 - math.exp(-dt / STEADY))
	end
	at = p
	return p
end

-- Where to aim from `from` to hit the locked enemy with something doing `speed` studs a second; nil if there's none.
function LockOn.lead(from: Vector3, speed: number): Vector3?
	if not at then
		return nil
	end
	local late = LATE + player:GetNetworkPing()
	local aim = at
	for _ = 1, 8 do -- the further ahead, the longer the shot flies: this settles on it
		aim = at + velocity * math.min(1.5, late + (aim - from).Magnitude / speed)
	end
	return aim
end

return LockOn
