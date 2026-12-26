--!native
-- One server queue for live rounds and formation salvos. Positions are sampled
-- once per batch. Relative motion catches bodies crossing between samples.
local Flight = {}
local active, pool, grid, buckets = {}, {}, {}, {}
local previous, current = {}, {}
local last = 0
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
end

function Flight.launch(s, faction, origin, goal, target, isBug, duration, tracer, stop)
	local p = acquire()
	p.tracer,p.stop=tracer,stop
	p.s,p.faction,p.origin,p.goal = s,faction,origin,goal
	p.target,p.isBug,p.duration = target,isBug,duration
	p.start,p.pos = os.clock(),origin
	p.direct = not s.lob and not s.bolt
end

function Flight.volley(k,t,s,damage,deal,files,spacing)
	local p = acquire()
	p.start,p.deal,p.damage,p.target = os.clock(),deal,damage,t
	p.x,p.z = t.cx,t.cz
	p.duration = math.sqrt((k.cx-t.cx)^2+(k.cz-t.cz)^2)/(s.shellSpeed or 90)
	p.files,p.spacing = files,spacing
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
	if overlap>0 then p.deal(t,p.damage*overlap) end
end

local function cell(x) return math.floor(x/CELL) end
local function index(body,key,pos,r)
	local old = previous[key] or pos
	if (old-pos).Magnitude>64 then old=pos end -- teleports
	current[key]=pos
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
				if o==p.pierced or o.faction==p.faction or (if o.hum then o.hum.Health<=0 else o.hp<=0) then continue end
				local move=o.flightPos-o.flightOld
				local f=entry(a-o.flightOld-move*begin,delta-move*(finish-begin),o.flightRadius+pad)
				if f and f<=best then best,hit=f,o end
			end
		end
	end
	-- A soldier can be put back into a numeric formation mid-flight.
	local t=p.target
	if p.isBug and t and t~=p.pierced and not t.live and t.hp>0 and (t.block or t.regiment) then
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
		if not pierce and p.tracer and (wall or hit) then p.stop(wall or point,p.tracer) end
		impact(p.s,p.faction,p.origin,wall or point,hit,bug,true)
		if pierce then
			p.pierced=hit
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
	local direct=false
	for _,p in active do
		if p.direct then direct=true break end
	end
	if direct then
		for _,o in Bugs.list do
			if o.live and o.hp>0 then index(o,o,Bugs.aimOf(o),o.radius) end
		end
		for _,h in Bugs.heroes() do
			h.faction=ally
			h.hit=math.max(h.root.Size.X,h.root.Size.Z)/2
			index(h,h.hum,h.root.Position,h.hit)
		end
	end
	for i=#active,1,-1 do
		local p=active[i]
		local ok,done=pcall(advance,p,now,Bugs,impact,cover)
		if not ok then warn(done) end
		if done or not ok then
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
