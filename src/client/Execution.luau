-- Executions on screen (Executions.luau, server/Execute.luau): the glow on a staggered enemy, the button to finish one that's
-- beside you, what it goes through as it dies, and the camera closing in. The hero's own part is BugAnim's.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Executions = require(ReplicatedStorage.Shared.Executions)
local BugView = require(script.Parent.BugView)
local Gore = require(script.Parent.Gore)
local HeroArm = require(script.Parent.HeroArm)
local Soundscape = require(script.Parent.Soundscape)
local Ui = require(script.Parent.Ui)

local Execution = {}

local player = Players.LocalPlayer
local remote = ReplicatedStorage:WaitForChild("Execute") :: RemoteEvent
local ROOT_Y = 3 -- HeroBody.ROOT_Y: the root's centre above the feet
local EASE = 0.15 -- seconds to step up to it
local GLOW = Color3.fromRGB(255, 70, 20)

local function smooth(k: number): number
	k = math.clamp(k, 0, 1)
	return k * k * (3 - 2 * k)
end

local open: { [any]: { till: number, glow: Highlight } } = {} -- the staggered, by id; downed enemy heroes (HeroBody.hurt), by character
local function close(id: any)
	local o = open[id]
	if o then
		o.glow:Destroy()
		open[id] = nil
		local v = BugView.bugs[id]
		if v then
			v.posed = nil
		end
	end
end

-- How BugView stands a rig it would stand at `cf`. Staggered: it sways, bent over, on its feet.
local function reel(look, cf: CFrame, now: number): CFrame
	return cf * look.tilt:Inverse() * CFrame.new(0, -look.y, 0) * CFrame.Angles(-0.3 + 0.08 * math.sin(now * 5), 0, 0.12 * math.sin(now * 3.3)) * CFrame.new(0, look.y, 0) * look.tilt
end

-- In front of `root`, facing it, `t` seconds into `ex`. A body much heavier than a creep's isn't lifted as high.
function Execution.held(ex, t: number, look, root: BasePart, height: number): CFrame
	local out, up, tip, low = Executions.victim(ex, t)
	local y = look.y + (math.min(look.y, look.radius * 0.8) - look.y) * low + up * height * math.min(1, 5 / look.stats.mass)
	return root.CFrame * CFrame.new(0, y - ROOT_Y, -(root.Size.Z / 2 + look.radius + Executions.GAP + out * height)) * CFrame.Angles(0, math.pi, 0) * CFrame.Angles(tip, 0, 0) * look.tilt
end

local mine: { char: Model, root: BasePart, at: number, ex: any, from: CFrame, to: CFrame }? = nil

local function begin(id: any, char: Model, name: string)
	close(id)
	local ex, v, start = Executions.list[name], BugView.bugs[id], os.clock()
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return -- streamed out, or gone already
	end
	local model = char:FindFirstChild("HeroBody")
	local height = model and model:GetAttribute("Height") or 4
	local dies = ex.beats[#ex.beats]
	if v then
		v.posed = function(look, cf, now)
			local t = now - start
			-- in from where it stood; thrown, back out to where the server has it flying
			local k = smooth(t / EASE) * (if ex.throw then 1 - smooth((t - dies - 0.05) / 0.2) else 1)
			return cf:Lerp(Execution.held(ex, t, look, root, height), k)
		end
		task.delay(ex.move.time, function() -- it's dead by now, unless the hero left
			v.posed = nil
		end)
	end
	for i, at in ex.beats do
		task.delay(at, function()
			if root.Parent then
				local spot = root.CFrame * Vector3.new(0, 0, -root.Size.Z / 2 - 1)
				Gore.burst(if v and v.body then v.body.Position else spot, if i == #ex.beats then 50 else 20)
				Soundscape.play(if ex.shots and i > 1 then "shotgun" elseif i == #ex.beats then "slam" else "melee", spot, true)
			end
		end)
	end
	if char == player.Character then
		local from = root.CFrame
		local vic = if typeof(id) == "Instance" then id:FindFirstChild("HumanoidRootPart") :: BasePart? else nil -- (a hero's own fall is BugAnim's)
		local way = if v then (BugView.position(v, start) - root.Position) * Vector3.new(1, 0, 1)
			elseif vic then (vic.Position - root.Position) * Vector3.new(1, 0, 1)
			else from.LookVector
		way = if way.Magnitude > 0.1 then way else from.LookVector
		local gap = if v then root.Size.Z / 2 + BugView.look(v).radius + Executions.GAP
			elseif vic then root.Size.Z / 2 + vic.Size.Z / 2 + Executions.GAP
			else way.Magnitude
		local stand = root.Position + way - way.Unit * gap
		mine = { char = char, root = root, at = start, ex = ex, from = from, to = CFrame.lookAt(stand, stand + way) }
		player:SetAttribute("Executing", true) -- ShiftLock leaves the hero to us
	end
end

remote.OnClientEvent:Connect(function(what: string, id: any, a, b)
	if what == "Begin" then
		begin(id, a, b)
		return
	end
	if not id then
		return -- a hero too far off to be here
	end
	close(id)
	local glow = Instance.new("Highlight")
	glow.FillColor, glow.OutlineColor, glow.DepthMode = GLOW, GLOW, Enum.HighlightDepthMode.Occluded
	glow.Parent = player:WaitForChild("PlayerGui")
	open[id] = { till = os.clock() + a, glow = glow }
end)

-- The button, over the one you'd finish.
local prompt = Instance.new("BillboardGui")
prompt.Name = "ExecutePrompt"
prompt.Size, prompt.StudsOffset = UDim2.fromOffset(150, 34), Vector3.new(0, 3, 0)
prompt.AlwaysOnTop, prompt.Active, prompt.Enabled, prompt.ResetOnSpawn = true, true, false, false
prompt.Parent = player:WaitForChild("PlayerGui")
local target: any = nil
local button = Ui.button(prompt, "", UDim2.fromScale(1, 1), UDim2.new(), Ui.WHITE, function()
	Execution.try()
end)
local label = button:FindFirstChildWhichIsA("TextLabel", true) :: TextLabel

local sent = -math.huge
-- Finishes the enemy the button is on. False if there's none: the key does what it usually does.
function Execution.try(): boolean
	if not target then
		return player:GetAttribute("Executing") == true
	end
	if os.clock() - sent > 0.3 then
		sent = os.clock()
		remote:FireServer(target)
	end
	return true
end

local rays = RaycastParams.new()
rays.RespectCanCollide = true
local function pick(now: number): any
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	local mode = player:GetAttribute("Mode")
	if not hum or not root or hum.Health <= 0 or hum.FloorMaterial == Enum.Material.Air or not mode or mode == "Tutorial" or root.CFrame.UpVector.Y < 0.9
		or player:GetAttribute("Executing") or player:GetAttribute("Strategic") or player:GetAttribute("Arriving") then
		return nil
	end
	local best, near = nil, math.huge
	for id in open do
		local v = BugView.bugs[id]
		local vic = if typeof(id) == "Instance" then id:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
		if vic or v and v.model then
			local to = (if vic then vic.Position else BugView.position(v, now)) - root.Position
			local far = Vector2.new(to.X, to.Z).Magnitude - root.Size.Z / 2 - (if vic then vic.Size.Z / 2 else BugView.look(v).radius)
			if far < math.min(near, Executions.REACH) and math.abs(to.Y) < 5 then
				rays.FilterDescendantsInstances = if vic then { char, workspace.Bugs, id } else { char, workspace.Bugs }
				if not workspace:Raycast(root.Position, to, rays) then -- not through a wall
					best, near = id, far
				end
			end
		end
	end
	return best
end

-- Just after ShiftLock.
RunService:BindToRenderStep("TelhiExecution", Enum.RenderPriority.Camera.Value + 2, function(dt)
	local now = os.clock()
	for id, o in open do
		local v = BugView.bugs[id]
		local hum = if typeof(id) == "Instance" then id:FindFirstChildOfClass("Humanoid") else nil
		if now >= o.till or v and v.hp <= 0 or hum and hum.Health <= 0 then
			close(id)
		else
			o.glow.Adornee = if hum then id else v and v.model or nil
			o.glow.FillTransparency = 0.65 + 0.2 * math.sin(now * 9)
			if v then
				v.posed = reel
			end
		end
	end
	target = pick(now)
	local v = target and BugView.bugs[target]
	prompt.Enabled = target ~= nil
	if target then
		prompt.Adornee = if v then v.body else target:FindFirstChild("HumanoidRootPart")
		local by = UserInputService:GetLastInputType()
		label.Text = if by == Enum.UserInputType.Touch then "EXECUTE" elseif by == Enum.UserInputType.Gamepad1 then "X   EXECUTE" else "E   EXECUTE"
	end
	local m = mine
	if m then
		local t = now - m.at
		if t >= m.ex.move.back or player.Character ~= m.char or not m.root.Parent then
			mine = nil
		else
			m.root.CFrame = m.from:Lerp(m.to, smooth(t / EASE))
			m.root.AssemblyLinearVelocity = Vector3.zero
		end
	end
	local me = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local busy = if mine or me and me:GetAttribute("Downed") then true else nil -- down (HeroBody.hurt), you can't do anything either
	if player:GetAttribute("Executing") ~= busy then
		player:SetAttribute("Executing", busy)
	end
	HeroArm.close += ((if mine and not GuiService.ReducedMotionEnabled then 1 else 0) - HeroArm.close) * (1 - math.exp(-dt * 7))
	if HeroArm.close < 0.002 then
		HeroArm.close = 0
	end
end)

return Execution
