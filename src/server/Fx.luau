-- Short-lived visual effects everyone sees. The server only queues them; once a frame each client gets the ones near
-- it in one batch, and draws them (src/client/FxView.client.luau). Drawn here, every bolt and shell
-- replicated each of its moves to every player.
local RunService = game:GetService("RunService")
local remote = require(script.Parent.Remote)
local Shared = game:GetService("ReplicatedStorage").Shared
local ALLY = require(Shared.Config).AllyFaction
local Surfaces = require(Shared.Surfaces)
local BodyNet = require(Shared.BodyNet)
local CorpseBake = require(script.Parent.CorpseBake)

local Fx = {}

-- Server-made things that should sit with the effects (Abilities' rally flags). Effects themselves are client-side.
local folder = Instance.new("Folder")
folder.Name = "Fx"
folder.Parent = workspace

local batch = remote("FxBatch")
local queue = {}
local function send(...)
	queue[#queue + 1] = { ... } -- no nil arguments but the last: they'd cut the list short on the client
end
-- Each player gets only the effects within FAR of their camera focus (Bugs.luau fills Fx.focusOf from BugFocus), so a
-- battle across the map costs them no bandwidth; FxView culls again from the camera itself. Craters and bodies always go: they
-- last, and the camera may get there. A two-ended effect (tracer, lob, streak) goes if either end is near.
-- A player whose focus hasn't come in yet gets everything.
local FAR = 800
Fx.focusOf = {} :: { [Player]: Vector3 }
local Players = game:GetService("Players")
local out={}
local function near(p,fx,fz)
	if typeof(p)~="Vector3" then return false end
	local dx,dz=p.X-fx,p.Z-fz
	return dx*dx+dz*dz<=FAR*FAR
end
local LASTS = { crater = true, fell = true, bury = true }

-- Every body on the map, as Fx.die told of it, for those who come later. They're the map's until the battle is cleared (Fx.bury).
local SIZE = BodyNet.SIZE
local fallen, count, sent = buffer.create(1024 * SIZE), 0, 0 -- (BodyNet), how many, and how many everyone was told of as they fell
local function bodiesFrom(first: number, n: number): buffer
	local b = buffer.create(n * SIZE)
	buffer.copy(b, 0, fallen, (first - 1) * SIZE, n * SIZE)
	return b
end
local told = {} :: { [Player]: number } -- those being told of them all -> how many they've been told of
local asked = {} :: { [Player]: number } -- when each last asked
local PAGE, AGAIN = 300, 2 -- bodies told of a frame, and seconds before a player is told all of them again
local bodies = remote("Bodies")
bodies.OnServerEvent:Connect(function(plr)
	told[plr] = -1
end)
Players.PlayerRemoving:Connect(function(plr)
	told[plr], asked[plr] = nil, nil
end)

local function tell()
	for plr, n in told do
		if n < 0 then
			if os.clock() - (asked[plr] or -AGAIN) < AGAIN then
				continue
			end
			asked[plr], n = os.clock(), 0
		end
		local page = if n == 0 then { { "bury" } } else {}
		if n < count then
			table.insert(page, { "dead", bodiesFrom(n + 1, math.min(PAGE, count - n)), n + 1 })
		end
		if #page > 0 then
			batch:FireClient(plr, page)
		end
		told[plr] = if n + PAGE < count then n + PAGE else nil
	end
end

RunService.Heartbeat:Connect(function()
	if count > sent then
		send("fell", bodiesFrom(sent + 1, count - sent), sent + 1)
		sent = count
	end
	if #queue == 0 then
		tell()
		return
	end
	for _, plr in Players:GetPlayers() do
		local f = Fx.focusOf[plr]
		if not f then
			batch:FireClient(plr, queue)
			continue
		end
		local fx, fz = f.X, f.Z
		table.clear(out)
		for _, e in queue do
			if LASTS[e[1]] or near(e[2],fx,fz) or near(e[3],fx,fz) then
				out[#out + 1] = e
			end
		end
		if #out > 0 then
			batch:FireClient(plr, out)
		end
	end
	table.clear(out)
	table.clear(queue)
	tell() -- (after what fell this frame, which they know by its number)
end)

-- Burst of bits where a bug died.
function Fx.puff(pos: Vector3, color: Color3)
	send("puff", pos, color)
end

-- A bug killed: its body falls there, or comes apart (client/Corpses.luau). Not for one that only leaves the field.
function Fx.die(b, pos: Vector3)
	if b.stats.girth or b.stats.static then -- (those leave none)
		Fx.puff(pos, b.color)
		return
	end
	if (count + 1) * SIZE > buffer.len(fallen) then
		local more = buffer.create(buffer.len(fallen) * 2)
		buffer.copy(more, 0, fallen)
		fallen = more
	end
	local gore = b.gore or ""
	BodyNet.write(fallen, count, pos, b.id, b.kind, b.faction == ALLY, gore, b.way or Vector3.zero, b.finished == true, Surfaces.rise(pos.X, pos.Z))
	count += 1
	CorpseBake.gore(gore)
end

-- The battle is cleared, and the bodies with it.
function Fx.bury()
	count, sent = 0, 0
	send("bury")
end

-- A spurt from a wound.
function Fx.blood(pos: Vector3)
	send("blood", pos)
end

-- Early impacts cancel the matching client tween through the normal FX batch.
local tracerId=0
-- flash: how wide a flash its muzzle gives, 0 for none (guns in the hand: BugAnim draws theirs).
-- by (last, as it may be nil): who shot it from a gun in the hand, a hero's character or a bug's id: clients draw it from that gun's tip.
function Fx.tracer(from: Vector3, to: Vector3, color: Color3, speed: number, flash: number, by: (Model | number)?)
	tracerId+=1
	send("tracer", from, to, color, speed, tracerId, flash, by)
	return tracerId
end

-- As a tracer, for the first of a machine gun's Bugs.BURST shots: the rest aren't sent, and FxView flashes the muzzle for them.
function Fx.burst(from: Vector3, to: Vector3, color: Color3, speed: number, flash: number, rounds: number, by: (Model | number)?)
	tracerId+=1
	send("burst", from, to, color, speed, tracerId, flash, rounds, by)
	return tracerId
end
function Fx.stopTracer(point,id)
	send("stopTracer",point,id)
end

-- Lobbed shell: a ball arcing from `from` to `to` over `time` seconds, peaking higher the further it goes,
-- then exploding `splash` studs wide each way. A faint red disc marks where, so it can be dodged. by: as Fx.tracer's. drop: it falls, with no arc.
-- snare: a ball of web, which leaves a web as wide as its splash there for so many seconds in place of the blast.
function Fx.lob(from: Vector3, to: Vector3, time: number, color: Color3, splash: number, flash: number, by: (Model | number)?, drop: boolean?, snare: number?)
	send("lob", from, to, time, color, splash, flash, by, drop or false, snare)
end

-- A light explosive going off: flash, fire, smoke, a bang and a ring of `color`, `radius` its splash. (A lobbed shell does it by itself.)
function Fx.explode(pos: Vector3, radius: number, color: Color3)
	send("explode", pos, radius, color)
end

-- Crater a heavy shell leaves: a dark scorch that fades.
function Fx.crater(pos: Vector3, radius: number)
	send("crater", pos, radius)
end

-- A sound: `kind` is a kind of ability, or "slam" or "quake" where one lands (client/Soundscape.luau).
function Fx.sound(pos: Vector3, kind: string)
	send("sound", pos, kind)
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
function Fx.bolt(from: Vector3, to: Vector3, color: Color3, style: string?, by: (Model | number)?) -- by: as Fx.tracer's
	send("bolt", from, to, color, style or "", by) -- never nil: send() can't carry nil
end

-- A web out of one of the wrists of `by` (a bug's id or a hero's character): `move` is that hand's (Moves.webs), `to` and `victim` (a hero's character or a bug's id; 0: only that spot) what it's for, `hold` how many seconds longer than usual he keeps the thread (Web.luau).
function Fx.web(from: Vector3, to: Vector3, by: Model | number, move: string, victim: Model | number, hold: number?)
	send("web", from, to, by, move, victim, hold)
end

-- A net round whoever a web shot from `from` has just hit at `at` (Web.luau).
function Fx.net(from: Vector3, at: Vector3)
	send("net", from, at)
end

-- Adaptable Peons: `char`, at `at`, is brought the weapons of the loadout `new` for those of `old` (Peons.luau).
function Fx.peons(at: Vector3, char: Model, old: string, new: string)
	send("peons", at, char, old, new)
end

-- Torrent (the Ant King's Sovereign Gale): a wedge of green spikes, its front running from `from`, a point, to `to`,
-- `width` across, at `speed` studs a second, then standing there `lag` seconds as the rest catches up.
function Fx.torrent(from: Vector3, to: Vector3, width: number, lag: number, speed: number)
	send("torrent", from, to, width, lag, speed)
end

return Fx
