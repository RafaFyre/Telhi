// The Fungal Incursion's own ground (FungalGround.luau): its layout and hills, on both sizes of battle map.
// npm install --no-save luau-web@1.5.1 && node tools/test-fungal-ground.mjs
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../src/'+f+'.luau',import.meta.url),'utf8').replaceAll('\r','')
const hills=read('shared/Hills')
const state=await LuauState.createAsync()
for(const f of ['server/World','server/District','server/Director','server/FungalGround','shared/Hills','shared/StandIns','client/BattleBackground.client','client/DistrictScenery']) state.loadstring(read(f),f,true) // compiles
await state.loadstring(`
local any any=setmetatable({},{__index=function() return any end,__call=function() return any end})
local Vector3={new=function(x,y,z) return vector.create(x or 0,y or 0,z or 0) end}
local Color3={fromRGB=function() local c={} c.Lerp=function() return c end return c end}
local Enum=setmetatable({},{__index=function(_,k) return setmetatable({},{__index=function(_,n) return k.."."..n end}) end})
-- Only where things are, not how they're turned.
local cf={} cf.__index=cf cf.__mul=function(a,b) return setmetatable({p=a.p+b.p},cf) end
local CFrame={new=function(x,y,z) return setmetatable({p=if type(x)=="vector" then x else vector.create(x,y,z)},cf) end,Angles=function() return setmetatable({p=vector.zero},cf) end}
CFrame.lookAt=function(a) return CFrame.new(a) end CFrame.identity=CFrame.new(0,0,0)
local made
local Instance={new=function(class) local o={ClassName=class,kids={},attrs={}}
 function o:SetAttribute(k,v) self.attrs[k]=v end
 function o:GetChildren() local l={} for _,p in made do if p.Parent==self then table.insert(l,p) end end return l end
 function o:PivotTo(at) self.at=at.p for _,p in self:GetChildren() do p.CFrame=at*p.CFrame end end
 table.insert(made,o) return o end}
local Random={new=function(n) local r=n*7919%2147483646+1 local function f() r=r*48271%2147483647 return r/2147483647 end
 return {NextNumber=function(_,a,b) return if a then a+f()*(b-a) else f() end,NextInteger=function(_,a,b) return a+math.floor(f()*(b-a+1)) end} end}
local Hills={} local BYTE=35
${hills.slice(hills.indexOf('function Hills.write'),hills.indexOf('-- The same for a map'))}
local storage={Shared={Hills=Hills}} local game={GetService=function() return storage end}
local function require(m) return m end
made={}
local Generator=(function()
${fs.readFileSync(new URL('../plugins/ClumpTool/Generator.luau',import.meta.url),'utf8').replaceAll('\r','').replaceAll('.Magnitude','.x').split('for seed = 1, 3 do -- self-check')[0]}
return Generator
end)()
local shared=game:GetService().Shared
shared.ClumpGenerator=Generator
local Fungal=(function()
${read('server/FungalGround').replace('(b - a).Magnitude','vector.magnitude(b - a)')}
end)()
assert(Fungal.has("fungal") and Fungal.has("fungalheart") and not Fungal.has(nil) and not Fungal.has("cinderveil"))
local worst
for _,wide in {2048,2400} do
 for _,id in {"fungal","fungalheart"} do
  local size=Vector3.new(wide,2,wide)
  local list,n=Fungal.sites(id,size),{homes=0,giant=0}
  for i,s in list do
   local k=if s.kind=="giant" then "giant" else "homes" n[k]+=1
   assert(math.abs(s.x)+s.r<wide/2 and math.abs(s.z)+s.r<wide/2,"inside the map")
   assert(math.sqrt(s.x^2+s.z^2)>=s.r+100 and math.sqrt(s.x^2+(s.z+590)^2)>=s.r+65,"off the ways in")
   assert(math.abs(s.x)>=s.r+60 or s.z<-700 or s.z>340,"nothing tall where they fly in")
   for j=1,i-1 do local o=list[j] assert((s.x-o.x)^2+(s.z-o.z)^2>=(s.r+o.r)^2,"nothing in anything else") end
  end
  if id=="fungal" then assert(n.homes>=26 and n.giant>=38,"a village") else assert(n.giant>=110 and n.giant>n.homes*10,"mostly fungus: "..n.giant) end
  local at=Hills.read(Fungal.hills(id,size),Vector3.new(0,0,0))
  local lo,hi,steep=99,-99,0
  for x=-wide/2,wide/2-16,16 do for z=-wide/2,wide/2,16 do
   local y=at(x,z) lo,hi=math.min(lo,y),math.max(hi,y) steep=math.max(steep,math.abs(at(x+16,z)-y)/16)
  end end
  assert(lo>=0 and hi>8 and hi<44 and steep<1,"walkable hills: "..steep)
  assert(at(wide/2,0)==0 and at(0,-wide/2)==0,"flat at the edge")
  for a=0,7 do for _,c in {{0,0,100},{0,-590,60}} do -- (server/Incursion.luau: open)
   assert(math.abs(at(c[1]+math.cos(a*math.pi/4)*c[3],c[2]+math.sin(a*math.pi/4)*c[3])-at(c[1],c[2]))<=2,"level to land on")
  end end
  if wide==2048 then -- stand it up, with the real homes
   made={}
   local stalks,caps=0,0
   storage.Shared.StandIns={mushroom=function(m,c,w)
    assert(m=="folder" and w>0 and c.p.y>-10) caps+=1
    local function p() return {CFrame=c,Clone=function() return Instance.new("Part") end} end
    return setmetatable({},{__newindex=function(_,k,v) if k=="CanCollide" and v then stalks+=1 end end}),p()
   end}
   Hills.of=function() return at end
   local ground={Size=size}
   Fungal.build("folder",{Ground=ground},id)
   local mats,clumps,paint=0,0,{}
   for _,o in made do
    if o.Name=="Road" then mats+=1 paint[o.Material]=true assert(o.Transparency==1 and not o.CanCollide and not o.CanQuery and o.Material~=ground.Material) end
    if o.ClassName=="Model" then
     clumps+=1 assert(o.Parent=="folder")
     local s for _,q in list do if math.abs(q.x-o.at.x)+math.abs(q.z-o.at.z)<0.01 then s=q end end
     for _,p in o:GetChildren() do if p.Name=="Home" then
      local far=math.sqrt((p.CFrame.p.x-s.x)^2+(p.CFrame.p.z-s.z)^2)+math.sqrt(p.Size.x^2+p.Size.z^2)/2
      worst=math.max(worst or -99,far-s.r)
     end end
    end
   end
   assert(ground.Material and clumps==n.homes and stalks==n.giant,"all of it stands")
   assert(worst<=4,"homes stay near the level ground: "..worst)
   print(id,#made.." parts of homes, warts and paint",caps.." mushrooms",("homes reach %.0f past their spots"):format(worst))
   worst=nil
  end
  print(id,wide,n.homes.." clumps of homes",n.giant.." giants",("hills to %.1f, steepest %.2f"):format(hi,steep))
 end
end
`,'fungal ground',true)()
state.destroy()
