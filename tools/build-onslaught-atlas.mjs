// Rebuild the client height field and the shared destination registry from the approved atlas.
import fs from 'node:fs'
import assert from 'node:assert/strict'
const root=new URL('../',import.meta.url)
const svg=fs.readFileSync(new URL('docs/img/Telhi-Atlas-V16.svg',root),'utf8')
const layer=n=>svg.split('id="layer'+n+'"')[1].split('</g>')[0]
const coords=s=>[...s.matchAll(/(-?[\d.]+),(-?[\d.]+)/g)].map(([,x,z])=>[x-650,z-650])
const paths=n=>[...layer(n).matchAll(/<path d="([^"]+)"/g)].map(m=>coords(m[1]))
const nodes=[...layer(2).matchAll(/data-owner="(\w+)"[^>]*cx="([^"]+)" cy="([^"]+)"/g)].map(([,owner,x,z])=>({owner,p:[x-650,z-650]}))
const drawn=paths(3),regions=paths(1).slice(0,12)
const border=coords(layer(4)),mounts=paths(5).filter((_,i)=>i%6===0).map(p=>p[1])
const contours=[...layer(8).matchAll(/<polygon points="([^"]+)" fill="(#[\da-f]+)"/g)]
const inside=([x,z],poly)=>poly.reduce((v,[a,b],i)=>{const [c,d]=poly[(i+1)%poly.length];return v!==((b>z)!=(d>z)&&x<a+(c-a)*(z-b)/(d-b))},false)
assert.equal(nodes.length,328);assert.equal(drawn.length,639)
// Since V16 was drawn: Glasshollow (0) left the central ocean, with its island and roads, for Willowford's place (254).
// 254 stays an empty slot, which forEach, map and filter skip, so every other Location keeps its id.
const MOVED=254,sea=nodes[0].p
const wet=contours.filter(([,p,c])=>c!=='#416643'||!inside(sea,coords(p)))
const roads=drawn.filter(r=>!r.some(p=>p.join()===sea.join()))
assert.equal(wet.length,contours.length-1);assert.equal(roads.length,634)
nodes[0]=nodes[MOVED];delete nodes[MOVED]
assert.equal(nodes.filter(n=>inside(n.p,border)).length,107)
const lookup=new Map(nodes.flatMap((n,i)=>[[n.p.join(),i+1]]))
const links=roads.map(pair=>pair.map(p=>{assert(lookup.has(p.join()));return lookup.get(p.join())}))
let visited=new Set([1])
for(let n of nodes)for(let [a,b] of links)if(visited.has(a)||visited.has(b)){visited.add(a);visited.add(b)}
assert.equal(visited.size,327)
let seed=16431
function random(){seed=seed*16807%2147483647;return seed/2147483647}
const legacy={0:'glasshollow',1:'rustspires',2:'cinderveil',3:'amberdeep',4:'drownedmall',5:'kesh',10:'signalhill'}
const nations=['Black Ant Empire','Rodent Republic','Spider Conclave','Mouse Imperium','Bee Kingdom','Red Ant Empire','Moth League','Hornet Crown','Beetle Union','Termite Council','Briarhold','Waxford','Reedwatch','Siltbank','Flea League']
const colors=['ef9b78','cbb3ff','ffcf57','86d6ec','f1a7c7','ee647e','b0dc73','61dac0','efa44a','849cf8','e5dcaf','e67ddb','72beef','c5e980','baa0ed']
const worlds=['Rimefell','Briarwake','Flint Reach','Saltmere','Thornwild','Ashfen','Lowmarsh','Red Vale','Mossfall','Duskwood','Ironroot','Pale Heath']
const titles='Ash Reed Brass Bramble Amber Crow Dew Fern Flint Frost Gilt Hazel Iron Jade Moss Night Oak Pearl Quartz Rain Salt Silk Slate Thorn Wax Willow'.split(' ').flatMap(a=>'watch mere ford gate vale stead haven wall fall wood reach rock field hill bank'.split(' ').map(b=>a+b))
for(let arr of [titles])for(let i=arr.length-1;i>0;i--){let j=Math.floor(random()*(i+1));[arr[i],arr[j]]=[arr[j],arr[i]]}
titles.splice(titles.indexOf('Willowford'),1) // so the others keep their names
// --- the nine kinds of Location (src/shared/OnslaughtAtlas.luau names them)
const near=(p,list)=>list.reduce((a,b)=>Math.hypot(b[0]-p[0],b[1]-p[1])<Math.hypot(a[0]-p[0],a[1]-p[1])?b:a)
const turn=(x,z)=>+Math.atan2(z,x).toFixed(3) // a bearing on the map, from +x toward +z
const water=wet.filter(([,,c])=>['#52b7dc','#71d0e4'].includes(c)).map(([,p])=>coords(p))
// How much of the ring round a site is open water, and which way it lies.
const shore=nodes.map(({p:[x,z]})=>{
 let n=0,sx=0,sz=0,all=0
 for(let r of [12,17,22])for(let i=0;i<24;i++){const a=i*Math.PI/12,c=Math.cos(a),d=Math.sin(a);all++;if(water.some(w=>inside([x+c*r,z+d*r],w))){n++;sx+=c;sz+=d}}
 return {part:n/all,at:turn(sx,sz)}
})
// The nations' capitals (layer 6), greatest powers first: A B D F, then C E H I O.
const capital=new Map([...layer(6).matchAll(/<circle cx="([^"]+)" cy="([^"]+)" r="16"[^>]*stroke="#([\da-f]+)"/g)].map(([,x,z,c])=>[nodes.findIndex(n=>n?.p===near([x-650,z-650],nodes.map(n=>n.p))),'ABCDEFGHIJKLMNO'[colors.indexOf(c)]]))
assert.equal(capital.size,15)
// The seven gates: Heartland sites with a road out into the Ruin, near the border and as far from each other as can be.
const out=i=>links.some(l=>l.includes(i+1)&&nodes[l[0]-1].owner==='ruin'!==(nodes[l[1]-1].owner==='ruin'))
const edge=p=>border.flatMap(([a,b],i)=>{const [c,d]=border[(i+1)%border.length];return Array.from({length:21},(_,k)=>[a+(c-a)*k/20,b+(d-b)*k/20])}).reduce((m,q)=>{const e=Math.hypot(q[0]-p[0],q[1]-p[1]);return e<m[0]?[e,q]:m},[1e9])
const could=nodes.map((_,i)=>i).filter(i=>nodes[i].owner!=='ruin'&&!legacy[i]&&!capital.has(i)&&!shore[i].part&&out(i)&&edge(nodes[i].p)[0]<45)
const gates=[could[0]]
while(gates.length<7)gates.push(could.filter(i=>!gates.includes(i)).reduce((a,b)=>{const far=i=>Math.min(...gates.map(g=>Math.hypot(nodes[g].p[0]-nodes[i].p[0],nodes[g].p[1]-nodes[i].p[1])));return far(b)>far(a)?b:a}))
const kinds=nodes.map(({owner},i)=>{
 if(i===0||'ABDF'.includes(capital.get(i)||'-')&&i!==2)return 'megacity' // Cinderveil (2) is a hive by name
 if(gates.includes(i))return 'gate'
 const roll=(i*48271%2147483647*48271%2147483647)/2147483647,ruin=owner==='ruin'
 if(!legacy[i]&&!capital.has(i)&&shore[i].part>.8)return 'floating'
 if(!legacy[i]&&shore[i].part>.12)return capital.has(i)||(!ruin&&roll<.45)?'hiveport':'port'
 if(legacy[i])return i===10?'city':'hive'
 if(capital.has(i))return 'CEHIO'.includes(capital.get(i))?'hive':'city'
 return ruin?(roll<.03?'hive':roll<.14?'city':roll<.45?'town':'village'):(roll<.12?'hive':roll<.5?'city':roll<.85?'town':'village')
})
const isles=wet.filter(([,,c])=>c==='#416643').map(([,p])=>coords(p)),open=p=>water.some(w=>inside(p,w))&&!isles.some(w=>inside(p,w))
const piers={} // how far off a port's water starts
const bearings=nodes.map(({p},i)=>{
 if(kinds[i]==='gate'){const q=edge(p)[1];return turn(q[0]-p[0],q[1]-p[1])}
 if(!['port','hiveport'].includes(kinds[i]))return 0
 // the shortest way to open water, of the ways about as short the one nearest the middle of it
 let best=[1e9]
 for(let k=0;k<48;k++){
  const a=k*Math.PI/24,c=Math.cos(a),d=Math.sin(a);let r=5
  while(r<30&&![0,3,6].every(m=>open([p[0]+c*(r+m),p[1]+d*(r+m)])))r++
  const cost=r-3*Math.cos(a-shore[i].at);if(cost<best[0])best=[cost,turn(c,d),r]
 }
 piers[i]=best[2];return best[1]
})
const rows=nodes.map(({owner,p:[x,z]},i)=>{
 const k=owner.charCodeAt(0)-65
 let r=regions.findIndex(poly=>inside([x,z],poly))
 if(r<0)r=(12+Math.round(Math.atan2(x,-z)*6/Math.PI))%12
 const [zone,color]=owner==='ruin'?[worlds[r],'eddfb6']:[nations[k],colors[k]]
 return JSON.stringify([legacy[i]||'atlas'+(i+1),+x.toFixed(3),+z.toFixed(3),zone,color,kinds[i],legacy[i]?'':titles.pop(),bearings[i],piers[i]||0,owner==='ruin']).replace('[','{').replace(']','}')
})
const header='-- Generated by tools/build-onslaught-atlas.mjs from Telhi Atlas V16.\n'
fs.writeFileSync(new URL('src/shared/AtlasSites.luau',root),header+'return {\n'+rows.filter(Boolean).join(',\n')+'\n}\n')
// Four studs per voxel. Bake polygon masks offline so clients never scan the SVG.
const N=432,H=N*2,surface=new Uint8Array(N*N),h=new Float32Array(N*N)
function paint(poly,m){
 for(let j=0;j<N;j++){
 const z=j*4+2-H,cuts=[]
 poly.forEach(([x,y],i)=>{const [u,v]=poly[(i+1)%poly.length];if((y>z)!=(v>z))cuts.push(x+(u-x)*(z-y)/(v-y))})
 cuts.sort((a,b)=>a-b)
 for(let a=0;a<cuts.length;a+=2)for(let i=Math.ceil((cuts[a]+H-2)/4);i*4+2-H<cuts[a+1];i++)surface[j*N+i]=m
 }}
regions.forEach((p,i)=>paint(p,i%2?2:1));paint(border,1)
const floats=nodes.filter((_,i)=>kinds[i]==='floating')
for(let [,s,c] of wet)if(['#52b7dc','#71d0e4','#416643'].includes(c)){
 const poly=coords(s)
 if(c==='#416643'&&floats.some(n=>inside(n.p,poly)))continue // no island under a floating town
 paint(poly,c==='#416643'?1:3)
}
function disk([x,z],r,fn){
 for(let j=Math.floor((z+H-r)/4);j<=(z+H+r)/4;j++)for(let i=Math.floor((x+H-r)/4);i<=(x+H+r)/4;i++){
 let d=Math.hypot(i*4+2-H-x,j*4+2-H-z);if(d<=r)fn(j*N+i,d)
 }}
for(let k=0;k<h.length;k++){
 let x=k%N*4-H,z=Math.floor(k/N)*4-H
 h[k]=8+2*Math.sin(x*.035+z*.014)+2*Math.cos(z*.05-x*.023)+Math.sin(x*.092+z*.073)
}
for(let p of mounts)for(let dx of [-18,0,18])disk([p[0]+dx,p[1]+10+Math.abs(dx)*.6],44,(k,d)=>{
 h[k]=Math.max(h[k],7+(1-d/44)*(dx?24:38)*(1+.1*random()))
 if(h[k]>16&&[1,2].includes(surface[k]))surface[k]=4
})
// Bare ground under each Location, level with it: ports sit low, by the water (OnslaughtAtlas.ground).
const harbor=i=>['port','hiveport'].includes(kinds[i])
nodes.forEach(({p},i)=>{if(harbor(i))disk(p,26,(k,d)=>{h[k]=2+(h[k]-2)*Math.max(0,(d-16)/10)})}) // down to the shore
nodes.forEach(({p},i)=>{
 if(kinds[i]==='floating'||harbor(i)){if(harbor(i))disk(p,5,k=>{surface[k]=7;h[k]=2});return}
 const base=8,patch=kinds[i]==='megacity'?8:5
 disk(p,13,(k,d)=>{
  if(d<patch)surface[k]=7
  h[k]=base+(h[k]-base)*Math.max(0,(d-8)/5)
 })
})
// Even out the slopes and let them down to the water, so the country colours can lie close on them.
const flat=new Uint8Array(N*N);nodes.forEach(({p},i)=>{if(kinds[i]!=='floating')disk(p,8,k=>{flat[k]=1})})
for(let n=0;n<3;n++){
 const was=h.slice()
 for(let j=1;j<N-1;j++)for(let i=1;i<N-1;i++){const k=j*N+i;if(!flat[k]){let t=0;for(const d of [-N-1,-N,-N+1,-1,0,1,N-1,N,N+1])t+=was[k+d];h[k]=t/9}}
}
const away=new Float32Array(N*N).fill(99) // cells to the nearest water
for(const [from,to,step] of [[0,N,1],[N-1,-1,-1]])for(let n=0;n<2;n++)for(let j=from;j!==to;j+=step)for(let i=from;i!==to;i+=step){
 const k=j*N+i;if(surface[k]===3){away[k]=0;continue}
 for(const [x,z,d] of [[-1,0,1],[0,-1,1],[-1,-1,1.4],[1,-1,1.4]]){const a=i+x*step,b=j+z*step;if(a>=0&&b>=0&&a<N&&b<N)away[k]=Math.min(away[k],away[b*N+a]+d)}
}
for(let k=0;k<h.length;k++)if(!flat[k])h[k]=Math.min(h[k],1+away[k]*2.2)
const bytes=Buffer.from(surface.map((m,k)=>m===0?0:m===3?1:m*29+Math.min(28,Math.round(h[k]/2))))
let rowsHex=[]
for(let j=0;j<N;j++)rowsHex.push(bytes.subarray(j*N,j*N+N).toString('hex'))
fs.writeFileSync(new URL('src/client/AtlasField.luau',root),header+'return {\n"'+rowsHex.join('",\n"')+'"\n}\n')

// --- assets/models/world-map/land.json: whose every cell is, for tools/build-atlas-land.py to make the smooth countries,
// borders, roads and names from.
const heart=Array.from('ABCDEFGHIJKLMNO',k=>coords(svg.match(new RegExp('<polygon id="nation-'+k+'"[^>]*points="([^"]+)"'))?.[1]||svg.match(new RegExp('<polygon [^>]*points="([^"]+)"[^>]*id="nation-'+k+'"'))[1]))
const owner=new Uint8Array(N*N) // 1-15 the nations, 16-27 the Ruin's regions
const claim=(poly,v,ok)=>{const was=surface.slice();surface.fill(0);paint(poly,1);const hit=surface.slice();surface.set(was);hit.forEach((m,k)=>{if(m&&ok(k))owner[k]=v})}
regions.forEach((p,i)=>claim(p,16+i,()=>true))
const land=new Uint8Array(N*N);{const was=surface.slice();surface.fill(0);paint(border,1);land.set(surface);surface.set(was)}
heart.forEach((p,i)=>claim(p,1+i,k=>land[k]))
nodes.forEach(({owner:o,p:[x,z]})=>{if(o!=='ruin')assert.equal(owner[Math.floor((z+H)/4)*N+Math.floor((x+H)/4)],o.charCodeAt(0)-64)})
const top=k=>surface[k]===3||!surface[k]?0:2*Math.min(28,Math.round(h[k]/2)) // as AtlasView.paint builds it
const own=([x,z])=>owner[Math.floor((z+H)/4)*N+Math.floor((x+H)/4)]
const label=Array.from(owner,(o,k)=>!surface[k]?0:surface[k]===3?28:o)
for(let left=true;left;){left=false;label.forEach((o,k)=>{if(!o&&surface[k]){const n=[k-1,k+1,k-N,k+N].map(c=>label[c]).find(c=>c&&c<28);if(n)label[k]=n;else left=true}})}
const wash=i=>{const f=n=>{const k=(n+i*5)%12;return .66-.18*Math.max(-1,Math.min(k-3,9-k,1))*.5};return [f(0),f(8),f(4)].map(v=>Math.round(v*255).toString(16).padStart(2,'0')).join('')}
fs.mkdirSync(new URL('assets/models/world-map/',root),{recursive:true})
fs.writeFileSync(new URL('assets/models/world-map/land.json',root),JSON.stringify({n:N,label,top:Array.from(h,(_,k)=>top(k)),
 names:[...nations,...worlds],colors:[...colors,...worlds.map((_,i)=>wash(i))],
 sites:nodes.flatMap(({p},i)=>kinds[i]==='floating'?[]:[[legacy[i]||'atlas'+(i+1),...p]]),
 piers:nodes.flatMap(({p},i)=>piers[i]?[[legacy[i]||'atlas'+(i+1),...p,bearings[i],piers[i]]]:[]),
 border, // the mountain wall stands on it, so no road goes over it
 roads:roads.filter((_,i)=>new Set(links[i].map(n=>nodes[n-1].owner==='ruin')).size===1).map(r=>({ends:r}))}))

// --- src/shared/AtlasFronts.luau: where two nations' armies face each other, one to three fronts to a nation, each on a
// road over their border: { one side's Location, the other's, where the road crosses, x and z }.
const fronts=[],load={},met=new Set()
const steps=links.filter(l=>l.every(n=>nodes[n-1].owner!=='ruin'&&!legacy[n-1]&&kinds[n-1]!=='floating')&&nodes[l[0]-1].owner!==nodes[l[1]-1].owner)
 .map(l=>{const [p,q]=l.map(n=>nodes[n-1].p),d=Math.hypot(q[0]-p[0],q[1]-p[1]);let k=0;while(k<1&&own([p[0]+(q[0]-p[0])*k,p[1]+(q[1]-p[1])*k])===own(p))k+=.02
  return {l,d,k,at:[p[0]+(q[0]-p[0])*k,p[1]+(q[1]-p[1])*k],u:[(q[0]-p[0])/d,(q[1]-p[1])/d]}})
 .filter(({l})=>!l.some(n=>nodes[n-1].owner==='O')) // the Flea League, at peace with all but the Conclave: its one front is added below
 .filter(({at:[x,z],u,k,d})=>Math.min(k,1-k)*d>13&&[-12,-6,0,6,12].every(r=>surface[Math.floor((z+u[1]*r+H)/4)*N+Math.floor((x+u[0]*r+H)/4)]!==3))
 .sort((a,b)=>b.d-a.d)
for(const all of [false,true])for(const s of steps){ // a first front for every nation, then the rest
 const [a,b]=s.l.map(n=>nodes[n-1].owner),pair=[a,b].sort().join('')
 if(!all&&load[a]&&load[b]||met.has(pair)||(load[a]||0)>2||(load[b]||0)>2)continue
 met.add(pair);load[a]=(load[a]||0)+1;load[b]=(load[b]||0)+1
 fronts.push('{'+s.l.map(n=>'"'+(legacy[n-1]||'atlas'+n)+'"').join(',')+','+s.at.map(v=>v.toFixed(1)).join(',')+'}')
}
fronts.push('{"atlas126","atlas25",114.4,101.0}') // their border
fs.writeFileSync(new URL('src/shared/AtlasFronts.luau',root),header+'return {\n'+fronts.join(',\n')+'\n}\n')
console.log(kinds.reduce((t,k)=>({...t,[k]:(t[k]||0)+1}),{}),fronts.length,'fronts',load)
console.log(visited.size,'sites',links.length,'roads',mounts.length,'ranges',wet.length,'water contours')
