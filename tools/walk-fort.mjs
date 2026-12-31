// What test-large-fort.mjs and test-huge-fort.mjs share: walks a hero with an Ant Major's width through a fort's .rbxmx, by its solid parts, without a jump.
// walkFort(file, { N: cells from the middle to the edge, CELL: studs a cell, STEP: studs up or down a cell })
//   -> { solids, meshes, inside, from(x, z): the places [x, height, z] in studs it gets to from the ground there }
import fs from 'node:fs'
export function walkFort(file,{N,CELL=1,STEP=1.7}){
const xml=fs.readFileSync(file,'utf8')
const num=(s,t)=>+s.match(new RegExp(`<${t}>([^<]+)<`))[1]
const solids=[]
let meshes=0,inside=0
for(const [,cls,p] of xml.matchAll(/<Item class="(MeshPart|Part|WedgePart|CornerWedgePart)"><Properties>(.*?)<\/Properties>/gs)){
 inside++
 if(cls==='MeshPart')meshes++
 if(!p.includes('"CanCollide">true'))continue
 const cf=p.match(/<CoordinateFrame.*?<\/CoordinateFrame>/s)[0],sz=p.match(/<Vector3 name="size">.*?<\/Vector3>/s)[0]
 const c=['X','Y','Z'].map(t=>num(cf,t)),h=['X','Y','Z'].map(t=>num(sz,t)/2),R=[0,1,2].map(i=>[0,1,2].map(j=>num(cf,`R${i}${j}`)))
 if(cls==='CornerWedgePart')throw Error('a solid corner wedge')
 const kind=cls==='WedgePart'?'Wedge':cls==='MeshPart'?'Block':['Ball','Block','Cylinder'][+(p.match(/name="shape">(\d)/)?.[1]??1)]
 solids.push({c,h,R,kind})
}
// The rays: CELL studs apart, straight down through all of it; x, z count in cells
const W=2*N+1,cols=Array.from({length:W*W},()=>[])
for(const {c,h,R,kind} of solids){
 const reach=i=>Math.abs(R[i][0])*h[0]+Math.abs(R[i][1])*h[1]+Math.abs(R[i][2])*h[2]
 for(let x=Math.max(-N,Math.ceil((c[0]-reach(0))/CELL));x<=Math.min(N,(c[0]+reach(0))/CELL);x++)for(let z=Math.max(-N,Math.ceil((c[2]-reach(2))/CELL));z<=Math.min(N,(c[2]+reach(2))/CELL);z++){
  // in its own space: o + t d
  const w=[x*CELL-c[0],-c[1],z*CELL-c[2]],o=[0,1,2].map(j=>R[0][j]*w[0]+R[1][j]*w[1]+R[2][j]*w[2]),d=R[1]
  let lo=-1e9,hi=1e9
  const clip=(a,b)=>{if(Math.abs(b)<1e-9){if(a>1e-6)hi=-1e9;return} const t=-a/b;if(b>0)hi=Math.min(hi,t);else lo=Math.max(lo,t)} // keeps a + t b <= 0
  for(let j=0;j<3;j++)if(kind==='Block'||kind==='Wedge'||j===0){clip(o[j]-h[j],d[j]);clip(-o[j]-h[j],-d[j])}
  if(kind==='Wedge')clip(o[1]/h[1]-o[2]/h[2],d[1]/h[1]-d[2]/h[2])
  if(kind==='Cylinder'){const a=d[1]**2+d[2]**2,b=o[1]*d[1]+o[2]*d[2],q=o[1]**2+o[2]**2-h[1]**2
   if(a<1e-9){if(q>0)continue}else{const D=b*b-a*q;if(D<0)continue;lo=Math.max(lo,(-b-Math.sqrt(D))/a);hi=Math.min(hi,(-b+Math.sqrt(D))/a)}}
  if(kind==='Ball')throw Error('a solid ball')
  if(hi>lo)cols[(x+N)*W+z+N].push([lo,hi])
 }
}
const TALL=5
const stands=cols.map(spans=>{ // where feet can be: the ground, or a solid's top, with room over it
 spans.sort((a,b)=>a[0]-b[0]);const m=[[-10,0]]
 for(const [a,b] of spans){const l=m[m.length-1];if(a<=l[1]+0.05)l[1]=Math.max(l[1],b);else m.push([a,b])}
 return m.map((s,i)=>i+1<m.length&&m[i+1][0]-s[1]<TALL?null:s[1]).filter(v=>v!==null)
})
const free=(x,z,y)=>{ // room for its body, a cell to each side
 for(const [a,b] of [[1,0],[-1,0],[0,1],[0,-1]]){const s=cols[(x+a+N)*W+z+b+N];if(!s||s.some(([l,h])=>l<y+4.5&&h>y+STEP))return false}
 return true
}
const key=(x,z,i)=>((x+N)*W+z+N)*32+i
const seen=new Set()
let queue=[]
const put=(x,z,y0)=>{const s=stands[(x+N)*W+z+N];if(!s)return;s.forEach((y,i)=>{if(y-y0<=STEP&&y0-y<=STEP&&!seen.has(key(x,z,i))&&free(x,z,y)){seen.add(key(x,z,i));queue.push([x,z,y])}})}
const from=(x,z)=>{
 seen.clear();queue=[];put(Math.round(x/CELL),Math.round(z/CELL),0)
 for(let i=0;i<queue.length;i++){const [x,z,y]=queue[i];for(const [a,b] of [[1,0],[-1,0],[0,1],[0,-1]])if(Math.abs(x+a)<N&&Math.abs(z+b)<N)put(x+a,z+b,y)}
 return queue.map(([x,z,y])=>[x*CELL,y,z*CELL])
}
return {solids,meshes,inside,from}
}
// the places (as the build script has them: x, y, z; x turns over in the game) that weren't come to
export const lostOf=(been,places,near=6)=>Object.entries(places).filter(([,[u,v,h]])=>!been.some(([x,y,z])=>Math.abs(x+u)<=near&&Math.abs(z-v)<=near&&Math.abs(y-h)<1)).map(([n])=>n)
