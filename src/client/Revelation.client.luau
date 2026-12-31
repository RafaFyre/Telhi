-- Revelation's war council on your screen: opens it when a council starts, keeps the clocks ticking, and draws the war room's map
-- table and wall board. M opens and shuts it, in the war room and in the assault.
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Council = require(ReplicatedStorage.Shared.Council)
local Heroes = require(ReplicatedStorage.Shared.Heroes)
local HeroSelect = require(script.Parent.HeroSelect)
local WarbandView = require(script.Parent.WarbandView)
local RoomCreeps = require(script.Parent.RoomCreeps)
local Ui = require(script.Parent.Ui)
local WarRoom = require(script.Parent.WarRoom)
local PointsView = require(script.Parent.PointsView)
local Layout = require(ReplicatedStorage.Shared.MegaLayout)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
local remote = ReplicatedStorage:WaitForChild("Council") :: RemoteEvent
local leave = ReplicatedStorage:WaitForChild("LeaveMode") :: RemoteEvent

local state: any = nil -- what the server last said; nil outside a Revelation
local screen: any = nil -- { gui, update, clock } while the council screen is up
local room: any = nil -- { guis, update, clock, creeps, clear }: the table and the wall board of your side's war room, and the creeps running round it
local window: (() -> ())? = nil -- shuts the hero or the creep screen

-- What shows while the council screen is down: the clock, and the way back to it.
local hud = Instance.new("ScreenGui")
hud.Name = "RevelationHud"
hud.ResetOnSpawn = false
hud.Enabled = false
local hudClock = Ui.sign(hud, "", UDim2.fromScale(0.2, 0.06), UDim2.new(0.4, 0, 0, 4)):FindFirstChild("Label") :: TextLabel

local function shutWindow()
	if window then
		window()
		window = nil
	end
end
local function shut()
	if screen then
		screen.gui:Destroy()
		screen = nil
		player:SetAttribute("MenuOpen", false) -- local only, as Settings sets it: ShiftLock frees the mouse while it's on
	end
	hud.Enabled = state ~= nil
end
local function readyUp() -- or, pressed again, not ready after all
	if state then
		remote:FireServer("ready", not state.isReady)
	end
end
local function openHero()
	shutWindow()
	window = HeroSelect.open(playerGui, player:GetAttribute("Hero") or Heroes.default)
end
local function openWarband()
	shutWindow()
	window = WarbandView.open(playerGui)
end
local function open()
	if screen or not state or state.phase == "over" then
		return
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "WarCouncil"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 12 -- under the hero and creep screens it opens
	local update, clock, sheet = WarRoom.screen(gui, state, function(action, value)
		remote:FireServer(action, value)
	end, {
		hero = openHero, warband = openWarband, ready = readyUp, walk = shut,
		leave = function()
			leave:FireServer()
		end,
	})
	screen = { gui = gui, update = update, clock = clock, sheet = sheet }
	update(state)
	gui.Parent = playerGui
	hud.Enabled = false
	player:SetAttribute("MenuOpen", true)
end
local openButton = Ui.button(hud, "WAR COUNCIL (M)", UDim2.fromScale(0.14, 0.05), UDim2.new(0.61, 0, 0, 7), Ui.YELLOW, open)
local readyButton = Ui.button(hud, "READY UP", UDim2.fromScale(0.14, 0.05), UDim2.new(0.25, 0, 0, 7), Ui.GREEN, readyUp)

local function surface(part: BasePart, face: Enum.NormalId, density: number): SurfaceGui
	local s = Instance.new("SurfaceGui")
	s.Name = "WarRoom" .. part.Name
	s.Adornee, s.Face = part, face
	s.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	s.PixelsPerStud = density
	s.LightInfluence = 0
	s.ResetOnSpawn = false
	s.Parent = playerGui
	return s
end
local function strip()
	if room then
		for _, g in room.guis do
			g:Destroy()
		end
		room.clear()
		room = nil
	end
end
local function furnish()
	local side = state.side
	local model = workspace:WaitForChild("War room " .. side, 20)
	local tableTop = model and model:WaitForChild("MapTable", 20) :: BasePart?
	local board = model and model:WaitForChild("Board", 20) :: BasePart?
	if not (tableTop and board and state) or room then
		return
	end
	local top, wall = surface(tableTop, Enum.NormalId.Front, 16), surface(board, Enum.NormalId.Front, 12)
	local sheet = Instance.new("Frame")
	sheet.Size = UDim2.fromScale(1, 1)
	sheet.BackgroundColor3, sheet.BorderSizePixel = Ui.INK, 0
	sheet.Parent = top
	local drawMap = WarRoom.map(sheet, state.seed)
	local clock = Ui.text(wall, "", UDim2.fromScale(0.9, 0.55), UDim2.fromScale(0.05, 0.06), Ui.YELLOW)
	local word = Ui.text(wall, "", UDim2.fromScale(0.9, 0.2), UDim2.fromScale(0.05, 0.68), Ui.WHITE, Enum.Font.BuilderSansBold)
	clock.TextXAlignment, word.TextXAlignment = Enum.TextXAlignment.Center, Enum.TextXAlignment.Center
	local creeps, clear = RoomCreeps.new(side, model:GetPivot(), Council.ROOMS[model:GetAttribute("Shape")])
	room = { guis = { top, wall }, clock = clock, creeps = creeps, clear = clear, update = function(s)
		drawMap(s)
		word.Text = WarRoom.word(s)
		creeps(s.phase == "council") -- the battle draws its own
	end }
	room.update(state)
	local gone: RBXScriptConnection
	gone = model.AncestryChanged:Connect(function() -- the match is over, or /room swapped it for the other shape
		gone:Disconnect()
		strip()
		task.wait(0.5)
		if state then
			furnish()
		end
	end)
end

local function left()
	state = nil
	shutWindow()
	shut()
	strip()
end

remote.OnClientEvent:Connect(function(new)
	local turned = not state or state.phase ~= new.phase or state.assault ~= new.assault
	local first = state == nil
	state = new
	if turned then
		shutWindow()
		shut()
		if new.phase == "council" then
			workspace.CurrentCamera.CameraType = Enum.CameraType.Custom
			open()
		end
	elseif screen then
		screen.update(new)
	end
	if first then
		task.spawn(furnish)
	elseif room then
		room.update(new)
	end
end)
player:GetAttributeChangedSignal("Revelation"):Connect(function()
	if not player:GetAttribute("Revelation") then
		left()
	end
end)

UserInputService.InputBegan:Connect(function(input, processed)
	local covered = playerGui:FindFirstChild("HeroSelect") or playerGui:FindFirstChild("Warband")
	if state and not processed and input.KeyCode == Enum.KeyCode.M and not covered then
		(if screen then shut else open)()
	end
end)
-- Aboard a transport, where on the map to land instead (server/Transport.luau): right-click, or press and hold on a touch screen.
local transport = ReplicatedStorage:WaitForChild("Transport") :: RemoteEvent
local function landAt(p: Vector2)
	local sheet = screen and screen.sheet
	if not (sheet and player:GetAttribute("Riding")) then
		return
	end
	local u, v = (p.X - sheet.AbsolutePosition.X) / sheet.AbsoluteSize.X, (p.Y - sheet.AbsolutePosition.Y) / sheet.AbsoluteSize.Y
	if u >= 0 and u <= 1 and v >= 0 and v <= 1 then
		transport:FireServer(Vector3.new((u - 0.5) * Layout.WIDTH, 0, (v - 0.5) * Layout.DEPTH))
	end
end
UserInputService.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton2 then
		landAt(Vector2.new(input.Position.X, input.Position.Y))
	end
end)
UserInputService.TouchLongPress:Connect(function(at, inputState)
	if inputState == Enum.UserInputState.Begin then
		landAt(at[1])
	end
end)
player:GetAttributeChangedSignal("Riding"):Connect(function()
	if screen and state and state.phase == "assault" and not player:GetAttribute("Riding") then
		shut() -- he has landed
	end
end)
ProximityPromptService.PromptTriggered:Connect(function(prompt)
	if not state or state.phase ~= "council" or screen then
		return
	elseif prompt.Name == "Council" then
		open()
	elseif prompt.Name == "Hero" then
		openHero()
	elseif prompt.Name == "Warband" then
		openWarband()
	end
end)

hud.Parent = playerGui
task.spawn(function()
	while true do
		task.wait(0.2)
		PointsView.step(state)
		if state then
			local time = Council.clock(state.ends - workspace:GetServerTimeNow())
			hudClock.Text = `{if state.phase == "council" then "WAR COUNCIL" elseif state.phase == "over" then "THE END" else "ASSAULT " .. state.assault .. " OF " .. Council.ASSAULTS}  {time}`
			openButton.Visible = state.phase ~= "over" and not player:GetAttribute("Strategic") -- the map camera has the screen
			readyButton.Visible = state.phase == "council"
			local label = readyButton:FindFirstChild("Label") :: TextLabel
			label.Text, label.TextColor3 = WarRoom.ready(state)
			if screen then
				screen.clock.Text = time
			end
			if room then
				room.clock.Text = time
			end
		end
	end
end)
