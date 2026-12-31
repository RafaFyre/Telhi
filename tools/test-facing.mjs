// A formation bug standing still faces its block's way, whichever way it last stepped (BugView's yawOf); a loose one
// turns to what it shoots (BugView.aim).
// npm install --no-save luau-web@1.5.1 && node tools/test-facing.mjs
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const src=fs.readFileSync(new URL('../src/client/BugView.luau',import.meta.url),'utf8').replaceAll('\r','')
const cut=(a,b)=>{const i=src.indexOf(a),j=src.indexOf(b,i);if(i<0||j<0)throw Error('Missing '+a);return src.slice(i,j)}
const state=await LuauState.createAsync()
console.log(...await (await state.loadstring(`
local Scale={ID=65535} local looks={{stats={}},{stats={ranged=true}},{stats={riders={}}}}
local BugView={blocks={[7]={facing=math.pi}}} -- marching toward -Z
local function surfaceFrame() return {PointToObjectSpace=function(_,p) return p end} end -- standing at 0, 0, 0
${cut('-- What a bug has just shot at',"-- A rig's body")}
${cut('-- Which way the camera sees a bug','-- The sheet cell a flipbook')}
local function view(v,now) return viewOf(yawOf(v,now),0,50) end -- the camera behind the block, at +Z
local back={yaw=math.pi,kind=1,block=7,walkedAt=10} -- it stepped back toward the camera at 10
assert(view(back,10.5)==0,"walking back: its face")
assert(view(back,11.5)==2,"back in the ranks: its back")
back.attackAt=11 assert(view(back,12)==0,"still striking") assert(view(back,13.5)==2)
back.kind=2 assert(view(back,12)==2,"a gunner firing from the ranks")
assert(view({yaw=math.pi,block=0},99)==0,"a loose bug keeps its own way")
assert(view({yaw=math.pi,block=8},99)==0,"a block not known yet")
assert(view({yaw=math.pi,block=7,layout={}},99)==0,"a layout entry has the block's already")
local loose={yaw=0,kind=2,block=0}
local function seen(at) return viewOf(yawOf(loose,99),at.X,at.Z) end
for _,at in {{X=0,Z=50},{X=50,Z=0},{X=-50,Z=0},{X=0,Z=-50}} do
 BugView.aim(loose,at,false) assert(seen(at)==0,"who it shoots sees its face") assert(seen({X=-at.X,Z=-at.Z})==2)
end
BugView.aim(loose,{X=0,Z=50},true) assert(seen({X=0,Z=-50})==0,"its second gun doesn't turn it")
local ranks={yaw=0,kind=2,block=7} BugView.aim(ranks,{X=0,Z=50},false) assert(ranks.yaw==0,"in the ranks: the block's way")
local fly={yaw=0,kind=3,block=0} BugView.aim(fly,{X=0,Z=50},false) assert(fly.yaw==0,"a dragonfly's flight turns it, not its gun")
return "ok"
`,'facing',true))())
