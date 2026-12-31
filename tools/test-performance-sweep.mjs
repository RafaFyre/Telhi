import {readFileSync} from "node:fs";
import {createRequire} from "node:module";
import {pathToFileURL} from "node:url";
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve("luau-web")));
const state=await LuauState.createAsync();
const read=p=>readFileSync(new URL("../src/"+p+".luau",import.meta.url),"utf8").replaceAll("\r","");
const bugs=read("server/Bugs"), view=read("client/BugView");
function part(s,a,b){
    const i=s.indexOf(a),j=s.indexOf(b,i);
    if(i<0 || j<=i) throw Error(a);
    return s.slice(i,j);
}
try {
state.loadstring(view,"BugView",true);
const terrain=read("shared/Surfaces");
const anim=read("client/BugAnim.client");
state.loadstring(anim,"BugAnim",true);
const code=`
do
local CREEP_HIT,now,staged=1,10,true
local position=setmetatable({},{__sub=function() return {Magnitude=.2} end})
local a={breath=0,last=position,swingAt=0}
local function pose(d,posePhase)
    for i=1,1 do
        local dt=.016
        ${part(anim,"if staged and not a.root and not a.stand then","if a.root and d > FAR")}
        return dt
    end
    return 0
end
assert(pose(30,1)==.016 and pose(30,1)==0 and pose(30,0)==.032)
assert(pose(8,1)==.016)
a.swingAt=now
assert(pose(30,1)==.016)
end
do
local BugView,anims,parked={},{},{}
local removed
local folder={ChildAdded={Connect=function()end},ChildRemoved={Connect=function(_,f)removed=f end}}
local track=function() end
${part(anim,"local bases: { [Model]: CFrame }","for _, m in folder:GetChildren()")}
local model={}
assert(not BugView.stageBase(model,10))
anims[model]={}
assert(BugView.stageBase(model,20) and bases[model]==20)
removed(model)
assert(not bases[model] and parked[model].parked and not BugView.stageBase(model,30))
anims[model]=parked[model]
assert(BugView.stageBase(model,40) and bases[model]==40)
end
do
local a={posed={},timing={back=1}}
local parts,cframes,index={},{},{}
local cf={Inverse=function()return 1 end}
local mace=nil
local calls=0
local PoseSwing={at=function() calls+=1 return 0,0 end}
local function pose(first,t)
${part(anim,"local timing = a.move or (if a.timing","if a.head then -- pupils")}
end
for i=1,120 do
    parts[i]={}
    cframes[i]=i
    if i%3==0 then table.insert(a.posed,{part=parts[i],from=0}) end
end
pose(1,2)
assert(calls==0 and a.posed[1].last==3)
local function bench(fn)
    local start=os.clock()
    for i=1,5000 do fn(1,2) end
    return (os.clock()-start)*1000
end
local before=bench(function(first,t)
    table.clear(index)
    for j=first,#parts do index[parts[j]]=j end
    for _,e in a.posed do
        local i=index[e.part]
        if i then PoseSwing.at(e.row,t,a.timing,e.from) e.last=cframes[i] end
    end
end)
local after=bench(pose)
calls=0
parts[3],parts[7]=parts[7],parts[3]
pose(1,.4)
assert(calls==40 and a.posed[1].last==7)
table.insert(parts,1,{})
cframes[121]=121
pose(2,1)
assert(calls==40 and a.posed[1].last==8)
parts[8]={}
pose(2,.4)
assert(calls==79 and a.posed[1].offset==nil)
print("5000 idle pose passes, baseline and cached ms",before,after)
end
do
local Vector3={new=vector.create}
local g={square=true,x0=0,z0=0,nu=64,nv=64,cu=4,cv=4,kind=1,heights=buffer.create(64*64*4),cf={Y=3,VectorToWorldSpace=function(_,p)return p end}}
for i=0,4095 do buffer.writef32(g.heights,i*4,math.sin(i)*10) end
local Surfaces={list={g},GROUND=1}
${part(terrain,"function Surfaces.height(","-- The tutorial's camp")}
${part(terrain,"function Surfaces.normal(","-- Where a bug stands").replace("Vector3.new(-du, 1, -dv).Unit","vector.normalize(Vector3.new(-du, 1, -dv))")}
${part(terrain,"function Surfaces.stand(","-- Squared distance from")}
local BugView={bugs={}}
${part(view,"local moundsAt = 0","-- surfaceFrame's Position")}
local function run(fn)
    local start=os.clock()
    local sum=vector.zero
    local units={}
    for i=1,1000 do units[i]={} end
    for frame=1,100 do
        for i,v in units do
            local x=i%200+(if i%4==0 then frame*.1 else 0)
            sum+=fn(v,0,x,i//10,2)
        end
    end
    return sum,(os.clock()-start)*1000
end
local a,old=run(function(_,...)return Surfaces.stand(...)end)
local b,new=run(standAt)
assert(a==b)
local v={}
local start=standAt(v,0,1,2,0)
-- mounds rose: only the bug by them reads the ground again
local far={} BugView.bugs={v,far} standAt(far,0,200,200,0)
local read,stand=0,Surfaces.stand function Surfaces.stand(...) read+=1 return stand(...) end
Surfaces.moundTurn=1 function Surfaces.moundMoved(x,z) return math.max(math.abs(x),math.abs(z))<12 end
standAt(v,0,1,2,0) standAt(far,0,200,200,0) assert(read==1,"near the mounds only")
Surfaces.moundTurn=3 standAt(v,0,1,2,0) standAt(far,0,200,200,0) assert(read==3,"and both when a change was missed")
Surfaces.stand=stand
g.heights=buffer.create(16384)
assert(standAt(v,0,1,2,0)==Surfaces.stand(0,1,2,0))
g.detail=function()return 55 end
assert(standAt(v,0,1,2,0).Y==58)
print("100k terrain samples, 75% stationary, uncached and cached ms",old,new)
end
do
${part(view,"local function refreshFacing","-- Where a card").replace("dx:Dot(dx)+dy:Dot(dy)","vector.dot(dx,dx)+vector.dot(dy,dy)")}
local function facing(t)
    return {RightVector=vector.create(math.cos(t),0,math.sin(t)),UpVector=vector.create(0,1,0)}
end
local last=facing(0)
local updates=0
for i=1,600 do
    local nextFrame=facing(i*.001)
    if refreshFacing(last,nextFrame) then last=nextFrame updates+=1 end
    assert(vector.magnitude(last.RightVector-nextFrame.RightVector)<.01001)
end
local v={spriteSize=4}
assert(useDistantFacing(v,200,800) and not useDistantFacing(v,100,800))
assert(not useDistantFacing(v,200,1700))
v.flag=true
assert(not useDistantFacing(v,300,800))
v.flag,v.selected=false,true
assert(not useDistantFacing(v,300,800))
assert(updates<61 and updates>50 and refreshFacing(last,facing(3)))
print("Slow pan facing updates",updates,"of 600")
end
do
${part(view,"local tierScratch =", "local live, liveD")}
math.randomseed(123)
local a={}
local function reference(d,r,c)
    table.clear(a)
    table.move(d,1,#d,1,a)
    table.sort(a)
    return (if r>=#a then math.huge elseif r<=0 then -math.huge else a[r]),
           (if c>=#a then math.huge elseif c<=0 then -math.huge else a[c])
end
for n=0,400 do
    for mode=1,5 do
        local d={}
        for i=1,n do d[i]=if mode==1 then i elseif mode==2 then -i elseif mode==3 then 7 elseif mode==4 then math.random(9) else math.random() end
        local r=math.random(0,60)
        local c=r+math.random(0,250)
        local a,b=reference(d,r,c)
        local x,y=liveCuts(d,r,c)
        assert(a==x and b==y,"tier cutoff mismatch")
    end
end
local d={}
for i=1,4000 do d[i]=math.random() end
local function bench(fn)
    local d=table.clone(d)
    local t=os.clock()
    for i=1,200 do
        d[i],d[2001-i]=d[2001-i],d[i]
        fn(d,64,600)
    end
    return (os.clock()-t)*1000
end
print("2005 tier comparisons passed. Sort and selection ms",bench(reference),bench(liveCuts))
end
local stepCount=0
local function xyzOf(m) return m.px,m.py,m.pz end
${part(bugs,"local GROUP_SIZE =", "-- Moves a grounded")}
${part(bugs,"local function nearestMember", "-- How high a live bug flies")}
local function full(t,x,y,z,r)
    local best
    for _,m in t.members do
        if m.hp<=0 then continue end
        local dx,dy,dz=x-m.px,y-m.py,z-m.pz
        local d=dx*dx+dy*dy+dz*dz
        if d<r then best,r=m,d end
    end
    return best,r
end
math.randomseed(57)
local t
for _,n in {1,20,63,64,65,199,200} do
    t={members={}}
    for j=1,n do
        t.members[j]={rank=j,block=t,live=j%3~=0,hp=1,stats={hp=1+j*7%4},px=j%10*4,py=j%5,pz=j//10*4}
    end
    for k=1,30 do
        stepCount+=1
        for q=1,80 do
            local m=t.members[math.random(n)]
            if k<30 and q%8==0 then
                m.px,m.pz=math.random(-40,80),math.random(-50,100)
                extendSearch(m)
            end
            if q==20 and k<15 then m.hp=0 end
            local x,y,z,r=math.random(-50,80),math.random(10),math.random(-80,120),math.random(1,20000)
            local a,d=full(t,x,y,z,r)
            local b,e=nearestMember(t,x,y,z,r)
            assert(a==b and d==e,"target changed")
            if b then -- a sniper's pick: from the block's list for this tick, and the long way
                local reach=math.random(1,9000)
                local u,ud=toughest(t,x,y,z,reach,b,e)
                local w,wd=toughest({members=t.members},x,y,z,reach,b,e)
                assert(u==w and ud==wd,"sniper's target changed")
            end
        end
    end
end
for j,m in t.members do
    m.hp,m.px,m.py,m.pz=1,j%10*4,0,j//10*4
end
local function bench(fn)
    local start=os.clock()
    local sum=0
    for k=1,300 do
        stepCount+=1
        for i=1,100 do
            local b=fn(t,i%10*4,0,-i//10,10000)
            sum+=b.rank
        end
    end
    return (os.clock()-start)*1000,sum
end
local a,x=bench(full)
local b,y=bench(nearestMember)
assert(x==y)
print("16,800 target comparisons passed. Full scan ms",a,"indexed ms",b)
local BLOCK_NEAR=330
local function cellKey(x,z) return x*100003+z end
${part(bugs,"local volleyCells,", "local pending = nil")}
local v={}
for i=1,5000 do
    local x,z=math.random(-3000,3000),math.random(-3000,3000)
    v[i]={x=x,z=z}
    local key=cellKey(x//BLOCK_NEAR,z//BLOCK_NEAR)
    local c=volleyCells[key] or {}
    volleyCells[key]=c
    c[#c+1]=i
end
for i=-40,40 do
    local a,b={},{}
    selectVolleys(a,v,true,i*66,-i*45)
    selectVolleys(b,v,false,i*66,-i*45)
    assert(#a==#b)
    for j,r in a do assert(r==b[j]) end
end
local sprites, BugView = {}, {bugs={}}
local function mark() error("unexpected selection") end
${part(view,"local function inheritSprite","BugView.bytes = 0")}
local old={id=-1,kind=3,ally=true,flip={},flag={},cell=5,flagCell=7}
local b={synth={-1}}
sprites[old],BugView.bugs[-1]=true,old
local v={kind=4,ally=true,slot=1}
assert(not inheritSprite(v,b) and sprites[old])
v.kind=3
local flip,flag=old.flip,old.flag
assert(inheritSprite(v,b) and v.flip==flip and v.flag==flag and v.cell==5)
assert(sprites[v] and not sprites[old] and not b.synth[1] and not BugView.bugs[-1])
local STALE_BLOCK=35
local Vector3={zero=vector.zero,new=vector.create}
local Surfaces={list={}}
local parts,cframes={},{}
${part(view,"local movingRows =", "local function reconcile")}
${part(view,"local function trackRows", "local function meshFrame")}
local c={id=2,at=0,x=0,z=0,vx=0,vz=0,slideStride=4,minShift=0,rows={{base=vector.zero,part=true}},flags={}}
trackRows(c,0)
slideRows(.1)
slideRows(.2)
assert(not next(rowGroups[6]) and movingRows[c.rows])
c.vx,c.at=10,.2
wakeRows(c.rows,c)
for i=3,6 do slideRows(i/10) end
assert(#parts==1 and math.abs(cframes[1].X-4)<.001)
c.slideStride=1
trackRows(c,.6)
assert(not next(rowGroups[6]) and next(rowGroups[1]))
forgetRows(c.rows)
assert(not next(movingRows) and not next(rowGroups[1]))
return "Volley order, row sleep, wake, reschedule and removal passed"
`;
console.log(...await state.loadstring(code,"sweep",true)());
} finally {state.destroy()}
