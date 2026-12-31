// A script-wide local used by a function above its declaration is nil there, and nothing says so until that line runs: it stopped every far block being drawn.
// shortcut: reads the text, not the syntax: a name that is also a parameter or local higher up in the file isn't checked. Use a real Luau linter if one is installed.
// node tools/test-declared-first.mjs
import fs from 'node:fs'
import path from 'node:path'
const root=path.join(import.meta.dirname,'../src')
const blank=s=>s.replace(/[^\n]/g,' ')
export function early(text){
 const found=[]
 const lines=text.replaceAll('\r','').replace(/--\[(=*)\[[\s\S]*?\]\1\]/g,blank).replace(/`[^`]*`|"(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*'|--[^\n]*/g,blank).split('\n')
 lines.forEach((line,i)=>{
  const names=line.match(/^local (?!function)([\w, :?{}[\]]+?)(=|$)/)
  for(const part of names?names[1].split(','):[]){
   const name=part.trim().match(/^\w+/)?.[0],above=lines.slice(0,i)
   if(!name||new RegExp(`(local|for)[^\\n=]*\\b${name}\\b|function[^\\n]*\\([^\\n]*\\b${name}\\b`).test(above.join('\n')))continue
   const use=new RegExp(`(^|[^\\w.:])${name}\\s*(\\+=|-=|[^\\w\\s=:]|$|\\s(?!=[^=]))`)
   above.forEach((l,j)=>{if(use.test(l))found.push(`${j+1}: ${name}, declared on line ${i+1}`)})
  }
 })
 return found
}
if(!early('local function f()\n\tn += 1\nend\nlocal n = 0').length||early('local n = 0\nlocal function f()\n\tn += 1\nend').length)throw Error('the check itself is broken')
const bad=fs.readdirSync(root,{recursive:true}).filter(f=>f.endsWith('.luau')).flatMap(f=>{
 const text=fs.readFileSync(path.join(root,f),'utf8')
 return text.length>4e5?[]:early(text).map(e=>`${f}:${e}`) // (longer: a mesh's numbers)
})
if(bad.length)throw Error('used before it is declared:\n'+bad.join('\n'))
console.log('Passed: nothing script-wide is used above its declaration')
