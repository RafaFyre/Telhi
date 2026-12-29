// Fixed 20k sample per VM. No Studio, map assets, network or game session.
import { readFileSync } from 'node:fs'
import { LuauState } from 'luau-web'
const src = readFileSync(process.argv[2] || 'src/server/Bugs.luau','utf8').replaceAll('\r','')
function section(start,end) {
  const i=src.indexOf(start), j=src.indexOf(end,i)
  if(i<0 || j<i) throw Error(start)
  return src.slice(i,j)
}
for (const clash of [true,false]) {
  const vm=await LuauState.createAsync()
  try {
    const result=await vm.loadstring(`
local Bugs={list={},byId={},canWake=function() return true end,spot=function()return 0,4,8 end}
local F={files=10,hitboxPad=0}
local Climb={climbs=function() return false end}
local BugNet={kindOf={Ant=1,Flag=2},bears={[2]=true}}
local body={Size={X=1,Z=2},Position={Y=1},Color=42}
local bodies={Ant=body,Flag=body}
local function claimId() return 3 end
${section('local function newBug(', '-- Only numerical')}
${section('local function goLive(', '-- A new bug standing')}
${section('local function heroOwned(', 'function Bugs.setFort')}
${section('function Bugs.join(', "-- Where a block")}
${section('function Bugs.spawnNumber(', 'local nextBlockId')}
${section('function Bugs.wake(', '-- Live bug -> numbers')}
${section('local sleptIds =', '-- Wakes every numbers')}
local stats={name='Ant',hp=42,speed=8,traits={}}
local banner={name='Flag',hp=48,speed=7,traits={}}
local army={clash=${clash},blockSize=200,muster=12}
local blocks=table.create(100)
local start=gcinfo()
for i=1,100 do
 local k={members={},faction='A'}
 blocks[i]=k
 if army.clash then
  k.army=army
  Bugs.muster(k,stats,banner,200)
 else
  for j=1,200 do
   local m=Bugs.spawnNumber('A',stats,k)
   m.army,m.muster=army,12
  end
 end
end
local used=gcinfo()-start
for _,k in blocks do
 for j,m in k.members do
  assert(m.rank==j and m.block==k and m.army==army and m.muster==12)
  assert(m.hp==(if army.clash and j==5 then 48 else 42))
 end
end
local a,b=blocks[1].members[1],blocks[1].members[2]
a.hp-=4
assert(a~=b and b.hp==42 and blocks[2].members[1].hp==42)
assert(Bugs.wake(a) and Bugs.byId[3]==a and a.x==4 and a.z==8)
Bugs.sleepNow(a)
assert(not a.live and a.hp==38 and a.id==0)
if army.clash then
 blocks[1].rankOffset=1
 assert(b.rank==1)
end
a.block=nil
assert(a.block==nil and not Bugs.wake(a))
Bugs.join(blocks[2],a)
assert(a.block==blocks[2] and a.rank==201 and a.hp==38)
return used
`, 'memory',true)()
    console.log(clash?'Clash':'Stress', result[0], 'KiB for 20000 soldiers, lifecycle checks passed')
  } finally { vm.destroy() }
}

const client=readFileSync('src/client/BugView.luau','utf8').replaceAll('\r','')
const vm=await LuauState.createAsync()
try {
  vm.loadstring(client,'BugView',true)
  vm.loadstring(src,'Bugs',true)
  const trim=client.slice(client.indexOf('local nextPoolCheck ='),client.indexOf('local sampleTime, sampleFrames'))
  await vm.loadstring(`
local freeRows,freeFlips,freeDots,freeRigs={},{},{},{{},{}}
local destroyed=0
local function part()
 return {Destroy=function(self) assert(not self.dead) self.dead=true destroyed+=1 end}
end
for i=1,1000 do freeRows[i]={part=part()} freeFlips[i]=part() freeDots[i]=part() end
for _,pool in freeRigs do for i=1,10 do pool[i]=part() end end
${trim}
for i=1,3000 do
 local previous=destroyed
 trimHubPools()
 assert(destroyed-previous<=24)
end
assert(#freeRows==128 and #freeFlips==128 and #freeDots==128)
assert(#freeRigs[1]==2 and #freeRigs[2]==2 and destroyed==2632)
`, 'hub pools',true)()
  console.log('Hub pool cleanup limits and reserve checks passed')
} finally { vm.destroy() }
