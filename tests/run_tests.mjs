// Roblox 목(mock) 위에서 순수 로직 모듈(Doneness, Localize, Menu, OrderService 정산)을 실행한다.
import { LuauState } from 'luau-web'
import fs from 'fs'
import path from 'path'
import { fileURLToPath } from 'url'
const here = path.dirname(fileURLToPath(import.meta.url))
const root = path.resolve(process.argv[2] || path.join(here, '..'))
const state = await LuauState.createAsync({
  __readFile: (p) => fs.existsSync(p) ? fs.readFileSync(p, 'utf8') : null,
})
const harness = fs.readFileSync(path.join(here, 'logic_harness.luau'), 'utf8')
// loadstring을 Luau 쪽에서 쓸 수 있도록 전달
state.env.global.set('__compile', (src, name) => state.loadstring(src, name, true))
const fn = state.loadstring(harness, 'harness', true)
const failed = await fn(root)
process.exit(Number(failed) ? 1 : 0)
