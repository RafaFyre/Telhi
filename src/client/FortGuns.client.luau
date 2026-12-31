-- Turns the forts' guns and fires them. The server decides every shot (FortGuns.luau in Shared) and says so AIM seconds ahead; this only plays them back by
-- its clock. HiveBattle.luau draws the shells and what they blow up. The parts called HouseN and GunsN in the fort's model are gun N's: a mesh each, or a medium fort's, several.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FortGuns = require(ReplicatedStorage.Shared.FortGuns)
local HiveBattle = require(script.Parent.HiveBattle)

local TURN = 1.7 -- seconds a gun takes to turn: less than FortGuns.AIM
local KICK = 0.6 -- seconds its barrels take to come forward again

local guns = {} -- by the fort's model, then by number: { at (the frame its fort's guns are laid out in), m, house, barrels (each part, and where it sits on them), y, p (now), shot, y0, p0 (when it was told of the shot), fired, barrel }
local moving = {} -- those with a shot

(ReplicatedStorage:WaitForChild("FortShots") :: RemoteEvent).OnClientEvent:Connect(function(name, list) -- name: the fort's model's
	local map = workspace:FindFirstChild("MegaMap")
	local fort = map and map:FindFirstChild(name)
	local folder = fort and fort:FindFirstChild("Guns")
	if not folder then
		return
	end
	local kind = fort:GetAttribute("Kind")
	if not guns[fort] then
		for old in guns do
			if not old.Parent then
				guns[old] = nil -- the map before this one
			end
		end
		guns[fort] = {}
	end
	local own = guns[fort]
	for _, s in list do
		local i, m = s[1], FortGuns.FORTS[kind].MOUNTS[s[1]]
		local g = own[i]
		if not g then
			local at, house, barrels = fort:GetAttribute("At"), {}, {}
			local h, b = FortGuns.pose(at, m, 0, m.up, 0, 1) -- they come at rest
			for _, p in folder:GetChildren() do
				if p.Name == "House" .. i then
					table.insert(house, { p, h:Inverse() * p.CFrame })
				elseif p.Name == "Guns" .. i then
					table.insert(barrels, { p, b:Inverse() * p.CFrame })
				end
			end
			if not (house[1] and barrels[1]) then
				continue -- not here yet
			end
			g = { at = at, m = m, house = house, barrels = barrels, y = 0, p = m.up, barrel = 0 }
			own[i] = g
		end
		g.shot, g.y0, g.p0, g.fired = { spot = s[2], fire = s[3], arrive = s[4], arc = s[5] }, g.y, g.p, false
		g.barrel = g.barrel % m.guns + 1
		moving[g] = true
	end
end)

RunService.PreRender:Connect(function()
	local now, eye = workspace:GetServerTimeNow(), workspace.CurrentCamera.CFrame.Position
	local parts, frames = {}, {}
	for g in moving do
		if not g.house[1][1].Parent then
			moving[g] = nil -- the map is gone
			continue
		end
		local at, m = g.at, g.m
		local shot, kind = g.shot, FortGuns.KINDS[m.kind]
		local since = now - shot.fire
		local k = math.clamp(1 + since / TURN, 0, 1)
		k = k * k * (3 - 2 * k)
		local y, p = FortGuns.aim(at, m, shot.spot, shot.arc)
		g.y, g.p = g.y0 + (y - g.y0) * k, g.p0 + (p - g.p0) * k -- never the short way round: that may be through a wall
		local kick = if since >= 0 then math.max(0, 1 - since / KICK) * 0.5 * m.s else 0
		local house, barrels, muzzle = FortGuns.pose(at, m, g.y, g.p, kick, g.barrel)
		if since >= 0 and not g.fired then
			g.fired = true
			if now < shot.arrive then
				HiveBattle.blast(muzzle, m.s * 1.6, now, eye, "cannon")
				HiveBattle.shell(muzzle, shot.spot, shot.fire, shot.arrive, kind.size, shot.arc)
			end
		end
		for _, e in g.house do
			table.insert(parts, e[1])
			table.insert(frames, house * e[2])
		end
		for _, e in g.barrels do
			table.insert(parts, e[1])
			table.insert(frames, barrels * e[2])
		end
		if since > KICK then
			moving[g] = nil
		end
	end
	if #parts > 0 then
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end)
