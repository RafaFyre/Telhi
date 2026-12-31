// The last step of building the ants, the bees, the Beetle, the Roach, Kett and Mereum (Rafa, 2026-12-27), on their game models:
//   eyes: the Bee's, the standard, straight from Bee.rbxmx: eyeball, pupil and the lid that rolls down over it. They stay where the ant's own were, so the
//         helmets still fit, and the lids keep the ant's color.
//   arms: in one piece, hand and all, in place of sticks with a ball for a hand: the Major's upper arms and fists, the Beetle's open hands on arms that hold
//         nothing. All uploaded already. Those who swing weapons have a separate right hand. The build scripts keep the sticks, which the armor is cut to.
//   capes: the Giant Rabbit's own, and the Super Major's and Flea Blademaster's down to their ankles (Rafa, 2026-12-30). Cape.luau makes them flow.
// Usage: node tools/finish-bugs.mjs    after any script that builds one of these models (build-ant.py, build-ant-major.py, build-ant-captain.py, build-bee-game.py, build-roach-game.py, build-kett.py, build-mereum.py, build-minibosses.py). Running it twice changes nothing.
import fs from 'node:fs'
import assert from 'node:assert'
const file=n=>new URL(`../src/shared/Models/Bugs/${n}.rbxmx`,import.meta.url)
// How many times the bee's: an ant's head is as big as a bee's, the Major's and the Beetle's eyes are a little bigger, as they were.
const WEARERS={Ant:1,'Ant Banner Bearer':1,'Ant Captain':1,'Ant Major':1.08,Beetle:1.04,'../Heroes/kett':1.04}
function write(path,text){ // Rojo holds a file open for a moment as it reads it
 if(fs.readFileSync(path,'utf8')===text)return
 for(let tries=0;;tries++)try{return fs.writeFileSync(path,text)}catch(e){if(e.code!=='UNKNOWN'&&e.code!=='EBUSY'||tries>40)throw e;Atomics.wait(new Int32Array(new SharedArrayBuffer(4)),0,0,250)}
}
const AXES=['X','Y','Z'],TURN=[0,1,2].flatMap(i=>[0,1,2].map(j=>`R${i}${j}`))

function items(s){ // every Item: its name, where it starts and ends
 const out=[],open=[]
 for(const m of s.matchAll(/<Item\b[^>]*>|<\/Item>/g)){
  if(m[0]!=='</Item>'){const it={start:m.index,name:/name="Name">([^<]*)</.exec(s.slice(m.index,m.index+4000))[1]};open.push(it);out.push(it)}
  else open.pop().end=m.index+m[0].length
 }
 assert(!open.length)
 return out
}
const inHead=s=>{const all=items(s),head=all.filter(i=>i.name==='Head');assert.equal(head.length,1);return [head[0],all.filter(i=>i.start>head[0].start&&i.end<head[0].end)]}
const num=(x,t)=>+new RegExp(`<${t}>([^<]*)</${t}>`).exec(x)[1] // the first: a part's own CFrame comes before those in it
const at=x=>AXES.map(t=>num(x,t)),turn=x=>TURN.map(t=>num(x,t))
const set=(x,t,v)=>x.replace(new RegExp(`<${t}>[^<]*</${t}>`),`<${t}>${v.toFixed(7)}</${t}>`)
const mul=(a,b)=>[0,1,2].flatMap(i=>[0,1,2].map(j=>a[i*3]*b[j]+a[i*3+1]*b[3+j]+a[i*3+2]*b[6+j]))
const by=(r,v)=>[0,1,2].map(i=>r[i*3]*v[0]+r[i*3+1]*v[1]+r[i*3+2]*v[2])
const side=x=>num(x,'X')>0?1:-1
const isEye=n=>n==='Eye'||n==='Pupil'||/^(Right|Left) Eyelid$/.test(n)

const bee=fs.readFileSync(file('Bee'),'utf8'),[,kids]=inHead(bee)
const parts=kids.filter(i=>isEye(i.name)).map(i=>({name:i.name,xml:bee.slice(i.start,i.end)}))
assert.equal(parts.length,6)
for(const [name,size] of Object.entries(WEARERS)){
 let s=fs.readFileSync(file(name),'utf8')
 const [head,inside]=inHead(s),lean=turn(s.slice(head.start,head.end))
 const old=inside.filter(i=>isEye(i.name)).map(i=>({...i,xml:s.slice(i.start,i.end)}))
 assert.equal(old.length,6,name)
 for(const o of old.reverse()){ // from the last, so the others stay where they are
  const spot=at(old.find(e=>e.name==='Eye'&&side(e.xml)===side(o.xml)).xml)
  const own=parts.find(p=>p.name===o.name&&side(p.xml)===side(o.xml)),eye=at(parts.find(p=>p.name==='Eye'&&side(p.xml)===side(o.xml)).xml)
  let x=own.xml
  const off=by(lean,at(x).map((v,i)=>(v-eye[i])*size)),r=mul(lean,turn(x))
  AXES.forEach((t,i)=>x=set(x,t,spot[i]+off[i]))
  TURN.forEach((t,i)=>x=set(x,t,r[i]))
  x=x.replace(/(<Vector3 name="size">)(.*?)(<\/Vector3>)/,(_,a,v,b)=>a+v.replace(/[\d.]+(?=<)/g,n=>(n*size).toFixed(5))+b)
  if(own.name.endsWith('Eyelid')){
   x=x.replace(/(name="Color3uint8">)\d+/,(_,a)=>a+/name="Color3uint8">(\d+)/.exec(o.xml)[1])
   // the lid's hinge: the eye's middle, in the lid's own space
   x=x.replace(/(>Joint<.*?<Y>)([^<]*)/s,(_,a,y)=>a+(y*size).toFixed(6))
  }
  s=s.slice(0,o.start)+x+s.slice(o.end)
 }
 write(file(name),s)
 console.log(name+': the bee\'s eyes')
}

// --- the arms. A molded one hangs down its own -Y from its Joint
const T=r=>[0,3,6,1,4,7,2,5,8].map(i=>r[i]) // turned back
const add=(a,b,k=1)=>a.map((v,i)=>v+b[i]*k),dot=(a,b)=>a.reduce((n,v,i)=>n+v*b[i],0),len=a=>Math.sqrt(dot(a,a)),unit=a=>a.map(v=>v/len(a))
const cross=(a,b)=>[a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]]
const sizeOf=x=>at(/<Vector3 name="size">.*?<\/Vector3>/s.exec(x)[0])
const mold=(from,name)=>{const s=fs.readFileSync(file(from),'utf8'),x=items(s).filter(i=>i.name===name).map(i=>s.slice(i.start,i.end)).sort((a,b)=>sizeOf(b)[1]-sizeOf(a)[1])[0] // the biggest of that name
 return {props:/<Properties>.*?<\/Properties>/s.exec(x)[0],size:sizeOf(x),joint:x.includes('>Joint<')?at(/>Joint<.*/s.exec(x)[0]):null}} // (a hand has none)
const UPPER=mold('Beetle','WeaponArm'),MAJOR='../../../../assets/models/ant-major/Ant Major',FIST={1:mold(MAJOR,'WeaponForearm'),[-1]:mold(MAJOR,'Forearm')},OPEN={1:mold('../../../../assets/models/beetle/Beetle','WeaponForearm'),[-1]:mold('Beetle','Forearm')}
const PALM=0.82 // how far down a molded forearm its fist is: Gear.luau's FIST
assert(fs.readFileSync(new URL('../src/shared/Gear.luau',import.meta.url),'utf8').includes('local FIST = '+PALM+' '))
const WIDE={upper:1.36,fore:1.22,guard:1},FURRY={upper:1.05,fore:1.1,fluff:1.35},LANKY={upper:1.36,fore:1.8,over:0.13},ROYAL={upper:1.25,fore:1.5,over:0.1,cuff:{size:[0.22,0.56,0.56],fist:0.74,open:0.8}} // how many times the stick's: as thick as goes in the sleeves (guard: in the Captain's steel arm guards; FURRY: under a bee's fur, which is fluffed out that much over his forearm; LANKY and ROYAL: the Roach's and Mereum's, so long that their hands would be narrow; cuff: his gold ones, and how far up from the middle of the hand)
const LOW={Arm:'Forearm',WeaponArm:'WeaponForearm',FlagArm:'FlagForearm'}
const frame=(p,r)=>AXES.map((t,i)=>`<${t}>${p[i].toFixed(6)}</${t}>`).join('')+TURN.map((t,i)=>`<${t}>${r[i].toFixed(7)}</${t}>`).join('')
const spot=(name,p)=>`<Item class="Attachment"><Properties><string name="Name">${name}</string><CoordinateFrame name="CFrame">${frame(p,[1,0,0,0,1,0,0,0,1])}</CoordinateFrame></Properties></Item>`

function arms(s,name){ // -> the model with them, and how each part moved: [{name, was, now}] in the file's order
 const all=items(s),inside=(o,n)=>all.filter(i=>i.start>o.start&&i.end<o.end&&(!n||i.name===n)),xml=i=>s.slice(i.start,i.end)
 const moved=[],edits=[]
 const staff=all.find(i=>i.name==='Weapon'),gripping=staff?inside(staff,'Hand')[0]:null // Mereum's right hand was part of his scepter
 for(const up of all.filter(i=>LOW[i.name]&&i.name in LOW&&!inside(all.find(l=>l.name===LOW[i.name]&&l.start>i.start),'Palm').length&&(inside(all.find(l=>l.name===LOW[i.name]&&l.start>i.start),'Hand').length||i.name==='WeaponArm'&&gripping))){
  const wide=inside(up,'Fur').length?FURRY:name==='Roach'?LANKY:name==='../Heroes/mereum'?ROYAL:WIDE
  const X=xml(up),side=Math.sign(num(X,'X'))
  const low=all.find(i=>i.name===LOW[up.name]&&i.start>up.start),L=xml(low),scepter=up.name==='WeaponArm'&&gripping,fingers=inside(scepter?staff:low,'Finger'),knob=scepter||inside(low,'Hand')[0]
  const end=(x,to,far)=>{const c=at(x),r=turn(x),h=sizeOf(x)[0]/2,e=[1,-1].map(k=>add(c,[r[0],r[3],r[6]],h*k)).sort((a,b)=>len(add(a,to,-1))-len(add(b,to,-1)));return e[far?1:0]}
  const elbow=end(X,at(L)),shoulder=end(X,at(L),true)
  // his thumb: up the pole or to the hammer's head if he was built holding one, else as it was
  const pole=scepter?staff:all.find(i=>i.name==='Pole'),head=all.find(i=>i.name==='HammerHead'),grip=all.find(i=>i.name==='HammerGrip')
  const held=up.name==='FlagArm'||scepter?[turn(xml(pole))].map(r=>[r[0],r[3],r[6]]).map(d=>d.map(v=>v*Math.sign(d[1])))[0]:up.name==='WeaponArm'&&head?add(at(xml(head)),at(xml(grip)),-1):null
  let hand=at(xml(knob))
  if(up.name==='FlagArm'||scepter){const off=add(at(xml(pole)),hand,-1);hand=add(hand,add(off,held,-dot(off,held)),scepter?1:0.45)} // the old fingers reached round the pole: the fist itself closes on it
  const thumb=held??add(at(xml(fingers[fingers.length*2/3])),hand,-1)
  const highest=!all.some(i=>LOW[i.name]&&Math.sign(num(xml(i),'X'))===side&&num(xml(i),'Y')>num(X,'Y')+0.1)
  const ring=(x,p,way)=>{const y=unit(cross([0,0,1],way)),z=cross(way,y),r=[way[0],y[0],z[0],way[1],y[1],z[1],way[2],y[2],z[2]] // a cuff round the wrist
   return x.replace(/<CoordinateFrame.*?<\/CoordinateFrame>/s,`<CoordinateFrame name="CFrame">${frame(p,r)}</CoordinateFrame>`).replace(/<Vector3 name="size">.*?<\/Vector3>/s,'<Vector3 name="size">'+AXES.map((t,i)=>`<${t}>${wide.cuff.size[i]}</${t}>`).join('')+'</Vector3>')}
  const put=(old,m,a,b,over,thick,palm)=>{ // from a to b; over: how far its rounded top goes past a
   const down=unit(add(b,a,-1)),y=down.map(v=>-v),t=unit(add(thumb,down,-dot(thumb,down))),x=t.map(v=>v*side),z=cross(x,y) // an imported mesh is half a turn about Y, so its thumb is on its +X on the right
   const r=[x[0],y[0],z[0],x[1],y[1],z[1],x[2],y[2],z[2]]
   const tall=len(add(b,a,-1))+over+(palm?0:over),size=[thick[0],tall,thick[1]],k=size.map((v,i)=>v/m.size[i])
   const jy=tall/2-over,jx=m.joint[0]*k[0],jz=m.joint[2]*k[2],p=add(a,by(r,[jx,jy,jz]),-1)
   let props=m.props.replace(/(name="Name">)[^<]*/,(_,q)=>q+old.name).replace(/<CoordinateFrame.*?<\/CoordinateFrame>/s,`<CoordinateFrame name="CFrame">${frame(p,r)}</CoordinateFrame>`)
    .replace(/<Vector3 name="size">.*?<\/Vector3>/s,'<Vector3 name="size">'+AXES.map((t,i)=>`<${t}>${size[i].toFixed(5)}</${t}>`).join('')+'</Vector3>')
   for(const tag of [/name="Color3uint8">\d+/,/name="Material">\d+/])props=props.replace(tag,tag.exec(xml(palm?knob:old))[0]) // (a bee's hands are black, and so is the arm in its fur)
   const kids=inside(old).filter(i=>!['Hand','Finger','Mesh'].includes(i.name)&&!inside(old).some(o=>o.start<i.start&&o.end>i.end)).map(i=>palm&&(i.name==='Fur'||i.name==='Stripe')?xml(i).replace(/(<Vector3 name="size"><X>)([^<]*)(<.*?<Z>)([^<]*)/s,(_,a,x,b,z)=>a+(x*FURRY.fluff).toFixed(5)+b+(z*FURRY.fluff).toFixed(5)):i.name==='Cuff'?ring(xml(i),add(b,down,-wide.cuff[m===FIST[side]?'fist':'open']-(tall-over-palm)),down):xml(i)).join('')
   moved.push({name:old.name,start:old.start,was:{p:at(xml(old)),r:turn(xml(old))},now:{p,r}})
   edits.push([old,/^<Item[^>]*>/.exec(xml(old))[0].replace('"Part"','"MeshPart"')+props+spot('Joint',[jx,jy,jz])+(palm?spot('Tip',[jx,jy-palm,jz]):'')+kids+'</Item>'])
  }
  const thick=sizeOf(X)[1]*wide.upper
  put(up,UPPER,shoulder,elbow,0.07,[thick,thick])
  const reach=len(add(hand,elbow,-1)),fist=highest&&name!=='Roach'||up.name!=='Arm',m=(fist?FIST:OPEN)[side],w=sizeOf(L)[1]*(inside(low,'Armor').length?WIDE.guard:wide.fore)/(0.84*(fist?1.2:1)) // (the forearm is 0.84 thick in the mold, and the Major wears it 1.2 times as big)
  const long=fist?reach/PALM:reach+(fingers.length===3?sizeOf(xml(fingers[0]))[0]*0.94:0.69),way=unit(add(hand,elbow,-1))
  put(low,m,elbow,add(elbow,way,long),wide.over??0.03,[m.size[0]*w,m.size[2]*w],reach)
  if(scepter)for(const i of [knob,...fingers])edits.push([i,''])
 }
 for(const [o,x] of edits.sort((a,b)=>b[0].start-a[0].start))s=s.slice(0,o.start)+x+s.slice(o.end)
 return [s,moved.sort((a,b)=>a.start-b.start)]
}
let captain=[]
for(const name of ['Ant','Ant Banner Bearer','Ant Captain','Bee','Bee Banner Bearer','Roach','../Heroes/mereum']){
 const was=fs.readFileSync(file(name),'utf8'),[now,moved]=arms(was,name)
 if(!moved.length)continue
 assert.equal(moved.length,8,name)
 const left=items(now)
 assert(!left.some(i=>i.name==='Hand'||i.name==='Finger'))
 write(file(name),now)
 if(name==='Ant Captain')captain=moved
 console.log(name+': arms in one piece')
}

// The right hands of those who swing weapons: a fist of its own (the Rabbit Berserker's, uploaded), so it turns at the wrist with the weapon, on a plain
// forearm (the upper arm's mold). That fist is an open cup at the wrist, under the rabbit's sleeve: a ball fills its palm.
const beetle=fs.readFileSync(file('Beetle'),'utf8'),ankle=items(beetle).find(i=>i.name==='Ankle')
const BALL=/<Properties>.*?<\/Properties>/s.exec(beetle.slice(ankle.start,ankle.end))[0],RABBIT=mold('Rabbit Berserker','Hand')
const mesh=x=>'<Item class="MeshPart">'+x
const xyz=v=>AXES.map((t,i)=>`<${t}>${v[i].toFixed(5)}</${t}>`).join('')
const colored=(color,name,props,p,r,size)=>props.replace(/(name="Name">)[^<]*/,(_,a)=>a+name).replace(/<CoordinateFrame.*?<\/CoordinateFrame>/s,`<CoordinateFrame name="CFrame">${frame(p,r)}</CoordinateFrame>`)
  .replace(/<Vector3 name="size">.*?<\/Vector3>/s,`<Vector3 name="size">${xyz(size)}</Vector3>`).replace(/name="Color3uint8">\d+/,color)
const fistOf=from=>UPPER.props.replace(/<url>[^<]*<\/url>/,/<url>[^<]*<\/url>/.exec(from.props)[0]).replace(/(<Vector3 name="InitialSize">).*?(<\/Vector3>)/s,(_,a,b)=>a+xyz(from.size)+b)
for(const name of ['Beetle','Ant','Ant Major','Ant Captain']){
 const s=fs.readFileSync(file(name),'utf8'),all=items(s),it=all.find(i=>i.name==='WeaponForearm'),old=s.slice(it.start,it.end)
 if(old.includes('>Palm<'))continue
 const r=turn(old),z=sizeOf(old),j=at(/>Joint<.*/s.exec(old)[0]),elbow=add(at(old),by(r,j)),color=/name="Color3uint8">\d+/.exec(old)[0]
 // reach: how far his fist is from the elbow; k: how many times the Beetle's it is; over: how far the forearm's rounded top goes past the elbow
 const {reach,k,thick,over}=name==='Beetle'?{reach:1.5,k:1,thick:0.9,over:0.42}:{reach:(j[1]+z[1]/2)*PALM,k:(z[0]/1.045+z[1]/2.281)/2,thick:z[0]*0.86,over:z[1]/2-j[1]}
 const part=(...a)=>colored(color,...a)
 const tall=reach-0.2*k+over,joint=[0,tall/2-over,0],fore=add(elbow,by(r,joint),-1)
 let fist=add(elbow,by(r,[0,-reach,0])),big=k
 let q=r // the Captain is built holding his hammer: his fist closes round its handle, 1.7 times as big (as round the Knife: Gear.luau), and the handle is slimmer
 const head=all.find(i=>i.name==='HammerHead'),grip=all.find(i=>i.name==='HammerGrip')
 if(head){
  const x=unit(add(at(s.slice(head.start,head.end)),at(s.slice(grip.start,grip.end)),-1)),y0=[r[1],r[4],r[7]],y=unit(add(y0,x,-dot(x,y0))),w=cross(x,y)
  const off=add(at(s.slice(grip.start,grip.end)),fist,-1);fist=add(fist,add(off,x,-dot(off,x)));big*=1.7
  q=[x[0],y[0],w[0],x[1],y[1],w[1],x[2],y[2],w[2]]
 }
 const palm=add(fist,by(q,[0,0.15*big,0.05*big]))
 const hand=part('Hand',fistOf(RABBIT),fist,q,[0.93,0.86,0.96].map(v=>v*big))
 const slim=head?s.slice(it.end,grip.start)+s.slice(grip.start,grip.end).replace(/(<Vector3 name="size">)(.*?)(<\/Vector3>)/s,(_,a,v,b)=>a+xyz([num(v,'X'),0.28,0.28])+b)+s.slice(grip.end):s.slice(it.end)
 write(file(name),s.slice(0,it.start)+mesh(part('WeaponForearm',UPPER.props,fore,r,[thick,tall,thick]))+spot('Joint',joint)+mesh(hand)+'</Item>'+mesh(part('Palm',BALL,palm,q,[0.84,0.7,0.78].map(v=>v*big)))+'</Item></Item>'+slim)
 console.log(name+': a fist that turns')
 if(name!=='Ant Captain')continue
 // his keyed swings: the forearm goes on as the old one did, the hand with the hammer's handle
 const path=new URL('../src/shared/Poses/AntCaptain.luau',import.meta.url),lines=fs.readFileSync(path,'utf8').split('\n'),cr=lines[0].endsWith('\r')?'\r':''
 const row=n=>{const l=lines.findIndex(x=>x.includes(`{ name = "${n}",`));return [l,[...lines[l].matchAll(/(\w+) = CFrame\.new\(([^)]*)\)/g)].map(m=>{const v=m[2].split(',').map(Number);return [m[1],{p:v.slice(0,3),r:v.slice(3)}]})]}
 const rides=(n,cells,was,now)=>{const off={p:by(T(was.r),add(now.p,was.p,-1)),r:mul(T(was.r),now.r)} // n's row, for a part that keeps its place on the one these cells are of
  return `\t{ name = "${n}", `+cells.map(([key,c])=>`${key} = CFrame.new(${[...add(by(c.r,off.p),c.p),...mul(c.r,off.r)].map(v=>+v.toPrecision(6)).join(', ')})`).join(', ')+' },'+cr}
 const [l,cells]=row('WeaponForearm'),[,held]=row('HammerGrip'),g=s.slice(grip.start,grip.end),on={p:at(g),r:turn(g)}
 lines.splice(l,1,rides('WeaponForearm',cells,{p:at(old),r},{p:fore,r}),rides('Hand',held,on,{p:fist,r:q}),rides('Palm',held,on,{p:palm,r:q}))
 write(path,lines.join('\n'))
}

// The Banner Bearer's three hands on the pole: the same fists, a left one for the left, closed round it.
{
 const name='Ant Banner Bearer',rabbit=fs.readFileSync(file('Rabbit Berserker'),'utf8'),lefts=items(rabbit).filter(i=>i.name==='Hand').map(i=>rabbit.slice(i.start,i.end)).filter(x=>num(x,'X')<0)
 assert.equal(lefts.length,1)
 const LEFT={props:/<Properties>.*?<\/Properties>/s.exec(lefts[0])[0],size:sizeOf(lefts[0])},HOLE=[0,0.1,-0.07],BIG=1.5 // where the hole through a fist is, and how many times the ants' other fists these are: the pole is thick
 let s=fs.readFileSync(file(name),'utf8')
 const pole=items(s).find(i=>i.name==='Pole'),P=s.slice(pole.start,pole.end),stem=turn(P),up=[stem[0],stem[3],stem[6]].map(v=>v*Math.sign(stem[3]))
 const those=items(s).filter(i=>i.name==='FlagForearm');assert.equal(those.length,3)
 let done=0
 for(const it of those.reverse()){
  const old=s.slice(it.start,it.end);if(old.includes('>Palm<'))continue
  const r=turn(old),z=sizeOf(old),j=at(/>Joint<.*/s.exec(old)[0]),elbow=add(at(old),by(r,j)),color=/name="Color3uint8">\d+/.exec(old)[0]
  const right=old.includes(FIST[1].props.match(/<url>[^<]*/)[0]),k=(z[0]/1.045)*BIG,size=[0.93,0.86,0.96].map(v=>v*k),over=z[1]/2-j[1],thick=z[0]*0.86
  const was=add(elbow,by(r,[0,-(j[1]+z[1]/2)*PALM,0])),off=add(was,at(P),-1),hold=add(at(P),up,dot(off,up)) // on the pole, as high up it as his fist was
  const x=up.map(v=>right?v:-v),back=add(elbow,hold,-1),y=unit(add(back,x,-dot(back,x))),w=cross(x,y),q=[x[0],y[0],w[0],x[1],y[1],w[1],x[2],y[2],w[2]] // thumb up the pole
  const fist=add(hold,by(q,HOLE.map((v,i)=>v*size[i])),-1),palm=add(fist,by(q,[0,0.15*k,0.05*k]))
  const d=unit(add(elbow,palm,-1)),x0=[r[0],r[3],r[6]],fx=unit(add(x0,d,-dot(x0,d))),fz=cross(fx,d),fr=[fx[0],d[0],fz[0],fx[1],d[1],fz[1],fx[2],d[2],fz[2]]
  const tall=len(add(elbow,palm,-1))+over,joint=[0,tall/2-over,0]
  const put=(...a)=>mesh(colored(color,...a))
  s=s.slice(0,it.start)+put('FlagForearm',UPPER.props,add(elbow,by(fr,joint),-1),fr,[thick,tall,thick])+spot('Joint',joint)+put('Hand',fistOf(right?RABBIT:LEFT),fist,q,size)+'</Item>'+put('Palm',BALL,palm,q,[0.84,0.7,0.78].map(v=>v*k))+'</Item></Item>'+s.slice(it.end)
  done++
 }
 write(file(name),s)
 if(done)console.log(name+': fists round the pole')
}

// Capes. They hang to the ankles. The rabbit's own (tools/build-rabbit-cape.mjs) lies along the upper gold band of his back plate, held by gold clasps (tools/test-capes.mjs checks it against them).
{
 const name='Giant Rabbit',props=mold('Rabbit Mauler','Cloak').props
 let s=fs.readFileSync(file(name),'utf8')
 for(const old of items(s).filter(i=>i.name==='Cape'||i.name==='Clasp').reverse())s=s.slice(0,old.start)+s.slice(old.end).replace(/^\r?\n/,'')
 const own=/^BB_giantrabbit_Cape = (\S+)/m.exec(fs.readFileSync(new URL('../assets/models/big-bugs-upload/ids.txt',import.meta.url),'utf8'))[1]
 const obj=fs.readFileSync(new URL('../assets/models/big-bugs-upload/giant-rabbit/BB_giantrabbit_Cape.obj',import.meta.url),'utf8'),v=[...obj.matchAll(/^v (\S+) (\S+) (\S+)/gm)].map(m=>[+m[1],+m[2],+m[3]])
 const span=[0,1,2].map(i=>Math.max(...v.map(p=>p[i]))-Math.min(...v.map(p=>p[i])))
 const from=props.replace(/<url>[^<]*<\/url>/,`<url>${own}</url>`).replace(/(<Vector3 name="InitialSize">).*?(<\/Vector3>)/s,(_,a,b)=>a+xyz(span)+b)
 const cape=mesh(colored('name="Color3uint8">'+(0xff000000+150*65536+128*256+88),'Cape',from,/^# at (.*)/.exec(obj)[1].split(' ').map(Number),[-1,0,0,0,1,0,0,0,-1],span).replace(/<Content name="TextureID">.*?<\/Content>/s,''))+'</Item>\n'
  +[[-1.6,1.1],[-0.55,1.55],[0.55,1.55],[1.6,1.1]].map(([x,z])=>mesh(colored('name="Color3uint8">'+(0xff000000+226*65536+170*256+52),'Clasp',BALL,[x,5.16,z],[1,0,0,0,1,0,0,0,1],[0.34,0.34,0.4]))+'</Item>\n').join('')
 const end=s.lastIndexOf('</Item>')
 write(file(name),s.slice(0,end)+cape+s.slice(end))
 console.log(name+': a cape')
}
for(const [name,part,at,tall] of [['Super Major','Coat',[0,3.275,0.607],5.823],['Flea Blademaster','Cape',[0,1.277,-0.12],2.154]]){ // stretched down from its top
 const s=fs.readFileSync(file(name),'utf8'),it=items(s).find(i=>i.name===part),x=s.slice(it.start,it.end),z=sizeOf(x)
 write(file(name),s.slice(0,it.start)+x.replace(/<CoordinateFrame.*?<\/CoordinateFrame>/s,`<CoordinateFrame name="CFrame">${frame(at,turn(x))}</CoordinateFrame>`).replace(/<Vector3 name="size">.*?<\/Vector3>/s,`<Vector3 name="size">${xyz([z[0],tall,z[2]])}</Vector3>`)+s.slice(it.end))
 console.log(name+': his cape to his ankles')
}

// The Captain's and Kett's keyed swings hold every part's place in each pose (src/shared/Poses): their eyes go wherever their heads do.
for(const [name,model,script,moved] of [['AntCaptain','Ant Captain','build-ant-captain.py',captain],['Kett','../Heroes/kett','build-kett.py',[]]]){
 const path=new URL(`../src/shared/Poses/${name}.luau`,import.meta.url),poses=fs.readFileSync(path,'utf8')
 const s=fs.readFileSync(file(model),'utf8'),[head,inside]=inHead(s)
 const read=i=>{const x=s.slice(i.start,i.end);return {p:at(x),r:turn(x)}}
 const h=read(head),on=c=>({p:by(T(h.r),c.p.map((v,i)=>v-h.p[i])),r:mul(T(h.r),c.r)}) // a part's place on his head
 const cells=line=>[...line.matchAll(/(\w+) = CFrame\.new\(([^)]*)\)/g)].map(m=>{const v=m[2].split(',').map(Number);return [m[1],{p:v.slice(0,3),r:v.slice(3)}]})
 const lines=poses.split('\n'),find=n=>lines.flatMap((l,i)=>l.includes(`{ name = "${n}",`)?[i]:[])
 const heads=cells(lines[find('Head')[0]])
 const row=part=>heads.map(([k,c])=>[k,{p:by(c.r,on(part).p).map((v,i)=>v+c.p[i]),r:mul(c.r,on(part).r)}])
 // his mouth is as it was, so the same sum must give its rows back
 const mouth=row(read(inside.find(i=>i.name==='Mouth')))
 cells(lines[find('Mouth')[0]]).forEach(([k,c],i)=>[...c.p,...c.r].forEach((v,j)=>assert(k===mouth[i][0]&&Math.abs(v-[...mouth[i][1].p,...mouth[i][1].r][j])<1e-3,`the poses are not this model's: run ${script}`)))
 const parts=inside.filter(i=>isEye(i.name))
 for(const n of new Set(parts.map(i=>i.name))){
  const at=find(n),those=parts.filter(i=>i.name===n)
  assert.equal(at.length,those.length)
  at.forEach((l,i)=>lines[l]=`\t{ name = "${n}", `+row(read(those[i])).map(([k,c])=>`${k} = CFrame.new(${[...c.p,...c.r].map(v=>+v.toPrecision(6)).join(', ')})`).join(', ')+' },'+(lines[l].endsWith('\r')?'\r':''))
 }
 for(const n of new Set(moved.map(c=>c.name))){ // an arm goes on as the stick it was did
  const at=find(n),those=moved.filter(c=>c.name===n)
  assert.equal(at.length,those.length)
  at.forEach((l,i)=>{const {was,now}=those[i],off={p:by(T(was.r),add(now.p,was.p,-1)),r:mul(T(was.r),now.r)}
   const far=add(cells(lines[l])[0][1].p,heads[0][1].p,-1);assert(Math.abs(len(far)-len(add(was.p,h.p,-1)))<1e-3,'the row is this stick\'s')
   lines[l]=`\t{ name = "${n}", `+cells(lines[l]).map(([k,c])=>[k,{p:add(by(c.r,off.p),c.p),r:mul(c.r,off.r)}]).map(([k,c])=>`${k} = CFrame.new(${[...c.p,...c.r].map(v=>+v.toPrecision(6)).join(', ')})`).join(', ')+' },'+(lines[l].endsWith('\r')?'\r':'')})
 }
 const keep=moved.length?lines.filter(l=>!/^\t\{ name = "(Hand|Finger)"/.test(l)):lines
 write(path,keep.join('\n'))
 console.log(name+': its poses')
}
