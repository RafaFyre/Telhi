// The outpost's stages come up at 0, 25 and 75% built (Structures.site), its files compile, and its solid boxes (Blueprints.luau) fit the model.
// npm install --no-save luau-web@1.5.1 && node tools/test-outpost.mjs
import fs from 'node:fs'
import assert from 'node:assert/strict'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../src/'+f,import.meta.url),'utf8').replaceAll('\r','')
const state=await LuauState.createAsync()
for(const f of ['server/Structures','server/Missions','server/Director','shared/Blueprints','shared/Config'])await state.loadstring(read(f+'.luau'),f,true)

const src=read('server/Structures.luau'),from=src.indexOf('function Structures.site('),to=src.indexOf('-- Stands a structure at a plot')
assert(from>0&&to>from)
const out=await (await state.loadstring(`
local Vector3={new=function(x,y,z) return vector.create(x,y,z) end}
local Surfaces={frame=function() return {Y=2.4} end}
local Structures,log={},{}
${src.match(/^local STAGES = .*$/m)[0]}
local function outpostModel(stage,at) table.insert(log,"+"..stage.."@"..at.y) return {Destroy=function() table.insert(log,"-"..stage) end} end
${src.slice(from,to).replaceAll('at.X','at.x').replaceAll('at.Z','at.z')}
local show=Structures.site(vector.create(5,0,6),nil,nil)
for _,p in {0,0.1,0.249,0.25,0.5,0.749,0.75,0.99} do table.insert(log,tostring(p)) show(p) end
table.insert(log,"nil") show(nil) show(nil)
return table.concat(log," ")`,'site',true))()
assert.equal(String([out].flat()[0]),'0 +Worksite@2 0.1 0.249 0.25 -Worksite +Frame@2 0.5 0.749 0.75 -Frame +Partial@2 0.99 nil -Partial')

const xml=read('shared/Models/Outpost.rbxmx'),names=['Outpost','Worksite','Frame','Partial']
const at=names.map(n=>xml.lastIndexOf(`<Item class="Model"><Properties><string name="Name">${n}</string>`))
assert(at.every((v,i)=>v>0&&(!i||v>at[i-1])),'a Model of each stage')
const solid=s=>[...s.matchAll(/<Item class="(?:Part|WedgePart)">.*?<\/Item>/gs)].filter(m=>m[0].includes('"CanCollide">true'))
assert.equal(solid(xml.slice(at[1])).length,0,'engineers walk about in the unfinished ones')
const boxes=solid(xml.slice(at[0],at[1])).map(([p])=>{
 const n=t=>+p.match(new RegExp(`<${t}>(.*?)</${t}>`))[1],size=p.match(/name="size"><X>(.*?)<\/X><Y>(.*?)<\/Y><Z>(.*?)<\/Z>/).slice(1).map(Number)
 return [0,1,2].map(i=>{const h=size.reduce((a,s,j)=>a+Math.abs(n(`R${i}${j}`))*s/2,0),c=n('XYZ'[i]);return [c-h,c+h]})})
const kinds=read('shared/Blueprints.luau'),mine=kinds.slice(kinds.indexOf('\toutpost = {'),kinds.indexOf('\n}\n',kinds.indexOf('\toutpost = {')))
const v=[...mine.matchAll(/Vector3\.new\((.*?)\)/g)].map(m=>m[1].split(',').map(Number)),prints=[]
for(let i=0;i<v.length;i+=2)prints.push(v[i].map((c,k)=>[c-v[i+1][k]/2,c+v[i+1][k]/2]))
assert.equal(prints.length,9)
for(const b of prints)assert(boxes.some(m=>[0,2].every(k=>Math.abs((b[k][0]+b[k][1]-m[k][0]-m[k][1])/2)<0.6&&Math.abs((b[k][1]-b[k][0])-(m[k][1]-m[k][0]))<3)),'a box with nothing solid in the model: '+b)
// and every solid part of the model meets a box
for(const m of boxes)assert(prints.some(b=>[0,1,2].every(k=>m[k][0]<b[k][1]&&b[k][0]<m[k][1])),'solid outside the boxes: '+m)
const span=(l,k)=>[Math.min(...l.map(b=>b[k][0])),Math.max(...l.map(b=>b[k][1]))]
for(const k of [0,1,2])span(boxes,k).forEach((e,i)=>assert(Math.abs(e-span(prints,k)[i])<2.2,`axis ${k}: ${span(boxes,k)} / ${span(prints,k)}`))
console.log('outpost: stages, files and boxes pass')
