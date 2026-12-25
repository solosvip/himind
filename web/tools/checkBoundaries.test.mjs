// 模块边界检查自己的小测试：拿 tools/fixtures/ 里的例子跑 checkBoundaries.mjs，守规矩的放过，越界的拦住。
// 防：改 .dependency-cruiser.cjs 时把规则改松了、改坏了，所有越界引用都悄悄放过去。
// 跑法：在 web/ 里 npm run test:tools（npm run check 会跑）。
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';

const checker = fileURLToPath(new URL('./checkBoundaries.mjs', import.meta.url));
const check = (example) =>
  spawnSync(process.execPath, [checker, fileURLToPath(new URL(`./fixtures/${example}`, import.meta.url))], { encoding: 'utf8' });

test('守规矩的放过：外面经入口、模块之间经入口、模块自己的文件随便引用（里外两层互相引用也行）', () => {
  const r = check('clean');
  assert.equal(r.status, 0, r.stderr);
  assert.match(r.stdout, /查了 6 个文件/);
});

for (const [example, rule, edge] of [
  ['deep-from-app', 'entrypoint-boundary-from-app', 'src/main.ts → src/alpha/lib/impl.ts'],
  ['deep-across-modules', 'entrypoint-boundary-across-packages', 'src/beta/index.ts → src/alpha/lib/impl.ts'],
  ['circular', 'no-circular', 'src/alpha/index.ts → src/beta/index.ts'],
  ['circular-modules', 'no-circular-modules', 'src/alpha → src/beta'],
]) {
  test(`拦住 ${example}，说出是哪条规则、哪个引用`, () => {
    const r = check(example);
    assert.equal(r.status, 1);
    assert.ok(r.stderr.includes(`${rule}：${edge}`), r.stderr);
  });
}
