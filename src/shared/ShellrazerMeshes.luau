-- Bake the Blender geometry into static, replicated MeshParts on the server.
-- Empty EditableMeshes reserve a large chunk of the client's mesh budget even
-- for a tiny part, so never allocate them on a player's device.
local storage = game:GetService("ReplicatedStorage")
local BANK_NAME = "ShellrazerGeneratedMeshes"
local elder=require(script.Parent.ShellrazerSpec).elder
local keys = {"Juvenile","Adult","TarantulaMorning","TarantulaNight","HogWarBoar","HogWarthog","HogBlackPig","HogSaddleback"}
local templates = {}
local bounds = table.clone(require(script.Parent.ShellrazerBounds))
local beasts = require(script.Parent.Beasts).bounds
local sizes = {Juvenile=27,Adult=34} -- pieces in each set
for key,set in beasts do
	bounds[key],sizes[key]=set,0
	for _ in set do sizes[key]+=1 end
end

if game:GetService("RunService"):IsClient() then
	local deadline = os.clock() + 300 -- (a slow PC can take minutes to start; without them the beasts are plain blocks all session)
	local function wait(parent, name)
		return parent:WaitForChild(name, math.max(0, deadline - os.clock()))
	end
	local bank = wait(storage, BANK_NAME)
	if not bank then
		warn("Telhi: timed out waiting for server-baked Shellrazer meshes")
		return templates
	end
	for _,key in keys do
		if not bank:GetAttribute(key.."Ready") then continue end
		local folder = wait(bank,key)
		local result, count = {}, 0
		if folder then
			local names = table.clone(bounds[key])
			if not beasts[key] then
				if key=="Juvenile" then names.RearFive=true else names.ElderNeck=true names.ElderHead=true end
				for i=0,3 do names["shin"..i]=true end
				for _,side in {-1,1} do
					names["look"..side] = true
					names["lid"..side] = true
				end
			end
			for name in names do
				local p = wait(folder,name)
				if not p or not p:IsA("MeshPart") then break end
				result[name] = p
				count += 1
			end
		end
		if count == sizes[key] then
			templates[key] = result
			print(("Telhi: Shellrazer %s received %d Blender mesh components"):format(key,count))
		else
			warn("Telhi: incomplete replicated Shellrazer meshes for "..key)
		end
	end
	return templates
end

local assets = game:GetService("AssetService")
local function byte(pair)
	return string.char(tonumber(pair, 16))
end

local function fillMesh(mesh, hex, palette, section, sectionShade)
	local points, low, high = {}, nil, nil
	local bytes = buffer.fromstring((hex:gsub("%x%x", byte)))
	local n = buffer.readu16(bytes, 0)
	local vertex, colors = {}, {}
	local cursor = 2
	for i=0,n-1 do
		points[i] = Vector3.new(buffer.readi16(bytes,cursor),
			buffer.readi16(bytes,cursor+2),buffer.readi16(bytes,cursor+4))/1000
		if section=="ElderNeck" then
			-- Bend the fused adult neck down between the shell and jaw.
			-- Both ends move rigidly to preserve the mouth and shoulder seams.
			local x=points[i].X+bounds.Adult.neck[1]
			local t=math.clamp((x-6.3)/4.6,0,1)
			points[i]-=Vector3.new(elder.shorten,elder.lower,0)*(t*t*(3-2*t))
		end
		cursor += 6
	end
	-- Juvenile Rear uses a 4.76-unit storey. Preserve its mounts, both
	-- original decks and brackets. Only the roof and post ends move up.
	local rear=section=="RearFive"
	local pitch=4.76
	local middle=20.31-bounds.Juvenile.Rear[3]
	local ankle=section=="foot" or section=="shin"
	local function add(i)
		if vertex[i] then return vertex[i] end
		local v = points[i]
		if section then
			low = low and vector.min(low,v) or v
			high = high and vector.max(high,v) or v
		end
		vertex[i] = mesh:AddVertex(v)
		return vertex[i]
	end
	while cursor < buffer.len(bytes) do
		local ia = buffer.readu16(bytes,cursor)
		local ib = buffer.readu16(bytes,cursor+2)
		local ic = buffer.readu16(bytes,cursor+4)
		local shade = buffer.readu8(bytes,cursor+6)+1
		cursor += 7
		if section=="ElderHead" and shade==13 then
			-- Shrink the black outline about the same pivot as the iris.
			local center=Vector3.new(12.84-12.504,16.05-16.374,0)
			for _,i in {ia,ib,ic} do
				if not vertex[i] then points[i]=center+(points[i]-center)*Vector3.new(elder.eye,elder.eye,1) end
			end
		end
		if (section=="eye" or section=="lid") and shade~=15 then continue end
		if section=="look" and shade~=13 then continue end
		if section=="lid" then shade=sectionShade end
		if ankle then
			-- The ring at y=1.22 is shared. Claws are entirely below it.
			local upper=math.max(points[ia].Y,points[ib].Y,points[ic].Y)>-1
			if upper~=(section=="shin") then continue end
		end
		local repeats=0
		if rear then
			local y=points[ia].Y
			if y>middle-.4 and y<middle+1.1 then repeats=3 end
			for _,i in {ia,ib,ic} do
				if not vertex[i] and points[i].Y>middle+1.1 then
					points[i]+=Vector3.new(0,3*pitch,0)
				end
			end
		end
		if not colors[shade] then
			local rgb = palette[shade]
			colors[shade] = mesh:AddColor(Color3.fromRGB(bit32.rshift(rgb,16),
				bit32.extract(rgb,8,8),bit32.band(rgb,255)),1)
		end
		for step=0,repeats do
			local function index(i)
				local j=i+step*n
				if step>0 then points[j]=points[i]+Vector3.new(0,step*pitch,0) end
				return add(j)
			end
			local id = mesh:AddTriangle(index(ia),index(ib),index(ic))
			local color = colors[shade]
			local normal = mesh:AddNormal()
			mesh:SetFaceNormals(id,{normal,normal,normal})
			mesh:SetFaceColors(id,{color,color,color})
		end
	end
	-- Recess a tapered cuff inside the paw to hide the ankle seam in
	-- flexion. It belongs to the shin and uses the original ten edges.
	if ankle then
		local edge={}
		local center=Vector3.new(-.231,-1.835,0)
		for i in vertex do
			if points[i].Y > -1.9 and points[i].Y < -1.77 then table.insert(edge,i) end
		end
		assert(#edge==10,"Unexpected ankle topology")
		table.sort(edge,function(a,b)
			local p,q=points[a]-center,points[b]-center
			return math.atan2(p.Z,p.X)<math.atan2(q.Z,q.X)
		end)
		local function triangle(a,b,c)
			if section=="foot" then b,c=c,b end
			local id=mesh:AddTriangle(add(a),add(b),add(c))
			local normal=mesh:AddNormal()
			local tint=colors[sectionShade] or select(2,next(colors))
			mesh:SetFaceNormals(id,{normal,normal,normal})
			mesh:SetFaceColors(id,{tint,tint,tint})
		end
		local cap=n*2
		points[cap]=center+Vector3.new(0,section=="shin" and -.68 or .46,0)
		for _,i in edge do
			points[n+i]=points[cap]+(points[i]-center)*.76
		end
		for k,i in edge do
			local j=edge[k%#edge+1]
			triangle(i,j,n+i)
			triangle(j,n+j,n+i)
			triangle(n+i,n+j,cap)
		end
	end
	-- Edited streams are no longer centred on the export pivot. Centre
	-- the vertices once, then restore the offset in the rig exactly once.
	if low then
		local center=(low+high)/2
		for i,id in vertex do mesh:SetPosition(id,points[i]-center) end
	end
	mesh:RemoveUnused()
	local result, content = assets:CreateDataModelContentAsync(Content.fromObject(mesh))
	assert(result == Enum.CreateContentResult.Success, "mesh bake failed: "..tostring(result))
	return content, low, high
end

local function modelPart(name, hex, palette, section, sectionShade)
	local mesh = assert(assets:CreateEditableMesh(), "EditableMesh budget exhausted")
	local ok, content, low, high = pcall(fillMesh, mesh, hex, palette, section, sectionShade)
	mesh:Destroy() -- the baked content is static; release the editable allocation immediately
	assert(ok, name..": "..tostring(content))
	-- Only curved walking surfaces need hulls. Towers keep their separate
	-- deck and post colliders so their interiors stay open.
	local surface = name=="ElderHead" or name=="ElderNeck" or name=="body" or name=="neck" or name=="head" or name=="jaw"
		or name=="tail" or name:match("^hip%d$") or name:match("^foot%d$") or name:match("^shin%d$")
	local p = assets:CreateMeshPartAsync(content, {
		CollisionFidelity = surface and Enum.CollisionFidelity.Hull or Enum.CollisionFidelity.Box,
	})
	if surface then p:SetAttribute("WalkSurface",true) end
	if low then
		p:SetAttribute("CenterOffset",(low+high)/2)
		p:SetAttribute("SectionSize",high-low)
	end
	p.Name, p.Anchored, p.Color = name, true, Color3.new(1,1,1)
	p.CanCollide, p.CanTouch, p.CanQuery = false,false,false
	p.Material = if name:match("^eye") or name:match("^look") then Enum.Material.SmoothPlastic else Enum.Material.Concrete -- matte, but for wet eyes
	return p
end

-- Publish only complete sets, and signal failures as well as success so
-- client startup can fall back without waiting indefinitely.
local bank = Instance.new("Folder")
bank.Name = BANK_NAME
for _,key in keys do
	local result = {}
	local folder = Instance.new("Folder")
	folder.Name = key
	local count = 0
	local ok,err = pcall(function()
		local data = require(script.Parent:WaitForChild((if beasts[key] then key else "Shellrazer"..key).."Geometry"))
		for name,hex in data do
			if name ~= "palette" then
				local side = name:match("^eye(%-?%d)$")
				if side then
					for _,section in {"look","lid"} do
						local id=section..side
						result[id]=modelPart(id,hex,data.palette,section,key=="Adult" and 2 or 1)
						result[id].Parent=folder
						count+=1
					end
				elseif key=="Adult" and (name=="head" or name=="neck") then
					local id=name=="head" and "ElderHead" or "ElderNeck"
					result[id]=modelPart(id,hex,data.palette,id)
					result[id].Parent=folder
					count+=1
				elseif key=="Juvenile" and name=="Rear" then
					result.RearFive=modelPart("RearFive",hex,data.palette,"RearFive")
					result.RearFive.Parent=folder
					count+=1
				end
				local leg=name:match("^foot(%d)$")
				local skin=key=="Adult" and 2 or 1
				if leg then
					local id="shin"..leg
					result[id]=modelPart(id,hex,data.palette,"shin",skin)
					result[id].Parent=folder
					count+=1
				end
				result[name] = modelPart(name,hex,data.palette,side and "eye" or leg and "foot",skin)
				result[name].Parent = folder
				count += 1
			end
		end
		assert(count == sizes[key], "incomplete Shellrazer geometry")
	end)
	if not ok then
		folder:Destroy()
		bank:SetAttribute(key.."Ready",false)
		warn("Shellrazer mesh generation unavailable for "..key..": "..tostring(err))
		continue
	end
	folder.Parent = bank
	bank:SetAttribute(key.."Ready",true)
	templates[key] = result
	print(("Telhi: Shellrazer %s baked %d Blender mesh components"):format(key, count))
end
bank.Parent = storage
return templates
