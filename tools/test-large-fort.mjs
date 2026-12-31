// Walks the Large fort (src/server/LargeFort.rbxmx; until it's uploaded, the look-alike in assets): from the ground before each gate a hero as wide as an Ant Major's
// lane needs no jump to get to every hall, gallery, room and roof, and doesn't sink into or fall through a floor on the way.
// node tools/test-large-fort.mjs
import fs from 'node:fs'
import {walkFort,lostOf} from './walk-fort.mjs'
const at=f=>new URL('../'+f,import.meta.url)
const file=[at('src/server/LargeFort.rbxmx'),at('assets/models/large-fort-star/LargeFort-game.rbxmx')].find(f=>fs.existsSync(f))
const {solids,meshes,inside,from}=walkFort(file,{N:236})
const places={'the muster hall':[0,-60,2.6],'a star point':[150,-150,2.6],'the bunks downstairs':[-72,108,2.6],'the first gallery':[120,60,28],'the mess hall':[-60,-60,54],'its far wall':[-110,0,54],'the bunk room':[-10,-114,81],
  'the bunk room\'s far side':[-113,0,81],'the star\'s roof':[0,150,54],'the armoury':[-60,-40,108],'its gallery':[-90,0,132],'the second roof':[0,132,108],'the war room':[-40,-30,156],'the third roof':[0,112,156],'the commander\'s room':[-26,6,204],'the fire control':[-20,-20,238],'the keep\'s roof':[10,-30,272]}
let been
const reached=[[-79,-234],[79,-234]].map(gate=>lostOf(been=from(...gate),places)) // each gate by itself reaches it all
if(process.argv.includes('dump'))console.log(Object.entries(been.reduce((m,[,y])=>(m[Math.round(y)]=(m[Math.round(y)]??0)+1,m),{})).filter(([,n])=>n>30).map(e=>e.join(':')).join(' '))
reached.forEach((lost,i)=>{if(lost.length)throw Error(`from gate ${i+1} a hero can't get to: ${lost.join(', ')}`)})
if(meshes>1320||inside>3520)throw Error(`too heavy: ${inside} pieces, ${meshes} meshes`) // 214 of them its guns
console.log(`Passed: a hero walks from either gate of the Large fort to all its rooms and roofs; ${solids.length} solid pieces, ${inside} in all${file.href.includes('assets')?' (not uploaded yet: the look-alike)':''}`)
