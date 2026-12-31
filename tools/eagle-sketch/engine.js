// Feather-sketch engine: everything is in film-frame pixels so poses stay on the trace.
let seed=7;const R=()=>{seed=(seed*1664525+1013904223)>>>0;return seed/4294967296},J=a=>(R()*2-1)*a;
let c;const lerp=(a,b,t)=>a+(b-a)*t,cl=(v,a=0,b=1)=>Math.max(a,Math.min(b,v));
const RAMP=[[0,[16,13,13]],[.3,[48,36,30]],[.55,[96,70,48]],[.8,[160,121,74]],[1,[222,190,132]]];
function shade(t,a=1){t=cl(t);for(let i=1;i<RAMP.length;i++)if(t<=RAMP[i][0]){const[p,A]=RAMP[i-1],[q,B]=RAMP[i],k=(t-p)/(q-p);return`rgba(${A.map((v,j)=>Math.round(lerp(v,B[j],k)))},${a})`}}
// Catmull-Rom sample of points of any dimension
function at(P,t){const n=P.length-1,x=cl(t)*n,i=Math.min(n-1,Math.floor(x)),u=x-i,a=P[Math.max(0,i-1)],b=P[i],d=P[i+1],e=P[Math.min(n,i+2)];
 return b.map((_,k)=>.5*(2*b[k]+(d[k]-a[k])*u+(2*a[k]-5*b[k]+4*d[k]-e[k])*u*u+(3*b[k]-a[k]-3*d[k]+e[k])*u*u*u))}
const samp=(P,n=24)=>Array.from({length:n+1},(_,i)=>at(P,i/n));
function path(P,close){c.beginPath();P.forEach((p,i)=>i?c.lineTo(p[0],p[1]):c.moveTo(p[0],p[1]));if(close)c.closePath()}
function blob(P,fill,n=60){path(samp([...P,P[0]],n),1);c.fillStyle=fill;c.fill()}
// pressure line
function ink(P,w=1,col='rgba(20,15,14,.85)',n=18){const S=samp(P,n);c.strokeStyle=col;c.lineCap='round';
 for(let i=0;i<n;i++){const t=(i+.5)/n;c.lineWidth=w*(.35+.65*Math.sin(Math.PI*cl(t*.9+.08)))*(.85+R()*.3);c.beginPath();c.moveTo(...S[i]);c.lineTo(...S[i+1]);c.stroke()}}
// one feather, base b -> tip t
function feather(bx,by,tx,ty,w,o={}){const{tone=.5,bend=0,sharp=.5,barbs=6,line=.35,a=1}=o,L=Math.hypot(tx-bx,ty-by)||1,nx=-(ty-by)/L,ny=(tx-bx)/L;
 const cx=(bx+tx)/2+nx*bend*L,cy=(by+ty)/2+ny*bend*L,C=s=>[lerp(lerp(bx,cx,s),lerp(cx,tx,s),s),lerp(lerp(by,cy,s),lerp(cy,ty,s),s)];
 const N=20,l=[],r=[];for(let i=0;i<=N;i++){const s=i/N,p=C(s),q=C(Math.min(1,s+.02)),m=C(Math.max(0,s-.02)),d=Math.hypot(q[0]-m[0],q[1]-m[1])||1;
  const k=w*Math.pow(cl(s*3.2+.35),.6)*(s<sharp?1:Math.pow(Math.max(0,1-((s-sharp)/(1-sharp))**2),.62)),X=-(q[1]-m[1])/d*k,Y=(q[0]-m[0])/d*k;l.push([p[0]+X,p[1]+Y]);r.push([p[0]-X,p[1]-Y])}
 const out=[...l,...r.reverse()];path(out,1);const g=c.createLinearGradient(bx,by,tx,ty);g.addColorStop(0,shade(tone*(o.root??.45),a));g.addColorStop(.55,shade(tone,a));g.addColorStop(1,shade(tone*1.18+.03,a));c.fillStyle=g;c.fill();
 c.lineWidth=line;c.strokeStyle=o.edge??'rgba(12,9,9,.8)';c.stroke();
 if(barbs){c.save();c.clip();for(let i=0;i<barbs;i++){const s=.12+.85*(i+R()*.8)/barbs,p=C(s),q=C(Math.min(1,s+.13)),sd=i%2?1:-1;c.strokeStyle=R()<.5?shade(tone*.4,.55):shade(tone*1.5+.08,.4);c.lineWidth=line*.8;c.beginPath();c.moveTo(...p);c.lineTo(q[0]+nx*w*sd,q[1]+ny*w*sd);c.stroke()}
  c.restore();c.strokeStyle=shade(tone*1.6+.12,.7);c.lineWidth=line*1.1;c.beginPath();c.moveTo(...C(.05));c.quadraticCurveTo(...C(.5),...C(.93));c.stroke()}}
// feathers fanned between a base curve and a tip curve
function row(base,tip,n,w,o={}){for(let k=0;k<n;k++){const i=o.rev?n-1-k:k,t=n<2?.5:i/(n-1),b=at(base,t),e=at(tip,t),m=(o.len??1)*(1+J(o.jit??.04)),T=typeof o.tone=='function'?o.tone(t):o.tone??.4;
 feather(b[0],b[1],lerp(b[0],e[0],m),lerp(b[1],e[1],m),typeof w=='function'?w(t):w,{sharp:.72,barbs:16,line:.45,...o,tone:T*(1+J(.1)),bend:(o.bend??0)+J(.012)})}}
// flight feathers + three covert layers, one call per wing
function wing(base,tip,n,w,o={}){const T=o.tone??.35,f=k=>t=>(typeof T=='function'?T(t):T)*k;
 row(base,tip,n,w,{...o,tone:f(1)});
 row(base,tip,Math.round(n*1.35),w*.82,{...o,len:.56,tone:f(1.2),sharp:.6,barbs:9});
 row(base,tip,Math.round(n*1.8),w*.62,{...o,len:.36,tone:f(1.42),sharp:.55,barbs:6});
 row(base,tip,Math.round(n*2.3),w*.45,{...o,len:.2,tone:f(1.65),sharp:.5,barbs:4,line:.35})}
// feathered limb/neck/body. pts [x,y,r], listed from the head (or root) to the tail; feathers point along the list
function tube(P,o={}){const{fl=.7,fw=.24,tone=.42,light=[-.6,-.8],dens=1,rag=.25,belly=0}=o;let L=0;const S=samp(P,60);for(let i=1;i<S.length;i++)L+=Math.hypot(S[i][0]-S[i-1][0],S[i][1]-S[i-1][1]);
 let run=0;S.forEach((p,i)=>{if(i)run+=Math.hypot(p[0]-S[i-1][0],p[1]-S[i-1][1]);const k=o.flat?1:Math.sqrt(1-(1-Math.min(1,(run+p[2]*.05)/(p[2]*.8)))**2);p[3]=p[2]*k});const l=[],r=[];S.forEach((p,i)=>{const q=S[Math.min(60,i+1)],m=S[Math.max(0,i-1)],d=Math.hypot(q[0]-m[0],q[1]-m[1])||1,X=-(q[1]-m[1])/d,Y=(q[0]-m[0])/d;l.push([p[0]+X*p[3]*.93,p[1]+Y*p[3]*.93]);r.push([p[0]-X*p[3]*.93,p[1]-Y*p[3]*.93])});
 path([...l,...r.reverse()],1);c.fillStyle=shade(tone*.4);c.fill();
 let s=1;const rs=[];while(s>0){rs.push(s);const rr=at(P,s)[2];s-=rr*fl*.24/dens/L}
 for(const s of rs){const p=at(P,s),q=at(P,Math.min(1,s+.02)),m=at(P,Math.max(0,s-.02)),d=Math.hypot(q[0]-m[0],q[1]-m[1])||1,tx=(q[0]-m[0])/d,ty=(q[1]-m[1])/d,nx=-ty,ny=tx,rr=S[Math.round(s*60)][3],N=Math.max(6,Math.round(15*dens));
  const us=Array.from({length:N},(_,i)=>-1+2*(i+.5+J(.35))/N).sort((a,b)=>Math.abs(b)-Math.abs(a));
  for(const u of us){const a=Math.sin(u*Math.PI/2),h=Math.sqrt(1-a*a),lit=cl(.42+.42*(a*(nx*light[0]+ny*light[1]))+.28*h),x=p[0]+nx*rr*a*.96,y=p[1]+ny*rr*a*.96,k=p[2]*fl*(.85+R()*.55)*(1+rag*Math.abs(a)),sp=a*(.18+rag*.5);
   const tn=(typeof tone=='function'?tone(s,a):tone+(belly*a))*lit*1.75;
   feather(x,y,x+(tx+nx*sp)*k,y+(ty+ny*sp)*k,p[2]*fw*.5*(.6+.5*h),{tone:tn*(1+J(.24)),bend:J(.09),sharp:o.sharp??.12,barbs:4,line:o.line??.25,root:s<.16?.9:.45,edge:'rgba(12,9,9,.42)'})}}}
function claw(x,y,tx,ty,w,curve=.35){const L=Math.hypot(tx-x,ty-y),nx=-(ty-y)/L,ny=(tx-x)/L,mx=(x+tx)/2+nx*L*curve,my=(y+ty)/2+ny*L*curve;
 c.beginPath();c.moveTo(x+nx*w,y+ny*w);c.quadraticCurveTo(mx+nx*w*.6,my+ny*w*.6,tx,ty);c.quadraticCurveTo(mx-nx*w*.9,my-ny*w*.9,x-nx*w,y-ny*w);c.closePath();const g=c.createLinearGradient(x,y,tx,ty);g.addColorStop(0,'#4a4340');g.addColorStop(.35,'#1b1716');g.addColorStop(1,'#0b0909');c.fillStyle=g;c.fill();c.lineWidth=.4;c.strokeStyle='#080606';c.stroke();
 c.strokeStyle='rgba(235,225,205,.55)';c.lineWidth=w*.22;c.beginPath();c.moveTo(lerp(x,mx,.35)+nx*w*.3,lerp(y,my,.35)+ny*w*.3);c.quadraticCurveTo(mx+nx*w*.15,my+ny*w*.15,lerp(mx,tx,.5),lerp(my,ty,.5));c.stroke()}
// scaly yellow toe ending in a talon: pts then claw tip
function toe(P,r,tip,o={}){const D=o.dark??1,S=samp(P,26),q=S[26],m=S[24];
 for(let i=0;i<=26;i++){const s=i/26,rr=r*(1-.35*s)*(1+.13*Math.abs(Math.sin(s*Math.PI*P.length)));const p=S[i],g=c.createRadialGradient(p[0]-rr*.3,p[1]-rr*.45,rr*.1,p[0],p[1],rr);g.addColorStop(0,`rgb(${226*D|0},${176*D|0},${84*D|0})`);g.addColorStop(.65,`rgb(${160*D|0},${108*D|0},${44*D|0})`);g.addColorStop(1,`rgb(${66*D|0},${42*D|0},${22*D|0})`);c.fillStyle=g;c.beginPath();c.arc(p[0],p[1],rr,0,7);c.fill()}
 for(let i=1;i<25;i+=2){const p=S[i],n=S[i+1],d=Math.hypot(n[0]-p[0],n[1]-p[1])||1,X=-(n[1]-p[1])/d,Y=(n[0]-p[0])/d,rr=r*(1-.35*i/26)*.9;c.strokeStyle='rgba(40,22,10,.6)';c.lineWidth=r*.09;c.beginPath();c.moveTo(p[0]+X*rr,p[1]+Y*rr);c.quadraticCurveTo(p[0]+(n[0]-p[0])*1.6,p[1]+(n[1]-p[1])*1.6,p[0]-X*rr,p[1]-Y*rr);c.stroke()}
 claw(q[0],q[1],tip[0],tip[1],r*.62,o.curve??.3)}
function eye(x,y,r){c.fillStyle='#0a0706';c.beginPath();c.ellipse(x,y,r*1.45,r*1.25,0,0,7);c.fill();const g=c.createRadialGradient(x,y,r*.2,x,y,r);g.addColorStop(0,'#ffd34d');g.addColorStop(.6,'#f39a16');g.addColorStop(1,'#8e3606');c.fillStyle=g;c.beginPath();c.arc(x,y,r,0,7);c.fill();c.fillStyle='#060404';c.beginPath();c.arc(x,y,r*.42,0,7);c.fill();c.fillStyle='#fff8e0';c.beginPath();c.arc(x-r*.3,y-r*.2,r*.15,0,7);c.fill()}
const BEAK=['#e9b850','#b87a26','#4b3a30','#16110f'];
// side-view head facing left, eye at 0,0, beak tip about 95 units out
function headSide(x,y,s,rot,open=.15,flip=1){c.save();c.translate(x,y);c.rotate(rot*Math.PI/180);c.scale(s*flip,s);
 // hackles and crest, back to front
 for(let q=0;q<4;q++)for(let i=0;i<10;i++){const t=i/9,b=at([[-6,-36],[30,-46],[58,-26],[62,8],[40,38]],t),an=lerp(-1.0,.75,t)+J(.13),k=(58-q*11)*(t<.55?1.25:.95)*(.8+R()*.4),d=q*9;const bx=b[0]-d*.9,by=b[1]+(t<.4?d*.35:t>.7?-d*.3:0);feather(bx,by,bx+Math.cos(an)*k,by+Math.sin(an)*k,6.5-q*.5,{tone:(.72-.35*t)*(1+J(.15)),sharp:.15,barbs:4,line:.6,bend:-.06})}
 // skull
 blob([[-40,-14],[-14,-33],[24,-44],[56,-28],[60,8],[38,38],[4,42],[-22,24]],shade(.3));
 const F=[];for(let gx=62;gx>-34;gx-=5.5)for(let gy=-44;gy<48;gy+=5.5)F.push([gx+J(2),gy+J(2)]);
 const inside=(p)=>{const X=(p[0]-14)/50,Y=(p[1]+1)/(p[0]<-8?lerp(12,42,cl((p[0]+42)/34)):43);return X*X+Y*Y<1};
 for(const p of F)if(inside(p)&&!(Math.hypot(p[0]+4,p[1])<13)){const an=Math.atan2(p[1]*.5+(p[0]<0?0:4),70)+J(.12),k=12+(p[0]+36)*.12;feather(p[0],p[1],p[0]+Math.cos(an)*k,p[1]+Math.sin(an)*k,3.4,{tone:cl(.66-(p[1]+10)*.0062)*(1+J(.17)),sharp:.3,barbs:2,line:.5})}
 // lower jaw
 c.save();c.translate(-10,23);c.rotate(-open);c.translate(10,-23);
 if(open>.05){}
 blob([[-10,23],[-44,24],[-76,22],[-96,23],[-96,23],[-76,33],[-44,38],[-10,38]],BEAK[1]);blob([[-60,24],[-76,22],[-96,23],[-96,23],[-76,33],[-60,36]],BEAK[2]);ink([[-10,23],[-44,24],[-76,22],[-96,23],[-76,33],[-44,38],[-6,40]],1.8,undefined,36);
 for(let i=0;i<34;i++)feather(-26+R()*26,28+R()*13,-4+R()*30,38+R()*14,3.2,{tone:.3,barbs:2,sharp:.3,line:.5});c.restore();
 if(open>.05){c.save();const a=-open,rt=(X,Y)=>[-10+(X+10)*Math.cos(a)-(Y-23)*Math.sin(a),23+(X+10)*Math.sin(a)+(Y-23)*Math.cos(a)];path([[-8,20],[-44,15],[-90,14],rt(-76,25),rt(-36,26)],1);c.fillStyle='#2a0b0c';c.fill();blob([rt(-14,22),rt(-40,20),rt(-68,17),rt(-60,24),rt(-30,26)],'#9c4038',30);c.restore()}
 // upper beak
 const top=[[-34,-18],[-52,-20],[-97,-13],[-101,-10],[-116,8],[-117.5,12],[-119,46]],under=[[-119,46],[-107,24],[-97,15],[-76,14],[-58,18],[-40,17],[-12,24]],up=[...top,...samp(under,40),[-8,19],[-28,8]]; // straight bridge, hard corner, hook
 c.save();path(up,1);c.fillStyle=BEAK[1];c.fill();c.clip();
 let g=c.createLinearGradient(-48,0,-110,10);g.addColorStop(0,'rgba(75,58,48,0)');g.addColorStop(.35,BEAK[2]);g.addColorStop(1,BEAK[3]);c.fillStyle=g;c.fillRect(-126,-30,86,80);
 g=c.createLinearGradient(0,-20,0,20);g.addColorStop(0,'rgba(255,225,140,.75)');g.addColorStop(.45,'rgba(255,220,130,0)');g.addColorStop(1,'rgba(30,14,6,.55)');c.fillStyle=g;c.fillRect(-52,-30,60,60);
 c.strokeStyle='rgba(240,228,205,.55)';c.lineWidth=3;c.beginPath();c.moveTo(-60,-13);c.lineTo(-96,-6);c.lineTo(-110,12);c.lineTo(-112,26);c.stroke();
 for(let i=0;i<16;i++){const k=i*2.6;ink([[-54-k*.7,-15+k*.3],[-60-k*.75,2+k*.3],[-58-k*.75,16+k*.35]],.6,'rgba(8,5,5,.35)',6)}c.restore();
 path(top);c.strokeStyle='rgba(20,15,14,.85)';c.lineWidth=2.2;c.lineJoin='round';c.stroke();ink([...under,[-4,25]],2,undefined,35);ink([[-50,-20],[-55,-4],[-50,16]],1.2);
 c.fillStyle='#140b08';c.beginPath();c.ellipse(-46,-4,5,2.3,-.7,0,7);c.fill();
 for(let i=0;i<26;i++){const a=R(),b=R();feather(-17+a*22,14+b*24,6+a*24,18+b*28,3.2,{tone:.3+R()*.2,barbs:2,sharp:.25,line:.5})}
 // lores, eye, brow
 for(let i=0;i<22;i++){const a=R();ink([[-30+a*20,-8+R()*18],[-22+a*18,-6+R()*18]],.9,'rgba(18,12,10,.6)',5)}
 blob([[-24,-8],[0,-14],[17,-6],[14,9],[-4,12],[-20,4]],'#0d0908');eye(-3,1,8.8);
 ink([[-17,5],[-4,12.5],[13,6]],1.6,'#d39c3a');
 blob([[-44,-4],[-24,-19],[4,-26],[32,-25],[36,-17],[14,-6],[-6,-1.5],[-28,5]],shade(.14));for(let i=0;i<15;i++){const t=i/14,b=at([[-40,-7],[-20,-14],[2,-18],[22,-22]],t);feather(b[0],b[1]+J(3),b[0]+17,b[1]-5+J(4),3.2,{tone:.3+R()*.22,sharp:.2,barbs:0,line:.5})}
 ink([[-44,-4],[-28,5],[-6,-1.5],[15,-7],[38,-19]],2.6);
 c.restore()}
// front-view head built from 3D points so it can be turned
function headFront(x,y,s,o={}){const{yaw=0,pitch=0,open=1,warm=0}=o,ca=Math.cos(yaw),sa=Math.sin(yaw),sb=Math.sin(pitch),cb=Math.cos(pitch);
 const P=(X,Y,Z=0)=>{const zz=-X*sa+Z*ca,k=1+zz*.0012;return[(X*ca+Z*sa)*k,(Y*cb+zz*sb)*k]},M=(A,m)=>A.map(p=>P(p[0]*m,p[1],p[2]));
 c.save();c.translate(x,y);c.scale(s,s);
 // crest horns of long feathers
 for(let q=0;q<3;q++)for(let i=0;i<13;i++){const t=(i/12)*2-1,a=t*1.45,h=(q==0?74:q==1?52:36)*(1+.35*Math.abs(Math.sin(t*5)))*(.85+R()*.3),b=P(Math.sin(a)*(62-q*8),-42-Math.cos(a)*(52-q*10),-10+q*14);const an=a*.75+J(.08);feather(b[0],b[1],b[0]+Math.sin(an)*h,b[1]-Math.cos(an)*h,7.5-q,{tone:(.32+q*.12)*(1+J(.2)),sharp:.12,barbs:5,line:.6,bend:.09*Math.sign(t)})}
 blob([[-50,-60],[0,-84],[50,-60],[56,0],[34,50*open],[0,70*open],[-34,50*open],[-56,0]].map(p=>P(p[0]*1.18,p[1]*1.1,15)),shade(.24));
 // plumage rings, outer to inner
 for(let r=1.12;r>.08;r-=.08){const n=Math.round(46*r+8);for(let i=0;i<n;i++){const a=(i+R()*.6)/n*6.283,ux=Math.cos(a),uy=Math.sin(a),lo=uy>0?1:.0,X=ux*74*r*(uy>.3?1-.3*(uy-.3):1),Y=-14+uy*(uy<0?82:96*(.62+.38*open))*r,Z=62*Math.sqrt(Math.max(0,1-Math.min(1,r*r)));const b=P(X,Y,Z),k=(17+13*r)*(.8+R()*.4),e=P(X+ux*k,Y+uy*k+3*lo,Z-12*r);
   const lit=warm?.32+.4*lo*uy+.12*(1-r):.62-.2*uy-.2*Math.abs(ux)+.12*ux;feather(b[0],b[1],e[0],e[1],4.6,{tone:cl(lit)*(1+J(.2)),sharp:.25,barbs:3,line:.5,bend:J(.08)})}}
 const d=open; // mouth
 const lipO=[[-39,20,26],[-35,46*d+16,34],[-22,82*d+24,50],[0,99*d+30,64],[22,82*d+24,50],[35,46*d+16,34],[39,20,26]],lipI=[[-33,22,28],[-28,44*d+15,34],[-16,72*d+18,46],[0,84*d+22,58],[16,72*d+18,46],[28,44*d+15,34],[33,22,28]];
 const lo=M(lipO,1),li=M(lipI,1);path([...samp(lo,40)],1);let g=c.createLinearGradient(0,20,0,110);g.addColorStop(0,BEAK[1]);g.addColorStop(.6,'#8d6430');g.addColorStop(1,BEAK[2]);c.fillStyle=g;c.fill();ink(lo,2.2,undefined,34);
 path(samp(li,40),1);g=c.createLinearGradient(0,20,0,95*d+10);g.addColorStop(0,'#080304');g.addColorStop(.6,'#38100f');g.addColorStop(1,'#7c2f28');c.fillStyle=g;c.fill();ink(li,1.5,undefined,30);
 if(d>.3){blob(M([[-9,46*d+14,30],[-11,64*d+14,44],[0,78*d+17,56],[11,64*d+14,44],[9,46*d+14,30],[0,40*d+14,24]],1),'#a8483e');ink(M([[0,44*d+16,30],[0,60*d+16,44],[0,74*d+16,54]],1),1.2,'rgba(50,10,10,.7)')}
 // upper beak
 const half=[[0,-24,58],[13,-21,54],[23,-6,46],[29,12,38],[41,22,26],[30,27,38],[17,27,56],[9,42,72],[0,66,80]],full=[...half,...half.slice(1,-1).reverse().map(p=>[-p[0],p[1],p[2]])],up=M(full,1);
 path(samp([...up,up[0]],90),1);c.save();c.fillStyle=BEAK[1];c.fill();c.clip();const T=P(0,-24,58),B=P(0,66,80);g=c.createLinearGradient(...T,...B);g.addColorStop(0,'#d9a644');g.addColorStop(.3,'#c08430');g.addColorStop(.45,BEAK[2]);g.addColorStop(1,BEAK[3]);c.fillStyle=g;c.fillRect(-90,-60,180,170);
 for(const m of[-1,1]){path(samp(M([[7,-22,56],[12,2,58],[8,26,72],[2,64,80],[40,60,30],[44,20,20],[26,-20,30]],m),30),1);c.fillStyle=m>0?'rgba(20,9,5,.42)':'rgba(20,9,5,.2)';c.fill();for(let i=0;i<9;i++)ink(M([[9+i*2,-10+i*3,54],[10+i*2,6+i*2,56],[7+i,20+i*2.4,60]],m),.7,'rgba(10,5,4,.4)',6)}
 path(samp(M([[-3,-16,60],[-3.5,8,66],[-3,30,76],[-1.5,50,80]],1),20));c.lineWidth=3.2;c.strokeStyle='rgba(255,240,205,.32)';c.stroke();c.restore();
 ink([...up.slice(0,9)],2.2,undefined,40);ink([up[0],...up.slice(9).reverse(),up[8]],2.2,undefined,40);
 for(const m of[-1,1]){const n=P(13*m,-3,57);c.fillStyle='#120806';c.beginPath();c.ellipse(n[0],n[1],4.4*ca,2.3,m*.8,0,7);c.fill()}
 // eyes under a hard brow
 for(const m of[-1,1]){blob(M([[14,-16,48],[28,-32,42],[54,-38,24],[54,-20,24],[36,-6,38],[20,-6,46]],m),'#0c0807');const e=P(36*m,-20,40);eye(e[0],e[1]+3.5,8.8);ink(M([[20,-6,46],[36,-4.5,40],[53,-18,26]],m),1.8,'#cf9637');
  for(let i=0;i<12;i++){const t=R();ink([P((17+t*14)*m,-8+R()*12,48),P((24+t*16)*m,-6+R()*13,42)],.9,'rgba(15,9,8,.6)',5)}
  blob(M([[4,-12,58],[12,-34,54],[36,-50,42],[70,-62,10],[66,-44,12],[46,-26,36],[25,-14,48],[11,-4,56]],m),shade(.12));
  for(let q=0;q<2;q++)for(let i=0;i<12;i++){const t=i/11,b=at(q?[[9,-14,58],[24,-26,50],[44,-38,38],[58,-50,22]]:[[8,-24,56],[22,-38,50],[42,-50,36],[56,-58,20]],t),p=P(b[0]*m,b[1],b[2]),z=P((b[0]+17)*m,b[1]-10-t*4,b[2]-9);feather(p[0],p[1]+J(1.5),z[0],z[1]+J(3),3.6,{tone:.27+R()*.2,sharp:.2,barbs:0,line:.5})}
  ink(M([[4,-10,58],[11,-4,56],[25,-13,48],[46,-25,36],[68,-44,12]],m),2.8)}
 c.restore()}
function ant(x,y,s,o={}){c.save();c.translate(x,y);c.scale(s*(o.flip?-1:1),s);if(o.dead)c.rotate(1.45);c.fillStyle='#17110f';c.strokeStyle='#17110f';c.lineWidth=.55;c.lineCap='round';for(const e of[[0,-7,1.9,2],[0,-4,1.3,1.6],[.9,-1.9,1.9,1.5]]){c.beginPath();c.ellipse(e[0],e[1],e[2],e[3],0,0,7);c.fill()}
 for(const L of[[0,-1.6,-1.4,0,-2,1.4],[.8,-1.4,1.6,0,1.2,1.4],[0,-4.6,-2.6,-4.4,-3.2,-5.8],[0,-4.2,1.8,-3.6,2.8,-4.6],[-.8,-8.4,-2.4,-10,-3,-9.4],[.4,-8.8,.2,-10.6,-1,-11]]){c.beginPath();c.moveTo(L[0],L[1]);c.lineTo(L[2],L[3]);c.lineTo(L[4],L[5]);c.stroke()}if(!o.dead){c.lineWidth=.45;c.beginPath();c.moveTo(-3.2,1);c.lineTo(-3.2,-12);c.stroke()}c.restore()}
// loose diagonal pencil shading clipped to a shape
function hatch(P,n,len,ang,col='rgba(60,48,40,.28)',w=.6){c.save();path(P,1);c.clip();const xs=P.map(p=>p[0]),ys=P.map(p=>p[1]),x0=Math.min(...xs),x1=Math.max(...xs),y0=Math.min(...ys),y1=Math.max(...ys);for(let i=0;i<n;i++){const x=lerp(x0,x1,R()),y=lerp(y0,y1,R()),l=len*(.5+R()),a=ang+J(.09);ink([[x,y],[x+Math.cos(a)*l*.5+J(1),y+Math.sin(a)*l*.5],[x+Math.cos(a)*l,y+Math.sin(a)*l]],w,col,5)}c.restore()}
function ground(P,h,n=500){const S=samp(P,50);const poly=[...S,[S[50][0],h],[S[0][0],h]];path(poly,1);const g=c.createLinearGradient(0,Math.min(...P.map(p=>p[1])),0,h);g.addColorStop(0,'#a59478');g.addColorStop(1,'#cfc3aa');c.fillStyle=g;c.fill();hatch(poly,n,34,.12,'rgba(50,38,30,.3)',.7);ink(P,1.8,undefined,60);c.save();path(poly,1);c.clip();for(let i=0;i<n;i++){const t=R(),p=at(P,t),y=p[1]+(h-p[1])*R();c.fillStyle=R()<.5?'rgba(40,30,24,.45)':'rgba(245,235,210,.6)';c.beginPath();c.ellipse(p[0],y,1+R()*2,.5+R(),J(.4),0,7);c.fill()}c.restore()}
function page(v,K){const e=document.createElement('canvas');e.width=v[2]*K;e.height=v[3]*K;e.style.display='block';document.body.append(e);c=e.getContext('2d');c.scale(K,K);c.translate(-v[0],-v[1]);const g=c.createRadialGradient(v[0]+v[2]*.5,v[1]+v[3]*.4,20,v[0]+v[2]*.5,v[1]+v[3]*.5,v[2]*.75);g.addColorStop(0,'#ece3d0');g.addColorStop(1,'#cfc3ab');c.fillStyle=g;c.fillRect(...v)}
// graphite tooth over everything
function grain(){const e=c.canvas,d=c.getImageData(0,0,e.width,e.height),a=d.data;for(let i=0;i<a.length;i+=4){const n=(R()-.5)*20;a[i]+=n;a[i+1]+=n;a[i+2]+=n}c.putImageData(d,0,0)}

function smudge(x,y,rx,ry,a=.34){for(let i=0;i<26;i++){const px=x+J(rx*.7),py=y+J(ry*.7),q=rx*(.35+R()*.45),g=c.createRadialGradient(px,py,0,px,py,q);g.addColorStop(0,'rgba(84,74,66,'+a/7+')');g.addColorStop(1,'rgba(84,74,66,0)');c.fillStyle=g;c.fillRect(px-q,py-q,q*2,q*2)}}
function knit(x,y,rx,ry,ang,len,w,tone,n=70){const L=Array.from({length:n},()=>[J(rx),J(ry)]).filter(p=>(p[0]/rx)**2+(p[1]/ry)**2<1).sort((a,b)=>(b[0]*Math.cos(ang)+b[1]*Math.sin(ang))-(a[0]*Math.cos(ang)+a[1]*Math.sin(ang)));for(const p of L){const a=ang+J(.22),k=len*(.8+R()*.5);feather(x+p[0],y+p[1],x+p[0]+Math.cos(a)*k,y+p[1]+Math.sin(a)*k,w,{tone:tone*(1+J(.24)),sharp:.12,barbs:4,line:.25,root:.95,edge:'rgba(12,9,9,.3)',bend:J(.08)})}}
