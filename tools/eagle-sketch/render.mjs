// Draws the eagle concept shots to docs/eagle: node tools/eagle-sketch/render.mjs [hoard,guard,flight,scream,face]
import {execFileSync} from 'child_process';import fs from 'fs';import os from 'os';import path from 'path';import {fileURLToPath,pathToFileURL} from 'url';
const here=path.dirname(fileURLToPath(import.meta.url)),out=path.join(here,'../../docs/eagle'),tmp=fs.mkdtempSync(path.join(os.tmpdir(),'eagle-'));
const SIZE={hoard:[860,430,2.6],guard:[640,365,3.4],flight:[540,420,4.4],scream:[1190,1050,1.9],face:[860,430,2.6]},ALL=Object.keys(SIZE);
for(const n of process.argv[2]?.split(',')??ALL){const[w,h,k]=SIZE[n],png=path.join(tmp,n+'.png'),html=path.join(tmp,n+'.html');
 fs.writeFileSync(html,`<body style="margin:0"><script src="${pathToFileURL(path.join(here,'engine.js'))}"></script><script src="${pathToFileURL(path.join(here,'shots.js'))}"></script><script>const s=SHOTS['${n}'];page(s.v,s.K);s.draw();grain()</script>`);
 execFileSync('C:/Program Files/Google/Chrome/Application/chrome.exe',['--headless=new','--hide-scrollbars','--allow-file-access-from-files','--user-data-dir='+path.join(tmp,'prof'),`--window-size=${Math.round(w*k)},${Math.round(h*k)}`,'--screenshot='+png,pathToFileURL(html).href],{stdio:'ignore'});
 execFileSync('ffmpeg',['-v','error','-y','-i',png,'-q:v','2','-update','1',path.join(out,`${ALL.indexOf(n)+1}-${n}.jpg`)]);console.log(n)}
