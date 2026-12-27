// What tools/place-fortress.mjs and tools/place-walls.mjs share: models as .rbxmx text, moved about.
import fs from 'node:fs'
// the Item in assets/models/<f>.rbxmx
export const model=f=>fs.readFileSync(new URL('../assets/models/'+f+'.rbxmx',import.meta.url),'utf8').replace(/^<roblox[^>]*>\s*|\s*<\/roblox>\s*$/g,'')
// the model named and moved to x y z, `quarters` of a turn about Y first
export const put=(text,name,[x,y,z],quarters=0)=>{
 const [c,s]=[[1,0],[0,1],[-1,0],[0,-1]][(quarters%4+4)%4]
 return text
  .replace(/<string name="Name">[^<]*</,()=>`<string name="Name">${name}<`)
  .replace(/<CoordinateFrame name="CFrame">.*?<\/CoordinateFrame>/g,f=>{
   const v=Object.fromEntries([...f.matchAll(/<(X|Y|Z|R\d\d)>([^<]+)</g)].map(m=>[m[1],+m[2]]))
   const out={X:x+c*v.X+s*v.Z,Y:y+v.Y,Z:z-s*v.X+c*v.Z}
   for(const j of '012'){ out['R0'+j]=c*v['R0'+j]+s*v['R2'+j]; out['R1'+j]=v['R1'+j]; out['R2'+j]=-s*v['R0'+j]+c*v['R2'+j] }
   return f.replace(/<(X|Y|Z|R\d\d)>([^<]+)</g,(_,t)=>`<${t}>${out[t].toFixed(6)}<`)
  })
}
