-- The hub: Onslaught's five open-air rooms stacked on a giant turtle walking down a road. You walk it as your hero
-- (the server spawns it on the lobby floor, Session.luau's Hub remote): climb the outside stairs
-- and use things in the rooms (prompts) to open the world map, hero select, factions and lore. The turtle stays
-- put and the road and scenery scroll past (cheap). Built locally, far from the battle map and the world map, on
-- open and destroyed on close. Config.Hub.enabled = false skips it (Menu.client.luau opens the world map instead).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ContextActionService = game:GetService("ContextActionService")
local HttpService = game:GetService("HttpService")

local Config = require(ReplicatedStorage.Shared.Config)
local Heroes = require(ReplicatedStorage.Shared.Heroes)
local Tarantula = require(ReplicatedStorage.Shared.Tarantula)
local Beasts = require(ReplicatedStorage.Shared.Beasts)
local TurtleModel = require(ReplicatedStorage.Shared.TurtleModel)
local Warband = require(ReplicatedStorage.Shared.Warband)
local FRAMES = require(script.Parent.BugFrames)
local Ui = require(script.Parent.Ui)
local Journey = require(script.Parent.Journey)
local Background = require(script.Parent.Background)
local WorldMapView = require(script.Parent.WorldMapView)
local HeroSelect = require(script.Parent.HeroSelect)
local FactionPanel = require(script.Parent.FactionPanel)
local LoreBook = require(script.Parent.LoreBook)
local WarbandView = require(script.Parent.WarbandView)
local Weapons = require(script.Parent.WeaponRoomView)
local ShellrazerRooms = require(script.Parent.ShellrazerRooms)

local O = Config.Hub.origin
local DECK = 19 -- top of the shell, where the tower stands
local FLOOR = 12 -- height of one room
local SPAN = 600 -- scenery wraps from -SPAN to +SPAN along x, further out round a dragon (buildWorld)
local ROOT_Y = 3 -- HeroBody.ROOT_Y: the root's centre above the feet
local S = 2 -- the tower is built at this size, around O; the hero stays hero-sized

local WOOD = Color3.fromRGB(120, 80, 45)
local DARKWOOD = Color3.fromRGB(80, 52, 30)

-- Bottom to top. Each room: its name and a line about it, on a sign in the room. Its prompts are set up in open().
local ROOMS = {
	{ id = "Lobby", name = "MAP TABLE", blurb = "Spread out the Onslaught map and pick the next battle." },
	{ id = "Creeps", name = "CREEP ROOM", blurb = "Your warband: the creeps that march with you in battle.\nHire them, and pick who comes." },
	{ id = "Armory", name = "ARMORY", blurb = "Use the anvil to fit weapons on Shellrazer floors.\n(Per-match upgrades: press B in an Onslaught match.)" },
	{ id = "Mail", name = "MAILROOM", blurb = "Letters from the factions: your standing, who you fight for.\nMissions and jobs are coming soon." },
	{ id = "Bunks", name = "BUNKS", blurb = "Your heroes rest here. Pick the one you take to the match." },
}

local Hub = {}

local leaving: Model? = nil -- the last hub, while it's still being taken out of the world

local part, blob = Background.part, Background.blob

-- Five open-air floors stacked on the shell, wood posts between them, a prop per room, and switchback stairs up the
-- +x side, at size S. All of it is solid, for walking. Returns each floor's centre.
local function buildLegacyTower(parent: Model): { Vector3 }
	local model = Instance.new("Model")
	model.Name = "Tower"
	model.Parent = parent
	local centres = {}
	for i, room in ROOMS do
		local c = O + Vector3.new(0, DECK + (i - 1) * FLOOR, 0)
		centres[i] = c
		part(model, Vector3.new(24, 1, 20), CFrame.new(c), WOOD)
		for _, x in { -11, 11 } do
			for _, z in { -9, 9 } do
				part(model, Vector3.new(1, FLOOR, 1), CFrame.new(c + Vector3.new(x, FLOOR / 2, z)), DARKWOOD)
			end
		end
		part(model, Vector3.new(16, 1.5, 0.4), CFrame.new(c + Vector3.new(-4, 1.5, -9.8)), DARKWOOD) -- back rail, open at the stairs
		local f = CFrame.new(c + Vector3.new(0, 0.5, 0))
		if room.id == "Lobby" then -- the map table
			part(model, Vector3.new(12, 0.6, 8), f * CFrame.new(0, 3, 0), DARKWOOD)
			part(model, Vector3.new(11, 0.2, 7), f * CFrame.new(0, 3.4, 0), Color3.fromRGB(200, 185, 140))
			for _, xz in { { -3, -1 }, { 1, 2 }, { 3, -2 } } do
				part(model, Vector3.new(1, 1, 1), f * CFrame.new(xz[1], 3.9, xz[2]), Color3.fromRGB(190, 40, 40))
			end
			for _, x in { -5, 5 } do
				part(model, Vector3.new(0.6, 3, 0.6), f * CFrame.new(x, 1.5, 0), DARKWOOD)
			end
		elseif room.id == "Creeps" then -- cages and a banner
			for x = -7, 7, 7 do
				part(model, Vector3.new(4, 4, 4), f * CFrame.new(x, 2, -4), Color3.fromRGB(70, 70, 75)).Transparency = 0.5
				blob(model, Vector3.new(2.5, 1.5, 3), f * CFrame.new(x, 1, -4), Color3.fromRGB(150, 60, 40))
			end
			part(model, Vector3.new(6, 7, 0.2), f * CFrame.new(0, 6, -9.4), Color3.fromRGB(40, 90, 220))
		elseif room.id == "Armory" then -- weapon rack and an anvil
			part(model, Vector3.new(10, 0.5, 1), f * CFrame.new(-4, 6, -8), DARKWOOD)
			for x = -8, 0, 2 do
				part(model, Vector3.new(0.4, 6, 0.4), f * CFrame.new(x, 3, -8), Color3.fromRGB(170, 175, 180))
			end
			part(model, Vector3.new(4, 2, 2), f * CFrame.new(5, 1, 0), Color3.fromRGB(60, 60, 65))
		elseif room.id == "Mail" then -- pigeonholes, a desk and parcels
			for x = -3, 3 do
				for y = 0, 2 do
					part(model, Vector3.new(1.8, 1.8, 1.5), f * CFrame.new(x * 2 - 3, 2 + y * 2, -8.5), WOOD:Lerp(Color3.new(1, 1, 1), (x + y) % 2 * 0.2))
				end
			end
			part(model, Vector3.new(6, 3, 3), f * CFrame.new(6, 1.5, 1), DARKWOOD)
			part(model, Vector3.new(2, 1.5, 2), f * CFrame.new(-7, 0.75, 3), Color3.fromRGB(200, 170, 110))
		elseif room.id == "Bunks" then -- two bunk beds and a roof
			for _, x in { -6, 6 } do
				for _, y in { 1, 5 } do
					part(model, Vector3.new(8, 1, 4), f * CFrame.new(x, y, -6), Color3.fromRGB(170, 50, 50))
				end
				part(model, Vector3.new(0.6, 7, 0.6), f * CFrame.new(x - 4, 3.5, -6), DARKWOOD)
				part(model, Vector3.new(0.6, 7, 0.6), f * CFrame.new(x + 4, 3.5, -6), DARKWOOD)
			end
			part(model, Vector3.new(28, 1, 24), CFrame.new(c + Vector3.new(0, FLOOR, 0)) * CFrame.Angles(0, 0, math.rad(4)), Color3.fromRGB(150, 60, 40))
		end
	end

	-- Stairs: a landing beside each floor, in front (+z) on odd floors and behind on even ones, wrapping the corner
	-- post so you step straight onto the floor; ramps between them in two lanes (odd floors' ramps nearer the
	-- tower) so a switchback never runs into the one above it. 12 up over 20 along: about 31 degrees.
	local function top(i: number): number
		return centres[i].Y + 0.5
	end
	for i in ROOMS do
		local side = if i % 2 == 1 then 1 else -1
		part(model, Vector3.new(12, 1, 3), CFrame.new(O.X + 12, top(i) - 0.5, O.Z + side * 11.5), WOOD)
		if i < #ROOMS then
			local lane = O.X + (if i % 2 == 1 then 13.5 else 16.5)
			local a = Vector3.new(lane, top(i), O.Z + side * 10)
			local b = Vector3.new(lane, top(i + 1), O.Z - side * 10)
			part(model, Vector3.new(3, 1, (b - a).Magnitude), CFrame.lookAt((a + b) / 2, b) * CFrame.new(0, -0.5, 0), DARKWOOD)
		end
	end

	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p.CanCollide = true
		end
	end
	TurtleModel.grow(model, O, S, {})
	for i, c in centres do
		centres[i] = O + (c - O) * S
	end
	return centres
end

-- The server spawns at a known point. Align the chosen turtle's entry
-- deck with that point, leaving its tower at its native shell mount.
-- Room: side: how much wider it is each side than a War Turtle. grow: how many times bigger than that calls for the
-- scrolling area is. clear: studs further out, all round, the convoy keeps, or nil to just clear its sides: from the
-- lobby floor the great dragon's own shell hides the ground nearer than about 1120 studs.
type Room = { side: number, grow: number, clear: number? }
local GREAT = { grow = 2, clear = 1100 }
local function buildCaravan(parent: Model, name: string, rooms)
	local beast = Beasts.kinds[name] ~= nil
	if beast or name == "Juvenile Shellrazer" or name == "Adult Shellrazer" or name == "Elder Shellrazer" then
		local elder = name == "Elder Shellrazer"
		local adult = beast or elder or name == "Adult Shellrazer"
		local m, _, rig = require(game:GetService("ReplicatedStorage").Shared.Shellrazer).build(adult, nil, true, elder, nil, nil, if beast then name else nil)
		rooms.weapons=Weapons.mount(rig.floors)
		local installed=ShellrazerRooms.install(rig,name)
		for id,room in installed do rooms[id]=room end
		local entry=rooms.Lobby.floor
		local stand=entry.part.CFrame * CFrame.new(entry.socket.Position) * CFrame.new(6,0,6)
		local base=CFrame.new(Config.Hub.spawn)*CFrame.Angles(0,-math.pi/2,0)*stand:Inverse()
		rooms.Lobby.spawn=CFrame.new(6,entry.socket.Position.Y+ROOT_Y,6)
		local rays=RaycastParams.new()
		rays.FilterType=Enum.RaycastFilterType.Include
		rays.FilterDescendantsInstances={m}
		rays.RespectCanCollide=true
		local frames = {}
		local function animate(t)
			local char=Players.LocalPlayer.Character
			local root=char and char:FindFirstChild("HumanoidRootPart")
			local hum=char and char:FindFirstChildOfClass("Humanoid")
			local surface,relative
			if root and hum and hum.FloorMaterial~=Enum.Material.Air then
				local hit=workspace:Raycast(root.Position,Vector3.new(0,-ROOT_Y-1,0),rays)
				if hit then
					surface=hit.Instance
					relative=surface.CFrame:PointToObjectSpace(root.Position)
				end
			end
			rig.pose(base, frames, t, t * Config.Hub.speed, 1, -10)
			workspace:BulkMoveTo(rig.parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
			rooms.weapons.pose()
			if surface and root then
				root.CFrame=root.CFrame.Rotation + surface.CFrame*relative
			end
		end
		rig.pose(base, frames, 0, 0, 1, -10)
		for i,p in rig.parts do
			p.CFrame = frames[i]
			p.CanQuery = p.CanCollide
		end
		m.Parent = parent
		return base.Position, {side = Tarantula.kinds[name] and 170 or beast and 75 or elder and 100 or adult and 65 or 25, grow = 1}, animate
	end
	local centres=buildLegacyTower(parent)
	for i,room in ROOMS do rooms[room.id]={center=centres[i],targets={}} end
	local m, legs, head, s, floor = TurtleModel.caravan(name)
	local G = O + Vector3.new(0, DECK * S, 0) - floor
	local swing = if TurtleModel.dragons[name] then 0.25 else 0.35 -- radians each way: any more and a dragon's front and back feet meet
	local stride = legs[1].hip.Y * swing -- studs walked per radian of its legs' swing: the longer they are, the slower they swing
	m:TranslateBy(G)
	for _, l in legs do
		l.hip += G
	end
	if TurtleModel.dragons[name] then -- the shell falls away under the tower: a footing down to it
		part(m, Vector3.new(26 * S, 4 * s, 22 * S), CFrame.new(O + Vector3.new(0, DECK * S - 1 - 2 * s, 0)), DARKWOOD)
	end
	m.Parent = parent
	local nods = { { p = head, home = head.CFrame } } -- a dragon's face and horn nod with its head
	for _, p in head:GetChildren() do
		if p:IsA("BasePart") then
			table.insert(nods, { p = p, home = p.CFrame })
		end
	end
	local feet = {} -- and its thighs, feet and claws swing with its legs
	for _, l in legs do
		for _, p in l.p:GetChildren() do
			if p:IsA("BasePart") then
				table.insert(feet, { p = p, leg = l.p, at = l.p.CFrame:ToObjectSpace(p.CFrame) })
			end
		end
	end
	local great = name == "Great Dragon War Turtle"
	local deep = if TurtleModel.dragons[name] then 8 * s else 0 -- a dragon's long legs put the ground further down, so its shell hides more of it
	local room = { side = math.max(0, 15 * (s - S)) + deep, grow = if great then GREAT.grow else 1, clear = if great then GREAT.clear else nil }
	return G, room, function(t: number)
		local at = t * Config.Hub.speed / stride
		for _, l in legs do
			l.p.CFrame = l.hip * CFrame.Angles(0, 0, math.sin(at + l.phase) * swing) * CFrame.new(0, -4.5 * s, 0)
		end
		for _, f in feet do
			f.p.CFrame = f.leg.CFrame * f.at
		end
		for _, n in nods do
			n.p.CFrame = n.home + Vector3.new(0, math.sin(at * 2) * 0.4 * s, 0)
		end
	end
end

-- The convoy: the equipped warbands roving round your turtle, their names over them. Half of them, picked at random each
-- time the convoy's drawn, march on foot; the rest ride a Warband Turtle, the War Turtle's size. You can't walk to them.
-- SPOTS: where each may be (x, z from your turtle), far enough apart that they can drift (pose) without meeting. They're
-- dealt out at random too.
local SPOTS = { { 70, -100 }, { -60, 85 }, { -85, -75 }, { 85, 150 }, { -30, -185 }, { -190, 130 }, { -215, -130 }, { -70, 205 } }
assert(#SPOTS == Warband.SLOTS, "a spot for every warband")
-- shortcut: an army shows at most ARMY of its troops, so four come to the 300 cards BugView allows a phone. The front RIGS
-- are real models; the rest are cards of the Flea's frames, as far bugs are in battle until other kinds have frames.
local ARMY, FILES, RIGS, GAP = 75, 10, 5, 6 -- GAP: studs between troops

-- Where the convoy's i-th is at time t: it drifts about its spot, turning the way it drifts.
local function pose(G: Vector3, i: number, spot: { number }, room: Room, t: number): CFrame
	local x, z = spot[1], spot[2]
	if room.clear then
		local k = 1 + room.clear / math.sqrt(x * x + z * z)
		x, z = x * k, z * k
	else
		z += math.sign(z) * room.side
	end
	return CFrame.new(G + Vector3.new(x + 10 * math.sin(0.13 * t + i * 2.1), 0, z + 6 * math.sin(0.09 * t + i * 1.3)))
		* CFrame.Angles(0, -0.12 * math.cos(0.09 * t + i * 1.3), 0)
end

-- Which of the Flea's views a troop walking toward +x shows a camera (dx, dz) from it.
local function viewFrom(dx: number, dz: number): string
	if math.abs(dx) >= math.abs(dz) then
		return if dx >= 0 then "front" else "back"
	end
	return if dz > 0 then "right" else "left"
end

-- Returns a function that rebuilds it when the equipped warbands change, and its walk cycle.
local function buildConvoy(parent: Model, G: Vector3, room: Room): ((any) -> (), (number) -> ())
	local cardSize, cardY = 3.38, 1.27 -- the Flea's, as BugView's CARDS (its Body's height and lift)
	-- Each: { model, spot, parts, offsets (from its middle, facing +x), head } and, by part: legs (as TurtleModel.base gives
	-- them), bob (which front-rank troop it's part of), cards ({ decal, k (its number), frame }).
	local groups = {}
	local parts, cframes = {}, {} -- what moves, set all at once each frame
	local shown: string? = nil

	-- Puts an army in `m`, its front rank real models, and returns how high its name goes.
	local function army(m: Model, g, id: string, count: number): number
		local creep = Warband.byId[id]
		local rig = Heroes.buildModel(creep.stats)
		rig.PrimaryPart = nil -- it's its Body, which would be the pivot; it stands at the origin facing -Z, so turn it about that
		rig.WorldPivot = CFrame.identity
		local size = rig:GetExtentsSize()
		local wide = math.max(GAP, size.X + 1)
		local rigs = math.min(RIGS, count)
		for k = 1, rigs do
			local r = if k == rigs then rig else rig:Clone()
			r:PivotTo(CFrame.new(size.Z / 2 + GAP, 0, (k - (rigs + 1) / 2) * wide) * CFrame.Angles(0, -math.pi / 2, 0))
			r.Parent = m
			for _, p in r:GetDescendants() do
				if p:IsA("BasePart") then
					p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
					g.bob[p] = k
				end
			end
		end
		for k = 1, math.min(ARMY, count) - rigs do
			local file, rank = (k - 1) % FILES, (k - 1) // FILES
			local p = part(m, Vector3.new(cardSize, cardSize, 0.05), CFrame.new(-rank * GAP, cardY, (file - (FILES - 1) / 2) * GAP), Color3.new())
			p.Transparency, p.CastShadow = 1, false
			local decal = Instance.new("Decal")
			decal.Face, decal.Color3 = Enum.NormalId.Back, Config.FrameTint -- the side that faces the camera below
			decal.Parent = p
			g.cards[p] = { decal = decal, k = k, frame = "" }
		end
		return 16
	end

	local rng = Random.new()
	local function shuffled(n: number): { number }
		local out = {}
		for i = 1, n do
			table.insert(out, rng:NextInteger(1, i), i)
		end
		return out
	end
	local function show(w)
		local equipped = w.equipped
		local key = table.concat(equipped, ",")
		for _, id in equipped do
			key ..= "," .. (w.levels[id] or 1)
		end
		if key == shown then
			return
		end
		shown = key
		for _, g in groups do
			g.model:Destroy()
		end
		table.clear(groups)
		local ids = {}
		for _, id in equipped do
			if id ~= "" then
				table.insert(ids, id)
			end
		end
		local spots, order = shuffled(#SPOTS), shuffled(#ids)
		for i, id in ids do
			local m = Instance.new("Model")
			m.Name = id
			local g = { model = m, spot = SPOTS[spots[i]], parts = {}, offsets = {}, bob = {}, cards = {}, legs = {}, head = nil }
			local top, legs, head
			if order[i] <= #ids // 2 then
				top = army(m, g, id, Warband.count(w, id))
			else
				legs, head = TurtleModel.facility(m, Vector3.zero, S, part, blob)
				top = TurtleModel.FACILITY_TOP * S + 6
			end
			local anchor = part(m, Vector3.one, CFrame.new(0, top, 0), Color3.new())
			anchor.Transparency = 1
			local sign = Instance.new("BillboardGui")
			local far = 1 + (room.clear or 0) / 400 -- readable from further off
			sign.Size = UDim2.fromScale(30 * far, 6 * far) -- studs
			sign.MaxDistance = 900 * far
			sign.Parent = anchor
			Ui.text(sign, id, UDim2.fromScale(1, 1), UDim2.new(), Ui.YELLOW).TextXAlignment = Enum.TextXAlignment.Center
			for _, p in m:GetDescendants() do
				if p:IsA("BasePart") then
					table.insert(g.parts, p)
					table.insert(g.offsets, p.CFrame)
				end
			end
			for _, l in legs or {} do
				g.legs[l.p] = l
			end
			g.head = head
			m.Parent = parent
			table.insert(groups, g)
		end
	end
	return show, function(t: number)
		table.clear(parts)
		table.clear(cframes)
		local camera = workspace.CurrentCamera.CFrame
		local stride = t * Config.Hub.speed
		for i, g in groups do
			local at = pose(G, i, g.spot, room, t)
			local away = camera.Position - at.Position
			local prefix = "Flea_ally_" .. viewFrom(away.X, away.Z) .. "_walk_"
			for n, p in g.parts do
				local cf = at * g.offsets[n]
				local leg, card, troop = g.legs[p], g.cards[p], g.bob[p]
				if leg then
					cf = at * leg.hip * CFrame.Angles(0, 0, math.sin(stride / (3 * S) + i + leg.phase) * 0.35) * CFrame.new(0, -4.5 * S, 0)
				elseif card then
					cf = camera.Rotation + cf.Position
					local frame = prefix .. (math.floor(t * 8) + card.k) % 4
					if frame ~= card.frame then
						card.frame = frame
						card.decal.Texture = FRAMES[frame]
					end
				elseif troop then
					cf += Vector3.new(0, math.abs(math.sin(t * 6 + troop)) * 0.5, 0)
				elseif p == g.head then
					cf += Vector3.new(0, math.sin((stride / (3 * S) + i) * 2) * 0.4 * S, 0)
				end
				table.insert(parts, p)
				table.insert(cframes, cf)
			end
		end
		workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

-- Ground and road stand still; trees, rocks and road dashes scroll toward -x and wrap. G: where your turtle stands. Returns the ground and the step function.
local function buildWorld(model: Model, G: Vector3, room: Room): (Part, (number) -> ())
	local SPAN = (SPAN + 2 * room.side) * room.grow
	local past = 235 + (room.clear or room.side) -- past the convoy, which would walk through trees
	local ground = Background.ground(model, G, Color3.fromRGB(110, 150, 70))
	blob(model, Vector3.new(2 * SPAN, 1, 120), CFrame.new(G + Vector3.new(0, -0.4, 0)), Color3.fromRGB(170, 130, 85), Enum.MeshType.Brick).CastShadow = false -- (longer than a part can be, round the great dragon)
	local props = {}
	local parts: { BasePart } = {}
	local cframes: { CFrame } = {}
	local rng = Random.new(7)
	local function prop(x: number, z: number, kind: string)
		local base = CFrame.new(G + Vector3.new(0, 0, z))
		local made: { Part }
		if kind == "tree" then
			local h = rng:NextNumber(10, 22)
			made = {
				part(model, Vector3.new(2, h, 2), base * CFrame.new(0, h / 2, 0), DARKWOOD),
				blob(model, Vector3.new(1, 0.8, 1) * rng:NextNumber(10, 16), base * CFrame.new(0, h, 0), Color3.fromRGB(60, 120, 50):Lerp(Color3.fromRGB(150, 160, 60), rng:NextNumber())),
			}
		elseif kind == "rock" then
			local s = rng:NextNumber(2, 6)
			made = { blob(model, Vector3.new(1.4, 0.8, 1) * s, base * CFrame.new(0, s * 0.3, 0), Color3.fromRGB(130, 125, 120)) }
		else -- a dash in the road's wheel ruts
			made = { part(model, Vector3.new(6, 0.2, 1), base * CFrame.new(0, 0.15, 0), Color3.fromRGB(140, 100, 60)) }
			made[1].CastShadow = false
		end
		-- Scenery translates along world X. Keep its original rotation and part order.
		for _,p in made do
			parts[#parts+1]=p
			props[#props+1]={rest=p.CFrame,x=x}
		end
	end
	for x = -SPAN, SPAN, 18 * room.grow do
		prop(x, -24, "dash")
		prop(x + 9, 24, "dash")
	end
	for _ = 1, 120 do
		prop(rng:NextNumber(-SPAN, SPAN), -rng:NextNumber(past, past + 165 * room.grow), "tree")
	end
	if room.clear then -- and in the empty ring inside the convoy, clear of the turtle's sides
		for i = 1, 120 do
			prop(rng:NextNumber(-SPAN, SPAN), (if i % 2 == 0 then 1 else -1) * rng:NextNumber(265, 450), "tree")
		end
	end
	for _ = 1, 75 do
		prop(rng:NextNumber(-SPAN, SPAN), if rng:NextNumber() < 0.5 then -rng:NextNumber(80, 280) else rng:NextNumber(70, 120), "rock") -- the near side stays clear of the camera
	end

	return ground, function(dt: number)
		local distance=Config.Hub.speed*dt
		for i,pr in props do
			local x=pr.x-distance
			if x < -SPAN then x+=2*SPAN end
			pr.x=x
			cframes[i]=pr.rest+Vector3.new(x,0,0)
		end
		workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

-- Opens the hub. onClose runs when the player backs out to the main menu; onFallback runs (after the hub closes)
-- when the world map says to play the lobby's own battle instead.
function Hub.open(onClose: () -> (), onFallback: () -> ())
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
	local camera = workspace.CurrentCamera

	if leaving then
		leaving.Parent = nil -- back already: out of the new one's way
	end
	local model = Instance.new("Model")
	model.Name = "Hub"
	local rooms = {}
	local signs, prompts = {}, {}
	local bindRooms
	local equipped
	local physics
	local world: Model? = nil
	local fortress: string? = nil
	local G: Vector3, ground: Part -- where the turtle stands, and what on
	local road: Part
	local stepCaravan, stepWorld, showConvoy, stepConvoy, stepBands
	local function update()
		local saved = player:GetAttribute("Warband")
		local w = Warband.clean(saved and HttpService:JSONDecode(saved))
		if w.fortress ~= fortress then
			fortress = w.fortress
			if world then
				world:Destroy()
			end
			local m = Instance.new("Model")
			m.Name = "World"
			rooms,signs,prompts={},{},{}
			local room: Room
			G, room, stepCaravan = buildCaravan(m, w.fortress,rooms)
			bindRooms(m)
			ground, stepWorld = buildWorld(m, G, room)
			-- The scenery plane moves when the map opens. Keep the contact
			-- plane fixed at the surface of the road under the caravan.
			road = part(m, Vector3.new(2048,1,2048), CFrame.new(G-Vector3.new(0,.4,0)), WOOD)
			road.Name, road.Transparency = "HubGround", 1
			road.CanCollide, road.CanQuery = true, true
			showConvoy, stepConvoy = buildConvoy(m, G, room)
			local view = table.clone(Background.HUB) -- the mid ground and the fog before and in it, further out round a dragon: its tail is long
			local out, grow = 2 * room.side, room.grow
			view.near = (view.near + out) * grow
			view.fog = { (view.fog[1] + out) * grow, (view.fog[2] + out) * grow, view.fog[3] * grow, unpack(view.fog, 4) }
			stepBands = Background.build(m, G, Journey.now, view)
			stepBands(0)
			m.Parent = model
			world = m
		end
		if rooms.weapons then rooms.weapons.update(w.weapons[w.fortress] or {}) end
		showConvoy(w)
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "Hub"
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling -- the weapon rooms open over the rest
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 10
	local touring=player:GetAttribute("Tour")==true
	local visited=player:GetAttribute("TourRooms") or 0
	local tourEvent=ReplicatedStorage:WaitForChild("TourRoom")
	local tourStart=os.clock()
	local tourLabel=Ui.text(gui,"",UDim2.fromScale(.63,.085),UDim2.fromScale(.185,.075),Ui.YELLOW)
	tourLabel.BackgroundColor3=Ui.INK
	tourLabel.BackgroundTransparency=.12
	tourLabel.Visible=touring
	tourLabel.TextXAlignment=Enum.TextXAlignment.Center
	local function tourHint()
		local left={}
		local count=0
		for i,room in ROOMS do
			if bit32.band(visited,2^(i-1))~=0 then count+=1
			elseif i~=1 then table.insert(left,room.name) end
		end
		local msg=if os.clock()-tourStart<7 and count==0 then "This is the lobby. Customize the base loadout of your heroes and creeps here."
			elseif #left==0 then "It's time for our first mission. Open the campaign map at the bottom war table."
			else "Each room has a different purpose. Press E to explore: "..table.concat(left," / ")
		tourLabel.Text="EXPLORE THE SHELLRAZER   "..count.." / 5\n"..msg
	end
	if touring then tourHint() task.delay(7,function() if gui.Parent then tourHint() end end) end
	local running = true
	local travelling = false
	local controls = require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule") :: any):GetControls()
	local hubRemote = ReplicatedStorage:WaitForChild("Hub") :: RemoteEvent

	local function close(after: () -> ())
		running = false
		equipped:Disconnect()
		physics:Disconnect()
		RunService:UnbindFromRenderStep("HubWalk")
		ContextActionService:UnbindAction("HubBack")
		controls:Enable(true)
		if not travelling then hubRemote:FireServer(false) end
		gui:Destroy()
		leaving = model
		-- Taken apart a few milliseconds a frame: a battle may be starting, and its ten thousand things leaving the world
		-- at once were a third of a second. It's far from any battle, so nobody sees it go. Children before parents.
		task.spawn(function()
			local all = model:GetDescendants()
			local deadline = os.clock() + 0.003
			for i = #all, 1, -1 do
				all[i]:Destroy()
				if os.clock() >= deadline then
					task.wait()
					deadline = os.clock() + 0.003
				end
			end
			model:Destroy()
			if leaving == model then
				leaving = nil
			end
		end)
		after()
	end

	-- Hidden while a full-screen page (the world map) is up, your hero standing still; show() brings it all back.
	local function setShown(on: boolean)
		gui.Enabled = on
		controls:Enable(on)
		ground.Position = Vector3.new(G.X, (if on then G.Y else O.Y) - 0.5, G.Z) -- under the world map (its ORIGIN), whichever turtle you have
	end
	local function show()
		camera.CameraType = Enum.CameraType.Custom
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if hum then
			camera.CameraSubject = hum -- the map moved the camera; CameraFollow sets it when the hero first arrives
		end
		setShown(true)
	end

	local back = Ui.button(gui, "< MENU", UDim2.fromScale(0.09, 0.05), UDim2.fromScale(0.03, 0.025), Ui.YELLOW, function()
		close(onClose)
	end)
	ContextActionService:BindAction("HubBack", function(_, state)
		if state == Enum.UserInputState.Begin and gui.Enabled and not travelling then
			close(onClose)
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.ButtonSelect) -- a gamepad can't click < MENU while it walks
	Ui.sign(gui, "ONSLAUGHT: ON THE ROAD", UDim2.fromScale(0.25, 0.05), UDim2.fromScale(0.72, 0.025))

	-- Rebind on a fortress change. An attachment or prop is owned by
	-- its deck, so UI and geometry cannot drift apart.
	bindRooms=function(parent)
		local function anchorFor(i,at,action)
			local record=rooms[ROOMS[i].id]
			if record.floor then
				if action then return assert(record.targets[action],action) end
				local sign=Instance.new("Attachment")
				sign.Name="RoomSign"
				sign.Position=Vector3.new(0,math.min(11,record.floor.socket:GetAttribute("ClearHeight")*.72),0)
				sign.Parent=record.floor.part
				return sign
			end
			local anchor=part(parent,Vector3.one,CFrame.new(record.center+at*S),Color3.new())
			anchor.Transparency=1
			return anchor
		end
		for i, room in ROOMS do
			local anchor=anchorFor(i,Vector3.new(0,8,8),nil)
			local sign = Instance.new("BillboardGui")
			sign.Size = UDim2.fromOffset(292, 82)
			sign.AlwaysOnTop = true
			sign.Enabled = false
			signs[i] = sign
			local panel=Ui.plate(sign,UDim2.fromScale(1,1),UDim2.new(),false,.4)
			sign.MaxDistance = 180
			sign.Parent = anchor
			Ui.text(panel, room.name, UDim2.fromScale(0.88, 0.3), UDim2.fromScale(0.06, 0.14), Ui.YELLOW).TextXAlignment = Enum.TextXAlignment.Center
			local blurb = Ui.text(panel, room.blurb, UDim2.fromScale(0.88, 0.4), UDim2.fromScale(0.06, 0.45), Ui.WHITE, Enum.Font.BuilderSansBold)
			blurb.Name="Description"
			blurb.TextWrapped = true
			blurb.TextXAlignment = Enum.TextXAlignment.Center
		end

		-- The things you use: a prompt (E, or a tap) on a prop, opening the page it stands for.
		local function prompt(room: number, at: Vector3, action: string, fn: () -> ())
			local anchor=anchorFor(room,at,action)
			local p = Instance.new("ProximityPrompt")
			p.ActionText = action
			p.ObjectText = ROOMS[room].name
			p.HoldDuration = 0
			p.MaxActivationDistance = if rooms.Lobby.floor then 10 elseif action=="Open map" then 22 else 12
			p.Enabled = false
			table.insert(prompts, {room=room, prompt=p})
			p.RequiresLineOfSight = false -- the anchors sit inside solid props
			p.Triggered:Connect(function()
				if touring then
					if room==1 and visited<30 then tourHint() return end
					visited=bit32.bor(visited,2^(room-1))
					tourEvent:FireServer(room)
					tourHint()
				end
				fn()
			end)
			p.Parent = anchor
		end
		prompt(1, Vector3.new(0, 4, 0), "Open map", function()
			if WorldMapView.open(show, function()
				travelling = true
				back.Visible = false
				show()
				player:GetAttributeChangedSignal("Mode"):Once(function()
					close(function() end)
				end)
				onFallback()
			end) then
				setShown(false)
			end
		end)
		prompt(2, Vector3.new(0, 3, -4), "Warband", function()
			WarbandView.open(playerGui)
		end)
		if rooms.Armory.floor or touring then
			prompt(3,Vector3.zero,"Weapon rooms",function()
				Weapons.open(gui,player)
			end)
		end
		prompt(4, Vector3.new(-3, 4.5, -8), "Factions", function()
			FactionPanel.open(playerGui)
		end)
		prompt(4, Vector3.new(6, 3.5, 1), "Lore", function()
			LoreBook.open(playerGui)
		end)
		prompt(5, Vector3.new(-6, 2, -6), "Choose hero", function()
			HeroSelect.open(playerGui, player:GetAttribute("Hero") or Heroes.default)
		end)
	end
	update()
	equipped=player:GetAttributeChangedSignal("Warband"):Connect(update)
	model.Parent=workspace

	local rays=RaycastParams.new()
	rays.FilterType=Enum.RaycastFilterType.Include
	rays.RespectCanCollide=true
	rays.FilterDescendantsInstances={model}
	local function nearRoom(root: BasePart?)
		local current=0
		if root and gui.Enabled and not travelling then
			for i,info in ROOMS do
				local room=rooms[info.id]
				if room.floor then
					local floor=room.floor
					local d=floor.part.CFrame:PointToObjectSpace(root.Position)
					local half=floor.part.Size.X/2+.5
					local height=floor.socket:GetAttribute("ClearHeight")+floor.part.Size.Y
					if math.abs(d.X)<=half and math.abs(d.Z)<=half and d.Y>=0 and d.Y<height then
						current=i
						break
					end
				else
					local d=root.Position-room.center
					if math.abs(d.X)<=23 and math.abs(d.Z)<=23 and d.Y>=0 and d.Y<FLOOR*S then
						current=i
						break
					end
				end
			end
		end
		for i,sign in signs do sign.Enabled=i==current end
		for _,entry in prompts do entry.prompt.Enabled=entry.room==current and (not touring or entry.room~=1 or visited>=30) end
	end
	local t = 0
	physics=RunService.PreSimulation:Connect(function(dt)
		if running and gui.Enabled then
			t+=dt
			stepCaravan(t)
		end
	end)
	RunService:BindToRenderStep("HubWalk", Enum.RenderPriority.Last.Value, function(dt)
		if not running or not gui.Enabled then
			nearRoom(nil)
			return -- paused under the world map
		end
		stepConvoy(t)
		stepWorld(dt)
		stepBands(dt)
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		nearRoom(root)
		if root and root.Position.Y<=G.Y+ROOT_Y+.22 then
			local hit=workspace:Raycast(root.Position,Vector3.new(0,-ROOT_Y-.12,0),rays)
			local hum=root.Parent:FindFirstChildOfClass("Humanoid")
			if hit and hit.Instance==road and hum and hum.FloorMaterial~=Enum.Material.Air then
				root.AssemblyLinearVelocity=Vector3.zero
				root.AssemblyAngularVelocity=Vector3.zero
				local entry=rooms.Lobby
				root.CFrame=if entry.floor then CFrame.new((entry.floor.part.CFrame*entry.spawn).Position)
					else CFrame.new(Config.Hub.spawn+Vector3.new(0,ROOT_Y,0))
			end
		end
	end)

	gui.Parent = playerGui
	show()
	hubRemote:FireServer(true) -- your hero arrives on the lobby floor
end

return Hub
