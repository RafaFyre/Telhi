// Checks the mega map's layout: the plan's forts in their sectors, room between them, cover on the map, the rules for taking sectors, and
// the hiveliners: none in another's way or off its post, and a Shellrazer's drop.
// npm install --no-save luau-web@1.5.1 && node tools/test-mega-map.mjs
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../'+f,import.meta.url),'utf8').replaceAll('\r','')
const state=await LuauState.createAsync()
for(const f of ['src/server/MegaMap.luau','src/client/MapCamera.client.luau','src/client/Hiveliners.client.luau','src/client/HivelinerModel.luau','src/client/HiveArmies.luau']) state.loadstring(read(f),f,true) // they compile
const film=read('tools/film-hero.mjs'),stand=film.slice(film.indexOf('local V={} local function vec'),film.indexOf('local K={} Color3='))
const [most]=await state.loadstring(`
local Vector3,CFrame,Vector2
${stand}
local L=(function()
${read('src/shared/MegaLayout.luau')}
end)()
local most=0
for seed=1,40 do
 local layout=L.new(seed) local count={}
 for i,f in layout.forts do
  local x,z=L.middle(f.front,f.sector)
  assert(math.abs(f.x-x)<L.FRONT/2 and math.abs(f.z-z)<L.SECTOR/2,"a fort outside its sector")
  count[f.sector..f.kind]=(count[f.sector..f.kind] or 0)+1
  for j=1,i-1 do local g=layout.forts[j] assert((f.x-g.x)^2+(f.z-g.z)^2>=1200^2,"forts too close") end
  local half=L.FORTS[f.kind].X/2 for dx=-1,1 do for dz=-1,1 do assert(L.height(layout,f.x+dx*half,f.z+dz*half)==0,"a fort on a hill") end end
  assert(math.abs(f.x-x)+half<L.FRONT/2 and math.abs(f.z-z)+half<L.SECTOR/2,"a fort over its sector's edge")
 end
 for k,n in {["1light"]=2,["2light"]=3,["2medium"]=1,["3medium"]=3,["3large"]=1,["4large"]=3,["4huge"]=1} do assert(count[k]==n,k) end
 if seed<=3 then for front=1,3 do for sector=1,4 do
  local a,b=L.cover(layout,seed,front,sector),L.cover(layout,seed,front,sector)
  assert(#a==#b and a[1].x==b[1].x and a[#a].z==b[#b].z,"cover changes between builds") most=math.max(most,#a)
  local x,z=L.middle(front,sector)
  for _,c in a do assert(math.abs(c.x-x)<=L.FRONT/2 and math.abs(c.z-z)<=L.SECTOR/2,"cover outside its sector") for _,f in layout.forts do assert(math.max(math.abs(c.x-f.x),math.abs(c.z-f.z))>L.FORTS[f.kind].X/2+55,"cover in a fort") end end
 end end end
end
local x,z=L.middle(1,1) assert(x==-20000 and z==19500) x,z=L.middle(3,4) assert(x==20000 and z==-19500)
assert(L.mayTake({1,1,1},2) and not L.mayTake({1,2,1},2) and L.mayTake({2,2,2},2) and not L.mayTake({5,5,5},1) and L.mayTake({4,4,4},1))
assert(L.wanted({1,1,1},1,2) and not L.wanted({1,1,1},1,3) and L.wanted({3,1,1},1,2) and not L.wanted({3,1,1},1,1))
-- the hulls, wherever the fronts are
local H=L.HULL local V3=Vector3.new
local function apart(a,b) -- two hulls' frames: no point of one's axis within a hull's width of the other's
 if (a.Position-b.Position).Magnitude>=H.length+2*H.radius then return true end
 for i=-1,1,.25 do local p=b:PointToObjectSpace(a.Position+a.LookVector*(i*H.length/2)) if Vector3.new(p.X,p.Y,math.max(0,math.abs(p.Z)-H.length/2)).Magnitude<2*H.radius then return false end end
 return true
end
local function still(p,i) return L.hull(i<=5,p,p,1) end
local across,along=L.hull(true,V3(0,H.radius,0),V3(0,H.radius,0),1).LookVector,L.hull(true,V3(0,4000,0),V3(0,4000,0),1).LookVector
assert(math.abs(across.X)>.99 and along.Z<-.99,"landed ones lie across the map, those in the air along it")
for a=1,5 do for b=1,5 do for c=1,5 do
 if math.max(a,b,c)-math.min(a,b,c)<=1 then
  local live={a,b,c} local posts=L.posts(live) assert(#posts==10)
  for i=1,10 do for j=1,i-1 do assert(apart(still(posts[i],i),still(posts[j],j)),"hulls "..i.." and "..j.." at "..a..b..c) end end
  -- every step of every push, all of them flying at once
  for f=1,3 do if L.mayTake(live,f) then
   local n=table.clone(live) n[f]+=1 local to=L.posts(n)
   for s=0,20 do for i=1,10 do for j=1,i-1 do assert(apart(L.hull(i<=5,posts[i],to[i],s/20),L.hull(j<=5,posts[j],to[j],s/20)),"hulls "..i.." and "..j.." meet") end end end
  end end
 end
end end end
for seed=1,40 do local layout=L.new(seed) for s=1,4 do for _,p in L.posts({s,s,s}) do if p.Y==H.radius then
 assert(math.abs(p.Z)+H.radius<=L.DEPTH/2,"a hull off the map") assert(L.height(layout,p.X+2900,p.Z)==0 and L.height(layout,p.X-2900,p.Z+700)==0,"a hill at its end")
 for _,f in layout.forts do local h=L.FORTS[f.kind].X/2 assert(math.abs(p.X-f.x)>=H.length/2+L.RAMP+h or math.abs(p.Z-f.z)>=H.radius+h,"a hull on a "..f.kind) end
end end end end
-- the drop
local tuck,down,doors=L.drop(0) assert(tuck==0 and down==0 and doors==0)
tuck,down,doors=L.drop(L.RELEASE) assert(tuck==1 and down==0 and doors==1,"tucked, doors open, then it goes")
tuck,down=L.drop(L.LAND) assert(tuck==1 and down==1,"lands tucked")
tuck,down,doors=L.drop(L.UP) assert(tuck<1e-9 and down==1 and doors==1,"stands")
tuck,down,doors=L.drop(L.RELEASE+L.DROP.open+L.DROP.doors) assert(tuck==0 and doors==0,"shut again")
local empty={forts={{kind="huge",x=0,z=20000}},hills={}}
assert(L.noDrop(empty,{1,1,1},{},3000,20000)==nil and L.noDrop(empty,{1,1,1},{},0,20000) and L.noDrop(empty,{1,1,1},{},3000,0) and L.noDrop(empty,{1,3,1},{},3000,0)==nil)
assert(L.noDrop(empty,{1,1,1},L.posts({1,1,1}),12000,24000) and L.noDrop(empty,{1,1,1},{},99999,0))
return most
`,'test',true)()
console.log('Passed: the mega map has its forts, sectors, turns, hiveliners and drops right; at most '+most+' pieces of cover to a sector')
