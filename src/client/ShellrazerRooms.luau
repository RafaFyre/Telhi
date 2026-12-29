-- Each room names a real deck socket. Coordinates below are in studs
-- on the deck surface, so furniture, prompts and riders share its pose.
local Rooms = {}
local layouts = {
	["Juvenile Shellrazer"] = {
		Lobby="Rear_Floor1", Creeps="Rear_Floor2", Armory="Rear_Floor3",
		Mail="Rear_Floor4", Bunks="Rear_Floor5",
	},
	["Elder Shellrazer"] = {
		Lobby="Keep_Floor1", Creeps="Rear_Floor1", Bunks="Keep_Floor2",
		Armory="Front_Floor1", Mail="Keep_Floor3",
	},
	["Adult Shellrazer"] = {
		Lobby="Rear_Floor1", Creeps="Rear_Floor2", Bunks="Rear_Floor3",
		Armory="Keep_Floor1", Mail="Keep_Floor2",
	},
}
for name in require(game:GetService("ReplicatedStorage").Shared.Beasts).kinds do layouts[name]=layouts["Adult Shellrazer"] end -- they carry the adult's towers
local V,C,rgb=Vector3.new,CFrame.new,Color3.fromRGB
local plank,beam,iron=rgb(167,99,49),rgb(92,52,30),rgb(55,62,67)
local paper,brass,red=rgb(247,218,153),rgb(232,166,62),rgb(161,49,35)

function Rooms.install(rig,name)
	local rooms={}
	for id,socket in layouts[name] do
		local floor=assert(rig.floors[socket],socket)
		local room={floor=floor,targets={}}
		rooms[id]=room
		local half=floor.socket:GetAttribute("ClearWidth")/2
		local back=half-1.4
		local function prop(label,size,x,y,z,color,solid)
			local p=Instance.new("Part")
			p.Name,p.Size,p.Color=label,size,color
			p.Anchored,p.CanCollide,p.CanTouch=true,solid==true,false
			p.CanQuery=p.CanCollide
			p.Material=Enum.Material.Concrete
			rig.mount(floor,p,C(x,y,z))
			return p
		end
		if id=="Lobby" then
			prop("War table",V(6,.48,9),0,3,0,beam,true)
			for _,x in {-2.4,2.4} do
				for _,z in {-3.8,3.8} do
					prop("Table leg",V(.55,2.8,.55),x,1.4,z,plank,true)
				end
			end
			room.targets["Open map"]=prop("Battle map",V(5.4,.1,8.3),0,3.29,0,paper)
			for i,at in {{-1,-3},{1,-1},{-.6,1},{1.3,2.4}} do
				prop("Map marker",V(.45,.55,.45),at[1],3.61,at[2],i<3 and red or iron)
			end
		elseif id=="Creeps" then
			for k=-1,1 do
				local z=k*5.5
				prop("Pen",V(4,.4,4.6),back-1.4,.2,z,beam,true)
				local top=prop("Pen cap",V(4,.4,4.6),back-1.4,4.4,z,plank,true)
				for _,x in {back-3.1,back+.3} do
					for j=-2,2 do
						prop("Bars",V(.16,3.8,.16),x,2.3,z+j,iron)
					end
				end
				prop("Carapace",V(2,1.6,2.7),back-1.4,1.2,z,red)
				if k==0 then room.targets.Warband=top end
			end
			prop("Warband banner",V(.18,5,4),back+.6,7.4,0,rgb(52,86,166))
		elseif id=="Armory" then
			prop("Rack",V(1,.5,11),back,3.6,0,beam,true)
			prop("Rack base",V(1.6,.45,11),back,.23,0,beam,true)
			for z=-4,4,2 do
				prop("Blade",V(.25,4,.48),back-.6,2.4,z,rgb(162,176,184))
				prop("Guard",V(.4,.22,1.3),back-.6,4.5,z,brass)
				prop("Grip",V(.25,1,.25),back-.6,5,z,beam)
			end
			prop("Block",V(3,2,3),3,1,2,beam,true)
			room.targets["Weapon rooms"]=prop("Anvil",V(2.2,1.25,4),3,2.62,2,iron,true)
		elseif id=="Mail" then
			prop("Mail cabinet",V(2,6,11),back,3,-1,beam,true)
			for row=0,2 do
				for col=-2,2 do
					local z=col*2-1
					local p=prop("Letter drawer",V(.3,1.65,1.86),back-1.1,1+row*1.9,z,plank)
					prop("Label",V(.1,.4,.9),back-1.29,1+row*1.9,z,paper)
					if row==1 and col==0 then room.targets.Factions=p end
				end
			end
			prop("Writing desk",V(4,3,6),-3,1.5,4,beam,true)
			room.targets.Lore=prop("Chronicle",V(2,.45,3),-3,3.23,4,red)
			prop("Pages",V(1.9,.12,2.8),-3,3.51,4,paper)
		elseif id=="Bunks" then
			for _,z in {-4.8,4.8} do
				for _,y in {1.2,5.2} do
					local bed=prop("Bunk",V(4,.7,8),back-1.5,y,z,red,true)
					prop("Pillow",V(3.5,.4,1.6),back-1.5,y+.55,z-2.8,paper)
					if z<0 and y==1.2 then room.targets["Choose hero"]=bed end
				end
				for _,x in {back-3.4,back+.4} do
					for _,dz in {-3.8,3.8} do prop("Bedpost",V(.35,6,.35),x,3,z+dz,beam,true) end
				end
			end
		end
	end
	return rooms
end
return Rooms
