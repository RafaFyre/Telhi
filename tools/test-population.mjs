// npm install --no-save luau-web@1.5.1 && node tools/test-population.mjs
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
import { pathToFileURL } from "node:url";
const { LuauState } = await import(pathToFileURL(createRequire(import.meta.url).resolve("luau-web")));
const state = await LuauState.createAsync();
const read = path => readFileSync(new URL("../" + path, import.meta.url), "utf8").replaceAll("\r", "");
function section(src, start, stop) {
    const a = src.indexOf(start), b = src.indexOf(stop, a);
    if (a < 0 || b < 0) throw Error("Missing section " + start);
    return src.slice(a, b);
}
const source = read("src/server/Bugs.luau");
const baseline = process.argv[2] && readFileSync(process.argv[2], "utf8").replaceAll("\r", "");
const compare = baseline ? `
local before = {}
${section(baseline,"function Bugs.all()", "-- Living creeps per owner").replace("function Bugs.all", "function before.all")}
local function measure(fn)
 local ms={}
 for i=1,7 do
  local asOf=os.clock()
  local result=fn()
  ms[i]=(os.clock()-asOf)*1000
  assert(#result==300000)
 end
 table.sort(ms)
 return ms[4]
end
local original, current = before.all(), Bugs.all()
for i,b in original do assert(current[i]==b) end
print("Median snapshot milliseconds", measure(before.all),measure(Bugs.all))
do
 ${section(baseline,"function Bugs.wake(m)", "-- from (optional)").replaceAll("Bugs.wake(", "before.wake(").replace("function Bugs.awaken", "function before.awaken")}
 before.awaken(0,0,30)
 print("Uncapped live count",#Bugs.list)
 assert(#Bugs.list==14462)
 while #Bugs.list>2462 do Bugs.sleepNow(Bugs.list[#Bugs.list],#Bugs.list) end
end
` : "";
const test = `
local Config={Bands={liveCap=2500,wakeRate=150}}
local F={files=10,spacing=5}
local Bugs={list={},byId={},blocks={},regiments={}}
local ALLY="A"
local serial=0
local function claimId() serial+=1 return serial end
local function newBug() return {hp=10,stats={}} end
function Bugs.spot(k,i) return 0,k.cx,k.cz end
function Bugs.place(k,i) return k.cx,k.cz end
${section(source,"local cap = Config.Bands.liveCap","-- A new numbers member")}
${section(source,"function Bugs.all()", "-- from (optional)")}
${section(source,"function Bugs.count(faction","function Bugs.usedSlots")}
do
 local samples=0
 local Surfaces={ground=function() samples+=1 return 7 end}
 local stepCount=0
 ${section(source,"local function xyzOf","-- A sniper's pick")}
 local target={block={cx=10,cz=20},rank=1}
 local x,y,z=xyzOf(target)
 assert(x==10 and y==7 and z==20)
 assert(xyzOf(target)==10 and samples==1)
 stepCount+=1
 target.block.cx=30
 assert(xyzOf(target)==30 and samples==2)
 target.live,target.px=true,40
 assert(xyzOf(target)==40 and samples==2)
end
-- Retiring a block during a sweep must preserve the next snapshot's order.
do
 local stepCount,focusOf = 1,{}
 local first,last={id=1},{id=11}
 Bugs.buckets={[1]={first,{id=6,gone=true},last},[2]={{id=2}}}
 ${section(source,"local function updateMarch(now:", "local function claimId")}
 updateMarch(1)
 assert(#Bugs.buckets[1]==2 and Bugs.buckets[1][1]==first and Bugs.buckets[1][2]==last)
 assert(#Bugs.buckets[2]==1)
end
local stats={traits={}}
for i=1,15000 do
 local k={cx=i<=600 and 0 or 500,cz=0,faction=ALLY,members={}}
 Bugs.blocks[i]=k
 for j=1,20 do
  k.members[j]={hp=10,rank=j,block=k,stats=stats,faction=ALLY}
 end
end
local function check()
 assert(#Bugs.list<=2500)
 local seen={}
 for _,b in Bugs.list do assert(b.live and Bugs.byId[b.id]==b and not seen[b]) seen[b]=true end
 assert(Bugs.count(ALLY)==300000)
 assert(#Bugs.all()==300000)
end
check()
for i=601,740 do for _,m in Bugs.blocks[i].members do Bugs.wake(m) end end
assert(#Bugs.list==2462)
check()
${compare}
Bugs.awaken(0,0,30)
assert(#Bugs.list==2500)
for _,b in Bugs.list do assert(b.x==0) end
check()
Bugs.spawn("other",stats,{X=2,Z=3})
assert(#Bugs.list==2500)
local k=Bugs.blocks[15000]
k.members[1].hp=0
k.dirty=true
k.members[2].owner="test"
k.hasOwner=true
Bugs.regiments[1]={count=1,members={{hp=10,owner="test"}},faction=ALLY}
assert(Bugs.count(ALLY)==300000 and #Bugs.all()==300001 and Bugs.countOwned().test==2)
do -- a summons at the cap: the furthest leave, one for one, and never a hero's own or a stunned one
 local far={}
 for i,b in Bugs.list do if b.block then b.block={heroD=i} far[b]=i end end
 local owned,stunned=Bugs.list[2400],Bugs.list[2399]
 owned.block.owned,stunned.stun=true,1
 linedUp=-math.huge
 local spawned={}
 local at=os.clock()
 for i=1,100 do spawned[i]=Bugs.spawn("other",stats,{X=2,Z=3}) end
 print(string.format("100 spawns at the cap: %.1f ms",(os.clock()-at)*1000))
 assert(#Bugs.list==2500 and owned.live and stunned.live)
 for _,b in spawned do assert(b.live) end
 local kept,least,gone=0,math.huge,0
 for b,d in far do
  if b.live then if b~=owned and b~=stunned then kept=math.max(kept,d) end
  else gone+=1 least=math.min(least,d) end
 end
 assert(gone==100 and least>kept)
end
return "Passed 300k population, 12k in range, direct spawn, dirty and regiment tests"
`;
try {
    state.loadstring(source,"Bugs",true);
    console.log(...await state.loadstring(test,"population",true)());
} finally {
    state.destroy();
}

