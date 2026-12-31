// War flags: whatever order the strips come in, the cloth starts at its pole, stays in one piece, waves, and streams downwind (Wind.luau), whoever carries it.
// npm install --no-save luau-web@1.5.1 && node tools/test-flag.mjs
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../src/'+f,import.meta.url),'utf8').replaceAll('\r','')
const state=await LuauState.createAsync()
for(const f of ['client/BugAnim.client','client/BugView','client/Wind.client','server/Abilities'])state.loadstring(read(f+'.luau'),f,true) // compiles
const wind=read('client/Wind.client.luau')
const nums=s=>[...s.matchAll(/>([-\d.e]+)</g)].map(x=>x[1]).join(',')
const yaw=+read('client/BugView.luau').match(/local CLOTH_YAW = (\S+)/)[1] // the far-view frames'
for(const name of ['Ant Captain','Ant Banner Bearer','Bee Banner Bearer','Pillbug','Outpost']){ // the Pillbug's is all one piece; the Outpost's flies over the building, a Band to each strip
	const file=name==='Outpost'?read('shared/Models/Outpost.rbxmx').split('Name">Flag<')[1].split('<Item class="Model">')[0]:read(`shared/Models/Bugs/${name}.rbxmx`)
	const parts=file.split(/(?=<Item class=)/).flatMap(item=>{ // (properties come in any order)
		const n=item.match(/<string name="Name">(Banner|Band|Pole|Mark)<\/string>/)
		return n?[`part("${n[1]}",{${nums(item.match(/<CoordinateFrame name="CFrame">(.*?)<\/CoordinateFrame>/s)[1])}},V(${nums(item.match(/<Vector3 name="size">(.*?)<\/Vector3>/s)[1])}))`]:[]
	})
	console.log(name,await state.loadstring(`
local VM={} local function V(x,y,z) return setmetatable({X=x,Y=y,Z=z},VM) end
VM.__add=function(a,b) return V(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end VM.__sub=function(a,b) return V(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
VM.__mul=function(a,k) return V(a.X*k,a.Y*k,a.Z*k) end
local function dot(a,b) return a.X*b.X+a.Y*b.Y+a.Z*b.Z end
local function cross(a,b) return V(a.Y*b.Z-a.Z*b.Y,a.Z*b.X-a.X*b.Z,a.X*b.Y-a.Y*b.X) end
VM.__index=function(a,k) if k=="Magnitude" then return math.sqrt(dot(a,a)) elseif k=="Unit" then return a*(1/a.Magnitude) elseif k=="Dot" then return dot end end
local Vector3={new=V,zero=V(0,0,0)}
local C={} local function F(p,x,y,z) return setmetatable({Position=p,XVector=x,YVector=y,ZVector=z},C) end
local function spin(c,v) return c.XVector*v.X+c.YVector*v.Y+c.ZVector*v.Z end
C.__mul=function(a,b) if getmetatable(b)==VM then return a.Position+spin(a,b) end return F(a*b.Position,spin(a,b.XVector),spin(a,b.YVector),spin(a,b.ZVector)) end
C.__add=function(a,v) return F(a.Position+v,a.XVector,a.YVector,a.ZVector) end
function C.PointToObjectSpace(a,p) return C.VectorToObjectSpace(a,p-a.Position) end
function C.VectorToObjectSpace(a,v) return V(dot(a.XVector,v),dot(a.YVector,v),dot(a.ZVector,v)) end
C.__index=function(a,k) if k=="Rotation" then return F(V(0,0,0),a.XVector,a.YVector,a.ZVector) end return C[k] end
function C.ToObjectSpace(a,b) local function un(v) return V(dot(a.XVector,v),dot(a.YVector,v),dot(a.ZVector,v)) end return F(un(b.Position-a.Position),un(b.XVector),un(b.YVector),un(b.ZVector)) end
local X,Y,Z=V(1,0,0),V(0,1,0),V(0,0,1)
local CFrame={identity=F(V(0,0,0),X,Y,Z),new=function(x,y,z) return F(V(x,y,z),X,Y,Z) end,
 Angles=function(_,a) return F(V(0,0,0),V(math.cos(a),0,-math.sin(a)),Y,V(math.sin(a),0,math.cos(a))) end,
 fromMatrix=function(p,x,y) x=x.Unit y=(y-x*dot(x,y)).Unit return F(p,x,y,cross(x,y)) end}
local function part(n,c,size) local f=F(V(c[1],c[2],c[3]),V(c[4],c[7],c[10]),V(c[5],c[8],c[11]),V(c[6],c[9],c[12]))
 return {Name=n,Size=size,CFrame=f,Position=f.Position,IsA=function(_,c) return c=="BasePart" end,FindFirstChildOfClass=function() return nil end} end
local kids={${parts.join(',')}}
local pole for _,p in kids do pole=pole or p.Name=="Pole" and p end
local m={IsA=function(_,c) return c=="Model" end,GetChildren=function() return kids end,FindFirstChild=function() return pole end,GetScale=function() return 1 end,GetAttribute=function() return ${name==='Outpost'?2.5:'nil'} end}
local clock=0
local Wind=(function() local Vector3,workspace={new=V},{GetServerTimeNow=function() return clock end} ${read('shared/Wind.luau')}
end)()
local Flag=(function() local Vector3,Enum,game,require={new=V,zero=V(0,0,0)},{CameraType={Custom=1}},{GetService=function() return {Shared={Wind=Wind}} end},function(w) return w end ${read('client/Flag.luau')}
end)()
do -- once round, at an even pace
 local was=Wind.direction()
 for t=1,300 do clock=t local d=Wind.direction() assert(math.abs(d.Magnitude-1)<1e-9 and (d-was).Magnitude<0.03,"slowly") was=d end
 clock=75 assert((Wind.direction()-V(-1,0,0)).Magnitude<1e-9 and math.abs(Wind.yaw()-math.pi/2)<1e-9)
end
-- how far a flag streams off the wind, flat, over a whole wave
local function astray(flag,space)
 local sum=V(0,0,0)
 for i=0,7 do
  local parts,at={},{}
  Flag.pose(flag,space,i/8*2*math.pi/6,0,parts,at)
  local s=flag.strips[#flag.strips]
  local d=at[table.find(parts,s.part)].Position-(space*flag.hoist).Position
  sum+=V(d.X,0,d.Z)
 end
 return math.acos(math.min(1,dot(sum.Unit,Wind.direction())))
end
local function spun(a) return F(V(3,1,-8),V(math.cos(a),0,-math.sin(a)),Y,V(math.sin(a),0,math.cos(a))) end
do -- your own is unseen while it's over the middle of your screen, and only then
 VM.__div=function(a,k) return a*(1/k) end
 local flag={hoist=CFrame.identity} local cam={CameraType=1,FieldOfView=70,ViewportSize={X=1600,Y=900},CFrame=CFrame.identity} -- looking down -Z
 local cloth={Size=V(1,4,0.1)} local mark={Size=V(1,1,0.1)}
 local function see(x,y,z) Flag.keepClear(flag,cam,CFrame.new(0,0,-10),{{},cloth,mark},{false,CFrame.new(x,y,z),CFrame.new(x,y,z)},2) return cloth.LocalTransparencyModifier~=1 and mark.LocalTransparencyModifier~=1 end
 assert(see(0,9,-10) and cloth.LocalTransparencyModifier==nil,"over his head")
 assert(not see(0,0,-6),"right in front")
 assert(not see(0,5,-10),"not back yet: it would flicker") assert(see(0,6,-10),"back again") assert(see(0,5,-10),"and stays")
 assert(not see(0,4,-5),"over the top of the screen, but close") assert(see(0,9,-10))
 assert(see(0,0,6),"behind the camera") assert(see(-9,0,-10),"off to the side")
 assert(not see(0,0,-6)) cam.CameraType=2 assert(see(0,0,-6),"the Strategic View")
end
local ONE=${name==='Pillbug'}
do
 local flag=Flag.new(m,CFrame.identity)
 for t=0,300,37 do clock=t for a=0,6 do
  local off=astray(flag,spun(a)) assert(off<0.3,"off the wind: "..off) -- (a leaning pole takes it a little off)
 end end
 if ${name==='Outpost'} then
  local parts,at={},{} Flag.pose(flag,CFrame.identity,0.3,0,parts,at)
  assert(#flag.strips==18 and #parts==36,"every piece of it")
  for i=1,36,2 do assert(parts[i].Name=="Banner" and parts[i+1].Name=="Band" and at[i]==at[i+1],"the stripe stays on the cloth") end
 end
 do -- lowered on its pole (Carnage.client): the same flag, that much further down
  local parts,up,down={},{},{} Flag.pose(flag,CFrame.identity,1,0,parts,up) Flag.pose(flag,CFrame.new(0,-50,0),1,0,{},down)
  for i,c in up do assert((c.Position-V(0,50,0)-down[i].Position).Magnitude<1e-6,"it only comes down") end
 end
 if ONE then
  local parts,at={},{} Flag.pose(flag,CFrame.identity,0,0,parts,at)
  assert(#parts==1+#flag.marks and parts[1].Name=="Banner")
  local reach=at[1].Position-pole.Position
  local rest=flag.strips[1].part.Position-pole.Position
  assert(math.abs(reach.Magnitude-rest.Magnitude)<0.05,"off its pole")
  return "ok, in one piece"
 end
 if ${name.endsWith('Bearer')} then
  local x=flag.hoist.XVector assert(math.abs(math.atan2(-x.X,-x.Z)-(${yaw}))<0.01,"BugView's CLOTH_YAW isn't this flag's")
 end
end
do
 local render,calls=nil,0
 local RunService={PreRender={Connect=function(_,fn) render=fn end}}
 local task={wait=function() end}
 local Enum={BulkMoveMode={FireCFrameChanged=1}}
 local os={clock=function() return .5 end}
 local workspace={CurrentCamera={CFrame={Position=CFrame.identity.Position,LookVector=V(0,0,-1)}}}
 local oldIndex=C.__index
 C.__index=function(a,k)
  if k=="X" or k=="Y" or k=="Z" then return a.Position[k] end
  return oldIndex(a,k)
 end

 ${wind.slice(wind.indexOf('local FAR'),wind.indexOf('local function plant'))}
 function workspace:BulkMoveTo(list,poses)
  calls+=1
  assert(#list==12 and #poses==12)
  for i,p in list do
   local b=banners[p.owner]
   local r=b.top:ToObjectSpace(p.CFrame)
   local x,z=cloth(b,r.Y,.5)
   assert(z>=0,"into the wall")
   assert((poses[i].Position-b.top*V(r.X+x,r.Y,r.Z+z)).Magnitude<1e-7)
  end
 end
 render()
 for _,offset in {0,40,900} do
  local children={}
  local model={HasTag=function()return true end,IsDescendantOf=function()return true end,GetChildren=function()return children end}
  for x=1,3 do for y=1,2 do
   local f=CFrame.new(offset+x,y,0)
   table.insert(children,{owner=model,Name="Banner",CFrame=f,Position=f.Position,Size=V(1,1,1),IsA=function()return true end})
  end end
  add(model)
  assert(#banners[model].rows==2)
 end
 render() render()
 assert(calls==2,"one move per active frame")
 C.__index=oldIndex
end
-- how far a point is off the pole's line (a cylinder's length is its X)
local function off(p) local d=p-pole.Position return (d-pole.CFrame.XVector*dot(d,pole.CFrame.XVector)).Magnitude end
local worst=0
for try=1,40 do
 for i=#kids,2,-1 do local j=math.random(i) kids[i],kids[j]=kids[j],kids[i] end
 local flag=Flag.new(m,CFrame.identity)
 assert(${name==='Outpost'?'#flag.strips==18':'#flag.strips==9 and #flag.marks>0'})
 local seen={}
 for _,now in {0,0.3,0.7} do
  local parts,at={},{}
  Flag.pose(flag,CFrame.identity,now,try,parts,at)
  assert(#parts==${name==='Outpost'?36:9}+#flag.marks and #at==#parts)
  local edge
  for i,p in parts do if p.Name=="Banner" then
   local h=p.Size.X/2-0.02*${name==='Outpost'?2.5:1}
   local a,b=at[i]*V(-h,0,0),at[i]*V(h,0,0)
   if edge then assert((a-edge).Magnitude<1e-6,"cloth torn") else worst=math.max(worst,off(a)) end
   edge=b
  end end
  local on for i,p in parts do if p==flag.on then on=i end end
  for i,p in parts do if p.Name=="Mark" then -- the emblem goes with the strip it lies on
   assert((at[on]:ToObjectSpace(at[i]).Position-flag.on.CFrame:ToObjectSpace(p.CFrame).Position).Magnitude<1e-3,"emblem left its strip")
  end end
  table.insert(seen,at[on].Position)
 end
 assert((seen[1]-seen[2]).Magnitude+(seen[2]-seen[3]).Magnitude>0.05,"it doesn't wave")
end
assert(worst<${name==='Outpost'?0.315:0.15},"cloth off its pole: "..worst)
return "ok, cloth at most "..math.floor(worst*1000)/1000 .." studs from the pole's middle"
`,name,true)())
}
