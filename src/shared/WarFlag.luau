-- A faction's war flag, as its banner bearer carries it: pole, cloth in strips and emblem, in a side's colour. Flag.luau waves it.
local Config = require(script.Parent.Config)

local WarFlag = {}

local PARTS = { Pole = true, Banner = true, Mark = true }

-- PrimaryPart: the pole's shaft, a cylinder (its length is its X). False if the faction has no flagbearer of its own: then it's the ants' cloth, without their emblem.
function WarFlag.build(faction: string, color: Color3): (Model, boolean)
	local models = (script.Parent :: any).Models.Bugs
	local bearer = models[(Config.Generals[faction] or Config.General).model]
	local own = bearer:FindFirstChild("Banner", true) ~= nil
	if not own then
		bearer = models["Ant Banner Bearer"]
	end
	local m = Instance.new("Model")
	local shaft: BasePart? = nil
	for _, was in bearer:GetDescendants() do
		if was:IsA("BasePart") and PARTS[was.Name] and (own or was.Name ~= "Mark") then
			local p = was:Clone()
			p.Parent = m
			if p.Name == "Pole" and (not shaft or p.Size.X > shaft.Size.X) then
				shaft = p -- (the knob on its top is a Pole too)
			end
			p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
			if p.Name == "Banner" then
				p.Color = color
			end
		end
	end
	m.PrimaryPart = shaft
	return m, own
end

return WarFlag
