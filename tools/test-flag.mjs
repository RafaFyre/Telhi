// War flags: whatever order the strips come in, the cloth starts at its pole, stays in one piece, and waves.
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
for(const name of ['Ant Captain','Ant Banner Bearer','Bee Banner Bearer']){
	const parts=[...read(`shared/Models/Bugs/${name}.rbxmx`).matchAll(/<string name="Name">(Banner|Pole|Mark)<\/string>(.*?)<Vector3 name="size">(.*?)<\/Vector3>/gs)]
		.map(([,n,mid,size])=>`part("${n}",{${nums(mid.match(/<CoordinateFrame name="CFrame">(.*?)<\/CoordinateFrame>/s)[1])}},V(${nums(size)}))`)
	console.log(name,await state.loadstring(`
local VM={} local function V(x,y,z) return setmetatable({X=x,Y=y,Z=z},VM) end
VM.__add=function(a,b) return V(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end VM.__sub=function(a,b) return V(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
VM.__mul=function(a,k) return V(a.X*k,a.Y*k,a.Z*k) end
local function dot(a,b) return a.X*b.X+a.Y*b.Y+a.Z*b.Z end
local function cross(a,b) return V(a.Y*b.Z-a.Z*b.Y,a.Z*b.X-a.X*b.Z,a.X*b.Y-a.Y*b.X) end
VM.__index=function(a,k) if k=="Magnitude" then return math.sqrt(dot(a,a)) elseif k=="Unit" then return a*(1/a.Magnitude) end end
local Vector3={new=V}
local C={} local function F(p,x,y,z) return setmetatable({Position=p,XVector=x,YVector=y,ZVector=z},C) end
local function spin(c,v) return c.XVector*v.X+c.YVector*v.Y+c.ZVector*v.Z end
C.__mul=function(a,b) if getmetatable(b)==VM then return a.Position+spin(a,b) end return F(a*b.Position,spin(a,b.XVector),spin(a,b.YVector),spin(a,b.ZVector)) end
C.__add=function(a,v) return F(a.Position+v,a.XVector,a.YVector,a.ZVector) end
C.__index=function(a,k) if k=="Rotation" then return F(V(0,0,0),a.XVector,a.YVector,a.ZVector) end return C[k] end
function C.ToObjectSpace(a,b) local function un(v) return V(dot(a.XVector,v),dot(a.YVector,v),dot(a.ZVector,v)) end return F(un(b.Position-a.Position),un(b.XVector),un(b.YVector),un(b.ZVector)) end
local X,Y,Z=V(1,0,0),V(0,1,0),V(0,0,1)
local CFrame={identity=F(V(0,0,0),X,Y,Z),new=function(x,y,z) return F(V(x,y,z),X,Y,Z) end,
 Angles=function(_,a) return F(V(0,0,0),V(math.cos(a),0,-math.sin(a)),Y,V(math.sin(a),0,math.cos(a))) end,
 fromMatrix=function(p,x,y) x=x.Unit y=(y-x*dot(x,y)).Unit return F(p,x,y,cross(x,y)) end}
local function part(n,c,size) local f=F(V(c[1],c[2],c[3]),V(c[4],c[7],c[10]),V(c[5],c[8],c[11]),V(c[6],c[9],c[12]))
 return {Name=n,Size=size,CFrame=f,Position=f.Position,IsA=function() return true end,FindFirstChildOfClass=function() return nil end} end
local kids={${parts.join(',')}}
local pole for _,p in kids do pole=pole or p.Name=="Pole" and p end
local m={GetChildren=function() return kids end,FindFirstChild=function() return pole end,GetScale=function() return 1 end}
local Flag=(function() ${read('client/Flag.luau')}
end)()
do
 local render,calls=nil,0
 local RunService={PreRender={Connect=function(_,fn) render=fn end}}
 local task={wait=function() end}
 local Enum={BulkMoveMode={FireCFrameChanged=1}}
 local os={clock=function() return .5 end}
 local workspace={CurrentCamera={CFrame=CFrame.identity}}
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
 assert(#flag.strips==9 and #flag.marks>0)
 local seen={}
 for _,now in {0,0.3,0.7} do
  local parts,at={},{}
  Flag.pose(flag,CFrame.identity,now,try,parts,at)
  assert(#parts==9+#flag.marks and #at==#parts)
  local edge
  for i,p in parts do if p.Name=="Banner" then
   local h=p.Size.X/2-0.02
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
assert(worst<0.15,"cloth off its pole: "..worst)
return "ok, cloth at most "..math.floor(worst*1000)/1000 .." studs from the pole's middle"
`,name,true)())
}
