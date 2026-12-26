--!native
--!optimize 2
-- The original script is a template. Each Actor owns a read-only snapshot
-- and returns indices, never references to mutable battle objects.
local actor = script:GetActor()
if not actor then return end
local result = actor:WaitForChild("Result")
local function lanes(data, side, contact, half)
	local cells = {}
	local count = buffer.len(data)//24
	for i=0,count-1 do
		local p = i*24
		if buffer.readu8(data,p+20)==side then continue end
		local x,z = buffer.readf64(data,p),buffer.readf64(data,p+8)
		local key = (x//40)*100003+z//40
		local cell = cells[key]
		if not cell then cell={}; cells[key]=cell end
		cell[#cell+1] = {x=x,z=z,serial=buffer.readu32(data,p+16),id=i+1}
	end
	local out = buffer.create(count*4)
	for i=0,count-1 do
		local p = i*24
		local face = buffer.readi8(data,p+21)
		if face==0 or buffer.readu8(data,p+20)~=side then continue end
		local x,z = buffer.readf64(data,p),buffer.readf64(data,p+8)
		local best, ahead = 0,80
		local z0,z1 = math.min(z-face*contact,z+face*80), math.max(z-face*contact,z+face*80)
		for gx=(x-half)//40,(x+half)//40 do
			for gz=z0//40,z1//40 do
				local cell = cells[gx*100003+gz]
				if not cell then continue end
				local tie = 0
				for _,e in cell do
					local d = (e.z-z)*face
					if d > -contact and (d<ahead or (d==ahead and e.serial<tie)) and math.abs(e.x-x)<half then
						best,ahead,tie=e.id,d,e.serial
					end
				end
			end
		end
		buffer.writeu32(out,i*4,best)
	end
	return out
end
actor:BindToMessageParallel("Search",function(token,data,side,contact,half)
	local out = lanes(data,side,contact,half)
	task.synchronize()
	result:Fire(token,out)
end)
actor:SetAttribute("Ready",true)
