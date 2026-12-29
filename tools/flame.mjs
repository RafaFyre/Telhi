import {writeFileSync} from "node:fs"

// Boundaries that can yield are timed at resume, never across suspended frames.
export function instrument(source) {
  return `
local profileRoot={name="Server frame",time=0,heap=0,count=0,children={}}
local profileActive,last,mem
local function charge()
 local t,m=os.clock(),gcinfo()
 profileActive.time+=1000*(t-last)
 profileActive.heap+=math.max(0,m-mem)
 last,mem=t,m
end
local function leave(parent,...)
 charge()
 profileActive=parent
 return ...
end
local function trace(name,fn,...)
 if not profileActive then return fn(...) end
 local parent=profileActive
 local child=parent.children[name]
 if not child then
  child={name=name,time=0,heap=0,count=0,children={}}
  parent.children[name]=child
 end
 charge()
 profileActive=child
 child.count+=1
 return leave(parent,fn(...))
end
local function wrap(name,fn)
 return function(...) return trace(name,fn,...) end
end
`+source
    .replace("deliver = deliver,", 'deliver = wrap("deliver",deliver),')
    .replace("for index=1,SECONDS*60+8 do",`
for label,mod in {BugNet=BugNet,Blocks=Blocks,Bugs=Bugs,Flight=Flight,Nav=Nav,Field=Field} do
 for key,fn in mod do
  if type(fn)=="function" and key~="target" and key~="assignBands" and key~="nearestIn" and key~="band" then
   mod[key]=wrap(label.."."..key,fn)
  end
 end
end
advanceMovement=wrap("advanceMovement",advanceMovement)
resumeMovement=wrap("resumeMovement",resumeMovement)
resumeAI=wrap("resumeAI",resumeAI)
fight=wrap("fight",fight)
for index=1,SECONDS*60+8 do
 profileActive=profileRoot
 profileActive.count+=1
 last,mem=os.clock(),gcinfo()`)
    .replace("coroutine.resume(worker)",'trace("Field.target [resume]",coroutine.resume,worker)')
    .replace("coroutine.resume(motionWorker,true)",'trace("move [resume]",coroutine.resume,motionWorker,true)')
    .replace('measure("bands",runBands)','measure("bands",wrap("runBands",runBands))')
    .replace('measure("resolve",finish)','measure("resolve",wrap("finish",finish))')
    .replace('frames[frame]=ms','charge() assert(profileActive==profileRoot) profileActive=nil frames[frame]=ms')
    .replace("table.sort(frames)",`
local rows={}
local function collect(node,prefix)
 local key=prefix..node.name
 table.insert(rows,key.."|"..node.time.."|"..node.heap.."|"..node.count)
 for _,child in node.children do collect(child,key.."/") end
end
collect(profileRoot,"")
table.sort(frames)`)
    .replace('return table.concat(lines,"\\n")','return table.concat(lines,"\\n"),table.concat(rows,"\\n")')
}

export function render(raw,summary){
  const nodes={}
  for(const row of raw.split("\n")){
    const [key,time,heap,count]=row.split("|")
    nodes[key]={key,time:+time,heap:+heap,count:+count,children:[]}
  }
  const root=nodes["Server frame"]
  for(const node of Object.values(nodes)){
    if(node!==root) nodes[node.key.slice(0,node.key.lastIndexOf("/"))].children.push(node)
  }
  function total(n){
    n.self={time:n.time,heap:n.heap}
    for(const c of n.children){
      total(c)
      n.time+=c.time
      n.heap+=c.heap
    }
    n.children.sort((a,b)=>b.time-a.time)
    n.depth=1+Math.max(0,...n.children.map(c=>c.depth))
  }
  total(root)
  console.log(raw)
  console.log(root.time,root.heap,root.depth)

  writeFileSync("Telhi-flame.html",`<!doctype html><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Telhi · Server flame graph</title>
<style>
body{background:#10151c;color:#f4eee3;font:16px/1.5 system-ui;margin:6vw auto;width:90%;max-width:1200px}
header,footer,small{color:#a8bbcc}header{letter-spacing:3px;color:#ffb16c;font-weight:bold}
h1{font-size:clamp(26px,4vw,52px);margin:12px 0}button,select{background:#203044;color:inherit;border:1px solid #49617a;padding:9px;border-radius:5px;cursor:pointer}
#plot{position:relative;height:184px;margin:8px 38px 70px;background:#18212b}
#plot button{position:absolute;height:54px;white-space:pre;line-height:19px;overflow:hidden;color:#221713;font-weight:bold;border:1px solid #10151c;padding:0;border-radius:4px}
#plot button:hover,#plot button:focus{box-shadow:inset 0 0 0 3px white}
#info{min-height:60px;color:#ffd799}footer{border-top:1px solid #34404e;padding-top:18px;margin-top:28px;font-size:14px}
[aria-pressed=true]{background:#fff2cc;color:#18212b}select{max-width:100%}button,select{margin-bottom:4px}#plot button{margin:0}body{margin:3vw auto}</style>
<header>TELHI / SERVER PERFORMANCE</header>
<h1>Server flame graph</h1>
<p>300,000 troops · 6 simulated seconds + 8 drain frames · Luau Web</p>
<button id="time" onclick="change(this.id)">Time · ms</button> <button id="heap" onclick="change(this.id)">Memory · KiB</button> <button id="reset">Reset zoom</button> <select id="pick" aria-label="Zoom to stack"></select>
<p><small>↑ Call depth · instrumented functions</small></p><div id="plot"></div><div id="info"></div>
<small>Hover for inclusive and self values. Click to zoom. Use the menu for narrow frames.</small>
<footer>Each layer shows calls made by the layer below. Width includes measured children. Gaps show self cost, including uninstrumented helpers. Resumed tasks count only while running. Memory sums positive Luau heap changes between measurements. Collection can mask allocations. This excludes retained-size analysis and native memory.<p>Integrated benchmark · Fixed scheduling · Packet checksum disabled · Simulated network writes. Includes instrumentation overhead. Excludes setup, Studio and client rendering.</p>
${summary.split("\n")[0]}</footer>
<script>
const root=${JSON.stringify(root)}, all=[]
const plot=document.querySelector('#plot'),pick=document.querySelector('#pick'),info=document.querySelector('#info')
function index(n){
 all.push(n)
 pick.add(new Option(n.key+' · '+(100*n.time/root.time).toFixed(1)+'%',n.key))
 n.children.forEach(index)
}
index(root)
let metric='time',focusNode=root
const fmt=v=>metric==='time'?v.toFixed(3)+' ms':v.toLocaleString()+' KiB'
function describe(n){
 info.textContent=n.key.replaceAll('/',' › ')+'  ·  '+fmt(n[metric])+' inclusive  ·  '+fmt(n.self[metric])+' self  ·  '+(100*n[metric]/root[metric]).toFixed(2)+'% of total  ·  '+n.count+' calls'
}
function zoom(top){
 focusNode=top
 plot.replaceChildren()
 pick.value=top.key
 describe(top)
 const base=top.key.split('/').length
 plot.style.height=top.depth*54+'px'
 function label(t,x,y){
  const a=document.createElement('small')
  a.textContent=t
  a.style.cssText='position:absolute;white-space:nowrap;left:'+x+';bottom:'+y+'px;transform:translateX(-50%)'
  plot.append(a)
 }
 for(let d=0;d<top.depth;d++)label(base+d,'-20px',54*d+17)
 for(let i=0;i<=4;i++)label(fmt(i*top[metric]/4).replace(/\.000 /,' '),i*25+'%',-28)
 label(metric==='time'?'Elapsed time (ms) →':'Observed heap growth (KiB) →','50%',-55)
 function draw(n,x,d,i){
 if(!n[metric])return
 const b=document.createElement('button'),w=100*n[metric]/top[metric],name=n.key.split('/').pop()
 const colors=metric==='time'?['#ee795c','#ffad62','#ffd37a','#ef9671','#f6bd82']:['#49b6b7','#80dece','#aed7ff','#75bfed','#a4ebce']
 b.style.cssText='bottom:'+54*d+'px;left:'+x+'%;width:'+w+'%;background:'+colors[(d+i)%5]
 b.textContent=name+'\\n'+fmt(n[metric])
 b.title=b.textContent
 b.onfocus=b.onmouseenter=()=>describe(n)
 b.onclick=()=>zoom(n)
 plot.append(b)
 n.children.forEach((c,j)=>{draw(c,x,d+1,j);x+=100*c[metric]/top[metric]})
 }
 draw(top,0,0,0)
}
function change(m){
 metric=m
 for(const k of ['time','heap'])document.getElementById(k).setAttribute('aria-pressed',m===k)
 all.forEach((n,i)=>{
  pick.options[i].text=n.key+' · '+fmt(n[m])
  pick.options[i].disabled=!n[m]
 })
 zoom(focusNode[m]?focusNode:root)
}
pick.onchange=()=>zoom(all[pick.selectedIndex])
document.querySelector('#reset').onclick=()=>zoom(root)
change('time')</script>`)
}
if(import.meta.main){
  for(const k of Object.keys(process.env)) if(k.startsWith("TELHI_")) delete process.env[k]
  Object.assign(process.env,{TELHI_FIXED:"1",TELHI_NO_CHECKSUM:"1",TELHI_POPULATION:"300000",TELHI_FLAME:"1"})
  import("./bench-integrated.mjs")
}



