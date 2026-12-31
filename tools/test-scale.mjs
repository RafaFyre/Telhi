// Scaling war beasts: on the real hides of a turtle, an adult one, a tarantula and a hog, creeps get from every foot to the back;
// then in the real combat code they climb a hostile beast and bite it, go up and ride with their hero, and come down again.
// npm install --no-save luau-web@1.5.1 && node tools/test-scale.mjs
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
import {stand as battle} from './battle-stand.mjs'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../'+f,import.meta.url),'utf8').replaceAll('\r','')
const film=read('tools/film-hero.mjs'),stand=film.slice(film.indexOf('local V={} local function vec'),film.indexOf('local json={}')).replace('${shared}','make("Folder")')
const state=await LuauState.createAsync()
// compiles
for(const f of ['server/Bugs','server/WarTurtle','server/HeroBody','client/BugView','client/WarTurtles.client','client/HeroClimb.client'])state.loadstring(read('src/'+f+'.luau'),f,true)
const beasts=`
local clock=0 local os={clock=function() return clock end}
local Vector3,CFrame,Vector2,Color3
${stand.replace('RunService.p.IsClient=function() return true end','RunService.p.IsClient=function() return false end')}
local vector={magnitude=function(v) return v.Magnitude end,normalize=function(v) return v.Unit end,dot=function(a,b) return a:Dot(b) end}
local shared=setmetatable({},{__index=function(_,k) return k end}) shared.Parent=shared
local src,loaded={},{Wind={direction=function() return vec(1,0,0) end}}
local storage={Shared=shared,FindFirstChild=function() return nil end}
local game={GetService=function(_,s) return if s=="ReplicatedStorage" then storage else {IsClient=function() return false end} end}
local script={Parent=shared}
local function require(k) if not loaded[k] then loaded[k]=src[k]() end return loaded[k] end
${['Shellrazer','ShellrazerSpec','ShellrazerBounds','Beasts','Tarantula','TarantulaBounds','Hog','HogBounds','Scale'].map(m=>`src.${m}=function()\n${read('src/shared/'+m+'.luau')}\nend`).join('\n')}
local Scale,Beasts=require("Scale"),require("Beasts")
loaded.WeaponRooms={defaultName="Juvenile Shellrazer",slots=setmetatable({},{__index=function() return {} end})}
loaded.Bugs,loaded.Config,loaded.Surfaces,loaded.Remote={},{AllyFaction="us"},{ground=function() return 0 end},function() end
local geometry=(function()
${read('src/server/ShellrazerBattery.luau').split('-- Each firing mode owns')[0]}
return geometry
end)()
local NAMES={"Juvenile Shellrazer","Adult Shellrazer","Elder Shellrazer"} for name in Beasts.kinds do table.insert(NAMES,name) end
`
console.log(...await state.loadstring(beasts+`
local said={}
for _,name in NAMES do
 local g=geometry(name) local u=g.unit
 assert(#g.feet>=4,name.." has feet: "..#g.feet)
 local slow=0
 for f,foot in g.feet do for _,side in {-1,1} do
  local p,n=Scale.onto(g.hide,nil,vec(foot.X+side*2*u,2,foot.Z))
  local studs=0
  while studs<80*u and not (n.Y>=Scale.TOP and math.abs(p.X)<1.3*u and math.abs(p.Z)<1.3*u) do p,n=Scale.climb(g.hide,p,n,vec(0,15*u,0),1) studs+=1 end
  assert(studs<80*u,("%s: foot %d, side %d, stuck at %.1f %.1f %.1f, normal %.2f %.2f %.2f"):format(name,f,side,p.X/u,p.Y/u,p.Z/u,n.X,n.Y,n.Z))
  assert(p.Y>12*u,name..": on its back, not at "..p.Y/u)
  slow=math.max(slow,studs/u)
 end end
 table.insert(said,("%s %.0f"):format(name,slow))
end
return "Passed: from every foot to the back, in units climbed at most: "..table.concat(said,", ")
`,'scale',true)())
state.destroy()
console.log(await battle(`
local Bugs,Units,Climb,Scale=req("Bugs"),req("Units"),req("Climb"),req("Scale") local Config=req("Config") local US,FOE=Config.AllyFaction,"Enemy"
local man,walker for _,u in Units.list do if not u.ranged and not u.flight and not u.traits.fly and not u.traits.focus and not u.girth and u.hp<200 then if Climb.climbs(u) then man=man or u else walker=walker or u end end end
assert(man and walker,"one that climbs and one that doesn't")
local function piece(cf,half,round) return {group="body",cf=cf,rest=cf,half=half,round=round} end
local hide={piece(CFrame.new(6,6,8),Vector3.new(2,7,2)),piece(CFrame.new(-6,6,8),Vector3.new(2,7,2)),piece(CFrame.new(6,6,-8),Vector3.new(2,7,2)),piece(CFrame.new(-6,6,-8),Vector3.new(2,7,2)),piece(CFrame.new(0,62,0),Vector3.new(10,50,14),true)}
hide[5]=piece(CFrame.new(0,12,0),Vector3.new(11,5,15),true) table.insert(hide,piece(CFrame.new(0,71,0),Vector3.new(6,1,8))) hide[6]=piece(CFrame.new(0,16,0),Vector3.new(7,1.5,9))
local feet={Vector3.new(6,0,8),Vector3.new(-6,0,8),Vector3.new(6,0,-8),Vector3.new(-6,0,-8)}
local beastStats=table.clone(man) beastStats.hp,beastStats.speed,beastStats.damage,beastStats.aggro,beastStats.mass,beastStats.girth,beastStats.keywords=1e6,0,0,0,200,8,{"Reptile"}
local function beast(side,x,z) local b=Bugs.spawn(side,beastStats,Vector3.new(x,0,z)) local t={b=b,fx=0,fz=-1,k=1,geometry={hide=hide,feet=feet,unit=1.1}} b.beast=t return t,b end
local function clear() for _,b in table.clone(Bugs.list) do b.hp=0 end run(.5) end
-- eight on a hostile beast, which walks off with them and turns
local t,b=beast(FOE,0,0) local gang={} for i=1,8 do gang[i]=Bugs.spawn(US,man,Vector3.new(-14+i*4,0,30)) end local flat=Bugs.spawn(US,walker,Vector3.new(0,0,32))
local highest=0 run(12,function() for _,g in gang do if g.mount then highest=math.max(highest,g.hover) end end end)
local on=0 for _,g in gang do if g.mount and g.mount.t==t then on+=1 end end
assert(on>=6,"they climb it: "..on.." of 8") assert(highest>14,"to its back: "..highest) assert(not flat.mount,"one that doesn't climb stays down")
local hp=b.hp run(3) assert(b.hp<hp,"and bite it")
local packed=0 for _,g in gang do if g.mount then local p=Bugs.posOf(g) assert(math.abs(p.Y-g.y-g.hover)<.1) packed+=1 end end
for i=1,60 do b.x+=.5 t.fx,t.fz=math.sin(i/40),-math.cos(i/40) run(.05) end run(.2)
for _,g in gang do if g.mount then assert(math.abs(g.x-b.x)<16 and math.abs(g.z-b.z)<20,"carried: "..g.x-b.x) end end
on=0 for _,g in gang do if g.mount then on+=1 end end assert(on>=6,"still on: "..on)
-- a blow on top doesn't throw one off; the beast's death drops them, and they land
local top for _,g in gang do if g.mount and g.mount.n.Y>=Scale.TOP then top=g end end assert(top,"one on top") Bugs.knock(top,Vector3.new(top.x+3,0,top.z),8) assert(top.mount and not top.air)
b.hp=0 run(.2) for _,g in gang do assert(not g.mount) end run(3) for _,g in gang do assert(not g.air and (g.hover or 0)==0,"down on the ground") end
clear()
-- with their hero: up when he is, and down when he is
local mine,mb=beast(US,200,0) local p=new("Player","One") p.UserId=1 local c,h,r=body(Vector3.new(200,3,24),1e5) p.Character=c p.hero=req("Heroes").list[1] table.insert(players,p) Bugs.beastAt=function(at) return if at.Y>8 then mine else nil end
local own={} for i=1,6 do own[i]=Bugs.spawn(US,man,Vector3.new(190+i*3,0,30),p,i) end run(3) for _,g in own do assert(not g.mount,"he's on the ground, and so are they") end
r.CFrame=CFrame.new(200,20.5,0) run(12) on=0 for _,g in own do if g.mount and g.mount.t==mine then on+=1 end end assert(on>=5,"up with him: "..on.." of 6")
r.CFrame=CFrame.new(200,3,30) run(5) for _,g in own do assert(not g.mount and not g.air,"and down with him") end
return "Passed: creeps climb a beast to bite it, ride it, fall off it dead, and go up and down with their hero"
`,'scale battle'))
