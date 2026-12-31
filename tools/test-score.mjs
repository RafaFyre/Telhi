// The end of a match: the counting (server/Score.luau), then the end screen (client/MatchEnd.client.luau) run through its three pages on
// test-council's stand-in for Roblox's GUI, its camera and its clean-up.
// npm install --no-save luau-web@1.5.1 && node tools/test-score.mjs [folder]   (writes the pages there to look at)
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../'+f,import.meta.url),'utf8').replaceAll('\r','')
const cut=(s,a,b)=>{const i=s.indexOf(a),j=s.indexOf(b,i);if(i<0||j<0)throw Error('Missing '+a);return s.slice(i,j)}
const state=await LuauState.createAsync()
for(const f of ['src/server/Bugs.luau','src/server/Blocks.luau','src/server/Flight.luau','src/server/WarTurtle.luau','src/server/ShellrazerBattery.luau','src/server/Abilities.luau','src/server/Director.luau','src/server/Session.luau','src/server/Standing.luau','src/client/Strategic.client.luau','src/client/BattleMap.client.luau','src/client/MapCamera.client.luau','src/client/Leap.client.luau','src/client/Armory.client.luau']) state.loadstring(read(f),f,true) // they compile
await state.loadstring(`
local here,sent={},{}
local gone
local Players={PlayerRemoving={Connect=function(_,f) gone=f end},GetPlayers=function() return here end}
local game={GetService=function() return Players end}
local script={Parent={Remote=1}} local function require() return function() return {FireClient=function(_,p,r) sent[p]=r end} end end
local Score=(function()
${read('src/server/Score.luau')}
end)()
local function player(id,mode) local p={UserId=id,DisplayName="P"..id,Parent=true,mode=mode} p.GetAttribute=function() return p.mode end table.insert(here,p) return p end
local a,b,c,hub=player(1,"Onslaught"),player(2,"Onslaught"),player(3,"Revelation"),player(4,nil)
local ant,hero,boss={stats={}},{stats={hero=true}},{stats={keywords={"Miniboss"}}}
for _=1,3 do Score.kill(a,ant) end Score.kill(a,hero) Score.kill(a,boss) Score.death(a) Score.objective(a) Score.earn(a,50,25) Score.earn(a,-500,0)
for _=1,70 do Score.kill(b,ant) end Score.kill(c,ant) Score.kill(hub,ant)
Score.battle(true)
local r=sent[a]
assert(r.score==630 and r.coin==50 and r.prestige==25 and r.won,"a's score and pay, spending left out")
assert(#r.rows==2 and r.rows[1].id==2 and r.rows[2].ck==3 and r.rows[2].hk==2 and r.rows[2].d==1,"best first, only those in this match")
assert(not sent[c] and not sent[hub],"nobody else sees it")
Score.reset() table.clear(sent) Score.battle(false)
assert(sent[a].score==0 and not sent[a].won,"a new match starts from nothing")
Score.finish(function(p) return if p==c then false elseif p==a then true else nil end)
assert(sent[c].rows[1].id==1 and sent[c].rows[2].score==10 and not sent[c].won and sent[a].won,"winners first; Revelation's count outlives the others' reset")
local sum=1 for _,t in Score.TIMES do sum+=t end assert(sum==Score.SHOW,"the next match waits for the whole screen")
a.Parent=nil gone(a) Score.kill(a,ant)
`,'score',true)()

// Creeps' kills are their owner's (Bugs.credit): one by one, and in fights between blocks kept as numbers (Blocks.luau).
await state.loadstring(`
local plr=newproxy() local typeof=function(v) return if v==plr then "Instance" else type(v) end
local n=0 local Score={kill=function(p) assert(p==plr) n+=1 end}
local Bugs={} local fell=0 local Mounds={fallen=function(_,k) fell+=k end}
${cut(read('src/server/Bugs.luau'),'function Bugs.credit','-- Knockback: the bug')}
${cut(read('src/server/Blocks.luau'),'local function frontLoss','-- Per-bug damage a second')}
${cut(read('src/server/Blocks.luau'),'-- Keep the last n living','local function endFight')}
local army,general={king=plr},{Name="General"}
Bugs.credit(army,{hp=0},5) Bugs.credit(plr,{hp=-2},5) assert(n==2,"his guard's and his army's")
Bugs.credit(army,{hp=1},5) Bugs.credit(army,{hp=-5},5) Bugs.credit(general,{hp=0},5) Bugs.credit(nil,{hp=0},5) assert(n==2,"alive, dead already, the General's, nobody's")
local s={damage=3} assert(Bugs.owned(s,general)==s and Bugs.owned(s,army).master==plr and s.master==nil,"a shot carries its player, on a copy")
local function block(count,with) local k={members={},dirty=false} for i=1,count do k.members[i]={hp=10,owner=with} end return k end
local mine,theirs=block(5,army),block(10) n=0
deal(theirs,35,ownerOf(mine)) assert(n==3 and theirs.members[4].hp==5,"block math")
deal(mine,20,ownerOf(theirs)) assert(n==3,"their kills aren't his")
theirs.dirty=true cutTo(theirs,2,ownerOf(mine)) assert(n==8,"a fight solved at once: "..n)
theirs=block(10) cutTo(theirs,4,ownerOf(mine)) assert(n==14,"and one never touched before: "..n) assert(fell==3+2+5+6,"every one of the numbers leaves a body: "..fell) assert(ownerOf({members={}})==nil)
`,'credit',true)()

const council=read('tools/test-council.mjs'),film=read('tools/film-hero.mjs')
const stand=cut(film,'local V={} local function vec','local K={} Color3=')
const base=cut(council,'local Color3={} Color3.__index','local Config={WarRoom')+cut(council,'local function signal()','\n`')
const gui=cut(council,'local UDim2={new=','local services=')
const dump=cut(council,'local function col(c)','do -- what a hero sees')
const out=await state.loadstring(`
local typeof=function(v) return type(v) end
local Vector3,CFrame,Vector2
${stand}
${base}
${gui}
local now=0 local os={clock=function() return now end}
local threads={}
local task={} function task.wait(t) table.insert(threads,{co=coroutine.running(),at=now+(t or 0)}) coroutine.yield() end
function task.spawn(f,...) local ok,e=coroutine.resume(coroutine.create(f),...) if not ok then error(e) end end
function task.delay(t,f) task.spawn(function() task.wait(t) f() end) end
local step
local function pass(s) local to=now+s while now<to-1e-6 do now+=.05 local due=threads threads={} for _,t in due do if t.at<=now+1e-6 then local ok,e=coroutine.resume(t.co) if not ok then error(e) end else table.insert(threads,t) end end step() end end
local attrs,changed={Mode="Onslaught",Bxp=700},{}
local pg=Instance.new("PlayerGui") local off=0
local player={UserId=7,Character={FindFirstChildOfClass=function() return "hum" end,GetPivot=function() return {Position=Vector3.new(5,6000,5)} end}}
function player:GetAttribute(k) return attrs[k] end
function player:SetAttribute(k,v) attrs[k]=v if changed[k] then changed[k]:Fire() end end
function player:GetAttributeChangedSignal(k) changed[k]=changed[k] or signal() return changed[k] end
local module={WaitForChild=function() return "PlayerModule" end}
function player:WaitForChild(n) return if n=="PlayerGui" then pg else module end
local handler local remote={OnClientEvent={Connect=function(_,f) handler=f end,Fire=function(_,r) task.spawn(handler,r) end}}
local cam={CameraType="Custom",CFrame=CFrame.new(0,0,0)}
local map={FindFirstChild=function() return {Position=Vector3.new(0,0,0),Size=Vector3.new(4000,1,1000)} end,GetAttribute=function() return nil end}
local workspace={CurrentCamera=cam,FindFirstChild=function() return map end}
local place="the Rustspires"
local services={GuiService={ReducedMotionEnabled=false},Players={LocalPlayer=player},RunService={BindToRenderStep=function(_,_,_,f) step=f end},UserInputService={},
 TweenService={Create=function(_,i,_,goal) return {Play=function() for k,v in goal do if k~="GroupTransparency" or v==0 then i[k]=v end end end} end},
 ReplicatedStorage={Shared={Progression="Progression",Surfaces="Surfaces"},GetAttribute=function() return place end,WaitForChild=function() return remote end}}
local game={GetService=function(_,s) return services[s] end}
local script={Parent={MapPan="MapPan",Ui="Ui",MenuArt="MenuArt"}}
Enum.RenderPriority={Camera={Value=200}}
local mods={PlayerModule={GetControls=function() return {Enable=function() off-=1 end,Disable=function() off+=1 end} end},Surfaces={ground=function() return 0 end},
 MenuArt=setmetatable({},{__index=function(_,k) return k end}),Progression={rankOf=function() return 5 end,title=function() return nil,nil,nil,"Recruit V" end}}
local function require(m) return assert(mods[m],m) end
mods.MapPan=(function()
${read('src/client/MapPan.luau')}
end)()
mods.Ui=(function()
${read('src/client/Ui.luau')}
end)()
;(function()
${read('src/client/MatchEnd.client.luau')}
end)()
${dump}
local rows={} for i=1,14 do rows[i]={id=if i==3 then 7 else i,name="Player number "..i,won=i<9,ck=900-i*50,hk=15-i,d=i,score=12000-i*700} end
local result={won=true,rows=rows,times={5,6,9},score=9900,coin=1500,prestige=164,lines={{"Creep kills",750,7500},{"Hero kills",12,3000},{"Objectives",2,200}}}
local pages={}
local function snap() local g=pg.kids[#pg.kids] g.Size={1,0,1,0} g.BackgroundTransparency=1 table.insert(pages,dump(g)) end
remote.OnClientEvent:Fire(result) assert(attrs.MatchOver and not attrs.Strategic,"the others shut first") pass(.2)
assert(attrs.Strategic and off==1 and cam.CameraType=="Scriptable") local first=cam.CFrame.Position pass(2) assert((cam.CFrame.Position-first).Magnitude>50,"it pans") assert(cam.CFrame.Position.Y>50,"above the ground") snap()
local g=pg.kids[1] pass(4) for _,k in table.clone(g.kids) do if k.ClassName=="CanvasGroup" and k~=g.kids[#g.kids] then k.Visible=false end end snap()
pass(6) for _,k in g.kids do if k.ClassName=="CanvasGroup" and k~=g.kids[#g.kids] then k.Visible=false end end snap()
pass(9) assert(#pg.kids==0 and not attrs.MatchOver and not attrs.Strategic and off==0 and cam.CameraType=="Custom" and cam.CameraSubject=="hum","all given back")
result.won=false remote.OnClientEvent:Fire(result) pass(7) player:SetAttribute("Mode",nil) assert(#pg.kids==0 and off==0 and cam.CameraType=="Scriptable","left in the middle: the menu has the camera") pass(20) assert(#pg.kids==0,"and it stays away")
assert(pages[1]:find("V I C T O R Y") and pages[1]:find("RUSTSPIRES") and pages[2]:find("+1500",1,true) and pages[2]:find("9900") and pages[3]:find("LEADERBOARD") and pages[3]:find("Player number 14"))
return table.concat(pages,"\\n")`,'screen',true)()
if(process.argv[2]){
 const art=cut(council,'<body style="margin:0','</script>`))').replace('background:#000','background:#567').replaceAll("${art}",new URL('../assets/ui/upload-menu/',import.meta.url).href)
 out[0].split('\n').forEach((p,i)=>fs.writeFileSync(`${process.argv[2]}/match-end-${i+1}.html`,art.replace('${p}',()=>p)+'</script>'))
}
console.log('Passed: kills, deaths and pay are counted for the right match, and the end screen pans, pages through and gives everything back')
