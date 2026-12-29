-- Compare isolated module instances so the battle's grid and search budget stay intact.
if not game:GetService("RunService"):IsStudio() then return end
local server = script.Parent
local before = require(server.OldNav)
local after = require(server.Server.Nav:Clone())
local wall = {cf=CFrame.new(0,5,0),size=Vector3.new(240,10,8)}
local function batch(nav)
	local routes = {}
	local start = os.clock()
	for j=1,24 do
		nav.tick()
		routes[j] = assert(nav.path(j*3-36,-80,36-j*2,80))
	end
	return (os.clock()-start)*1000, routes
end
task.wait(22)
local old, new = {{},{}}, {{},{}}
for round=1,12 do
	local boxes = if round%2==0 then {wall} else {}
	for _,nav in {before,after} do
		nav.build(boxes,-200,-160,200,160)
	end
	local a,b,x,y
	if round%4<2 then
		a,x=batch(before)
		b,y=batch(after)
	else
		b,y=batch(after)
		a,x=batch(before)
	end
	for i,path in x do
		assert(#path==#y[i])
		for k,v in path do assert(v==y[i][k]) end
	end
	print("TELHIROUTE",round,a,b)
	local scenario = round%2+1
	table.insert(old[scenario],a)
	table.insert(new[scenario],b)
	task.wait(0.2)
end
local function median(samples)
	table.sort(samples)
	return (samples[3]+samples[4])/2
end
for i,label in {"wall","open"} do
	print("TELHIROUTE matched",label,6*24,median(old[i]),median(new[i]))
end
