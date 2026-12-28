// Every gun of the fortress on GlassView shoots: Structures.luau's own arm() and fire(), against a foe at each bearing and distance
// round it, over the map's real solid boxes. Checks what they hit, that no shot starts in or crosses a wall, arcs, and knocked-down batteries.
// npm install --no-save luau-web@1.5.1 && node tools/test-fortress-guns.mjs
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../src/'+f,import.meta.url),'utf8').replaceAll('\r','')
const src=read('server/Structures.luau'),cut=(a,b)=>{const i=src.indexOf(a),j=src.indexOf(b,i);if(i<0||j<0)throw Error('Missing '+a);return src.slice(i,j)}
const map=read('shared/Models/Maps/Onslaught/glasshollow/GlassView outskirts.rbxmx')
const at=map.indexOf('<Item class="Model"><Properties><string name="Name">Fortress1<')
if(at<0) throw Error('no Fortress1')
// the fortress as nested Luau tables
let depth=0,end=at
for(const m of map.slice(at).matchAll(/<Item [^>]*>|<\/Item>/g)){ depth+=m[0]==='</Item>'?-1:1; if(!depth){ end=at+m.index; break } }
const root={kids:[]},stack=[root]
for(const m of map.slice(at,end+7).matchAll(/<Item class="(\w+)">\s*<Properties>(.*?)<\/Properties>|<\/Item>/gs)){
 if(m[0]==='</Item>'){ stack.pop(); continue }
 const p=m[2],n=t=>+p.match(new RegExp(`<${t}>([^<]+)</${t}>`))?.[1],o={cls:m[1],name:p.match(/name="Name">([^<]*)/)[1],kids:[]}
 if(m[1].endsWith('Part')){ o.cf=[...'XYZ'].map(n).concat([0,1,2].flatMap(i=>[0,1,2].map(j=>n(`R${i}${j}`)))); o.size=p.match(/name="size"><X>(.*?)<\/X><Y>(.*?)<\/Y><Z>(.*?)<\/Z>/).slice(1).map(Number); o.solid=o.name==='FortMass'||/CanCollide">true/.test(p)&&o.name!=='FortRoom' }
 stack.at(-1).kids.push(o); stack.push(o)
}
const solids=[],walk=o=>{ if(o.solid) solids.push(`{${[...o.cf,...o.size.map(v=>v/2)]}}`); o.kids.forEach(walk) }
walk(root)
// only what arm() looks at: the Models, and what's in the Heads
const lua=(o,inHead)=>`{cls=${JSON.stringify(o.cls)},Name=${JSON.stringify(o.name)},${o.cf&&inHead?`cf={${o.cf}},`:''}kids={${o.kids.filter(k=>k.cls==='Model'||inHead).map(k=>lua(k,inHead||k.name==='Head')).join(',')}}}`
const state=await LuauState.createAsync()
for(const f of ['server/Structures','shared/Config']) await state.loadstring(read(f+'.luau'),f,true) // compiles
const report=await (await state.loadstring(`
local V={} V.__index=function(a,k) if k=="Magnitude" then return math.sqrt(a.X^2+a.Y^2+a.Z^2) elseif k=="Unit" then local m=a.Magnitude return V.new(a.X/m,a.Y/m,a.Z/m) end return V[k] end
function V.new(x,y,z) return setmetatable({X=x,Y=y,Z=z},V) end
V.__add=function(a,b) return V.new(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end V.__sub=function(a,b) return V.new(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
V.__mul=function(a,s) return V.new(a.X*s,a.Y*s,a.Z*s) end V.__eq=function(a,b) return a.X==b.X and a.Y==b.Y and a.Z==b.Z end
function V.Dot(a,b) return a.X*b.X+a.Y*b.Y+a.Z*b.Z end function V.Cross(a,b) return V.new(a.Y*b.Z-a.Z*b.Y,a.Z*b.X-a.X*b.Z,a.X*b.Y-a.Y*b.X) end
local Vector3=V
local CF={} CF.__index=CF CF.__mul=function(c,v) return c.Position+c.r*v.X+c.u*v.Y+c.b*v.Z end
local function frame(p,r,u,b) return setmetatable({Position=p,r=r,u=u,b=b,LookVector=b*-1},CF) end
function CF.PointToObjectSpace(c,p) local d=p-c.Position return V.new(d:Dot(c.r),d:Dot(c.u),d:Dot(c.b)) end
local CFrame={lookAt=function(a,to) local b=(a-to).Unit local r=V.new(0,1,0):Cross(b).Unit return frame(a,r,b:Cross(r),b) end}
local solids={${solids.join(',')}}
local function blocked(a,b) -- the stretch from a to b, against each box
 local d=b-a
 for _,s in solids do
  local lo,hi=0,1
  for i=0,2 do
   local ax,ay,az=s[4+i],s[7+i],s[10+i]
   local o=(a.X-s[1])*ax+(a.Y-s[2])*ay+(a.Z-s[3])*az
   local v=d.X*ax+d.Y*ay+d.Z*az
   if math.abs(v)<1e-9 then if math.abs(o)>s[13+i] then lo=2 break end
   else local p,q=(-s[13+i]-o)/v,(s[13+i]-o)/v lo=math.max(lo,math.min(p,q)) hi=math.min(hi,math.max(p,q)) end
   if lo>hi then break end
  end
  if lo<=hi then return true end
 end
 return false
end
local Surfaces={clear=function(a,b) local u=(b-a).Unit*0.5 return not blocked(a+u,b-u) end,projectileCover=function(a,b) return blocked(a,b) or nil end}
local Item={} Item.__index=Item
function Item:IsA(c) return self.cls==c end function Item:GetChildren() return self.kids end
function Item:FindFirstChild(n) for _,k in self.kids do if k.Name==n then return k end end return nil end
function Item:GetDescendants(out) out=out or {} for _,k in self.kids do table.insert(out,k) k:GetDescendants(out) end return out end
function Item:PivotTo(c) self.turn=c end function Item:GetPivot() return self.turn or self.PrimaryPart.CFrame end
local function wake(o,parent) setmetatable(o,Item) o.Parent=parent if o.cf then local c=o.cf o.CFrame=frame(V.new(c[1],c[2],c[3]),V.new(c[4],c[7],c[10]),V.new(c[5],c[8],c[11]),V.new(c[6],c[9],c[12])) o.Position=o.CFrame.Position end for _,k in o.kids do wake(k,o) end return o end
local fortress=wake(${lua(root.kids[0],false)})
local clock=0
local os={clock=function() return clock end}
local ALLY,clash="Telhi",false
local shots={}
local Bugs={blocks={},list={},regiments={},aimOf=function(b) return b.p end}
function Bugs.shoot(stats,_,from,aim) table.insert(shots,{stats=stats,from=from,aim=aim}) end
local turrets={}
local T=${read('shared/Config.luau').match(/Turret = (\{.*?\})/)[1]}
${cut('local MG =','local ART =')}
${cut('local ART =','local function objective')}
${cut('local function muzzlesOf','-- A watchtower\'s own dome')}
${cut('-- The fortress\'s own guns','-- Where a structure of')}
local walls={}
for _,g in fortress.kids do if g.Name:match("^Breakable") then walls[g]={hp=1200} end end
arm(fortress,walls)
local all=turrets
local out={}
local function foeAt(bearing,far,y) return {hp=1,faction="Swarm",stats={},p=V.new(-40+math.sin(bearing)*far,y or -14.5,222+math.cos(bearing)*far)} end
local function try(t,foe) foe.x,foe.z=foe.p.X,foe.p.Z Bugs.list={foe} turrets={t} shots={} for _=1,2 do if not shots[1] then t.ready=0 clock+=10 fire() end end return shots[1] end -- a go for each barrel
local ring=table.create(36,0)
for i,t in all do
 local name,hits,nearest,farthest=t.head.Parent.Name,0,math.huge,0
 assert(#t.muzzles>=1,name.." has no muzzle")
 for b=0,35 do local seen=false
  for _,far in {75,95,120,150,180} do
   local foe=foeAt(math.rad(b*10),far)
   local shot=try(t,foe)
   if shot then
    hits+=1 seen=true
    local flat=math.sqrt((foe.x-t.at.X)^2+(foe.z-t.at.Z)^2) nearest,farthest=math.min(nearest,flat),math.max(farthest,flat)
    assert(shot.from~=t.at,name.." fires from its middle")
    if not t.mate then assert((t.head.turn*t.muzzles[1]-t.at).Magnitude>1) end
    if not t.stats.lob then
     assert(not blocked(t.at,shot.from),name.." has its barrel in a wall")
     assert(Surfaces.clear(shot.from,shot.aim),name.." shoots through a wall")
     assert((shot.from-t.at).Unit:Dot((shot.aim-t.at).Unit)>0.9,name.." isn't pointing at its target")
    end
    if t.arc then assert(((foe.x-t.at.X)*t.front.X+(foe.z-t.at.Z)*t.front.Z)/flat>=t.arc-1e-6,name.." turned past its arc") end
   end
  end
  if seen and not t.stats.lob then ring[b+1]+=1 end
 end
 table.insert(out,string.format("%-18s %s hits %3d/180 at %3.0f..%3.0f",name,if t.stats.lob then "shell" else "gun  ",hits,nearest,farthest))
 assert(hits>0,name.." never fires: "..table.concat(out,"\\n"))
end
-- a knocked-down battery stops, and shoots again once it's back up
local broken=0
for _,t in all do
 local wall=walls[t.head.Parent.Parent]
 if wall then
  local foe for b=0,35 do for _,far in {75,95,120,150} do foe=foe or (function() local f=foeAt(math.rad(b*10),far) return try(t,f) and f end)() or nil end end
  wall.hp=0 assert(not try(t,foe),"a fallen gun fires") wall.hp=1200 assert(try(t,foe),"a rebuilt gun doesn't") broken+=1
 end
end
assert(broken==14,broken.." guns on breakable parts")
clash=true assert(not try(all[1],foeAt(0,95))) clash=false
table.insert(out,"guns that reach the ground at each 10 degrees: "..table.concat(ring," "))
table.insert(out,#all.." guns armed, all fire")
return table.concat(out,"\\n")`,'guns',true))()
console.log(String([report].flat()[0]))
