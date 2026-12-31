--!native
-- One server queue for live rounds and formation salvos. Positions are sampled
-- once per batch. Relative motion catches bodies crossing between samples.
local Flight = {}
local active, pool, grid, buckets = {}, {}, {}, {}
local previous, current = {}, {}
local last = 0
-- Absolute wake time for ballistic shots. Direct shots still sweep at 30 Hz.
local nextLanding, directCount = math.huge, 0
local function schedule(p)
	if p.direct then
		directCount += 1
	else
		nextLanding = math.min(nextLanding, p.start + p.duration)
	end
end
local CELL = 16

local function acquire()
	local p = table.remove(pool) or {}
	active[#active+1] = p
	return p
end

function Flight.clear()
	table.clear(active)
	table.clear(previous)
	table.clear(current)
	table.clear(grid)
	last = 0
	nextLanding, directCount = math.huge, 0
end

function Flight.launch(s, faction, origin, goal, target, isBug, duration, tracer, stop)
	local p = acquire()
	p.tracer,p.stop=tracer,stop
	p.s,p.faction,p.origin,p.goal = s,faction,origin,goal
	p.target,p.isBug,p.duration = target,isBug,duration
	p.start,p.pos = os.clock(),origin
	p.direct = not s.lob and not s.bolt
	schedule(p)
end

function Flight.volley(k,t,s,damage,deal,files,spacing,owner)
	local p = acquire()
	p.start,p.deal,p.damage,p.target = os.clock(),deal,damage,t
	p.x,p.z = t.cx,t.cz
	p.duration = math.sqrt((k.cx-t.cx)^2+(k.cz-t.cz)^2)/(s.shellSpeed or 90)
	p.files,p.spacing,p.owner = files,spacing,owner
	schedule(p)
end

local function landVolley(p)
	local t = p.target
	if t.gone or #t.members==0 then return end
	local dx,dz = p.x-t.cx,p.z-t.cz
	local fx,fz = t.fx or 0,t.fz or 1
	local width = math.min(#t.members,p.files)*p.spacing
	local depth = math.ceil(#t.members/p.files)*p.spacing
	local overlap = math.max(0,1-math.abs(dx*fz-dz*fx)/width)
		* math.max(0,1-math.abs(dx*fx+dz*fz)/depth)
	if overlap>0 then p.deal(t,p.damage*overlap,p.owner) end
end

local function cell(x) return math.floor(x/CELL) end
-- Bound the grid by the swept segments of small batches. Keep every
-- position sample, including bodies outside the grid that might cross back.
local left,right,bottom,top
local function shotBounds(now)
	left = nil
	if directCount > 64 or #active > 128 then return end
	local x0,x1,z0,z1 = math.huge,-math.huge,math.huge,-math.huge
	for _,p in active do
		if not p.direct then continue end
		local t = if p.duration>0 then math.clamp((now-p.start)/p.duration,0,1) else 1
		local a,b = p.pos,p.origin:Lerp(p.goal,t)
		local pad = p.s.projectileRadius or 0.1
		x0,x1 = math.min(x0,math.min(a.X,b.X)-pad),math.max(x1,math.max(a.X,b.X)+pad)
		z0,z1 = math.min(z0,math.min(a.Z,b.Z)-pad),math.max(z1,math.max(a.Z,b.Z)+pad)
	end
	left,right,bottom,top = cell(x0)*CELL,(cell(x1)+1)*CELL,cell(z0)*CELL,(cell(z1)+1)*CELL
end
local function index(body,key,pos,r)
	local old = previous[key] or pos
	current[key]=pos
	if left and ((pos.X+r<left and old.X+r<left) or (pos.X-r>right and old.X-r>right)
		or (pos.Z+r<bottom and old.Z+r<bottom) or (pos.Z-r>top and old.Z-r>top)) then return end
	if (old-pos).Magnitude>64 then old=pos end -- teleports
	body.flightOld,body.flightPos,body.flightRadius = old,pos,r
	for x=cell(math.min(old.X,pos.X)-r),cell(math.max(old.X,pos.X)+r) do
		for z=cell(math.min(old.Z,pos.Z)-r),cell(math.max(old.Z,pos.Z)+r) do
			local id = x*1048576+z
			local list = grid[id]
			if not list then
				list = table.remove(buckets) or {}
				grid[id]=list
			end
			list[#list+1]=body
		end
	end
end

-- First fraction of a segment entering a sphere, including a muzzle inside it.
local function entry(offset,delta,r)
	local c=offset:Dot(offset)-r*r
	if c<=0 then return 0 end
	local b=offset:Dot(delta)
	if b>=0 then return nil end
	local a=delta:Dot(delta)
	local d=b*b-a*c
	if d<0 then return nil end
	local f=c/(-b+math.sqrt(d))
	if f<=1 then return f end
	return nil
end

local function advance(p,now,Bugs,impact,cover)
	if p.deal then
		if now-p.start<p.duration then return false end
		landVolley(p)
		return true
	end
	local alpha=if p.duration>0 then math.clamp((now-p.start)/p.duration,0,1) else 1
	if not p.direct then
		if alpha<1 then return false end
		impact(p.s,p.faction,p.origin,p.goal,p.target,p.isBug)
		return true
	end
	local a,b=p.pos,p.origin:Lerp(p.goal,alpha)
	local delta=b-a
	local dt=math.max(now-last,0.000001)
	local begin=math.clamp((p.start-last)/dt,0,1)
	local finish=math.clamp((p.start+p.duration-last)/dt,begin,1)
	local best,hit=1,nil
	local pad=p.s.projectileRadius or 0.1
	for x=cell(math.min(a.X,b.X)-pad),cell(math.max(a.X,b.X)+pad) do
		for z=cell(math.min(a.Z,b.Z)-pad),cell(math.max(a.Z,b.Z)+pad) do
			local list=grid[x*1048576+z]
			if not list then continue end
			for _,o in list do
				if (p.pierced and p.pierced[o.hum or o]) or o.faction==p.faction or (if o.hum then o.hum.Health<=0 else o.hp<=0) then continue end
				local move=o.flightPos-o.flightOld
				local f=entry(a-o.flightOld-move*begin,delta-move*(finish-begin),o.flightRadius+pad)
				if f and f<=best then best,hit=f,o end
			end
		end
	end
	-- A soldier can be put back into a numeric formation mid-flight.
	local t=p.target
	if p.isBug and t and not (p.pierced and p.pierced[t]) and not t.live and t.hp>0 and (t.block or t.regiment) then
		local f=entry(a-Bugs.aimOf(t),delta,t.radius+pad)
		if f and f<=best then best,hit=f,t end
	end
	local point=a+delta*best
	local wall=cover(a,point)
	if wall or hit or alpha>=1 then
		if wall then hit=nil
		elseif not hit and t and t.stash then hit=t end
		local bug=hit~=nil and hit.hp~=nil and not hit.stash
		local pierce=bug and not p.pierced and p.s.piercing and not hit.stats.static
			and p.s.ap>math.max(hit.stats.light,hit.stats.heavy)
		-- pierces: so many enemies, bugs and heroes, whatever their armor and at full damage. Only a building or cover stops it sooner.
		local count=(p.count or 0)+1
		local through=hit and p.s.pierces and count<p.s.pierces and (p.s.splash or 0)==0
			and not hit.stash and not (hit.stats and hit.stats.static)
		if not pierce and not through and p.tracer and (wall or hit) then p.stop(wall or point,p.tracer) end
		impact(p.s,p.faction,p.origin,wall or point,hit,bug,true,p.count~=nil)
		if through then
			p.count=count
			p.pierced=p.pierced or {}
			p.pierced[hit.hum or hit]=true
			return advance(p,now,Bugs,impact,cover)
		end
		if pierce then
			p.pierced={[hit]=true}
			p.s=table.clone(p.s)
			p.s.damage*=0.5
			p.s.ap-=1
			-- Sweep the same interval for a second body, even on a slow frame.
			return advance(p,now,Bugs,impact,cover)
		end
		return true
	end
	p.pos=b
	return false
end

function Flight.step(now,Bugs,impact,cover,ally)
	if #active==0 then
		if last~=0 then Flight.clear() end
		return
	end
	if Bugs.combatPaused then Flight.clear() return end
	if now-last<1/30 then return end
	-- Keep the same sampling cadence while the entire queue is airborne.
	if directCount == 0 and now < nextLanding then
		table.clear(previous)
		last = now
		return
	end
	if directCount > 0 then
		shotBounds(now)
		for _,o in Bugs.list do
			if o.live and o.hp>0 then index(o,o,Bugs.aimOf(o),o.radius) end
		end
		for _,h in Bugs.heroes() do
			h.faction=ally
			h.hit=math.max(h.root.Size.X,h.root.Size.Z)/2
			index(h,h.hum,h.root.Position,h.hit)
		end
	end
	nextLanding = math.huge
	for i=#active,1,-1 do
		local p=active[i]
		if not p.direct and now-p.start < p.duration then
			nextLanding = math.min(nextLanding, p.start+p.duration)
			continue
		end
		local ok,done=pcall(advance,p,now,Bugs,impact,cover)
		if not ok then warn(done) end
		if not done and ok and not p.direct then schedule(p) end
		if done or not ok then
			if p.direct then directCount -= 1 end
			active[i]=active[#active]
			active[#active]=nil
			table.clear(p)
			pool[#pool+1]=p
		end
	end
	for _,list in grid do
		table.clear(list)
		buckets[#buckets+1]=list
	end
	table.clear(grid)
	previous,current=current,previous
	table.clear(current)
	last=now
end

return Flight
