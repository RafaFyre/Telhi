// Runs the start-up self-checks of Field.luau and the pure rules, on the real Config: one that fails in Studio stops the whole server.
// npm install --no-save luau-web@1.5.1 && node tools/test-selfchecks.mjs
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../src/'+f+'.luau',import.meta.url),'utf8').replaceAll('\r','')
const section=(src,a,b)=>{const i=src.indexOf(a),j=src.indexOf(b,i);if(i<0||j<0)throw Error('Missing '+a);return src.slice(i,j)}
const shared=['Config','Units','Guns','Gear','Keywords','Traits','Rules','BugNet','Warband','WorldMap','Factions','Sides','Armory','Progression','WeaponUpgrades']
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
