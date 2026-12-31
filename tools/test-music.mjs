// Runs the music on a stand-in client: which song plays in each place, the cues by situation, layers in step, and songs that don't load.
// npm install --no-save luau-web@1.5.1 && node tools/test-music.mjs
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../src/client/'+f+'.luau',import.meta.url),'utf8').replaceAll('\r','')
const state=await LuauState.createAsync()
for(const f of ['Settings.client','Troops','LockOn','MusicTracks'])await state.loadstring(read(f),f,true) // compiles
try{
 const run=await state.loadstring(`
local MusicCues=(function() ${read('MusicCues')}
end)()
local real=(function() ${read('MusicTracks')}
end)()
-- The cues, by situation.
local function quiet(over)
 local s={dead=false,executing=false,flying=false,sprinting=false,started=100,hp=1,hurt=99,struck=99,shots=0,sniper=false,foes=0,friends=0,ahead=0,nearest=math.huge,toward=0,allied=0,enemy=0,rivals=0,bosses=0,snipers=0}
 for k,v in over or {} do s[k]=v end
 return s
end
local function all() return true end
local function settle(over,has) local st,c={},nil for t=0,5,.25 do c=MusicCues.pick(st,quiet(over),t,has or all) end return c and c.name,st end
for want,s in {
 victory={won=true,foes=50,friends=50,hurt=0},defeat={won=false},killed={dead=true,rivals=1,hurt=0},execution={executing=true,rivals=1,hurt=0},
 duel={rivals=1,struck=1,foes=60,friends=60},boss={bosses=1,hurt=1},lastStand={hp=.2,foes=9,hurt=1},
 sniperBattle={sniper=true,snipers=2,struck=3,ahead=20,nearest=90},sniping={sniper=true,struck=3,ahead=20,nearest=90},
 retreat={toward=-16,hurt=2,foes=12},meatGrinder={foes=40,friends=40,struck=0},barrage={shots=30,struck=0},
 charge={allied=50,toward=14,nearest=80,ahead=50},enemyCharge={enemy=60,ahead=60,nearest=90},charging={sprinting=true,toward=20,ahead=30,nearest=100},
 flying={flying=true},skirmish={foes=5,struck=1},matchStart={started=3},
} do local got=settle(s) assert(got==want,want..", not "..tostring(got)) end
assert(settle()==nil,"nothing going on: the playlist")
assert(settle({rivals=2,struck=1,foes=5})=="skirmish","two enemy heroes are no duel")
assert(settle({rivals=1,struck=1,foes=60,friends=60},function(n) return n=="meatGrinder" end)=="meatGrinder","a cue with no music gives way to the next")
do local st={}
 assert(not MusicCues.pick(st,quiet({rivals=1,struck=1}),0,all),"a duel takes a second to be one")
 MusicCues.pick(st,quiet({rivals=1,struck=1}),1,all)
 assert(MusicCues.pick(st,quiet(),6,all).name=="duel" and not MusicCues.pick(st,quiet(),7.5,all),"and outlasts a lull, not a longer one")
end

-- The player itself: a clock, sounds that run by it, and a battle to look at.
local clock,made,thread,warned=0,{},nil,0
local V={} local function vec(x,y,z) return setmetatable({X=x or 0,Y=y or 0,Z=z or 0},V) end
V.__index=function(a,k) if k=="Magnitude" then return math.sqrt(a.X^2+a.Y^2+a.Z^2) elseif k=="Unit" then return a/a.Magnitude end return V[k] end
V.__add=function(a,b) return vec(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end V.__sub=function(a,b) return vec(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end V.__unm=function(a) return vec(-a.X,-a.Y,-a.Z) end
V.__mul=function(a,s) return vec(a.X*s,a.Y*s,a.Z*s) end V.__div=function(a,s) return vec(a.X/s,a.Y/s,a.Z/s) end
V.Dot=function(a,b) return a.X*b.X+a.Y*b.Y+a.Z*b.Z end
local Vector3={new=vec,zero=vec()}
local later={}
local os={clock=function() return clock end}
local task={wait=function() coroutine.yield() end,delay=function(t,f,...) table.insert(later,{at=clock+t,f=f,a={...}}) end}
local warn=function() warned+=1 end
local function signal() local s={fs={}} function s:Connect(f) table.insert(s.fs,f) end function s:fire(...) for _,f in s.fs do f(...) end end return s end
local function node(attrs) local n={attrs=attrs or {},kids={},changed={}}
 function n:GetAttribute(k) return n.attrs[k] end
 function n:SetAttribute(k,v) n.attrs[k]=v if n.changed[k] then n.changed[k]:fire() end end
 function n:GetAttributeChangedSignal(k) n.changed[k]=n.changed[k] or signal() return n.changed[k] end
 function n:FindFirstChild(k) return n.kids[k] end function n:WaitForChild(k) return n.kids[k] end return n end
local LENGTH=60
local Instance={new=function(class) local o={ClassName=class,Playing=false,TimePosition=0,Ended=signal()}
 function o.Destroy(s) s.gone=true s.Playing=false end table.insert(made,o)
 return setmetatable(o,{__index=function(_,k) if k=="IsLoaded" then return o.SoundId~="bad" end end}) end}
local tweens={}
local Enum={EasingStyle={Linear=1},PlaybackState={Completed="Completed"}}
local TweenInfo={new=function(t) return {t=t} end}
local TweenService={Create=function(_,o,info,goal) local w={o=o,from=o.Volume,to=goal.Volume,at=clock,t=info.t,Completed=signal()}
 function w:Play() if tweens[o] then tweens[o].Completed:fire("Cancelled") end tweens[o]=w end return w end}
local function tick(seconds) for _=1,seconds/.25 do clock+=.25
 for o,w in tweens do local k=math.min(1,(clock-w.at)/w.t) o.Volume=w.from+(w.to-w.from)*k if k==1 then tweens[o]=nil w.Completed:fire("Completed") end end
 for i=#later,1,-1 do local l=later[i] if clock>=l.at then table.remove(later,i) l.f(table.unpack(l.a)) end end
 for _,s in table.clone(made) do if s.ClassName=="Sound" and s.Playing then s.TimePosition+=.25 if s.TimePosition>=LENGTH then s.TimePosition=0 if not s.Looped then s.Playing=false s.Ended:fire() end end end end
 local ok,e=coroutine.resume(thread) assert(ok,e) end end
local function heard() local out={} for _,s in made do if s.ClassName=="Sound" and s.Playing and s.Volume>.01 then table.insert(out,s.SoundId) end end table.sort(out) return table.concat(out," ") end
local function expect(want,why) local got=heard() assert(got==want,why..": "..got) end
local player,gui=node(),node() player.kids.PlayerGui=gui
local storage=node() storage.Shared={BugNet="BugNet",Gear="Gear",Heroes="Heroes"}
local ended=signal() storage.kids.MatchEnd={OnClientEvent=ended}
local game={GetService=function(_,s) return ({Players={LocalPlayer=player},ReplicatedStorage=storage,TweenService=TweenService,RunService={IsStudio=function() return true end},SoundService={}})[s] end}
local gun,cells,rivals={sound="rifle"},{},{}
local tracks=table.clone(real)
tracks.beds={menu={{id="menu"}},lobby={{id="lobby"}},worldMap={{id="map"}},match={{id="a",layers={meatGrinder="aGrind"}},{id="b",layers={meatGrinder="bGrind"}}}}
tracks.cues=table.clone(real.cues) tracks.cues.duel={{id="duel",volume=.5}} tracks.cues.killed={{id="killed"}} tracks.cues.victory={{id="won"}} tracks.cues.lastStand={{id="bad"}}
local mods={BugNet={kinds={},leads={}},Gear={stats={}},Heroes={active=function() return {gun=gun} end},BugView={blocks={}},LockOn={rivals=function() return rivals end},MusicCues=MusicCues,MusicTracks=tracks,Troops={cells=function() return cells end}}
local script={Parent=setmetatable({},{__index=function(_,k) return k end})}
local function require(k) return assert(mods[k],k) end
thread=coroutine.create(function() ${read('Music.client')}
end)
tick(1) expect("","before the server says what it is")
storage:SetAttribute("ServerKind","lobby") tick(3) expect("menu","the menu")
player:SetAttribute("InHub",true) tick(5) expect("lobby","the lobby")
gui.kids.WorldMapHud=node() tick(5) expect("map","the world map")
gui.kids.WorldMapHud=nil player:SetAttribute("InHub",nil)
-- in a match
local hum=node() hum.Health,hum.MaxHealth=100,100
local root={Position=vec(),AssemblyLinearVelocity=vec()}
local body,char=node(),node({}) local worn=node() worn.kids.Body=body
char.kids={HumanoidRootPart=root,HeroBody=worn} function char:FindFirstChildOfClass() return hum end
player.Character=char
player:SetAttribute("Mode","Onslaught") tick(5)
local first=heard() assert(first=="a" or first=="b","the playlist: "..first)
tick(60) local second=heard() assert(second~=first and (second=="a" or second=="b"),"then its other song: "..second)
-- a meat grinder: the song's own layer, over it and in step
local function strike(seconds) for _=1,seconds do body:SetAttribute("Attack",(body.attrs.Attack or 0)+1) tick(1) end end
cells={{ally=false,x=10,z=0,n=40,vx=0,vz=0},{ally=true,x=-10,z=0,n=40,vx=0,vz=0}}
strike(6) expect(second.." "..second.."Grind","the layer fades in over the song")
local main,layer for _,s in made do if s.SoundId==second then main=s elseif s.SoundId==second.."Grind" then layer=s end end
layer.TimePosition+=3 tick(.25) assert(math.abs(layer.TimePosition-main.TimePosition)<.1,"in step")
-- a duel: its own song; the playlist waits where it was
rivals={{Position=vec(20,0,0),Parent=node()}}
strike(5) expect("duel","a duel's own song")
local at=main.TimePosition strike(3) assert(main.TimePosition==at and not layer.Playing,"the playlist waits")
rivals,cells={},{} tick(12) expect(second,"and goes on after")
assert(main.TimePosition>at and main.TimePosition<at+12,"from where it was")
-- a song that doesn't load leaves the playlist on
cells={{ally=false,x=10,z=0,n=9,vx=0,vz=0}} hum.Health=20 tick(20) expect(second,"nothing taken by a bad ID") assert(warned==1,"one warning")
-- charges, by how the troops go
cells={{ally=false,x=80,z=0,n=60,vx=-12,vz=0}} hum.Health=100 tick(12) assert(player.attrs.MusicCue=="enemyCharge","they come: "..tostring(player.attrs.MusicCue))
cells={{ally=false,x=80,z=0,n=60,vx=0,vz=0},{ally=true,x=10,z=0,n=60,vx=12,vz=0}} root.AssemblyLinearVelocity=vec(14,0,0) tick(12) assert(player.attrs.MusicCue=="charge","we go: "..tostring(player.attrs.MusicCue))
-- killed, back up, won, and the next match
hum:SetAttribute("Downed","Falling") tick(3) expect("killed","killed") hum:SetAttribute("Downed",nil) cells={} tick(5) assert(not heard():find("killed"),"alive again")
player:SetAttribute("MatchOver",true) ended:fire({won=true}) tick(5) expect("won","victory")
player:SetAttribute("MatchOver",nil) tick(1) assert(player.attrs.MusicCue=="matchStart","the next match") tick(5) assert(not heard():find("won"))
player:SetAttribute("Mode",nil) player.Character=nil tick(5) expect("menu","back at the menu")
local left=0 for _,s in made do if s.ClassName=="Sound" and not s.gone then left+=1 end end
assert(left==1,"old songs are gone: "..left)
player:SetAttribute("MusicVolume",0) for _,s in made do if s.ClassName=="SoundGroup" then assert(s.Volume==0,"off") end end
return "Passed: places, "..#MusicCues.list.." cues, layers in step, and songs that don't load"
`,'music',true)
 console.log(await run())
}catch(e){console.log(String(e.message).slice(0,800));process.exitCode=1}finally{state.destroy()}
