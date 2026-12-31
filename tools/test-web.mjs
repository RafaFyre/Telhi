// The Spider Lord's webs stun: the real Bugs.web, the step's own lines that set it off, and Bugs.stagger, on a clock of its own.
// npm install --no-save luau-web@1.5.1 && node tools/test-web.mjs
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
import fs from 'node:fs'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../src/'+f+'.luau',import.meta.url),'utf8').replaceAll('\r','')
const cut=(s,a,b)=>{const i=s.indexOf(a),j=s.indexOf(b,i);if(i<0||j<0)throw Error('Missing '+a);return s.slice(i,j)}
const bugs=read('server/Bugs'),view=read('client/FxView.client'),fx=read('server/Fx')
const abilities=read('server/Abilities')
const state=await LuauState.createAsync()
for(const f of ['server/Bugs','server/Abilities','server/AiHeroes','server/Fx','client/BugAnim.client','client/Hero.client','client/HeroSelect','shared/Heroes','client/FxView.client','shared/Units','shared/Sides'])state.loadstring(read(f),f,true) // compiles
const zil=cut(read('shared/Heroes'),'\tzil = {\n','\n\t},').split('\n').slice(1)
const row=read('shared/Units').match(/web = (\{[^}]*\})[^\n]*\n[^\n]*?range = (\d+)[^\n]*attackCooldown = ([\d.]+)/)
const speed=read('shared/Web').match(/Web\.SPEED = (\d+)/)[1],stun=read('shared/Web').match(/Web\.STUN = ([\d.]+)/)[1],leaves=read('shared/Moves').match(/Moves\.WEB = ([\d.]+)/)[1]
for(const w of cut(bugs,'local WRISTS','\n').match(/web\w+/g))if(!read('shared/Moves').includes(w+' = web('))throw Error('no such move: '+w)
console.log(await state.loadstring(`
local clock,waiting=100,{}
local os={clock=function() return clock end}
local task={delay=function(t,f,x) table.insert(waiting,{at=clock+t,f=function() f(x) end}) end}
local function run(t) local stop=clock+t while true do local n for i,w in waiting do if w.at<=stop and (not n or w.at<waiting[n].at) then n=i end end if not n then break end local w=table.remove(waiting,n) clock=math.max(clock,w.at) w.f() end clock=stop end
local Vector3=setmetatable({new=function(x,y,z) return setmetatable({X=x,Y=y,Z=z,Magnitude=math.sqrt(x*x+y*y+z*z)},getmetatable(_G.v or {})) end},{})
local V={} V.__sub=function(a,b) return V.new(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end V.new=function(x,y,z) return setmetatable({X=x,Y=y,Z=z,Magnitude=math.sqrt(x*x+y*y+z*z)},V) end
local ReplicatedStorage={Shared={Web="Web",Moves="Moves"}}
local function require(n) return if n=="Web" then {SPEED=${speed},STUN=${stun}} else {WEB=${leaves}} end
local Bugs,shot,wall,guard={},{},false,false
function Bugs.aimOf(b) return b.at end
local function canHit() return not wall end
local Fx={web=function(...) table.insert(shot,{...}) end}
local Defense={projectile=function() end,absorb=function() return guard end}
${cut(bugs,'local WRISTS','\n')}
${cut(bugs,'local function stagger(hum','\nBugs.stagger')}
${cut(bugs,'local Web, Moves','-- Each delay has its own FIFO')}
local s={web=${row[1]},range=${row[2]},attackCooldown=${row[3]},ranged=true}
local function step(b,best,bestIsBug,bestDist) local now,blocked=clock,false
${cut(bugs,'		if s.web and best','		if best and bestDist <= reach and not blocked then')}
end
local function lord() return {id=1,hp=1500,live=true,at=V.new(0,8,0),lastAttack=0} end
local function ant(far) return {id=2,hp=30,live=true,at=V.new(0,2,far),stats={}} end
local function hero(far) local h={Health=100,WalkSpeed=16,a={}} function h:GetAttribute(n) return self.a[n] end function h:SetAttribute(n,x) self.a[n]=x end return {hum=h,root={Parent={},Position=V.new(0,3,far)}} end

local b,a=lord(),ant(30)
step(b,a,true,30) assert(#shot==1 and not a.stun,"off it goes, and it isn't there yet")
assert(clock-b.lastAttack<s.attackCooldown and clock+1.01-b.lastAttack>=s.attackCooldown,"his guns wait a second")
run(.35) assert(not a.stun,"still on its way")
run(.2) assert(a.stun and math.abs(a.stun-clock-${stun})<.2,"stuck")
step(b,a,true,30) assert(#shot==1,"not again at once")
for i=2,7 do run(s.web.every) step(b,a,true,30) end
local hands={} for i=1,6 do hands[shot[i][4]]=true end
local n=0 for _ in hands do n+=1 end assert(#shot==7 and n==6 and shot[7][4]==shot[1][4],"each hand in turn")

b,a=lord(),ant(50) n=#shot
step(b,a,true,50) assert(#shot==n,"too far")
a=ant(30) a.live=false step(b,a,true,30) a.live=true a.stats.static=true step(b,a,true,30) a.stats={girth=9} step(b,a,true,30) assert(#shot==n,"not at a number, a dummy or a turtle")
step(b,{stash=true},false,20) assert(#shot==n,"nor at the stash")
a=ant(30) wall=true step(b,a,true,30) assert(#shot==n) wall=false step(b,a,true,30) wall=true run(1) assert(not a.stun,"a wall stops it") wall=false
b,a=lord(),ant(30) step(b,a,true,30) b.hp=0 run(1) assert(not a.stun,"dead first")

b=lord() local h=hero(30) step(b,h,false,30) run(.5)
assert(h.hum.WalkSpeed==0 and h.hum.a.StunUntil>clock,"a hero is stuck too") run(${stun}) assert(h.hum.WalkSpeed==16,"and walks again")
b,h=lord(),hero(30) guard=true step(b,h,false,30) run(1) assert(h.hum.WalkSpeed==16,"unless he blocks it")
-- Zil's (Abilities.luau): at the enemy nearest where he points, else at that spot, one hand after another
local Config,Surfaces={AllyFaction="Telhi"},{clear=function() return not wall end}
local Web,Moves={SPEED=${speed},STUN=${stun}},{WEB=${leaves},BITE=.55} local travel
V.__add=function(a,b) return V.new(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end V.__mul=function(a,k) return V.new(a.X*k,a.Y*k,a.Z*k) end
Vector3.yAxis=V.new(0,1,0)
local function foe(id,x,far) local b=ant(far) b.id,b.at,b.radius,b.faction=id,V.new(x,2,far),1,"Conclave" return b end
function Bugs.awaken() end function Bugs.sideOf() return "Telhi" end function Bugs.targets() return Bugs.list end
${cut(abilities,"local WEB_SNAP","-- Every half second: planted flags")}
local hum,root,char,cooldowns,look={Health=100,MaxHealth=320},{Position=V.new(0,3,0),Parent={},Size=V.new(5,2,3)},{},{},V.new(0,0,1)
local owner,spent,lastUse,slot,was,traps,puffs={},{},{},1,nil,{},0
local Color3={new=function() end} local BLOOD,ground,HeroBody={}, {}, {moved=0,ROOT_Y=3,out=function(h) return h.Health<=0 end} function HeroBody.move() HeroBody.moved+=1 end
local hero={abilities={}}
local function flat(v) return V.new(v.X,0,v.Z) end V.__index=function(a,k) if k=="Unit" then return a*(1/a.Magnitude) elseif k=="Dot" then return function(p,q) return p.X*q.X+p.Y*q.Y+p.Z*q.Z end end return nil end
function Bugs.posOf(b) return b.at end
Bugs.WRISTS=WRISTS
Fx.blood=function() puffs+=1 end Fx.ring=function() end Fx.sound=function() end
${cut(abilities,'	-- The nearest enemy within `reach` ahead','	-- Where a spot ability goes')}
local function spot() return V.new(0,0,20) end
local hits={} local function strike(b,d) b.hp-=d table.insert(hits,d) return d end
Web.trap=function(at) return {at=at,Destroy=function(self) self.gone=true end} end
local workspace={FindFirstChild=function() end}
function Bugs.knock(b,from,dist) b.knocked=(b.at-from)*(dist/(b.at-from).Magnitude) end
local function cast(a,aim) local now,side=clock,"Telhi"
 if false then ${cut(abilities,'	elseif a.kind == "web" then','	elseif a.kind == "grab" then')} end
end
local ABILITY={} for _,x in {${zil.join('\n')}} do ABILITY[x.kind]=x end
local one=ABILITY.web
local near,side,ally,dummy=foe(11,0,30),foe(12,10,30),foe(13,1,30),foe(14,-1,30) ally.faction="Telhi" dummy.stats.static=true
Bugs.list={near,side,ally,dummy} wall,n=false,#shot
cast(one,V.new(2,0,31)) assert(shot[n+1][3]==char and shot[n+1][4]=="webRight" and shot[n+1][5]==11,"at the one he points at") assert(not near.stun)
run(.5) assert(near.stun>clock and not side.stun and not ally.stun and not dummy.stun,"only him")
cast(one,V.new(10,2,30)) assert(shot[n+2][4]=="webLeft" and shot[n+2][5]==12) run(.5) assert(side.stun>clock and not ally.stun and not dummy.stun,"the next hand")
near.stun=nil cast(one,V.new(0,2,300)) assert(shot[n+3][4]=="webRightMid" and shot[n+3][5]==0,"no farther than its range") run(1) assert(not near.stun)
wall=true cast(one,V.new(0,2,30)) run(1) assert(not near.stun,"a wall stops it") wall=false
cast(one,V.new(0,2,30)) hum.Health=0 run(1) assert(not near.stun,"dead first")
hum.Health=100
-- six shots, and each arm's back a minute after its own
do
 local function use(a) local now=clock local cooldowns={}
${cut(abilities,'	local out = spent[owner] or {}','	if now - (cooldowns[slot]')}
  table.insert(out,now) return true end
 for i=1,6 do assert(use(one)~=false,i) run(2) end assert(use(one)==false,"all six are out")
 run(48.1) assert(use(one)~=false,"the first is back") assert(use(one)==false,"and only it") run(2) assert(use(one)~=false,"then the second")
end
-- Bite: the nearest ahead, dragged in, bitten once his jaws shut; half of what it lost is his
do
 local bite=ABILITY.bite
 local a,far,behind=foe(21,0,8),foe(22,0,8.5),foe(23,0,-4) a.hp,a.stun=500,nil Bugs.list={behind,far,a} hum.Health=100
 assert(cast(bite)~=false and a.stun>clock and a.knocked.Z<0,"held and pulled to him") assert(#hits==0) run(.6)
 assert(hits[1]==bite.damage and a.hp==500-bite.damage and hum.Health==100+bite.damage*bite.heal and far.hp==30 and puffs==1,"bitten")
 a.hp,hum.Health=20,100 cast(bite) run(.6) assert(hum.Health==100+20*bite.heal,"no more than it had")
 a=foe(24,0,5) a.hp=500 Bugs.list={a} hum.Health=319 cast(bite) run(.6) assert(hum.Health==320,"never over full")
 cooldowns[1]=clock was=nil a.at=V.new(0,2,40) assert(cast(bite)==false and cooldowns[1]==nil,"nobody there: not used up")
end
-- Webspinner: up to three, the oldest gives way; one goes off under an enemy and sticks those round it
do
 local trap=ABILITY.trap Bugs.list={} hum.Health=100
 local function tick() local now=clock ${cut(abilities,'		for i = #traps, 1, -1 do -- a web trap','		for i = #holes, 1, -1 do')} end
 for i=1,3 do cast(trap) run(1) end local first,nets=traps[1].model,{traps[1].model,traps[2].model,traps[3].model}
 cast(trap) run(1) assert(#traps==3 and first.gone and not nets[2].gone,"the oldest gives way")
 local a,b,c=foe(31,0,24),foe(32,0,28),foe(33,0,45) Bugs.list={ally,c} ally.at=V.new(0,0,20) ally.stun=nil tick() assert(#traps==3,"not for friends or the far")
 Bugs.list={a,b,c,ally} tick() assert(a.stun>clock and b.stun>clock and not c.stun and not ally.stun,"stuck") 
 run(${stun}+.1) traps={traps[1]} Bugs.list={} run(trap.life) tick() assert(#traps==0,"gone in the end")
end
-- Grapple: to what he points at, up against a wall or on the ground; nothing there, not used up
do
 local g=ABILITY.grapple local hit local went
 workspace.Raycast=function() return hit end
 travel=function(_,to,time) went={to,time} end
 function hum:SetAttribute() end
 hit={Position=V.new(0,20,60),Normal=V.new(0,0,-1),Distance=62} n=#shot
 assert(cast(g,V.new(0,20,60))~=false and #shot==n+1 and not went) run(1) assert(went[1].Z==58 and went[1].Y==20 and went[2]>.3 and shot[n+1][6]==went[2],"to the wall, on his thread")
 hit.Normal=V.new(0,1,0) run(1) cast(g,V.new(0,20,60)) run(1) assert(went[1].Y==23 and went[1].Z==60,"onto a roof")
 hit=nil cooldowns[1]=clock assert(cast(g)==false and cooldowns[1]==nil)
end
return "Passed: webs from every hand, on time, stick to bugs and heroes; the hero's go where he points"
`,'web',true)())
