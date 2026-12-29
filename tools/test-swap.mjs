// The Super Major's two weapons (Units.luau's swap): the step's own lines change them over by how far his enemy is, never mid-blow, and never back and forth.
// npm install --no-save luau-web@1.5.1 && node tools/test-swap.mjs
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
import fs from 'node:fs'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../src/'+f+'.luau',import.meta.url),'utf8').replaceAll('\r','')
const cut=(s,a,b)=>{const i=s.indexOf(a),j=s.indexOf(b,i);if(i<0||j<0)throw Error('Missing '+a);return s.slice(i,j)}
const bugs=read('server/Bugs'),units=read('shared/Units')
const row=name=>{const t=cut(units,`		name = "${name}",`,'\n	},');return `{name="${name}",swap=${t.match(/swap = (\{[^}]*\})/)[1]},attackCooldown=${t.match(/attackCooldown = ([\d.]+)/)[1]},range=${t.match(/ range = ([\d.]+)/)[1]}}`}
const state=await LuauState.createAsync()
for(const f of ['server/Bugs','client/BugAnim.client','client/BugView','shared/Units','shared/Gear','shared/Sides'])state.loadstring(read(f),f,true) // compiles
console.log(await state.loadstring(`
local knife,gun=${row('Super Major')},${row('Super Major Gunner')}
local Units,BugNet={SWAP=${units.match(/Units.SWAP = ([\d.]+)/)[1]},byName={[knife.name]=knife,[gun.name]=gun}},{kindOf={[knife.name]=7,[gun.name]=8}}
local b={stats=knife,kind=7,lastAttack=0,block={}}
local function step(bestDist,now)
	local s,best=b.stats,bestDist and {}
	bestDist=bestDist or math.huge
${cut(bugs,'		local swap = s.swap','		local goal: Vector3? = nil')}
	assert(s==b.stats,"the rest of the tick goes by the new one")
	return s
end
assert(step(nil,10)==knife and step(5,10)==knife and step(knife.swap.beyond-1,10)==knife,"nobody, or near: the knife")
b.lastAttack=9.5 assert(step(60,10)==knife,"not mid-blow")
assert(step(60,11)==gun and b.kind==8 and b.block.dirty,"far: the gun")
assert(11-b.lastAttack<gun.attackCooldown,"it takes him a moment to take it in hand")
assert(step(3,12)==gun,"not at once") assert(step(3,11+Units.SWAP+.1)==knife and b.kind==7,"near: the knife again")
local swaps,last,now=0,b.stats,20
for i=0,99 do now+=.1 local s=step(knife.swap.beyond+(i%2==0 and 2 or -2),now) if s~=last then swaps+=1 last=s end end
assert(swaps==1,"no back and forth at the edge")
assert(gun.swap.within>knife.range and knife.swap.beyond<gun.range,"each has a weapon for where he is")
return "Passed: the Super Major swaps weapons"
`,'swap',true)())
