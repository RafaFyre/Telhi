-- Decorative geometry lives outside Map so navigation and targeting ignore it.
local V,CF,rgb,M = Vector3.new,CFrame.new,Color3.fromRGB,Enum.Material
return function(root,id,w,d)
	local function part(size,cf,color,material)
		local p=Instance.new("Part")
		p.Anchored,p.CanCollide,p.CanTouch,p.CanQuery,p.CastShadow=true,false,false,false,false
		p.Size,p.CFrame,p.Material,p.Color=size,cf,material,color
		p.Parent=root
		return p
	end
	local function beam(a,b,t,c,m)
		return part(V(t,t,(a-b).Magnitude),CFrame.lookAt((a+b)/2,b),c,m)
	end
	local function cable(a,b,sag,t,c)
		local last=a
		for i=1,4 do
			local u=i/4
			local nextPoint=a:Lerp(b,u)-V(0,4*u*(1-u)*sag,0)
			beam(last,nextPoint,t,c,M.Fabric)
			last=nextPoint
		end
	end
	if id=="rustspires" then
		local rust,iron,wire=rgb(155,73,40),rgb(78,54,46),rgb(42,35,32)
		local function pylon(x,z,y)
			local foot=V(x,y,z)
			for _,s in {-1,1} do
				for _,k in {-1,1} do
					beam(foot+V(s*34,0,k*25),foot+V(s*8,349,k*8),7,rust,M.CorrodedMetal)
				end
				for i=0,3 do
					beam(foot+V(s*(34-i*6),i*80,0),foot+V(-s*(28-i*6),(i+1)*80,0),5,iron,M.Metal)
				end
				part(V(16,29,16),CF(foot+V(s*80,280,0)),rgb(148,192,183),M.Glass)
			end
			for _,h in {295,340} do
				part(V(196,9,16),CF(foot+V(0,h,0)),rust,M.CorrodedMetal)
			end
			part(V(9,9,9),CF(foot+V(0,353,0)),rgb(255,76,31),M.Neon)
			return foot+V(0,340,0)
		end
		for _,s in {-1,1} do
			for _,row in {w/5,w/2+100} do
				local last
				for i=-1,1 do
					local top=pylon(s*row,i*d*.32,if row==w/5 then 56 else -2)
					if last then
						for _,offset in {-80,80} do
							local dx=V(offset,0,0)
							cable(last+dx,top+dx,60,3,wire)
						end
					end
					last=top
				end
			end
		end
	elseif id=="fungalheart" then
		-- Mushrooms as tall as hills, all round past the edge.
		local mushroom=require(game.ReplicatedStorage.Shared.StandIns).mushroom
		local caps={rgb(120,48,66),rgb(92,54,104),rgb(158,90,60)}
		local rng=Random.new(9)
		for i=0,27 do
			local a=i*math.pi/14
			local wide=rng:NextNumber(260,620)
			local out=math.max(w,d)*.72+rng:NextNumber(0,500)+wide/2
			mushroom(root,CF(math.sin(a)*out,-20,math.cos(a)*out),wide,caps[i%3+1])
		end
	elseif id=="cinderveil" then
		local silk,ash=rgb(169,153,146),rgb(40,34,41)
		for _,s in {-1,1} do
			for i=-1,1 do
				local base=V(s*w/5,-4,i*d*.32)
				for _,k in {-1,1} do
					local tip=base+V(k*23,250+k*54,k*107)
					beam(base+V(0,0,k*85),tip,27,ash,M.Basalt)
					cable(tip,base+V(0,0,-k*85),67,4,silk)
				end
			end
		end
		-- Citadel crowns the centre tree beyond the north edge.
		local at=V(0,0,-d/2-270)
		for i=0,7 do
			local a=i*math.pi/4
			local dir=V(math.sin(a),0,math.cos(a))
			local tip=at+dir*248+V(0,1000+120*(i%2),0)
			beam(at+dir*300,tip,82,ash,M.Basalt)
		end
		beam(at+V(0,800,0),at+V(0,1450,0),173,ash,M.Basalt)
	end
end
