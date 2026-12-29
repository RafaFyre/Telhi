// Every gun really fires at its own rate: the timing lines of the client (Hero.client) and the server (Main.server), run against each other at 60 and 30 frames a second with an uneven network.
// npm install --no-save luau-web@1.5.1 && node tools/test-fire-rate.mjs
import assert from 'node:assert/strict'
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../src/'+f+'.luau',import.meta.url),'utf8').replaceAll('\r','')
const line=(s,start)=>{const l=s.split('\n').filter(l=>l.trim().startsWith(start));assert.equal(l.length,1,start);return l[0]}
const client=read('client/Hero.client'),server=read('server/Main.server')
const state=await LuauState.createAsync()
for(const f of ['client/Hero.client','server/Main.server','server/AiHeroes'])state.loadstring(read(f),f,true) // compiles
const guns=[...read('shared/Guns').matchAll(/\["([^"]+)"\] = \{ kind = .*?\brate = ([\d.]+)/g),...read('shared/Gear').matchAll(/^\t\[?"?([\w ]+?)"?\]? = .*gun = \{.*?\brate = ([\d.]+)/gm)]
assert.equal(guns.length,76)
const run=state.loadstring(`
local time=0
local os={clock=function() return time end}
local rate,fps,seed=...
local hero={gun={rate=rate}}
local gun,plr,player=hero.gun,1,1
local Heroes={mine=function() return hero end}
local function strikeEvery() return rate end
local lastSwing,lastStrike=-math.huge,{}
local rng=seed
local function random() rng=(rng*1103515245+12345)%2147483648 return rng/2147483648 end
local sent,landed={},0
for i=1,20*fps do
 time=100+i/fps
 local fire=false
 ${line(client,'if os.clock() - lastSwing >= strikeEvery()')}
  fire=true
 end
 if fire then
  ${line(client,'lastSwing = if gun then')}
  table.insert(sent,time+0.05+random()*0.03)
 end
end
local at=0
for _,t in sent do
 at=math.max(at,math.ceil(t*60)/60) -- in order, on a server frame
 local now,cooldown=at,rate
 if now-(lastStrike[plr] or 0)>=cooldown then
  ${line(server,'lastStrike[plr] = if hero.gun then')}
  landed+=1
 end
end
return landed
`,'rate',true)
let worst=1
for(const [,name,r] of guns)for(const fps of [60,30]){
 const landed=(await run(+r,fps,7))[0]??0,share=landed/(20/r)
 worst=Math.min(worst,share)
 assert(share>0.95&&share<1.05+r/20,`${name} at ${fps} fps: ${landed} shots in 20 s, wanted ${Math.round(20/r)}`)
}
console.log(`Passed: ${guns.length} guns fire at their rate (the slowest at ${Math.round(worst*100)}%)`)
