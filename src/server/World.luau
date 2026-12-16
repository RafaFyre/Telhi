-- Places the battle map and sets the lighting.
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local World = {}

function World.build(): BasePart -- returns the stash
	for _, name in { "Baseplate", "SpawnLocation" } do
		local old = workspace:FindFirstChild(name)
		if old then
			old:Destroy()
		end
	end

	-- Ground, ruins, the food stash and the hero spawn: Models/Maps/Onslaught, in world coordinates.
	local map = ReplicatedStorage.Shared.Models.Maps.Onslaught:Clone()
	map.Name = "Map"
	map.Parent = workspace

	local atmosphere = Instance.new("Atmosphere")
	atmosphere.Density = 0.35
	atmosphere.Color = Color3.fromRGB(220, 190, 150)
	atmosphere.Decay = Color3.fromRGB(150, 110, 80)
	atmosphere.Parent = Lighting
	Lighting.ClockTime = 16.5

	return assert(map:FindFirstChild("FoodStash"), "Onslaught map needs a part named FoodStash") :: BasePart
end

return World
