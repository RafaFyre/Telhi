// Ability 6's dragonfly (server/Transport.luau, Shared/Transport.luau) on a stand-in for a Revelation: it's called, lands, takes the hero aboard, brings him
// back to the hive or, once, where he says; his creeps come along; it can be shot down, and he with it; it waits only so long.
// npm install --no-save luau-web@1.5.1 && node tools/test-transport.mjs
import fs from 'node:fs'
import {stand} from './battle-stand.mjs'
const src=fs.readFileSync(new URL('../src/server/Transport.luau',import.meta.url),'utf8').replaceAll('\r','')
const radial=fs.readFileSync(new URL('../src/client/Radial.luau',import.meta.url),'utf8').replaceAll('\r','')
console.log('Passed: '+(await stand(`
local Heroes,Bugs,P=req("Heroes"),req("Bugs"),req("Transport") local hero=Heroes.list[1]
-- the path: from end to end, over what's below, no jumps, and on from where it is in the air
for _,c in {{Vector3.new(0,10000,0),Vector3.new(300,6007,900)},{Vector3.new(0,6007,0),Vector3.new(16000,6040,200)},{Vector3.new(500,7200,0),Vector3.new(9000,6100,-9000)}} do
 local n=P.time(c[1],c[2])*60 assert((P.path(c[1],c[2],0)-c[1]).Magnitude<1e-3 and (P.path(c[1],c[2],1)-c[2]).Magnitude<1e-3) local last=c[1] for i=1,n do local p=P.path(c[1],c[2],i/n) assert((p-last).Magnitude<60,"it jumps "..(p-last).Magnitude) assert(p.Y>=math.min(c[1].Y,c[2].Y)-1) last=p end end
assert(P.path(Vector3.new(0,6007,0),Vector3.new(16000,6007,0),.5).Y>7100,"it flies over the forts")
local FOOT=Vector3.new(12000,6000,8000) local M={Y=6000,spawnCFrame=function() return CFrame.new(FOOT) end,aboard=function() return false end,hive=function() return Vector3.new(3000,10000,3000) end,top=function(x,z) return Vector3.new(x,6000,z) end,
 noLanding=function(_,x) return if x>20000 then "off the map" else nil end,heroes=function() return {} end}
local match={phase="assault",players={},bots={}} local R={match=match,front=function(f) return f end} local out={}
local remote={OnServerEvent={Connect=function(_,f) out.fire=f end},FireClient=function(_,p,s) out.said=s end}
local HB=table.clone(req("HeroBody")) HB.ROOT_Y=3 HB.out=function(h) return h.Health<=0 or h:GetAttribute("Downed")~=nil end local died=0 HB.die=function(h) died+=1 h.Health=0 end
local real=req local T=(function(script) local function require(m) local n=m.module if n=="MegaMap" then return M elseif n=="Rivals" then return R elseif n=="HeroBody" then return HB elseif n=="Remote" then return function() return remote end elseif n=="Transport" then return P end return real(n) end ${src.replaceAll('`','\\`').replaceAll('${','\\${')} end)({Parent=setmetatable({},{__index=function(_,k) return {module=k} end})})
local brought T.bring=function(p,from,to) brought=to end
local function man(side,x) local p=new("Player",side) p.UserId=#players+1 p.hero=hero local c,h,r=body(Vector3.new(x,6003,0),100) p.Character=c table.insert(players,p) match.players[p]={side=side,front=1} return p,h,r end
local rs=game:GetService("RunService") local function go(s,each) for _=1,s*20 do clock+=.05 threads() rs.Heartbeat:Fire(.05) if each then each() end end end
local folder=workspace:FindFirstChild("Transports") local function ship() return folder.children[1] end
local function ride(p,r) go(P.time(Vector3.new(3000,10000,3000),r.Position)+1) end
for _,side in {"attack","defend"} do
 local p,h,r=man(side,500) local list=if side=="attack" then Bugs.aiHeroes else Bugs.foeHeroes
 out.fire(p,"call") assert(ship() and #M.heroes()==1,"it comes, and the forts see it") out.fire(p,"call") assert(out.said and #folder.children==1,"one at a time") assert(#list==0,"high up soldiers don't mind it")
 ride(p,r) assert(p:GetAttribute("Riding") and #list==1 and (side=="attack" or list[1].bug.guise),"aboard, and a target: "..tostring(ship():GetAttribute("Phase")))
 go(8) assert(#list==0 and ship().PrimaryPart.Position.Y>7000,"up and away") go(40,function() if p:GetAttribute("Riding") then r.CFrame=ship().PrimaryPart.CFrame end end)
 assert(not p:GetAttribute("Riding") and (r.Position-FOOT).Magnitude<60 and brought and (brought-FOOT).Magnitude<60 and h.Health==100,"back at the hive: "..tostring(r.Position.X)) assert(#folder.children==0 and #list==0,"gone again")
 out.said=nil out.fire(p,"call") assert(out.said and not ship(),"not so soon") clock+=P.COOLDOWN
 -- where he says, once
 r.Position=Vector3.new(500,6003,0) out.fire(p,"call") ride(p,r) go(5) out.said=nil out.fire(p,Vector3.new(30000,0,0)) assert(out.said=="off the map") out.said=nil out.fire(p,Vector3.new(0/0,0,0)) out.fire(p,Vector3.new(-4000,0,-3000)) assert(out.said==nil and ship():GetAttribute("Picked")) out.fire(p,Vector3.new(0,0,0)) assert(out.said,"once")
 go(30) assert((r.Position-Vector3.new(-4000,6003,-3000)).Magnitude<60,"where he said: "..r.Position.X) clock+=P.COOLDOWN go(1)
 -- shot down, and he with it
 r.Position=Vector3.new(500,6003,0) out.fire(p,"call") ride(p,r) go(1) assert(p:GetAttribute("Riding")) ship():FindFirstChildOfClass("Humanoid"):SetAttribute("Downed","Falling") local was=died go(1) assert(died==was+1 and h.Health==0 and not p:GetAttribute("Riding") and #folder.children==0 and #list==0,"down with him") clock+=P.COOLDOWN
 -- he isn't there
 h.Health=100 out.fire(p,"call") r.Position=Vector3.new(3000,6003,0) go(60) assert(#folder.children==0 and not p:GetAttribute("Riding"),"it waits only so long") clock+=P.COOLDOWN
 r.Position=Vector3.new(500,6003,0) out.fire(p,"call") ride(p,r) match.phase="council" go(.1) assert(#folder.children==0 and not p:GetAttribute("Riding") and #list==0,"the assault ends") match.phase="assault" match.players[p]=nil
end
-- the G menu: up is the first option, the rest go round clockwise, the middle is none
local at=(function(script) local function require() return {} end local game={GetService=function() return {} end} ${radial.replaceAll('`','\\`').replaceAll('${','\\${')} end)({Parent={}}).at
assert(at(Vector2.new(0,-100),3)==1 and at(Vector2.new(90,50),3)==2 and at(Vector2.new(-90,50),3)==3 and at(Vector2.new(-10,-100),3)==1 and at(Vector2.new(5,5),3)==nil and at(Vector2.new(0,100),2)==2)
return "the transport is called, lands, carries both sides' heroes home or where they point, and can be shot down"`,'transport'))[0])
process.exit()
