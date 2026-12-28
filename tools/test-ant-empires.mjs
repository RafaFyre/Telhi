// The red ants are the black ones' models repainted by color (Units.RED), so every ant model must be painted in exactly those colors, and the
// far-view renderer must use the same ones. node tools/test-ant-empires.mjs
import fs from 'node:fs'
import assert from 'node:assert'
const read=f=>fs.readFileSync(new URL('../'+f,import.meta.url),'utf8').replaceAll('\r','')
const units=read('src/shared/Units.luau')
const block=units.slice(units.indexOf('Units.RED ='),units.indexOf('for i = 1, #Units.list'))
const pairs=[...block.matchAll(/fromRGB\((\d+), (\d+), (\d+)\), Color3\.fromRGB\((\d+), (\d+), (\d+)\)/g)].map(m=>m.slice(1).map(Number))
assert.equal(pairs.length,2,'skin and eyelids')
const drawn=[...units.matchAll(/model = "(Ant[^"]*)"/g)].map(m=>m[1])
for(const model of new Set(drawn)){
 const xml=read(`src/shared/Models/Bugs/${model}.rbxmx`)
 for(const [r,g,b] of pairs) assert(xml.includes(`>${0xFF000000+(r<<16)+(g<<8)+b}<`),`${model} has no part in ${[r,g,b]}: its red twin would stay black there`)
}
const render=read('tools/render-frames.py')
for(const p of pairs) assert(render.includes(`(${p.slice(0,3).join(', ')}): (${p.slice(3).join(', ')})`),'render-frames.py paints the red ants as Units.RED does')
console.log('Passed: every ant model turns red, near and far')
