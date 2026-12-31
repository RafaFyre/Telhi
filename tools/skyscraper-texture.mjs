// Draws the walls of Revelation's hive city (src/client/HiveCity.luau): a tile of two mega skyscrapers, one stacked on the other, seamless
// all round. Greys, for a part's own colour to tint. Three pictures: the colour, what glows (the lit windows), and the roughness (all matte).
//   node tools/skyscraper-texture.mjs      writes assets/models/hive-city/Skyscraper *.png
import fs from 'node:fs'
import zlib from 'node:zlib'
const N=1024,color=new Float32Array(N*N*3),glow=new Float32Array(N*N)
let seed=5;const rnd=()=>(seed=seed*48271%2147483647)/2147483647
const fill=(x,y,w,h,c,lit=0)=>{for(let j=y;j<y+h;j++)for(let i=x;i<x+w;i++){const k=(j%N)*N+(i%N+N)%N;for(let q=0;q<3;q++)color[k*3+q]=Array.isArray(c)?c[q]:c;glow[k]=lit}}
const shade=(x,y,w,h,by)=>{for(let j=y;j<y+h;j++)for(let i=x;i<x+w;i++){const k=(j%N)*N+(i%N+N)%N;for(let q=0;q<3;q++)color[k*3+q]*=typeof by=='function'?by(i-x,j-y):by}}
const disc=(cx,cy,r,c,lit)=>{for(let j=-r;j<=r;j++)for(let i=-r;i<=r;i++)if(i*i+j*j<=r*r)fill(cx+i,cy+j,1,1,c,lit)}
const WARM=[1,.8,.46],WHITE=[1,.94,.8],COLD=[.62,.9,1],GLASS=[.36,.4,.46]
const lamp=()=>{const k=rnd();return k<.68?WARM:k<.9?WHITE:COLD}
// Lit windows come in patches, a few floors by a few bays, as offices do.
const patches=(cols,rows,n)=>{const on=Array.from({length:rows},()=>Array(cols).fill(.07));for(let i=0;i<n;i++){const x=rnd()*cols|0,y=rnd()*rows|0,w=1+rnd()*5|0,h=1+rnd()*5|0,p=.35+rnd()*.5;for(let b=y;b<Math.min(rows,y+h);b++)for(let a=x;a<x+w;a++)on[b][a%cols]=p}return on}

fill(0,0,N,N,.8)
// The upper tower: piers its whole height, bands of glass between them.
{const top=36,rows=26,on=patches(64,rows,34)
 for(let f=0;f<rows;f++){const y=top+f*16,whole=rnd()<.06
  fill(0,y,N,5,.72);fill(0,y+5,N,11,GLASS)
  for(let i=0;i<64;i++){const x=i*16;fill(x,y+5,2,11,.42);if(whole||rnd()<on[f][i])fill(x+3,y+7,12,7,lamp(),1)}}
 for(let p=0;p<16;p++){const x=p*64,wide=p%4?8:18;fill(x-wide/2,top,wide,rows*16,p%4?.86:.97);shade(x+wide/2,top,5,rows*16,.55)}}
// A plant floor between them: louvres, round lights, a broad ledge and its shadow.
fill(0,452,N,48,.46);for(let x=0;x<N;x+=8)fill(x,458,3,36,.3)
for(let x=32;x<N;x+=64){fill(x-13,462,26,28,.5);disc(x,476,9,lamp(),1)}
fill(0,500,N,20,1);fill(0,520,N,6,.5)
// The lower tower: heavy walls with square windows, a dark shaft with a stairwell every quarter, balconies.
{const top=526,rows=22,on=patches(32,rows,24)
 fill(0,top,N,rows*20+6,.78)
 for(let b=0;b<8;b++)shade(b*128,top,128,rows*20,.84+rnd()*.3)
 for(let f=0;f<rows;f++){const y=top+6+f*20
  for(let i=0;i<32;i++){const x=i*32+7,lit=rnd()<on[f][i];fill(x-2,y-2,22,16,.6);fill(x,y,18,12,lit?lamp():GLASS,lit?1:0);fill(x+8,y,2,12,.4)}
  if(f%7==5){fill(0,y+15,N,5,.98);shade(0,y+20,N,8,.6)}}
 for(let q=0;q<4;q++){const x=q*256+112;fill(x,top,32,rows*20,.24);fill(x+13,top+10,6,rows*20-20,WARM,1);for(let y=top+16;y<top+rows*20;y+=20)fill(x+13,y,6,4,.2);fill(x-6,top,6,rows*20,.95);fill(x+32,top,6,rows*20,.95)}}
// Its foot, and the crown of the tower below: the tile's edge.
fill(0,972,N,30,.3);for(let x=0;x<N;x+=32)fill(x,976,20,18,.42)
fill(0,1002,N,34,1);fill(0,1012,N,3,.62);fill(0,1020,N,2,.7)
for(let x=16;x<N;x+=32)fill(x,1005,6,4,WHITE,1)
shade(0,12,N,24,(x,y)=>.65+y/24*.3)
// Weather: streaks down from the ledges, and grain.
for(let i=0;i<260;i++){const x=rnd()*N|0,y=[36,526][rnd()*2|0],h=40+rnd()*260|0,w=2+rnd()*7|0,k=.06+rnd()*.14;for(let j=0;j<h;j++)for(let a=0;a<w;a++){const c=(y+j)%N*N+(x+a)%N;if(!glow[c])for(let q=0;q<3;q++)color[c*3+q]*=1-k*(1-j/h)}}
for(let i=0;i<N*N;i++)if(!glow[i]){const g=.95+rnd()*.1;for(let q=0;q<3;q++)color[i*3+q]*=g}

const chunk=(n,d)=>{const b=Buffer.alloc(12+d.length);b.writeUInt32BE(d.length);b.write(n,4);d.copy(b,8);b.writeUInt32BE(zlib.crc32(b.subarray(4,8+d.length)),8+d.length);return b}
const png=(file,n,at)=>{const raw=Buffer.alloc((n*3+1)*n);for(let y=0;y<n;y++)for(let x=0;x<n;x++)for(let q=0;q<3;q++)raw[y*(n*3+1)+1+x*3+q]=Math.max(0,Math.min(255,Math.round(at(y*n+x,q)*255)))
 const h=Buffer.alloc(13);h.writeUInt32BE(n);h.writeUInt32BE(n,4);h[8]=8;h[9]=2
 fs.writeFileSync(new URL('../assets/models/hive-city/'+file,import.meta.url),Buffer.concat([Buffer.from([137,80,78,71,13,10,26,10]),chunk('IHDR',h),chunk('IDAT',zlib.deflateSync(raw,{level:9})),chunk('IEND',Buffer.alloc(0))]))}
png('Skyscraper color.png',N,(k,q)=>color[k*3+q]);png('Skyscraper glow.png',N,k=>glow[k]);png('Skyscraper rough.png',64,()=>1)
export {N,color,glow}
