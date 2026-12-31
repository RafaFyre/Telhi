// Checks Revelation's war council: the cards, the discards, the vote and who is general (Shared/Council.luau), a whole match on a stand-in
// server (server/Revelation.luau), and the council screen (client/WarRoom.luau) on a stand-in for Roblox's GUI.
// npm install --no-save luau-web@1.5.1 && node tools/test-council.mjs [folder]   (writes the screen there as pages to look at)
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../'+f,import.meta.url),'utf8').replaceAll('\r','')
const state=await LuauState.createAsync()
for(const f of ['Revelation','Menu','ShiftLock','Settings','MapCamera'].map(n=>`src/client/${n}.client.luau`).concat('src/server/Session.luau','src/server/MegaMap.luau','src/client/WarbandView.luau','src/client/RoomCreeps.luau')) state.loadstring(read(f),f,true) // they compile
const film=read('tools/film-hero.mjs'),stand=film.slice(film.indexOf('local V={} local function vec'),film.indexOf('local K={} Color3='))
const base=`
local typeof=function(v) return type(v) end
local Vector3,CFrame,Vector2
${stand}
local Color3={} Color3.__index=Color3
function Color3.new(r,g,b) return setmetatable({r=r or 0,g=g or 0,b=b or 0},Color3) end
function Color3.fromRGB(r,g,b) return Color3.new(r/255,g/255,b/255) end
function Color3:Lerp(o,k) return Color3.new(self.r+(o.r-self.r)*k,self.g+(o.g-self.g)*k,self.b+(o.b-self.b)*k) end
Color3.__eq=function(a,b) return a.r==b.r and a.g==b.g and a.b==b.b end
local Enum=setmetatable({},{__index=function(_,k) return setmetatable({},{__index=function(_,v) return v end}) end})
local Config={WarRoom="lowered",Flags={ally=Color3.fromRGB(40,90,220),enemy=Color3.fromRGB(190,30,30)}}
local Council=(function()
${read('src/shared/Council.luau')}
end)()
local function signal() local s={list={}} function s:Connect(f) table.insert(s.list,f) return {Disconnect=function() end} end function s:Fire(...) for _,f in s.list do f(...) end end return s end
`
await state.loadstring(base+`
local n=0 local function rnd() n=(n*7+3)%101 return n/101 end
assert(#Council.CARDS==12)
for _,c in Council.CARDS do assert(Council.reserve(c)>=0 and Council.reserve(c)<=400,c.name) for _,k in c.split do assert(k<=700) end end
local c=Council.new()
assert(not Council.vote(c,"a",1),"a vote before the discards")
for _,bad in {0,13,1.5,"1",0/0} do assert(not Council.discard(c,bad),"a bad card") end
for i=1,6 do assert(Council.discard(c,i)) assert(not Council.discard(c,i),"twice") end
assert(not Council.discard(c,7),"a seventh discard") assert(Council.voting(c))
assert(not Council.vote(c,"a",3),"a vote for a discarded card") assert(Council.vote(c,"a",7) and Council.vote(c,"b",8) and Council.vote(c,"a",9))
assert(Council.tally(c)[7]==0 and Council.tally(c)[9]==1)
assert(Council.decide(c,"b",rnd)==8 and Council.decide(c,"a",rnd)==9,"the general breaks a tie")
Council.vote(c,"c",9) assert(Council.decide(c,"b",rnd)==9,"most votes wins")
for _=1,50 do local d=Council.new() local i=Council.decide(d,nil,rnd) assert(d.left==6 and not d.out[i],"an idle side") end
local xp={a=900,b=500,c=100} local function of(p) return xp[p] end
assert(Council.general({"c","a","b"},of,{})=="a" and Council.general({"c","a","b"},of,{a=true})=="b" and Council.general({"a"},of,{a=true})=="a" and Council.general({},of,{})==nil)
assert(Council.clock(120)=="2:00" and Council.clock(.2)=="0:01" and Council.clock(-3)=="0:00")
-- the creeps' ways: through the doors and never the walls, on the walkway, clear of a raised room's stairs, without a jump, facing the way
-- they go, out of sight at both ends, and never through another squad of their lane
for shape,R in Council.ROOMS do
 local lx,lz=R.x/2-R.ring,R.z/2-R.ring
 for lane=1,#R.lanes do local ways={}
  for from=1,4 do for sides=2,3 do for a=1,R.doors do for b=1,R.doors do
   local w=Council.way(R,lane,from,sides,a,b) table.insert(ways,w) assert(w.length<w.lap+15,shape.." way longer than its lap")
   local x0,z0
   for s=0,math.min(w.length,w.lap)-.5,.5 do local x,z,yaw=Council.on(w,w.begin+s) local ax,az=math.abs(x),math.abs(z)
    local inX,inZ=ax<R.x/2,az<R.z/2
    if inX and inZ then assert(math.max(ax-lx,az-lz)>=5,shape..": a creep off the walkway")
     if R.deck>R.walk and ax<lx+8 then assert(z<6 or z>38 or az>lz,"a creep in the stairs") end end
    for _,g in {{az-R.z/2,ax-(R.x-R.ring)/2,ax,R.x/2,inX},{ax-R.x/2,az-(R.z-R.ring)/2,az,R.z/2,inZ}} do
     if g[1]>-3 and g[1]<2 and g[5] then assert(math.abs(g[2])<=R.door/2-3,shape..": a creep in the wall") end
     if g[5] and g[1]<=-3 then assert(g[1]<=-6 or math.abs(g[2])<=R.door/2-3,shape..": a creep on the wall") end end
    if x0 then local d=math.sqrt((x-x0)^2+(z-z0)^2) assert(math.abs(d-.5)<.01,"a jump at "..s) assert((-math.sin(yaw)*(x-x0)-math.cos(yaw)*(z-z0))/d>.99,"running sideways at "..s) end
    x0,z0=x,z end
   for _,s in {0,math.min(w.length,w.lap)-.01} do local x,z=Council.on(w,w.begin+s) assert(math.abs(x)>R.x/2+2 and math.abs(z)<R.z/2-R.ring/2-R.door/2-0 or math.abs(z)>R.z/2+2 and math.abs(x)<R.x/2-R.ring/2-R.door/2+R.door-10,shape..": seen vanishing") end
  end end end end
  for i=1,#ways,3 do for j=1,#ways,3 do local gap=ways[i].lap/math.ceil(12/#R.lanes) for s=0,ways[i].lap,2 do
   local x,z=Council.on(ways[i],s) local u,v=Council.on(ways[j],s+gap) assert((x-u)^2+(z-v)^2>30*30 or math.max(math.abs(x)-R.x/2,math.abs(z)-R.z/2,math.abs(u)-R.x/2,math.abs(v)-R.z/2)>0,shape..": two squads in one place") end end end
 end
 -- room for Kaido (10 studs across) between the platform and the officers at the table, and for everyone round it
 for _,o in Council.OFFICERS do assert(-lz+20+12<o[3]-2,"an officer in Kaido's way")
  assert(math.abs(o[2])>Council.TABLE.x/2+1 or math.abs(o[3]-Council.TABLE.z)>Council.TABLE.y/2+1,"an officer in the table") end
end

-- A match: the clock is ours, and every wait hands control back.
local now=0 local threads={}
local task={} function task.wait(t) return coroutine.yield(t or 0) end
local function go(co,...) local ok,t=coroutine.resume(co,...) if not ok then error(t) end if coroutine.status(co)~="dead" then table.insert(threads,{co=co,at=now+t}) end end
function task.spawn(f,...) go(coroutine.create(f),...) end
local function pass(seconds) local to=now+seconds while now<to do now+=.25 local due=threads threads={} for _,t in due do if t.at<=now then go(t.co) else table.insert(threads,t) end end end end
local told={} local removing=signal()
local ids=0 local function player(name,bxp) ids+=1 local p={UserId=ids,Name=name,DisplayName=name,Parent=true,a={Bxp=bxp}} function p:GetAttribute(k) return self.a[k] end function p:SetAttribute(k,v) self.a[k]=v end return p end
local remote={OnServerEvent=signal()} function remote:FireClient(p,s) told[p]=s end
local commands,shapes={},{}
local Instance={new=function(class) local i={Triggered=signal()} function i:Destroy() i.gone=true end function i:SetAttribute(k,v) i[k]=v if k=="Shape" then table.insert(shapes,i) end end if class=="TextChatCommand" then table.insert(commands,i) end return i end}
local workspace={GetServerTimeNow=function() return now end}
local all={}
local services={Players={PlayerRemoving=removing,GetPlayerByUserId=function(_,id) return all[id] end},ReplicatedStorage={Shared={Config="Config",Council="Council",Orders="Orders",Points="Points",MegaLayout="MegaLayout",Progression="Progression"}},TextChatService={}}
local game={GetService=function(_,s) return services[s] end}
local bodies={}
local live={1,1,1} local mega={Y=6000,SEED=7,opened=0,closed=0,allowed=function() return true end,live=function() return live end,hold=function() end}
mega.open=function() mega.opened+=1 end mega.close=function() mega.closed+=1 end mega.spawnCFrame=function(side,front,aboard) return side..front..tostring(aboard) end
local events,marches,earned={},{},{} mega.event=function(e) table.insert(events,e) end mega.recall=function() marches.now=nil end mega.canTake=function() return true end mega.take=function(f) live[f]+=1 end mega.march=function(x,y) marches.now={x,y} end mega.aboard=function() return false end
local orderRemote={OnServerEvent=signal()} local word={} function orderRemote:FireClient(p,s) word[p]=s end
local Progress={earn=function(p,coin,xp) earned[p]=(earned[p] or 0)+coin assert(xp>=0) end}
local finished={} local Score={SHOW=21,objective=function(p) finished.objective=p end,forget=function() end,finish=function(f) finished.of=f end}
local MegaLayout=(function()
${read('src/shared/MegaLayout.luau')}
end)()
local Orders=(function() local script={Parent={MegaLayout=MegaLayout}} local function require(m) return m end local typeof=function(v) return if type(v)=="table" and v.X and v.Magnitude then "Vector3" else type(v) end
${read('src/shared/Orders.luau')}
end)()
local Points=(function()
${read('src/shared/Points.luau')}
end)()
local cap={open=0,shut=0} local Capture={open=function() cap.open+=1 end,close=function() cap.shut+=1 end,clear=function(f) cap.cleared=f end,step=function(dt,heroes,orders) cap.heroes=heroes local f,t=cap.fallen or {},cap.taken or {} cap.fallen,cap.taken=nil,nil return f,t end}
local none=function() end
local mods={Rivals={front=function(f) return f end,stand=none,step=none,clear=none},Capture=Capture,Points=Points,MegaLayout=MegaLayout,Progression={COIN_WIN={Clash=1500},COIN_LOSS=.5,BXP_WIN=100},Orders=Orders,Progress=Progress,Score=Score,Config=Config,Council=Council,MegaMap=mega,HeroBody={ROOT_Y=3,spawn=function(p) bodies[p]="room" end},Remote=function(n) return if n=="WingOrder" then orderRemote else remote end,Armory={hero=function() return {} end}}
local script={Parent=setmetatable({},{__index=function(_,k) return k end})} local function require(m) return mods[m] end
local typeof=function(v) return if type(v)=="table" and v.X and v.Magnitude then "Vector3" else type(v) end
local R=(function()
${read('src/server/Revelation.luau')}
end)()
R.spawn=function(p) bodies[p]=R.spawnCFrame(p) end
R.endMode=function(p) p:SetAttribute("Mode",nil) p:SetAttribute("Revelation",nil) R.left(p) end
local a,b,c,d=player("Ana",50),player("Bo",900),player("Cy",400),player("Di",10) all={a,b,c,d}
R.join(a) assert(mega.opened==1 and told[a].phase=="council" and told[a].isGeneral and bodies[a]=="room" and a:GetAttribute("InHub") and a:GetAttribute("Mode")==nil)
R.join(b) R.join(c) R.join(d)
assert(told[a].side=="attack" and told[b].side=="defend" and told[c].side=="attack" and told[d].side=="defend","sides fill evenly")
assert(told[a].front==1 and told[c].front==2,"spread over the fronts")
assert(told[b].isGeneral and told[c].general=="Ana","the first in leads")
local function say(p,...) remote.OnServerEvent:Fire(p,...) end
say(c,"discard",1) assert(not told[c].out[1],"only the general discards")
for i=1,6 do say(a,"discard",i) end assert(told[c].voting and not told[b].voting,"each side has its own council")
say(a,"vote",8) say(c,"vote",9) say(c,"role","captain") say(a,"front",3) say(c,"role","king") say(c,"front",9)
assert(told[a].votes[9]==1 and told[c].role=="captain" and told[a].roles.captain==1 and told[a].fronts[3]==1 and told[a].fronts[2]==0)
assert(told[b].theirs==nil,"a card shown early")
pass(35) assert(told[b].voting,"an idle general's discards are done for them") assert(told[a].phase=="council")
pass(90) assert(told[a].phase=="assault" and told[a].chosen==8 and told[b].theirs==8 and told[a].theirs==told[b].chosen)
assert(bodies[a]=="attack3false" and bodies[c]=="attack2true" and a:GetAttribute("Mode")=="Revelation" and a:GetAttribute("InHub")==nil)
say(a,"vote",9) assert(told[a].chosen==8,"voting is over")
assert(marches.now and marches.now[1]==Council.CARDS[8].split and marches.now[2]==Council.CARDS[told[b].chosen].split,"the armies set off by the cards")
-- wing generals: first come first served, and two swaps for the Supreme General
local function give(p,...) orderRemote.OnServerEvent:Fire(p,...) return word[p] end local V=Vector3.new
say(a,"wing",1) assert(told[a].wing==nil and a:GetAttribute("Commands")==0,"the Supreme General takes no wing") say(c,"wing",7) assert(told[c].wing==nil)
say(c,"wing",1) assert(told[a].wings[1]=="Cy" and told[c].wing==1 and c:GetAttribute("Commands")==1 and told[b].wings[1]=="","a seat taken") local e=player("Ed",5) all[5]=e R.join(e) R.join(player("Flo",1))
assert(told[e].side=="attack") say(e,"wing",1) assert(told[e].wing==nil,"the seat was taken") say(e,"wing",2) say(e,"wing",3) assert(told[e].wing==3 and told[e].wings[2]=="","one seat each")
say(c,"replace",{front=3,id=1}) say(a,"replace",{front=2,id=5}) say(a,"replace",{front=1,id=2}) say(a,"replace",{front=1,id="x"}) say(a,"replace",7) assert(told[a].swaps==2 and told[c].wing==1)
say(a,"replace",{front=1,id=5}) assert(told[a].wings[1]=="Ed" and told[a].wings[3]=="" and told[c].wing==nil and told[a].swaps==1)
say(a,"replace",{front=1,id=3}) say(a,"replace",{front=1,id=5}) assert(told[a].wings[1]=="Cy" and told[a].swaps==0,"two swaps, no more")
-- orders
local spot=V(-20000,0,19000) assert(give(e,{id="hold",at=spot}):find("Only") and #events==0)
assert(give(c,{id="hold",at=V(0,0,19000)}):find("outside") and give(c,7) and give(c,{id="hold"}) and give(c,{at=spot,id=9}) and #events==0,"bad orders")
assert(give(c,{id="hold",at=spot}):find("is out") and events[1].front==1 and events[1].order=="hold" and events[1].share>0) assert(give(c,{id="hold",at=spot}):find("every 6") and #events==1,"too soon")
local function stand(p,at) p.Character={GetPivot=function() return {Position=at} end,FindFirstChildOfClass=function() return {Health=100} end} end
stand(c,spot) stand(e,spot+V(200,0,0)) stand(b,spot) stand(a,spot+V(3000,0,0)) pass(21) assert(earned[e]==Orders.COIN and not earned[c] and not earned[b] and not earned[a],"only followers of their own side are paid, not who gave it")
pass(150) assert(earned[e]==Orders.COIN*Orders.CAP,"paid at most so often") pass(12) assert(events[2].kind=="end" and events[2].id==events[1].id,"an order ends")
assert(give(a,{id="form",at=V(0,0,19000),to=V(0,0,16000),wait=30}):find("is out") and events[3].front==2,"the Supreme General orders any wing") pass(31) assert(events[4].kind=="go" and events[4].z==16000 and events[4].fromZ==19000)
for i=1,5 do assert(give(c,{id="bomb",at=spot}):find("is out"),"bomb") pass(6.5) end assert(#events>=10)
R.left(e) c.Character=nil
R.endMode(a) assert(told[c].isGeneral,"another general when one leaves")
commands[1].Triggered:Fire({UserId=3},"/council") pass(1) assert(told[c].phase=="council" and told[c].assault==2 and bodies[c]=="room" and c:GetAttribute("Mode")==nil and told[c].chosen==nil,"the next council")
commands[2].Triggered:Fire({UserId=4},"/general di") assert(told[d].isGeneral and not told[b].isGeneral)
commands[3].Triggered:Fire({UserId=4},"/room") assert(#shapes==4 and shapes[1].gone and shapes[2].gone and shapes[3].Shape=="raised" and shapes[4].Shape=="raised" and not shapes[4].gone,"the other shape of room")
R.join(a) assert(told[a].phase=="council" and told[c].isGeneral,"back in, no longer general")
pass(5*730+20) assert(told[c].winner=="defend","the capital stands") assert(mega.closed==1 and a:GetAttribute("Revelation")==nil and d:GetAttribute("Revelation")==nil,"over after five assaults")
R.join(c) R.join(a) assert(mega.opened==2) R.left(c) R.left(a) assert(mega.closed==2,"closed when all have left") pass(5)
-- ready up: both sides, all of them, and the assault starts without the clock
R.join(a) R.join(b) say(a,"ready",true) pass(1) assert(told[a].phase=="council" and told[a].isReady and not told[b].isReady and told[b].ready==1 and told[b].players==2,"one of two is ready")
say(a,"ready",false) say(b,"ready",true) pass(1) assert(told[a].phase=="council" and told[a].ready==1 and not told[a].isReady,"not ready after all")
say(a,"ready",true) pass(1) assert(told[a].phase=="assault" and told[b].phase=="assault" and told[a].chosen,"all ready, and off")
commands[1].Triggered:Fire({UserId=1},"/council") pass(1) assert(told[a].phase=="council" and told[a].assault==2 and told[a].ready==0,"ready again for each council")
say(a,"ready",true) R.left(b) pass(1) assert(told[a].phase=="assault","the one they waited for left") R.left(a) assert(mega.closed==3) pass(5)
-- sectors that fall, and a win
earned={} R.join(a) R.join(b) pass(125) assert(told[a].phase=="assault" and cap.open>=6) stand(a,spot) stand(b,spot) pass(2) assert(#cap.heroes==2,"heroes at the points: "..#cap.heroes)
cap.taken={{front=1,name="B",side="attack",by={a}}} pass(1.5) assert(earned[a]==Points.COIN and word[b]:find("attackers have B"),"a point taken pays")
orderRemote.OnServerEvent:Fire(a,{id="hold",at=spot}) local n=#events cap.fallen={1} pass(1.5) assert(live[1]==2 and cap.cleared==1 and told[b].live[1]==2 and #events==n+1 and events[#events].kind=="end","a sector falls, and its orders with it")
for s=2,5 do for f=1,3 do if live[f]<5 then cap.fallen={f} pass(1.5) end end end pass(2) assert(told[a].phase=="over" and told[a].winner=="attack" and earned[a]>=1500 and earned[b]==750,"the attackers win")
assert(finished.of(a)==true and finished.of(b)==false and finished.of(c)==nil and finished.objective==a,"the end screen: who won, who lost, who was not there")
pass(23) assert(mega.closed==4 and a:GetAttribute("Revelation")==nil,"home after a win: "..mega.closed.." "..tostring(a:GetAttribute("Revelation")))
`,'council',true)()

// The screen, in each state it has.
const pages=state.loadstring(base+`
local hudPage
local UDim2={new=function(a,b,c,d) return {a or 0,b or 0,c or 0,d or 0} end} UDim2.fromScale=function(x,y) return {x,0,y,0} end UDim2.fromOffset=function(x,y) return {0,x,0,y} end
local UDim={new=function(a,b) return {a,b} end} local Rect={new=function(a,b,c,d) return {a,b,c,d} end} local TweenInfo={new=function() end}
local Instance={} local events={MouseEnter=1,SelectionGained=1,Activated=1}
function Instance.new(class)
 local self={} local p={ClassName=class,Name=class,Visible=true,Enabled=true,AbsoluteSize={X=300,Y=70},Position={0,0,0,0},Size={0,0,0,0},BackgroundTransparency=0,BackgroundColor3=Color3.new(1,1,1),kids={}} local sig={}
 local m={Destroy=function() local k=p.Parent and p.Parent.kids if k then table.remove(k,table.find(k,self)) end end,GetPropertyChangedSignal=function(_,k) sig[k]=sig[k] or signal() return sig[k] end,
  FindFirstChild=function(_,n) for _,k in p.kids do if k.Name==n then return k end end end}
 return setmetatable(self,{__index=function(_,k) if m[k] then return m[k] end if events[k] then sig[k]=sig[k] or signal() return sig[k] end return p[k] end,
  __newindex=function(_,k,v) if k=="Parent" then table.insert(v.kids,self) end p[k]=v if sig[k] then sig[k]:Fire() end end})
end
local services={TweenService={Create=function() return {Play=function() end} end},ReplicatedStorage={Shared={Config="Config",Council="Council",MegaLayout="MegaLayout"}}}
local game={GetService=function(_,s) return services[s] end}
local script={Parent={MenuArt="MenuArt",Ui="Ui"}}
local mods={Config=Config,Council=Council,MenuArt=setmetatable({},{__index=function(_,k) return k end})} local function require(m) return mods[m] end
mods.MegaLayout=(function()
${read('src/shared/MegaLayout.luau')}
end)()
mods.Ui=(function()
${read('src/client/Ui.luau')}
end)()
mods.Points=(function()
${read('src/shared/Points.luau')}
end)()
services.ReplicatedStorage.Shared.Points="Points"
-- two of the live points are the attackers', a third of the last is
local function point(front,i,owner,take,at) local a={Front=front,Index=i,Owner=owner,Take=take,Open=true,At=at,attack=30,defend=15} local c c={Name=front..mods.Points.NAMES[i],GetAttribute=function(_,k) return a[k] end} return c end
local held={} local folder={GetChildren=function() return held end,FindFirstChild=function(_,n) for _,k in held do if k.Name==n then return k end end end}
local workspace={FindFirstChild=function(_,n) return if n=="MegaMap" then {FindFirstChild=function(_,k) return if k=="Points" then folder else nil end} else nil end,kids={}}
local W=(function()
${read('src/client/WarRoom.luau')}
end)()
local function col(c) return string.format("[%d,%d,%d]",c.r*255,c.g*255,c.b*255) end
local function dump(i)
 local kids,more={},""
 for _,k in i.kids do
  if k.ClassName=="UIStroke" then if k.Name~="Rim" and k.Enabled and k.ApplyStrokeMode=="Border" or k.Name=="Rim" and k.Enabled then more..=string.format(',"rim":[%s,%.1f]',col(k.Color),k.Thickness) end
  elseif k.ClassName=="UICorner" then more..=',"round":1' elseif k.ClassName=="UIAspectRatioConstraint" then more..=string.format(',"ar":%.4f',k.AspectRatio)
  elseif k.Visible then table.insert(kids,dump(k)) end end
 if i.Image and i.Image~="" then more..=string.format(',"i":"%s","tile":%s,"slice":[%s],"tint":%s',i.Image,tostring(i.TileSize~=nil),i.SliceCenter and i.SliceCenter[1]..","..i.SliceScale or "",col(i.ImageColor3 or Color3.new(1,1,1))) end
 if i.Text and i.Text~="" then more..=string.format(',"t":"%s","tc":%s,"mid":%s,"bold":%s',i.Text,col(i.TextColor3),tostring(i.TextXAlignment=="Center"),tostring(i.Font~="BuilderSansBold")) end
 local a,b,n=i.Position,i.Size,i.AnchorPoint or {X=0}
 return string.format('{"p":[%.4f,%.1f,%.4f,%.1f],"s":[%.4f,%.1f,%.4f,%.1f],"ax":%.1f,"b":%s,"o":%.2f%s,"c":[%s]}',a[1],a[2],a[3],a[4],b[1],b[2],b[3],b[4],n.X or 0,col(i.BackgroundColor3),1-i.BackgroundTransparency,more,table.concat(kids,","))
end
do -- what a hero sees at a capture point: the fourth page
 local pts=mods.MegaLayout.points(mods.MegaLayout.new(7),2,1)
 for i,p in pts do held[i]=point(2,i,if i<3 then "attack" else "defend",if i==3 then .35 else 0,p+Vector3.new(0,6000,0)) held[i].Parent=folder end
 hudPage=function(state,shape)
  local pg=Instance.new("PlayerGui")
  local game={GetService=function(_,s) return if s=="Players" then {LocalPlayer={WaitForChild=function() return pg end,Character={PrimaryPart={Position=pts[3]+Vector3.new(9,6003,0)}}}} else {Shared={Config="Config",MegaLayout="MegaLayout",Orders="Orders",Points="Points",Wind="Wind"}} end}
  local V=(function() local mods=table.clone(mods) mods.Orders={frontAt=function() return 2 end} mods.Wind={fly=function() end} local function require(m) return mods[m] end
${read('src/client/PointsView.luau')}
  end)()
  V.step(state) local g=pg.kids[1] g.Size={1,0,1,0} g.BackgroundColor3=Color3.new(.42,.44,.46) return dump(g) end
end
local sent={}
local none={} for i=1,12 do none[i]=0 end
local function base(t) local s={phase="council",assault=1,ends=0,side="attack",seed=7,live={1,1,1},general="Ana",isGeneral=true,out={},voting=false,votes=none,roles={ground=21,captain=3,fighter=4,boarder=2,defender=1,lander=1},role="ground",fronts={8,7,6},front=2,wings={"Bo","","Cy"},swaps=2,ready=3,players=8,isReady=false,mates={{id=2,name="Bo"},{id=3,name="Cy"},{id=4,name="Di"}}} for i=1,12 do s.out[i]=false end for k,v in t do s[k]=v end return s end
local six={true,false,true,true,false,false,true,false,true,false,false,true}
local states={base{out={true,false,true,false,false,false,true,false,false,false,false,false}},
 base{isGeneral=false,wing=1,wings={"Ana Banana","","Cy"},out=six,voting=true,vote=6,votes={0,4,0,0,3,11,0,6,0,1,2,0},role="captain"},
 base{phase="assault",assault=3,live={2,3,2},chosen=6,theirs=11,side="defend",isGeneral=false}}
local pages={}
local playing=hudPage({phase="assault",side="attack",live={1,1,1},front=2})
assert(playing:find("Taking C: 35%%"),"what a hero reads at a point")
for n,s in states do
 local gui=Instance.new("ScreenGui") local function no() end
 local update,clock=W.screen(gui,base{},function(a,v) table.insert(sent,a..(if type(v)=="table" then "" else tostring(v))) end,{hero=no,warband=no,ready=function() table.insert(sent,"ready") end,walk=no,leave=no})
 update(base{}) update(s) clock.Text=n==3 and "9:41" or "1:32"
 table.insert(pages,dump(gui.kids[1]))
 local function press(i) if i.ClassName=="ImageButton" or i.ClassName=="TextButton" then i.Activated:Fire() end for _,k in table.clone(i.kids) do press(k) end end press(gui.kids[1]) press(gui.kids[1])
end
local got={} for _,s in sent do got[s]=true end
for _,s in {"discard2","vote6","rolelander","front3","wing2","replace","ready"} do assert(got[s],"no button sends "..s) end assert(not got.vote1,"a discarded card can be voted for")
table.insert(pages,playing) return table.concat(pages,"\\n")`,'screen',true)
const [out]=await pages()
const list=out.split('\n').map(p=>JSON.parse(p))
const inside=(n,why)=>{for(const k of n.c){const w=k.s[0]*(k.ar?0:1),x=k.p[0]-k.ax*w;if(x<-.011||k.p[2]<-.011||x+w>1.011||(!k.ar&&k.p[2]+k.s[2]>1.011)) throw Error(why+' sticks out: '+JSON.stringify({...k,c:0}));if(!k.rim||k.rim[1]!==2) inside(k,why)}}
// the hiveliners may hang over the map's edge
list.forEach((p,i)=>{for(const k of p.c) if(k.s[0]>.4&&k.c.some(q=>q.ar)) k.c.find(q=>q.ar).c=k.c.find(q=>q.ar).c.filter(q=>!(q.rim&&q.rim[1]===2)); inside(p,'state '+(i+1))})
if(process.argv[2]){
 const full=out.split('\n'),art=new URL('../assets/ui/upload-menu/',import.meta.url).href
 full.forEach((p,i)=>fs.writeFileSync(`${process.argv[2]}/council-${i+1}.html`,`<body style="margin:0;background:#000;overflow:hidden"><script>
const rgb=(c,o=1)=>'rgba('+c+','+o+')'
function draw(n,parent){const e=document.createElement('div'),s=e.style;parent.append(e);s.position='absolute';s.boxSizing='border-box'
const W=parent.clientWidth,H=parent.clientHeight;let w=W*n.s[0]+n.s[1],h=H*n.s[2]+n.s[3];if(n.ar){if(w/h>n.ar)w=h*n.ar;else h=w/n.ar}
s.width=w+'px';s.height=h+'px';s.left=W*n.p[0]+n.p[1]-n.ax*w+'px';s.top=H*n.p[2]+n.p[3]+'px'
if(n.o>0)s.background=rgb(n.b,n.o);if(n.round)s.borderRadius='50%';if(n.rim)s.outline=n.rim[1]+'px solid '+rgb(n.rim[0])
if(n.i){const u='url(${art}'+n.i+'.png)';s.outline=n.rim?s.outline:'none';const g=document.createElement('div');e.append(g);g.style.cssText='position:absolute;inset:0;box-sizing:border-box';
if(n.tile){g.style.backgroundImage=u;g.style.backgroundSize='auto 100%'}else if(n.slice.length){g.style.border=n.slice[0]*n.slice[1]+'px solid transparent';g.style.borderImage=u+' '+n.slice[0]+' fill stretch'}
if(Math.min(...n.tint)<250){const m=document.createElement('div');m.style.cssText='position:absolute;inset:0;mix-blend-mode:multiply;background:'+rgb(n.tint);e.append(m)}}
if(n.t){const t=document.createElement('span');t.textContent=n.t;t.style.cssText='position:absolute;white-space:nowrap;color:'+rgb(n.tc)+';font:'+(n.bold?900:700)+' 10px Segoe UI,sans-serif;line-height:1;top:50%';e.append(t)
const k=Math.min(h/11,w/t.offsetWidth);t.style.fontSize=10*k+'px';t.style.transform=n.mid?'translate(-50%,-50%)':'translateY(-50%)';t.style.left=n.mid?'50%':'0'}
for(const k of n.c)draw(k,e)}
document.body.style.height='100vh';document.body.style.position='relative';draw(${p},document.body)</script>`))
}
console.log('Passed: cards, discards, votes, ties, generals, a whole match of councils and assaults, readying up, and the council screen in three states')
