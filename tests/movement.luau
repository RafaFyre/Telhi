-- Actual formation loop and Nav grid. Ground blocks are already ranked, with no live members.
local Bugs, _G, dt = {}, {}, 0.1
local Routes = { steer = function(k) k.route = nil end }
local function old()
	-- BEFORE
end
local function current()
	-- AFTER
end
local function wall(x, z, width)
	return {cf = {X=x,Z=z,RightVector={X=1,Z=0},LookVector={X=0,Z=-1}}, size={X=width,Z=4}}
end
-- Long orders cross many coarse tiles. Check both directions and
-- invalidate the rectangle cache after adding a wall and changing maps.
do
	local nav = current()
	nav.build({},-512,-512,512,512)
	assert(nav.open(-350,10,350,10) and nav.open(350,10,-350,10))
	nav.add({wall(0,10,80)})
	assert(not nav.open(-350,10,350,10))
	assert(nav.open(-350,300,350,300))
	for sign=-1,1,2 do
		nav.tick()
		local x,z = -350*sign,10
		local pts = assert(nav.path(x,z,-x,z))
		assert(#pts>2 and pts[#pts-1]==-x and pts[#pts]==z)
		for i=1,#pts,2 do
			assert(nav.clear(x,z,pts[i],pts[i+1]))
			x,z=pts[i],pts[i+1]
		end
	end
	nav.build({},-512,-512,512,512)
	assert(nav.open(-350,10,350,10))
end
local members = table.create(20, {})
local function run(build, count)
	local nav, tick = build()
	nav.build({wall(0, 10, 60)}, -2560, -64, 2560, 960)
	Bugs.blocks = table.create(15000)
	for i = 1, 15000 do
		local x, z = (i % 100 - 50) * 50, 40 + (i // 100) * 5
		local goal = z + 80
		if i <= count then
			x, z, goal = (i % 15 - 7) * 3, -5 - (i // 15) * 4, 30
		end
		Bugs.blocks[i] = {members=members,cx=x,cz=z,tx=if i <= count then x else x + (i % 3 - 1) * 10,tz=goal,s=0,speed=10}
	end
	local peak, total, ready = 0, 0, 0
	local function measure(fn)
		local start = os.clock()
		fn()
		local ms = (os.clock() - start) * 1000
		peak, total = math.max(peak, ms), total + ms
		return ms
	end
	local cold = measure(tick)
	local steady = 0
	for n = 1, 12 do
		if nav.processPending then
			for i = 1, 5 do
				measure(nav.processPending)
			end
		end
		steady += measure(tick)
		for i = 1, count do
			local k = Bugs.blocks[i]
			if nav.processPending then
				assert(not nav.blocked(k.cx,k.cz))
				if not k.nav.pts then ready = n end
			end
		end
	end
	return {peak, cold, steady / 12, total, ready = ready + 1, blocks = Bugs.blocks}
end
local results = {}
for _, count in {0, 120} do
	local samples, delay = {}, 0
	for n = 1, 5 do
		local a, b = run(old, count), run(current, count)
		delay = math.max(delay, b.ready)
		for i = count + 1, 15000 do
			assert(a.blocks[i].cx == b.blocks[i].cx and a.blocks[i].cz == b.blocks[i].cz)
		end
		for i = 1, count do
			local route = assert(b.blocks[i].nav.pts, "route not ready " .. i)
			local original = assert(a.blocks[i].nav.pts)
			assert(#original == #route)
			for j, point in original do assert(point == route[j]) end
		end
		for j = 1, 4 do
			local list = samples[j] or {}
			samples[j] = list
			table.insert(list, a[j])
			local other = samples[j+4] or {}
			samples[j+4] = other
			table.insert(other, b[j])
		end
	end
	if count > 0 then table.insert(results, "All detours ready by movement update " .. delay .. " after queuing") end
	local function median(i)
		table.sort(samples[i])
		return samples[i][3]
	end
	table.insert(results, string.format("%d detours | peak %.2f -> %.2f ms, cold %.2f -> %.2f, steady %.2f -> %.2f, total %.2f -> %.2f",
		count, median(1), median(5), median(2), median(6), median(3), median(7), median(4), median(8)))
end
-- Invalidate requests on a new order, a grid edit, despawn, or reset.
local nav, tick = current()
-- Check the shared terrain shortcut against the original conservative
-- probe across unaligned map origins, negative cells and new walls.
nav.build({},-513,-515,512,512)
assert(next(nav.shortObstacles())==nil)
nav.add({wall(0,0,10),wall(-168,163,20)})
local unsafe=nav.shortObstacles()
assert(unsafe[0])
for x=-490,490,13 do
	for z=-490,490,17 do
		if not unsafe[(x//40)*100003+z//40] then
			for _,dx in {-40,0,40} do
				for _,dz in {-40,0,40} do
					assert(nav.open(x,z,x+dx,z+dz),"unsafe terrain shortcut")
				end
			end
		end
	end
end
do
	nav.build({}, -128, -128, 128, 128)
	assert(next(nav.shortObstacles())==nil)
	local idle = {members=members,cx=0,cz=0,tx=0,tz=0,s=0,speed=10}
	Bugs.blocks={idle}
	tick()
	tick()
	assert(idle.openRevision==nav.revision() and idle.openX==0)
	nav.add({wall(0,0,10)})
	assert(nav.blocked(0,0) and idle.openRevision~=nav.revision())
	tick()
	assert(idle.tx~=0 or idle.tz~=0, "new wall must displace idle formation")
	nav.trim()
	idle.cx,idle.cz,idle.tx,idle.tz=0,0,0,0
	tick()
	assert(idle.openRevision==nav.revision())
	idle.cx,idle.tx=40,40
	tick()
	assert(idle.openX==40, "new centre must invalidate clear ground")
end
-- A diagonal crossing a tile corner must inspect both side tiles.
nav.build({wall(-2, 2, 1)}, -128, -128, 128, 128)
assert(not nav.open(-20, -20, 20, 20))
assert(not nav.clear(-20, -20, 20, 20))
nav.build({}, -128, -128, 128, 128)
local k = {members=members,cx=0,cz=0,tx=0,tz=30,s=0,speed=10}
Bugs.blocks = {k}
tick()
assert(k.cz == 1 and not k.nav)
nav.add({wall(0,10,60)})
tick()
assert(k.cz == 1 and k.nav.waiting)
k.tx, k.tz = 40, 1
nav.processPending()
tick()
assert(k.cx == 1 and k.cz == 1 and not k.nav.pts)
k.tx, k.tz = 0, 30
tick()
assert(k.nav.waiting)
nav.trim()
nav.processPending()
tick()
assert(k.cz > 1 and not k.nav.pts)
nav.add({wall(0,10,60)})
tick()
k.gone = true
nav.processPending()
assert(not k.nav.pts and not k.nav.waiting)
k.gone = nil
tick()
assert(k.nav.waiting)
nav.reset()
assert(not k.nav.queued and not k.nav.waiting)
nav.build({wall(0,10,60)}, -128, -128, 128, 128)
for i = 1, 150 do
	tick()
	nav.processPending()
	assert(not nav.blocked(k.cx, k.cz))
end
assert(k.cx == 0 and k.cz == 30)
return table.concat(results, "\n")
