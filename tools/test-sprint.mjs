// Sprinting (server/Abilities.luau): any hero, on top of whatever else is speeding or slowing it, and back to its own pace.
// npm install --no-save luau-web@1.5.1 && node tools/test-sprint.mjs
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../src/'+f+'.luau',import.meta.url),'utf8').replaceAll('\r','')
const cut=(s,a,b)=>{const i=s.indexOf(a),j=s.indexOf(b,i);if(i<0||j<0)throw Error('Missing '+a);return s.slice(i,j)}
const src=read('server/Abilities')
const state=await LuauState.createAsync()
for(const f of ['server/Abilities','server/HeroBody','client/Hero.client','client/HeroFlight.client','client/BugAnim.client','client/Drill.client'])state.loadstring(read(f),f,true) // compiles
console.log(await state.loadstring(`
${cut(src,'local SPRINT = ','local FIRE =')}
${cut(src,'local function setWalk','-- Moves a hero')}
local hum={at={Walk=18,BaseWalk=18},WalkSpeed=18}
function hum:GetAttribute(k) return self.at[k] end
function hum:SetAttribute(k,v) self.at[k]=v end
local function sprint(on)
${cut(src,'		if (hum:GetAttribute("Sprinting")==true)','		return\n')}
end
local function pace(v,why) assert(math.abs(hum.WalkSpeed-v)<1e-6,why..": "..hum.WalkSpeed) end
sprint(false) pace(18,"nothing to stop")
sprint(true) pace(28.8,"sprints") sprint(true) pace(28.8,"only once") sprint(false) pace(18,"stops")
setWalk(hum,normalWalk(hum)*.5) sprint(true) pace(14.4,"sprints while slowed")
setWalk(hum,normalWalk(hum)) pace(28.8,"still sprinting when the slow ends") sprint(false) pace(18,"stops")
setWalk(hum,0) sprint(true) pace(0,"hunkered down") sprint(false) setWalk(hum,normalWalk(hum)) pace(18,"up again")
return "Passed: sprinting"
`,'sprint',true)())
state.destroy()
