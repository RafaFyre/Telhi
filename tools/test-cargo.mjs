// The food run (Missions.luau's stash) with its crates and drums: every model it names is in Cargo.rbxmx, and a run goes from pickup to delivery and cleans up.
// npm install --no-save luau-web@1.5.1 && node tools/test-cargo.mjs
import fs from 'node:fs'
import assert from 'node:assert/strict'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../src/'+f,import.meta.url),'utf8').replaceAll('\r','')
const src=read('server/Missions.luau')
const models=Object.fromEntries(read('shared/Models/Cargo.rbxmx').split('<Item class="Model">').slice(1).map(m=>[...m.matchAll(/<string name="Name">([^<]+)/g)].map(n=>n[1])).map(([name,...parts])=>[name,parts]))
const section=(a,b)=>{const i=src.indexOf(a),j=src.indexOf(b,i);assert(i>=0&&j>i,a);return src.slice(i,j)}
const state=await LuauState.createAsync()
await state.loadstring(src,'Missions',true)
// Vectors are tables here; a CFrame is only where it is.
const out=await (await state.loadstring(`
local V={} V.__index=function(v,k) if k=="Unit" then local n=math.sqrt(v.X^2+v.Y^2+v.Z^2) return Vector3.new(v.X/n,v.Y/n,v.Z/n) end end
V.__add=function(a,b) return Vector3.new(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end
V.__mul=function(a,k) return Vector3.new(a.X*k,a.Y*k,a.Z*k) end
Vector3={new=function(x,y,z) return setmetatable({X=x,Y=y,Z=z},V) end}
local C={__mul=function(a,b) return CFrame.new(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end}
CFrame={new=function(x,y,z) if type(x)=="table" then x,y,z=x.X,x.Y,x.Z end return setmetatable({X=x,Y=y,Z=z},C) end,Angles=function() return CFrame.new(0,0,0) end}
local live=0
local function thing(name,kids)
	local t={Name=name,CFrame=CFrame.new(0,0.9,0),kids=kids or {},Size={Y=80},Destroy=function() live-=1 end}
	function t.Clone() live+=1 local k={} for i,n in t.kids do k[i]=thing(n) end return thing(name,k) end
	function t.FindFirstChild(_,n) for _,k in t.kids do if k.Name==n then return k end end return nil end
	function t.GetChildren() return t.kids end
	function t.PivotTo(_,cf) t.at=cf end
	return t
end
Instance={new=function(c) return thing(c) end}
local shelf={${Object.entries(models).map(([n,p])=>`["${n}"]=thing("${n}",{${p.map(x=>`"${x}"`)}})`)}}
local ReplicatedStorage={Shared={Models={Cargo=setmetatable({},{__index=function(_,n) return assert(shelf[n],"no model "..n) end})}}}
local pick=0
local rng={NextInteger=function(_,a,b) return a+pick%(b-a+1) end,NextNumber=function(_,a) return a or 0 end}
local Surfaces={ground=function() return 2 end}
local Nav={free=function(x,z) return x,z end}
local ALLY="Ally"
local MS={stash={pickup=8}}
local ITEMS={{color=0}}
local Sides={ours={hero={},line={}},pick=function() return {} end}
local heroes={}
local Bugs={stash={pos=Vector3.new(0,0,0),radius=10},list={},heroes=function() return heroes end,posOf=function(b) return b.pos end,spawn=function(_,_,at) return {pos=at,hp=1} end}
local function takePoi() return 1 end
local function beacon() live+=1 return thing("Mark") end
local function ring(c) return c end
local function flatDist2(a,b) return (a.X-b.X)^2+(a.Z-b.Z)^2 end
${section('local CARGO =','local TELHI')}
${section('-- One small crate','local AROUND')}
local KINDS={}
${section('function KINDS.stash','function KINDS.hold')}
local lines={}
for n=0,9 do -- every depot, both kinds
	pick=n
	local host={pois={{Position=Vector3.new(100,0,0)}},used={},folder={}}
	local run=KINDS.stash(host)
	assert(live==3,"the crate, its depot and the mark")
	assert(run.step()==nil)
	heroes={{owner=1,root={Position=Vector3.new(97,0,0)}}}
	assert(run.step()==nil and run.text():find("Escort"),"a hero picks it up")
	heroes[1].root.Position=Vector3.new(50,0,0)
	assert(run.step()==nil and run.where().X==50,"it goes with the hero")
	heroes[1].root.Position=Vector3.new(20,0,0)
	assert(run.step()=="done","delivered")
	run.cleanup()
	assert(live==0,"all of it is gone after")
	heroes={}
end
-- the crate's height, on the ground and carried
local c,lift=cargo({},"Barrel")
lift(Vector3.new(5,2,6))
local drum=c:FindFirstChild("Drum")
assert(math.abs(drum.CFrame.Y-2.9)<1e-6 and drum.CFrame.X==5 and drum.Anchored==nil and not drum.CanCollide)
for _,p in c:GetChildren() do assert(p==drum or p.Anchored==false) end
for _,k in CARGO_KINDS do for _,d in DEPOTS do assert(CARGO[k..d]) end end
return "ok"
`,'test',true))()
assert.equal([].concat(out)[0],'ok')
console.log('cargo ok')
