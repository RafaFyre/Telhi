-- Input (strike, ability, rally, follow), strike feedback, the HUD, and the Tutorial's step-by-step hints. Mobile gets an on-screen button per action.
local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
local UserInputService = game:GetService("UserInputService")

local Heroes = require(ReplicatedStorage.Shared.Heroes)
local AbilityText = require(ReplicatedStorage.Shared.AbilityText)
local Ui = require(script.Parent.Ui)

local player = Players.LocalPlayer
local abilityRemote = ReplicatedStorage:WaitForChild("Ability") :: RemoteEvent
local strike = ReplicatedStorage:WaitForChild("Strike") :: RemoteEvent
local order = ReplicatedStorage:WaitForChild("Order") :: RemoteEvent
local tutorialDone = ReplicatedStorage:WaitForChild("TutorialDone") :: RemoteEvent
local mouse = player:GetMouse()

-- HUD
local gui = Instance.new("ScreenGui")
gui.Name = "TelhiHud"
gui.ResetOnSpawn = false
local function banner(y: number, color: Color3): TextLabel
	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, 0, 0, 40)
	label.Position = UDim2.new(0, 0, 0, y)
	label.BackgroundTransparency = 0.4
	label.BackgroundColor3 = Color3.new(0, 0, 0)
	label.TextColor3 = color
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.Parent = gui
	return label
end
local hint = banner(44, Color3.fromRGB(250, 210, 50))
hint.Visible = false
-- Battle panel, bottom centre: name tab, health bar, five ability slots. Hidden in Strategic View.
local DARK = Color3.fromRGB(28, 28, 28)
local SLOT, GAP, TAB, BODY = 39, 13, 20, 79 -- the mockup's proportions at 1.5x
local hud = Instance.new("Frame")
hud.AnchorPoint = Vector2.new(0.5, 1)
hud.Position = UDim2.new(0.5, 0, 1, -8)
hud.Size = UDim2.new(0, 5 * SLOT + 4 * GAP + 12, 0, TAB + BODY)
hud.BackgroundTransparency = 1
hud.Visible = false
hud.Parent = gui
local tab = Instance.new("TextLabel")
tab.Size = UDim2.new(0.86, -TAB, 0, TAB)
tab.BackgroundColor3 = DARK
tab.BorderSizePixel = 0
tab.TextColor3 = Color3.new(1, 1, 1)
tab.Font = Enum.Font.SourceSans
tab.TextSize = 19
local slant = Instance.new("Frame") -- the tab's angled right end: a square cut on the diagonal by a hard-edged gradient
slant.Position = UDim2.fromScale(1, 0)
slant.Size = UDim2.new(0, TAB, 1, 0)
slant.BackgroundColor3 = DARK
slant.BorderSizePixel = 0
local cut = Instance.new("UIGradient")
cut.Rotation = -45
cut.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(0.501, 1), NumberSequenceKeypoint.new(1, 1) })
cut.Parent = slant
slant.Parent = tab
tab.TextXAlignment = Enum.TextXAlignment.Left
local tabPad = Instance.new("UIPadding")
tabPad.PaddingLeft = UDim.new(0, 8)
tabPad.Parent = tab
tab.Parent = hud
local body = Instance.new("Frame")
body.Position = UDim2.new(0, 0, 0, TAB)
body.Size = UDim2.new(1, 0, 0, BODY)
body.BackgroundColor3 = DARK
body.BorderSizePixel = 0
local edge = Instance.new("UIStroke")
edge.Color = Color3.fromRGB(75, 75, 75)
edge.Thickness = 1
edge.Parent = body
body.Parent = hud
local barBack = Instance.new("Frame")
barBack.Position = UDim2.new(0, 6, 0, 6)
barBack.Size = UDim2.new(1, -12, 0, 22)
barBack.BackgroundColor3 = Color3.fromRGB(60, 20, 20)
barBack.BorderSizePixel = 0
barBack.Parent = body
local barFill = Instance.new("Frame")
barFill.Size = UDim2.fromScale(1, 1)
barFill.BackgroundColor3 = Color3.fromRGB(40, 200, 90)
barFill.BorderSizePixel = 0
barFill.Parent = barBack
local barText = Instance.new("TextLabel")
barText.Size = UDim2.fromScale(1, 1)
barText.BackgroundTransparency = 1
barText.TextColor3 = Color3.new(1, 1, 1)
barText.Font = Enum.Font.SourceSans
barText.TextSize = 19
barText.Parent = barBack
-- Slot i is the hero's ability i (Heroes.luau): 1 on E or 1, 2-4 on 2-4. A slot past the hero's kit does nothing.
-- Its background is the ability's type color (AbilityText); an empty slot is grey.
local EMPTY_SLOT = Color3.fromRGB(80, 80, 80)
local slots = {}
for i = 1, 5 do
	local s = Instance.new("TextButton")
	s.Text = ""
	s.AutoButtonColor = true
	s.Position = UDim2.new(0, 6 + (i - 1) * (SLOT + GAP), 0, 34)
	s.Size = UDim2.new(0, SLOT, 0, SLOT)
	s.BackgroundColor3 = EMPTY_SLOT
	s.BorderSizePixel = 0
	local rim = Instance.new("UIStroke")
	rim.Color = Color3.fromRGB(80, 80, 80)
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
	shade.Font = Enum.Font.GothamBold
	shade.TextSize = 16
	shade.Parent = s
	s.Parent = body
	slots[i] = s
end
gui.Parent = player:WaitForChild("PlayerGui")

-- Onslaught's upgrade panel: open between Onslaught waves, one button per Config.War.upgrades entry, paid from the
-- defenders' shared supplies. The server checks the phase and the cost.
local upgradeRemote = ReplicatedStorage:WaitForChild("Upgrade") :: RemoteEvent
local upgradePanel = Instance.new("Frame")
upgradePanel.Size = UDim2.new(0, 300, 0, 0)
upgradePanel.AutomaticSize = Enum.AutomaticSize.Y
upgradePanel.Position = UDim2.new(0, 12, 0, 96)
upgradePanel.BackgroundTransparency = 0.4
upgradePanel.BackgroundColor3 = Color3.new(0, 0, 0)
upgradePanel.Visible = false
local listLayout = Instance.new("UIListLayout")
listLayout.Padding = UDim.new(0, 4)
listLayout.SortOrder = Enum.SortOrder.LayoutOrder
listLayout.Parent = upgradePanel
local suppliesLabel = Instance.new("TextLabel")
suppliesLabel.Size = UDim2.new(1, 0, 0, 30)
suppliesLabel.BackgroundTransparency = 1
suppliesLabel.TextColor3 = Color3.fromRGB(250, 210, 50)
suppliesLabel.Font = Enum.Font.GothamBold
suppliesLabel.TextScaled = true
suppliesLabel.Parent = upgradePanel
for i, u in require(ReplicatedStorage.Shared.Config).War.upgrades do
	local b = Instance.new("TextButton")
	b.LayoutOrder = i
	b.Size = UDim2.new(1, 0, 0, 34)
	b.BackgroundColor3 = Color3.fromRGB(60, 90, 160)
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Font = Enum.Font.GothamBold
	b.TextScaled = true
	b.Text = string.format("%s  (%d)", u.label, u.cost)
	b.Activated:Connect(function()
		upgradeRemote:FireServer(u.id)
	end)
	b.Parent = upgradePanel
end
upgradePanel.Parent = gui
local function updateUpgrades()
	local mode = player:GetAttribute("Mode")
	upgradePanel.Visible = ReplicatedStorage:GetAttribute("UpgradeOpen") == true and mode ~= nil and mode ~= "ProvingGrounds"
	suppliesLabel.Text = string.format("Supplies: %d", ReplicatedStorage:GetAttribute("Supplies") or 0)
end
ReplicatedStorage:GetAttributeChangedSignal("UpgradeOpen"):Connect(updateUpgrades)
ReplicatedStorage:GetAttributeChangedSignal("Supplies"):Connect(updateUpgrades)
player:GetAttributeChangedSignal("Mode"):Connect(updateUpgrades)
updateUpgrades()

-- Tutorial: one hint per action, each cleared by doing it.
local steps = {
	{ action = "Strike", text = "Click, press F or tap Strike to hit the bugs in front of you" },
	{ action = "Rally", text = "Point at a spot and press R (or tap Rally) to send your creeps there" },
	{ action = "Follow", text = "Press Q (or tap Follow) to call your creeps back" },
	{ action = "Ability", text = "Press E (or tap your ability) to use your hero's special move" },
}
local step = 0

local function advance(action: string)
	if step == 0 or steps[step].action ~= action then
		return
	end
	step += 1
	if step > #steps then
		step = 0
		tutorialDone:FireServer()
		hint.Text = "Tutorial complete! Onslaught and Quick Match are unlocked. Hold the stash!"
		task.delay(5, function()
			hint.Visible = false
		end)
	else
		hint.Text = steps[step].text
	end
end

local ACTIONS = { "Strike", "Ability", "Ability2", "Ability3", "Ability4", "Ability5", "Rally", "Follow" }

-- The old ghost-sword arc: a neon sweep in front of the hero.
local function ghostArc(root: BasePart)
	local arc = Instance.new("Part")
	arc.Anchored = true
	arc.CanCollide = false
	arc.CanQuery = false
	arc.CanTouch = false
	arc.CastShadow = false
	arc.Material = Enum.Material.Neon
	arc.Color = Color3.fromRGB(255, 245, 200)
	arc.Transparency = 0.3
	arc.Size = Vector3.new(7, 0.15, 0.6)
	local offset = CFrame.new(0, -1, -4.5)
	arc.CFrame = root.CFrame * CFrame.Angles(0, 1, 0) * offset
	arc.Parent = workspace
	TweenService:Create(arc, TweenInfo.new(0.14), { CFrame = root.CFrame * CFrame.Angles(0, -1, 0) * offset, Transparency = 1 }):Play()
	Debris:AddItem(arc, 0.2)
end

-- Strike feedback, shown at once on this client: a sweeping arc in front of the hero and a swish. A keyframed
-- hero (Kett) or a mace (Mereum) gets no arc: its weapon is the real thing, swung by BugAnim.
local function swingFx()
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	if not Heroes.active(player).poses and not Heroes.active(player).mace then
		ghostArc(root)
	end

	local sound = Instance.new("Sound")
	sound.SoundId = Heroes.SWING_SOUNDS[math.random(#Heroes.SWING_SOUNDS)]
	sound.Volume = 0.5
	sound.Parent = root
	sound:Play()
	Debris:AddItem(sound, 1)
	local voice = Heroes.active(player).voice
	if voice and voice.attack then
		local v = Instance.new("Sound")
		v.SoundId = voice.attack[math.random(#voice.attack)]
		v.Parent = root
		v:Play()
		Debris:AddItem(v, 3)
	end
end

-- A ranged hero's shot, heard at once on this client (the mortar's deeper). Only you hear your own shots.
local SHOT = "rbxassetid://120199496780539" -- hero_fly_rifle
local function shotFx(gun)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not root or player:GetAttribute("Ammo") == "RELOADING" or player:GetAttribute("Settled") == false then
		return -- the server won't fire it
	end
	local sound = Instance.new("Sound")
	sound.SoundId, sound.Volume = SHOT, 0.5
	sound.PlaybackSpeed = if gun.lob then 0.55 else 1
	sound.Parent = root
	sound:Play()
	Debris:AddItem(sound, 2)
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
		barText.Text = string.format("%d / %d", math.ceil(hum.Health), hum.MaxHealth)
	end
	showHealth()
	hum.HealthChanged:Connect(showHealth)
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
local lastSwing = 0
local strikeQueued = false
local function useAbility(i: number, level: number?)
	local a = Heroes.active(player).abilities[i]
	if player:GetAttribute("Arriving") or not a or os.clock() < (readyAt[i] or 0) then
		return
	end
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if level and (not hum or hum.Health <= 0 or hum:GetAttribute("Flying")) then
		return -- the server won't: dead, or in mid leap
	end
	waitOf[i] = if level then a.levels[level].cooldown else a.cooldown
	readyAt[i] = os.clock() + waitOf[i]
	abilityRemote:FireServer(i, mouse.Hit.Position, level) -- where it points: Firebomb, Burning Wall, Ant Hole
end
-- A charged ability (a.levels: Kingswrath) builds up while its key or slot is held and goes when it's let go.
local charging: { i: number, a: any, at: number }? = nil
local function press(i: number)
	local a = Heroes.active(player).abilities[i]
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
				name ..= "   " .. (player:GetAttribute("Ammo") or `{hero.gun.clip}/{hero.gun.clip}`)
			end
			tab.Text = name -- set once: each change lays the text out again
			for i, s in slots do
				local a = hero.abilities[i]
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
				local shade = s.Shade :: TextLabel
				shade.Size = UDim2.fromScale(1, if a then math.clamp(left / (waitOf[i] or a.cooldown), 0, 1) else 0)
				shade.Text = if charging and charging.i == i then string.rep("I", Heroes.chargeLevel(charging.a, os.clock() - charging.at))
					elseif left > 0 then string.format("%.1f", left)
					else ""
			end
		end
	end
end)
for i, s in slots do
	local function charged(input: InputObject): boolean
		local a = Heroes.active(player).abilities[i]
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
		local a = Heroes.active(player).abilities[i]
		if not (a and a.levels) then -- (a charged one went when it was let go)
			useAbility(i)
		end
		advance("Ability")
	end)
end
local function showHud()
	local mode = player:GetAttribute("Mode")
	hud.Visible = mode ~= nil and not player:GetAttribute("Strategic") and not player:GetAttribute("Talking") -- the general's dialogue box is there (DialogueBox)
end
player:GetAttributeChangedSignal("Talking"):Connect(showHud)
player:GetAttributeChangedSignal("Strategic"):Connect(showHud)
local held: { [string]: boolean } = {} -- actions whose key or button is down right now
-- Strategic View turns the camera with Q and E and plants its rally flag with R.
local STRATEGIC_KEYS = { [Enum.KeyCode.Q] = true, [Enum.KeyCode.E] = true, [Enum.KeyCode.R] = true }
local function bind(name: string, fn: () -> (), ...: Enum.KeyCode | Enum.UserInputType)
	ContextActionService:BindAction(name, function(_, state, input)
		if player:GetAttribute("Strategic") and STRATEGIC_KEYS[input.KeyCode] then
			return Enum.ContextActionResult.Pass
		end
		held[name] = state == Enum.UserInputState.Begin
		if state == Enum.UserInputState.Begin then
			fn()
			advance(name)
		end
		return Enum.ContextActionResult.Pass -- don't swallow clicks from the camera / UI
	end, true, ...)
	ContextActionService:SetTitle(name, name)
end

local function strikeNow()
	if player:GetAttribute("Strategic") or player:GetAttribute("Arriving") then
		return -- clicks select units in Strategic View; you can't act yet while you arrive
	end
	local hero = Heroes.active(player)
	local gun = hero.gun
	local cooldownLeft = (if gun then gun.rate else STRIKE_COOLDOWN) - (os.clock() - lastSwing)
	if cooldownLeft > 0 then
		-- Matches the server's cooldown, so the swing you see is a swing that lands. A keyframed hero (Kett) keeps
		-- one strike clicked mid-swing and throws it when the cooldown ends, the next swing starting from where
		-- the last one is (BugAnim). The 0.05 s margin keeps it clear of the server's own cooldown check.
		if hero.poses and not strikeQueued then
			strikeQueued = true
			task.delay(cooldownLeft + 0.05, function()
				strikeQueued = false
				if Heroes.active(player) == hero and not player:GetAttribute("Strategic") then
					lastSwing = os.clock()
					strike:FireServer()
					swingFx()
				end
			end)
		end
		return
	end
	lastSwing = os.clock()
	if gun then
		-- shortcut: aims where the mouse points (on touch: the last tap, on gamepad: screen centre), as Rally does.
		-- Mouse locked: through the raised reticle instead (Heroes.GUN_AIM_Y), out to the sky if nothing's there.
		local aim = mouse.Hit.Position
		if UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter then
			local cam = workspace.CurrentCamera
			local ray = cam:ViewportPointToRay(cam.ViewportSize.X * 0.5, cam.ViewportSize.Y * Heroes.GUN_AIM_Y)
			local hit = workspace:Raycast(ray.Origin, ray.Direction * 1000)
			aim = if hit then hit.Position else ray.Origin + ray.Direction * 1000
		end
		shotFx(gun)
		strike:FireServer(aim)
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
			local hero = Heroes.active(player)
			local rate = if hero.gun then hero.gun.rate else STRIKE_COOLDOWN
			if os.clock() - lastSwing >= rate + 0.05 then -- as the queued strike: clear of the server check
				strikeNow()
			end
		end
	end
end)

local function bindAll()
	bind("Strike", strikeNow, Enum.UserInputType.MouseButton1, Enum.KeyCode.F, Enum.KeyCode.ButtonR2)

	bind("Ability", function()
		useAbility(1)
	end, Enum.KeyCode.E, Enum.KeyCode.One, Enum.KeyCode.ButtonX)
	ContextActionService:SetTitle("Ability", Heroes.active(player).ability.name)
	-- No touch buttons for these: on mobile the slots themselves are the buttons.
	for i, keys in { { Enum.KeyCode.Two, Enum.KeyCode.ButtonB }, { Enum.KeyCode.Three, Enum.KeyCode.ButtonL1 }, { Enum.KeyCode.Four, Enum.KeyCode.ButtonR1 }, { Enum.KeyCode.Five } } do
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
		order:FireServer("rally", mouse.Hit.Position)
	end, Enum.KeyCode.R, Enum.KeyCode.ButtonL2)

	bind("Follow", function()
		order:FireServer("follow")
	end, Enum.KeyCode.Q, Enum.KeyCode.ButtonY)
end

-- Controls are bound only while playing a mode, not while the main menu is up.
local function onMode()
	local mode = player:GetAttribute("Mode")
	if mode then
		bindAll()
	else
		for _, name in ACTIONS do
			ContextActionService:UnbindAction(name)
			held[name] = nil -- a release while unbound never arrives
		end
	end
	showHud()
	step = if mode == "Tutorial" then 1 else 0
	hint.Visible = step > 0
	if step > 0 then
		hint.Text = steps[1].text
	end
end
player:GetAttributeChangedSignal("Mode"):Connect(onMode)
onMode()
