// Makes src/shared/MediumGuns.luau: the guns of a medium fort as FortGuns.luau fires them on the mega map, and how far each turns before the fort is in its way.
// The fortress has 34, and each version of the walls round it 4 on its corner towers, so a list for each version. Run it again when one of those models changes:
// node tools/medium-guns.mjs, then node tools/test-fort-guns.mjs medium
import fs from 'node:fs'
const KINDS={Casemate:'Heavy','Watchtower turret':'Heavy',Sponson:'Flak','Machine gun':'Flak'} // any other: Turret
const MOST={Casemate:80,Sponson:60} // degrees to a side at most, as on the battle maps (Structures.luau)
const LONG=2.4,STEP=5 // LONG: a barrel's end from its axis, for a gun of size 1
const WALLS='src/shared/Models/Walls/GlassView outskirts/'
// a model's boxes and Heads; centred: with its middle on the origin, as MegaMap.luau puts the walls
export function load(file,centred){
 const s=fs.readFileSync(new URL('../'+file,import.meta.url),'utf8'),stack=[],boxes=[],heads=[]
 for(const m of s.matchAll(/<Item class="(\w+)"[^>]*>\s*<Properties>(.*?)<\/Properties>|<\/Item>/gs)){
  if(m[0]==='</Item>'){stack.pop();continue}
  const p=m[2],n=t=>+(p.match(new RegExp(`<${t}>([^<]+)</${t}>`))?.[1]??NaN),o={name:p.match(/name="Name">([^<]*)/)?.[1],up:stack.at(-1),parts:[]}
  stack.push(o)
  if(o.name==='Head')heads.push(o)
  if(!m[1].endsWith('Part'))continue
  o.p=['X','Y','Z'].map(n);o.r=[0,1,2].map(a=>[0,1,2].map(b=>n(`R${a}${b}`)));o.half=p.match(/name="size"><X>(.*?)<\/X><Y>(.*?)<\/Y><Z>(.*?)<\/Z>/).slice(1).map(v=>v/2)
  o.seen=!(+(p.match(/name="Transparency">([^<]+)/)?.[1]??0)>=1)&&o.name!=='Banner';o.solid=/CanCollide">true/.test(p);o.round=/name="shape">2/.test(p)
  o.up?.parts.push(o);boxes.push(o)
 }
 if(centred)for(const i of [0,2]){
  const ends=boxes.map(b=>[b.p[i],b.half.reduce((a,h,k)=>a+h*Math.abs(b.r[i][k]),0)]),mid=(Math.min(...ends.map(([a,h])=>a-h))+Math.max(...ends.map(([a,h])=>a+h)))/2
  for(const b of boxes)b.p[i]-=mid
 }
 return{boxes,heads}}
const far=(a,b)=>Math.hypot(...a.map((v,i)=>v-b[i]))
const owns=(h,b)=>{for(let u=b;u;u=u.up)if(u===h.up)return true;return h.up.name==='Sponson'&&b.name.startsWith('Sponson')&&far(b.p,h.parts[0].p)<14} // its box is not in its model
const clear=(a,d,boxes,room,from)=>!boxes.some(b=>{ // the way from a along d, 400 studs of it, room studs from the walls, starting `from` studs out: it may stand close beside one
 const v=b.p.map((x,i)=>x-a[i]);let lo=from,hi=400
 for(let k=0;k<3;k++){
  const ax=[b.r[0][k],b.r[1][k],b.r[2][k]],o=v[0]*ax[0]+v[1]*ax[1]+v[2]*ax[2],t=d[0]*ax[0]+d[1]*ax[1]+d[2]*ax[2],h=b.half[k]+room
  if(Math.abs(t)<1e-9){if(Math.abs(o)>h)return false}else{const p=(o-h)/t,q=(o+h)/t;lo=Math.max(lo,Math.min(p,q));hi=Math.min(hi,Math.max(p,q))}
  if(lo>hi)return false
 }
 return true})
const f=v=>(Math.abs(v)<5e-5?0:v).toFixed(4),rad=d=>f(d*Math.PI/180)
if(process.argv[1]?.endsWith('medium-guns.mjs')){
 const fortress=load('assets/models/fortress/Fortress.rbxmx')
 const lists=['Corner towers','Towers on corners'].map(version=>{
  const walls=load(WALLS+version+'.rbxmx',true),seen=[...fortress.boxes,...walls.boxes].filter(b=>b.seen)
  const rows=[...fortress.heads,...walls.heads].map(h=>{
   const name=h.up.name,aim=h.parts.find(p=>p.name==='Aim'),turn=Math.atan2(aim.r[0][2],aim.r[2][2]),c=Math.cos(turn),s=Math.sin(turn),boxes=seen.filter(b=>!owns(h,b))
   const ends=h.parts.filter(p=>p.name.endsWith(' muzzle')).map(p=>{const d=p.p.map((x,i)=>x-aim.p[i]);if(Math.abs(d[1])>.02)throw Error(name+': its barrels are not level with its Aim');return[c*d[0]-s*d[2],-s*d[0]-c*d[2]+p.half[0]]})
   const size=ends[0][1]/LONG,side=ends.length>1?Math.abs(ends[0][0]-ends[1][0])/size:0
   if(!(size>1&&size<15)||ends.length>2)throw Error(name+': '+size)
   const free=deg=>[12,20,30,40,50,60].every(t=>{const y=turn+deg*Math.PI/180,p=t*Math.PI/180;return clear(aim.p,[-Math.sin(y)*Math.cos(p),Math.sin(p),-Math.cos(y)*Math.cos(p)],boxes,side*size/2+.3,size*1.5)})
   const most=MOST[name]??180,round=360/STEP,open=Array.from({length:round},(_,i)=>{const d=(i*STEP+180)%360-180;return Math.abs(d)<=most&&free(d)})
   let lo=0,hi=-1 // the widest clear way
   for(let i=0;i<round;i++){let k=0;while(k<round&&open[(i+k)%round])k++;if(k>hi-lo+1)lo=i,hi=i+k-1}
   if(hi<lo)throw Error(name+': walled in')
   if(hi-lo+1===round)lo=-180,hi=180
   else{const back=(lo+hi)/2*STEP>180?360:0;lo=lo*STEP-back;hi=hi*STEP-back}
   console.log(version.padEnd(18),name.padEnd(18),ends.length,size.toFixed(2),aim.p.map(v=>v.toFixed(1)).join(' '),(turn*57.2958).toFixed(0),lo,hi)
   return`			{ kind = "${KINDS[name]??'Turret'}", guns = ${ends.length}, s = ${size.toFixed(3)}, at = Vector3.new(${aim.p.map(v=>v.toFixed(3)).join(', ')}), turn = ${f(turn)}, up = 0, lo = ${rad(lo)}, hi = ${rad(hi)}, shape = { ahead = 0, long = ${LONG}, side = { 0, ${side.toFixed(3)} } } }, -- ${name}`})
  return`	["${version}"] = {
		MOUNTS = {
${rows.join('\n')}
		},
	},`})
 fs.writeFileSync(new URL('../src/shared/MediumGuns.luau',import.meta.url),`-- Made by tools/medium-guns.mjs: don't edit. The medium forts' guns, as in LargeGuns.luau, by the version of the walls round the fortress (Models/Walls).
-- shape: how their barrels are hung, which the bigger forts' guns have from FortGuns.KINDS.
return {
${lists.join('\n')}
}
`)
}
