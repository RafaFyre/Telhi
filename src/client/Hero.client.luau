-- Input (strike, ability, rally, follow), strike feedback, the HUD. Mobile gets an on-screen button per action.
local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Debris = game:GetService("Debris")
local UserInputService = game:GetService("UserInputService")

local Heroes = require(ReplicatedStorage.Shared.Heroes)
local Surfaces = require(ReplicatedStorage.Shared.Surfaces)
local AbilityText = require(ReplicatedStorage.Shared.AbilityText)
local Soundscape = require(script.Parent.Soundscape)
local Ui = require(script.Parent.Ui)
local Execution = require(script.Parent.Execution)
local LockOn = require(script.Parent.LockOn)
local Radial = require(script.Parent.Radial)

local player = Players.LocalPlayer
local abilityRemote = ReplicatedStorage:WaitForChild("Ability") :: RemoteEvent
local strike = ReplicatedStorage:WaitForChild("Strike") :: RemoteEvent
local order = ReplicatedStorage:WaitForChild("Order") :: RemoteEvent
local controls=ReplicatedStorage:WaitForChild("StarterControl")
local mouse = player:GetMouse()

-- HUD
local gui = Instance.new("ScreenGui")
gui.Name = "TelhiHud"
gui.ResetOnSpawn = false
-- Battle panel, bottom centre: name tab, health bar, five ability slots. Hidden in Strategic View.
local SLOT, GAP, TAB, BODY = 39, 13, 20, 79 -- the mockup's proportions at 1.5x
local hud = Instance.new("Frame")
hud.AnchorPoint = Vector2.new(0.5, 1)
hud.Position = UDim2.new(0.5, 0, 1, -8)
hud.Size = UDim2.new(0, 5 * SLOT + 4 * GAP + 12, 0, TAB + BODY)
hud.BackgroundTransparency = 1
hud.Visible = false
hud.Parent = gui
local tab = Instance.new("TextLabel")
tab.Size = UDim2.new(1, 0, 0, TAB)
tab.BackgroundColor3 = Ui.INK
tab.BorderSizePixel = 0
tab.TextColor3 = Color3.new(1, 1, 1)
tab.Font = Enum.Font.BuilderSansBold
tab.TextSize = 19
tab.TextXAlignment = Enum.TextXAlignment.Left
local tabPad = Instance.new("UIPadding")
tabPad.PaddingLeft = UDim.new(0, 8)
tabPad.Parent = tab
tab.Parent = hud
local body = Ui.plate(hud, UDim2.new(1, 0, 0, BODY), UDim2.fromOffset(0, TAB), false, 0.2)
local barBack = Instance.new("Frame")
barBack.Position = UDim2.new(0, 6, 0, 6)
barBack.Size = UDim2.new(1, -12, 0, 22)
barBack.BackgroundColor3 = Ui.INK
barBack.BorderSizePixel = 0
barBack.Parent = body
local barFill = Instance.new("Frame")
barFill.Size = UDim2.fromScale(1, 1)
barFill.BackgroundColor3 = Color3.fromRGB(84, 150, 72)
barFill.BorderSizePixel = 0
barFill.Parent = barBack
local barText = Instance.new("TextLabel")
barText.Size = UDim2.fromScale(1, 1)
barText.BackgroundTransparency = 1
barText.TextColor3 = Color3.new(1, 1, 1)
barText.Font = Enum.Font.BuilderSansBold
barText.TextSize = 19
barText.Parent = barBack
-- Slot i is the hero's ability i (Heroes.luau), on key i. A slot past the hero's kit does nothing. The sixth is anyone's, in a Revelation only: the transport.
local TRANSPORT = { kind = "transport", name = "Call in transport", cooldown = require(ReplicatedStorage.Shared.Transport).COOLDOWN }
local transportRemote = ReplicatedStorage:WaitForChild("Transport") :: RemoteEvent
local function abilityAt(i: number): any
	if i == 6 then
		return if player:GetAttribute("Mode") == "Revelation" then TRANSPORT else nil
	end
	return Heroes.active(player).abilities[i]
end
-- Its background is the ability's type color (AbilityText); an empty slot is grey.
local EMPTY_SLOT = Ui.DARK
local slots = {}
for i = 1, 6 do
	local s = Instance.new("TextButton")
	s.Text = ""
	s.AutoButtonColor = true
	s.Position = UDim2.new(0, 6 + (i - 1) * (SLOT + GAP), 0, 34)
	s.Size = UDim2.new(0, SLOT, 0, SLOT)
	s.BackgroundColor3 = EMPTY_SLOT
	s.BorderSizePixel = 0
	local rim = Instance.new("UIStroke")
	rim.Color = Ui.INK
	rim.Thickness = 1
	rim.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	rim.Parent = s
	local shade = Instance.new("TextLabel") -- cooldown: dark cover shrinking from the top, seconds left on it
	shade.Name = "Shade"
	shade.ZIndex = 2 -- over the icon
	shade.AnchorPoint = Vector2.new(0, 1)
	shade.Position = UDim2.fromScale(0, 1)
	shade.Size = UDim2.fromScale(1, 0)
	shade.BackgroundColor3 = Color3.new(0, 0, 0)
	shade.BackgroundTransparency = 0.35
	shade.BorderSizePixel = 0
	shade.Text = ""
	shade.TextColor3 = Color3.new(1, 1, 1)
	shade.Font = Enum.Font.BuilderSansBold
	shade.TextSize = 16
	shade.Parent = s
	s.Parent = body
	slots[i] = s
end
local function fit() -- as wide as the slots there are
	local n = if player:GetAttribute("Mode") == "Revelation" then 6 else 5
	slots[6].Visible = n == 6
	hud.Size = UDim2.new(0, n * SLOT + (n - 1) * GAP + 12, 0, TAB + BODY)
end
player:GetAttributeChangedSignal("Mode"):Connect(fit)
fit()
gui.Parent = player:WaitForChild("PlayerGui")

-- Onslaught's upgrade panel: open between Onslaught waves, one button per Config.War.upgrades entry, paid from the
-- defenders' shared supplies. The server checks the phase and the cost.
local upgradeRemote = ReplicatedStorage:WaitForChild("Upgrade") :: RemoteEvent
local upgradePanel = Ui.plate(gui, UDim2.fromOffset(320, 0), UDim2.fromOffset(12, 96), false)
upgradePanel.AutomaticSize = Enum.AutomaticSize.Y
upgradePanel.Visible = false
local upgradePad = Instance.new("UIPadding")
upgradePad.PaddingLeft, upgradePad.PaddingRight = UDim.new(0, 14), UDim.new(0, 14)
upgradePad.PaddingTop, upgradePad.PaddingBottom = UDim.new(0, 14), UDim.new(0, 14)
upgradePad.Parent = upgradePanel
local listLayout = Instance.new("UIListLayout")
listLayout.Padding = UDim.new(0, 4)
listLayout.SortOrder = Enum.SortOrder.LayoutOrder
listLayout.Parent = upgradePanel
local suppliesLabel = Ui.text(upgradePanel, "", UDim2.new(1, 0, 0, 26), UDim2.new(), Ui.YELLOW)
suppliesLabel.TextXAlignment = Enum.TextXAlignment.Center
for i, u in require(ReplicatedStorage.Shared.Config).War.upgrades do
	Ui.button(upgradePanel, string.format("%s  (%d)", u.label, u.cost), UDim2.new(1, 0, 0, 38), UDim2.new(), Ui.WHITE, function()
		upgradeRemote:FireServer(u.id)
	end).LayoutOrder = i
end
local function updateUpgrades()
	local mode = player:GetAttribute("Mode")
	upgradePanel.Visible = ReplicatedStorage:GetAttribute("UpgradeOpen") == true and mode ~= nil and mode ~= "ProvingGrounds" and mode ~= "Revelation"
	suppliesLabel.Text = string.format("SUPPLIES: %d", ReplicatedStorage:GetAttribute("Supplies") or 0)
end
ReplicatedStorage:GetAttributeChangedSignal("UpgradeOpen"):Connect(updateUpgrades)
ReplicatedStorage:GetAttributeChangedSignal("Supplies"):Connect(updateUpgrades)
player:GetAttributeChangedSignal("Mode"):Connect(updateUpgrades)
updateUpgrades()

local ACTIONS = { "Sprint", "Strike", "Ability", "Ability2", "Ability3", "Ability4", "Ability5", "Ability6", "Execute", "Rally", "Follow", "Flag" }

-- Strike feedback, heard at once on this client: a swish. The swing and its trail are BugAnim's.
local function swingFx()
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	Soundscape.play("melee", root.Position, true)
	local voice = Heroes.active(player).voice
	if voice and voice.attack then
		local v = Instance.new("Sound")
		v.SoundId = voice.attack[math.random(#voice.attack)]
		v.Parent = root
		v:Play()
		Debris:AddItem(v, 3)
	end
end

-- A ranged hero's shot, heard at once on this client. Others hear it from BugAnim.
local function shotFx(gun)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not root or player:GetAttribute("Ammo") == "RELOADING" or player:GetAttribute("Settled") == false then
		return -- the server won't fire it
	end
	Soundscape.play(gun.sound or "rifle", root.Position, true)
end

-- Armor clang when your hero takes a hit.
local CLANGS = { "rbxassetid://106040911127859", "rbxassetid://83405905801422" } -- enemy_armor_ant_armor_hit1, 2
local lastClang = 0
local function watchHits(char: Model)
	local hum = char:WaitForChild("Humanoid") :: Humanoid
	local root = char:WaitForChild("HumanoidRootPart")
	local hp = hum.Health
	local function showHealth()
		barFill.Size = UDim2.fromScale(math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1), 1)
		barText.Text = if hum:GetAttribute("Downed") then "DOWN" else string.format("%d / %d", math.ceil(hum.Health), hum.MaxHealth)
	end
	showHealth()
	hum.HealthChanged:Connect(showHealth)
	hum:GetAttributeChangedSignal("Downed"):Connect(showHealth)
	hum:GetPropertyChangedSignal("MaxHealth"):Connect(showHealth)
	hum.HealthChanged:Connect(function(new)
		local hit = new < hp
		hp = new
		if hit and os.clock() - lastClang > 0.15 then -- a swarm landing hits together clangs once, not ten times
			lastClang = os.clock()
			local s = Instance.new("Sound")
			s.SoundId, s.Volume = CLANGS[math.random(#CLANGS)], 0.5
			s.Parent = root
			s:Play()
			Debris:AddItem(s, 2)
		end
	end)
end
player.CharacterAdded:Connect(watchHits)
if player.Character then
	task.spawn(watchHits, player.Character)
end

-- Ability: the server owns the real cooldown; this copy only drives the HUD and skips pointless requests.
local readyAt: { [number]: number } = {} -- by slot
local waitOf: { [number]: number } = {} -- by slot: how long the cooldown running is
local STRIKE_COOLDOWN = require(ReplicatedStorage.Shared.Config).Hero.cooldown
-- Seconds between strikes or shots, with the hero's upgrades, as the server has it (Main.server).
local function strikeEvery(): number
	local hero = Heroes.mine(player)
	return if hero.gun then hero.gun.rate else STRIKE_COOLDOWN / (hero.haste or 1)
end
-- Where a gun points: the first enemy, wall or ground under the cursor, or out to the sky if nothing's there.
-- Mouse locked: under the raised reticle (Heroes.GUN_AIM_Y). Locked on to an enemy (LockOn): ahead of it, by as long as
-- a shot doing `speed` takes to get there (none: no time at all).
local AIM_REACH = 500 -- studs, past any gun's range
local aimRays = RaycastParams.new()
-- The ray under the cursor, from beside your hero, and which way it goes.
local function aimRay(root: BasePart): (Vector3, Vector3)
	local cam = workspace.CurrentCamera
	local at = if UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter
		then cam.ViewportSize * Vector2.new(0.5, Heroes.GUN_AIM_Y)
		else UserInputService:GetMouseLocation()
	local ray = cam:ViewportPointToRay(at.X, at.Y)
	local way = ray.Direction
	return ray.Origin + way * math.max(0, (root.Position - ray.Origin):Dot(way)), way -- not at what's between the camera and your hero
end
local function gunAim(root: BasePart, speed: number?): Vector3
	local ahead = LockOn.lead(root.Position + Vector3.yAxis, speed or math.huge)
	if ahead then
		return ahead
	end
	local from, way = aimRay(root)
	aimRays.FilterDescendantsInstances = { root } -- all a ray can hit of the hero, and cheaper to set than its whole model
	local hit = workspace:Raycast(from, way * AIM_REACH, aimRays)
	local reach = if hit then ((Surfaces.pileOn(from, hit.Position) or hit.Position) - from).Magnitude else AIM_REACH
	return from + way * (require(script.Parent.BugView).pointed(from, way, reach) or reach)
end
-- Your own gun follows the cursor between shots too (BugAnim tilts it by OwnAim). Not by Aim: the server
-- sets that as you fire, for everyone else, from where you were a moment ago, which jerked your gun about in flight.
task.spawn(function()
	while true do
		task.wait(0.05)
		local gun = player:GetAttribute("Mode") and not player:GetAttribute("Strategic") and Heroes.active(player).gun
		local char = gun and player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local model = char and char:FindFirstChild("HeroBody")
		local body = model and model:FindFirstChild("Body")
		if root and body then
			local d = gunAim(root, gun.shellSpeed) - root.Position - Vector3.yAxis -- from where shots leave (Abilities.shoot)
			body:SetAttribute("OwnAim", if gun.lob or d.Magnitude < 0.5 then 0 else math.asin(math.clamp(d.Unit.Y, -1, 1)))
		end
	end
end)
local spent: { number } = {} -- when each of an ability's `shots` (Webshooters) still recharging went, oldest first; the server keeps its own
local function shotsLeft(a): number
	while spent[1] and os.clock() >= spent[1] + a.recharge do
		table.remove(spent, 1)
	end
	return a.shots - #spent
end
local lastSwing = 0
-- Seconds until his melee works again after a parry (server/Defense.luau).
local function disarmed(): number
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	return (hum and hum:GetAttribute("NoMelee") or 0) - workspace:GetServerTimeNow()
end
local strikeQueued = false
local function useAbility(i: number, level: number?)
	if player:GetAttribute("Executing") or player:GetAttribute("DrillCamera") or player:GetAttribute("Mode")=="Tutorial" and (player:GetAttribute("DrillStage")~="duel" or player:GetAttribute("DrillHits")~=3) then return end
	local a = abilityAt(i)
	if a == TRANSPORT then -- (the server says when it's ready: TransportReady)
		if not player:GetAttribute("Arriving") and not player:GetAttribute("Strategic") then
			transportRemote:FireServer("call")
		end
		return
	end
	if player:GetAttribute("Arriving") or not a or os.clock() < (readyAt[i] or 0) or (Heroes.GUN_ONLY[a.kind] and not Heroes.active(player).gun) or (Heroes.melee(Heroes.active(player), a) and disarmed() > 0) then
		return
	end
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if level and (not hum or hum.Health <= 0 or hum:GetAttribute("Flying")) then
		return -- the server won't: dead, or in mid leap
	end
	if a.recharge then
		if shotsLeft(a) <= 0 then
			return
		end
		table.insert(spent, os.clock())
	end
	waitOf[i] = if level then a.levels[level].cooldown else a.cooldown
	readyAt[i] = os.clock() + waitOf[i]
	local shot = root and (a.kind == "web" or a.kind == "grapple" or a.kind == "power" and Heroes.active(player).gun ~= nil) -- a web, or Overpower with a gun out
	abilityRemote:FireServer(i, if shot then gunAim(root, if a.kind == "power" then Heroes.active(player).gun.shellSpeed else nil) else mouse.Hit.Position, level) -- where it points: Firebomb, Burning Wall, Ant Hole
end
-- A charged ability (a.levels: Kingswrath) builds up while its key or slot is held and goes when it's let go.
local charging: { i: number, a: any, at: number }? = nil
local function press(i: number)
	local a = abilityAt(i)
	if not (a and a.levels) then
		useAbility(i)
	elseif os.clock() >= (readyAt[i] or 0) and not player:GetAttribute("Arriving") then
		charging = { i = i, a = a, at = os.clock() }
	end
end
local function release(i: number)
	local c = charging
	if c and c.i == i then
		charging = nil
		if Heroes.active(player).abilities[i] == c.a then
			useAbility(i, Heroes.chargeLevel(c.a, os.clock() - c.at))
		end
	end
end
player.CharacterAdded:Connect(function()
	charging = nil
end)
local shown: { [number]: any } = {} -- by slot: the ability its icon is for
task.spawn(function()
	while true do
		task.wait(0.1)
		if hud.Visible then
			local hero = Heroes.active(player)
			local name = string.upper(hero.name .. "  \\  " .. hero.title)
			if hero.gun then -- ranged heroes: what's in the clip (the server keeps the count)
				name ..= "   " .. (player:GetAttribute("Ammo") or string.format("%d/%d", Heroes.mine(player).gun.clip, Heroes.mine(player).gun.clip))
			end
			tab.Text = name -- set once: each change lays the text out again
			for i, s in slots do
				local a = abilityAt(i)
				if a == TRANSPORT then
					readyAt[i] = os.clock() + (player:GetAttribute("TransportReady") or 0) - workspace:GetServerTimeNow()
				end
				if a ~= shown[i] then
					shown[i] = a
					if a then
						Ui.abilityIcon(s, (AbilityText.ability(a)))
					else
						s.BackgroundColor3 = EMPTY_SLOT
						local old = s:FindFirstChild("Icon")
						if old then
							old:Destroy()
						end
					end
				end
				local left = if a then (readyAt[i] or 0) - os.clock() else 0
				local shots = if a and a.recharge then shotsLeft(a) else nil
				local wait = if a then waitOf[i] or a.cooldown else 1
				if shots == 0 then
					left, wait = spent[1] + a.recharge - os.clock(), a.recharge
				end
				local shade = s.Shade :: TextLabel
				shade.Size = UDim2.fromScale(1, if a then math.clamp(left / wait, 0, 1) else 0)
				shade.Text = if charging and charging.i == i then string.rep("I", Heroes.chargeLevel(charging.a, os.clock() - charging.at))
					elseif shots and shots > 0 then tostring(shots)
					elseif left > 0 then string.format("%.1f", left)
					else ""
			end
		end
	end
end)
for i, s in slots do
	local function charged(input: InputObject): boolean
		local a = abilityAt(i)
		return a ~= nil and a.levels ~= nil and (input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1)
	end
	s.InputBegan:Connect(function(input)
		if charged(input) then
			press(i)
		end
	end)
	s.InputEnded:Connect(function(input)
		if charged(input) then
			release(i)
		end
	end)
	s.Activated:Connect(function()
		local a = abilityAt(i)
		if not (a and a.levels) then -- (a charged one went when it was let go)
			useAbility(i)
		end

	end)
end
local function showHud()
	local mode = player:GetAttribute("Mode")
	hud.Visible = mode ~= nil and (mode~="Tutorial" or player:GetAttribute("DrillStage")=="duel" and not player:GetAttribute("DrillCamera")) and not player:GetAttribute("Strategic") and not player:GetAttribute("Talking") -- the general's dialogue box is there (DialogueBox)
end
player:GetAttributeChangedSignal("Talking"):Connect(showHud)
player:GetAttributeChangedSignal("Strategic"):Connect(showHud)
local held: { [string]: boolean } = {} -- actions whose key or button is down right now
-- Strategic View turns the camera with Q and E; R does nothing there (no reloading).
local STRATEGIC_KEYS = { [Enum.KeyCode.Q] = true, [Enum.KeyCode.E] = true, [Enum.KeyCode.R] = true }
local function bind(name: string, fn: () -> (), ...: Enum.KeyCode | Enum.UserInputType)
	ContextActionService:BindAction(name, function(_, state, input)
		if player:GetAttribute("Strategic") and STRATEGIC_KEYS[input.KeyCode] then
			return Enum.ContextActionResult.Pass
		end
		held[name] = state == Enum.UserInputState.Begin
		if state == Enum.UserInputState.Begin then
			fn()
		end
		return Enum.ContextActionResult.Pass -- don't swallow clicks from the camera / UI
	end, true, ...)
	ContextActionService:SetTitle(name, name)
end

local function strikeNow()
	if player:GetAttribute("MapOpen") and UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then
		return -- a click on the battle map; F still strikes
	end
	if player:GetAttribute("Executing") or player:GetAttribute("DrillCamera") or player:GetAttribute("Strategic") or player:GetAttribute("Arriving") or player:GetAttribute("Radial") then
		return -- clicks select units in Strategic View; you can't act yet while you arrive
	end
	local hero = Heroes.active(player)
	local gun = Heroes.mine(player).gun
	local cooldownLeft = math.max(strikeEvery() - (os.clock() - lastSwing), if gun then 0 else disarmed())
	if cooldownLeft > 0 then
		-- Matches the server's cooldown, so the swing you see is a swing that lands. A melee hero keeps
		-- one strike clicked mid-swing and throws it when the cooldown ends, the next swing starting from where
		-- the last one is (BugAnim). The 0.05 s margin keeps it clear of the server's own cooldown check.
		if not gun and not strikeQueued then
			strikeQueued = true
			task.delay(cooldownLeft + 0.05, function()
				strikeQueued = false
				if Heroes.active(player) == hero and os.clock() - lastSwing >= strikeEvery() and not player:GetAttribute("Strategic") and not player:GetAttribute("Executing") then
					lastSwing = os.clock()
					strike:FireServer()
					swingFx()
				end
			end)
		end
		return
	end
	-- A gun's shots keep its rate whatever the frame rate: timed from when the last was due (as Main.server).
	lastSwing = if gun then math.max(lastSwing + strikeEvery(), os.clock() - 0.03) else os.clock()
	if gun then
		shotFx(gun)
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		strike:FireServer(if root then gunAim(root, gun.shellSpeed) else nil)
	else
		strike:FireServer()
		swingFx()
	end
end

-- Holding the strike down keeps attacking, a swing or shot each time the cooldown allows.
task.spawn(function()
	while true do
		task.wait()
		if held.Strike and not strikeQueued then
			if os.clock() - lastSwing >= strikeEvery() + (if Heroes.mine(player).gun then 0 else 0.05) then -- as the queued strike: clear of the server check (which allows a gun some slack)
				strikeNow()
			end
		end
	end
end)

local function starterAction(action)
	if player:GetAttribute("Mode")=="Tutorial" and player:GetAttribute("DrillStage")~="duel" then
		ReplicatedStorage.Drill:FireServer(action)
	elseif Heroes.canSwitch(Heroes.active(player)) then
		controls:FireServer(action)
	else return false end
	return true
end
-- Where the mouse points: on the map itself, past any bug or hero in the way, and which way that faces.
local function pointed(): (Vector3, Vector3?)
	local map = RaycastParams.new()
	map.FilterType = Enum.RaycastFilterType.Include
	map.FilterDescendantsInstances = { workspace:FindFirstChild("Map") or workspace.Terrain, workspace:FindFirstChild("MegaMap") or workspace.Terrain, workspace.Terrain }
	local ray = mouse.UnitRay
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 5000, map)
	if hit and hit.Instance.Transparency < 1 then
		local pile, slope = Surfaces.pileOn(ray.Origin, hit.Position)
		return pile or hit.Position, slope or hit.Normal
	end
	return mouse.Hit.Position, nil -- an unseen part (the map's edge, a road's guide), or none: the ground there
end
local function rally()
	order:FireServer("rally", pointed())
end
-- G: a tap plants your creep flag where you pointed; held, a menu round the pointer.
local HOLD = 0.25 -- seconds
local flagPress: any = nil -- while it's down: where it pointed
local function flagKey(state: Enum.UserInputState)
	if state == Enum.UserInputState.Begin then
		if player:GetAttribute("Strategic") or player:GetAttribute("Arriving") or player:GetAttribute("Mode") == "Tutorial" then
			return
		end
		local press = { at = table.pack(pointed()) }
		flagPress = press
		task.delay(HOLD, function()
			if flagPress ~= press or player:GetAttribute("Strategic") or player:GetAttribute("Arriving") then
				return
			end
			flagPress = nil
			local options = {
				{ "PLANT FLAG", function() order:FireServer("rally", press.at[1], press.at[2]) end },
				{ "FOLLOW ME", function() order:FireServer("follow") end },
			}
			if player:GetAttribute("Revelation") then
				table.insert(options, { "TAKE COMMAND OF BLOCK", function() order:FireServer("block") end })
			end
			Radial.open(options)
		end)
	elseif state == Enum.UserInputState.End and flagPress then
		order:FireServer("rally", flagPress.at[1], flagPress.at[2])
		flagPress = nil
	else
		flagPress = nil
		Radial.release(state == Enum.UserInputState.End)
	end
end
-- Sprint: hold Ctrl, or double-tap W, which lasts until you stand still.
local TAP = 0.3 -- seconds between the two taps of W
local sprinting = false
local lastW = -math.huge
local function sprint(on: boolean)
	if sprinting == on then return end
	sprinting = on
	controls:FireServer("sprint", on)
	if not on then return end
	task.spawn(function()
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local moved = os.clock()
		while sprinting and hum and player.Character == char and os.clock() - moved < 0.2 do -- 0.2: turning about stops you for a moment
			if hum.MoveDirection.Magnitude > 0.1 or UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then moved = os.clock() end
			task.wait()
		end
		sprint(false)
	end)
end
UserInputService.InputBegan:Connect(function(input,processed)
	if UserInputService:GetFocusedTextBox() or player:GetAttribute("DrillCamera") or not player:GetAttribute("Mode") or player:GetAttribute("Strategic") then return end
	if input.KeyCode==Enum.KeyCode.W then
		if os.clock()-lastW<TAP then sprint(true) end
		lastW=os.clock()
	elseif input.KeyCode==Enum.KeyCode.LeftControl and not player:GetAttribute("Arriving") then sprint(true) end -- (the arrival sets your pace itself)
	if processed or player:GetAttribute("Mode")=="Tutorial" then return end
	if input.UserInputType==Enum.UserInputType.MouseButton3 and UserInputService.MouseBehavior==Enum.MouseBehavior.LockCenter then -- (with the cursor free, a map has the button)
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root then
			local from, way = aimRay(root)
			LockOn.toggle(from, way, root)
		end
	end
	if input.KeyCode==Enum.KeyCode.Q and UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then order:FireServer("follow") end
end)
UserInputService.InputEnded:Connect(function(input)
	if input.KeyCode==Enum.KeyCode.LeftControl then sprint(false) end
end)
player:GetAttributeChangedSignal("DrillStage"):Connect(showHud)
local function bindAll()
	bind("Strike", strikeNow, Enum.UserInputType.MouseButton1, Enum.KeyCode.F, Enum.KeyCode.ButtonR2)

	bind("Ability", function()
		if not UserInputService:IsKeyDown(Enum.KeyCode.One) and Execution.try() then return end -- gamepad X and the touch button finish a staggered enemy beside you first; 1 is always the ability
		useAbility(1)
	end, Enum.KeyCode.One, Enum.KeyCode.ButtonX)
	ContextActionService:BindAction("Execute", function(_, state)
		if state == Enum.UserInputState.Begin then
			Execution.try()
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.KeyCode.E)
	ContextActionService:SetTitle("Ability", Heroes.active(player).ability.name)
	-- No touch buttons for these: on mobile the slots themselves are the buttons.
	for i, keys in { { Enum.KeyCode.Two, Enum.KeyCode.ButtonB }, { Enum.KeyCode.Three, Enum.KeyCode.ButtonL1 }, { Enum.KeyCode.Four, Enum.KeyCode.ButtonR1 }, { Enum.KeyCode.Five, Enum.KeyCode.DPadUp }, { Enum.KeyCode.Six, Enum.KeyCode.DPadDown } } do
		ContextActionService:BindAction("Ability" .. i + 1, function(_, state)
			if state == Enum.UserInputState.Begin then
				press(i + 1)
			elseif state == Enum.UserInputState.End then
				release(i + 1)
			elseif charging and charging.i == i + 1 then
				charging = nil -- unbound while held: you left the battle
			end
			return Enum.ContextActionResult.Pass
		end, false, table.unpack(keys))
	end

	-- shortcut: rallies where the mouse points (on touch: the last tap, on gamepad: screen centre); add a proper tap-to-place mode for mobile.
	bind("Rally", function()
		if starterAction("reload") then return end
		rally()
	end, Enum.KeyCode.R, Enum.KeyCode.ButtonL2)

	ContextActionService:BindAction("Flag", function(_, state)
		flagKey(state)
		return Enum.ContextActionResult.Pass
	end, player:GetAttribute("Mode") == "Revelation", Enum.KeyCode.G, Enum.KeyCode.DPadRight) -- (a touch button where the menu has something the others don't)
	ContextActionService:SetTitle("Flag", "Orders")

	bind("Follow", function()
		if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or starterAction("switch") then return end
		order:FireServer("follow")
	end, Enum.KeyCode.Q, Enum.KeyCode.ButtonY)
	if player:GetAttribute("Mode")=="Tutorial" or Heroes.canSwitch(Heroes.active(player)) then
		ContextActionService:SetTitle("Rally","Reload")
		ContextActionService:SetTitle("Follow","Switch")
	end
	ContextActionService:BindAction("Sprint",function(_,state)
		controls:FireServer("sprint",state==Enum.UserInputState.Begin)
		return Enum.ContextActionResult.Pass
	end,true,Enum.KeyCode.ButtonL3)
	ContextActionService:SetTitle("Sprint","Sprint")
end

-- Controls are bound only while playing a mode, not while the main menu is up.
local function onMode()
	local mode = player:GetAttribute("Mode")
	if mode and not player:GetAttribute("DrillCamera") then
		bindAll()
	else
		charging=nil
		strikeQueued=false
		lastSwing=-math.huge
		for _, name in ACTIONS do
			ContextActionService:UnbindAction(name)
			held[name] = nil -- a release while unbound never arrives
		end
	end
	showHud()
	table.clear(readyAt)
end
player:GetAttributeChangedSignal("Mode"):Connect(onMode)
player:GetAttributeChangedSignal("DrillCamera"):Connect(function()
	if player:GetAttribute("Mode")=="Tutorial" then onMode() end
end)
onMode()

require(script.Parent.DefenseHud)(hud)
