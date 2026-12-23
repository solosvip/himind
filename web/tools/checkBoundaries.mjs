// 网页模块边界检查：跑 .dependency-cruiser.cjs 的规则，有违反就列出来、不通过。
// 比直接跑 depcruise 多守一件事：src 里每个 .ts / .tsx 都要真的被查到。dependency-cruiser 读不懂 TypeScript 时
// （比如 TypeScript 升到它还不认的 7）会一个文件都不查、照样说「没问题」，这里把这种情况也当没通过。
// 用法：node tools/checkBoundaries.mjs [要查的文件夹]，不写就查 web/ 自己；
// 写文件夹是给 tools/checkBoundaries.test.mjs 拿 tools/fixtures/ 里的例子验规则用的，那里要有 src/ 和 tsconfig.json。
import { spawnSync } from 'node:child_process';
import { readdirSync } from 'node:fs';
import { join } from 'node:path';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';

const web = fileURLToPath(new URL('..', import.meta.url));
const target = process.argv[2] ?? web;
const run = spawnSync(
  join(web, 'node_modules/.bin/depcruise'),
  ['src', '--config', join(web, '.dependency-cruiser.cjs'), '--output-type', 'json'],
  { cwd: target, encoding: 'utf8', maxBuffer: 64 << 20 },
);
if (!run.stdout) {
  console.error(run.stderr || 'depcruise 没有输出');
  process.exit(1);
}
const result = JSON.parse(run.stdout);

const sources = readdirSync(join(target, 'src'), { recursive: true })
  .map(String)
  .filter((p) => /\.tsx?$/.test(p))
  .map((p) => join('src', p));
const cruised = new Set(result.modules.map((m) => m.source));
const missed = sources.filter((p) => !cruised.has(p));
if (missed.length) {
  console.error(`✗ 模块边界：有 ${missed.length} 个文件没被查到（dependency-cruiser 读不懂这里的 TypeScript？看 package.json 里 typescript 的版本）：\n  ${missed.join('\n  ')}`);
  if (run.stderr) console.error(run.stderr);
  process.exit(1);
}

const violations = result.summary.violations.filter((v) => v.rule.severity === 'error');
if (violations.length) {
  // 每条违反后面附上那条规则自己的说明（写在 .dependency-cruiser.cjs 里，只有那一处）
  const rules = createRequire(import.meta.url)(join(web, '.dependency-cruiser.cjs')).forbidden;
  const why = (name) => rules.find((r) => r.name === name)?.comment ?? '';
  console.error('✗ 模块边界：有不许的引用（规则在 .dependency-cruiser.cjs）：');
  for (const v of violations) console.error(`  ${v.rule.name}：${v.from} → ${v.to}\n    ${why(v.rule.name)}`);
  process.exit(1);
}
console.log(`✓ 模块边界：查了 ${sources.length} 个文件，没有越界引用`);
