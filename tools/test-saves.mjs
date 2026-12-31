// Saves that won't load or save, Coin purchases, parties arriving together, Quick Match and the Ruin's Locations: node tools/test-saves.mjs
import {LuauState} from 'luau-web'
import fs from 'node:fs'
const read=f=>fs.readFileSync(new URL('../src/'+f+'.luau',import.meta.url),'utf8').replaceAll('\r\n','\n')
const cut=(f,a,b)=>{const s=read(f),i=s.indexOf(a),j=s.indexOf(b,i);if(i<0||j<0)throw Error(f+': moved: '+a);return s.slice(i,j)}
const state=await LuauState.createAsync()
try{
for(const f of ['LoadSave','Campaign','Cities','Session','Standing','Progress'])state.loadstring(read('server/'+f),f,true)
const [ok]=await state.loadstring(`
local typeof=type
local waits,threads={},{}
local task={wait=function(n) table.insert(waits,n or 0) coroutine.yield() end}
local function go(f,...) local c=coroutine.create(f) table.insert(threads,c) assert(coroutine.resume(c,...)) end
local function settle() for _=1,50 do for _,c in threads do if coroutine.status(c)=="suspended" then assert(coroutine.resume(c)) end end end threads={} end
local studio,failures,saved,writes=false,0,{},0
local store={
 GetAsync=function(_,k) coroutine.yield() if failures>0 then failures-=1 error("503") end return saved[k] end,
 SetAsync=function(_,k,v) writes+=1 saved[k]=v end}
local connect={Connect=function()end}
local services={RunService={IsStudio=function() return studio end},Players={PlayerAdded={},PlayerRemoving={}},
 DataStoreService={GetDataStore=function() return store end},HttpService={JSONEncode=function(_,t) return t end},TeleportService={},
 ReplicatedStorage={Shared={WorldMap="WorldMap",CampaignRules="CampaignRules"}}}
local arrive,gone
services.Players.PlayerAdded.Connect=function(_,f) arrive=f end
services.Players.PlayerRemoving.Connect=function(_,f) gone=f end
local game={GetService=function(_,n) return services[n] end}
local mods={SaveKey=function(a,b) return a..b end}
local script={Parent=setmetatable({},{__index=function(_,k) return k end})}
local function require(n) return mods[n] end
local warn=function()end
local list={{id="glasshollow",name="Glasshollow"},{id="kesh",name="Kesh"}}
mods.WorldMap={list=list,byId={glasshollow=list[1],kesh=list[2]}}
mods.CampaignRules={START="glasshollow",new=function() return {owner={glasshollow="player",kesh="swarm"},turn=1,phase="map"} end}
mods.LoadSave=(function() ${read('server/LoadSave')}
end)()

-- a moment's failure is tried again; a long one is told, and Studio doesn't wait
local got
failures,saved.x7=2,"mine"
go(function() got={mods.LoadSave(store,"x",7)} end) settle()
assert(got[1] and got[2]=="mine" and #waits==2,"loads on the third try")
failures=99 go(function() got={mods.LoadSave(store,"x",7)} end) settle()
assert(got[1]==false and failures==95,"four tries, then says so")
studio,failures=true,99 go(function() got={mods.LoadSave(store,"x",7)} end) settle()
assert(got[1]==false and failures==98,"Studio tries once") studio,failures=false,0

-- campaigns, the whole module: its state is what it publishes
local handlers={}
mods.Remote=function(n) return {OnServerEvent={Connect=function(_,f) handlers[n]=f end},FireAllClients=function()end,FireClient=function()end} end
mods.Cities={isReserved=true,decide=function()end,kind=function() return "campaign" end,joinData=function() return {leader=1} end}
mods.Session={travel=function()end,endMode=function()end} mods.Director={}
local state={} local Instance={new=function() return state end}
local Random={new=function() return {} end}
local function campaign() arrive=nil (function() ${read('server/Campaign')}
end)() assert(arrive) end
local function player(id) local p={UserId=id,DisplayName="P"..id,Parent=true,at={}} function p:SetAttribute(k,v) self.at[k]=v end return p end
local function old() return {owner={glasshollow="player",kesh="player"},turn=30,phase="map"} end

saved.c_1=old() campaign()
local a,b,c=player(1),player(2),player(3)
go(arrive,b) go(arrive,a) go(arrive,c) c.Parent=nil settle()
assert(a.at.Campaign and b.at.Campaign and not c.at.Campaign,"both who stayed are in it, not the one who left")
assert(state.Value.commanderId==1 and state.Value.turn==30,"one campaign, the leader's, under the leader")
gone(a) assert(state.Value.commanderId==2,"and the other never dropped out of it")

local function newGame() -- the campaign is over, and its commander starts another: that saves
 mods.CampaignRules.new=function() return {owner={glasshollow="player",kesh="swarm"},turn=1,phase="won"} end
 saved.c_1=old() campaign() writes=0
 local p=player(1) go(arrive,p) settle()
 handlers.CampaignCmd(p,"new")
end
failures=99 newGame()
assert(writes==0 and saved.c_1.turn==30,"a campaign that couldn't be read is never written over")
assert(state.Value.turn==1,"though the party can play on")
failures=0 saved.c_1=nil
mods.CampaignRules.new=function() return {owner={},turn=1,phase="won"} end campaign() writes=0
local p=player(1) go(arrive,p) settle() handlers.CampaignCmd(p,"new")
assert(writes==1,"one that could be read does save")

-- joining: turned away if a save can't be read, never in Studio
local Cities,ReplicatedStorage={isReserved=false,kind=function() return "lobby" end},{GetAttribute=function()end}
local Heroes={starters={},default="kett"} local Drill={} local travel=function()end local print=function()end
local function remote() return {OnServerEvent={Connect=function() end}} end
local bad local Progress={load=function() return bad~="Progress" end} local Standing={load=function() return bad~="Standing" end}
local function enters()
 ${cut('server/Session','local function turnAway','Players.PlayerAdded:Connect(onPlayer)')}
 local q=player(9) q.Name="Q" function q:Kick() self.kicked=true end
 saved.tutorial_9=true failures=if bad=="tutorial" then 99 else 0
 go(onPlayer,q) settle() return q
end
local q=enters() assert(q.at.TutorialDone and not q.kicked,"a good load comes in")
for _,which in {"tutorial","Progress","Standing"} do
 bad=which studio=false q=enters() assert(q.kicked and q.at.TutorialDone==nil,which..": sent away")
 studio=true q=enters() assert(not q.kicked and q.at.TutorialDone,which..": Studio plays on") studio=false
end

-- Coin: bought once however often Roblox asks, and a leaver's last save tried again (Progress.luau, whole)
;(function()
 local prompt,leave={},nil
 local function copy(t) if type(t)~="table" then return t end local o={} for k,v in t do o[k]=copy(v) end return o end
 local store={GetAsync=function(_,k) return copy(saved[k]) end,UpdateAsync=function(_,k,f)
  coroutine.yield() if failures>0 then failures-=1 error("503") end saved[k]=copy(f(copy(saved[k]))) return copy(saved[k]) end}
 local people,close,here={},nil,{}
 local on={Connect=function()end}
 local found={DataStoreService={GetDataStore=function() return store end},MarketplaceService=prompt,TextChatService={},RunService=services.RunService,
  HttpService=services.HttpService,ReplicatedStorage={Shared={Heroes="Heroes",Progression="Progression",WeaponUpgrades="WeaponUpgrades"}},
  Players={PlayerRemoving={Connect=function(_,f) leave=f end},GetPlayers=function() return here end,GetPlayerByUserId=function(_,id) return people[id] end}}
 local game={GameId=1,GetService=function(_,n) return found[n] end,BindToClose=function(_,f) close=f end}
 local Instance={new=function() return {Triggered=on} end}
 local Enum={ProductPurchaseDecision={NotProcessedYet="later",PurchaseGranted="granted"}}
 local task={wait=task.wait,spawn=go}
 mods.Remote=function() return {OnServerEvent=on} end
 mods.Heroes={byId={}} mods.WeaponUpgrades={byId={}} mods.HeroBody={} mods.Score={earn=function() end,kill=function() end}
 mods.Progression={KILLS_PER_BXP=10,COIN_LOSS=.5,BXP_WIN=100,COIN_PRODUCT={id=5,coin=5000},bannerById={},skillById={}}
 local Progress=(function() ${read('server/Progress')}
end)()
 threads={} -- not the autosave, which would hide a save that's never tried again
 local function joins(id) local p=player(id) p.Name="B" people[id]=p Progress.load(p) return p end
 local function buy(id,receipt) local said go(function() said=prompt.ProcessReceipt({PlayerId=id,ProductId=5,PurchaseId=receipt}) end) settle() return said end
 failures=0
 local p=joins(21)
 assert(buy(21,"r1")=="granted" and saved.h_21.coin==5000 and p.at.Bank==5000,"a purchase is paid and saved")
 assert(buy(21,"r1")=="granted" and saved.h_21.coin==5000,"the same one again pays nothing more")
 failures=1 assert(buy(21,"r2")=="later" and saved.h_21.coin==5000,"not granted until it's saved")
 assert(buy(21,"r2")=="granted" and saved.h_21.coin==10000 and p.at.Bank==10000,"then paid once")
 assert(buy(99,"r3")=="later","nobody here to pay")
 Progress.earn(p,70,3) failures=2 go(leave,p) settle()
 assert(saved.h_21.coin==10070 and saved.h_21.bxp==3,"a leaver's failed save is tried again")
 local k=joins(23) k.GetAttribute=function(_,n) return n=="Mode" and k.mode end
 for _=1,20 do Progress.kill(k) end assert(k.at.Bxp==0,"no experience for kills outside battle")
 k.mode="Onslaught" for _=1,19 do Progress.kill(k) end assert(k.at.Bxp==1,"ten kills earn 1")
 here={k} Progress.win() assert(k.at.Bxp==101 and k.at.Bank==0,"an Onslaught's win pays no Coin: its missions do")
 Progress.win(1500) assert(k.at.Bxp==201 and k.at.Bank==1500 and Progress.spend(k,1500),"a win without missions does")
 Progress.lose(1500) assert(k.at.Bxp==201 and k.at.Bank==750 and Progress.spend(k,750),"and a loss pays half, with no Prestige") here={}
 assert(not Progress.spend(p,1) and not Progress.spend(k,1),"no Coin, no hire, nor for someone who left")
 Progress.earn(k,500,0) assert(Progress.spend(k,500) and not Progress.spend(k,1) and k.at.Bank==0,"paid once") settle()
 local q=joins(22) Progress.earn(q,40,0) failures=1
 local closed go(function() close() closed=true end)
 assert(not closed) settle() assert(closed and saved.h_22.coin==40,"the server closes once it's saved")
end)()

-- the Ruin: no Quick Match, no joining
${cut('server/Standing','function Standing.canEnter','-- A battle won on this server')}
local Player=nil
local sites=(function() ${read('shared/AtlasSites')}
end)()
local WorldMap={list={},byId={}}
for _,r in sites do local l={id=r[1],name=r[1],ruin=r[10]} table.insert(WorldMap.list,l) WorldMap.byId[l.id]=l end
${cut('server/Cities','function Cities.pickQuickMatch','\ndo\n')}
local function can(l) return Standing.canEnter(nil,l) end
local ruin
for _,l in WorldMap.list do if l.ruin then ruin=l end end
for i=0,999 do assert(not WorldMap.byId[Cities.pickQuickMatch({},25,i/1000,can)].ruin,"Quick Match stays out of the Ruin") end
assert(Cities.pickQuickMatch({[ruin.id]=9,glasshollow=1},25,0,can)=="glasshollow","even where a battle runs there")
local onJoin,sent,told local join={OnServerEvent={Connect=function(_,f) onJoin=f end}}
local joinResult={FireClient=function(_,_,ok) told=ok end} local RunService=services.RunService
local canTeleport=function() return true end local teleportToCity=function(_,id) sent=id end
${cut('server/Cities','join.OnServerEvent:Connect','-- Quick Match: the busiest')}
local j={GetAttribute=function()end}
onJoin(j,ruin.id) assert(sent==nil and told==false,"refused")
onJoin(j,"glasshollow") assert(sent=="glasshollow","let through")

-- Quick Match reads every running city, past the first page
local workspace,PVP,Config,WorldWar={GetServerTimeNow=function() return 0 end},":pvp",{Pvp={battles={"Clash"}}},{battles=function() return {"Clash"} end}
local quick local quickMatch={OnServerEvent={Connect=function(_,f) quick=f end}}
local okLoad,Players,Enum=true,{MaxPlayers=25},{SortDirection={}}
local running={} for _,l in WorldMap.list do table.insert(running,{key=l.id,value=1}) end
table.sort(running,function(x,y) return x.key<y.key end)
local last for i=201,#running do if can(WorldMap.byId[running[i].key]) then last=running[i] end end
last.value=20
local loadMap={GetRangeAsync=function(_,_,n,after)
 local page={} for _,r in running do if #page<n and (not after or r.key>after.key) then table.insert(page,r) end end return page end}
${cut('server/Cities','quickMatch.OnServerEvent:Connect','TeleportService.TeleportInitFailed')}
quick(j) assert(sent==last.key,"the busiest city, on the second page")
local duel for _,r in running do if r~=last and can(WorldMap.byId[r.key]) then duel=r.key end end
table.insert(running,{key=duel..PVP,value=2}) quick(j) assert(sent==last.key,"PVE never joins a PVP server")
function j:GetAttribute(k) return k=="Pvp" end quick(j) assert(sent==duel,"and PVP only its own")
return true
`,'Saves test',true)()
if(!ok)throw Error('failed')
console.log('Save tests passed: loads retried, campaigns never written over, parties kept together, purchases paid once, leavers saved, nobody sent into the Ruin')
}finally{state.destroy()}
