-- Only solid, navigable terrain goes here. The skyline and dressing are local.
local V, rgb = Vector3.new, Color3.fromRGB
local M = Enum.Material
local Fungal = require(script.Parent.FungalGround)

return function(map, id, width, depth)
	local ground = map.Ground
	local old = map:FindFirstChild("District")
	if old then
		ground.Color = old:GetAttribute("OriginalColor")
		ground.Material = Enum.Material[old:GetAttribute("OriginalMaterial")]
		old:Destroy()
	end
	map:SetAttribute("DistrictId",id)
	if not id then return end
	local district = Instance.new("Folder")
	district.Name = "District"
	district:SetAttribute("OriginalColor",ground.Color)
	district:SetAttribute("OriginalMaterial",ground.Material.Name)
	if Fungal.has(id) then
		Fungal.build(district,map,id)
		district.Parent = map
		return
	end
	local function box(name, at, size, color, material)
		local p = Instance.new("Part")
		p.Name, p.Anchored, p.Size, p.Position = name,true,size,at
		p.Material, p.Color, p.Parent = material,color,district
	end
	local rust = id == "rustspires"
	ground.Color = if rust then rgb(142,111,82) else rgb(63,57,61)
	ground.Material = if rust then M.Pebble else M.Basalt
	if rust then
		for _,side in {-1,1} do
			local x = side*width/5
			for i=-1,1 do
				local z = depth*i*.32
				box("Substation",V(x,6,z),V(148,12,105),rgb(119,103,88),M.Concrete)
				box("Transformer",V(x,34,z),V(73,44,64),rgb(99,65,51),M.CorrodedMetal)
			end
		end
	end
	for _,p in map.ClashGround:GetChildren() do
		if p.Name=="GroundExtension" then
			p.Color,p.Material = ground.Color,ground.Material
		end
	end
	district.Parent = map
end
