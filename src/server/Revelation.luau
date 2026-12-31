-- Revelation's match (docs/revelation-plan.md sections 1, 3 and 5): two sides in their war rooms for the council, then out on the mega map for
-- the assault, five times over. The rules are Shared/Council.luau; the screen is client/Revelation.client.luau.
-- In chat (Studio, or the game's creator in a live server):
--   /council          ends the council or the assault now
--   /general [name]   makes that player their side's Supreme General; no name: you
-- shortcut: it all runs in the lobby's server, one match at a time. 64 players need a server of their own, as an Incursion has (Cities.joinIncursion).
-- The troops march, fight and follow orders (MegaMap.march), and those left standing at a capture point lend strength there (Capture.luau).
-- With PVP on, AI heroes fill both sides and heroes can hurt each other (Rivals.luau); with it off they can't.
-- The armies are the game's own soldiers (MegaArmy.luau), so they and the heroes hurt each other, PVP or not, and the forts' guns hurt both (MegaMap.luau). The attackers win when all four sectors of all three fronts have fallen, the defenders if the
-- fifth assault ends before that; the Huge fort and the queen come later (docs/revelation-plan.md section 1).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextChatService = game:GetService("TextChatService")

local Config = require(ReplicatedStorage.Shared.Config)
local Council = require(ReplicatedStorage.Shared.Council)
local MegaMap = require(script.Parent.MegaMap)
local Capture = require(script.Parent.Capture)
local Layout = require(ReplicatedStorage.Shared.MegaLayout)
local Points = require(ReplicatedStorage.Shared.Points)
local Progression = require(ReplicatedStorage.Shared.Progression)
local HeroBody = require(script.Parent.HeroBody)
local Orders = require(ReplicatedStorage.Shared.Orders)
local Progress = require(script.Parent.Progress)
local Score = require(script.Parent.Score)
local Rivals = require(script.Parent.Rivals)

local Revelation = {}
-- Session.luau fills these in, as it does Incursion's: a hero into its mode, and a player back to the menu.
Revelation.spawn = nil :: ((Player) -> ())?
Revelation.endMode = nil :: ((Player) -> ())?
Revelation.troops = nil :: ((Player, string) -> ())? -- his creeps, round him (Main.server.luau)

local remote = require(script.Parent.Remote)("Council") -- client: what it did; back: all its side may know
local orderRemote = require(script.Parent.Remote)("WingOrder") -- client: an order; back: what came of it, to show
local SIDES = { "attack", "defend" }
local match -- { players = { [plr] = { side, role, front, ready } }, council, general, wings, chosen (side -> ...), orders, assault, phase, ends, rooms }; nil while there's none
local was: { [Player]: boolean } = {} -- who was a general in their last match. shortcut: forgotten when they change servers

local function random(): number
	return math.random(0, 999999) / 1e6
end

------------------------------------------------------------------ the war rooms

local LOOK = {
	attack = { x = -400, wall = Color3.fromRGB(74, 80, 86), floor = Color3.fromRGB(48, 52, 57), flag = Config.Flags.ally },
	defend = { x = 400, wall = Color3.fromRGB(112, 108, 100), floor = Color3.fromRGB(72, 70, 66), flag = Config.Flags.enemy },
}
-- Under the mega map, out of everyone's sight; over 5000, where no battle counts a hero (Bugs.heroes).
-- shortcut: not yet inside the flagship hiveliner or the Huge fort, which are a drawing and a box.
local function middle(side: string): CFrame
	return CFrame.new(LOOK[side].x, MegaMap.Y - 900, 0)
end

-- Three levels: the lobby round the map table, the walkway all round it where the side's creeps run in at one corner's door and out at
-- another's (client/RoomCreeps.luau), and the general's platform over the map's far end. Council.ROOMS has both shapes' sizes.
local shape = Config.WarRoom
local function buildRoom(side: string): Model
	local look, base = LOOK[side], middle(side)
	local model = Instance.new("Model")
	model.Name = "War room " .. side
	model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	local function part(name: string, size: Vector3, at: Vector3, color: Color3, neon: boolean?): Part
		local p = Instance.new("Part")
		p.Name, p.Anchored = name, true
		p.Size, p.CFrame, p.Color = size, base * CFrame.new(at), color
		p.Material = if neon then Enum.Material.Neon else Enum.Material.Concrete
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.Parent = model
		return p
	end
	local function prompt(p: BasePart, name: string, action: string, object: string, reach: number)
		local q = Instance.new("ProximityPrompt")
		q.Name, q.ActionText, q.ObjectText = name, action, object
		q.RequiresLineOfSight = false
		q.MaxActivationDistance = reach
		q.Parent = p
	end
	local function lamp(size: Vector3, at: Vector3, bright: number, range: number?)
		local p = part("Lamp", size, at, Color3.fromRGB(255, 236, 205), true)
		local light = Instance.new("PointLight")
		light.Range, light.Brightness, light.Color = range or 60, bright, p.Color -- 60 is the longest
		light.Parent = p
	end
	local R = Council.ROOMS[shape]
	local W, H, D, G, F, P = R.x, R.y, R.z, R.walk, R.deck, R.platform -- G: the walkway's floor, F: the lobby's
	local edge = math.max(G, F) -- the top of the step between them
	local lx, lz = W / 2 - R.ring, D / 2 - R.ring -- half the lobby
	local dark = look.floor:Lerp(Color3.new(), 0.35)
	model.WorldPivot = base -- RoomCreeps.luau finds the room's middle by it
	model:SetAttribute("Shape", shape)
	part("Floor", Vector3.new(W, 2, D), Vector3.new(0, -1, 0), look.floor)
	part("Ceiling", Vector3.new(W, 2, D), Vector3.new(0, H + 1, 0), dark)
	local function row(span: number): { number } -- every 24 studs, about the middle
		local n, out = span // 24, {}
		for i = 0, n do
			table.insert(out, (i - n / 2) * 24)
		end
		return out
	end
	for _, x in row(W - 24) do
		part("Beam", Vector3.new(3, 3, D), Vector3.new(x, H - 1.5, 0), dark)
	end
	local function rail(from: Vector3, to: Vector3)
		local d = to - from
		local high = if from.Y == edge then 1.4 else 3 -- low round the walkway, so the creeps show over it
		local size = Vector3.new(math.max(0.5, math.abs(d.X)), 0.4, math.max(0.5, math.abs(d.Z)))
		part("Rail", size, (from + to) / 2 + Vector3.new(0, high, 0), look.wall)
		local n = math.max(1, math.round(d.Magnitude / 8))
		for i = 0, n do
			part("Post", Vector3.new(0.6, high, 0.6), from + d * i / n + Vector3.new(0, high / 2, 0), dark)
		end
	end

	-- A creeps' door by the corner at sx, sz, in the end wall (or the side one), with the passage they turn off into behind it.
	local TALL = 16
	local function gate(isEnd: boolean, sx: number, sz: number)
		local half, w = if isEnd then D / 2 else W / 2, R.door
		local mid = (if isEnd then W else D) / 2 - R.ring / 2
		-- middle and size: along the wall, up from the walkway, and out from the wall's face
		local function box(name: string, a: number, u: number, o: number, long: number, high: number, deep: number, color: Color3, neon: boolean?): Part
			return part(name, if isEnd then Vector3.new(long, high, deep) else Vector3.new(deep, high, long),
				if isEnd then Vector3.new(sx * a, G + u, sz * (half + o)) else Vector3.new(sx * (half + o), G + u, sz * a), color, neon)
		end
		local over, side = H - G - TALL, (R.ring - w) / 2
		box("Wall", mid, TALL + over / 2, 1, w, over, 2, look.wall)
		box("Wall", mid + (w + side) / 2, H / 2 - G, 1, side, H, 2, look.wall)
		if G > 0 then
			box("Wall", mid, -G / 2, 1, w, G, 2, look.wall)
		end
		local long, deep = w + Council.HIDE + 6, Council.passage(R) - 2
		local back = 2 + deep / 2
		local a = mid + w / 2 - long / 2
		box("Passage", a, -1, back - 1, long, 2, deep + 2, dark)
		box("Passage", a, TALL + 1, back, long, 2, deep, dark)
		box("Passage", a, TALL / 2, 3 + deep, long, TALL, 2, dark)
		box("Passage", mid + w / 2 + 1, TALL / 2, back, 2, TALL, deep, dark)
		box("Passage", mid + w / 2 - long - 1, TALL / 2, back, 2, TALL, deep, dark)
		for _, s in { -1, 1 } do
			box("Door frame", mid + s * (w / 2 + 0.6), TALL / 2, -0.5, 1.2, TALL, 1.6, dark)
		end
		box("Door frame", mid, TALL + 0.6, -0.5, w + 2.4, 1.2, 1.6, dark)
		box("Strip", mid, TALL + 0.6, -1.4, w + 2.4, 0.4, 0.2, look.flag, true)
		local light = box("Passage lamp", mid, TALL - 0.3, back, w * 0.6, 0.4, 2, Color3.fromRGB(255, 236, 205), true)
		local glow = Instance.new("PointLight")
		glow.Range, glow.Brightness, glow.Color = 22, 1, light.Color
		glow.Parent = light
		local stop = box("Stop", mid, TALL / 2, 1, w, TALL, 1, dark) -- heroes stay in; the creeps are only drawn, and pass
		stop.Transparency, stop.CanQuery, stop.CastShadow = 1, false, false
	end
	local function wall(isEnd: boolean, s: number)
		local half, long = if isEnd then D / 2 else W / 2, if isEnd then W else D
		if isEnd or R.doors == 2 then
			long -= R.ring + R.door -- between its two doors
			gate(isEnd, if isEnd then 1 else s, if isEnd then s else 1)
			gate(isEnd, if isEnd then -1 else s, if isEnd then s else -1)
		end
		part("Wall", if isEnd then Vector3.new(long, H, 2) else Vector3.new(2, H, long),
			if isEnd then Vector3.new(0, H / 2, s * (half + 1)) else Vector3.new(s * (half + 1), H / 2, 0), look.wall)
	end

	if F > 0 then
		part("Deck", Vector3.new(2 * lx, F, 2 * lz), Vector3.new(0, F / 2, 0), look.floor)
	end
	local clear = if R.doors == 2 then D - R.ring - R.door - 12 else D - 16 -- of the side walls, between their doors
	for _, s in { -1, 1 } do
		wall(false, s)
		wall(true, s)
		if G > 0 then
			part("Gallery", Vector3.new(R.ring, G, D), Vector3.new(s * (lx + R.ring / 2), G / 2, 0), look.floor)
			part("Gallery", Vector3.new(2 * lx, G, R.ring), Vector3.new(0, G / 2, s * (lz + R.ring / 2)), look.floor)
		end
		part("Strip", Vector3.new(0.3, 0.5, 2 * lz), Vector3.new(s * lx, edge - 0.7, 0), look.flag, true)
		part("Strip", Vector3.new(2 * lx, 0.5, 0.3), Vector3.new(0, edge - 0.7, s * lz), look.flag, true)
		part("Strip", Vector3.new(0.4, 0.6, D), Vector3.new(s * (W / 2 - 0.2), H - 12, 0), look.flag, true)
		for _, z in row(clear) do
			part("Rib", Vector3.new(1.6, H, 4), Vector3.new(s * (W / 2 - 0.8), H / 2, z), dark)
		end
		for _, z in row(clear - 24) do
			part("Banner", Vector3.new(0.4, 22, 9), Vector3.new(s * (W / 2 - 0.3), H - 26, z), look.flag)
		end
		-- between the lobby and the walkway, on both sides: straight up out of a sunk lobby, down along the edge of a raised one
		for i = 1, edge do
			if G > F then
				part("Step", Vector3.new(2, i, 12), Vector3.new(s * (lx - (G - i) * 2 - 1), i / 2, 30), look.wall)
			else
				part("Step", Vector3.new(8, i, if i == F then 12 else 2), Vector3.new(s * (lx + 4), i / 2, if i == F then 30 else 25 - (F - i) * 2), look.wall)
			end
		end
		rail(Vector3.new(s * lx, edge, -lz), Vector3.new(s * lx, edge, 24))
		rail(Vector3.new(s * lx, edge, 36), Vector3.new(s * lx, edge, lz))
		-- up to the platform, from both sides
		for i = 1, P - F do
			part("Step", Vector3.new(1.6, i, 10), Vector3.new(s * (24 + (P - F - i) * 1.6 + 0.8), F + i / 2, -lz + 5), look.wall)
		end
		rail(Vector3.new(s * 24, P, -lz + 10), Vector3.new(s * 24, P, -lz + 20))
		rail(Vector3.new(s * 24, edge, -lz), Vector3.new(s * lx, edge, -lz))
		part("Banner", Vector3.new(11, 28, 0.4), Vector3.new(s * 53, H - 24, -D / 2 + 0.4), look.flag)
		-- the lamp frame over the map
		part("Frame", Vector3.new(3, 2, 62), Vector3.new(s * 34, H - 11, 10), dark)
		part("Frame", Vector3.new(71, 2, 3), Vector3.new(0, H - 11, 10 + s * 31), dark)
		for _, z in { -18, 38 } do
			part("Rod", Vector3.new(0.8, 10, 0.8), Vector3.new(s * 34, H - 5, z), dark)
			lamp(Vector3.new(2, 0.6, 18), Vector3.new(s * 34, H - 12.3, z * 0.6 + 4), 1.4)
			lamp(Vector3.new(2, 0.6, 14), Vector3.new(s * (lx + R.ring / 2), H - 5, (z - 10) * 1.8), 1.1)
		end
	end
	rail(Vector3.new(-lx, edge, lz), Vector3.new(lx, edge, lz))
	-- the wall the general looks at
	for _, x in row(96) do
		part("Banner", Vector3.new(if x == 0 then 18 else 11, if x == 0 then 30 else 24, 0.4), Vector3.new(x, H - 24, D / 2 - 0.3), look.flag)
		if x ~= 0 then
			part("Rib", Vector3.new(4, H, 1.6), Vector3.new(x + (if x < 0 then -12 else 12), H / 2, D / 2 - 0.8), dark)
		end
	end

	-- the general's platform: the way to it is from the lobby, and it looks down on the map. Between them there's room for Kaido, the widest hero.
	part("Platform", Vector3.new(48, P, 20), Vector3.new(0, P / 2, -lz + 10), look.wall)
	part("Strip", Vector3.new(48, 0.5, 0.3), Vector3.new(0, P - 0.8, -lz + 20), look.flag, true)
	part("Crest", Vector3.new(16, (P - F) * 0.57, 0.4), Vector3.new(0, (P + F) / 2 - 0.6, -lz + 20.1), look.flag)
	rail(Vector3.new(-24, P, -lz + 20), Vector3.new(24, P, -lz + 20))
	rail(Vector3.new(-24, P, -lz), Vector3.new(24, P, -lz))
	part("Desk foot", Vector3.new(10, 3, 2.4), Vector3.new(0, P + 1.5, -lz + 13), dark)
	prompt(part("Desk", Vector3.new(14, 0.6, 5), Vector3.new(0, P + 3.3, -lz + 13), look.floor), "Council", "Open the council", "General's desk", 14)

	-- the map table, low enough for an ant to look over; its top is drawn by the client, in the mega map's proportions
	local T = Council.TABLE
	part("Plinth", Vector3.new(44, 1.6, 36), Vector3.new(0, F + 0.8, T.z), dark)
	part("Rim", Vector3.new(T.x, 0.8, T.y), Vector3.new(0, F + 2, T.z), look.wall)
	local top = part("MapTable", Vector3.new(60, 52, 0.2), Vector3.new(0, F + 2.5, T.z), Color3.fromRGB(60, 62, 65))
	top.CFrame = CFrame.fromMatrix(top.Position, -Vector3.xAxis, -Vector3.zAxis, -Vector3.yAxis) -- its Front up, the capital's end to the board
	prompt(top, "Council", "Open the council", "Map table", 46)
	for _, o in Council.OFFICERS do -- (RoomCreeps.luau stands them there)
		if o[5] > 0 then
			part("Box", Vector3.new(4, o[5], 4), Vector3.new(o[2], F + o[5] / 2, o[3]), dark)
		end
	end
	part("BoardFrame", Vector3.new(82, 20, 0.8), Vector3.new(0, H - 18, -D / 2 + 0.6), dark)
	part("Board", Vector3.new(80, 18, 0.2), Vector3.new(0, H - 18, -D / 2 + 1.1), Color3.fromRGB(14, 16, 18)).CFrame *= CFrame.Angles(0, math.pi, 0) -- its Front to the room
	local tall = if F > G then 3 else 7 -- low on a raised lobby, or they'd hide the creeps
	prompt(part("Lockers", Vector3.new(4, tall, 24), Vector3.new(-lx + 2.5, F + tall / 2, 4), dark), "Hero", "Choose hero and weapons", "Lockers", 16)
	prompt(part("Muster roll", Vector3.new(4, tall, 24), Vector3.new(lx - 2.5, F + tall / 2, 4), dark), "Warband", "Change your creeps", "Muster roll", 16)
	for i = -3, 3 do -- the lockers' doors
		part("Door", Vector3.new(0.3, tall - 1, 2.9), Vector3.new(-lx + 4.6, F + tall / 2, 4 + i * 3.3), look.wall)
	end
	model.Parent = workspace
	return model
end

------------------------------------------------------------------ what each player is told

local function sideOf(side: string): { Player }
	local out = {}
	for plr, p in match.players do
		if p.side == side then
			table.insert(out, plr)
		end
	end
	return out
end

local function readied(m): (number, number) -- how many of both sides' players are ready, and how many there are
	local ready, all = 0, 0
	for _, p in m.players do
		ready += if p.ready then 1 else 0
		all += 1
	end
	return ready, all
end

local function tell(side: string)
	local m = match
	local ready, all = readied(m)
	local roles, fronts = {}, { 0, 0, 0 }
	for _, r in Council.ROLES do
		roles[r.id] = 0
	end
	local mates = sideOf(side)
	for _, plr in mates do
		local p = m.players[plr]
		roles[p.role] += 1
		if p.role == "ground" then
			fronts[p.front] += 1
		end
	end
	local c = m.council[side]
	local out = {}
	for i in Council.CARDS do
		out[i] = c.out[i] == true
	end
	local general = m.general[side]
	local live = MegaMap.live()
	local wings, names = {}, {}
	for front = 1, 3 do
		wings[front] = if m.wings[side][front] then m.wings[side][front].DisplayName else "" -- (a hole wouldn't survive the trip)
	end
	for _, plr in mates do
		if plr ~= general then
			table.insert(names, { id = plr.UserId, name = plr.DisplayName })
		end
	end
	table.sort(names, function(a, b) return a.name < b.name end)
	for _, plr in mates do
		local p = m.players[plr]
		plr:SetAttribute("Commands", Council.commands(m.wings[side], plr, general)) -- MapCamera.client.luau shows the orders by it
		remote:FireClient(plr, {
			wings = wings, wing = Council.wingOf(m.wings[side], plr), swaps = m.wings[side].swaps, mates = if general == plr then names else nil,
			winner = m.winner, phase = m.phase, assault = m.assault, ends = m.ends, side = side, seed = MegaMap.SEED, live = live,
			general = general and general.DisplayName, isGeneral = general == plr,
			out = out, voting = Council.voting(c), votes = Council.tally(c), vote = c.votes[plr],
			roles = roles, role = p.role, fronts = fronts, front = p.front,
			ready = ready, players = all, isReady = p.ready == true,
			-- the other side's card is only told once the assault is on
			chosen = m.chosen[side], theirs = m.chosen[if side == "attack" then "defend" else "attack"],
		})
	end
end
local function tellAll()
	for _, side in SIDES do
		tell(side)
	end
end

local function demote(plr: Player?, side: string) -- one who leaves, or is made Supreme General, gives up his wing
	local front = plr and Council.wingOf(match.wings[side], plr)
	if front then
		match.wings[side][front] = nil
	end
end
local function appoint(side: string)
	match.general[side] = Council.general(sideOf(side), function(plr)
		return plr:GetAttribute("Bxp") or 0
	end, was)
	demote(match.general[side], side)
end

------------------------------------------------------------------ to the war room and out to the front

local function toRoom(plr: Player)
	-- InHub: a hero that walks about in no battle, as in the hub, so equipment can still be changed (Session.luau, Progress.luau)
	plr:SetAttribute("InHub", true)
	plr:SetAttribute("Mode", nil)
	local side, R = match.players[plr].side, Council.ROOMS[shape]
	local at = middle(side) * (if match.general[side] == plr
		then CFrame.new(0, R.platform + HeroBody.ROOT_Y, R.ring - R.z / 2 + 9) * CFrame.Angles(0, math.pi, 0) -- at the desk, the map below
		else CFrame.new((42 + random() * 8) * (if random() < 0.5 then -1 else 1), R.deck + HeroBody.ROOT_Y, random() * 30 - 12)) -- by the map
	HeroBody.spawn(plr, require(script.Parent.Armory).hero(plr), at)
	MegaMap.hold(plr)
end

local function deploy(plr: Player)
	plr:SetAttribute("InHub", nil)
	plr:SetAttribute("Mode", "Revelation")
	Revelation.spawn(plr)
end

function Revelation.spawnCFrame(plr: Player): CFrame
	local p = match.players[plr]
	return MegaMap.spawnCFrame(p.side, Rivals.front(p.front), Council.roleById[p.role].aboard == true, true)
end

-- A player's hero has just spawned: his creeps with him, unless he's of the hive's crew, and with PVP on whose side he's on.
function Revelation.tag(plr: Player, char: Model)
	if Revelation.troops and not Council.roleById[match.players[plr].role].aboard then
		task.spawn(Revelation.troops, plr, match.players[plr].side)
	end
	if match.pvp then
		HeroBody.tag(char, plr.DisplayName, LOOK[match.players[plr].side].flag)
	end
end

------------------------------------------------------------------ the match

local function phase(m, name: string, seconds: number, turn: (number) -> ())
	m.phase = name
	m.ends = workspace:GetServerTimeNow() + seconds
	for plr in table.clone(m.players) do
		if m.players[plr] and name ~= "over" then
			(if name == "council" then toRoom else deploy)(plr)
		end
	end
	tellAll()
	while match == m and workspace:GetServerTimeNow() < m.ends do
		turn(m.ends - workspace:GetServerTimeNow())
		task.wait(0.25)
	end
end

-- An order from a client. Returns what to tell him, and whether it's out.
local function order(plr: Player, p, what: any): (string, boolean?)
	local m, now = match, workspace:GetServerTimeNow()
	local commands = Council.commands(m.wings[p.side], plr, m.general[p.side])
	if not commands then
		return "Only the generals give orders."
	elseif m.phase ~= "assault" then
		return "Orders wait for the assault."
	elseif typeof(what) ~= "table" or typeof(what.at) ~= "Vector3" then
		return "That isn't an order."
	end
	local wait = Orders.EVERY - (now - (p.ordered or 0))
	if wait > 0 then
		return ("One order every %d seconds: %d to go."):format(Orders.EVERY, math.ceil(wait))
	end
	local front = if commands == 0 then Orders.frontAt(what.at.X) else commands
	local o, no = Orders.check(what.id, what.at, what.to, what.wait, p.side, front, MegaMap.live())
	if not o then
		return no
	end
	p.ordered = now
	local standing, first = 0, nil
	for i, other in m.orders do
		if other.side == p.side and other.front == front then
			standing += 1
			first = first or i
		end
	end
	if standing >= Orders.MOST then
		MegaMap.event({ kind = "end", id = table.remove(m.orders, first).id })
	end
	m.ordered += 1
	local new = { id = m.ordered, o = o, side = p.side, front = front, by = plr, at = what.at, followed = {}, paid = {} }
	if o.id == "form" then
		new.to, new.go = what.to, now + what.wait
	end
	new.ends = (new.go or now) + (if o.share then Orders.LAST else Orders.STRIKE)
	table.insert(m.orders, new)
	MegaMap.event({
		kind = "order", id = new.id, order = o.id, share = o.share or 0, side = p.side, front = front, x = new.at.X, z = new.at.Z,
		toX = new.to and new.to.X, toZ = new.to and new.to.Z, go = new.go, ends = new.ends, by = plr.DisplayName,
	})
	return `{o.name}: the order is out.`, true
end

-- Once a second: pushes that are due, orders that are over, and pay for the heroes who follow one. Its giver isn't paid for it.
local function runOrders(m)
	local now = workspace:GetServerTimeNow()
	for i = #m.orders, 1, -1 do
		local w = m.orders[i]
		if w.go and now >= w.go then
			MegaMap.event({ kind = "go", id = w.id, x = w.to.X, z = w.to.Z, fromX = w.at.X, fromZ = w.at.Z })
			w.at, w.go = w.to, nil
		end
		if now >= w.ends then
			MegaMap.event({ kind = "end", id = w.id })
			table.remove(m.orders, i)
			continue
		end
		for plr, p in m.players do
			local body = plr.Character
			local hum = body and body:FindFirstChildOfClass("Humanoid")
			if p.side ~= w.side or plr == w.by or not hum or hum.Health <= 0 or (w.paid[plr] or 0) >= Orders.CAP then
				continue
			end
			local at = body:GetPivot().Position
			if Orders.follows(w.o, w.at, at, MegaMap.aboard(p.side, at)) then
				w.followed[plr] = (w.followed[plr] or 0) + 1
				if w.followed[plr] >= Orders.PAY then
					w.followed[plr] = 0
					w.paid[plr] = (w.paid[plr] or 0) + 1
					Progress.earn(plr, Orders.COIN, Orders.XP)
					Score.objective(plr)
					orderRemote:FireClient(plr, `Order followed: +{Orders.COIN} Coin, +{Orders.XP} Prestige`)
				end
			end
		end
	end
end

local FRONTS = { "LEFT", "MIDDLE", "RIGHT" }
local function shout(m, text: string)
	for plr in m.players do
		orderRemote:FireClient(plr, text)
	end
end

-- Once a second: the capture points, and the sectors that fall.
local function runPoints(m)
	local heroes = {}
	for plr, p in m.players do
		local body = plr.Character
		local hum = body and body:FindFirstChildOfClass("Humanoid")
		if hum and hum.Health > 0 then
			table.insert(heroes, { side = p.side, at = body:GetPivot().Position, owner = plr })
		end
	end
	Rivals.stand(m, heroes)
	local fallen, taken = Capture.step(1, heroes, m.orders)
	for _, t in taken do
		shout(m, `{FRONTS[t.front]} FRONT: the {if t.side == "attack" then "attackers" else "defenders"} have {t.name}`)
		for _, plr in t.by do
			if not m.players[plr] then
				continue -- an AI hero
			end
			Progress.earn(plr, Points.COIN, Points.XP)
			Score.objective(plr)
			orderRemote:FireClient(plr, `{t.name} is yours: +{Points.COIN} Coin, +{Points.XP} Prestige`)
		end
	end
	if #taken > 0 then
		tellAll() -- the war room's map shows who has them
	end
	for _, front in fallen do
		if MegaMap.canTake(front) then
			for i = #m.orders, 1, -1 do -- they were about the old sector
				if m.orders[i].front == front then
					MegaMap.event({ kind = "end", id = table.remove(m.orders, i).id })
				end
			end
			Capture.clear(front)
			MegaMap.take(front)
			local sector = MegaMap.live()[front] - 1
			shout(m, if sector == Layout.SECTORS then `THE {FRONTS[front]} FRONT IS THROUGH TO THE CAPITAL` else `{FRONTS[front]} FRONT: SECTOR {sector} HAS FALLEN`)
			tellAll()
		end
	end
	if math.min(unpack(MegaMap.live())) > Layout.SECTORS then
		m.winner, m.ends = "attack", 0
	end
end

local function run(m)
	for assault = 1, Council.ASSAULTS do
		m.assault, m.chosen = assault, {}
		m.council = { attack = Council.new(), defend = Council.new() }
		Capture.close()
		Rivals.clear(m)
		MegaMap.recall()
		for _, p in m.players do
			p.ready = nil
		end
		phase(m, "council", Council.TIME, function(left)
			local ready, all = readied(m)
			if ready == all then -- everyone is ready: no need to wait out the clock
				m.ends = 0
				return
			end
			if left < Council.TIME - Council.IDLE then
				for _, side in SIDES do
					if not Council.voting(m.council[side]) then
						Council.finish(m.council[side], random)
						tell(side)
					end
				end
			end
		end)
		if match ~= m then
			return
		end
		for _, side in SIDES do -- a side with nobody on it draws any card
			m.chosen[side] = Council.decide(m.council[side], m.general[side], random)
		end
		m.orders = {}
		Capture.open()
		MegaMap.march(Council.CARDS[m.chosen.attack].split, Council.CARDS[m.chosen.defend].split, m.pvp)
		local due = 0
		phase(m, "assault", Council.ASSAULT, function(left)
			Rivals.step(m)
			if left <= Council.ASSAULT - due then
				due = math.max(due + 1, Council.ASSAULT - left)
				runOrders(m)
				runPoints(m)
			end
		end)
		if match ~= m then
			return
		end
		if m.winner then
			break
		end
	end
	m.winner = m.winner or "defend"
	Capture.close()
	Rivals.clear(m)
	for plr, p in m.players do
		local won = p.side == m.winner
		Progress.earn(plr, math.floor(Progression.COIN_WIN.Clash * (if won then 1 else Progression.COIN_LOSS)), if won then Progression.BXP_WIN else 0)
	end
	Score.finish(function(plr)
		local p = m.players[plr]
		return if p then p.side == m.winner else nil
	end)
	phase(m, "over", Score.SHOW, function() end)
	if match ~= m then
		return
	end
	for plr in table.clone(m.players) do
		Revelation.endMode(plr) -- the last one out closes it
	end
end

local function close()
	for _, side in SIDES do
		match.rooms[side]:Destroy()
	end
	Rivals.clear(match)
	match, Rivals.match = nil, nil
	Capture.close()
	MegaMap.close()
end

function Revelation.join(plr: Player)
	local new = match == nil
	if new then
		MegaMap.open()
		match = {
			pvp = plr:GetAttribute("Pvp") == true, bots = {}, -- as whoever opens it has it (Rivals.luau)
			players = {}, general = {}, chosen = {}, assault = 1, phase = "council", ends = 0,
			council = { attack = Council.new(), defend = Council.new() },
			wings = { attack = Council.wings(), defend = Council.wings() }, orders = {}, ordered = 0,
			rooms = { attack = buildRoom("attack"), defend = buildRoom("defend") },
		}
		Rivals.match = match
	end
	local side = if #sideOf("defend") < #sideOf("attack") then "defend" else "attack"
	local fronts = { 0, 0, 0 }
	for _, mate in sideOf(side) do
		fronts[match.players[mate].front] += 1
	end
	match.players[plr] = { side = side, role = "ground", front = table.find(fronts, math.min(unpack(fronts))) }
	Score.forget(plr) -- whatever they did in another match here
	plr:SetAttribute("Revelation", side) -- the menu stays away while this is set
	if not match.general[side] then
		appoint(side)
	end
	if new then
		task.spawn(run, match)
	else
		(if match.phase == "council" then toRoom else deploy)(plr)
		tellAll() -- (both sides count who is ready)
	end
end

-- Session.endMode and PlayerRemoving call this; it's safe for someone who isn't in a match.
function Revelation.left(plr: Player)
	local p = match and match.players[plr]
	if not p then
		return
	end
	local m = match
	m.players[plr] = nil
	m.council[p.side].votes[plr] = nil
	demote(plr, p.side)
	plr:SetAttribute("Commands", nil)
	was[plr] = if plr.Parent and m.general[p.side] == plr then true else nil
	if next(m.players) == nil then
		close()
		return
	end
	if m.general[p.side] == plr then
		appoint(p.side)
	end
	tellAll()
end
Players.PlayerRemoving:Connect(function(plr)
	Revelation.left(plr)
	was[plr] = nil
end)

remote.OnServerEvent:Connect(function(plr, action, value)
	local p = match and match.players[plr]
	if not p then
		return
	end
	local c, council = match.council[p.side], match.phase == "council"
	local changed = false
	if action == "discard" then
		changed = council and match.general[p.side] == plr and Council.discard(c, value)
	elseif action == "vote" then
		changed = council and Council.vote(c, plr, value)
	elseif action == "ready" then
		if council and (p.ready == true) ~= (value == true) then
			p.ready = value == true
			tellAll()
		end
	elseif action == "role" then -- in an assault it counts from the next respawn, as the front does
		changed = typeof(value) == "string" and Council.roleById[value] ~= nil and p.role ~= value
		p.role = if changed then value else p.role
	elseif action == "front" then
		changed = (value == 1 or value == 2 or value == 3) and p.front ~= value
		p.front = if changed then value else p.front
	elseif action == "wing" then -- take or give up a wing general's seat
		changed = Council.volunteer(match.wings[p.side], plr, match.general[p.side], value)
	elseif action == "replace" and typeof(value) == "table" then
		local who = typeof(value.id) == "number" and Players:GetPlayerByUserId(value.id) or nil
		changed = who ~= nil and match.players[who] ~= nil and match.players[who].side == p.side
			and Council.replace(match.wings[p.side], plr, match.general[p.side], value.front, who)
	end
	if changed then
		tell(p.side)
	end
end)

orderRemote.OnServerEvent:Connect(function(plr, what)
	local p = match and match.players[plr]
	if p then
		orderRemote:FireClient(plr, order(plr, p, what))
	end
end)

local function command(name: string, run: (Player, string?) -> ())
	local cmd = Instance.new("TextChatCommand")
	cmd.Name = name .. "Command"
	cmd.PrimaryAlias = "/" .. name
	cmd.Parent = TextChatService
	cmd.Triggered:Connect(function(source: TextSource, text: string)
		local plr = Players:GetPlayerByUserId(source.UserId)
		if plr and MegaMap.allowed(plr) and match then
			run(plr, text:match("^%S+%s+(%S+)"))
		end
	end)
end
command("council", function()
	match.ends = 0
end)
command("general", function(plr, name)
	for who, p in match.players do
		if if name then who.Name:lower():sub(1, #name) == name:lower() else who == plr then
			match.general[p.side] = who
			demote(who, p.side)
			tell(p.side)
			return
		end
	end
	warn("Telhi: nobody in this Revelation is called", name)
end)
command("room", function() -- the other shape of war room, for this match and the ones after
	shape = if shape == "raised" then "lowered" else "raised"
	for _, side in SIDES do
		match.rooms[side]:Destroy()
		match.rooms[side] = buildRoom(side)
	end
	if match.phase == "council" then
		for plr in table.clone(match.players) do
			toRoom(plr)
		end
	end
end)

return Revelation
