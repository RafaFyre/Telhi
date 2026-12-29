// Weapon tags: every hero has a melee and a ranged one, and they match its loadout. Prints them.
// npm install --no-save luau-web@1.5.1 && node tools/test-weapon-tags.mjs
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../src/shared/'+f+'.luau',import.meta.url),'utf8').replaceAll('\r','')
const heroes=read('Heroes').split('-- The back banner')[0]+'\nreturn Heroes'
const guns=[...fs.readFileSync(new URL('../src/shared/Models/Bugs/Guns.rbxmx',import.meta.url),'utf8').matchAll(/<string name="Name">([^<]+)<\/string><\/Properties><Item class="MeshPart">.*?<url>(rbxassetid:\/\/\d+)<\/url>/g)]
if(new Set(guns.map(g=>g[2])).size!==68)throw Error('every gun needs a mesh of its own')
const models=guns.map(g=>`["${g[1]}"]=true`).join(',')
const places=JSON.parse(fs.readFileSync(new URL('../assets/models/big-bugs-upload/weapons/places.json',import.meta.url),'utf8'))
// the melee ones: each piece as big, and as far ahead of the hand, as it was exported, with a mesh of its own
const nums=(p,tag)=>[...p.match(new RegExp(`name="${tag}">(.*?)</(?:Vector3|CoordinateFrame)>`))[1].matchAll(/<[XYZ]>([^<]+)/g)].map(m=>+m[1])
const melee=[...fs.readFileSync(new URL('../src/shared/Models/Bugs/Weapons.rbxmx',import.meta.url),'utf8').matchAll(/<Item class="Model"><Properties><string name="Name">([^<]+)<\/string><\/Properties>(<Item class="MeshPart">.*)<\/Item>/g)]
places.Minigun=places['Heavy MG'] // (build-weapons.py's GAME_NAMES: for the Dragonfly Gunship; the Elephant Gun is the other gun among them)
const pieces=melee.flatMap(([,n,x])=>x.split('<Item class="MeshPart">').slice(1).map((p,i)=>[n+(i?' Glow':''),p]))
for(const[n,p]of pieces)if(''+nums(p,'CFrame')!==''+places[n].middle||''+nums(p,'size')!==''+places[n].size)throw Error(n+' is not where or as big as it was exported')
if(new Set(pieces.map(([,p])=>p.match(/rbxassetid:\/\/\d+/)[0])).size!==20||melee.length!==19)throw Error('every melee weapon needs a mesh of its own')
const drawn=melee.filter(([,n])=>!['Minigun','Scythe','Butcher Knife','Long Sword','Elephant Gun'].includes(n)) // (the last three are the minibosses': no hero's, so without stats of their own)
 .map(([,n])=>`"${n}"`).join(',')
const state=await LuauState.createAsync()
try{
 console.log(await state.loadstring(`
local any any=setmetatable({},{__index=function() return any end,__call=function() return any end,__mul=function() return any end,__add=function() return any end,__sub=function() return any end,__unm=function() return any end,__div=function() return any end})
local Vector3={new=function(x,y,z) return vector.create(x or 0,y or 0,z or 0) end,zero=vector.zero,one=vector.one,xAxis=vector.create(1,0,0),yAxis=vector.create(0,1,0),zAxis=vector.create(0,0,1)}
local CFrame,Color3,Enum=any,any,any
local models={${models}}
local script={Parent=setmetatable({Models=any},{__index=function(_,k) return k end})}
local Guns=(function() ${read('Guns')}
end)()
local function require() return Guns end
local Gear=(function() ${read('Gear')}
end)()
local SpiderLord=(function() local function require() return Gear end ${read('SpiderLord')}
end)()
local mods={Gear=Gear,SpiderLord=SpiderLord,Config=any,Keywords=any,Progression=any,Units=any,Factions=any}
local function require(k) return mods[k] end
local Heroes=(function() ${heroes}
end)()
local n=0
for name,g in Guns.list do -- the modelled guns: each has a mesh of its own, and stands as a weapon
 local s=Gear.stats[name]
 n+=1
 assert(models[g.looks or name],name.." has no model in Guns.rbxmx")
 assert(not (g.looks and models[name]),name.." has its own model now: take its looks out of Guns.luau")
 assert(Gear.weapons[name].from[2]==(g.looks or name) and Gear.tags[name].weight==g.class and s.damage==g.damage and s.gun.rate==g.rate and s.gun.range and s.gun.clip and s.gun.reload and s.gun.shellSpeed and s.gun.shell and s.gun.kick,name)
end
assert(n==68,n)
for _,name in {${drawn}} do
 local from=Gear.weapons[name].from
 assert(from[1]=="Weapons" and from[2]==name,name)
 assert(Gear.stats[name] and Gear.tags[name].category=="Melee",name)
end
do -- Zil's sets of weapons (Adaptable Peons): each its own two to fight with, which his arms hold
 local z=Heroes.byId.zil
 for _,name in SpiderLord.order do
  local k,l=z.kits[name],SpiderLord.loadouts[name]
  assert(k.kit==name and k.id=="zil" and k.weapons==l.weapons and k.secondary.weapons==l.weapons and k.secondary.holds==l.holds,name)
  assert(k.weapon==l.uses[1] and k.secondary.weapon==l.uses[2] and k.resting==l.uses[2] and k.secondary.resting==l.uses[1],name.." uses")
  for _,x in {k,k.secondary} do local w=Gear.stats[x.weapon] assert(x.damage==w.damage and (x.gun~=nil)==(w.gun~=nil),name.." "..x.weapon) end
 end
end
local out={}
for _,h in Heroes.list do
 local t=h.weaponTags
 for _,x in {h,h.secondary} do -- all its damage is its weapon's
  local w=Gear.stats[x.weapon]
  assert(x.damage==w.damage and x.ap==w.ap and x.heft==w.heft and (x.gun~=nil)==(w.gun~=nil) and (not x.gun or x.gun.damage==w.damage and x.gun.ap==w.ap and x.gun~=w.gun),h.id.." "..x.weapon)
 end
 assert(t.Melee and t.Ranged,h.id.." needs both tags")
 assert(h.secondary.weaponTags==t,h.id.." keeps its tags when it switches weapon")
 assert(h.speed and h.secondary.speed==h.speed,h.id.." needs a speed")
 table.insert(out,string.format("%-8s speed %d   Melee %-12s Ranged %-12s %s, then %s",h.id,h.speed,t.Melee,t.Ranged,h.weapon,h.secondary.weapon))
end
local function is(id,m,r) local t=Heroes.byId[id].weaponTags assert(t.Melee==m and t.Ranged==r,id) end
assert(Heroes.byId.vey.speed==18 and Heroes.byId.ace.speed==16 and Heroes.byId.kett.speed==14,"speed goes by size")
is("kett","Super Heavy","Light") is("maus","Medium","Heavy") is("pillbug","Heavy","Super Heavy") is("kaido","Light","Light") is("nix","Light","Heavy") is("sara","Medium","Medium") is("armet","Heavy","Medium")
for _,id in {"captain","armet"} do -- Heavy melee, Light ranged and any shotgun
 local h=Heroes.byId[id]
 assert(h.arsenal.Melee=="Masher" and h.arsenal.Ranged=="Shotgun" and h.weapon=="Masher" and h.secondary.weapon=="Shotgun" and h.secondary.gun.pellets==8,id)
 for _,n in {"Hammer","Pistol","Hand Cannon","Shotgun","Saiga 12K","Shorty 12g"} do assert(Heroes.canWield(h,n),id.." "..n) end
 for _,n in {"Great Axe","Sword","Branch","Claws","Gun","Carbine","Heavy MG"} do assert(not Heroes.canWield(h,n),id.." "..n) end
end
do -- the equipment screen: what each may be given, and the hero with it
 local cap,kett=Heroes.byId.captain,Heroes.byId.kett
 assert(table.concat(Heroes.choices(cap,"Melee"),",")=="Hammer,Kanabo,Masher,Sledge Hammer,Storm Axe","Fists and a unit's Great Axe can't be handed to him")
 local r=Heroes.choices(cap,"Ranged")
 assert(#r>20 and table.find(r,"Shotgun") and table.find(r,"Pistol") and not table.find(r,"Fireball") and Gear.tags[r[1]].weight=="Light" and r[#r]=="Super Shotgun","his guns, lightest first")
 assert(table.concat(Heroes.choices(kett,"Melee"),",")=="Hammer,Kanabo,Masher,Sledge Hammer,Storm Axe,Branch,Great Kanabo,Jishin Kanabo,Super Masher" and #Heroes.choices(kett,"Ranged")==20,"his own Branch, and any Heavy")
 assert(table.concat(Heroes.choices(Heroes.byId.zell,"Ranged"),","):find("Piercing Gun") and table.concat(Heroes.choices(Heroes.byId.mereum,"Melee"),",")=="Scepter" and table.concat(Heroes.choices(Heroes.byId.kaido,"Melee"),",")=="Fork,Knife,Light Fists,Razor Dagger","its own always counts")
 local e=Heroes.equip(cap,{Melee="Hammer",Ranged="Hand Cannon"})
 assert(e.weapon=="Hammer" and e.poses==cap.poses and not e.weapons and e.secondary.weapon=="Hand Cannon" and e.secondary.weapons.right=="Hand Cannon" and not e.secondary.poses and e.weaponTags.Ranged=="Light" and e.secondary.weaponTags==e.weaponTags)
 assert(Heroes.equip(cap,{Melee="Hammer",Ranged="Hand Cannon"})==e and cap.weapon=="Masher" and cap.weaponTags.Ranged=="Medium","one table a choice, his own untouched")
 assert(Heroes.equip(cap,nil)==cap and Heroes.equip(cap,{Melee="Shotgun",Ranged="Carbine"})==cap and Heroes.equip(kett,{Melee="Sword"})==kett,"what it can't carry is ignored")
 local k=Heroes.equip(kett,{Melee="Hammer"})
 assert(k.weapon=="Hammer" and k.weapons.right=="Hammer" and not k.poses and k.secondary.weapon=="Hand Cannon" and k.weaponTags.Melee=="Heavy","Kett puts his Branch down")
 local s=Heroes.equip(Heroes.byId.sara,{Ranged="Carbine"})
 assert(s.weapon=="Sword" and s.secondary.weapon=="Carbine" and s.secondary.weapons.right=="Carbine" and s.abilities[1].kind=="power","Sara switches as anyone does")
 local a=Heroes.equip(Heroes.byId.ace,{Ranged="Box LMG"})
 assert(a.weapon=="Box LMG" and a.gun and a.weapons.right=="Box LMG" and a.secondary.weapon=="Sword" and not a.secondary.gun,"a shooter keeps its gun first")
end
for _,h in Heroes.list do -- a second weapon each, of the other category
 local s=h.secondary
 assert(Heroes.canSwitch(h) and s and h.wields,h.id)
 if s then
  assert((h.gun~=nil)~=(s.gun~=nil) and (h.build and s.weapons==h.weapons or not h.build and Gear.ranged(s.weapons)==(s.gun~=nil)) and Heroes.canSwitch(s),h.id.." second weapon")
  assert(if s.gun then not s.poses and not s.mace else s.heft and not s.heavyGun,h.id.." fights the second weapon's way")
 end
end
return table.concat(out,"\\n").."\\nPassed: every hero has a melee and a ranged tag, and a weapon for each"
`,'weapon-tags',true)())
}finally{state.destroy()}
