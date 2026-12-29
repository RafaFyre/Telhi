// Creeps run out from under artillery: the real Bugs.scatter and the step's own dodge lines. And every creep's gun fires at its own rate on a 10 Hz tick that comes early and late.
// npm install --no-save luau-web@1.5.1 && node tools/test-dodge.mjs
import assert from 'node:assert/strict'
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../src/'+f+'.luau',import.meta.url),'utf8').replaceAll('\r','')
const cut=(s,a,b)=>{const i=s.indexOf(a),j=s.indexOf(b,i);if(i<0||j<0)throw Error('Missing '+a);return s.slice(i,j)}
const bugs=read('server/Bugs')
const state=await LuauState.createAsync()
for(const f of ['server/Bugs','server/Structures','shared/Units'])state.loadstring(read(f),f,true) // compiles
console.log(await state.loadstring(`
local clock=100
local os={clock=function() return clock end}
local Vector3={new=function(x,y,z) return {X=x,Y=y,Z=z} end}
local HIT=4
local function cellKey(x,z) return x*10000+z end
local hits,Bugs={},{}
${cut(bugs,'local REACT','-- A shot of `s` (shell')}
local all={}
local function bug(x,z,faction,isHero)
 local b={id=#all+1,px=x,pz=z,x=x,z=z,faction=faction or "foe",radius=1,s=0,isHero=isHero}
 table.insert(all,b)
 local k=cellKey(x//HIT,z//HIT)
 hits[k]=hits[k] or {} table.insert(hits[k],b)
 return b
end
local function goalOf(b,now,wings)
 local goal,over="orders",true
 ${cut(bugs,'		local d = b.dodge\n','		if best and s.traits.bomber and not b.hold then')}
 return goal,over
end
local middle,edge,far,mine,hero=bug(50,50),bug(55,50),bug(58.5,50),bug(52,50,"us"),bug(51,50,"foe",true)
Bugs.scatter(50,50,6,"us",.75)
assert(middle.dodge and edge.dodge,"both under it run")
assert(not far.dodge and not mine.dodge and not hero.dodge,"not one clear of it, one of the gunner's own, or a hero")
assert(goalOf(edge,100.2)=="orders","takes a moment to notice")
assert(goalOf(edge,100.4,true)=="orders","a flyer is over it")
local g,over=goalOf(edge,100.4)
assert(g.X==58 and g.Z==50 and over==false,"straight out")
g=goalOf(middle,100.4)
assert(math.abs(math.sqrt((g.X-50)^2+(g.Z-50)^2)-8)<1e-9,"out of dead centre too")
local first=edge.dodge
Bugs.scatter(56,50,6,"us",.75) assert(edge.dodge==first,"one shell at a time")
assert(goalOf(edge,100.8)=="orders" and edge.dodge==nil,"back to its orders once it's down")

local n=0
for _,cooldown in {${[...read('shared/Units').matchAll(/shell = .*attackCooldown = ([\d.]+)/g)].map(m=>m[1])}} do
 n+=1
 local cool=cooldown local s,b,shots={ranged=true,attackCooldown=cooldown},{lastAttack=0},0
 for i=1,600 do
  local now=1000+i*.1+((i*7)%5-2)*.008
  if now-b.lastAttack>=s.attackCooldown then
   ${bugs.split('\n').find(l=>l.includes('b.lastAttack = if s.ranged')).trim()}
   shots+=1
  end
 end
 assert(math.abs(shots-60/cooldown)<=2,"a gun every "..cooldown.." s fired "..shots.." times in a minute")
end
return "Passed: dodging, and "..n.." creep guns at their rate"
`,'dodge',true)())
