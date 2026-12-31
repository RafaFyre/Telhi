import {LuauState} from 'luau-web'
import fs from 'node:fs'
import assert from 'node:assert/strict'
const read=f=>fs.readFileSync(new URL('../src/'+f+'.luau',import.meta.url),'utf8')
const state=await LuauState.createAsync()
try {
for(let f of ['client/Hub','client/WorldMapView','client/AtlasView','client/AtlasField','client/AtlasModels','client/AtlasNames','server/AtlasBake.server','client/Background','client/Campaign.client','client/Journey','client/WarbandView','server/Campaign','server/Standing','shared/CampaignRules','shared/Factions','shared/Lore','shared/WorldWar','shared/AtlasFronts','shared/AtlasSites','shared/OnslaughtAtlas','shared/Travel','server/Cities','server/Director','server/Warband'])state.loadstring(read(f),f,true)
const view=read('client/AtlasView')
await state.loadstring(`
local V2={} local Vector2={} function Vector2.new(x,y)return setmetatable({X=x,Y=y},V2)end
V2.__add=function(a,b)return Vector2.new(a.X+b.X,a.Y+b.Y)end V2.__sub=function(a,b)return Vector2.new(a.X-b.X,a.Y-b.Y)end
V2.__mul=function(a,b)return Vector2.new(a.X*b,a.Y*b)end V2.__unm=function(a)return a*-1 end
V2.__index=function(a,k)local m=math.sqrt(a.X^2+a.Y^2) return if k=="Magnitude" then m elseif k=="Unit" then a*(1/m) else function(p,q,t)return p+(q-p)*t end end
local Vector3={new=vector.create}
local script={Parent={}}
local function require(v)return v end
local Color3={fromRGB=function()end}
script.Parent.Factions=(function() ${read('shared/Factions')} end)()
script.Parent.WorldMap=(function() ${read('shared/WorldMap')} end)()
script.Parent.AtlasSites=(function() ${read('shared/AtlasSites')} end)()
local atlas=(function() ${read('shared/OnslaughtAtlas')} end)()
local field=(function() ${read('client/AtlasField')} end)()
local kinds,names={},{}
assert(#atlas.list==327 and #script.Parent.WorldMap.list==7)
for _,p in atlas.list do
 assert(not names[p.name] and atlas.byId[p.id]==p)
 names[p.name]=true
 kinds[p.kind]=(kinds[p.kind] or 0)+1
 local col=math.floor((p.pos.X+864)/4)*2+1
 local row=field[math.floor((p.pos.Y+864)/4)+1]
 local v=tonumber(row:sub(col,col+1),16)
 if p.kind=="floating" then assert(v==1,p.name.." floats")
 else assert(math.floor(v/29)==7 and v%29*2==p.ground,p.name.." stands on its ground") end
 assert((p.pier>0)==(p.kind=="port" or p.kind=="hiveport"),p.name.." has piers if it's a port")
end
for id in atlas.kinds do assert(kinds[id],"no "..id) end
assert(kinds.gate==7,"seven gates")
assert(field[217]:sub(433,434)=="01","open water where Glasshollow was")
assert(not names.Willowford and atlas.byId.glasshollow.pos.Y<-240,"Glasshollow stands in Willowford's place")
for id,nation in {ant="Black Ant Empire",redant="Red Ant Empire",bee="Bee Kingdom",rodent="Rodent Republic",spider="Spider Conclave",flea="Flea League"} do
 local n=0
 for _,l in atlas.list do
  assert((l.region==nation)==(l.faction==id),l.name.." belongs to the faction whose land it is on")
  if l.faction==id then n+=1 end
 end
 assert(n>0,nation.." is on the map")
end
script.Parent.OnslaughtAtlas=atlas
script.Parent.AtlasFronts=(function() ${read('shared/AtlasFronts')} end)()
script.Parent.Config={Onslaught={battles={"Onslaught","Clash","Carnage"}},Pvp={battles={"Clash","Carnage"}}}
local war=(function() ${read('shared/WorldWar')} end)()
war.selfTest()
local function checkClock(t)
 local w=war.now(t)
 local moving=0
 for i=1,war.CARAVANS do
  local clock=t/war.TURN+i/war.CARAVANS
  local progress=(clock-math.floor(clock))/.4
  if progress<1 then
   moving+=1
   local c=w.caravans[moving]
   assert((c.pos-c.from.pos:Lerp(c.to.pos,progress)).Magnitude<1e-6)
  end
 end
 assert(moving==#w.caravans)
 for _,b in w.battles do assert(war.at(b.location.id,t)==b) end
 return w
end
for i=1,war.CARAVANS do
 for _,phase in {0,.4,1} do
  local boundary=1800000000+(phase-i/war.CARAVANS)*war.TURN
  for _,offset in {-.001,0,.001,-.001} do checkClock(boundary+offset) end
 end
end
local a,b=checkClock(1800000001),checkClock(1800000002)
assert(a.battles==b.battles and a.armies==b.armies)
assert((a.caravans[1].pos-b.caravans[1].pos).Magnitude>0)
assert(atlas.byId.cinderveil.grandClash and atlas.byId.rustspires.battles[1]=="Clash")
local Enum={Material=setmetatable({},{__index=function(_,k)return k end})}
local Region3={new=function(a,b)return {a,b} end}
local Run={Heartbeat={Wait=function()end}}
local slices=0
local palette
local firstRow
local workspace={Terrain={WriteVoxels=function(_,region,res,m,o)
 assert(res==4 and #m==24 and #m[1]==15 and #m[1][1]==432)
 firstRow=firstRow or m[1][1]
 assert(firstRow==m[1][1],"reuse voxel scratch rows")
 for x=1,24 do for z=1,432 do
  local p=(slices*24+x)*2
  local v=tonumber(field[z]:sub(p-1,p),16)
  for y=1,15 do
   local kind,fill="Air",0
   if v==1 and y<=2 then
    kind,fill=if y==1 then "Sand" else "Water",1
   elseif v>1 then
    fill=math.clamp(3+math.max(v%29*.5-1,0)-y,0,1)
    if fill>0 then kind=palette[v//29] end
   end
   assert(m[x][y][z]==kind and o[x][y][z]==fill,"stale voxel or changed relief")
  end
 end end
 slices+=1
end}}
${view.slice(view.indexOf('local origin'),view.indexOf('local function piece'))}
palette=materials
paint(function()return true end,function()end)
assert(slices==18)
`,'Atlas checks',true)()
console.log('Atlas tests passed: 327 unique Locations of nine kinds, seven gates, the wars, 18 terrain slices')
}finally{state.destroy()}
// The countries: no block of land shows through or beside them, every triangle faces up, and no edge has a third side.
const rows=[...read('client/AtlasField').matchAll(/"([0-9a-f]+)"/g)].map(m=>m[1]),N=rows.length,over=new Float32Array(N*N).fill(-1)
const edges=new Map();let triangles=0
for(let k=1;k<=27;k++){
 const s=read('server/AtlasMeshes/Country '+String(k).padStart(2,'0')),v=s.match(/v="([^"]+)"/)[1],t=s.match(/t="([^"]+)"/)[1],n=(q,i)=>parseInt(q.slice(i,i+4),16)
 const P=[];for(let i=0;i<v.length;i+=14)P.push([n(v,i)/32,n(v,i+4)/32,n(v,i+8)/256])
 for(let i=0;i<t.length;i+=12){
  const f=[0,4,8].map(d=>P[n(t,i+d)]),[a,b,c]=f;triangles++
  const d=(b[0]-a[0])*(c[1]-a[1])-(b[1]-a[1])*(c[0]-a[0]);assert(d<=.01,'faces down')
  f.forEach((p,q)=>{const e=[p.join(),f[(q+1)%3].join()].sort().join('|');edges.set(e,(edges.get(e)||0)+1)})
  if(!d)continue
  const [x0,z0]=[0,1].map(q=>Math.floor(Math.min(a[q],b[q],c[q])/4)),[x1,z1]=[0,1].map(q=>Math.floor(Math.max(a[q],b[q],c[q])/4))
  for(let z=z0;z<=z1;z++)for(let x=x0;x<=x1;x++){
   const X=x*4+2,Z=z*4+2,u=((b[0]-X)*(c[1]-Z)-(b[1]-Z)*(c[0]-X))/d,w=((c[0]-X)*(a[1]-Z)-(c[1]-Z)*(a[0]-X))/d,e=1-u-w
   if(u>=-.01&&w>=-.01&&e>=-.01)over[z*N+x]=Math.max(over[z*N+x],u*a[2]+w*b[2]+e*c[2])
  }
 }
}
let bare=0,land=0
const sink=4*Number(read('client/AtlasView').match(/local SINK = (\d+)/)[1]),drawn=v=>Math.max(v%29*2-sink,0)+2 // the ground is drawn some two studs over its voxels
for(let z=0;z<N;z++)for(let x=0;x<N;x++){const v=parseInt(rows[z].slice(x*2,x*2+2),16);if(v>1){land++;if(over[z*N+x]<drawn(v)+.3)bare++}}
assert.equal(bare,0,bare+' blocks of land show through the countries')
assert([...edges.values()].every(n=>n<=2),'an edge has two sides')
console.log('Countries: '+land+' blocks of land, none showing through '+triangles+' triangles')
// The border walls are closed and face out: every edge is met from the other side, but for the open foot at the water.
for(const file of fs.readdirSync(new URL('../src/server/AtlasMeshes/',import.meta.url)).filter(f=>/border|Shores/.test(f))){
 const s=read('server/AtlasMeshes/'+file.slice(0,-5)),v=s.match(/v="([^"]+)"/)[1],t=s.match(/t="([^"]+)"/)[1],n=(q,i)=>parseInt(q.slice(i,i+4),16),sides=new Set()
 for(let i=0;i<t.length;i+=12)for(let k=0;k<3;k++){const e=n(t,i+k*4)+'>'+n(t,i+(k+1)%3*4);assert(!sides.has(e),file+': a face is inside out');sides.add(e)}
 for(const e of sides){const [a,b]=e.split('>');assert(sides.has(b+'>'+a)||!n(v,a*14+8)&&!n(v,b*14+8),file+': a hole in the wall')}
}
// Roads face up, and armies, caravans and battles stand clear of every colour, line and road.
const over8=[...read('client/AtlasNames').split('over = {')[1].matchAll(/"([0-9a-f]+)"/g)].map(m=>m[1])
for(const file of fs.readdirSync(new URL('../src/server/AtlasMeshes/',import.meta.url)).filter(f=>!/^(Fog|Veil)/.test(f))){
 const s=read('server/AtlasMeshes/'+file.slice(0,-5)),v=s.match(/v="([^"]+)"/)[1],t=s.match(/t="([^"]+)"/)[1],n=(q,i)=>parseInt(q.slice(i,i+4),16)
 for(let i=0;i<v.length;i+=14){const x=n(v,i)>>8,z=n(v,i+4)>>8;if(over8[z]?.[x*2])assert(parseInt(over8[z].slice(x*2,x*2+2),16)/4>=n(v,i+8)/256-.3,file+': something would stand under it')}
 if(!/Country/.test(file)){const [a,b,c]=[0,4,8].map(d=>n(t,d)*14).map(k=>[n(v,k),n(v,k+4)]);assert((b[0]-a[0])*(c[1]-a[1])-(b[1]-a[1])*(c[0]-a[0])<=0,file+' faces down')}
}
console.log('Border walls: closed. Nothing stands under the map layers')
// The mountain wall has no way through it, no Heartland Location is under it, and every Location of the Ruin is under the fog.
const highest=name=>{ // the highest of the sheets of that name over each four-stud cell
 const top=new Float32Array(N*N)
 for(const file of fs.readdirSync(new URL('../src/server/AtlasMeshes/',import.meta.url)).filter(f=>f.startsWith(name))){
  const s=read('server/AtlasMeshes/'+file.slice(0,-5)),v=s.match(/v="([^"]+)"/)[1],t=s.match(/t="([^"]+)"/)[1],n=(q,i)=>parseInt(q.slice(i,i+4),16)
  for(let i=0;i<t.length;i+=12){
   const [a,b,c]=[0,4,8].map(d=>n(t,i+d)*14).map(k=>[n(v,k)/128-.5,n(v,k+4)/128-.5,n(v,k+8)/256]),d=(b[0]-a[0])*(c[1]-a[1])-(b[1]-a[1])*(c[0]-a[0])
   if(!d)continue
   for(let z=Math.ceil(Math.min(a[1],b[1],c[1]));z<=Math.max(a[1],b[1],c[1]);z++)for(let x=Math.ceil(Math.min(a[0],b[0],c[0]));x<=Math.max(a[0],b[0],c[0]);x++){
    const u=((b[0]-x)*(c[1]-z)-(b[1]-z)*(c[0]-x))/d,w=((c[0]-x)*(a[1]-z)-(c[1]-z)*(a[0]-x))/d,e=1-u-w
    if(u>=0&&w>=0&&e>=0&&x>=0&&z>=0&&x<N&&z<N)top[z*N+x]=Math.max(top[z*N+x],u*a[2]+w*b[2]+e*c[2])
   }
  }
 }
 return top
}
const wall=highest('Mountains'),fog=highest('Fog'),cell=(x,z)=>Math.floor((z+864)/4)*N+Math.floor((x+864)/4)
const reach=new Set([cell(0,0)]);
for(const k of reach)for(const q of [k-1,k+1,k-N,k+N])if(wall[q]<20){assert(q%N>0&&q>N&&q<N*N-N,'a way through the mountains');reach.add(q)}
const sites=[...read('shared/AtlasSites').matchAll(/^\{"([^"]+)",([-\d.]+),([-\d.]+),.*?(true|false)\}/gm)].map(m=>({id:m[1],k:cell(+m[2],+m[3]),ruin:m[4]==='true'}))
assert.equal(sites.length,327);assert.equal(sites.filter(s=>s.ruin).length,220)
for(const s of sites){
 assert.equal(reach.has(s.k),!s.ruin,s.id+' is on the wrong side of the mountains')
 if(s.ruin)assert(Math.max(fog[s.k],wall[s.k])>14,s.id+' shows through the fog: '+fog[s.k]+' and '+wall[s.k])
 else assert(wall[s.k]<9.5&&!fog[s.k],s.id+' is under the mountains or the fog')
}
const crossing=JSON.parse(fs.readFileSync(new URL('../assets/models/world-map/land.json',import.meta.url))).roads.filter(r=>reach.has(cell(...r.ends[0]))!==reach.has(cell(...r.ends[1])))
assert.equal(crossing.length,0,'a road crosses the mountains')
console.log('Mountains: closed all round. 107 Locations inside, 220 under the fog, no road between them')
