-- Short-lived visual effects everyone sees. The server only queues them; once a frame each client gets the ones near
-- it in one batch, and draws them (src/client/FxView.client.luau). Drawn here, every bolt and shell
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
-- Each player gets only the effects within FAR of their camera focus (Bugs.luau fills Fx.focusOf from BugFocus), so a
-- battle across the map costs them no bandwidth; FxView culls again from the camera itself. Craters always go: they
-- last, and the camera may get there. A two-ended effect (tracer, lob, streak) goes if either end is near.
-- A player whose focus hasn't come in yet gets everything.
local FAR = 800
Fx.focusOf = {} :: { [Player]: Vector3 }
local Players = game:GetService("Players")
RunService.Heartbeat:Connect(function()
	if #queue == 0 then
		return
	end
	for _, plr in Players:GetPlayers() do
		local f = Fx.focusOf[plr]
		if not f then
			batch:FireClient(plr, queue)
			continue
		end
		local fx, fz = f.X, f.Z
		local function near(p): boolean
			if typeof(p) ~= "Vector3" then
				return false
			end
			local dx, dz = p.X - fx, p.Z - fz
			return dx * dx + dz * dz <= FAR * FAR
		end
		local out = {}
		for _, e in queue do
			if e[1] == "crater" or near(e[2]) or near(e[3]) then
				out[#out + 1] = e
			end
		end
		if #out > 0 then
			batch:FireClient(plr, out)
		end
	end
	queue = {}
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

-- Forking, flickering lightning bolt from `from` to `to`: a white-hot core in a glow of `color`. style "sharp": one
-- clean hard-angled zigzag instead; "dash": a fat beam with a star flash and speed streaks; "dark": a
-- black core in place of the white one (FxView).
function Fx.bolt(from: Vector3, to: Vector3, color: Color3, style: string?)
	send("bolt", from, to, color, style or "") -- never nil: send() can't carry nil
end

-- Torrent (the Ant King's Sovereign Gale): a wedge of green spikes, its front running from `from`, a point, to `to`,
-- `width` across, at `speed` studs a second, then standing there `lag` seconds as the rest catches up.
function Fx.torrent(from: Vector3, to: Vector3, width: number, lag: number, speed: number)
	send("torrent", from, to, width, lag, speed)
end

return Fx
