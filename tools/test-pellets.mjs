// A shotgun's spread: the real shot code (Abilities.shoot) fires every pellet for one round of the clip, fanned inside its spread; other guns still fire one, dead ahead. And Overpower (Sara): one stronger go with the weapon in hand.
// npm install --no-save luau-web@1.5.1 && node tools/test-pellets.mjs
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const read=f=>fs.readFileSync(new URL('../src/'+f+'.luau',import.meta.url),'utf8').replaceAll('\r','')
const cut=(s,a,b)=>{const i=s.indexOf(a),j=s.indexOf(b,i);if(i<0||j<0)throw Error('Missing '+a);return s.slice(i,j)}
const abilities=read('server/Abilities')
// The Super Shotgun kills any ordinary bug with one shot (Rafa): all but the heavily armored, the Huge, dragonflies, captains, minibosses and heroes.
const field=(row,k)=>+(row.match(new RegExp(`\\b${k} = ([\\d.]+)`))||[0,0])[1]
const triple=read('shared/Guns').split('\n').find(l=>l.includes('["Super Shotgun"]'))
const ordinary=read('shared/Units').split('\n\t\tname = ').slice(1).map(r=>r.replace(/--.*/g,'')).filter(r=>!/"(Heavily Armored|Huge|Gargantuan|Miniboss)"|^"[^"]*(Hero|Captain|Pack Roach)"/.test(r))
if(ordinary.length<35)throw Error('where did the units go?')
const state=await LuauState.createAsync()
for(const f of ['server/Abilities','server/Field','shared/Gear'])state.loadstring(read(f),f,true) // compiles
try{
 console.log(await state.loadstring(`
local typeof=type
local V={} local Vector3={new=function(x,y,z) return setmetatable({X=x or 0,Y=y or 0,Z=z or 0},V) end}
V.__add=function(a,b) return Vector3.new(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end
V.__sub=function(a,b) return Vector3.new(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
V.__mul=function(a,n) return Vector3.new(a.X*n,a.Y*n,a.Z*n) end
V.__index=function(a,k) if k=="Magnitude" then return math.sqrt(a.X^2+a.Y^2+a.Z^2) elseif k=="Unit" then return a*(1/a.Magnitude) end end
local CFrame={Angles=function(_,t) return setmetatable({},{__mul=function(_,v) local c,s=math.cos(t),math.sin(t) return Vector3.new(v.X*c+v.Z*s,v.Y,v.Z*c-v.X*s) end}) end}
local function flat(v) return Vector3.new(v.X,0,v.Z) end
local function onGround(v) return flat(v) end
local still,task={},{delay=function() end}
local function hunkerOf() return nil end
local Config={AllyFaction="ally"}
local HeroBody={swing=function() end}
local shots={}
local foe={hp=5,faction="foe",x=0,z=-20,radius=1}
local Bugs
Bugs={sideOf=function() return "ally" end,targets=function() return Bugs.list end,list={foe},awaken=function() end,aimOf=function(b) return Vector3.new(b.x,1,b.z) end,
 shoot=function(s,_,from,at,target,isBug) table.insert(shots,{s=s,from=from,at=at,target=target,isBug=isBug}) end}
local Abilities={}
${cut(abilities,'local guns = {}','-- A ranged hero')}
${cut(abilities,'function Abilities.shoot','\nend\n')}
end
local root={Position=Vector3.new(0,0,0),CFrame={LookVector=Vector3.new(0,0,-1)},Parent={}}
local function fire(gun,z)
 table.clear(shots)
 local owner,hero={},{gun=gun}
 assert(Abilities.shoot(owner,root,hero,Vector3.new(0,0,z)))
 return gunOf(owner,gun)
end
local function turn(s) local d=s.at-s.from return math.deg(math.atan2(d.X,-d.Z)) end
for _=1,200 do
 for _,z in {-20,-10} do -- at a bug, at empty ground
  local st=fire({damage=5,range=25,clip=6,reload=2,pellets=8,spread=20},z)
  assert(#shots==8 and st.ammo==5,"every pellet, for one round")
  local far=(shots[1].at-shots[1].from).Magnitude
  local low,high=99,-99
  for _,s in shots do
   local a=turn(s)
   assert(math.abs(a)<=10 and math.abs((s.at-s.from).Magnitude-far)<1e-6 and s.at.Y==shots[1].at.Y and s.s.damage==5,"inside the spread, as far and as high as the rest")
   assert((s.target==foe)==(z==-20) and s.isBug==(z==-20))
   low,high=math.min(low,a),math.max(high,a)
  end
  assert(low<-7.5 and high>7.5,"and right across it")
 end
end
local st=fire({damage=9,range=40,clip=12,reload=2},-20)
assert(#shots==1 and st.ammo==11 and shots[1].at.X==0 and shots[1].at.Z==-20 and shots[1].at.Y==1,"other guns: one shot, dead on")
fire({damage=5,range=25,clip=1,reload=2,pellets=8,spread=20},-20)
do -- goes where the cursor is: up, down, and no nearby enemy pulls it off
 local function at(gun,x,y,z) table.clear(shots) gun.clip,gun.reload=5,2 assert(Abilities.shoot({},root,{gun=gun},Vector3.new(x,y,z))) return shots[1] end
 local function near(p,x,y,z) return (p-Vector3.new(x,y,z)).Magnitude<1e-6 end
 local up=at({range=60},0,31,-40)
 assert(near(up.at,0,31,-40) and not up.target,"up at a wall or a flyer")
 assert(near(at({range=25},0,31,-40).at,0,16,-20),"past its range: as far as it goes, the same way")
 local by=at({range=60},3,1,-20)
 assert(near(by.at,3,1,-20) and not by.target,"beside an enemy is a miss")
 assert(at({range=60},1.5,1,-20).target==foe,"an enemy that just moved is still hit")
 assert(near(at({range=60,splash=4,blast=true},0,9,-30).at,0,9,-30),"explosives too")
 assert(near(at({range=60,splash=4,lob=true},0,9,-30).at,0,0,-30),"a lobbed shell lands under it")
end
do -- Overpower: the real branch of Abilities.use
 local Fx={ring=function() end} local color,plr
 local look=Vector3.new(0,0,-1)
 local a={kind="power",mul=3,ap=2}
 local blow
 function Abilities.strike(...) blow={...} end
 task.spawn=function(f,...) f(...) end
 local function power(owner,hero,aim)
  if false then
${cut(abilities,'	elseif a.kind == "power" then','	elseif a.kind == "hole" then')}
  end
 end
 table.clear(shots)
 local owner={}
 local g={damage=4,ap=1,shell=2,range=30,clip=6,reload=2,pellets=8,spread=18}
 local hero={damage=4,ap=1,gun=g}
 local clip=gunOf(owner,g) clip.ammo,clip.reloadAt=0,math.huge
 power(owner,hero,Vector3.new(0,0,-20))
 assert(#shots==8 and shots[1].s.damage==12 and shots[1].s.ap==3 and shots[1].s.shell==3 and gunOf(owner,g).ammo==0 and gunOf(owner,g).barrage==0,"three times the shot, even while reloading, no round spent")
 power(owner,hero)
 assert(#shots==16 and g.damage==4 and hero.damage==4 and not blow,"aims ahead without a target; the gun itself is unchanged")
 local sword={damage=22,ap=2,heft=5}
 power(owner,sword)
 assert(#shots==16 and blow[1]==owner and blow[3].damage==66 and blow[3].ap==4 and blow[3].heft==10 and blow[3].reach==1.3 and sword.damage==22,"a blow with a blade out")
end
do
 local Rules=(function() ${read('shared/Rules')}
 end)()
 for _,u in {${ordinary.map(r=>`{${r.match(/^"[^"]+"/)[0]},${field(r,'hp')},${field(r,'light')},${field(r,'heavy')}}`)}} do
  local dealt=${field(triple,'pellets')}*Rules.damage(${field(triple,'damage')},${field(triple,'ap')},u[3],u[4])
  assert(u[2]>0 and dealt>=u[2],u[1].." survives the Super Shotgun: "..dealt.." of "..u[2])
 end
end
return "Passed: the Super Shotgun kills ${ordinary.length} kinds of bug in one shot, pellets fan out for one round, other guns are as they were, Overpower is the weapon in hand but stronger"
`,'pellets',true)())
}finally{state.destroy()}
