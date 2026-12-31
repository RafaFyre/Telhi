// The mega map's ways (Nav.wide): among its real cover and forts everyone gets where he's going, never through one, blocks with room for their flanks, in no time;
// and inside a fort's walls by its gate. node tools/test-nav-wide.mjs
import {stand} from './battle-stand.mjs'
console.log((await stand(`
local Nav,L=req("Nav"),req("MegaLayout") local layout=L.new(7)
Nav.away(true) Nav.wide(L.WIDTH,L.DEPTH) local list={}
for front=1,3 do for sector=1,3 do for _,c in L.cover(layout,7,front,sector) do table.insert(list,{cf=CFrame.new(c.x,0,c.z)*CFrame.Angles(0,c.turn,0),size=c.size}) end end end
for _,f in layout.forts do table.insert(list,{cf=CFrame.new(f.x,0,f.z),size=L.FORTS[f.kind],fort=true}) end
local t=cpu() local kept=Nav.stand(list) local build=cpu()-t
local near={} for i,b in list do local r=(b.size.X^2+b.size.Z^2)^.5/2 for gx=(b.cf.X-r)//400,(b.cf.X+r)//400 do for gz=(b.cf.Z-r)//400,(b.cf.Z+r)//400 do local k=gx*1000+gz near[k]=near[k] or {} table.insert(near[k],i) end end end
local function inside(x,z) for _,i in near[x//400*1000+z//400] or {} do local b=list[i] local p=b.cf:PointToObjectSpace(Vector3.new(x,0,z)) if math.abs(p.X)<b.size.X/2 and math.abs(p.Z)<b.size.Z/2 then return i end end return nil end
local rng=Random.new(5) local worst,sum,trips,all=0,0,0,0
for n=1,60 do
 local side=if n%2==0 then Nav.HALF else 0
 local ax,az=Nav.free(rng:NextNumber(-29000,29000),rng:NextNumber(-6000,25000),side) local a=rng:NextNumber(0,6.28) local far=rng:NextNumber(300,6000)
 local bx,bz=Nav.free(math.clamp(ax+math.cos(a)*far,-29000,29000),math.clamp(az+math.sin(a)*far,-6000,25000),side)
 assert(not Nav.blocked(ax,az) and not inside(ax,az),"free isn't")
 local c,x,z,steps,gone={side=side},ax,az,0,0
 while (x-bx)^2+(z-bz)^2>1 and steps<4000 do t=cpu() local nx,nz=Nav.along(c,x,z,bx,bz,6) t=cpu()-t worst=math.max(worst,t) sum+=t steps+=1 gone+=((nx-x)^2+(nz-z)^2)^.5
  assert(not Nav.blocked(nx,nz),"into a wall at "..nx..","..nz) if steps%5==0 then assert(not inside(nx,nz),"through a building") end x,z=nx,nz end
 assert(steps<4000,"never got there: "..n.." "..((x-bx)^2+(z-bz)^2)^.5) local straight=((ax-bx)^2+(az-bz)^2)^.5 assert(gone<straight*1.5+400,"a long way round: "..gone.." for "..straight) trips+=1 all+=steps end
-- a division's way keeps to the open between the forts
for _,f in layout.forts do if f.kind=="huge" then local w=assert(Nav.path(f.x+50,f.z+3000,f.x,f.z-3000,nil,520,true)) assert(#w>=4) local px,pz=f.x+50,f.z+3000
 for i=1,#w,2 do for s=0,1,.02 do local x,z=px+(w[i]-px)*s,pz+(w[i+1]-pz)*s assert(math.max(math.abs(x-f.x),math.abs(z-f.z))>690+500,"through the fort") end px,pz=w[i],w[i+1] end end end
-- a fort with walls and a gate: in by the gate, and past it as if it were solid
local fort for i,b in list do if b.fort and b.size.X==464 then fort=kept[i] break end end local fx,fz=fort.x,fort.z
local function wall(x,z,w,d) return {cf=CFrame.new(fx+x,0,fz+z),size=Vector3.new(w,40,d)} end
Nav.room(fort,{wall(0,-200,400,10),wall(-200,0,10,400),wall(200,0,10,400),wall(-120,200,160,10),wall(120,200,160,10),wall(0,60,100,10)})
assert(not Nav.blocked(fx,fz) and Nav.blocked(fx,fz-200) and not Nav.blocked(fx,fz+200),"its yard is open, and its gate")
local w=assert(Nav.path(fx,fz-600,fx,fz),"no way in") local px,pz=fx,fz-600 for i=1,#w,2 do for s=0,1,.005 do assert(not Nav.blocked(px+(w[i]-px)*s,pz+(w[i+1]-pz)*s),"through its wall") end px,pz=w[i],w[i+1] end
w=assert(Nav.path(fx,fz,fx+90,fz-700),"no way out") px,pz=fx,fz for i=1,#w,2 do for s=0,1,.005 do assert(not Nav.blocked(px+(w[i]-px)*s,pz+(w[i+1]-pz)*s),"out through its wall") end px,pz=w[i],w[i+1] end
w=Nav.path(fx,fz-600,fx,fz+600) px,pz=fx,fz-600 for i=1,#w,2 do for s=0,1,.01 do local x,z=px+(w[i]-px)*s,pz+(w[i+1]-pz)*s assert(math.max(math.abs(x-fx),math.abs(z-fz))>231,"across its yard") end px,pz=w[i],w[i+1] end
-- taken away again; and the battle map comes back
fort.gone=true Nav.changed() assert(not Nav.blocked(fx,fz-200) and Nav.clear(fx,fz-300,fx,fz+300)) Nav.away(false) assert(not Nav.blocked(list[1].cf.X,list[1].cf.Z))
return string.format("nav-wide: %d boxes in %.0f ms; %d walks, none through a building, a step %.3f ms, at worst %.1f",#list,build*1000,trips,sum/all*1000,worst*1000)
`,'nav-wide'))[0]);process.exit()
