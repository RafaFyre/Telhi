// Runs the start-up self-checks of Field.luau and the pure rules, on the real Config: one that fails in Studio stops the whole server.
// npm install --no-save luau-web@1.5.1 && node tools/test-selfchecks.mjs
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../src/'+f+'.luau',import.meta.url),'utf8').replaceAll('\r','')
const section=(src,a,b)=>{const i=src.indexOf(a),j=src.indexOf(b,i);if(i<0||j<0)throw Error('Missing '+a);return src.slice(i,j)}
const shared=['Config','Units','Gear','Keywords','Traits','Rules','BugNet','Warband','WorldMap','Factions','Sides','Armory','Progression']
const run=async(name,after)=>{
 const state=await LuauState.createAsync()
 try{
  await state.loadstring(`
local any any=setmetatable({},{__index=function() return any end,__call=function() return any end,__mul=function() return any end,__add=function() return any end,__sub=function() return any end,__unm=function() return any end,__div=function() return any end})
local Vector3=setmetatable({new=function(x,y,z) return vector.create(x or 0,y or 0,z or 0) end,zero=vector.zero,one=vector.one,xAxis=vector.create(1,0,0),yAxis=vector.create(0,1,0),zAxis=vector.create(0,0,1)},{})
local CFrame,Color3,Enum,Instance,NumberRange,Random,workspace,Vector2,UDim2,ColorSequence,NumberSequence,BrickColor,TweenInfo=any,any,any,any,any,any,any,any,any,any,any,any,any
local typeof=function(v) return if type(v)=="vector" then "Vector3" else type(v) end
local task={spawn=function() end,wait=function() end,defer=function() end,delay=function() end}
local function named(kind) return setmetatable({},{__index=function(_,k) return if k=="Parent" then named(kind) elseif k=="Shared" then named("shared") else kind.."/"..k end}) end
local game={GetService=function(_,s) return if s=="ReplicatedStorage" then named("shared") else any end}
local loaded,src={},{}
local function require(id) if loaded[id]==nil then loaded[id]=if src[id] then src[id](named(string.split(id,"/")[1])) else any end return loaded[id] end
${shared.map(m=>`src["shared/${m}"]=function(script)\n${read('shared/'+m)}\nend`).join('\n')}
src["server/Mass"]=function()
 local Mass=setmetatable({},{__index=any}) local F=require("shared/Config").Field
${section(read('server/Mass'),'local BIG_ROWS','function Mass.centre')}
 return Mass
end
src["server/Bugs"]=function()
 local Bugs=setmetatable({},{__index=function(_,k) return if k=="spatial" then nil else any end}) local CLEAR=1
 local function heroOwned() return false end
${section(read('server/Bugs'),'function Bugs.join(','-- Where a block')}
${section(read('server/Bugs'),'function Bugs.aloft','\nend\n')}
end
 return Bugs
end
src["server/Field"]=function(script)
${read('server/Field')}
end
${after}
`,name,true)()
  console.log('ok   '+name)
 }catch(e){console.log('FAIL '+name+': '+e.message.split('\n')[0]);process.exitCode=1}finally{state.destroy()}
}
await run('Field','require("server/Field")')
for(const m of ['Rules','BugNet','Warband']) await run(m,`require("shared/${m}").selfTest()`)
