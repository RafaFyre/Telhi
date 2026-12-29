local Rooms = {}
Rooms.options = {"War Horn", "Artillery Battery", "Machine Gun", "Flak Cannon", "Shotgun"}
Rooms.slots = {}
for tier, name in {"Juvenile Shellrazer","Adult Shellrazer","Elder Shellrazer"} do
	local slots = {}
	Rooms.slots[name] = slots
	local function tower(id, count)
		for i=1,count do table.insert(slots,id.."_Floor"..i) end
	end
	tower("Front",tier==3 and 3 or 2)
	tower("Rear",tier==3 and 3 or 1)
	if tier==2 then
		for _,id in {"PortA","PortB","StarboardA","StarboardB"} do tower(id,1) end
	elseif tier==3 then
		tower("Keep",2)
		for _,id in {"PortA","PortB","StarboardA","StarboardB"} do tower(id,2) end
	end
end

for name in require(script.Parent.Beasts).kinds do Rooms.slots[name]=Rooms.slots["Adult Shellrazer"] end -- they carry the adult's towers

Rooms.defaultName="Juvenile Shellrazer"
function Rooms.defaultLayout(name)
	local layout={}
	for i,id in Rooms.slots[name] do
		layout[id]=Rooms.options[({2,3,5,4})[(i-1)%4+1]]
	end
	return layout
end

function Rooms.set(loadouts, name, floor, weapon)
	local slots = Rooms.slots[name]
	if not slots or typeof(floor)~="string" or not table.find(slots,floor) then return false end
	if weapon~="" and not table.find(Rooms.options,weapon) then return false end
	local layout = loadouts[name] or {}
	if (layout[floor] or "")==weapon then return false end
	layout[floor] = weapon~="" and weapon or nil
	loadouts[name] = next(layout) and layout or nil
	return true
end

function Rooms.clean(saved)
	local result = {}
	if typeof(saved)=="table" then
		for name,slots in Rooms.slots do
			local layout = saved[name]
			if typeof(layout)=="table" then
				for _,floor in slots do Rooms.set(result,name,floor,layout[floor]) end
			end
		end
	end
	return result
end
-- A common firing pivot for the server and the moving client decks.
function Rooms.mount(floor)
	local socket=floor.socket
	local width=socket:GetAttribute("ClearWidth")
	local scale=math.min(width/10,socket:GetAttribute("ClearHeight")/6,2)
	local yaw=if floor.group:match("^Port") then math.pi/2 elseif floor.group=="Front" then 0
		elseif floor.group=="Rear" then math.pi else -math.pi/2
	return CFrame.new(socket.Position)*CFrame.Angles(0,yaw,0)*CFrame.new(0,0,-width/2+scale),scale
end

Rooms.stats={
	["Artillery Battery"]={damage=60,ap=4,range=230,cooldown=4,shell=4,shellSpeed=200,splash=8,lob=true,length=6},
	["Machine Gun"]={damage=8,ap=1,range=145,cooldown=.48,shell=1,shellSpeed=280,length=5},
	["Flak Cannon"]={damage=24,ap=2,range=180,cooldown=1.6,shell=2,shellSpeed=260,splash=5,blast=true,length=4},
	Shotgun={damage=44,ap=2,range=100,cooldown=2,shell=2,shellSpeed=245,splash=6,length=3.2},
}
return Rooms
