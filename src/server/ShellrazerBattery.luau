-- Cache only rest positions. The server never needs a live copy of the visual rig.
local storage=game:GetService("ReplicatedStorage")
local Rooms=require(storage.Shared.WeaponRooms)
local Shellrazer=require(storage.Shared.Shellrazer)
local Beasts=require(storage.Shared.Beasts)
local Bugs=require(script.Parent.Bugs)
local Surfaces=require(storage.Shared.Surfaces)
local ally=require(storage.Shared.Config).AllyFaction
local animate=require(script.Parent.Remote)("ShellrazerAction")
local mounts={}
local Battery={}

local function geometry(name)
	if mounts[name] then return mounts[name] end
	local model,_,rig=Shellrazer.build(name~=Rooms.defaultName,nil,false,name=="Elder Shellrazer",nil,nil,Beasts.kinds[name] and name)
	-- Its hide standing square, for the creeps that climb it (Scaling.luau), and where its feet are.
	rig.pose(CFrame.identity,{},0,0,0,-10,0)
	local data={unit=rig.unit,ramp=rig.ramp,hide=rig.hide,feet={}}
	for _,e in rig.hide do
		e.rest=rig.motions[e.group]*e.cf
		local h=e.half
		local long=if h.X>h.Y and h.X>h.Z then Vector3.xAxis elseif h.Y>h.Z then Vector3.yAxis else Vector3.zAxis
		for _,s in {-1,1} do
			local tip=e.rest*(long*h*s)
			if tip.Y<rig.unit then table.insert(data.feet,tip) end
		end
	end
	for _,id in Rooms.slots[name] do
		local floor=rig.floors[id]
		local frame,scale=Rooms.mount(floor)
		data[id]={pivot=floor.part.CFrame*frame*Vector3.new(0,3.55*scale,0),scale=scale}
	end
	model:Destroy()
	mounts[name]=data
	return data
end

-- Each firing mode owns a compiled set of mounts. Acquisition is scan
-- driven, but a trained gun must wake independently between scans.
local function schedule(plan)
	local acquire,fire=math.huge,math.huge
	for _,g in plan.guns do
		if g.target then fire=math.min(fire,g.ready)
		else acquire=math.min(acquire,g.ready) end
	end
	plan.acquire,plan.fire=acquire,fire
end

function Battery.fit(t,name,layout)
	t.name=name
	t.geometry=geometry(name)
	t.layout=layout
	t.battery=t.battery or {}
	local code={}
	local horns=0
	for _,id in Rooms.slots[name] do
		local weapon=layout[id]
		table.insert(code,tostring(table.find(Rooms.options,weapon) or 0))
		if weapon=="War Horn" then horns+=1 end
		local old=t.battery[id]
		if not old or old.weapon~=weapon then
			t.battery[id]={weapon=weapon,ready=old and old.ready or 0}
		end
	end
	t.full,t.artillery={guns={}},{guns={}}
	for id,g in t.battery do
		local stats=Rooms.stats[g.weapon]
		if stats and t.geometry[id] then
			g.id,g.stats,g.mount=id,stats,t.geometry[id]
			table.insert(t.full.guns,g)
			if g.weapon=="Artillery Battery" then table.insert(t.artillery.guns,g) end
		end
	end
	-- Recompute on a mode switch because artillery belongs to both sets.
	t.plan=nil
	t.code=table.concat(code)
	t.rate=1+math.min(horns,3)*.15
end

-- An idle battery needs no terrain sample, mount transforms or target search.
local function planFor(t)
	local plan=if t.reserveRange then t.artillery else t.full
	if t.plan~=plan then
		t.plan=plan
		schedule(plan)
	end
	return plan
end

function Battery.ready(t,now)
	return now>=planFor(t).acquire
end

-- Acquire targets on the existing enemy scan. Recheck life, range and cover after training the barrel.
local function send(batch,id,floor,aim,cooldown)
	if not batch then
		animate:FireAllClients(id,floor,aim,cooldown)
		return
	end
	local n=#batch
	batch[n+1],batch[n+2],batch[n+3],batch[n+4]=id,floor,aim,cooldown
end

function Battery.flush(batch)
	if #batch>0 then
		animate:FireAllClients(batch)
		table.clear(batch)
	end
end

function Battery.step(t,now,scan,batch)
	local plan=planFor(t)
	if now<plan.fire and (not scan or now<plan.acquire) then return end
	local b=t.b
	local base
	-- One snapshot per acquisition pass. Block members are still sampled
	-- independently for each barrel, and firing always reads live positions.
	local aims=t.scanAims
	if scan then
		aims=aims or {}
		t.scanAims=aims
	end
	local function aimAt(target)
		local aim=aims[target]
		if not aim then
			aim=Bugs.aimOf(target)
			aims[target]=aim
		end
		return aim
	end
	for _,g in plan.guns do
		if now<g.ready then continue end
		local stats,id=g.stats,g.id
		if not scan and not g.target then continue end
		base=base or CFrame.new(b.x,Surfaces.ground(b.x,b.z),b.z)*CFrame.Angles(0,math.atan2(-t.fx,-t.fz),0)
		local range=t.reserveRange or stats.range
		local mount=g.mount
		local pivot=base*mount.pivot
		if g.target then
			local target=g.target
			g.target=nil
			if target.hp<=0 then continue end
			local aim=Bugs.aimOf(target)
			local delta=aim-pivot
			if delta.Magnitude<1 or Vector2.new(delta.X,delta.Z).Magnitude>range then continue end
			local muzzle=pivot+delta.Unit*(stats.length-.25)*mount.scale
			if not stats.lob and not Surfaces.clear(muzzle,aim) then continue end
			local cooldown=stats.cooldown/t.rate
			Bugs.shoot(if t.master then Bugs.owned(stats,t.master) else stats,b.faction,muzzle,aim,target,true)
			send(batch,b.id,id,aim,cooldown)
			g.ready=now+cooldown
		elseif scan then
			local closest=range^2
			local bestAim,covered
			for _,side in t.sides do
				for _,e in side do
					local target=e.bug or e.block.members[math.random(math.max(1,#e.block.members))]
					if not target or target.hp<=0 then continue end
					local aim=aimAt(target)
					local d=(aim.X-pivot.X)^2+(aim.Z-pivot.Z)^2
					if d<closest then
						bestAim=aim
						g.target=target
						closest=d
					end
				end
			end
			-- A rival hull is static to the infantry scanner. Train on it during a beam pass.
			local rival=t.rival
			if rival and rival.hp>0 then
				local dx,dz=rival.x-b.x,rival.z-b.z
				if (dx*t.fx+dz*t.fz)^2 <= .25*(dx*dx+dz*dz) then
					local aim=aimAt(rival)
					if (aim.X-pivot.X)^2+(aim.Z-pivot.Z)^2<=stats.range^2 and (stats.lob or Surfaces.clear(pivot,aim)) then
						g.target,bestAim,covered=rival,aim,true
					end
				end
			end
			if g.target and (covered or stats.lob or Surfaces.clear(pivot,bestAim)) then
				send(batch,b.id,id,bestAim,0)
				g.ready=now+.3
			else
				g.target=nil
			end
		end
	end
	if scan then table.clear(aims) end
	schedule(plan)
end
return Battery
