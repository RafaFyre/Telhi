// Runs the real MenuRig.luau on a stand-in for Roblox's GUI: hover, climb, grab, carry, zoom, reset.
// npm install --no-save luau-web@1.5.1 && node tools/test-menu.mjs [preview.html]   (the preview plays back what it did, with the art)
import fs from 'node:fs'
import {createRequire} from 'node:module'
import {pathToFileURL} from 'node:url'
const {LuauState}=await import(pathToFileURL(createRequire(import.meta.url).resolve('luau-web')))
const state=await LuauState.createAsync()
const root=new URL('../',import.meta.url), read=f=>fs.readFileSync(new URL(f,root),'utf8')
state.loadstring(read('src/client/Menu.client.luau'),'Menu',true) // compiles
// A mode already running keeps its camera: the published tutorial starts on its own server before the menu script gets there.
const aim=read('src/client/Menu.client.luau').split('local camera = workspace.CurrentCamera')[1].split('local gui =')[0]
await state.loadstring(`
for _,mode in {"Tutorial",false} do
 local camera={CameraType="Custom"}
 local player={GetAttribute=function() return mode or nil end}
 local Enum={CameraType={Scriptable="Scriptable"}} local Vector3={new=function() end} local CFrame={lookAt=function() end}
 do ${aim} end
 assert(camera.CameraType==(if mode then "Custom" else "Scriptable"),"the menu takes the camera only when no mode is running")
end`,'menu camera',true)()
state.loadstring(read('src/client/MenuArt.luau'),'MenuArt',true)
const names=fs.readdirSync(new URL('assets/ui/upload-menu/',root)).map(f=>f.slice(0,-4))
const run=state.loadstring(`
local frames={}
local function signal()
 local s={list={},waiting={}}
 function s:Connect(f) table.insert(s.list,f) end
 function s:Wait() table.insert(s.waiting,coroutine.running()) return coroutine.yield() end
 function s:Fire(...)
  local w=s.waiting s.waiting={}
  for _,f in s.list do local ok,e=coroutine.resume(coroutine.create(f),...) if not ok then error(e) end end
  for _,t in w do if coroutine.status(t)=="suspended" then local ok,e=coroutine.resume(t,...) if not ok then error(e) end end end
 end
 return s
end
local Enum=setmetatable({},{__index=function(_,k) return setmetatable({},{__index=function(_,v) return v end}) end})
local Vector2={new=function(x,y) return setmetatable({X=x,Y=y},{__mul=function(a,k) return {X=a.X*k,Y=a.Y*k} end}) end}
local UDim2={new=function(a,b,c,d) return {a,b,c,d} end}
UDim2.fromOffset=function(x,y) return {0,x,0,y} end UDim2.fromScale=function(x,y) return {x,0,y,0} end
local Color3={new=function(r,g,b) return {r*255,g*255,b*255} end,fromRGB=function(r,g,b) return {r,g,b} end}
local events={MouseEnter=1,MouseLeave=1,SelectionGained=1,SelectionLost=1,Activated=1}
local Instance={}
local tweens={}
function Instance.new(class,copy)
 local self={} local p=copy or {ClassName=class,Rotation=0,ZIndex=1,Visible=true,Enabled=true,Position={0,0,0,0},Size={0,0,0,0},BackgroundTransparency=0,BackgroundColor3={163,162,165},Scale=1,AnchorPoint={X=0,Y=0},ImageColor3={255,255,255}}
 p.kids={}
 local sig={}
 local methods={Destroy=function() local k=p.Parent and p.Parent.kids if k then table.remove(k,table.find(k,self)) end end,
  Clone=function() local c=table.clone(p) c.Parent=nil return Instance.new(class,c) end,
  GetPropertyChangedSignal=function(_,k) sig[k]=sig[k] or signal() return sig[k] end}
 return setmetatable(self,{__index=function(_,k) if methods[k] then return methods[k] end if events[k] then sig[k]=sig[k] or signal() return sig[k] end return p[k] end,
  __newindex=function(_,k,v) if k=="Parent" then table.insert(v.kids,self) end p[k]=v end})
end
local TweenInfo={new=function(t,_,_,n) return {t=t,loop=n} end}
local mouse,mouseX=600,0
local gui=Instance.new("ScreenGui") gui.AbsoluteSize={X=1920,Y=1080}
local Render=signal()
local services={GuiService={ReducedMotionEnabled=false,GetGuiInset=function() return {X=0,Y=58} end},RunService={RenderStepped=Render},UserInputService={GetMouseLocation=function() return {X=mouseX,Y=mouse} end},
 TweenService={GetValue=function(_,a,_,d) return if d=="In" then a*a elseif a<.5 then 2*a*a else 1-2*(1-a)^2 end,
  Create=function(_,i,info,goal) return {Play=function() table.insert(tweens,{i=i,info=info,from=i.BackgroundTransparency,to=goal.BackgroundTransparency,t=0}) end} end}}
local game={GetService=function(_,n) return services[n] end}
local task={cancel=function(t) assert(coroutine.status(t)=="suspended") coroutine.close(t) end}
local script={Parent={}}
local function require() return {${names.map(n=>`["${n}"]="${n}"`)}} end
local Rig=(function()
${read('src/client/MenuRig.luau')}
end)()
local function col(c) return string.format("[%d,%d,%d]",c[1],c[2],c[3]) end
local function dump(i)
 local kids,scale={},1
 for _,k in i.kids do if k.ClassName=="UIScale" then scale=k.Scale elseif k.Visible then table.insert(kids,dump(k)) end end
 local a,b=i.Position,i.Size
 return string.format('{"p":[%.4f,%.2f,%.4f,%.2f],"s":[%.4f,%.2f,%.4f,%.2f],"a":[%.1f,%.1f],"r":%.2f,"z":%d,"k":%.4f,"b":%s,"o":%.3f,"i":"%s","ic":%s,"tile":%s,"t":"%s","tc":%s,"c":[%s]}',
  a[1],a[2],a[3],a[4],b[1],b[2],b[3],b[4],i.AnchorPoint.X,i.AnchorPoint.Y,i.Rotation,i.ZIndex,scale,col(i.BackgroundColor3),1-i.BackgroundTransparency,i.Image or "",col(i.ImageColor3),
  i.TileSize and string.format("[%.4f,%.4f]",i.TileSize[1],i.TileSize[3]) or "null",(string.gsub(i.Text or "","\\n"," ")),col(i.TextColor3 or {0,0,0}),table.concat(kids,","))
end
local function step(n)
 for _=1,n do
  for j=#tweens,1,-1 do local w=tweens[j] w.t+=1/30 local a=w.t/w.info.t
   if w.info.loop then a=1-math.abs(a%2-1) elseif a>=1 then a=1 table.remove(tweens,j) end
   w.i.BackgroundTransparency=w.from+(w.to-w.from)*a end
  Render:Fire(1/30)
  table.insert(frames,"["..dump(gui.kids[1])..","..dump(gui.kids[2])..","..dump(gui.kids[3]).."]")
 end
end
local taken={}
local function hang(locked) for i,t in {"Onslaught","Quick Match","Campaign","Fungal Incursion","Revelation","Proving Grounds","Tutorial"} do
 Rig.board(t,not locked or i==7,locked and i==7,function() table.insert(taken,t) end) end end
Rig.build(gui) hang(false)
Rig.small("SETTINGS",354,function() table.insert(taken,"settings") end) Rig.small("CREDITS",134,function() end)
local function near(a,b,why) assert(math.abs(a-b)<.6,why..": "..a.." is not "..b) end
local stage=gui.kids[2]
local function find(name,n) for _,k in stage.kids do if k.Name==name then n=(n or 1)-1 if n==0 then return k end end end end
local gear,wire,claw,board=find("gear-heavy-small"),find("steel-cable-thick"),find("claw-2-base-short"),find("menu-board-4")

mouse=900 step(25) local y0,turn=claw.Position[4],gear.Rotation near(y0,900,"follows the pointer down")
mouse=420 step(25) near(claw.Position[4],420,"and up")
assert(gear.Rotation>turn,"climbing turns the gears clockwise")
near(math.rad(gear.Rotation-turn)*192*.17,y0-claw.Position[4],"the gear rolls on the wire without slipping")
near(find("gear-heavy-small",2).Rotation,gear.Rotation,"the other gear, on the same side, turns with it")
near(find("gear-heavy-small",2).Position[2],gear.Position[2],"one gear above the other")
mouse,mouseX=700,1274 step(30) near(wire.Position[2],1500,"the wire follows the pointer along the girder, the jaws just right of it")
near(find("billboard-square-small",2).Position[2],1500,"with its bracket") near(claw.Position[2],1500-95,"and the claw")
mouseX=1919 step(30) near(wire.Position[2],1860,"stops short of the edge")
board.MouseEnter:Fire() step(30) near(wire.Position[2],880,"comes back to reach for a board") board.MouseLeave:Fire() step(30) near(wire.Position[2],1860,"and off again")
board.Activated:Fire() step(32) near(board.Position[2],474,"a click from across the screen still grabs it") Rig.reset() -- as a tap does, with no hover first
mouseX=300 step(30) near(wire.Position[2],880,"stops short of the boards")
mouse=5 step(20) near(claw.Position[4],350,"stops under the girder")
local rest=claw.Position[2]
board.MouseEnter:Fire() step(25)
near(claw.Position[4],board.Position[4],"lines up with the board") near(rest-claw.Position[2],90,"reaches for it")
near(board.Position[2],374,"without touching it")
board.Activated:Fire() find("menu-board-1").Activated:Fire() -- a second click is ignored
local x0=wire.Position[2] step(13) assert(claw.Position[2]<rest-130,"grips it") step(9)
near(board.Position[2],474,"pulls it off the pole") near(wire.Position[2],x0,"before the wire moves")
step(20) near(board.Position[2],960,"carries it to the middle") near(board.Position[4],540,"and up")
assert(board.ZIndex==20) near(wire.Position[2]-x0,960-474,"the wire goes with it") assert(#taken==0)
step(18) assert(#taken==1 and taken[1]=="Fungal Incursion")
local zoom for _,k in board.kids do if k.ClassName=="UIScale" then zoom=k end end
assert(408*zoom.Scale>1920 and 100*zoom.Scale>1080,"fills the screen") near(gui.kids[3].BackgroundTransparency,0,"black")
mouse=1000 step(6) near(board.Position[4],540,"stays put in the dark")
find("menu-board-2").Activated:Fire() step(6) assert(#taken==1,"buttons are dead in the dark")
Rig.reset() step(20) near(board.Position[2],374,"hung back") near(wire.Position[2],880,"wire back") near(zoom.Scale,1,"size back")
-- interrupted half way, then the other direction
local top=find("menu-board-1") top.MouseEnter:Fire() step(12) top.Activated:Fire() step(20) Rig.reset() step(10) assert(#taken==1) near(top.Position[2],374,"reset stops a grab")
-- a campaign takes the screen on the way
top.Activated:Fire() step(20) gui.Enabled=false step(50) assert(#taken==1,"doesn't start a mode under a campaign") gui.Enabled=true
Rig.clear() assert(not find("menu-board-1")) hang(true)
find("menu-board-1").Activated:Fire() step(20) assert(find("menu-board-1").Position[2]==374,"locked boards stay up")
services.GuiService.ReducedMotionEnabled=true find("menu-board-2",2).Activated:Fire() step(18) assert(taken[2]=="Tutorial" and find("menu-board-2",2).Position[2]==374) -- the seventh board shares the second's picture
-- Screens of all sizes: clear of Roblox's buttons, nothing off the bottom, and carried to the true middle.
services.GuiService.ReducedMotionEnabled=false Rig.clear() hang(false)
local shown=#frames
for _,s in {{1920,1080},{1582,662},{1024,768},{800,360},{3840,1080}} do
 gui.AbsoluteSize={X=s[1],Y=s[2]} gui:GetPropertyChangedSignal("AbsoluteSize"):Fire()
 local u=0 for _,k in stage.kids do if k.ClassName=="UIScale" then u=k.Scale end end
 local function onScreen(y) return stage.Position[4]+y*u end
 local size=s[1].."x"..s[2]
 assert(onScreen(find("menu-title").Position[4]-118)>=66,size..": title under Roblox's buttons")
 assert(onScreen(find("menu-board-2",2).Position[4]+50)<=s[2],size..": last board on screen")
 assert(onScreen(wire.Position[4]-wire.Size[4]/2)<=0 and onScreen(wire.Position[4]+wire.Size[4]/2)>=s[2],size..": wire runs edge to edge")
 near(stage.Size[4]*u+stage.Position[4],s[2],size..": stage ends at the bottom")
 mouse=s[2]*.7 step(30) near(onScreen(claw.Position[4]),mouse,size..": claw level with the pointer")
 find("menu-board-2").Activated:Fire() for _=1,60 do step(1) if find("menu-board-2").ZIndex==20 then break end end
 near(onScreen(find("menu-board-2").Position[4]),s[2]/2,size..": carried to the middle") Rig.reset()
end
while #frames>shown do table.remove(frames) end -- the preview is drawn at one size
return "["..table.concat(frames,",").."]"
`,'menu test',true)
const [frames]=await run()
console.log('Passed: climb, gears, reach, grab, carry, zoom, reset, interrupt, locked boards, reduced motion, screen sizes')
if(process.argv[2]){
 const art=Object.fromEntries(names.map(n=>[n,'data:image/png;base64,'+fs.readFileSync(new URL(`assets/ui/upload-menu/${n}.png`,root)).toString('base64')]))
 fs.writeFileSync(process.argv[2],`<!doctype html><meta charset=utf-8><title>Main menu playback</title><style>body{margin:0;background:#000;overflow:hidden}.f{position:absolute;width:1920px;height:1080px;overflow:hidden;transform-origin:0 0}.f div{position:absolute;white-space:nowrap}.f span{position:absolute;inset:0;display:flex;align-items:center;justify-content:center;font-family:'Segoe UI',sans-serif;font-weight:800}
${names.map(n=>`.${n}{background-image:url(${art[n]})}`).join('\n')}</style><body><script>
const F=${frames};
const pc=(s,o)=>'calc('+s*100+'% + '+o+'px)';
const node=(n,W,H)=>{const w=n.s[0]*W+n.s[1],h=n.s[2]*H+n.s[3],[r,g,b]=n.b,dim=n.ic[0]/255;
return '<div class="'+n.i+'" style="left:'+pc(n.p[0],n.p[1])+';top:'+pc(n.p[2],n.p[3])+';width:'+w+'px;height:'+h+'px;z-index:'+n.z+';transform-origin:'+n.a[0]*100+'% '+n.a[1]*100+'%;transform:translate('+-n.a[0]*100+'%,'+-n.a[1]*100+'%) rotate('+n.r+'deg) scale('+n.k+');background-color:rgba('+r+','+g+','+b+','+n.o+');background-size:'+(n.tile?n.tile[0]*100+'% '+n.tile[1]*100+'%':'100% 100%')+(dim<1?';filter:brightness('+dim+')':'')+'">'+(n.t?'<span style="font-size:'+Math.min(h*.8,w/n.t.length*1.6)+'px;color:rgb('+n.tc+')">'+n.t+'</span>':'')+n.c.map(c=>node(c,w,h)).join('')+'</div>'};
const show=i=>F[i].map(n=>node(n,1920,1080)).join('');
const q=location.hash.slice(1);
if(q){const L=q.split(','),k=innerWidth/2/1920;document.body.innerHTML=L.map((i,j)=>'<div class=f style="transform:translate('+(j%2)*innerWidth/2+'px,'+Math.floor(j/2)*1080*k+'px) scale('+k+')">'+show(+i)+'</div>').join('')}
else{document.body.innerHTML='<div class=f></div>';const e=document.body.firstChild,t0=performance.now();(function go(){e.style.transform='scale('+innerWidth/1920+')';e.innerHTML=show(Math.floor((performance.now()-t0)/1000*30)%F.length);requestAnimationFrame(go)})()}
</script>`)
}
state.destroy()
