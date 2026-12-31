// Capes and long hair (client/Cape.luau), on the real models and meshes: whatever the wind, a cape streams left, right or back, never forward nor into its wearer, and its top stays put.
// npm install --no-save luau-web@1.5.1 && node tools/test-capes.mjs [file for the bent meshes, to draw]
import fs from 'node:fs'
import assert from 'node:assert'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../'+f,import.meta.url),'utf8').replaceAll('\r','')
const state=await LuauState.createAsync()
for(const f of ['BugAnim.client','Cape'])state.loadstring(read(`src/client/${f}.luau`),f,true) // compiles
// when it flows: near, or yours; stiff again far off; no more than the device has room for; and still there, stiff, where meshes can't be edited
await state.loadstring(`
local VM={} local function V(x,y,z) return setmetatable({X=x,Y=y,Z=z},VM) end
VM.__add=function(a,b) return V(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end VM.__sub=function(a,b) return V(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
VM.__mul=function(a,b) if type(b)=="number" then b=V(b,b,b) end return V(a.X*b.X,a.Y*b.Y,a.Z*b.Z) end
VM.__div=function(a,b) if type(b)=="number" then b=V(b,b,b) end return V(a.X/b.X,a.Y/b.Y,a.Z/b.Z) end
VM.__index=function(a,k) if k=="Magnitude" then return math.sqrt(a.X^2+a.Y^2+a.Z^2) elseif k=="Lerp" then return function(p,q,t) return p+(q-p)*t end end end
local Vector3={new=V,zero=V(0,0,0),one=V(1,1,1)}
local here=setmetatable({Position=V(0,0,0),VectorToObjectSpace=function(_,v) return v end,Inverse=function(c) return c end},{__mul=function(_,v) return v end})
local broken,open,reads,sets,tries=false,0,0,0,0 local clock=0 local os={clock=function() return clock end}
local function editable() open+=1 local at={V(0,1,1),V(0.5,-1,1),V(0,-1,1)} return {at=at,GetVertices=function() return {1,2,3} end,BatchGetValues=function(_,ids) reads+=1 local t={} for i,id in ids do t[i]=at[id] end return t end,GetNormals=function() return {} end,
 BatchSetValues=function(_,ids,to) sets+=1 assert(not to or #to==#ids,"as many values as points") for i,id in ids do at[id]=to[i] end end,Destroy=function() open-=1 end} end
local assets={CreateEditableMeshAsync=function() tries+=1 if broken then error("not allowed") end return editable() end,CreateMeshPartAsync=function(_,mesh) return {mesh=mesh} end}
local game={GetService=function(_,s) return if s=="AssetService" then assets else {Shared={}} end}
local require=function() return {direction=function() return V(1,0,0) end} end
local Content,Enum={fromObject=function(m) return m end},{CollisionFidelity={},RenderFidelity={}}
local task,warned={spawn=function(f,...) f(...) end},0 local warn=function() warned+=1 end
local Cape=(function() ${read('src/client/Cape.luau')}
end)()
local made=0 local function one(id) made+=1 local p={Name="P"..made,MeshId=id or "cape",Size=V(1,1,1),MeshSize=V(1,1,1),mesh="stiff",Clone=function(q) return {mesh="stiff"} end,ApplyMesh=function(q,by) q.mesh=by.mesh end} return Cape.new({{part=p,rest=here}},0.5,0.5),p end
local now=0 local function run(c,far,own,n) local on for _=1,n or 30 do now+=0.04 on=Cape.step(c,here,now,0.04,far,own) end return on end
local c,p=one()
assert(not run(c,80) and p.mesh=="stiff","too far to start") assert(run(c,60) and p.mesh~="stiff","near: it flows") assert(run(c,80),"and goes on a little further off")
assert(p.mesh.at[1].Y==1 and p.mesh.at[1].X==0 and p.mesh.at[3].X>0.3,"pinned above, downwind below: "..p.mesh.at[3].X)
assert(not run(c,95) and p.mesh=="stiff" and open==0,"far off: as it was") assert(run(c,200,true) and p.mesh~="stiff","yours always flows")
assert(reads==1,"measured once: "..reads)
local function bends(far,own) local was=sets run(c,far,own,250) return sets-was end local near,off=bends(10),bends(60) assert(off<near*0.6 and bends(60,true)>=near-2,"further off, half as often: "..near.." "..off)
run(c,95)
local many={} for i=1,8 do many[i]=one() end for _=1,3 do for _,m in many do run(m,10,false,1) end end assert(open==6,"room for six: "..open)
now+=3 local late=one() assert(run(late,10) and open==1,"those out of sight make room")
local _,h1=one("hair") local _,h2=one("hair") local hair=Cape.new({{part=h1,rest=here},{part=h2,rest=here}})
assert(run(hair,10) and h1.mesh~="stiff" and h2.mesh~=h1.mesh and open==3,"hair of two meshes flows as one") assert(not run(hair,95) and h1.mesh=="stiff" and h2.mesh=="stiff" and open==1,"and stops as one")
broken=true local bad,b=one() assert(not run(bad,10) and b.mesh=="stiff" and warned==1,"can't be edited: stiff, said once")
local was=tries local bad2=one() run(bad2,10,true) assert(tries==was,"nor does anyone else try for a while") clock=31 broken=false assert(run(bad2,10,true),"then it's tried again")
`,'steps',true)()
const UP='assets/models/big-bugs-upload/',WEARERS={
 'Bugs/Axe Mouse':['Cloak',UP+'axe-mouse/BB_axemouse_Cloak.obj'],'Bugs/Rabbit Mauler':['Cloak','assets/models/rabbit-mauler/refit/meshes/Cloak.obj'],
 'Bugs/Flea Blademaster':['Cape',UP+'flea-blademaster/BB_fleablademaster_Cape.obj'],'Bugs/Super Major':['Coat',UP+'super-major/BB_supermajor_Coat.obj','113053522414768',UP+'super-major/BB_supermajor_Plate.obj'],
 'Bugs/Giant Rabbit':['Cape',UP+'giant-rabbit/BB_giantrabbit_Cape.obj','115894103621370',UP+'giant-rabbit/BB_giantrabbit_Plate.obj']}
const nums=(x,re)=>[...x.match(re)[0].matchAll(/>([-\d.e]+)</g)].map(m=>+m[1])
const drawn={}
const meshOf=obj=>{ // its points, from its middle and 1 across, and its faces
 const text=read(obj),raw=[...text.matchAll(/^v (\S+) (\S+) (\S+)/gm)].map(m=>[-m[1],+m[2],-m[3]]) // (the importer turns it half round)
 const low=[0,1,2].map(i=>Math.min(...raw.map(p=>p[i]))),high=[0,1,2].map(i=>Math.max(...raw.map(p=>p[i])))
 return {points:raw.map(p=>p.map((v,i)=>(v-(low[i]+high[i])/2)/(high[i]-low[i]))),faces:[...text.matchAll(/^f (.+)/gm)].map(m=>m[1].trim().split(/\s+/).map(t=>parseInt(t)-1))}
}
const placed=({cf,size},points,from)=>points.map(p=>{const q=p.map((v,i)=>v*size[i]);return [0,1,2].map(i=>cf[3+i*3]*q[0]+cf[4+i*3]*q[1]+cf[5+i*3]*q[2]+cf[i]-from[i])})
function behind(points,faces){ // how far back a mesh reaches at (x, y), read off a grid
 const tris=faces.flatMap(f=>f.slice(2).map((_,i)=>[points[f[0]],points[f[i+1]],points[f[i+2]]])),seen=new Map()
 return (x,y)=>{const i=Math.round(x*25),j=Math.round(y*25),key=i*1e4+j
  if(!seen.has(key)){x=i/25;y=j/25;let far=-Infinity
   for(const [a,b,c] of tris){const d=(b[1]-c[1])*(a[0]-c[0])+(c[0]-b[0])*(a[1]-c[1]);if(Math.abs(d)<1e-9)continue
    const u=((b[1]-c[1])*(x-c[0])+(c[0]-b[0])*(y-c[1]))/d,v=((c[1]-a[1])*(x-c[0])+(a[0]-c[0])*(y-c[1]))/d
    if(u>=0&&v>=0&&u+v<=1)far=Math.max(far,u*a[2]+v*b[2]+(1-u-v)*c[2])}
   seen.set(key,far)}
  return seen.get(key)}
}
for(const [name,[cape,obj,plateId,plateObj]] of Object.entries(WEARERS)){
 const parts=read(`src/shared/Models/${name}.rbxmx`).split(/(?=<Item class=)/).filter(x=>/^<Item class="(Mesh)?Part"/.test(x)).map(x=>({xml:x,name:/name="Name">([^<]*)/.exec(x)[1],cf:nums(x,/<CoordinateFrame name="CFrame">.*?<\/CoordinateFrame>/s),size:nums(x,/<Vector3 name="size">.*?<\/Vector3>/s)}))
 const body=parts.find(p=>p.name==='Body'),worn=parts.filter(p=>p.name===cape)
 assert.equal(worn.length,1,name+' wears one cape')
 const points=placed(worn[0],meshOf(obj).points,body.cf)
 const feet=Math.max(...parts.filter(p=>p.name==='Foot').map(p=>p.cf[1]+[0,1,2].reduce((n,j)=>n+Math.abs(p.cf[6+j])*p.size[j]/2,0))),hem=Math.min(...points.map(p=>p[1]))+body.cf[1]
 assert(hem>0.1&&hem<feet+0.1,`${name}'s cape hangs to his ankles: ${hem}, feet to ${feet}`)
 const side=Math.max(body.size[0]/2,...parts.filter(p=>['Arm','WeaponArm','FlagArm'].includes(p.name)).map(p=>Math.abs(p.cf[0]-body.cf[0])+Math.min(...p.size)/2)),deep=body.size[2]/2
 const out=JSON.parse(await state.loadstring(`
local Vector3={new=vector.create}
local game={GetService=function() return {Shared={}} end} local require=function() return {} end
local Cape=(function() ${read('src/client/Cape.luau')}
end)()
local V=Vector3.new
-- the way it streams: with the wind behind him it stays on one side, and only the back joins the two
do
 local limit=math.rad(100)+1e-9
 for i=0,360 do local a=math.rad(i-180) for _,was in {-1.7,0,1.7} do
  local yaw,lift=Cape.stream(8*math.sin(a),8*math.cos(a),was) assert(math.abs(yaw)<=limit and lift>0.3 and lift<1.3)
  if math.abs(a)<1.7 then assert(math.abs(yaw-a)<1e-9,"it goes with the wind") end
 end end
 assert(Cape.stream(0.1,-8,-1)<0 and Cape.stream(-0.1,-8,1)>0,"no flapping from side to side")
 assert(select(2,Cape.stream(0,0,0))==0,"still air, hanging")
end
local points={${points.map(p=>`V(${p.map(v=>v.toFixed(5))})`).join(',')}}
local s=Cape.shape(points,${side},${deep})
local low=math.huge for _,p in points do low=math.min(low,p.Y) end
local bendAll=Cape.bend Cape.bend=function(s,yaw,lift,t) local out=table.clone(points) for k,p in bendAll(s,yaw,lift,t,{}) do out[s.moves[k]]=p end return out end
local hang,rested={},{} for k,i in s.moves do hang[i],rested[i]=s.hang[k],s.inside[k] end
local rows={}
local function row(out) local t={} for i,p in out do t[i]=string.format("[%.4f,%.4f,%.4f]",p.X,p.Y,p.Z) end return "["..table.concat(t,",").."]" end
for i,p in Cape.bend(s,0,0,0,{}) do assert(p.Y>=points[i].Y-1e-6) end
local loose=0
for yaw=-100,100,20 do for lift=0,75,15 do for t=0,3 do
 local out=Cape.bend(s,math.rad(yaw),math.rad(lift),t*0.7,{})
 for i,p in out do
  local q=points[i]
  assert(p.X==p.X and p.Y>=q.Y-1e-6,"never lower than it hangs")
  if not hang[i] then assert(p==q,"its top stays put") continue end
  loose+=1
  assert(p.Z>=math.min(q.Z,0)-0.36*s.long,"never forward: "..yaw.." "..lift.." "..q.Z.." to "..p.Z)
  local inside=math.sqrt((p.X/s.side)^2+(p.Z/${deep})^2)
  assert(inside>=math.min(1,rested[i],math.sqrt((q.X/s.side)^2+(q.Z/${deep})^2))-1e-6,"never further in than it rests")
 end
end end end
assert(loose>0)
for _,at in {{0,0},{-85,55},{0,55},{85,55}} do table.insert(rows,row(Cape.bend(s,math.rad(at[1]),math.rad(at[2]),0.4,{}))) end
if ${!!plateId} then for yaw=-100,100,20 do for lift=0,75,25 do for t=0,2 do table.insert(rows,row(Cape.bend(s,math.rad(yaw),math.rad(lift),t*0.7,{}))) end end end end
return "["..table.concat(rows,",").."]"`,'capes',true)().then(r=>r[0]))
 // and against each part of him, as an ellipsoid: no pose puts more of it inside him than it had at rest
 const within=set=>set.filter(p=>parts.some(q=>!['Weapon','Wing','Vein','WingRoot',cape].includes(q.name)&&!/^Tail/.test(q.name)&&(()=>{const d=[0,1,2].map(i=>p[i]+body.cf[i]-q.cf[i]);return [0,1,2].reduce((n,j)=>n+((d[0]*q.cf[3+j]+d[1]*q.cf[6+j]+d[2]*q.cf[9+j])/(q.size[j]/2)/0.9)**2,0)<1})())).length
 console.log(name.padEnd(22),points.length+' points; inside him at rest, left, back, right:',out.slice(0,4).map(within).join(', '),' side',side.toFixed(2),'deep',deep.toFixed(2))
 if(plateId){ // against his real back plate, in any wind: no deeper in it than it was sewn on
  const plate=meshOf(plateObj),far=behind(placed(parts.find(p=>p.xml.includes(plateId)),plate.points,body.cf),plate.faces)
  const under=set=>Math.max(0,...set.map(p=>p[2]>0?far(p[0],p[1])-p[2]:0).filter(Number.isFinite)),worst=out.slice(4).map(under)
  console.log('  under his plates: at rest',under(points).toFixed(3),' in the worst wind',Math.max(...worst).toFixed(3))
  if(Math.max(...worst)<=under(points)+0.08);else assert.fail(name+"'s cape goes through his plates")
 }
 const locks=parts.filter(p=>/^Hair\d?$/.test(p.name)) // his mane: rooted on his head, streaming back or to a side, no longer than it was
 let hair
 if(locks.length){
  const objs=locks.map(p=>UP+'flea-blademaster/BB_fleablademaster_'+p.name+'.obj'),all=locks.map((p,i)=>placed(p,meshOf(objs[i]).points,body.cf))
  const set=JSON.parse(await state.loadstring(`
local Vector3={new=vector.create}
local game={GetService=function() return {Shared={}} end} local require=function() return {} end
local Cape=(function() ${read('src/client/Cape.luau')}
end)()
local V=Vector3.new local points={${all.flat().map(p=>`V(${p.map(v=>v.toFixed(5))})`).join(',')}} local s=Cape.lock(points) local r=s.root
local swayAll=Cape.sway Cape.sway=function(s,yaw,lift,t) local out=table.clone(points) for k,p in swayAll(s,yaw,lift,t,{}) do out[s.moves[k]]=p end return out end local along={} for k,i in s.moves do along[i]=s.along[k] end
local function far(p) return math.sqrt((p.X-r.X)^2+(p.Y-r.Y)^2+(p.Z-r.Z)^2) end
local still,swung,front=0,0,0 for i in points do if not along[i] then still+=1 end front=math.min(front,points[i].Z) end assert(still>0,"it has a root")
for yaw=-100,100,20 do for lift=0,75,25 do for t=0,3 do
 for i,p in Cape.sway(s,math.rad(yaw),math.rad(lift),t*0.7,{}) do local q=points[i]
  assert(math.abs(far(p)-far(q))<1e-6,"it keeps its length") assert(along[i] or p==q,"its root stays put") assert(p.Z>front-0.6,"never forward: "..p.Z)
  swung=math.max(swung,math.abs(p.X-q.X)) end end end end
assert(swung>0.8,"it swings: "..swung)
local rows={} for _,at in {{0,0},{-85,55},{0,55},{85,55}} do local t={} for i,p in Cape.sway(s,math.rad(at[1]),math.rad(at[2]),0.4,{}) do t[i]=string.format("[%.4f,%.4f,%.4f]",p.X,p.Y,p.Z) end table.insert(rows,"["..table.concat(t,",").."]") end
return "["..table.concat(rows,",").."]"`,'hair',true)().then(r=>r[0]))
  hair=objs.map((o,i)=>{const from=all.slice(0,i).flat().length;return {obj:o,out:set.map(x=>x.slice(from,from+all[i].length))}})
  console.log('  mane:',all.flat().length,'points; it keeps its length')
 }
 drawn[name]={hair,obj,body:body.cf.slice(0,3),out:out.slice(0,4)}
}
if(process.argv[2])fs.writeFileSync(process.argv[2],JSON.stringify(drawn))
