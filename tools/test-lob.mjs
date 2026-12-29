// A lobbed shell (FxView): it flies, explodes once where it lands, and its parts are reused only after the trail and smoke are gone.
// npm install --no-save luau-web@1.5.1 && node tools/test-lob.mjs
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const src=fs.readFileSync(new URL('../src/client/FxView.client.luau',import.meta.url),'utf8').replaceAll('\r','')
const cut=(a,b)=>{const i=src.indexOf(a),j=src.indexOf(b,i);if(i<0||j<0)throw Error('Missing '+a);return src.slice(i,j)}
const state=await LuauState.createAsync()
try{
 console.log(await state.loadstring(`
local clock,later,step,made,emits,bangs,bits=0,{},nil,{},0,0,0
local os={clock=function() return clock end}
local task={delay=function(t,f) table.insert(later,{at=clock+t,f=f}) end}
local V={} V.__index=V
local function v(x,y,z) return setmetatable({X=x,Y=y,Z=z},V) end
V.__add=function(a,b) return v(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end
V.__sub=function(a,b) return v(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
V.__mul=function(a,n) return v(a.X*n,a.Y*n,a.Z*n) end
function V:Lerp(b,t) return self+(b-self)*t end
V.__index=function(a,k) if k=="Magnitude" then return math.sqrt(a.X^2+a.Y^2+a.Z^2) end return V[k] end
local Vector3={new=v,one=v(1,1,1)}
local any any=setmetatable({},{__index=function() return any end,__call=function() return any end})
local Enum,CFrame,Color3,ColorSequence,NumberSequence,NumberRange,Vector2,TweenInfo,TweenService=any,any,any,any,any,any,any,any,any
local GuiService={ReducedMotionEnabled=false}
local workspace={BulkMoveTo=function() end,CurrentCamera={CFrame={Position=v(0,0,0)}}}
local RunService={Heartbeat={Connect=function(_,f) step=f end}}
local Instance={new=function(class)
 local o={Name=class,ClassName=class}
 o.Emit=function(_,n) emits+=1 bits+=n end
 o.Play=function() bangs+=1 end
 return setmetatable({},{__index=o,__newindex=function(self,k,x) o[k]=x if k=="Parent" and x then x[o.Name]=self end end})
end}
local folder={}
local function fxPart() local p=Instance.new("Part") table.insert(made,p) return p end
local shells=0
local bullet={Clone=function()
 local trail={Attachment0={},Attachment1={}}
 return {FindFirstChildOfClass=function() return trail end,Clone=function() shells+=1 return {FindFirstChildOfClass=function() return {} end} end}
end}
local Fx,muzzle,marks={},nil,0
function Fx.mark() marks+=1 end
${cut('local function gunTip(', 'local flights=')}
local function muzzleFlash(_,dir) muzzle=dir end
local Soundscape={play=function(kind) if kind=="boom" then bangs+=1 end end} -- (how often and how far they are heard: test-soundscape.mjs)
${cut('-- A lobbed shell or a light explosive','-- Where a lobbed shell will land')}
local function run(t)
 clock+=t
 step()
 for i=#later,1,-1 do if later[i].at<=clock then table.remove(later,i).f() end end
end
local function lob() Fx.lob(v(0,0,0),v(50,0,0),1,any,8,5) end
lob() assert(muzzle.X==50 and muzzle.Y==80,"its muzzle flash points up the arc") run(.5) assert(#made==0 and shells==1,"no explosion in flight")
run(.6) assert(#made==1 and emits==2 and bangs==1,"one explosion, with fire, smoke and a bang")
assert(made[1].Position.X==50,"where it lands")
run(.1) assert(#made==1 and emits==2,"only once")
lob() assert(shells==2,"a shell whose trail is still fading isn't reused")
run(1.1) assert(#made==2,"nor is a blast still smoking")
run(4) lob() run(1.1) assert(shells==2 and #made==2 and emits==6 and bangs==3,"then both are")
run(4) GuiService.ReducedMotionEnabled=true
lob() lob() run(1.1) assert(emits==10 and bangs==5,"two at once: two explosions")
for _,p in made do assert(p.Transparency==1 and p.PointLight.Brightness~=nil,"no flash with Reduced Motion") end
assert(marks==5,"each marks where it'll land")
run(4) bits=0
for _=1,70 do lob() end run(1.1)
assert(bits==20*22+40*9,"a barrage: fewer bits past 20 blasts, none past 60") -- 20 + 40 + 10
run(4) bits,bangs=0,0
workspace.CurrentCamera.CFrame.Position=v(650,0,0) lob() run(1.1)
assert(bits==9 and bangs==1,"far off: fewer bits")
return "Lob tests passed"
`,'lob',true)())
}finally{state.destroy()}
