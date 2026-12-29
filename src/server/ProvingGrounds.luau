-- Proving Grounds: a walled arena far from the battle with training dummies of each enemy type.
-- Players can try any hero here, locked and game-pass heroes included, without changing their real pick.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Heroes = require(ReplicatedStorage.Shared.Heroes)
local Bugs = require(script.Parent.Bugs)
local HeroBody = require(script.Parent.HeroBody)

local ProvingGrounds = {}

local CENTER = Vector3.new(3000, 0, 0) -- far beyond any wave's aggro range
local RESPAWN = 2

local remote = require(script.Parent.Remote)
local tryHero = remote("TryHero")
ProvingGrounds.hitFx = remote("HitFx")

-- The arena (a random one from Models/Maps/ProvingGrounds) is built around the origin and moved out to CENTER.
local function build()
	local arena = require(script.Parent.World).takeMap("ProvingGrounds")
	if not arena then
		return -- warned: the other modes still run, but Proving Grounds has no floor until an arena is back
	end
	arena.Name = "ProvingGrounds"
	arena:TranslateBy(CENTER)
	arena.Parent = workspace
end

local function label(bug, text: string)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(160, 36)
	gui.StudsOffset = Vector3.new(0, bug.size.Y / 2 + 2, 0)
	gui.MaxDistance = 80
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Text = text
	t.TextColor3 = Color3.new(1, 1, 1)
	t.TextStrokeTransparency = 0
	t.Font = Enum.Font.BuilderSansBold
	t.TextScaled = true
	t.Parent = gui
	-- Bugs have no part in workspace (clients draw them), so the label hangs on an invisible post at the dummy's spot.
	local post = Instance.new("Part")
	post.Name = "DummyLabel"
	post.Anchored, post.CanCollide, post.CanQuery, post.CanTouch = true, false, false, false
	post.Transparency = 1
	post.Size = Vector3.one
	post.Position = Bugs.posOf(bug)
	post.Parent = workspace
	gui.Parent = post
end

-- One dummy per enemy type, in a row facing the player spawn. Static: they never move or attack.
local slots = {}
for i, enemy in Config.Enemies do
	if enemy.girth or enemy.fungal then
		continue -- a War Turtle would cover the arena; the fungal dead are other units in rags
	end
	local stats = table.clone(enemy)
	stats.static = true
	local x = (i - (#Config.Enemies + 1) / 2) * 14
	table.insert(slots, { stats = stats, pos = CENTER + Vector3.new(x, 0, if enemy.riders then (if i % 2 == 0 then -45 else -62) else -25) }) -- (its wings would cover its neighbors)
end

local function spawnDummy(slot)
	slot.bug = Bugs.spawn("Dummy", slot.stats, slot.pos)
	if slot.labelled then
		return -- a respawn: the label's post is still standing there
	end
	slot.labelled = true
	label(slot.bug, string.format("%s\nHP %d  Light %d  Heavy %d", slot.stats.name, slot.stats.hp, slot.stats.light, slot.stats.heavy))
end

build()
for _, slot in slots do
	spawnDummy(slot)
end
task.spawn(function()
	while true do
		task.wait(RESPAWN)
		for _, slot in slots do
			if slot.bug.hp <= 0 then
				spawnDummy(slot)
			end
		end
	end
end)

function ProvingGrounds.spawnPoint(): Vector3
	return CENTER + Vector3.new(0, 4, 30)
end

-- Where a hero spawns in the arena, facing the dummies. Starts the trial on the player's own hero.
function ProvingGrounds.spawnCFrame(plr: Player): CFrame
	if not plr:GetAttribute("TrialHero") then
		plr:SetAttribute("TrialHero", plr:GetAttribute("Hero"))
	end
	return CFrame.lookAt(ProvingGrounds.spawnPoint(), CENTER + Vector3.new(0, 4, -25))
end

tryHero.OnServerEvent:Connect(function(plr, id)
	if plr:GetAttribute("Mode") ~= "ProvingGrounds" or typeof(id) ~= "string" or not Heroes.byId[id] then
		return
	end
	plr:SetAttribute("TrialHero", id)
	local hum = plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")
	if hum and hum.Health > 0 then
		HeroBody.dress(plr.Character :: Model, Heroes.active(plr)) -- with the weapon it has switched to
	end
end)

return ProvingGrounds
