-- Per-camera scenery. Keep the silhouette and attach finer layers only within range.
local RS = game:GetService("ReplicatedStorage")
local player = game:GetService("Players").LocalPlayer
local field = require(RS.Shared.Config).Clash.grand
local bark = Color3.fromRGB(48,39,42)
local silk = Color3.fromRGB(176,164,151)
local coal = Color3.fromRGB(238,76,34)

local function segment(parent, a, b, width, color)
	local p = Instance.new("Part")
	p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = true,false,false,false,false
	p.Size = Vector3.new(width,width,(b-a).Magnitude)
	p.CFrame = CFrame.lookAt((a+b)/2,b)
	p.Color = color
	p.Material = if color == coal then Enum.Material.Neon else Enum.Material.Slate
	p.Parent = parent
end

local function populate(root)
	local sites = {}
	local rng = Random.new(734)
	local function site(base, tower)
		local h = if tower then 930 else rng:NextInteger(310,740)
		local angle = rng:NextNumber(0,2*math.pi)
		local function at(x,y,z)
			return base + CFrame.Angles(0,angle,0):VectorToWorldSpace(Vector3.new(x,y,z)*h)
		end
		local w = if tower then .23 else .11
		segment(root,at(0,-.12,0),at(0,1,0),w*h,bark)
		if tower then segment(root,at(0,.65,0),at(0,.84,0),.31*h,silk) end
		local function build(level)
			local layer = Instance.new("Model")
			layer.Name = if level == 1 then "Branches" else "SilkAndEmbers"
			if base.X == 0 and base.Z < 0 then
				local crown = base + Vector3.new(0,1450,0)
				for i=0,7 do
					local a=i*math.pi/4
					local offset=Vector3.new(math.sin(a),0,math.cos(a))*248
					local tip=base+offset+Vector3.new(0,1000+120*(i%2),0)
					if level==1 then
						local bend=tip:Lerp(crown,.5)-Vector3.new(0,125,0)
						segment(layer,tip,bend,14,silk)
						segment(layer,bend,crown,14,silk)
					else
						segment(layer,base+offset+Vector3.new(0,720,0),tip,19,coal)
					end
				end
			end
			for i=0,3 do
				local x,z = math.cos(i*math.pi/2),math.sin(i*math.pi/2)
				local tip = at(.22*x,.83+i*.08,.22*z)
				if level == 1 then
					segment(layer,at(0,.48+i*.07,0),tip,h*.047,bark)
					segment(layer,at(0,.23,0),at(x*.25,0,z*.25),h*.065,bark)
				else
					for j=1,3 do
						local endPoint = tip:Lerp(at(0,.48+i*.07,0),j*.13)
						segment(layer,endPoint,at(0,.99-j*.055,0),h*.004,silk)
					end
					segment(layer,at(x*w*.51,.29,z*w*.51),at(x*w*.51,.46,z*w*.51),h*.009,coal)
				end
			end
			return layer
		end
		table.insert(sites,{center=at(0,.5,0),build=build,layers={}})
	end
	for _,side in {-1,1} do
		for i=-6,6 do
			site(Vector3.new(i*field.width/13,0,side*(field.depth/2+270)),i%4==0)
		end
		for i=-5,5 do
			site(Vector3.new(side*(field.width/2+270),0,i*field.depth/11),i%4==0)
		end
	end
	return sites
end

local root, sites
while true do
	local camera = workspace.CurrentCamera
	local mode = player:GetAttribute("Mode")
	if mode and mode ~= "ProvingGrounds" and mode ~= "Revelation" and RS:GetAttribute("CinderveilScenery") and RS:GetAttribute("ClashPhase") then
		if not root then
			root = Instance.new("Folder")
			root.Name = "CinderveilSkyline"
			sites = populate(root)
			root.Parent = workspace
		end
		if camera then
			local eye = camera.CFrame.Position
			local budget = 2
			for _,s in sites do
				local distance = (eye-s.center).Magnitude
				for level,range in {3200,1350} do
					local layer = s.layers[level]
					if distance < range and not layer and budget > 0 then
						layer = s.build(level)
						layer.Parent = root
						s.layers[level] = layer
						budget -= 1
					elseif distance > range+250 and layer then
						layer:Destroy()
						s.layers[level] = nil
					end
				end
			end
		end
	elseif root then
		root:Destroy()
		root, sites = nil,nil
	end
	task.wait(if root then .25 else 1)
end
