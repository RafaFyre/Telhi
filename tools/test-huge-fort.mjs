// Walks the Huge fort (assets/models/huge-fort/HugeFort.rbxmx, tools/build-huge-fort.py): from the road before the gate a hero as wide as an Ant Major
// needs no jump to get to every hall, terrace and roof, and over the bridges to the outer towers.
// node tools/test-huge-fort.mjs
import fs from 'node:fs'
import {walkFort,lostOf} from './walk-fort.mjs'
const FORT=new URL(process.argv.includes('game')?'../src/server/HugeFort.rbxmx':process.argv.includes('draft')?'../assets/models/huge-fort/HugeFort-game.rbxmx':'../assets/models/huge-fort/HugeFort.rbxmx',import.meta.url) // the draft, or what the game gets
const {solids,from}=walkFort(FORT,{N:345,CELL:2,STEP:2})
const been=from(0,-600)
const places={'the great hall':[-20,-250,1],'an arrowhead of the star':[395,350,1],'the arrowhead by the gate':[-395,-350,1],'the grand ramp\'s landing':[0,250,65.5],'the muster hall':[-30,-100,130],'its far corner':[235,235,130],
 'the gatehouse':[60,-390,130],'its corner':[-130,-350,130],'the yard by the gate':[-230,-392,130],'the yard on the other side':[230,-392,130],'the yard behind':[60,385,130],'an arrowhead\'s roof':[330,-430,130],'a bridge':[217,-500,130.5],'an outer tower':[217,-590,131],'a back tower':[-217,590,131],
 'the armoury':[0,20,225],'the guard hall':[0,-170,225],'the front terrace':[-62,-296,225],'the council hall':[-90,-150,322],'the war room':[-60,60,322],
 'the barracks':[-100,-150,425],'the magazine':[0,60,425],'the terrace between the slabs':[-10,-78,425],'the lookout':[-80,-170,530],'the signals room':[10,60,530],'the staff room':[20,50,635],
 'the hallway from the guard hall':[-10,-78,225],'the hallway from the council hall':[-10,-78,322],'operations':[0,-20,370],'the powder store':[50,0,458],'the fuze store':[50,0,491],
 'the switchboard':[50,0,555],'the machines':[50,0,580],'the code room':[50,0,605],'the offices':[50,0,660],'the archive':[50,0,685],'the officers\' bunks':[50,0,710],
 'the bodyguard':[45,50,740],'the dining room':[45,50,760],'the quarters':[45,50,780],'the map room':[45,50,800],'the supreme general\'s room':[22,40,820],'the front slab\'s roof':[-55,-200,636],'the great tower\'s roof':[40,40,846]}
if(process.argv.includes('dump'))console.log(Object.entries(been.reduce((m,[,y])=>(m[Math.round(y)]=(m[Math.round(y)]??0)+1,m),{})).filter(([,n])=>n>60).map(e=>e.join(':')).join(' '))
// the elevators, as LIFTS has them: x, y, the way to their doors, their stops. Each door can be walked up to, the car stepped into, and no shaft fallen or climbed into
const lifts={}
const TOWER=[425,458,491,530,555,580,605,635,660,685,710,740,760,780,800]
for(const [name,u,v,dx,dy,stops] of [['tower elevator',-3,36,1,0,TOWER],['magazine elevator',-12,-22,1,0,[370,425]],['front war room elevator',16,-38.5,0,1,[322,370]],['back war room elevator',16,70,0,-1,[322,370]]]){
 for(const h of stops)lifts[`the ${name}'s door at ${h}`]=[u+dx*11,v+dy*11,h]
 lifts[`the ${name}'s car`]=[u,v,stops[0]+0.5]
 const fell=been.find(([x,y,z])=>Math.abs(x+u)<5&&Math.abs(z-v)<5&&y>stops[0]+2&&y<stops.at(-1)+14)
 if(fell)throw Error(`the ${name}'s shaft is open at ${fell}`)
}
const stops=[...fs.readFileSync(FORT,'utf8').matchAll(/>Stop (\d+) ([^<]+)</g)].map(m=>m[1])
if(stops.length!==21||stops.includes('820'))throw Error('the elevators stop at '+stops+': 21 stops, and the supreme general is to be come to by the stairs only')
const lost=[...lostOf(been,places),...lostOf(been,lifts,3)]
if(lost.length)throw Error(`from the gate a hero can't get to: ${lost.join(', ')}`)
// a floor with no top would show as feet inside a wall: none may stand under the great hall's floor within the walls
if(been.some(([x,y,z])=>Math.abs(x)<390&&Math.abs(z)<390&&z>-320&&y<0.5))throw Error('a hole in the great hall\'s floor')
console.log(`Passed: a hero walks from the gate of the Huge fort to all ${Object.keys(places).length} places in it and all ${Object.keys(lifts).length} doors and cars of its elevators; ${solids.length} solid pieces`)
