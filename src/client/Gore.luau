-- Blood. Never red: Roblox counts blood of an unnatural colour as unrealistic, and red as realistic, which with this much of
-- it would make the game 18+ only. Nor organs or bones, for the same reason. The player can turn it off (Settings.client.luau).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Gore = {}

Gore.COLOR = require(ReplicatedStorage.Shared.CorpseShapes).BLOOD

local player = Players.LocalPlayer
function Gore.on(): boolean
	return player:GetAttribute("Gore") ~= false
end

-- n drops of it from `at`. One emitter, moved to each wound: its drops stay where they were let go.
local wound: Attachment, spray: ParticleEmitter
function Gore.burst(at: Vector3, n: number)
	if not Gore.on() then
		return
	end
	if not spray then
		wound, spray = Instance.new("Attachment"), Instance.new("ParticleEmitter")
		spray.Enabled, spray.Color, spray.Lifetime, spray.Speed = false, ColorSequence.new(Gore.COLOR), NumberRange.new(0.3, 0.7), NumberRange.new(8, 20)
		spray.SpreadAngle, spray.Acceleration, spray.Size = Vector2.new(180, 180), Vector3.new(0, -50, 0), NumberSequence.new(0.35, 0.1)
		spray.Parent = wound
		wound.Parent = workspace.Terrain -- which sits at the origin
	end
	wound.Position = at
	spray:Emit(n)
end

return Gore
