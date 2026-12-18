-- Short-lived visual effects everyone sees. The server only queues them; once a frame the queue goes to every client
-- in one batch, and each client draws them (src/client/FxView.client.luau). Drawn here, every bolt and shell
-- replicated each of its moves to every player.
local RunService = game:GetService("RunService")
local remote = require(script.Parent.Remote)

local Fx = {}

-- Server-made things that should sit with the effects (Abilities' rally flags). Effects themselves are client-side.
local folder = Instance.new("Folder")
folder.Name = "Fx"
folder.Parent = workspace

local batch = remote("FxBatch")
local queue = {}
local function send(...)
	queue[#queue + 1] = { ... } -- no nil arguments: they'd cut the list short on the client
end
RunService.Heartbeat:Connect(function()
	if #queue > 0 then
		batch:FireAllClients(queue)
		queue = {}
	end
end)

-- Burst of bits where a bug died.
function Fx.puff(pos: Vector3, color: Color3)
	send("puff", pos, color)
end

-- Shot from a ranged bug: a bolt that flies to the target at `speed` studs a second, trailing a streak. Bugs.fire
-- lands the hit when it arrives (by its own timer; this is only the look of it).
function Fx.tracer(from: Vector3, to: Vector3, color: Color3, speed: number)
	send("tracer", from, to, color, speed)
end

-- Lobbed shell: a ball arcing from `from` to `to` over `time` seconds, peaking higher the further it goes.
function Fx.lob(from: Vector3, to: Vector3, time: number, color: Color3)
	send("lob", from, to, time, color)
end

-- Where a lobbed shell will land: a faint red disc of its splash for the `time` it's in the air, so it can be dodged.
function Fx.mark(pos: Vector3, radius: number, time: number)
	send("mark", pos, radius, time)
end

-- Crater a heavy shell leaves: a dark scorch that fades.
function Fx.crater(pos: Vector3, radius: number)
	send("crater", pos, radius)
end

-- Expanding, fading flat ring: whirls and flares.
function Fx.ring(pos: Vector3, radius: number, color: Color3)
	send("ring", pos, radius, color)
end

-- Streak along a charge path.
function Fx.streak(from: Vector3, to: Vector3, color: Color3)
	send("streak", from, to, color)
end

return Fx
