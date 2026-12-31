// The background bands round Revelation's mega map: nothing stands on the map, the ships stay off it, the bands lie in order, the sky wall
// has no gaps, and it stays cheap: how many parts, how many of them see-through, and how many move a frame. The hive city has the outline of the world map's, twice the size, and is lit. And a battle's still build.
// npm install --no-save luau-web@1.5.1 && node tools/test-mega-background.mjs
import {run,compile} from './background-stand.mjs'
await compile('src/client/BattleBackground.client.luau')
await compile('src/client/MegaBackground.luau')
await compile('src/client/HiveCity.luau')
await run(`
local half=Vector2.new(30000,26000)
-- the line round the map: closed, always 'out' past it, and facing away
for _,out in {1600,31500} do
 local last=MegaBackground.along(half,out,0).Position
 for i=1,2000 do
  local cf=MegaBackground.along(half,out,i/2000) local p=cf.Position
  local near=vec(math.clamp(p.X,-half.X,half.X),0,math.clamp(p.Z,-half.Y,half.Y))
  assert(math.abs((p-near).Magnitude-out)<1,"out of line at "..i)
  assert(cf.XVector:Dot((p-near).Unit)>.999,"faces away at "..i)
  assert((p-last).Magnitude<(4*(half.X+half.Y)+2*math.pi*out)/2000*1.01,"a jump at "..i) last=p
 end
end
for _,id in {"glasshollow","kesh","cinderveil"} do
 local place=id=="glasshollow" and Vector2.new(-70,-36.6) or id=="kesh" and Vector2.new(-95,33.4) or Vector2.new(95,-51.6)
 local m=Instance.new("Model")
 local step=MegaBackground.build(m,vec(0,5990,0),half,id,place,function() end)
 local n,clear,wall,lights=0,0,{},0
  for _,p in m:GetDescendants() do if p.ClassName=="Part" then
   n+=1 local was=clear if (rawget(p,"Transparency") or 0)>0 then clear+=1 end
   local s,at=size(p)/2,p.Position-vec(0,5990,0)
   assert(p.CastShadow==false and p.CanTouch==false and p.CanCollide==false and p.CanQuery==false,"scenery only")
   assert(math.max(p.Size.X,p.Size.Y,p.Size.Z)<=2048,"a part's limit")
   local to=p.CFrame:PointToObjectSpace(vec(math.clamp(at.X,-half.X,half.X),p.Position.Y,math.clamp(at.Z,-half.Y,half.Y)))
   assert((to.X/s.X)^2+(to.Z/s.Z)^2>=1,id..": something stands on the map at "..at.X..", "..at.Z)
   if rawget(p,"Material")=="Material.Neon" then if clear>was then table.insert(wall,p) else lights+=1 assert(at.Z<-half.Y,"the hive city isn't behind the capital") end end
  end end
 for t=1,300 do
  clock=t*1.3 moves=0 step() assert(moves<=10,'only its ships move')
  for _,p in m:GetChildren() do if p.kids and rawget(p,'Size')==p.Size and p.Size.Z==1.8*400 then local at=p.Position assert(math.abs(at.X)>half.X+360 or math.abs(at.Z)>half.Y+360,'a ship over the map') end end
 end
 -- from the middle, every way out and up meets one pane of the wall
 for a=0,359 do for _,up in {.02,.3,.9} do
  local way,hits=vec(math.cos(math.rad(a+.37)),up,math.sin(math.rad(a+.37))),0
  for _,p in wall do
   local o,d,s=p.CFrame:PointToObjectSpace(vec(0,5990,0)),p.CFrame:VectorToObjectSpace(way),size(p)/2
   local t=-o.X/d.X if t>0 and math.abs(o.Y+d.Y*t)<=s.Y and math.abs(o.Z+d.Z*t)<=s.Z then hits+=1 end
  end
  assert(hits==1,"the sky wall at "..a.." degrees: "..hits.." panes")
 end end
 print(id,n.." parts, "..clear.." see-through, "..lights.." lights")
 assert(n<8500 and clear<450,"too many parts") assert(lights>1500,"a dark city")
 local towers=0 for _,p in m:GetDescendants() do if rawget(p,"MaterialVariant")==HiveCity.MATERIAL then towers+=1 assert(rawget(p,"Material")=="Material.Concrete") end end
 assert(towers>1500,"few skyscrapers: "..towers)
end
do -- the same pile, home for home bigger: how wide and high, in the world map's studs
 local hive=modules.WorldMapView.template().Locations.glasshollow.Hive
 local rng=Random.new(hive:GetAttribute("Seed")) local plan=HiveCity.plan(rng,1600)
 assert(plan.homes==2*hive:GetAttribute("Homes"),"twice the homes")
 local lo,hi,top=1e9,-1e9,0
 HiveCity.pile(function(s,cf) lo,hi,top=math.min(lo,cf.X),math.max(hi,cf.X),math.max(top,cf.Y+s.Y/2) end,plan.homes,rng,function() end)
 local wide,high=(hi-lo)*plan.size/800/(2*1.7*hive:GetAttribute("Radius")),top*plan.size/800/hive:GetAttribute("Height")
 print(string.format("the city against the world map's, over 800: %.2f as wide, %.2f as high",wide,high))
 assert(math.abs(wide-2)<.2 and math.abs(high-2)<.3,"twice the size")
end
local b=Instance.new("Model")
Background.build(b,vec(),function() return Vector2.new(-70,-36.6),Vector2.new(1,0) end,Background.BATTLE,{id="glasshollow",edge=vec(-400,-1,1200),extra=0})(0)
assert(#b:GetDescendants()>5000)
`)
console.log('Passed: the bands lie round the mega map, whole and cheap')
