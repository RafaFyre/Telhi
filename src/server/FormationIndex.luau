--!native
--!optimize 2
-- One index per battle. Fine cells use Field's targeting pitch. Coarse cells
-- group nearby blocks for hero queries and the empty-space combat test.
local Index = {}
local function key(x,z,size)
	return (x // size)*100003 + z // size
end

local function remove(grid, cell, k)
	local list = grid[cell]
	local i = table.find(list,k)
	if i then table.remove(list,i) end
	if #list == 0 then grid[cell] = nil end
end

function Index.new(blocks)
	local fine, coarse, sides = {}, {}, {}
	local serial = 0
	local pending, selected, lastHeroes = table.create(#blocks), table.create(#blocks), {}
	local queued = table.create(#blocks)
	local function mark(k)
		local id = k.id or k
		if queued[id] ~= k then
			queued[id]=k
			pending[#pending+1]=k
		end
	end
	local firstPass = true
	local coverage = {}
	local columns = {}
	local motion, parked = table.create(#blocks), {}
	local index = {coverage=coverage, queued=queued, motion=motion, parked=parked, columns=columns, fine=fine, coarse=coarse, sides=sides, pitch=40, revision=0}
	-- Both participants must be visited in creation order. A defender
	-- without its own target may still have a timed fight to resolve.
	local roster, included, unsorted, retired = {}, {}, false, false
	local function enroll(k)
		if not k or included[k] or not k.gridSerial then return end
		included[k]=true
		roster[#roster+1]=k
		unsorted=true
	end
	function index.engage(k,t)
		index.quiet=false
		if index.dense then return end
		enroll(k)
		enroll(t)
		if #roster*3>=serial and serial>=256 then
			index.dense=true
			table.clear(roster)
			table.clear(included)
		end
	end
	local function earlier(a,b) return a.gridSerial < b.gridSerial end
	function index.contacts(all)
		if index.dense then return all end
		if retired then
			local n=0
			for _,k in roster do
				if k.gone or not k.gridSerial then
					included[k]=nil
				else
					n+=1
					roster[n]=k
				end
			end
			for i=#roster,n+1,-1 do roster[i]=nil end
			retired=false
		end
		if #roster*3 >= #all then return all end
		if unsorted then
			table.sort(roster,earlier)
			unsorted=false
		end
		return roster
	end
	-- A melee query cannot reach beyond its surrounding coarse ring.
	-- Record motion inside cells too, since it can change lane priority.
	local stamps, epoch = {}, 0
	function index.epoch() return epoch end
	function index.changed(k)
		if k.region then
			epoch += 1
			stamps[k.region] = epoch
		end
	end
	-- All ranks in one region share a geometry stamp. A movement, transfer
	-- or removal updates epoch, including changes between scheduler slices.
	local windows, seen = {}, {}
	function index.window(region)
		if seen[region]==epoch then return windows[region] end
		local lo, hi = region-100003, region+100003
		local stamp = math.max(stamps[lo-1] or 0, stamps[lo] or 0, stamps[lo+1] or 0,
			stamps[region-1] or 0, stamps[region] or 0, stamps[region+1] or 0,
			stamps[hi-1] or 0, stamps[hi] or 0, stamps[hi+1] or 0)
		seen[region], windows[region] = epoch, stamp
		return stamp
	end

	-- Distant straight marches sleep until their existing phase deadline.
	-- Store elapsed simulation time so an early wake never loses motion.
	local due = {[0]={},{},{}}
	local clock = 0
	function index.defer(k, phase)
		local list = due[phase]
		list[#list+1] = k
		k.sleepClock = clock
		parked[k] = true
	end
	function index.advanceMotion(phase, dt, paused)
		for slot,list in due do
			if #list == 0 then continue end
			local first = list[1]
			if slot ~= phase and not paused and first.sleepClock and clock-first.sleepClock+dt < 0.25 then continue end
			for _,k in list do
				if k.sleepClock and k.id%3==slot then index.wake(k) end
			end
			table.clear(list)
		end
		clock += dt
	end
	-- Damage, new orders and
	-- terrain changes reactivate them without moving the global block list.
	function index.wake(k)
		if parked[k] then
			if k.sleepClock then
				k.marchDelay = clock-k.sleepClock
				k.sleepClock = nil
			end
			parked[k]=nil
			motion[#motion+1]=k
		end
	end

	function index.drop(k)
		if included[k] then retired=true end
		index.changed(k)
		k.laneCache = nil
		k.sleepClock = nil
		parked[k]=nil
		if k.gridSerial == nil then return end
		remove(fine[k.faction], k.fineCell, k)
		index.revision += 1
		remove(coarse, k.region, k)
		local group = sides[k.faction]
		group[k.region] -= 1
		if group[k.region] == 0 then group[k.region] = nil end
		k.gridSerial, k.fineCell, k.region = nil,nil,nil
	end

	function index.update(k, retainedOrder)
		index.changed(k)
		if k.band ~= 6 or coverage[k.region] or not k.gridSerial then mark(k) end
		local cell = key(k.cx,k.cz,40)
		if cell == k.fineCell then return end
		local grid = fine[k.faction]
		if not grid then
			grid = {}
			fine[k.faction], sides[k.faction] = grid, {}
		end
		if k.fineCell then
			remove(grid,k.fineCell,k)
		elseif retainedOrder then
			k.gridSerial = retainedOrder
		else
			serial += 1
			motion[#motion+1]=k
			k.gridSerial = serial
		end
		local gx,gz=k.cx//40,k.cz//40
		local rows = columns[k.faction]
		if not rows then rows={}; columns[k.faction]=rows end
		local row = rows[gx]
		if row then
			row.low, row.high = math.min(row.low,gz), math.max(row.high,gz)
		else
			rows[gx]={low=gz, high=gz}
		end
		local list = grid[cell]
		if not list then list = {}; grid[cell] = list end
		-- Preserve the original tie break even when an older formation moves in.
		local i = #list+1
		while i>1 and list[i-1].gridSerial > k.gridSerial do i-=1 end
		table.insert(list,i,k)
		k.fineCell = cell
		local region = key(k.cx,k.cz,160)
		if region == k.region then return end
		index.revision += 1
		local group = sides[k.faction]
		if k.region then
			remove(coarse,k.region,k)
			group[k.region] -= 1
			if group[k.region] == 0 then group[k.region] = nil end
		end
		k.region = region
		if k.target or k.fight or k.fighting then index.engage(k,k.target) end
		index.changed(k)
		if coverage[region] then mark(k) end
		group[region] = (group[region] or 0)+1
		if not coarse[region] then coarse[region] = {} end
		table.insert(coarse[region],k)
	end

	function index.transfer(k,faction)
		local order = k.gridSerial
		index.wake(k)
		index.drop(k)
		k.faction = faction
		index.update(k,order)
	end

	-- Exact fallback for a front that has lost local contact. Reject whole
	-- regions by their minimum possible distance before reading occupants.
	function index.closest(faction,x,z)
		local best,d2 = nil,math.huge
		for side,group in sides do
			if side==faction then continue end
			for cell in group do
				local gx = math.round(cell/100003)
				local gz = cell-gx*100003
				local dx = math.max(0,math.abs(x-(gx*160+80))-80)
				local dz = math.max(0,math.abs(z-(gz*160+80))-80)
				if dx*dx+dz*dz>d2 then continue end
				for _,k in coarse[cell] do
					if k.faction~=side or k.forming or k.gone or #k.members==0 then continue end
					local d = (k.cx-x)^2+(k.cz-z)^2
					if d<d2 or (d==d2 and best and k.gridSerial<best.gridSerial) then
						best,d2=k,d
					end
				end
			end
		end
		return best,d2
	end

	-- Artillery includes assembling troops. Preserve query order on equal distances
	-- and skip friendly-only regions without copying their occupants.
	function index.artillery(faction,x,z,r)
		local best,d2=nil,r*r
		local friendly=sides[faction]
		for gx=(x-r)//160,(x+r)//160 do
			local dx=math.max(0,math.abs(x-(gx*160+80))-80)
			if dx*dx>=d2 then continue end
			for gz=(z-r)//160,(z+r)//160 do
				local cell=gx*100003+gz
				local list=coarse[cell]
				if not list or (friendly and friendly[cell]==#list) then continue end
				local dz=math.max(0,math.abs(z-(gz*160+80))-80)
				if dx*dx+dz*dz>=d2 then continue end
				for _,k in list do
					if k.faction==faction or k.gone or #k.members==0 then continue end
					local d=(k.cx-x)^2+(k.cz-z)^2
					if d<d2 then best,d2=k,d end
				end
			end
		end
		return best
	end

	function index.query(x,z,r,out,excludeFaction)
		local friendly = excludeFaction and sides[excludeFaction]
		for gx=(x-r)//160,(x+r)//160 do
			for gz=(z-r)//160,(z+r)//160 do
				local cell = gx*100003+gz
				local list = coarse[cell]
				-- Mixed cells retain their original order and caller-side checks.
				if list and friendly and friendly[cell]==#list then continue end
				if list then table.move(list,1,#list,#out+1,out) end
			end
		end
		return out
	end
	-- Revisit last pass's promoted blocks even if the hero teleports away.
	-- A region shared by multiple heroes is visited just once.
	function index.detail(heroes,r,live)
		table.clear(selected)
		local initial = firstPass
		local changed = firstPass or #heroes ~= #lastHeroes
		firstPass = false
		for i,h in heroes do
			local old = lastHeroes[i]
			if not old or h.x~=old.x or h.z~=old.z or h.i~=old.i then changed=true; break end
		end
		for _,b in live do if b.block then mark(b.block) end end
		if not changed then
			for _,k in pending do
				if not k.gone then selected[#selected+1]=k end
			end
			table.clear(pending)
			table.clear(queued)
			return selected
		end
		local visited = {}
		local function visit(points, remember)
			for _,h in points do
				for gx=(h.x-r)//160,(h.x+r)//160 do
					for gz=(h.z-r)//160,(h.z+r)//160 do
						local key = gx*100003+gz
					if remember then coverage[key] = true end
					local cell = coarse[key]
						if not initial and cell and not visited[cell] then
							visited[cell] = true
							table.move(cell,1,#cell,#selected+1,selected)
						end
					end
				end
			end
		end
		visit(lastHeroes,false)
		table.clear(coverage)
		visit(heroes,true)
		table.clear(lastHeroes)
		for i,h in heroes do lastHeroes[i]={x=h.x,z=h.z,i=h.i} end
		for _,k in pending do
			if not k.gone and (initial or not visited[coarse[k.region]]) then selected[#selected+1]=k end
		end
		table.clear(pending)
		table.clear(queued)
		return selected
	end
	-- Short ground moves normally stay in the same cell. Update the lane
	-- stamp and pending detail list directly without another grid lookup.
	function index.moved(k, x, z)
		if (x//40)*100003 + z//40 ~= k.fineCell then
			index.update(k)
			return
		end
		epoch += 1
		local region = k.region
		stamps[region] = epoch
		local id = k.id or k
		if queued[id] ~= k and (k.band ~= 6 or coverage[region]) then
			queued[id] = k
			pending[#pending+1] = k
		end
	end
	function index.track(k)
		mark(k)
	end
	for _,k in blocks do
		k.sleepClock, k.laneCache = nil,nil
		k.fineCell,k.region,k.gridSerial = nil,nil,nil
		index.update(k)
	end
	for _,k in blocks do if k.target then index.engage(k,k.target) end end
	return index
end
return Index
