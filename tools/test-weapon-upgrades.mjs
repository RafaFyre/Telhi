// Weapon upgrades: the real shop code (Progress.luau) checks class, price, level and mode, takes the Coin once, and a save survives loading.
// npm install --no-save luau-web@1.5.1 && node tools/test-weapon-upgrades.mjs
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../src/'+f+'.luau',import.meta.url),'utf8').replaceAll('\r','')
const gear=read('shared/Gear').split('Gear.classes = {')[1].split('-- on: the part it goes over')[0]
// the modelled guns, as Gear.luau adds them
const guns=`Gear.weapons={} do local Guns=(function() ${read('shared/Guns')}\nend)() local script,CFrame={Parent={}},{} local function require() return Guns end\n${read('shared/Gear').split('-- The modelled guns')[1].split('\n').slice(1).join('\n').split('-- Whether a unit')[0]} end`
const progress=read('server/Progress').split('local Progress = {}')[1].split('-- Coin bought with Robux')[0]
const state=await LuauState.createAsync()
try{
 console.log(await state.loadstring(`
local saved,json={},nil
local function copy(t) if type(t)~="table" then return t end local o={} for k,v in t do o[k]=copy(v) end return o end
local HttpService={JSONEncode=function(_,t) json=copy(t) return "json"..math.random() end,JSONDecode=function() return json end}
local Color3={fromRGB=function() return {} end}
local game={GetService=function() return HttpService end}
local typeof=type
local script={Parent={Gear="Gear",WeaponUpgrades="WeaponUpgrades",SaveKey="key",LoadSave="load",Remote="remote"}}
local cmd
local mods={key=function(a,b) return a..b end,load=function(store,a,b) return pcall(store.GetAsync,store,a..b) end,remote=function() return {OnServerEvent={Connect=function(_,f) cmd=f end}} end}
local function require(x) return mods[x] end
local Gear={}
Gear.classes = {${gear}
${guns}
mods.Gear=Gear
local WeaponUpgrades=(function() ${read('shared/WeaponUpgrades')}
end)()
mods.WeaponUpgrades=WeaponUpgrades
local Progression=(function() ${read('shared/Progression')}
end)()
local store={GetAsync=function(_,k) return copy(saved[k]) end,UpdateAsync=function(_,k,f) saved[k]=copy(f(copy(saved[k]))) return copy(saved[k]) end}
local Players,ReplicatedStorage,HeroBody={GetPlayers=function() return {} end},{},{}
local arsenal={Melee="Branch",Ranged="Pistol"}
local kett={id="kett",arsenal=arsenal,weaponTags={Melee="Super Heavy",Ranged="Light"},hp=160,damage=20,ap=1,heft=5,lightArmor=3,heavyArmor=1}
local locked={id="oru",price=1,bxp=1,arsenal=arsenal,weaponTags={Melee="Heavy",Ranged="Light"}}
local Heroes={byId={kett=kett,oru=locked},unlocked=function(h) return h==kett end,equipped=function(_,h) return h end,mine=function() return kett end,
 choices=function(h,c) return if h~=kett then {} elseif c=="Melee" then {"Branch","Hammer"} else {"Pistol"} end}
local warn=function(m) error(m) end
local Progress={} local Score={earn=function() end,kill=function() end}
${progress}
local plr={UserId=7,Name="x",Parent=true,at={}}
function plr:GetAttribute(k) return self.at[k] end
function plr:SetAttribute(k,v) self.at[k]=v end
saved.h_7={coin=5000,bxp=0,heroes={kett={level=2,skills={hp1=true}}}} -- saved before there were upgrades
Progress.load(plr)
local function level(id) local r=saved.h_7.heroes.kett return r.weapons and r.weapons[id] end
cmd(plr,"weapon","kett","wideSwing")
assert(level("wideSwing")==1 and plr.at.Bank==4000 and saved.h_7.coin==4000,"bought and saved")
assert(saved.h_7.heroes.kett.level==2 and saved.h_7.heroes.kett.skills.hp1,"the rest is kept")
local h=Progression.apply(plr,kett)
assert(h.splash==2 and h.hp==168 and not kett.splash,"and on the hero")
cmd(plr,"weapon","kett","deadWeight") -- Heavy only
cmd(plr,"weapon","kett","nope") cmd(plr,"weapon","kett",5) cmd(plr,"weapon","kett")
cmd(plr,"weapon","oru","wideSwing") -- not unlocked
plr.at.Mode="Onslaught" cmd(plr,"weapon","kett","wideSwing") plr.at.Mode=nil
assert(level("wideSwing")==1 and saved.h_7.coin==4000 and not level("deadWeight"),"refused")
cmd(plr,"weapon","kett","wideSwing")
assert(level("wideSwing")==2 and saved.h_7.coin==1500)
cmd(plr,"weapon","kett","wideSwing")
assert(level("wideSwing")==2 and saved.h_7.coin==1500,"can't afford III")
Progress.earn(plr,20000,0)
cmd(plr,"weapon","kett","wideSwing") cmd(plr,"weapon","kett","wideSwing")
assert(level("wideSwing")==3 and saved.h_7.coin==16500,"three levels, no more")
cmd(plr,"weapon","kett","hairTrigger")
assert(level("hairTrigger")==1,"its ranged weapon's too")
local w=saved.h_7.heroes.kett.weapons
w.junk,w.wideSwing,w.hairTrigger=2,99,"x"
local function worn() return saved.h_7.heroes.kett.arsenal end
cmd(plr,"equip","kett","Hammer")
assert(worn().Melee=="Hammer" and not worn().Ranged and saved.h_7.coin==15500,"a weapon is equipped, free, and saved")
cmd(plr,"equip","kett","Shotgun") cmd(plr,"equip","kett",5) cmd(plr,"equip","kett") cmd(plr,"equip","oru","Hammer")
plr.at.Mode="Onslaught" cmd(plr,"equip","kett","Branch") plr.at.Mode=nil
assert(worn().Melee=="Hammer" and not worn().Ranged and not saved.h_7.heroes.oru,"what it can't carry, or in battle, is refused")
worn().Ranged="Shotgun" -- a save from before the rules changed
w=saved.h_7.heroes.kett.weapons
w.junk,w.wideSwing,w.hairTrigger=2,99,"x"
Progress.load(plr)
w=json.kett.weapons
assert(json.kett.arsenal.Melee=="Hammer" and not json.kett.arsenal.Ranged,"loaded, less what it can't carry")
assert(w.wideSwing==3 and not w.junk and not w.hairTrigger,"a bad save is cleaned")
return "Passed: upgrades are priced, checked, saved, loaded and put on the hero"
`,'weapon-upgrades',true)())
}finally{state.destroy()}
