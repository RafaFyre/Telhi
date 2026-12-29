-- Adaptable Peons (Zil): six peons dig up round him, one for each hand, holding his next weapons over their heads; at SpiderLord.SWAP they
-- have his old ones instead, and go back under with them. Only a picture: the server changes what he holds (Abilities).
-- shortcut: the Thrall's model painted dark, standing still; use the Conclave's own Spider once its meshes are uploaded.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Gear = require(ReplicatedStorage.Shared.Gear)
local Heroes = require(ReplicatedStorage.Shared.Heroes)
local SpiderLord = require(ReplicatedStorage.Shared.SpiderLord)
local Units = require(ReplicatedStorage.Shared.Units)

local Peons = {}

local RISE, LEAVE, GONE = 0.4, 1.3, 1.8 -- seconds: up by, down from, away at
local OUT = 7 -- studs from him
local ROOT_Y = 3 -- HeroBody.ROOT_Y
local DARK = Color3.fromRGB(48, 42, 52)
local FACE = { Eye = true, Pupil = true, Mouth = true, MouthLine = true }

function Peons.come(root: BasePart, old: string, new: string)
	local folder = Instance.new("Folder")
	folder.Name = "Peons"
	folder.Parent = workspace
	local ground, all = root.CFrame * CFrame.new(0, -ROOT_Y, 0), {}
	for i, hand in Gear.HANDS do
		local m = Heroes.buildModel(Units.byName.Thrall)
		local height = 0
		for _, p in m:GetDescendants() do
			if p:IsA("BasePart") then
				p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
				p.Color = if FACE[p.Name] then p.Color else DARK
				height = math.max(height, p.Position.Y + p.Size.Y / 2)
			end
		end
		m.Parent = folder
		local function weapon(kit: string): Model
			local w = Gear.model(SpiderLord.loadouts[kit].weapons[hand])
			w:ScaleTo(2)
			return w
		end
		table.insert(all, { m = m, rest = m:GetPivot(), height = height, old = weapon(old), new = weapon(new),
			at = ground * CFrame.Angles(0, (i - 0.5) * math.pi / 3, 0) * CFrame.new(0, 0, OUT) }) -- (facing him)
	end
	local from = os.clock()
	local step
	step = RunService.Heartbeat:Connect(function()
		local t = os.clock() - from
		if t >= GONE then
			step:Disconnect()
			folder:Destroy()
			for _, p in all do
				p.old:Destroy()
				p.new:Destroy()
			end
			return
		end
		local up = math.min(t / RISE, 1, (GONE - t) / (GONE - LEAVE))
		for _, p in all do
			local at = p.at * CFrame.new(0, (up - 1) * (p.height + 3), 0)
			p.m:PivotTo(at * p.rest)
			local has, not_ = p.new, p.old
			if t >= SpiderLord.SWAP then
				has, not_ = p.old, p.new
			end
			has.Parent, not_.Parent = folder, nil
			has:PivotTo(at * CFrame.new(0, p.height + 0.6, 0) * CFrame.Angles(0, math.pi / 2, 0))
		end
	end)
end

return Peons
