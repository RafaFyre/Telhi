// Validate the packed Roblox geometry against the GLB exports and the layout table.
// node tools/test-shellrazers.mjs
import assert from "node:assert/strict";
import fs from "node:fs";
const read = path => fs.readFileSync(new URL("../"+path, import.meta.url),"utf8");
const layouts = read("src/shared/ShellrazerBounds.luau");
for (const [key, size] of [["Juvenile",18],["Adult",24]]) {
    const source = read("src/shared/Shellrazer"+key+"Geometry.luau");
    assert.match(source, /^--[^\n]*\nreturn\s*\{/, key+" must be an executable Luau module");
    const entries = [...source.matchAll(/\["([^"]+)"\]\s*=\s*"([0-9a-f]+)"/g)];
    const split = layouts.split(key+" = {")[1].split("\n\t},")[0];
    const bounds = new Map([...split.matchAll(/\["([^"]+)"\] = \{([^}]+)\}/g)].map(m=>[m[1],m[2].split(",").map(Number)]));
    const file = fs.readFileSync(new URL("../assets/models/shellrazers/"+key+".glb",import.meta.url));
    const gltf = JSON.parse(file.toString("utf8",20,20+file.readUInt32LE(12)));
    assert.equal(entries.length,size);
    assert.deepEqual(entries.map(e=>e[1]).sort(),[...bounds.keys()].sort());
    assert.deepEqual(entries.map(e=>e[1]).sort(),gltf.nodes.filter(n=>n.mesh!==undefined).map(n=>n.name).sort());
    let triangles=0;
    for (const [,id,hex] of entries) {
        const raw=Buffer.from(hex,"hex"), n=raw.readUInt16LE(0), start=2+6*n;
        assert.ok(n>=3 && start<raw.length && (raw.length-start)%7===0,id);
        const v=Array.from({length:n},(_,i)=>[0,2,4].map(d=>raw.readInt16LE(2+i*6+d)));
        const expected=bounds.get(id);
        [expected[3],expected[5],expected[4]].forEach((d,k)=>{
            const a=v.map(x=>x[k]);
            assert.ok(Math.abs((Math.max(...a)-Math.min(...a))/1000-d)<.002,id+" extents");
            assert.ok(Math.abs(Math.max(...a)+Math.min(...a))<=2,id+" center");
        });
        for (let i=start;i<raw.length;i+=7) {
            const p=[0,2,4].map(d=>v[raw.readUInt16LE(i+d)]);
            assert.ok(p.every(Boolean) && raw[i+6]<32,id+" face");
            const [a,b]=p.slice(1).map(x=>x.map((z,j)=>z-p[0][j]));
            assert.ok([a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]].some(x=>x!==0),id+" degenerate");
            triangles++;
        }
    }
    console.log(key+": "+size+" mesh nodes, "+triangles+" validated triangles");
}
