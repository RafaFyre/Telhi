-- The hub: Onslaught's five open-air rooms stacked on a giant turtle walking down a road. You walk it as your hero
-- (the server spawns it on the lobby floor, Session.luau's Hub remote): climb the stairs on the turtle's head side
-- and use things in the rooms (prompts) to open the world map, hero select, factions and lore. The turtle stays
-- put and the road and scenery scroll past (cheap). Built locally, far from the battle map and the world map, on
-- open and destroyed on close. Config.Hub.enabled = false skips it (Menu.client.luau opens the world map instead).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ContextActionService = game:GetService("ContextActionService")

local Config = require(ReplicatedStorage.Shared.Config)
local Heroes = require(ReplicatedStorage.Shared.Heroes)
local Ui = require(script.Parent.Ui)
local Journey = require(script.Parent.Journey)
local Background = require(script.Parent.Background)
local WorldMapView = require(script.Parent.WorldMapView)
local HeroSelect = require(script.Parent.HeroSelect)
local FactionPanel = require(script.Parent.FactionPanel)
local LoreBook = require(script.Parent.LoreBook)

local O = Config.Hub.origin
local DECK = 19 -- top of the shell, where the tower stands
local FLOOR = 12 -- height of one room
local SPAN = 300 -- scenery wraps from -SPAN to +SPAN along x
local ROOT_Y = 3 -- HeroBody.ROOT_Y: the root's centre above the feet
local S = 2 -- the turtle and tower are built at this size, around O; the hero stays hero-sized

local WOOD = Color3.fromRGB(120, 80, 45)
local DARKWOOD = Color3.fromRGB(80, 52, 30)
local SHELL = Color3.fromRGB(95, 120, 60)
local SKIN = Color3.fromRGB(130, 170, 80)

-- Bottom to top. Each room: its name and a line about it, on a sign in the room. Its prompts are set up in open().
local ROOMS = {
	{ id = "Lobby", name = "MAP TABLE", blurb = "Spread out the Onslaught map and pick the next battle." },
	{ id = "Creeps", name = "CREEP ROOM", blurb = "Your warband: the creeps that march out to you in battle.\nCustomizing it is coming soon." },
	{ id = "Armory", name = "ARMORY", blurb = "Permanent upgrades, kept between matches. Coming soon.\n(Per-match upgrades: press B in battle.)" },
	{ id = "Mail", name = "MAILROOM", blurb = "Letters from the factions: your standing, who you fight for.\nMissions and jobs are coming soon." },
	{ id = "Bunks", name = "BUNKS", blurb = "Your heroes rest here. Pick the one you take to the match." },
}

local Hub = {}

local part, blob = Background.part, Background.blob

-- The turtle, facing +x. Returns its legs (with their hip CFrames) and head for the walk cycle.
local function buildTurtle(model: Model): ({ { p: Part, hip: CFrame, phase: number } }, Part)
	blob(model, Vector3.new(34, 16, 28), CFrame.new(O + Vector3.new(0, 12, 0)), SHELL)
	part(model, Vector3.new(36, 2, 30), CFrame.new(O + Vector3.new(0, 8, 0)), SHELL:Lerp(Color3.new(0, 0, 0), 0.3))
	for i = -1, 1 do -- plates on the shell
		blob(model, Vector3.new(9, 3, 9), CFrame.new(O + Vector3.new(i * 10, 18, 0)), SHELL:Lerp(Color3.new(1, 1, 0.6), 0.15))
	end
	part(model, Vector3.new(3, 2, 2), CFrame.new(O + Vector3.new(-19, 8, 0)), SKIN) -- tail
	local head = blob(model, Vector3.new(10, 8, 8), CFrame.new(O + Vector3.new(22, 10, 0)), SKIN)
	local legs = {}
	for _, at in { { 10, 9, 0 }, { 10, -9, math.pi }, { -10, 9, math.pi }, { -10, -9, 0 } } do
		local hip = CFrame.new(O + Vector3.new(at[1], 9, at[2]))
		local leg = part(model, Vector3.new(6, 9, 6), hip * CFrame.new(0, -4.5, 0), SKIN)
		table.insert(legs, { p = leg, hip = hip, phase = at[3] })
	end
	return legs, head
end

-- Five open-air floors stacked on the shell, wood posts between them, a prop per room, and switchback stairs up the
-- +x side. All of it is solid, for walking. Returns each floor's centre.
local function buildTower(parent: Model): { Vector3 }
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
	return centres
end

-- Ground and road stand still; trees, rocks and road dashes scroll toward -x and wrap. Returns the step function.
local function buildWorld(model: Model): (number) -> ()
	Background.ground(model, O, Color3.fromRGB(110, 150, 70))
	part(model, Vector3.new(2 * SPAN, 1, 60), CFrame.new(O + Vector3.new(0, -0.4, 0)), Color3.fromRGB(170, 130, 85)).CastShadow = false
	local props = {}
	local rng = Random.new(7)
	local function prop(x: number, z: number, kind: string)
		local base = CFrame.new(O + Vector3.new(0, 0, z))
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
		local offsets = {}
		for i, p in made do
			offsets[i] = base:ToObjectSpace(p.CFrame)
		end
		table.insert(props, { parts = made, offsets = offsets, x = x, base = base })
	end
	for x = -SPAN, SPAN, 18 do
		prop(x, -12, "dash")
		prop(x + 9, 12, "dash")
	end
	for _ = 1, 40 do
		prop(rng:NextNumber(-SPAN, SPAN), -rng:NextNumber(45, 180), "tree")
	end
	for _ = 1, 25 do
		prop(rng:NextNumber(-SPAN, SPAN), if rng:NextNumber() < 0.5 then -rng:NextNumber(40, 140) else rng:NextNumber(35, 60), "rock") -- the near side stays clear of the camera
	end

	local parts: { BasePart } = {}
	local cframes: { CFrame } = {}
	return function(dt: number)
		table.clear(parts)
		table.clear(cframes)
		for _, pr in props do
			pr.x -= Config.Hub.speed * dt
			if pr.x < -SPAN then
				pr.x += 2 * SPAN
			end
			local base = pr.base * CFrame.new(pr.x, 0, 0)
			for i, p in pr.parts do
				table.insert(parts, p)
				table.insert(cframes, base * pr.offsets[i])
			end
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

	local model = Instance.new("Model")
	model.Name = "Hub"
	local legs, head = buildTurtle(model)
	local centres = buildTower(model)
	-- Double size: everything built so far is the turtle and tower. Legs and floors are found again afterwards.
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			local cf = p.CFrame
			p.Size *= S
			p.CFrame = cf.Rotation + O + (cf.Position - O) * S
		end
	end
	for _, l in legs do
		l.hip = l.p.CFrame * CFrame.new(0, 4.5 * S, 0)
	end
	for i, c in centres do
		centres[i] = O + (c - O) * S
	end
	local stepWorld = buildWorld(model)
	local stepBands = Background.build(model, O, Journey.now, Background.HUB)
	stepBands(0)
	model.Parent = workspace

	local gui = Instance.new("ScreenGui")
	gui.Name = "Hub"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 10
	local running = true
	local controls = require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule") :: any):GetControls()
	local hubRemote = ReplicatedStorage:WaitForChild("Hub") :: RemoteEvent

	local function close(after: () -> ())
		running = false
		RunService:UnbindFromRenderStep("HubWalk")
		ContextActionService:UnbindAction("HubBack")
		controls:Enable(true)
		hubRemote:FireServer(false) -- before `after`: the server only starts a mode for a player with no hero out
		gui:Destroy()
		model:Destroy()
		after()
	end

	-- Hidden while a full-screen page (the world map) is up, your hero standing still; show() brings it all back.
	local function setShown(on: boolean)
		gui.Enabled = on
		controls:Enable(on)
	end
	local function show()
		camera.CameraType = Enum.CameraType.Custom
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if hum then
			camera.CameraSubject = hum -- the map moved the camera; CameraFollow sets it when the hero first arrives
		end
		setShown(true)
	end

	local back = Ui.plate(gui, UDim2.fromScale(0.07, 0.035), UDim2.fromScale(0.03, 0.03), true) :: TextButton
	Ui.text(back, "< MENU", UDim2.fromScale(0.8, 0.7), UDim2.fromScale(0.1, 0.15), Ui.YELLOW)
	back.Activated:Connect(function()
		close(onClose)
	end)
	ContextActionService:BindAction("HubBack", function(_, state)
		if state == Enum.UserInputState.Begin and gui.Enabled then
			close(onClose)
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.ButtonSelect) -- a gamepad can't click < MENU while it walks
	local title = Ui.text(gui, "ONSLAUGHT: ON THE ROAD", UDim2.fromScale(0.25, 0.035), UDim2.fromScale(0.72, 0.03), Ui.YELLOW)
	title.TextXAlignment = Enum.TextXAlignment.Right

	-- A sign in each room, over its open front: its name and what it's for. Seen only from near the room.
	for i, room in ROOMS do
		local anchor = part(model, Vector3.one, CFrame.new(centres[i] + Vector3.new(0, 8, 8) * S), Color3.new())
		anchor.Transparency = 1
		local sign = Instance.new("BillboardGui")
		sign.Size = UDim2.fromScale(14, 4) -- studs
		sign.MaxDistance = 30 * S
		sign.Parent = anchor
		Ui.text(sign, room.name, UDim2.fromScale(1, 0.4), UDim2.new(), Ui.YELLOW).TextXAlignment = Enum.TextXAlignment.Center
		local blurb = Ui.text(sign, room.blurb, UDim2.fromScale(1, 0.6), UDim2.fromScale(0, 0.4), Ui.WHITE, Enum.Font.GothamBold)
		blurb.TextWrapped = true
		blurb.TextXAlignment = Enum.TextXAlignment.Center
	end

	-- The things you use: a prompt (E, or a tap) on a prop, opening the page it stands for.
	local function prompt(room: number, at: Vector3, action: string, fn: () -> ())
		local anchor = part(model, Vector3.one, CFrame.new(centres[room] + at * S), Color3.new())
		anchor.Transparency = 1
		local p = Instance.new("ProximityPrompt")
		p.ActionText = action
		p.ObjectText = ROOMS[room].name
		p.HoldDuration = 0
		p.MaxActivationDistance = if action == "Open map" then 30 else 12 -- PROF: was 12 for all; the hero isn't doubled, so props sit further from it
		p.RequiresLineOfSight = false -- the anchors sit inside solid props
		p.Triggered:Connect(fn)
		p.Parent = anchor
	end
	prompt(1, Vector3.new(0, 4, 0), "Open map", function()
		setShown(false)
		WorldMapView.open(show, function()
			close(onFallback)
		end)
	end)
	prompt(4, Vector3.new(-3, 4.5, -8), "Factions", function()
		FactionPanel.open(playerGui)
	end)
	prompt(4, Vector3.new(6, 3.5, 1), "Lore", function()
		LoreBook.open(playerGui)
	end)
	prompt(5, Vector3.new(-6, 2, -6), "Choose hero", function()
		HeroSelect.open(playerGui, player:GetAttribute("Hero") or Heroes.default)
	end)

	-- Walk cycle: legs swing in diagonal pairs, the head nods; the world scrolls past. A hero that falls off the
	-- tower is put back on the lobby floor (its client owns it, so moving it here sticks).
	local t = 0
	local headHome = head.CFrame
	local home = CFrame.new(Config.Hub.spawn + Vector3.new(0, ROOT_Y, 0))
	RunService:BindToRenderStep("HubWalk", Enum.RenderPriority.Last.Value, function(dt)
		if not running or not gui.Enabled then
			return -- paused under the world map
		end
		t += dt
		local swing = Config.Hub.speed / 6 -- stride rate follows walking speed
		for _, l in legs do
			l.p.CFrame = l.hip * CFrame.Angles(0, 0, math.sin(t * swing + l.phase) * 0.35) * CFrame.new(0, -4.5 * S, 0)
		end
		head.CFrame = headHome * CFrame.new(0, math.sin(t * swing * 2) * 0.4 * S, 0)
		stepWorld(dt)
		stepBands(dt)
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root and root.Position.Y < O.Y + DECK * S - 6 then
			root.AssemblyLinearVelocity = Vector3.zero
			root.CFrame = home
		end
	end)

	gui.Parent = playerGui
	show()
	hubRemote:FireServer(true) -- your hero arrives on the lobby floor
end

return Hub
