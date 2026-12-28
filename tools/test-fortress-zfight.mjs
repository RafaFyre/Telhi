// No two faces in the fortress's rooms may lie in one plane, or nearly: they flicker through each other (z-fighting).
// node tools/test-fortress-zfight.mjs [model.rbxmx]   ("all" after it: the outside's too, only listed)
import fs from 'node:fs'
const file=process.argv[2]??new URL('../assets/models/fortress/Fortress.rbxmx',import.meta.url)
const NEAR=.03 // studs apart: closer flickers from across a hall
const AIR=[...fs.readFileSync(new URL('./build-fortress.py',import.meta.url),'utf8').match(/^AIR = \[([\s\S]*?)^\]/m)[1].replace(/FLOOR/g,'2.6').matchAll(/\(([-\d., ]+)\)/g)].map(m=>m[1].split(',').map(Number))
if(AIR.length<10) throw Error('AIR not read')
AIR.push([-4,4,-46.5,-31,2.6,11.5],[-4,4,31,46.5,2.6,11.5]) // the round tunnels
const dot=(a,b)=>a[0]*b[0]+a[1]*b[1]+a[2]*b[2]
const parts=fs.readFileSync(file,'utf8').split('<Item ').slice(1).flatMap(t=>{
 if(!/^class="Part"/.test(t)||/Transparency">1</.test(t)) return []
 const n=k=>+t.match(new RegExp(`<${k}>([^<]+)<`))[1],s=t.match(/name="size">.*?<X>([^<]+)<.*?<Y>([^<]+)<.*?<Z>([^<]+)</).slice(1).map(Number)
 return [{name:t.match(/name="Name">([^<]*)/)[1],shape:+t.match(/name="shape">(\d)/)[1],at:[n('X'),n('Y'),n('Z')],half:s.map(v=>v/2),look:t.match(/Color3uint8">(\d+)/)[1],
  ax:[0,1,2].map(j=>[0,1,2].map(i=>n(`R${i}${j}`)))}]
}).filter(p=>p.shape)
const local=(p,q)=>p.ax.map(a=>dot(a,[q[0]-p.at[0],q[1]-p.at[1],q[2]-p.at[2]]))
const holds=(p,q,m=0)=>{ const l=local(p,q); return p.shape===2?Math.abs(l[0])<p.half[0]-m&&Math.hypot(l[1],l[2])<p.half[1]-m:l.every((v,i)=>Math.abs(v)<p.half[i]-m) }
const faces=parts.flatMap(p=>[0,1,2].flatMap(i=>p.shape===2&&i?[]:[1,-1].map(s=>{
 const n=p.ax[i].map(v=>v*s),c=p.at.map((v,k)=>v+n[k]*p.half[i]),[j,k]=[0,1,2].filter(v=>v!==i)
 return {p,n,c,d:dot(n,c),u:p.ax[j],v:p.ax[k],hu:p.half[j],hv:p.half[k]}
})))
const found=new Map()
for(let i=0;i<faces.length;i++) for(let j=i+1;j<faces.length;j++){
 const a=faces[i],b=faces[j]
 if(a.p===b.p||dot(a.n,b.n)<.99999||Math.abs(dot(a.n,b.c)-a.d)>NEAR) continue
 const rel=b.c.map((v,k)=>v-a.c[k]),U=dot(rel,a.u),V=dot(rel,a.v)
 const eu=Math.abs(dot(b.u,a.u))*b.hu+Math.abs(dot(b.v,a.u))*b.hv,ev=Math.abs(dot(b.u,a.v))*b.hu+Math.abs(dot(b.v,a.v))*b.hv
 const u0=Math.max(-a.hu,U-eu),u1=Math.min(a.hu,U+eu),v0=Math.max(-a.hv,V-ev),v1=Math.min(a.hv,V+ev)
 if(u1-u0<.02||v1-v0<.02) continue
 const mid=a.c.map((c,k)=>c+a.u[k]*(u0+u1)/2+a.v[k]*(v0+v1)/2),reach=Math.hypot(u1-u0,v1-v0)/2+.1
 const near=parts.filter(p=>local(p,mid).every((v,i)=>Math.abs(v)<p.half[i]+reach)) // the only ones that can hide it
 let seen=0,room=0,where,N=16
 for(let x=0;x<N;x++) for(let y=0;y<N;y++){
  const s=u0+(u1-u0)*(x+.5)/N,t=v0+(v1-v0)*(y+.5)/N,q=a.c.map((c,k)=>c+a.u[k]*s+a.v[k]*t)
  const on=q.map((c,k)=>c-a.n[k]*.04),out=q.map((c,k)=>c+a.n[k]*.04)
  if(!holds(a.p,on)||!holds(b.p,on)||near.some(p=>holds(p,out))) continue
  seen++
  if(AIR.some(r=>[-out[0],out[2],out[1]].every((v,k)=>v>r[k*2]-.01&&v<r[k*2+1]+.01))){ room++; where??=[-out[0],out[2],out[1]].map(v=>+v.toFixed(2)) }
 }
 const area=(u1-u0)*(v1-v0)/N/N
 if(!seen||process.argv[3]!=='all'&&!room) continue
 const key=[a.p.name,b.p.name].sort().join(' / ')+(a.p.look===b.p.look?' (same colour)':'')+(room?'':' [outside]'),f=found.get(key)??{pairs:0,area:0,at:[]}
 f.pairs++; f.area+=(room||seen)*area; if(where&&f.at.length<6) f.at.push(where.join(',')+' n'+[-a.n[0],a.n[2],a.n[1]].map(v=>+v.toFixed(1))); found.set(key,f)
}
let bad=0
for(const [k,f] of [...found].sort((a,b)=>b[1].area-a[1].area)){ if(!k.endsWith('[outside]')) bad+=f.pairs; console.log(`${f.pairs} x ${k}: ${f.area.toFixed(2)} sq studs  ${f.at.join(' | ')}`) }
if(bad) throw Error(`${bad} pairs of faces flicker in the rooms`)
console.log(`${parts.length} parts, no faces flicker in the rooms`)
