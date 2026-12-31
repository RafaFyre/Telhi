// The Giant Rabbit's cape, cut to his back plate (Rafa's drawing, 2026-12-30): straight across its upper gold band, as wide as the plate, hanging to his ankles with a ragged hem.
// Usage: node tools/build-rabbit-cape.mjs    after build-minibosses.py; upload the .obj, put its ID in big-bugs-upload/ids.txt, then node tools/finish-bugs.mjs
import fs from 'node:fs'
const DIR=new URL('../assets/models/big-bugs-upload/giant-rabbit/',import.meta.url)
const x=fs.readFileSync(new URL('../src/shared/Models/Bugs/Giant Rabbit.rbxmx',import.meta.url),'utf8').split(/(?=<Item class=)/).find(p=>p.includes('115894103621370')) // his plates
const nums=r=>[...x.match(r)[0].matchAll(/>([-\d.e]+)</g)].map(m=>+m[1]),cf=nums(/<CoordinateFrame name="CFrame">.*?<\/CoordinateFrame>/s),size=nums(/<Vector3 name="size">.*?<\/Vector3>/s)
const obj=fs.readFileSync(new URL('BB_giantrabbit_Plate.obj',DIR),'utf8'),raw=[...obj.matchAll(/^v (\S+) (\S+) (\S+)/gm)].map(m=>[-m[1],+m[2],-m[3]]) // (the importer turns it half round)
const low=[0,1,2].map(i=>Math.min(...raw.map(p=>p[i]))),high=[0,1,2].map(i=>Math.max(...raw.map(p=>p[i])))
const at=raw.map(p=>{const q=p.map((v,i)=>(v-(low[i]+high[i])/2)/(high[i]-low[i])*size[i]);return [0,1,2].map(i=>cf[3+i*3]*q[0]+cf[4+i*3]*q[1]+cf[5+i*3]*q[2]+cf[i])})
const tris=[...obj.matchAll(/^f (.+)/gm)].flatMap(m=>{const f=m[1].trim().split(/\s+/).map(t=>parseInt(t)-1);return f.slice(2).map((_,i)=>[at[f[0]],at[f[i+1]],at[f[i+2]]])})
function plate(x,y){let far=0.7;for(const [a,b,c] of tris){const d=(b[1]-c[1])*(a[0]-c[0])+(c[0]-b[0])*(a[1]-c[1]);if(Math.abs(d)<1e-9)continue
 const u=((b[1]-c[1])*(x-c[0])+(c[0]-b[0])*(y-c[1]))/d,v=((c[1]-a[1])*(x-c[0])+(a[0]-c[0])*(y-c[1]))/d
 if(u>=0&&v>=0&&u+v<=1)far=Math.max(far,u*a[2]+v*b[2]+(1-u-v)*c[2])}return far}
const COLS=28,ROWS=16,TOP=5.42,HEM=0.5,THICK=0.05
const spot=(i,j)=>{const u=2*i/COLS-1,v=j/ROWS,rag=i%4===2?0:i%2?0.28:0.62+0.12*Math.sin(i*2.1)
 return [u*(1.72+0.5*v**0.8),TOP+(HEM+0.1*Math.sin(i*1.7)**2-TOP)*v+rag*v**6]}
const wide=[];for(let i=0;i<=COLS;i++){let z=0;wide.push([]);for(let j=0;j<=ROWS;j++){const [x,y]=spot(i,j)
 for(const dx of [-0.12,0,0.12])for(const dy of [-0.15,0,0.15])z=Math.max(z,plate(x+dx,y+(j?dy:0))) // it never falls back in below what it lies on
 wide[i].push(z)}}
const cloth=(i,j,s)=>{const [x,y]=spot(i,j),v=j/ROWS,near=[-2,-1,0,1,2].map(d=>wide[Math.min(COLS,Math.max(0,i+d))][j])
 const z=Math.max(wide[i][j],near.reduce((a,b)=>a+b)/5)+0.04+0.3*v**1.5+0.13*Math.min(1,v*2.5)*(1+Math.sin(i*1.55+0.4*Math.sin(i))) // its folds
 return [x,y,z+(s?0:THICK)]}
const points=[],faces=[],id=(i,j,s)=>(i*(ROWS+1)+j)*2+s
for(let i=0;i<=COLS;i++)for(let j=0;j<=ROWS;j++)points.push(cloth(i,j,0),cloth(i,j,1))
for(let i=0;i<COLS;i++)for(let j=0;j<ROWS;j++){const q=s=>[id(i,j,s),id(i,j+1,s),id(i+1,j+1,s),id(i+1,j,s)];faces.push(q(0),q(1).reverse())}
const rim=[];for(let i=0;i<COLS;i++)rim.push([i,0]);for(let j=0;j<ROWS;j++)rim.push([COLS,j]);for(let i=COLS;i>0;i--)rim.push([i,ROWS]);for(let j=ROWS;j>0;j--)rim.push([0,j])
rim.forEach((a,k)=>{const b=rim[(k+1)%rim.length];faces.push([id(...a,0),id(...b,0),id(...b,1),id(...a,1)])})
const lo=[0,1,2].map(i=>Math.min(...points.map(p=>p[i]))),hi=[0,1,2].map(i=>Math.max(...points.map(p=>p[i]))),mid=lo.map((v,i)=>(v+hi[i])/2)
const name='BB_giantrabbit_Cape'
fs.writeFileSync(new URL(name+'.obj',DIR),`# at ${mid.map(v=>v.toFixed(4)).join(' ')}\no ${name}\ng ${name}\n`+points.map(p=>'v '+p.map((v,i)=>(v-mid[i]).toFixed(5)).join(' ')).join('\n')+'\n'+faces.map(f=>'f '+f.map(v=>v+1).join(' ')).join('\n')+'\n')
console.log(name,points.length,'points',faces.length*2,'triangles, at',mid.map(v=>v.toFixed(3)).join(' '),'size',hi.map((v,i)=>(v-lo[i]).toFixed(3)).join(' '))
