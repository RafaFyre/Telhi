// Puts the perimeter walls (tools/build-fortress.py -- walls) in a square, each side a corner, a segment, a segment with a blast
// door, a segment and a corner, with the four turret towers. Two versions, a file each beside the map's name in src/shared/Models/Walls:
//   Towers on corners: a watchtower stands on each corner
//   Corner towers: a bigger tower stands in each corner's place, and the segments end against it, so the square is smaller
// World.luau stands one of them (Config.Perimeter) round the fortress when it loads that map.
// node tools/place-walls.mjs "<map>" x z   (the square's middle, from the middle of the map's Ground)
import fs from 'node:fs'
import {model,put} from './map-parts.mjs'
const [map,...at]=process.argv.slice(2),[x,z]=at.map(Number)
if(!map||at.length!==2||[x,z].some(Number.isNaN)) throw Error('needs a map\'s name, and x z')
const FLAT=54,RUN=30,SEG=108,GATE=64,HIGH=20 // as in build-fortress.py
const versions={'Towers on corners':FLAT+RUN,'Corner towers':FLAT} // the length of side a corner takes
const dir=new URL(`../src/shared/Models/Walls/${encodeURIComponent(map)}/`,import.meta.url)
fs.mkdirSync(dir,{recursive:true})
for(const [version,corner] of Object.entries(versions)){
 const half=corner+SEG+GATE/2,kids=[]
 // side by side, each a quarter turn on from the last. dx, dz: from the square's middle, on the side that faces -Z
 const stand=(piece,name,side,dx,dz,y=0)=>{
  const [c,s]=[[1,0],[0,1],[-1,0],[0,-1]][side]
  kids.push(put(model(piece),name,[x+c*dx+s*dz,y,z-s*dx+c*dz],side))
 }
 for(let i=0;i<4;i++){
  for(const [j,s] of [[1,1],[2,-1]]) stand('walls/Segment',`Perimeter segment ${i*2+j}`,i,s*(GATE+SEG)/2,-half)
  stand('walls/Segment with blast door',`Perimeter gate ${i+1}`,i,0,-half)
  if(corner===FLAT) stand('walls/Corner tower',`Tower ${i+1}`,i,half,-half)
  else{
   stand('walls/Corner',`Perimeter corner ${i+1}`,i,half,-half)
   stand('watchtower/Watchtower',`Tower ${i+1}`,i,half-22,22-half,HIGH) // nearer the outer edges: a way past it inside
  }
 }
 fs.writeFileSync(new URL(encodeURIComponent(version)+'.rbxmx',dir),`<roblox version="4">\n<Item class="Model"><Properties><string name="Name">${version}</string></Properties>${kids.join('\n')}</Item>\n</roblox>\n`)
 console.log(`${version}: ${half*2} studs square, x ${x-half}..${x+half}, z ${z-half}..${z+half}`)
}
