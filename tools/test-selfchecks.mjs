// Runs the start-up self-checks of Field.luau and the pure rules, on the real Config: one that fails in Studio stops the whole server.
// npm install --no-save luau-web@1.5.1 && node tools/test-selfchecks.mjs
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../src/'+f+'.luau',import.meta.url),'utf8').replaceAll('\r','')
const section=(src,a,b)=>{const i=src.indexOf(a),j=src.indexOf(b,i);if(i<0||j<0)throw Error('Missing '+a);return src.slice(i,j)}
const shared=['Config','Units','SpiderLord','Guns','Gear','Keywords','Traits','Rules','BugNet','Warband','WorldMap','Factions','Sides','AtlasSites','AtlasFronts','OnslaughtAtlas','WorldWar','Armory','Progression','WeaponUpgrades']
const run=async(name,after)=>{
 const state=await LuauState.createAsync()
 try{
  await state.loadstring(`
local any any=setmetatable({},{__index=function() return any end,__call=function() return any end,__mul=function() return any end,__add=function() return any end,__sub=function() return any end,__unm=function() return any end,__div=function() return any end})
local Vector3=setmetatable({new=function(x,y,z) return vector.create(x or 0,y or 0,z or 0) end,zero=vector.zero,one=vector.one,xAxis=vector.create(1,0,0),yAxis=vector.create(0,1,0),zAxis=vector.create(0,0,1)},{})
local CFrame,Color3,Enum,Instance,NumberRange,Random,workspace,Vector2,UDim2,ColorSequence,NumberSequence,BrickColor,TweenInfo=any,any,any,any,any,any,any,any,any,any,any,any,any
local typeof=function(v) return if type(v)=="vector" then "Vector3" else type(v) end
local task={spawn=function() end,wait=function() end,defer=function() end,delay=function() end}
local function named(kind) return setmetatable({},{__index=function(_,k) return if k=="Parent" then named(kind) elseif k=="Shared" then named("shared") else kind.."/"..k end}) end
local game={GetService=function(_,s) return if s=="ReplicatedStorage" then named("shared") else any end}
local loaded,src={},{}
local function require(id) if loaded[id]==nil then loaded[id]=if src[id] then src[id](named(string.split(id,"/")[1])) else any end return loaded[id] end
${shared.map(m=>`src["shared/${m}"]=function(script)\n${read('shared/'+m)}\nend`).join('\n')}
src["server/Mass"]=function()
 local Mass=setmetatable({},{__index=any}) local F=require("shared/Config").Field
${section(read('server/Mass'),'local BIG_ROWS','function Mass.centre')}
 return Mass
end
src["server/Bugs"]=function()
 local Bugs=setmetatable({},{__index=function(_,k) return if k=="spatial" then nil else any end}) local CLEAR=1
 local F=require("shared/Config").Field
 local function heroOwned() return false end
${section(read('server/Bugs'),'function Bugs.join(','-- Where a block')}
${section(read('server/Bugs'),'function Bugs.aloft','\nend\n')}
end
 return Bugs
end
src["server/Field"]=function(script)
${read('server/Field')}
end
${after}
`,name,true)()
  console.log('ok   '+name)
 }catch(e){console.log('FAIL '+name+': '+e.message.split('\n')[0]);process.exitCode=1}finally{state.destroy()}
}
await run('Field','require("server/Field")')
for(const m of ['Rules','BugNet','Warband']) await run(m,`require("shared/${m}").selfTest()`)
// Match weapon tiers: flat damage for a melee weapon, a share of its own for a gun, whose shots carry it.
await run('Armory',`
local Catalog=require("shared/Armory")
local active
local Heroes={mine=function() return active end}
local os=os
local saved={{owned={HeroWeapons1=true,HeroWeapons2=true}}}
local Armory={swinging={}}
${section(read('server/Armory'),'function Armory.hero(','-- Whether a Base item')}
local plr={UserId=1,GetAttribute=function() return "Onslaught" end}
active={damage=20,ap=1}
local h=Armory.hero(plr)
assert(h.damage==35 and h.ap==4 and active.damage==20,"melee tiers are flat")
active={damage=10,ap=1,gun={damage=10,ap=1}}
h=Armory.hero(plr)
assert(math.abs(h.gun.damage-13)<1e-9 and h.gun.ap==4 and h.damage==h.gun.damage and active.gun.damage==10,"gun tiers are a share")
saved[1].owned={HeroArmor1=true}
h=Armory.hero(plr)
assert(h.gun.damage==10 and h.lightArmor==10,"armor leaves the gun alone")
saved[1]=nil
active={damage=20,ap=1,toughness=.9,guard=.1}
assert(Armory.hero(plr).toughness==.9,"Unstoppable only while swinging")
Armory.swinging[plr]=os.clock()+60
assert(math.abs(Armory.hero(plr).toughness-.81)<1e-9,"Unstoppable")
`)
// A blow that strikes many sounds once, as a kill if any died (server/Defense.luau).
await run('Hitmarker',`
local queue,sent={},{}
local task={defer=function(f) table.insert(queue,f) end}
local kills=0 local Progress={kill=function() kills+=1 end}
local Defense,remote={},{FireClient=function(_,p,kind) table.insert(sent,kind) end}
${section(read('server/Defense'),'local marks = {}','return Defense')}
local p={Parent=1}
local function blow(...) for _,b in {...} do Defense.mark(p,{hp=b[1]},b[2]) end for _,f in queue do f() end table.clear(queue) end
blow({5,3},{0,3},{4,3}) blow({5,3}) blow({5,0}) Defense.mark(nil,{hp=0},3)
assert(table.concat(sent,",")=="Kill,Hit" and #queue==0,table.concat(sent,","))
blow({-5,3})
assert(kills==1,"a blow on one already dead is no second kill")
`)
// Every Location on the world map, as Director.start draws its battle: the nations with armies field their own, defending and attacking.
await run('Armies',`
local V2={}
Vector2={new=function(x,y) return setmetatable({X=x,Y=y},V2) end}
V2.__add=function(a,b) return Vector2.new(a.X+b.X,a.Y+b.Y) end
V2.__sub=function(a,b) return Vector2.new(a.X-b.X,a.Y-b.Y) end
V2.__mul=function(a,b) return Vector2.new(a.X*b,a.Y*b) end
V2.__unm=function(a) return a*-1 end
V2.__index=function(a,k) local m=math.sqrt(a.X^2+a.Y^2) return if k=="Magnitude" then m elseif k=="Unit" then a*(1/m) else nil end
local Atlas,WorldWar,Sides=require("shared/OnslaughtAtlas"),require("shared/WorldWar"),require("shared/Sides")
local ARMY={ant={"Black Ant Empire","Ant Warrior"},redant={"Red Ant Empire","Red Ant Warrior"},bee={"Bee Kingdom","Bee Swordsman"},rodent={"Rodent Republic","Axe Mouse"},spider={"Spider Conclave","Spider Assassin"},flea={"Flea League","Roach Warrior"}}
for id,n in {spider=2,rodent=4} do
 assert(#Sides.byId[id].beasts==n and Sides.byId[id].rebels.beasts,id.." fields its Lobby Beasts, and so does its rival house")
 for _,name in Sides.byId[id].beasts do assert(table.find(require("shared/Warband").FORTRESSES,name),"no such Lobby Beast: "..name) end
end
local idOf={}
for id,a in ARMY do idOf[a[1]]=id end
local defended,attacked={},{}
local function own(side,region)
 local id=idOf[region]
 if not id then return end
 assert(side.id==id,region.." fields "..side.name)
 assert(side.line[1] and side.general and side.engineer and side.hero)
 local has=false
 for _,u in side.line do has=has or u.name==ARMY[id][2] end
 assert(has,region.." without its line infantry")
 local boss=false
 for _,u in side.line do boss=boss or table.find(u.keywords,"Miniboss")~=nil end
 assert(boss,region.." has no miniboss for the event (Missions.luau) and Clash")
 return id
end
for turn=0,40 do
 local t=1.8e9+turn*700
 for _,city in Atlas.list do
  if city.ruin then continue end
  local from=WorldWar.attacker(city,t)
  for _,r in {0,.3,.6,.999} do
   Sides.draw(city,from,r,r)
   local d,a=own(Sides.ours,city.region),own(Sides.theirs,from.region)
   if d then defended[d]=true end
   if a then attacked[a]=true end
  end
 end
end
for id in ARMY do assert(defended[id] and attacked[id],id.." both defends and attacks") end
`)
