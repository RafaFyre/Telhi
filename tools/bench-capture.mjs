// Packing 2,500 live bugs for the players each tick (Bugs.capture and Bugs.send): what it costs, and a checksum of every byte sent.
// npm install --no-save luau-web@1.5.1 && node tools/bench-capture.mjs [an older Bugs.luau: fails unless both send the same]
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../src/'+f+'.luau',import.meta.url),'utf8').replaceAll('\r','')
const cut=(s,a,b)=>{const i=s.indexOf(a),j=s.indexOf(b,i);if(i<0||j<0)throw Error('Missing '+a);return s.slice(i,j)}
const net=read('shared/BugNet')
const field=(bugs,viewers)=>`
local real=os.clock local clock=0 local os={clock=function() return clock end}
local BugNet=(function() local BugNet={} BugNet.bears={}
${cut(net,'BugNet.LIVE, BugNet.BLOCK','-- Bug kinds by index')}
${cut(net,'BugNet.STATE =','function BugNet.selfTest')} return BugNet end)()
local ALLY="Telhi" local stepCount=0
local Config={Bands={edges={{50,60},{120,140},{300,330},{1000,1100}},detail={budget=1200,min=30,max=150,phone=40,pc=60}}} local D=Config.Bands.detail
local players={} local Players={GetPlayers=function() return players end} local workspace={GetServerTimeNow=function() return clock end}
local focusOf,detailOf,sentTo,goneBlocks={},{},{},{} local corpses={}
local Bugs={list={},regiments={},goneRegiments={},volleys={},buckets={[0]={},{},{},{},{}},openBattle=true}
local sum,bytes=0,0
local snapshot={FireClient=function(_,_,b) bytes+=buffer.len(b) for i=0,buffer.len(b)-1 do sum=(sum*31+buffer.readu8(b,i))%4294967291 end end}
${cut(bugs,'local function cellKey','-- Hitboxes:')}
${cut(bugs,'local function cellIn','local SNARED =')}
${cut(bugs,'local budgetOf =','return Bugs\n')}
local rnd=(function() local s=7 return function() s=(s*1103515245+12345)%2147483648 return s/2147483648 end end)()
for i=1,2500 do local s={hp=60} local k=if i%9==0 then nil else {id=i//200+1}
 Bugs.list[i]={id=i,kind=1+i%7,ownerIndex=if k then 0 else 1,faction=if i%2==0 then ALLY else "Enemy",s=if i%40==0 then 3 else 0,u=rnd()*20,v=rnd()*20,x=(rnd()-.5)*600,z=(rnd()-.5)*300,hp=60*rnd(),stats=s,attacks=i%5,block=k,rank=i%200+1} end
for i=1,${viewers} do players[i]={Parent=true} focusOf[players[i]]={X=(i-1)*50-60,Z=i*7} end
local costs={}
for tick=1,60 do clock+=.1 stepCount+=1
 for i,b in Bugs.list do b.x+=math.sin(i+tick)*1.2 b.z+=math.cos(i)*.4 if (i+tick)%12==0 then b.attacks+=1 end end
 for _,f in focusOf do f.X+=.8 end
 local at=real() Bugs.capture({}) local spent=real()-at
 local pack=BugNet.pack -- the checksum isn't timed
 local fire=snapshot.FireClient local sent={} snapshot.FireClient=function(_,_,b) sent[#sent+1]=b end
 at=real() Bugs.send(true) spent+=real()-at snapshot.FireClient=fire for _,b in sent do fire(nil,nil,b) end
 costs[tick]=spent*1000 end
local total=0 for _,c in costs do total+=c end
return table.concat({sum,bytes,total/#costs}," ")`
const run=async(bugs,n)=>{const s=await LuauState.createAsync();const [r]=await s.loadstring(field(bugs,n),'capture',true)();s.destroy();return r.split(' ').map(Number)}
const now=read('server/Bugs'),old=process.argv[2]&&fs.readFileSync(process.argv[2],'utf8').replaceAll('\r','')
for(const n of [1,4,12]){
 const a=[],b=[];let x,y
 for(let i=0;i<3;i++){if(old){x=await run(old,n);a.push(x[2])}y=await run(now,n);b.push(y[2])}
 const mid=l=>l.sort((p,q)=>p-q)[1].toFixed(2)
 console.log(`${n} player(s): ${old?mid(a)+' to ':''}${mid(b)} ms a tick, ${y[1]} bytes, checksum ${y[0]}`)
 if(old&&(x[0]!==y[0]||x[1]!==y[1])){console.error('The two sent different packets');process.exitCode=1}
}
