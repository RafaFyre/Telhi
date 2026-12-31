// npm install --no-save luau-web@1.5.1 && node tools/test-drill-scene.mjs [parts.json]
// Builds the tutorial's camp (DrillScene.luau) without Studio and plays its scenes: nothing errors, nothing solid stands in the walk
// or in the Shellrazer's ramp, and 200 recruits turn up. parts.json (optional) gets every part, to draw.
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const state=await LuauState.createAsync()
const dir=process.env.DRILL_SRC
const read=(f)=>fs.readFileSync(dir?dir+'/'+f.split('/')[1]+'.luau':new URL('../src/'+f+'.luau',import.meta.url),'utf8')
const spec=fs.readFileSync(new URL('../src/shared/ShellrazerSpec.luau',import.meta.url),'utf8')
const out=await state.loadstring(`
local V={} local Vm={}
function V.new(x,y,z) return setmetatable({X=x or 0,Y=y or 0,Z=z or 0},Vm) end
Vm.__index=function(a,k)
 if k=="Magnitude" then return math.sqrt(a.X^2+a.Y^2+a.Z^2) end
 if k=="Unit" then return a/a.Magnitude end
 if k=="Lerp" then return function(p,q,t) return p+(q-p)*t end end
 error("Vector3 has no "..tostring(k))
end
Vm.__add=function(a,b) return V.new(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end
Vm.__sub=function(a,b) return V.new(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
Vm.__mul=function(a,b) if type(a)=="number" then a,b=b,a end if type(b)=="number" then return V.new(a.X*b,a.Y*b,a.Z*b) end return V.new(a.X*b.X,a.Y*b.Y,a.Z*b.Z) end
Vm.__div=function(a,b) return a*(1/b) end
Vm.__unm=function(a) return a*-1 end
V.yAxis,V.zAxis,V.xAxis,V.zero,V.one=V.new(0,1,0),V.new(0,0,1),V.new(1,0,0),V.new(),V.new(1,1,1)
local function dot(a,b) return a.X*b.X+a.Y*b.Y+a.Z*b.Z end
local function cross(a,b) return V.new(a.Y*b.Z-a.Z*b.Y,a.Z*b.X-a.X*b.Z,a.X*b.Y-a.Y*b.X) end
local F={} local Fm={}
local function frame(p,r,u,b) return setmetatable({Position=p,r=r,u=u,b=b},Fm) end
function F.new(x,y,z) return frame(if type(x)=="table" then x else V.new(x,y,z),V.xAxis,V.yAxis,V.zAxis) end
local function turn(f,v) return f.r*v.X+f.u*v.Y+f.b*v.Z end
local methods={
 VectorToWorldSpace=turn,
 Inverse=function(f) local function row(k) return V.new(f.r[k],f.u[k],f.b[k]) end
  local x,y,z=row("X"),row("Y"),row("Z") -- transposed: the columns are the rows
  local g=frame(V.zero,V.new(f.r.X,f.u.X,f.b.X),V.new(f.r.Y,f.u.Y,f.b.Y),V.new(f.r.Z,f.u.Z,f.b.Z))
  g.Position=-turn(g,f.Position) return g end,
}
methods.ToObjectSpace=function(f,g) return f:Inverse()*g end
methods.PointToObjectSpace=function(f,p) return f:Inverse()*p end
Fm.__index=function(f,k)
 if methods[k] then return methods[k] end
 if k=="Rotation" then return frame(V.zero,f.r,f.u,f.b) end
 if k=="LookVector" then return -f.b end
 if k=="RightVector" then return f.r end
 error("CFrame has no "..tostring(k))
end
Fm.__mul=function(f,g) if getmetatable(g)==Vm then return f.Position+turn(f,g) end return frame(f.Position+turn(f,g.Position),turn(f,g.r),turn(f,g.u),turn(f,g.b)) end
Fm.__add=function(f,v) return frame(f.Position+v,f.r,f.u,f.b) end
function F.Angles(x,y,z)
 local c,s=math.cos,math.sin
 local X=frame(V.zero,V.xAxis,V.new(0,c(x),s(x)),V.new(0,-s(x),c(x)))
 local Y=frame(V.zero,V.new(c(y),0,-s(y)),V.yAxis,V.new(s(y),0,c(y)))
 local Z=frame(V.zero,V.new(c(z),s(z),0),V.new(-s(z),c(z),0),V.zAxis)
 return X*Y*Z
end
function F.lookAt(a,b)
 local back=(a-b).Unit
 assert(back.X==back.X,"lookAt with nowhere to look")
 local up=if math.abs(back.Y)>.999 then V.zAxis else V.yAxis
 local right=cross(up,back).Unit
 return frame(a,right,cross(back,right),back)
end
local Vector3,CFrame=V,F
local color={Lerp=function(a) return a end}
local Color3={fromRGB=function(r,g,b) return {R=r,G=g,B=b,Lerp=function(a,b2,t) return {R=a.R+(b2.R-a.R)*t,G=a.G+(b2.G-a.G)*t,B=a.B+(b2.B-a.B)*t} end} end}
local Enum=setmetatable({},{__index=function(_,a) return setmetatable({},{__index=function(_,b) return b end}) end})
local all={}
local Instance={new=function(class)
 local p={ClassName=class,IsA=function(_,k) return k=="BasePart" end,Destroy=function(self) self.gone=true end,Play=function() end,FindFirstChild=function() return nil end,ClearAllChildren=function() end,Clone=function(self) return table.clone(self) end,GetPivot=function() return CFrame.new() end}
 table.insert(all,p) return p
end}
local Random={new=function(seed) math.randomseed(seed) return {NextNumber=function(_,a,b) return (a or 0)+math.random()*((b or 1)-(a or 0)) end} end}
local rootPart={Position=V.new(0,3,0)}
local cam={CFrame=CFrame.new()}
local workspace={CurrentCamera=cam,BulkMoveTo=function() end}
local pending={}
local clock=0
local os={clock=function() return clock end}
local busy=false
local task={spawn=function(f) table.insert(pending,coroutine.create(f)) end,wait=function() if busy then coroutine.yield() end return .1 end}
local function run(n) -- the loops that go on by themselves, n turns of each
 for _=1,n do
  clock+=.1
  for i=#pending,1,-1 do
   busy=true
   local ok,err=coroutine.resume(pending[i])
   busy=false
   assert(ok,err)
   if coroutine.status(pending[i])=="dead" then table.remove(pending,i) end
  end
 end
end
local actors={}
local Heroes={byId={ace={},captain={}},buildModel=function()
 local head={Name="Head",Position=V.new(0,4,0),Color=1,Size=V.one,IsA=function() return false end}
 local m={pivot=CFrame.new(0,2,0)}
 m.GetPivot=function() return m.pivot end
 m.PivotTo=function(_,cf) m.pivot=cf assert(cf.Position.X==cf.Position.X) end
 m.GetDescendants=function() return {} end
 m.FindFirstChild=function() return head end
 m.Destroy=function() end
 table.insert(actors,m) return m
end}
local Spec=(function() ${spec} end)()
local Config={DrillOrigin=V.new(3000,256,1500)}
local ramped
local Turtle={build=function() local part={} return {},nil,{parts={part},pose=function(cf,frames,_,_,_,_,drop) frames[1]=cf ramped=drop end} end}
local mods={}
local RS={Shared={Heroes=Heroes,ShellrazerSpec=Spec,Config=Config,Shellrazer=Turtle}}
local script={Parent=RS.Shared}
local function require(m) return m end
RS.Shared.DrillCamp=(function() ${read('shared/DrillCamp')} end)()
local Camp=RS.Shared.DrillCamp
local game={GetService=function(_,n) return if n=="ReplicatedStorage" then RS else {AddItem=function() end} end,Players={LocalPlayer={Character={PrimaryPart=rootPart}}}}
local make=(function() ${read('client/DrillScene')} end)()
local world={Parent=true}
local shots=0
local function clear() local d=cam.CFrame.Position-Config.DrillOrigin assert(d.Y>0,"the camera is under the ground") shots+=1 end
local scene=make(world,function() end,function(_,f) for i=0,8 do f(i/8) clear() end end)
assert(#actors==200,"199 recruits and the sergeant, not "..#actors)
assert(scene.target.Position==nil and (scene.target.CFrame.Position-Camp.at(Camp.target,3)).Magnitude<1,"your target")
run(60)
scene.lead({280,490},Camp.lane) run(300)
assert((actors[200].pivot.Position-Camp.at(Camp.lane)).Magnitude<4,'the sergeant leads the way')
local solid={}
for _,p in all do if p.CanCollide==true and p.Size then table.insert(solid,p) end end
-- What a point of radius r, h tall, would stand in.
local function blocked(at,r,h)
 for _,p in solid do
  if p.Shape=="Ball" then
   if (p.CFrame.Position-at).Magnitude<p.Size.X/2 then return p end
   continue
  end
  local q=p.CFrame:PointToObjectSpace(at+V.new(0,h/2,0))
  local s=p.Size/2
  if math.abs(q.X)<s.X+r and math.abs(q.Y)<s.Y+h/2-.3 and math.abs(q.Z)<s.Z+r then return p end
 end
end
local function walk(name,path)
 for i=2,#path do
  local a,b=Camp.at(path[i-1]),Camp.at(path[i])
  local n=math.ceil((b-a).Magnitude)
  for k=0,n do
   local at=a:Lerp(b,k/n)
   local p=blocked(at,1.2,5)
   if p then error(string.format("%s: a %s stands in the way at %.0f, %.0f",name,p.Name,at.X-2600,1800-at.Z)) end
  end
 end
end
walk("the lessons",{Camp.spawn,{280,490},{300,490},{328,516},{356,490},{384,516},{412,490},{440,516},{468,490},{496,516},{524,490},{550,445},Camp.lane,{590,434},{655,438},Camp.range,{665,425},{698,386},Camp.yard,{618,330},{605,240},{575,214},Camp.track,Camp.finish,{655,438},Camp.range,{665,480}})
walk("the hero",{{195,116},{262,118},{430,30},{428,58}})
scene.arrive() run(3)
assert(#pending==0,'the exercises stop for the parade')
local r=Spec.ramp
local crossing=0
for k=0,60 do -- the ramp, 12 wide, from its hinge to the ground
 local t=k/60
 local cf=CFrame.new(Camp.at({Camp.gate[1],-66+96*t},r.surface*r.scale*(1-t)))
 for _,x in {-7,0,7} do
  local p=blocked(cf*V.new(x,.4,0),.5,6)
  assert(not p,"in the ramp's way: "..(p and p.Name or ""))
 end
end
scene.introduce({}) assert(ramped==1)
scene.arena()
local inner=0
for i,m in actors do
 local p=m.pivot.Position
 local d=((p.X-scene.ring.X)^2+(p.Z-scene.ring.Z)^2)^.5
 if d>55 and d<90 then inner+=1 end
 assert(p.X<1e5)
end
assert(inner==200,inner.." of 200 watch Trevor")
scene.depart() assert(ramped==0)
local n=0
local rows={}
for _,p in all do
 if p.Size and p.CFrame then
  n+=1
  local c,s,f=p.Color,p.Size,p.CFrame
  local o=f.Position-Config.DrillOrigin
  if type(c)=="table" then table.insert(rows,string.format('["%s","%s",%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%d,%d,%d]',p.Name,if p.ClassName=="WedgePart" then "Wedge" elseif p.Name=="Pine" then "Pine" else p.Shape or "Block",s.X,s.Y,s.Z,o.X,o.Y,o.Z,f.r.X,f.r.Y,f.r.Z,f.u.X,f.u.Y,f.u.Z,f.b.X,f.b.Y,f.b.Z,c.R,c.G,c.B)) end
 end
end
return n.."|["..table.concat(rows,",").."]"
`,'Drill scene',true)()
const [n,json]=String(out[0]??out).split('|')
if(process.argv[2])fs.writeFileSync(process.argv[2],json)
console.log('Passed: the camp builds ('+n+' parts), its walk and the ramp are clear, and all its scenes play')
state.destroy()
