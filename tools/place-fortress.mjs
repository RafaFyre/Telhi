// Puts what tools/build-fortress.py writes on a map: a Watchtower in place of each Tower and, given a spot, the fortress in
// place of the one it has, its front to the map's +Z. Run again after building.
// node tools/place-fortress.mjs "<map>.rbxmx" [x y z]   (the fortress's middle; y: the ground it stands on)
import fs from 'node:fs'
const [file,...at]=process.argv.slice(2),spot=at.map(Number)
if(!file||![0,3].includes(at.length)||spot.some(Number.isNaN)) throw Error('needs a map, and x y z or nothing')
let map=fs.readFileSync(file,'utf8')
const items=[] // { start, end, name } of each Item directly in the map's Model
let depth=0,start=0
for(const m of map.matchAll(/<Item [^>]*>|<\/Item>/g)){
 if(m[0]!=='</Item>'){ if(++depth===2) start=m.index }
 else if(depth--===2){ const end=m.index+m[0].length; items.push({start,end,name:map.slice(start,end).match(/name="Name">([^<]*)/)?.[1]??''}) }
}
const model=f=>fs.readFileSync(new URL('../assets/models/'+f+'.rbxmx',import.meta.url),'utf8').replace(/^<roblox[^>]*>\s*|\s*<\/roblox>\s*$/g,'')
// the model named and moved to x y z, half a turn about Y first if `turned`
const put=(text,name,[x,y,z],turned)=>text
 .replace(/<string name="Name">[^<]*</,()=>`<string name="Name">${name}<`)
 .replace(/<CoordinateFrame name="CFrame">.*?<\/CoordinateFrame>/g,c=>c.replace(/<(X|Y|Z|R\d\d)>([^<]+)</g,(_,t,v)=>{
  v=+v
  const s=turned?-1:1
  return `<${t}>${(t==='X'?x+s*v:t==='Y'?y+v:t==='Z'?z+s*v:t[1]==='1'?v:s*v).toFixed(6)}<`}))
// the box round an Item's solid parts; y0: the foot of its upright ones (a leaning wall's goes underground)
const bounds=text=>{
 const b={x0:1/0,x1:-1/0,y0:1/0,z0:1/0,z1:-1/0}
 for(const p of text.split('<Item ').slice(1)){
  const cf=p.match(/name="CFrame">([\s\S]*?)<\/CoordinateFrame/)?.[1],size=p.match(/name="size">([\s\S]*?)<\/Vector3/i)?.[1]
  if(!cf||!size||/CanCollide">false/.test(p)) continue
  const n=(s,t)=>+s.match(new RegExp(`<${t}>([^<]+)<`))[1],S=[...'XYZ'].map(t=>n(size,t))
  const half=i=>[0,1,2].reduce((a,j)=>a+Math.abs(n(cf,`R${i}${j}`))*S[j]/2,0)
  b.x0=Math.min(b.x0,n(cf,'X')-half(0)); b.x1=Math.max(b.x1,n(cf,'X')+half(0))
  b.z0=Math.min(b.z0,n(cf,'Z')-half(2)); b.z1=Math.max(b.z1,n(cf,'Z')+half(2))
  if(Math.abs(n(cf,'R11'))>.9999) b.y0=Math.min(b.y0,n(cf,'Y')-half(1))
 }
 return b
}
const forts=items.filter(i=>/^Fortress/.test(i.name)),towers=items.filter(i=>/^Tower/.test(i.name))
if(forts.length!==1) throw Error(`${forts.length} fortresses on the map, not 1`)
const f=bounds(map.slice(forts[0].start,forts[0].end)),middle=at.length?spot[0]:(f.x0+f.x1)/2
const edits=towers.map(t=>{
 const b=bounds(map.slice(t.start,t.end)),x=(b.x0+b.x1)/2
 // its long slope away from the fortress: as built it's to the front's left, +X before the turn
 return {...t,text:put(model('watchtower/Watchtower'),t.name,[x,b.y0,(b.z0+b.z1)/2],x<middle)}
})
if(at.length) edits.push({...forts[0],text:put(model('fortress/Fortress'),'Fortress1',spot,true)})
for(const e of edits.sort((a,b)=>b.start-a.start)) map=map.slice(0,e.start)+e.text+map.slice(e.end)
fs.writeFileSync(file,map)
console.log(`placed ${towers.length} towers${at.length?' and the fortress':''}`)
