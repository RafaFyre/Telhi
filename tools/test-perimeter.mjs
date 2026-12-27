// Both versions of GlassView's perimeter walls, on the game's own Surfaces, Nav, Climb, Routes and Tactics: everyone can walk in by the
// gates and only there, each segment's flat holds a whole block, and the General's shooters go up by the ramps and stand on it.
// npm install --no-save luau-web@1.5.1 && node tools/test-perimeter.mjs
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../src/'+f,import.meta.url),'utf8').replaceAll('\r','')
const mod=f=>read(f+'.luau')
const maps='shared/Models/'
// every part in a model file: its name, frame and size, and whether it collides; dx dy dz: what's taken off
const parts=(text,[dx,dy,dz]=[0,0,0])=>[...text.matchAll(/<Item class="(?:Part|CornerWedgePart)"[^>]*>\s*<Properties>([\s\S]*?)<\/Properties>/g)].map(([,p])=>{
 const cf=p.match(/name="CFrame">([\s\S]*?)<\/CoordinateFrame/)[1],size=p.match(/name="size">([\s\S]*?)<\/Vector3/i)[1],n=(s,t)=>+s.match(new RegExp(`<${t}>([^<]+)<`))[1]
 return {name:p.match(/name="Name">([^<]*)/)[1],solid:/CanCollide">true/.test(p),cf:[n(cf,'X')-dx,n(cf,'Y')-dy,n(cf,'Z')-dz,...[0,1,2].flatMap(i=>[0,1,2].map(j=>n(cf,`R${i}${j}`)))],size:[...'XYZ'].map(t=>n(size,t))}
})
const map=read(maps+'Maps/Onslaught/glasshollow/GlassView outskirts.rbxmx'),TOP=[-49,-16.0043,-142] // the middle of its Ground's top
const item=name=>{ const at=map.indexOf(`<string name="Name">${name}<`),from=map.lastIndexOf('<Item ',at); let d=0; for(const m of map.slice(from).matchAll(/<Item [^>]*>|<\/Item>/g)){ d+=m[0]==='</Item>'?-1:1; if(!d) return map.slice(from,from+m.index+7) } }
const fortress=parts(item('Fortress1'),TOP),stash=parts(item('FoodStash'),TOP)[0]
const config=mod('shared/Config').replaceAll(/--.*/g,'').replace('BLOCK_SIZE = 200','').replaceAll('BLOCK_SIZE','200')
const field=config.slice(config.search(/\bField = \{/)).match(/^Field = \{[\s\S]*?\n\t\}/)[0] // the real block sizes
const lua=p=>`{Name=${JSON.stringify(p.name)},CanCollide=${p.solid},c={${p.cf}},s={${p.size}}}`
const dump=process.argv.includes('dump')
const run=async version=>{
 const text=read(maps+`Walls/GlassView outskirts/${version}.rbxmx`),walls=parts(text)
 for(const [what,n] of [['Perimeter segment',8],['Perimeter gate',4],['Perimeter corner',version==='Corner towers'?0:4],['Tower ',4],['Watchtower turret',4],['Blast Door',4]]){
  const found=text.split(`<Item class="Model"><Properties><string name="Name">${what}`).length-1
  if(found!==n) throw Error(`${version}: ${found} of ${what}, not ${n}`)
 }
 const state=await LuauState.createAsync()
 try{ return String([await (await state.loadstring((s=>(dump&&fs.writeFileSync(process.env.TEMP+'/perimeter.luau',s),s))(`
local V={} V.__index=function(a,k) if k=="Magnitude" then return math.sqrt(a.X*a.X+a.Y*a.Y+a.Z*a.Z) elseif k=="Unit" then local m=math.sqrt(a.X*a.X+a.Y*a.Y+a.Z*a.Z) return V.new(a.X/m,a.Y/m,a.Z/m) end return V[k] end
function V.new(x,y,z) return setmetatable({X=x or 0,Y=y or 0,Z=z or 0},V) end
V.__add=function(a,b) return V.new(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end V.__sub=function(a,b) return V.new(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end V.__unm=function(a) return V.new(-a.X,-a.Y,-a.Z) end
V.__mul=function(a,b) if type(a)=="number" then a,b=b,a end if type(b)=="number" then return V.new(a.X*b,a.Y*b,a.Z*b) end return V.new(a.X*b.X,a.Y*b.Y,a.Z*b.Z) end
V.__div=function(a,s) return V.new(a.X/s,a.Y/s,a.Z/s) end V.__eq=function(a,b) return a.X==b.X and a.Y==b.Y and a.Z==b.Z end
function V.Dot(a,b) return a.X*b.X+a.Y*b.Y+a.Z*b.Z end function V.Cross(a,b) return V.new(a.Y*b.Z-a.Z*b.Y,a.Z*b.X-a.X*b.Z,a.X*b.Y-a.Y*b.X) end
function V.Lerp(a,b,t) return a+(b-a)*t end
V.zero,V.one,V.xAxis,V.yAxis,V.zAxis=V.new(),V.new(1,1,1),V.new(1),V.new(0,1),V.new(0,0,1)
local Vector3=V
local C={} C.__index=function(c,k) if k=="LookVector" then return -c.ZVector elseif k=="X" or k=="Y" or k=="Z" then return c.Position[k] elseif k=="Rotation" then return C.make(V.zero,c.XVector,c.YVector,c.ZVector) elseif k=="RightVector" then return c.XVector elseif k=="UpVector" then return c.YVector end return C[k] end
function C.make(p,x,y,z) return setmetatable({Position=p,XVector=x,YVector=y,ZVector=z},C) end
function C.VectorToWorldSpace(c,v) return c.XVector*v.X+c.YVector*v.Y+c.ZVector*v.Z end
function C.VectorToObjectSpace(c,v) return V.new(v:Dot(c.XVector),v:Dot(c.YVector),v:Dot(c.ZVector)) end
function C.PointToWorldSpace(c,v) return c.Position+c:VectorToWorldSpace(v) end
function C.PointToObjectSpace(c,v) return c:VectorToObjectSpace(v-c.Position) end
C.__mul=function(a,b) if getmetatable(b)==V then return a:PointToWorldSpace(b) end return C.make(a:PointToWorldSpace(b.Position),a:VectorToWorldSpace(b.XVector),a:VectorToWorldSpace(b.YVector),a:VectorToWorldSpace(b.ZVector)) end
C.__add=function(a,v) return C.make(a.Position+v,a.XVector,a.YVector,a.ZVector) end
C.__eq=function(a,b) return a.Position==b.Position and a.XVector==b.XVector and a.YVector==b.YVector and a.ZVector==b.ZVector end
local CFrame={fromMatrix=function(p,x,y,z) return C.make(p,x,y,z or x:Cross(y)) end}
function CFrame.new(x,y,z,a,b,c,d,e,f,g,h,i) if type(x)=="table" then x,y,z=x.X,x.Y,x.Z end
 if not a then a,b,c,d,e,f,g,h,i=1,0,0,0,1,0,0,0,1 end return C.make(V.new(x,y,z),V.new(a,d,g),V.new(b,e,h),V.new(c,f,i)) end
function CFrame.Angles(x,y,z) local function r(c,s,k) return if k==1 then CFrame.new(0,0,0,1,0,0,0,c,-s,0,s,c) elseif k==2 then CFrame.new(0,0,0,c,0,s,0,1,0,-s,0,c) else CFrame.new(0,0,0,c,-s,0,s,c,0,0,0,1) end
 return r(math.cos(x),math.sin(x),1)*r(math.cos(y),math.sin(y),2)*r(math.cos(z),math.sin(z),3) end
function CFrame.lookAt(p,to) local b=(p-to).Unit local r=V.yAxis:Cross(b).Unit return C.make(p,r,b:Cross(r),b) end
function C.GetComponents(c) local x,y,z=c.XVector,c.YVector,c.ZVector return c.X,c.Y,c.Z,x.X,y.X,z.X,x.Y,y.Y,z.Y,x.Z,y.Z,z.Z end
CFrame.identity=CFrame.new(0,0,0)
local typeof=function(v) local m=getmetatable(v) return if m==V then "Vector3" elseif m==C then "CFrame" else type(v) end
local print=function() end
local workspace={Terrain={CountCells=function() return 0 end}}
local any any=setmetatable({},{__index=function() return any end,__call=function() return any end})
local _G={}
local src,loaded={},{}
local function named(kind) return setmetatable({},{__index=function(_,k) return if k=="Parent" then named(kind) elseif k=="Shared" then named("shared") else kind.."/"..k end}) end
local game={GetService=function() return named("shared") end}
local function require(id) if loaded[id]==nil then loaded[id]=if src[id] then src[id](named(string.split(id,"/")[1])) else any end return loaded[id] end
loaded["shared/Config"]={Clash={widthMultiplier=2},AllyFaction="Telhi",${field}}
loaded["server/Bugs"]={blocks={},list={}}
loaded["shared/Hills"]={of=function() return nil end} -- the ground's level where the walls stand
${['shared/Surfaces','shared/Climb','server/Nav','server/Routes'].map(m=>`src["${m}"]=function(script)\n${mod(m)}\nend`).join('\n')}
src["server/Tactics"]=function(script)
${mod('server/Tactics').replace(/return Tactics\s*$/,'Tactics.roofList,Tactics.rooftops=roofList,rooftops\nreturn Tactics')}
end
local Surfaces,Nav,Routes,Tactics,Bugs=require("shared/Surfaces"),require("server/Nav"),require("server/Routes"),require("server/Tactics"),require("server/Bugs")

local list={${[...fortress,...walls].map(lua).join(',')}}
for _,p in list do p.IsA=function(_,c) return c=="BasePart" end p.IsGrounded=function() return true end p.Anchored=true
 p.CFrame,p.Size=CFrame.new(table.unpack(p.c)),V.new(table.unpack(p.s)) p.Position=p.CFrame.Position end
local ground={Name="Ground",CanCollide=true,CFrame=CFrame.new(-7,-1,400),Position=V.new(-7,-1,400),Size=V.new(800,2,800),IsA=function() return true end,IsGrounded=function() return true end}
table.insert(list,ground)
local map={GetDescendants=function() return list end,GetAttribute=function() end,FindFirstChild=function(_,n) return if n=="Ground" then ground else nil end}
local stash=V.new(${stash.cf.slice(0,3)})
Nav.fromMap(map,stash)
Surfaces.fromPacked(Surfaces.pack(map))
Routes.build()

local half=${version==='Corner towers'?194:224}
local mx,mz=-7,400
Bugs.walls={x0=mx-half-4,x1=mx+half+4,z0=mz-half-4,z1=mz+half+4}
Bugs.fort={x0=-52,x1=64,z0=303,z1=425}
-- in from each side, by a gate
for i,d in {{0,-1},{1,0},{0,1},{-1,0}} do
 local x,z=mx+d[1]*(half+60)+d[2]*70,mz+d[2]*(half+60)+d[1]*70
 Nav.tick()
 local pts=assert(Nav.path(x,z,Nav.free(stash.X,stash.Z)),"no way in from side "..i)
 local crossed=nil
 for j=1,#pts,2 do
  local ax,az=x,z x,z=pts[j],pts[j+1]
  for t=0,1,1/200 do local px,pz=ax+(x-ax)*t,az+(z-az)*t
   if math.max(math.abs(px-mx),math.abs(pz-mz))>half-54 and math.max(math.abs(px-mx),math.abs(pz-mz))<half then crossed=math.min(math.abs(px-mx),math.abs(pz-mz)) assert(crossed<14,"through a wall, "..crossed.." from the gate's middle") end end
 end
 assert(crossed,"never crossed the walls")
 -- and nowhere else: every other cell of the wall is shut
 for t=-half,half,4 do local px,pz=mx+d[1]*(half-27)+d[2]*t,mz+d[2]*(half-27)+d[1]*t if math.abs(t)>16 then assert(Nav.blocked(px,pz),"a hole in the wall at "..px..","..pz) end end
end
-- a block's place on each segment
local decks={}
for _,r in Tactics.roofList() do if r.foot then table.insert(decks,r) assert(math.abs(r.high-20)<0.1 and r.fort) end end
assert(#decks==8,#decks.." flats for a block, not 8")
for _,r in decks do assert(math.max(math.abs(r.foot.X-mx),math.abs(r.foot.Z-mz))<half-54,"its ramp's foot is inside") assert(math.abs(r.foot.Y)<0.2) end
-- the way along the top: over a gate from the segments beside it, and round the corners unless a tower fills them
for _,r in decks do
 local queue,met,found={r.s},{[r.s.id]=true},0
 for _,t in queue do
  for _,d in decks do if d.s==t then found+=1 end end
  for _,l in t.links do local to=Surfaces.list[l[5]]
   if to.kind==Surfaces.ROOF and to.cf.UpVector.Y>.99 and math.abs(to.cf.Position.Y-20)<0.01 and not met[to.id] then met[to.id]=true table.insert(queue,to) end end
 end
 assert(found==${version==='Corner towers'?2:8},found.." segments joined along the top")
end
-- eight blocks of shooters guarding inside go up: as Bugs.step moves them, but with no wait for a path
local blocks={}
for i=1,8 do local a=i*math.pi/4 local x,z=Nav.free(mx+math.sin(a)*110,mz-20+math.cos(a)*110)
 blocks[i]={s=0,cx=x,cz=z,tx=x,tz=z,fx=0,fz=1,ufx=0,ufz=1,ranged=true,climbs=true,guard=true,members=table.create(200,0)} end
local home=table.clone(blocks) for i,k in blocks do home[i]={k.tx,k.tz} end
local seen,up,longest={},0,0
for i,k in blocks do
 for j,b in blocks do b.tx,b.tz=home[j][1],home[j][2] end -- the General's order, then Tactics'
 Tactics.rooftops(blocks,{})
 if not k.foot then continue end
 up+=1 assert(not seen[k.ts],"two blocks on one flat") seen[k.ts]=true
 local steps=0
 repeat steps+=1 Nav.tick() Routes.tick()
  local over=Routes.steer(k,2,.1)
  if over==nil then k.nav=k.nav or {} k.cx,k.cz=Nav.along(k.nav,k.cx,k.cz,k.foot.X,k.foot.Z,2) end
  assert(k.s==0 or Surfaces.list[k.s].kind==Surfaces.ROOF,"it climbs a wall, not a ramp")
  assert(math.max(math.abs(k.cx-mx),math.abs(k.cz-mz))<half,"it goes outside")
 until over==false and k.s==k.ts or steps>1500
 assert(k.s==k.ts,"block "..i.." never got up, it's at "..k.cx..","..k.cz.." on "..k.s) longest=math.max(longest,steps)
 local s=Surfaces.list[k.s]
 local out=s.cf:VectorToWorldSpace(V.new(k.ufx,0,k.ufz))
 assert(out:Dot(V.new(k.cx-mx,0,k.cz-mz))>half-54,"it looks out")
 for rank=1,200 do local on,u,v=Surfaces.place(k.s,k.u,k.v,k.ufx,k.ufz,rank,20,5)
  assert(on==k.s and u>1 and v>1 and u<s.w-1 and v<s.d-1 and Surfaces.at(s,u,v)==0,"member "..rank.." isn't on the flat") end
end
assert(up>=4,"only "..up.." blocks man the walls")
return ${JSON.stringify(version)}..": in by all 4 gates, 8 flats for a full block, "..up.." of 8 guarding blocks went up by the ramps (at most "..longest.." steps)"
`),version,true))()].flat()[0]) }finally{ state.destroy() }
}
for(const r of await Promise.all(['Towers on corners','Corner towers'].map(run))) console.log(r)
