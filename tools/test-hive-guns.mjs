// Checks the hives' guns: 70% of them only shoot at enemy hives, the CIWS only at shells coming at their own hive, one at a time, and most
// guns find a target wherever the fronts are.
// npm install --no-save luau-web@1.5.1 && node tools/test-hive-guns.mjs
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../'+f,import.meta.url),'utf8').replaceAll('\r','')
const state=await LuauState.createAsync()
for(const f of ['src/server/MegaMap.luau','src/client/HiveBattle.luau','src/client/Hiveliners.client.luau','src/client/HivelinerModel.luau']) state.loadstring(read(f),f,true) // they compile
const film=read('tools/film-hero.mjs'),stand=film.slice(film.indexOf('local V={} local function vec'),film.indexOf('local K={} Color3='))
const [said]=await state.loadstring(`
local Vector3,CFrame,Vector2
${stand}
local L=(function() ${read('src/shared/MegaLayout.luau')} end)()
local G=(function() ${read('src/shared/HiveGuns.luau')} end)()
local count={} for _,m in G.MOUNTS do count[m.kind]=(count[m.kind] or 0)+1 end
assert(math.abs(count.Capital/(count.Capital+count.Broadside)-.7)<1e-9,"70% of the guns shoot at hives")
for i,a in G.MOUNTS do
 assert(math.abs(a.cf.UpVector:Dot(Vector3.new(a.cf.X,a.cf.Y,0))-L.HULL.radius)<1e-6,"up is outward")
 for j=1,i-1 do assert((a.cf.Position-G.MOUNTS[j].cf.Position).Magnitude>230*G.SCALE,"guns "..i.." and "..j.." overlap") end
end
local r=12345 local function random() r=r*48271%2147483647 return r/2147483647 end
local said={}
for _,live in {{1,1,1},{2,1,1},{3,3,2},{5,5,4},{5,5,5}} do
 local hulls={}
 for i,p in L.posts(live) do hulls[i]={attacks=i<=5,cf=function() return CFrame.new(p)*CFrame.Angles(0,if i<=5 then 0 else math.pi,0) end} end
 local step=G.new(hulls,random,function(x,z) return if math.abs(x)<L.WIDTH/2 and math.abs(z)<L.DEPTH/2 then 0 else nil end,0)
 local shots,fired,bursts={},{},{}
 for t=0,90,.2 do for _,s in step(t) do table.insert(shots,s) end end
 local inbound,tried,killed=0,0,0
 for _,s in shots do
  local h,m,target,spot,fire,arrive,by,stop,dead=table.unpack(s)
  fired[h.." "..m]=true
  local kind=G.MOUNTS[m].kind
  assert(kind~="CIWS","a CIWS fired at something else") assert(arrive>fire)
  if kind=="Capital" then
   inbound+=1 assert(hulls[target].attacks~=hulls[h].attacks,"shot a friend")
   if by~=0 then
    tried+=1 if dead then killed+=1 end
    assert(G.MOUNTS[by].kind=="CIWS" and stop<arrive and stop-G.BURST>fire,"a burst before the shot")
    local k=target.." "..by bursts[k]=bursts[k] or {} table.insert(bursts[k],stop)
   else assert(not dead) end
   local y,p=G.aim(hulls[h].cf(),G.MOUNTS[m],hulls[target].cf()*spot) assert(p>=0 and p<=math.pi/2)
  else assert(target==0 and by==0 and not dead,"a broadside only shells the ground") end
 end
 for _,b in bursts do table.sort(b) for i=2,#b do assert(b[i]-b[i-1]>=G.BURST-1e-6,"a CIWS shot at two shells at once") end end
 local n=0 for _ in fired do n+=1 end
 table.insert(said,("%s: %d of 200 guns fired, %.0f shells a second, %.0f%% of capital shells shot down (%.0f%% shot at)"):format(table.concat(live,","),n,#shots/90,100*killed/inbound,100*tried/inbound))
 assert(n>=120,said[#said]) assert(killed/inbound>.3 and killed/inbound<.8,said[#said])
end
-- its turn and tilt really point there
local m,h=G.MOUNTS[3],CFrame.new(500,4000,0)*CFrame.Angles(0,math.pi,0)
for _,p in {Vector3.new(9000,5000,3000),Vector3.new(4000,4100,-9000),Vector3.new(-9000,5000,3000),Vector3.new(-4000,4100,-9000)} do if G.bears(h,m,p) then
 local y,t=G.aim(h,m,p) local d=(h*m.cf*CFrame.Angles(0,y,0)*CFrame.Angles(t,0,0)).LookVector
 assert(d:Dot((p-(h*m.cf).Position).Unit)>.999,"aim")
end end
return table.concat(said,"\\n")
`,'test',true)()
console.log(said+"\nPassed: the hives' guns shoot at hives and ground, and their CIWS at shells")
