// A melee unit's sidearm (Units.luau): the step's own lines fire it at its own rate, at what it's after, and never through a wall.
// npm install --no-save luau-web@1.5.1 && node tools/test-sidearm.mjs
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
import fs from 'node:fs'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../src/'+f+'.luau',import.meta.url),'utf8').replaceAll('\r','')
const cut=(s,a,b)=>{const i=s.indexOf(a),j=s.indexOf(b,i);if(i<0||j<0)throw Error('Missing '+a);return s.slice(i,j)}
const bugs=read('server/Bugs'),row=read('shared/Units').match(/\n\t\tsidearm = (\{.*\}),/)[1]
const state=await LuauState.createAsync()
for(const f of ['server/Bugs','client/BugAnim.client','shared/Units','shared/Gear','shared/Swings'])state.loadstring(read(f),f,true) // compiles
console.log(await state.loadstring(`
local shots,wall,Bugs={},false,{aimOf=function(b) return b.at end}
function Bugs.shoot(...) table.insert(shots,{...}) end
local function inSight() return not wall end
local s={sidearm=${row}}
local function step(b,best,bestIsBug,bestDist,now)
${cut(bugs,'		if s.sidearm and best','		local bx, bz = 0, 0')}
end
local b,foe={id=7,faction="bee",at="hand"},{at="foe"}
step(b,nil,false,math.huge,1) step(b,foe,true,s.sidearm.range+1,1) assert(#shots==0,"nobody near")
wall=true step(b,foe,true,10,1) assert(#shots==0,"not through a wall") wall=false
for i=0,99 do step(b,foe,true,10,1+i*.1) end
assert(math.abs(#shots-9.9/s.sidearm.every)<=1,"at its own rate")
local gun,side,from,aim,target,isBug,by=table.unpack(shots[1])
assert(gun==s.sidearm and side=="bee" and from=="hand" and aim=="foe" and target==foe and isBug and by==-7,"with its own numbers, from its other gun")
step(b,{pos="hero"},false,5,100) assert(shots[#shots][4]=="hero" and not shots[#shots][6],"and at heroes")
return "Passed: a sidearm fires by itself"
`,'sidearm',true)())
