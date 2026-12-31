-- Paired formations at point-blank range. Only the combat part of Blocks.think is timed.
-- RULES
local B, F = {hitShare=0.6}, {files=10,spacing=5}
local THINK, CONTACT, LANCHESTER_CAP = 0.5, 11, 600
local Blocks = {}
local Mounds = {fallen=function() end}
local _G, Bugs = {}, {blocks={}, volleys={}}
local Traits = {exposed=function() return 1 end}
local function old()
	-- BEFORE
end
local function current()
	-- AFTER
end
local types = {}
for i = 1, 8 do
	types[i] = {hp=25+i, damage=5+i, attackCooldown=1+i/10, light=i%3, heavy=i%4,
		ap=i%2, ranged=i%3==0, range=100}
end
for i = 1, 15000 do
	local k = {id=i, s=0, cx=(i+1)//2*12, cz=i%2*8, members={}}
	for j = 1, 20 do
		k.members[j] = {hp=0, stats=types[1], kind=1}
	end
	Bugs.blocks[i] = k
end
local function reset(mode)
	table.clear(Bugs.volleys)
	for i, k in Bugs.blocks do
		local kind = if mode == "uniform" then 1 else (i*3+i//11)%8+1
		local stats = types[kind]
		k.target = Bugs.blocks[if i%2==1 then i+1 else i-1]
		k.ranged, k.band, k.fight = stats.ranged, if mode == "near" then 4 else 5, nil
		k.dirty = mode ~= "uniform" and i%7==0
		k.hasLive = mode == "near" and i%10==0
		for j,m in k.members do
			m.stats, m.kind = stats, kind
			m.hp = if k.dirty and (j==1 or j==7) then 0 else stats.hp
			m.live, m.killed = k.hasLive, nil
		end
	end
end
local function measure(step, pass, now)
	local started = os.clock()
	local pending = step(pass, now)
	return (os.clock()-started)*1000, pending
end
local expected = buffer.create(300000*8)
local times, volleys = {}, {}
local function trial(build, mode, verify)
	reset(mode)
	local step = build()
	local start, pending = measure(step, 1, 0)
	assert((pending == 0) == (mode=="near"))
	for i,k in Bugs.blocks do
		assert((k.fight == nil) == (mode=="near"))
		local time = if k.fight then k.fight.time else -1
		if verify then assert(time==times[i]) else times[i]=time end
		if mode=="mixed" and i%13==0 then k.target=nil end
	end
	local finish, left = measure(step, 2, if mode=="near" then 0.5 else 601)
	assert(left==0)
	for i,k in Bugs.blocks do
		for j,m in k.members do
			local offset = ((i-1)*20+j-1)*8
			local value = if m.killed then -1 else m.hp
			if verify then assert(buffer.readf64(expected,offset)==value)
			else buffer.writef64(expected,offset,value) end
		end
	end
	if verify then
		assert(#volleys==#Bugs.volleys)
		for i,v in Bugs.volleys do
			for key,x in v do assert(volleys[i][key]==x) end
		end
	else
		volleys = table.clone(Bugs.volleys)
	end
	return start, finish
end
-- A subset breaks contact before the first deadline. End the rest later,
-- with new casualties on both sides and some leaders gone.
local function interrupted(build, verify)
	reset("mixed")
	local step = build()
	step(1, 0)
	for i,k in Bugs.blocks do
		if (i-1)//2%3 == 0 then k.target = nil end
		if i%5==0 then
			k.members[2].hp = 0
			k.dirty = true
		end
	end
	step(2, 0.25)
	for _,k in Bugs.blocks do k.target = nil end
	step(3, 0.5)
	assert(step(4, 601) == 0)
	for i,k in Bugs.blocks do
		assert(not k.fight)
		for j,m in k.members do
			local offset = ((i-1)*20+j-1)*8
			if verify then assert(buffer.readf64(expected,offset)==m.hp)
			else buffer.writef64(expected,offset,m.hp) end
		end
	end
end
local out = {}
for _,mode in {"uniform","mixed","near"} do
	local a,b,c,d = {},{},{},{}
	for i=1,5 do
		a[i],b[i]=trial(old,mode,false)
		c[i],d[i]=trial(current,mode,true)
	end
	for _,list in {a,b,c,d} do table.sort(list) end
	table.insert(out,string.format("%s: first %.2f -> %.2f ms, second %.2f -> %.2f ms",mode,a[3],c[3],b[3],d[3]))
end
interrupted(old, false)
interrupted(current, true)
return table.concat(out,"\n")
