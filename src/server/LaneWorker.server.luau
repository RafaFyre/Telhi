--!native
--!optimize 2
-- The original script is a template. Each Actor owns a read-only snapshot
-- and returns indices, never references to mutable battle objects.
local actor = script:GetActor()
if not actor then return end
local result = actor:WaitForChild("Result")
local function lanes(data, side, contact, half)
	-- One packed next pointer per record, one numeric head per occupied
	-- cell. Never allocate a table per soldier or per candidate.
	local heads = {}
	local count = buffer.len(data)//24
	local links = buffer.create(count*4)
	for i=0,count-1 do
		local p = i*24
		if buffer.readu8(data,p+20)==side then continue end
		local x,z = buffer.readf64(data,p),buffer.readf64(data,p+8)
		local key = (x//40)*100003+z//40
		buffer.writeu32(links,i*4,heads[key] or 0)
		heads[key] = i+1
	end
	local out = buffer.create(count*4)
	for i=0,count-1 do
		local p = i*24
		local face = buffer.readi8(data,p+21)
		if face==0 or buffer.readu8(data,p+20)~=side then continue end
		local x,z = buffer.readf64(data,p),buffer.readf64(data,p+8)
		local cx,cz = x//40,z//40
		local lane,ahead,near,dist = 0,80,0,6400
		-- Match serial grid order. Links run backwards, so resolve ties
		-- within each cell by the original formation serial.
		for gx=cx-2,cx+2 do
			for gz=cz-2,cz+2 do
				local id = heads[gx*100003+gz]
				if not id then continue end
				local laneTie,nearTie = 0,0
				while id ~= 0 do
					local offset = (id-1)*24
					local dx,dz = buffer.readf64(data,offset)-x,buffer.readf64(data,offset+8)-z
					local along = dz*face
					local serial = buffer.readu32(data,offset+16)
					if along > -contact and math.abs(dx)<half and (along<ahead or (along==ahead and serial<laneTie)) then
						lane,ahead,laneTie = id,along,serial
					elseif lane==0 then
						local d = dx*dx+dz*dz
						if d<dist or (d==dist and serial<nearTie) then
							near,dist,nearTie = id,d,serial
						end
					end
					id = buffer.readu32(links,(id-1)*4)
				end
			end
		end
		buffer.writeu32(out,i*4,if lane~=0 then lane else near)
	end
	return out
end
actor:BindToMessageParallel("Search",function(token,data,side,contact,half)
	local out = lanes(data,side,contact,half)
	task.synchronize()
	result:Fire(token,out)
end)
actor:SetAttribute("Ready",true)
