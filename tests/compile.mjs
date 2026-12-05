// 모든 .luau 파일을 실제 Luau 컴파일러(WASM)로 컴파일해 문법 오류를 찾는다.
// 사용법: npm test (tests 폴더에서)
import { LuauState } from 'luau-web'
import fs from 'fs'
import path from 'path'
const root = path.resolve(process.argv[2] || '../src')
const files = []
const walk = d => { for (const f of fs.readdirSync(d)) { const p = path.join(d, f); if (fs.statSync(p).isDirectory()) walk(p); else if (p.endsWith('.luau')) files.push(p) } }
walk(root)
const state = await LuauState.createAsync()
let bad = 0
for (const f of files) {
  const src = fs.readFileSync(f, 'utf8')
  const r = state.loadstring(src, path.relative(root, f), false)
  if (typeof r === 'string') { bad++; console.log('FAIL', path.relative(root, f), r) }
}
console.log(`${files.length} files, ${bad} compile errors`)
process.exit(bad ? 1 : 0)
