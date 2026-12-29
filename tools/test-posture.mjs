// Blocking bullets: the real Defense.absorb. A blow fills the posture bar by 20 or more, a bullet by a tenth of that, a Heavy Bullet or a shell in full.
// npm install --no-save luau-web@1.5.1 && node tools/test-posture.mjs
import assert from 'node:assert/strict'
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../src/'+f+'.luau',import.meta.url),'utf8').replaceAll('\r','')
const state=await LuauState.createAsync()
for(const f of ['server/Bugs','server/Defense','shared/Gear','shared/Units'])state.loadstring(read(f),f,true) // compiles
const tagged=[...(read('shared/Guns')+read('shared/Gear')).matchAll(/^\t\["([^"]+)"\] = .*heavyBullet = true/gm)].map(m=>m[1])
assert.deepEqual(tagged,['Hand Cannon','Heavy MG'])
assert(read('server/Bugs').includes('hero.toughness,stagger,Defense.bullet(s))'),'shots go through it')
assert(read('server/Bugs').includes('Rules.stagger(s.shell, o.stats.mass) * Defense.bullet(s)'),'and so do their stuns')
console.log(await state.loadstring(`
local clock=100
local os={clock=function() return clock end}
local math=setmetatable({clamp=function(n,a,b) return math.max(a,math.min(b,n)) end},{__index=math})
local task={spawn=function() end}
local player={GetAttribute=function() return "Clash" end}
local Players={GetPlayerFromCharacter=function() return player end}
Players.Shared={}
local game={GetService=function() return Players end}
local press
local remote={FireClient=function() end,OnServerEvent={Connect=function(_,f) press=f end}}
local script={Parent={Remote="Remote",HeroBody="HeroBody",Progress="Progress"}}
local function require(m) return if m=="Remote" then function() return remote end else {parry=function() end} end
local workspace={}
local Defense=(function()
${read('server/Defense')}
end)()
local function blocked(shot,damage)
 local h={MaxHealth=100,Health=100,a={}}
 function h:SetAttribute(k,v) self.a[k]=v end
 function h:GetAttribute(k) return self.a[k] end
 h.Parent={FindFirstChildOfClass=function() return h end,FindFirstChild=function() return {} end}
 player.Character=h.Parent
 press(player,"Block")
 clock+=2 -- past the parry
 assert(Defense.absorb(h,damage,function() end,shot and Defense.bullet(shot)),"blocked")
 return h.a.Poise
end
local function near(a,b) assert(math.abs(a-b)<1e-9,a.." not "..b) end
near(blocked(nil,5),20) near(blocked(nil,50),50) -- blows, as before
near(blocked({},5),2) near(blocked({},50),5)
near(blocked({heavyBullet=true},5),20)
near(blocked({splash=6,lob=true},50),50) near(blocked({bolt=true},5),20)
return "Passed: bullets do a tenth of the posture damage, Heavy Bullets and shells all of it"
`,'posture',true)())
