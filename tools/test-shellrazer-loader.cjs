// Mocked engine boundary for the real decoder; Studio play test still required.
// npm install --no-save luau-web@1.5.1 && node tools/test-shellrazer-loader.cjs
const fs=require("fs"),{pathToFileURL}=require("url"),path=require("path")
;(async()=>{
 const {LuauState}=await import(pathToFileURL(process.env.LUAU_WEB_PATH || require.resolve('luau-web')))
 const vm=await LuauState.createAsync()
 try {
  const read=f=>fs.readFileSync(path.join(__dirname,'../src/shared/',f+'.luau'),'utf8').replace(/^\uFEFF/,'')
  vm.loadstring(read('Shellrazer'),'Shellrazer',true)
 for(const f of ['WeaponRooms','Armory','../server/Armory','../server/Director','../server/WarTurtle','../server/ShellrazerBattery','../client/WarTurtles.client','../client/Armory.client','../client/ShellrazerCrew','../client/WeaponRoomView'])vm.loadstring(read(f),f,true)
 for (const f of ['../client/Hub','../client/Menu.client','../client/Turtles.client','../server/Turtles','../server/Main.server','../server/AiHeroes','../server/Campaign','../server/Bugs','../server/Arrival','../client/Arrival.client','Warband','TurtleModel','TurtleRun','Arrival'])vm.loadstring(read(f),f,true)
 const prefix='local all = {}\n'+['ShellrazerSpec','ShellrazerJuvenileGeometry','ShellrazerAdultGeometry','ShellrazerBounds','TarantulaBounds','TarantulaMorningGeometry','TarantulaNightGeometry','HogBounds','HogWarBoarGeometry','HogWarthogGeometry','HogBlackPigGeometry','HogSaddlebackGeometry'].map(k=>'all.'+k+' = (function()\n'+read(k)+'\nend)()\n').join('')
  const stub=`
local script={Parent=setmetatable({WaitForChild=function(_,k)return k end},{__index=function(_,k)return k end})}
local require=function(k)return (assert(all[k],k))end
local Vector3={new=vector.create}
local Color3={new=vector.create,fromRGB=vector.create}
local Content={fromObject=function(m)return m end}
local Enum={CollisionFidelity={Box=1,Hull=2},Material={SmoothPlastic=1},CreateContentResult={Success=1}}
local total,faces,live,peak=0,0,0,0
local instances={}
local Instance={}
function Instance.new(class)
 local p={class=class,attributes={}}
 function p:IsA(c)return c==self.class end
 function p:SetAttribute(k,v)self.attributes[k]=v end
 function p:GetAttribute(k)return self.attributes[k] end
 function p:WaitForChild(k)
  for _,child in instances do if child.Parent==self and child.Name==k then return child end end
 end
 function p:Destroy()self.Parent=nil end
 table.insert(instances,p)
 return p
end
local storage=Instance.new("ReplicatedStorage")
local client=false
local run={IsClient=function()return client end}
local assets={}
function assets:CreateEditableMesh()
 assert(not client,"client must not create editable meshes")
 live+=1 peak=math.max(peak,live)
 local m={vertices=0,triangles=0,colors=0,normals=0}
 function m:AddVertex(v)assert(typeof(v)=="vector") self.vertices+=1 return self.vertices end
 function m:SetPosition(id,v)
  assert(id<=self.vertices and typeof(v)=="vector")
  self.low=self.low and vector.min(self.low,v) or v
  self.high=self.high and vector.max(self.high,v) or v
 end
 function m:AddColor(c,a)assert(a==1) self.colors+=1 return self.colors end
 function m:AddTriangle(a,b,c)
  assert(a>0 and a<=self.vertices and b>0 and b<=self.vertices and c>0 and c<=self.vertices)
  assert(a~=b and a~=c and b~=c)
  self.triangles+=1 return self.triangles
 end
 function m:AddNormal()self.normals+=1 return self.normals end
 function m:SetFaceNormals(id,n)assert(id>0 and id<=self.triangles and n[1]<=self.normals)end
 function m:SetFaceColors(id,c)assert(id>0 and id<=self.triangles and c[1]<=self.colors)end
 function m:RemoveUnused()end
 function m:Destroy()live-=1 end
 return m
end
function assets:CreateDataModelContentAsync(m)
 assert(m.vertices>0 and m.triangles>0)
 if m.low then assert(vector.magnitude(m.low+m.high)<.0001,"mesh needs recentering") end
 return Enum.CreateContentResult.Success,{vertices=m.vertices,triangles=m.triangles}
end
function assets:CreateMeshPartAsync(m,opts)
 assert(m.vertices>0 and m.triangles>0 and (opts.CollisionFidelity==1 or opts.CollisionFidelity==2))
 assert(live==0,"editable mesh must be released after baking")
 total+=1 faces+=m.triangles
 return Instance.new("MeshPart")
end
local game={GetService=function(_,n)return assert(({AssetService=assets,RunService=run,ReplicatedStorage=storage})[n],n)end}
local warn=function(...)error(table.concat({...}," "))end
all.Beasts={bounds=table.clone(all.TarantulaBounds)} -- the real one, below, needs CFrames
for key,set in all.HogBounds do all.Beasts.bounds[key]=set end
local function loadBank()
`+read('ShellrazerMeshes')+`
end
local models=loadBank()
local function count(t)local c=0 for _ in t do c+=1 end return c end
assert(count(models.Juvenile)==27 and count(models.Adult)==34)
assert(count(models.TarantulaMorning)==8 and count(models.TarantulaNight)==8)
for key in all.HogBounds do assert(count(models[key])==12) end
assert(total==125 and faces>20840 and peak==1 and live==0)
for key,set in models do
 if all.HogBounds[key] then assert(set.body.attributes.WalkSurface and set.head.attributes.WalkSurface and not set.howdah.attributes.WalkSurface) continue end
 if all.TarantulaBounds[key] then assert(set.body.attributes.WalkSurface and set.tail.attributes.WalkSurface and not set.howdah.attributes.WalkSurface) continue end
 assert(set.body.attributes.WalkSurface and set.neck.attributes.WalkSurface and not set.Rear.attributes.WalkSurface)
 assert(set.shin0.attributes.WalkSurface and set.foot0.attributes.WalkSurface)
 if key=="Juvenile" then assert(set.RearFive.attributes.SectionSize.Y>28) else assert(not set.RearFive) end
 for _,side in {-1,1} do
  assert(set["eye"..side].attributes.SectionSize.X>1.68)
  assert(set["look"..side].attributes.SectionSize.X>.4)
 end
end
client=true
local received=loadBank()
for key,parts in models do
 assert(count(received[key])==count(parts))
 for name,p in parts do assert(received[key][name]==p) end
end
assert(total==125 and live==0)

local V=vector.create
local sin,cos,pi=math.sin,math.cos,math.pi
local mt={}
function mt.__mul(a,b)
 local p=if typeof(b)=="vector" then b else b.pos
 local q=a.pos+a.x*p.X+a.y*p.Y+a.z*p.Z
 if typeof(b)=="vector" then return q end
 return setmetatable({pos=q,x=a*b.x-a.pos,y=a*b.y-a.pos,z=a*b.z-a.pos},mt)
end
local function C(x,y,z)
 return setmetatable({pos=typeof(x)=="vector" and x or V(x or 0,y or 0,z or 0),x=V(1,0,0),y=V(0,1,0),z=V(0,0,1)},mt)
end
local function A(x,y,z)
 local a,b,c=C(),C(),C()
 a.y,a.z=V(0,cos(x),sin(x)),V(0,-sin(x),cos(x))
 b.x,b.z=V(cos(y),0,-sin(y)),V(sin(y),0,cos(y))
 c.x,c.y=V(cos(z),sin(z),0),V(-sin(z),cos(z),0)
 return a*b*c
end

function mt.__add(a,v)
 local t=table.clone(a)
 t.pos+=v
 return t
end
function mt.__index(a,k)
 if k=="Position" then return a.pos end
 if k=="Rotation" then return a+(-a.pos) end
 if k=="ZVector" then return a.z end
 if k=="YVector" then return a.y end
 if k=="Inverse" then return function()
  local b=C()
  b.x=V(a.x.X,a.y.X,a.z.X)
  b.y=V(a.x.Y,a.y.Y,a.z.Y)
  b.z=V(a.x.Z,a.y.Z,a.z.Z)
  return b+(-(b*a.pos))
 end end
end
local CFrame={new=C,Angles=A,lookAt=function(a,b,up)
 local t=C(a)
 t.z=vector.normalize(a-b)
 t.x=vector.normalize(vector.cross(up or V(0,1,0),t.z))
 t.y=vector.cross(t.z,t.x)
 return t
end}
Vector3.zero=V(0,0,0)
Vector3.yAxis=V(0,1,0)
Vector3.zAxis=V(0,0,1)
function CFrame.fromMatrix(p,x,y)
 local m=C(p)
 m.x,m.y,m.z=x,y,vector.cross(x,y)
 return m
end
local oldIndex=mt.__index
function mt.__index(a,k)
 if k=="RightVector" then return a.x end
 if k=="VectorToWorldSpace" then return function(_,v)return a*v-a.pos end end
 if k=="VectorToObjectSpace" then return function(_,v)return V(vector.dot(a.x,v),vector.dot(a.y,v),vector.dot(a.z,v)) end end
 return oldIndex(a,k)
end
Enum.SurfaceType={Smooth=1}
Enum.PartType={Ball=1,Cylinder=2}
for _,parts in received do
 for _,p in parts do
  function p:Clone()
   local obj=table.clone(self)
   function obj:GetDescendants()return {} end
   return setmetatable(obj,{__index=function(t,k) if k=="Position" then return t.CFrame.Position end end})
  end
 end
end
all.Wind=(function() local workspace={GetServerTimeNow=function() return 0 end}
`+read('Wind')+`
end)()
all.ShellrazerMeshes=received
function storage:FindFirstChild()return nil end
storage.Shared=script.Parent
all.Tarantula=(function()
`+read('Tarantula')+`
end)()
all.Hog=(function()
`+read('Hog')+`
end)()
all.HogLengths={`+[...read('Hog').matchAll(/\t(Hog\w+) = \{ \{([^{}]*)\}, \{([^{}]*)\} \}/g)].flatMap(m=>[['arm','cane','hoof'],['ham','shank','trotter']].flatMap((ids,i)=>ids.map((id,k)=>`{"${m[1]}","${id}",${m[2+i].split(',')[5+k]}}`))).join()+`}
all.Beasts=(function()
`+read('Beasts')+`
end)()
local R=(function()
`+read('Shellrazer').replaceAll('v.Magnitude','vector.magnitude(v)').replaceAll('(b-a).Magnitude','vector.magnitude(b-a)').replace('(to-from).Magnitude','vector.magnitude(to-from)').replace('V(delta.X,0,delta.Z).Unit','vector.normalize(V(delta.X,0,delta.Z))').replace('d:Dot(d)','vector.dot(d,d)').replace('V(0,d.Z,-d.Y).Unit','vector.normalize(V(0,d.Z,-d.Y))')+`
end)()
do
 local _,_,rig=R.build(false,nil,false,false,false,true)
 local frames={}
 for i=0,120 do
  rig.pose(C(3146,256,411),frames,i/4,i,1,0,1-math.abs(i-60)/60)
  assert(#frames==#rig.parts and #frames>0)
  for k,p in rig.parts do
   assert(p.ClassName~="MeshPart" and frames[k].pos.Y==frames[k].pos.Y)
  end
 end
 print("Tutorial juvenile: 121 parts-only walk and bridge poses passed")
end
local Rooms=(function()
`+read('../client/ShellrazerRooms')+`
end)()

do
 local Rules=(function()
`+read('WeaponRooms')+`
 end)()
 all.WeaponRooms=Rules
 all.Shellrazer=R
 all.Config={AllyFaction="Telhi",WarTurtle={sizes={["War Turtle"]={cost=1000,most=5},["Baby War Turtle"]={cost=1000}}}}
 storage.Shared=script.Parent
 local Catalog=(function()
`+read('Armory')+`
 end)()
 local item=Catalog.byId.PersonalShellrazer
 assert(item.cost==1000 and item.section=="Hero" and item.aisle=="Creeps")
 assert(table.find(Catalog.sections[1].aisles,item.aisle))

 do
  local hooks={}
  local function player(id)
   local p={UserId=id,Mode="Onslaught",Warband={fortress="Adult Shellrazer",weapons={["Adult Shellrazer"]={Front_Floor1="Shotgun"}}}}
   function p:GetAttribute(k)return self[k] end
   function p:SetAttribute(k,v)self[k]=v end
   return p
  end
  local a,b=player(1),player(2)
  local players={GetPlayers=function()return {a,b} end,PlayerAdded={Connect=function()end}}
  local http={JSONDecode=function(_,w)return w end,JSONEncode=function(_,w)return w end}
  local game={GetService=function(_,k)return ({Players=players,HttpService=http,ReplicatedStorage=storage})[k] end}
  all.Armory=Catalog
  all.Heroes,all.Progression,all.Progress={},{},{}
  all.Remote=function(name)return {OnServerEvent={Connect=function(_,fn)hooks[name]=fn end}} end
  local open=true
  Catalog.canShop=function()return open end
  local store=(function()
`+read('../server/Armory').split('-- "/req 500')[0]+`
   return Armory
  end)()
  local id=item.id
  hooks.ArmoryBuy(a,{id,id})
  assert(not store.personal(a))
  hooks.ArmoryBuy(a,{id})
  local personal=store.personal(a)
  assert(a.Requisition==Catalog.START_REQUISITION-1000 and personal.layout.Front_Floor1=="Shotgun")
  hooks.ArmoryBuy(a,{id})
  assert(a.Requisition==Catalog.START_REQUISITION-1000 and not store.personal(b))
  hooks.ShellrazerEquip(b,personal.name,"Front_Floor1","War Horn")
  hooks.ShellrazerEquip(a,"Elder Shellrazer","Front_Floor1","War Horn")
  assert(personal.layout.Front_Floor1=="Shotgun")
  hooks.ShellrazerEquip(a,personal.name,"Front_Floor1","Machine Gun")
  assert(personal.layout.Front_Floor1=="Machine Gun")
  assert(a.Warband.weapons[personal.name].Front_Floor1=="Shotgun")
  open=false
  hooks.ShellrazerEquip(a,personal.name,"Front_Floor1","")
  assert(personal.layout.Front_Floor1=="Machine Gun")
  open=true
  hooks.ShellrazerEquip(a,personal.name,"Front_Floor1","")
  assert(not next(personal.layout))
  store.reset()
  assert(not store.personal(a) and a.Requisition==Catalog.START_REQUISITION)
  print("Purchase, refitting, ownership isolation and reset passed")
 end
 local clear,shots,events=true,0,0
 local reads,packets,actions=0,0,0
 all.Surfaces={ground=function()return 0 end,clear=function()return clear end}
 all.Remote=function() return {FireAllClients=function(_,data)
  if type(data)=="table" then packets+=1 actions+=#data/4 end
  events+=1
 end} end
 all.Bugs={aimOf=function(b)reads+=1 return b.pos end,shoot=function(s,f,from,aim,target)
  assert(target.hp>0 and f=="Telhi" and s.damage>0 and vector.magnitude(aim-from)>0)
  shots+=1
 end}
 local Battery=(function()
`+read('../server/ShellrazerBattery').replaceAll('delta.Magnitude','vector.magnitude(delta)').replace('delta.Unit','vector.normalize(delta)').replace('Vector2.new(delta.X,delta.Z).Magnitude','vector.magnitude(V(delta.X,0,delta.Z))')+`
 end)()
 for i,name in {"Juvenile Shellrazer","Adult Shellrazer","Elder Shellrazer","Tarantula Morning","Tarantula Night","War Boar","Warthog","Black Cargo Pig","Saddleback Cargo Pig"} do
  local _,_,rig=R.build(i>1,nil,false,i==3,nil,nil,i>3 and name or nil)
  local slots=Rules.slots[name]
  assert(#slots==(({3,7,16})[i] or 7))
  if i==1 then assert(count(rig.floors)==5 and rig.floors.Front_Floor3 and rig.floors.Rear_Floor2) end
  local layout=Rules.defaultLayout(name)
  local saved={[name]=layout}
  assert(not Rules.set(saved,name,"Other","Shotgun"))
  assert(not Rules.set(saved,name,slots[1],"Invalid"))
  assert(Rules.set(saved,name,slots[1],""))
  assert(Rules.set(saved,name,slots[1],"War Horn"))
  assert(count(Rules.clean(saved)[name])==#slots)
  for _,id in slots do assert(rig.floors[id]) end
  local frames={}
  rig.pose(C(),frames,0,0,0,-10,1)
  local tip=10000
  for k,p in rig.parts do
   if p.Name=="BoardingBridge" then
    tip=math.min(tip,(frames[k]*V(p.Size.X/2,p.Size.Y/2,0)).Y)
   end
  end
  assert(math.abs(tip)<.03,"bridge misses ground")
  if i>3 then -- the bridge comes down between the legs, not through one
   local clear=math.huge
   for k,p in rig.parts do
    if p.Name~="BoardingBridge" and p.Name~="Landing" then continue end
    for a=-1,1,.1 do for c=-1,1,.5 do
     local at=frames[k]*V(0,p.Size.Y*a/2,p.Size.Z*c/2)/10
     if p.Name=="Landing" then
      if p.Size.X<50 then continue end
      at=frames[k]*V(p.Size.X*a/2,0,p.Size.Z*c/2)/10
     end
     for j,q in rig.parts do
      local r=({hip=1.4,shin=1.2,foot=.9,arm=2.1,cane=.9,hoof=.9,ham=2.9,shank=.9,trotter=.9})[q.Name]
      if not r then continue end
      local d=at-frames[j].pos/10
      local along=math.clamp(vector.dot(d,frames[j].x),-q.Size.X/20,q.Size.X/20) -- the mesh runs along its x
      clear=math.min(clear,vector.magnitude(d-frames[j].x*along)-r)
     end
    end end
   end
   print(name,"bridge clears the legs by",clear*10,"studs")
   assert(clear>0,"bridge through a leg")
  end
  local t={b={id=1,x=0,z=0,faction="Telhi"},fx=0,fz=-1}
  Battery.fit(t,name,layout)
  assert(#t.code==#slots and t.rate>1)
  local id=slots[2]
  local foe={hp=10,pos=t.geometry[id].pivot+V(0,-40,-20)}
  t.sides={front={{bug=foe}}}
  clear=false
  Battery.step(t,0,true)
  assert(not t.battery[id].target)
  clear=true
  Battery.step(t,1,true)
  assert(t.battery[id].target==foe)
  local beforeDeath=shots -- indirect fire may already have cleared cover
  foe.hp=0
  Battery.step(t,1.5,false)
  assert(shots==beforeDeath)
  foe.hp=10
  Battery.step(t,2,true)
  Battery.step(t,2.5,false)
  assert(shots>beforeDeath and events>shots)
  local n=shots
  Battery.step(t,2.51,true)
  assert(shots==n)
  if i==3 then
   local artillery={}
   for _,floor in slots do artillery[floor]="Artillery Battery" end
   Battery.fit(t,name,artillery)
   t.reserveRange=2000
   local batch={}
   foe.pos=V(0,0,500)
   reads=0
   assert(Battery.ready(t,50))
   Battery.step(t,50,true,batch)
   assert(reads==1 and #batch==64,"one shared aim for sixteen guns")
   Battery.flush(batch)
   assert(not Battery.ready(t,50.4),"trained guns need no search")
   Battery.step(t,50.1,false,batch)
   assert(reads==1)
   t.reserveRange=2100
   Battery.step(t,50.4,false,batch)
   assert(reads==17 and #batch==64,"each shot rechecks aim")
   Battery.flush(batch)
   assert(packets==2 and actions==32 and #batch==0)
   t.reserveRange=nil
   assert(not Battery.ready(t,50.5) and Battery.ready(t,60))
   print("Elder salvo: 1 acquisition read, 16 firing checks, 32 actions batched")
  end
  shots,events=0,0
 end

 do
  local game={GetService=function(_,k) return k=="ReplicatedStorage" and storage or {} end}
  local workspace={BulkMoveTo=function(_,parts,frames)
   assert(#parts==#frames and #parts>0)
   local seen={}
   for n,p in parts do
    assert(not seen[p] and p.Parent and vector.magnitude(frames[n].pos)<1000)
    seen[p]=true
    p.CFrame=frames[n]
   end
  end}
  Enum.BulkMoveMode={FireCFrameChanged=1}
  Enum.Material.Neon=2
  local prev=mt.__index
  function mt.__index(a,k)
   if k=="Lerp" then return function(_,b,t)return b end end
   if k=="PointToObjectSpace" then return function(_,b)return a:Inverse()*b end end
   return prev(a,k)
  end
  local clones=0
  local function flea()
   local m=Instance.new("Model")
   function m:GetDescendants()
    local items={}
    local arm,leg=Instance.new("Model"),Instance.new("Model")
    arm.Name,leg.Name,arm.Parent,leg.Parent="RightArm","RightLeg",self,self
    for i,n in {"Body","Arm","Forearm","Shin","Leg","Hip"} do
     local p=Instance.new("Part")
     p.Name=n p.Parent=if i==1 then self elseif i<4 then arm else leg p.CFrame=C(.5,1,0) p.Size=V(1,1,1) p.Position=p.CFrame.pos
     p.Joint={Position=V(0,.5,0)}
     table.insert(items,p)
    end
    return items
   end
   function m:Clone()clones+=1 return flea() end
   function m:GetExtentsSize()return V(2,4,2) end
   function m:GetScale()return 1 end
   function m:ScaleTo()end
   return m
  end
  all.Heroes={buildModel=function(stats)assert(stats.model=="Flea")return flea() end}
  all.ShellrazerCrew=(function()
`+read('../client/ShellrazerCrew').replace('delta.Magnitude','vector.magnitude(delta)').replace('start:Lerp(finish,','vector.lerp(start,finish,')+`
  end)()
  all.Ui={} -- only the refit screen uses it, which this never opens
  local View=(function()
`+read('../client/WeaponRoomView').replace('direction.Magnitude','vector.magnitude(direction)').replace('hand:Lerp(breech,','vector.lerp(hand,breech,')+`
  end)()
  local _,_,rig=R.build(false,nil,false,false)
  local view=View.mount(rig.floors,rig)
  local layout=Rules.defaultLayout(Rules.defaultName)
  view.update(layout)
  assert(clones==8,"two runners and six crew")
  view.pose()
  for _,weapon in Rules.options do
   layout.Front_Floor1=weapon
   view.update(layout)
   view.action("Front_Floor1",V(20,2,-100),0)
   view.pose()
   view.action("Front_Floor1",V(20,2,-100),2)
   view.pose()
  end
  local queued,frames={},{}
  view.pose(function(p,cf) table.insert(queued,p) table.insert(frames,cf) end)
  workspace:BulkMoveTo(queued,frames)
  view.update({})
  view.pose()
  print("Crew, runner, refit and weapon pose smoke tests passed")
 end
 print("Personal Shellrazer catalog, all sockets, boarding, targeting and fire passed")
end
do
 local model,_,rig=R.build(true,nil,true,true)
 local rooms=Rooms.install(rig,"Elder Shellrazer")
 assert(rooms.Lobby.floor==rig.floors.Keep_Floor1)
 assert(count(rig.floors)==18)
 local bridges,diagonal=0,0
 local found={}
 for i,p in rig.parts do
  found[p.Name]=p
  if p.Name=="Drawbridge" then
   bridges+=1
   if math.abs(p.CFrame.z.X)>.1 and math.abs(p.CFrame.z.Z)>.1 then diagonal+=1 end
  end
 end
 assert(bridges==6 and diagonal==4)
 local jaw,tail=found.jaw,found.tail
 local length=tail.CFrame.Position.Z+tail.Size.X/2-jaw.CFrame.Position.Z+jaw.Size.X/2
 assert(math.abs(length-360)<.001,"Elder length")
 local scale=tail.Size.X/all.ShellrazerBounds.Adult.tail[4]
 assert(math.abs(found.eye1.Size.X/scale-1.692*.68)<.002)
 assert(math.abs(found.eye1.CFrame.Position.Y/scale-13.05)<.002)
 for _,id in {"PortA","PortB","StarboardA","StarboardB"} do
  assert(rig.floors[id.."_Floor1"].part.CFrame.Position.Y<rig.floors.Keep_Floor1.part.CFrame.Position.Y)
 end
 for k=1,3 do
  assert(rig.floors["Keep_Floor"..k].part.Size.X>rig.floors["Keep_Floor"..(k+1)].part.Size.X)
 end
 local frames={}
 for j=0,40 do
  rig.pose(C(),frames,j/4,10*j,1,-10,0)
  assert(#frames==#rig.parts)
 end
 print("Elder",length,"studs",bridges,"bridges",diagonal,"diagonal")
end
do
 all.Config={Turtle=`+read('Config').match(/Turtle = (\{ every = [^}]+\})/)[1]+`}
 local Run=(function()
`+read('TurtleRun').replace('(a - b).Magnitude','vector.magnitude(a-b)').replace('(TurtleRun.at(t).Position - TurtleRun.at(t - T.every).Position).Magnitude','vector.magnitude(TurtleRun.at(t).Position - TurtleRun.at(t - T.every).Position)').replace('a:Lerp(joint,','vector.lerp(a,joint,').replace('joint:Lerp(b,','vector.lerp(joint,b,')+`
 end)()
 Run.selfTest()
 local start,joint,foot=Run.path(Vector3.zero,0)
 local _,_,rig=R.build(false,nil,false,false,true)
 local frames={}
 for _,time in {Run.OPEN,Run.SHUT} do
  local at,d,down=Run.at(time)
  rig.pose(at*A(0,-math.pi/2,0),frames,time,d,0,-10,down)
  local tip=joint
  local leaves=0
  for i,p in rig.parts do
   if p.Name=="BoardingBridge" then
    leaves+=1
    local a=frames[i]*V(-p.Size.X/2,-p.Size.Y/2,0)
    local b=frames[i]*V(-p.Size.X/2,p.Size.Y/2,0)
    assert(vector.magnitude(a-tip)<.001,"gap in juvenile bridge")
    tip=b
   end
  end
  assert(leaves==6 and vector.magnitude(tip-foot)<.001,"ramp misses ground")
 end
 for i=0,100 do
  local p=Run.point(start,joint,foot,i/100)
  assert(math.abs(p.X-19.1)<.001)
  local height=joint.Y*(1-math.max(0,joint.Z-p.Z)/Run.REACH)
  assert(math.abs(p.Y-height)<.001,"troop left ramp")
 end
 print("Delivery",start,joint,foot)
 -- The Conclave's: a tarantula's ramp is where the troops come down, for a delivery (1) and at an attackers' camp (2).
 for name in all.Beasts.kinds do
  for size=1,2 do
   local model,_,rig=R.build(true,nil,false,false,size,nil,name)
   local stop=Run.at(Run.OPEN)
   local base,from,joint,foot=stop*A(0,-math.pi/2,0)*Run.shift(rig.unit,rig.ramp.rear,size),Run.path(Vector3.zero,0)
   if size==2 then
    local at
    at,from,joint,foot=Run.camp(V(300,0,-900),2)
    assert(vector.magnitude(foot-V(300,0,-900))<.001,"the ramp ends at its camp")
    assert(joint.Z<foot.Z and joint.Y>150,"it comes down toward the defenders")
    base=C(at)*(stop*A(0,math.pi,0))*(stop:Inverse()*base)
   end
   local clear=math.huge
   for step=0,20 do
    rig.pose(base,frames,step/4,0,0,-10,step/20)
    local tip,leaves=joint,0
    for i,p in rig.parts do
     if p.Name~="BoardingBridge" then continue end
     leaves+=1
     if step==20 then
      local a=frames[i]*V(-p.Size.X/2,-p.Size.Y/2,0)
      tip=frames[i]*V(-p.Size.X/2,p.Size.Y/2,0)
      if leaves==1 then assert(vector.magnitude(a-joint)<.1,"ramp hinge out of place "..tostring(a).." "..tostring(joint).." size "..size) end
      assert(p.Size.Z>18*size/2+2,"wide enough for the troops")
     end
     if step==0 then continue end
     for a=-1,1,.1 do for c=-1,1,.5 do
      local at=frames[i]*V(0,p.Size.Y*a/2,p.Size.Z*c/2)
      for j,q in rig.parts do
       local r=({hip=1.4,shin=1.2,foot=.9,arm=2.1,cane=.9,hoof=.9,ham=2.9,shank=.9,trotter=.9})[q.Name]
       if not r then continue end
       local d=at-frames[j].pos
       local along=math.clamp(vector.dot(d,frames[j].x),-q.Size.X/2,q.Size.X/2)
       clear=math.min(clear,vector.magnitude(d-frames[j].x*along)-r*rig.unit)
      end
     end end
    end
    if step==20 then assert(leaves==6 and vector.magnitude(tip-foot)<.1,"ramp misses ground") end
   end
   print(name,"size",size,"ramp clears the legs by",clear,"studs")
   assert(clear>0,"ramp through a leg")
  end
 end
end
-- The Conclave's Lobby Beasts: the adult's floors in the adult's places, joints that hold through a walk, planted feet.
local function extent(rig,frames)
 local low,high=math.huge,-math.huge
 for i,p in rig.parts do
  if p.class~="MeshPart" then continue end
  local f,s=frames[i],p.Size
  if p.Name=="hip" or p.Name=="shin" or p.Name=="foot" then s=V(s.X,0,0) end -- a slanted leg's box is longer than the leg
  local half=(math.abs(f.x.Z)*s.X+math.abs(f.y.Z)*s.Y+math.abs(f.z.Z)*s.Z)/2
  low,high=math.min(low,f.pos.Z-half),math.max(high,f.pos.Z+half)
 end
 return high-low
end
for _,bare in {false,true} do
 for name,key in all.Tarantula.kinds do
  local skin=received[key]
  if bare then received[key]=nil end
  local _,_,adult=R.build(true,nil,true)
  local model,_,rig=R.build(true,nil,true,false,nil,nil,name)
  received[key]=skin
  assert(model.Name==name)
  local rooms=Rooms.install(rig,name)
  assert(count(rooms)==5)
  for id,f in adult.floors do
   assert(vector.magnitude(rig.floors[id].part.CFrame.pos-f.part.CFrame.pos)<.001,"a floor moved")
  end
  local T=all.Tarantula
  local frames,old={},nil
  rig.pose(C(),frames,0,0,0,-10)
  assert(#frames==#rig.parts)
  if not bare then
   local own,theirs=extent(rig,frames),{}
   adult.pose(C(),theirs,0,0,0,-10)
   local size=extent(adult,theirs)
   assert(math.abs(own/size-1)<.08,"as long as the adult")
   print(name,"length",own,"adult",size)
  end
  for j=0,300 do
   local walked=j/300*100 -- studs: two strides
   local motions={}
   T.pose(motions,C(0,.05*sin(j),0)*A(.018,0,.029),walked/10,j/20,1)
   local down=0
   local toes={}
   for i=1,5 do
    local k=T.pieces["hipL"..i].scale.Z
    for _,s in {"L","R"} do
     local hip,shin,foot=motions["hip"..s..i],motions["shin"..s..i],motions["foot"..s..i]
     assert(vector.magnitude(hip*V(0,0,-8*k)-shin.pos)<.01,"knee apart")
     assert(vector.magnitude(shin*V(0,0,-9.6*k)-foot.pos)<.01,"ankle apart")
     local toe=foot*V(0,0,-8.206*k)
     assert(toe.Y>.2,"foot under the road")
     if i<5 then
      toes[s..i]=toe
      local before=old and old[s..i]
      if toe.Y<.3*k+.02 then
       down+=1
       if before and before.Y<.3*k+.02 then assert(math.abs(toe.Z-before.Z-1/30)<.01,"foot slid") end
      end
     end
    end
   end
   old=toes
   assert(down>=4,"four feet down")
   rig.pose(C(),frames,j/20,walked,1,-10)
   assert(#frames==#rig.parts)
   for _,f in frames do assert(vector.magnitude(f.pos)<1000) end
  end
 end
end
for _,bare in {false,true} do
 for name,key in all.Hog.kinds do
  local skin=received[key]
  if bare then received[key]=nil end
  local _,_,adult=R.build(true,nil,true)
  local model,_,rig=R.build(true,nil,true,false,nil,nil,name)
  received[key]=skin
  assert(model.Name==name and count(Rooms.install(rig,name))==5)
  for id,f in adult.floors do assert(vector.magnitude(rig.floors[id].part.CFrame.pos-f.part.CFrame.pos)<.001,"a floor moved") end
  local frames,theirs={},{}
  rig.pose(C(),frames,0,0,0,-10)
  adult.pose(C(),theirs,0,0,0,-10)
  if not bare then
   local size=extent(rig,frames)/extent(adult,theirs)
   assert(size>.9 and size<1.12,"about as long as the adult: "..size)
   print(name,"length",extent(rig,frames))
  end
  local old={}
  for j=0,300 do
   local walked,motions=j/300*10,{} -- units: two strides
   all.Hog.pose(motions,C(0,.17*sin(j),0)*A(.018,0,.029),walked,j/20,1,0,-1,name)
   local down=0
   for _,leg in {{"arm","cane","hoof"},{"ham","shank","trotter"}} do
    for _,s in {"L","R"} do
     local upper,lower,foot=motions[leg[1]..s],motions[leg[2]..s],motions[leg[3]..s]
     local function long(id) for _,p in all.HogLengths do if p[1]==key and p[2]==id then return p[3] end end end
     assert(vector.magnitude(upper*V(0,0,-long(leg[1]))-lower.pos)<.01,"knee apart")
     assert(vector.magnitude(lower*V(0,0,-long(leg[2]))-foot.pos)<.02,name.." cannot reach its hoof: "..leg[2])
     local toe=foot*V(0,0,-long(leg[3]))
     assert(toe.Y>-.05,"hoof under the road")
     local before=old[leg[3]..s]
     old[leg[3]..s]=toe
     if toe.Y<.001 then
      down+=1
      if before and before.Y<.001 then assert(math.abs(toe.Z-before.Z-1/30)<.01,"hoof slid") end
     end
    end
   end
   assert(down>=2,"it would fall over")
   rig.pose(C(),frames,j/20,walked*10,1,-10)
   assert(#frames==#rig.parts)
  end
 end
end
local picker=`+read('Warband').match(/FORTRESSES = (\{[^}]+\})/)[1]+`
for name in all.Beasts.kinds do assert(table.find(picker,name),name.." can't be picked") end
print("Hogs: floors, joints and footing passed, with meshes and without")
print("Tarantulas: floors, joints and footing passed, with meshes and without")
for _,fallback in {false,true} do
 for _,adult in {false,true} do
  local key=adult and "Adult" or "Juvenile"
  if fallback then received[key]=nil end
  for _,lobby in {false,true} do
   local _,_,rig=R.build(adult,nil,lobby)
   local frames={}
   local rooms=lobby and Rooms.install(rig,key.." Shellrazer")
   local function idx(p)return assert(table.find(rig.parts,p))end
   local function find(name)
    for i,p in rig.parts do if p.Name==name then return i end end
    error(name)
   end
   local offsets={}
   if lobby then
    assert(count(rooms)==5 and count(rooms.Mail.targets)==2)
    assert(rooms.Lobby.floor==rig.floors.Rear_Floor1)
    if not adult then
     for i,id in {"Lobby","Creeps","Armory","Mail","Bunks"} do
      local f=rooms[id].floor
      assert(f==rig.floors["Rear_Floor"..i])
      assert(math.abs(f.part.CFrame.Position.Y-(15.55+(i-1)*4.76)*5)<.001)
     end
     if not fallback then
      local mesh=rig.parts[find("RearFive")]
      local floor=rooms.Lobby.floor.part
      assert(math.abs(mesh.Size.X-27.1)<.001)
      assert(math.abs(mesh.CFrame.Position.Y-mesh.Size.Y/2-14.01226*5)<.006)
      assert(math.abs(mesh.CFrame.Position.Z-floor.CFrame.Position.Z)<.001)
     end
    end
    for _,room in rooms do
     for _,p in room.targets do
      local f=room.floor.part
      assert(p.Parent==f)
      offsets[idx(p)]={idx(f),f.CFrame:Inverse()*p.CFrame.Position}
     end
    end
    assert(count(offsets)==6)
   end
   local moved=false
   local decks,upper,lower=0,0,0
   for _,p in rig.parts do
    if p.Name=="Deck" and p.CanCollide and p.CFrame.Position.Z>0 and math.abs(p.Size.X-(adult and 33.1 or 24.25))<.001 then decks+=1 end
    if p.Name:match("^hip%d$") then upper+=1 end
    if p.Name:match("^foot%d$") then lower+=1 end
    assert(p.Name~="Ankle")
   end
   if not fallback then assert(upper==4 and lower==4) end
   if lobby then assert(decks==(adult and 4 or 6)) end
   for j=0,120 do
    rig.pose(C(),frames,j/4,j*2,j>0 and 1 or 0,3,j/120)
    assert(#frames==#rig.parts)
    if lobby then
     local f=rooms.Lobby.floor.part
     moved=moved or vector.magnitude(frames[idx(f)].Position-f.CFrame.Position)>.1
     for i,off in offsets do
      assert(vector.magnitude(frames[i].Position-frames[off[1]]*off[2])<.001,"floating prop")
     end
    end
    if not fallback then
     for k=0,3 do
      local i=find("foot"..k)
      local j2=find("shin"..k)
      local ankle=V((k%2==0 and -1 or 1)*(adult and 4.18 or 3.68),1.22,(k<2 and -4.28 or 4.45)-.156)*(adult and 10 or 5)
      local function joint(n)return frames[n]*(rig.parts[n].CFrame:Inverse()*ankle) end
      assert(vector.magnitude(joint(i)-joint(j2))<.001,"paw detached")
     end
    end
    for _,f in frames do assert(vector.magnitude(f.pos)<1000) end
   end
   assert(not lobby or moved,"static lobby")
  end
 end
end
return total,faces,peak
`
  const code=prefix+stub
  try{console.log('Loader test:',await vm.loadstring(code,'Shellrazer loader smoke',true)())}
  catch(e){console.log(code.split('\n')[Number(String(e).match(/:(\d+):/)?.[1])-1]);throw e}
 }finally{vm.destroy()}
})().catch(e=>{console.error(e);process.exitCode=1})
