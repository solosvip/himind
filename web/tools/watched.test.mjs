// 网页检查里「等到成立」（expect）用的那一句，见 checks/lib/checks.zsh 的 watched：由页面自己盯着条件，两遍都成立才算。
// 这一句要是松了，几千条检查会一起变成摆设，所以单独看着它：该红的还得红。
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import test from 'node:test';

const lib = fileURLToPath(new URL('../checks/lib/checks.zsh', import.meta.url));

/** 拿 zsh 拼出来的那一句，放进一个假页面里跑。shown：页面看得见（看不见的页面不出帧） */
function watch(condition, page = {}, { shown = true } = {}) {
  const sentence = execFileSync('zsh', ['-c', 'source "$1"; watched "$2"; print -rn -- "$REPLY"', 'zsh', lib, condition], { encoding: 'utf8' });
  const frame = (run) => (shown ? setTimeout(run, 16) : 0);
  return new Function('page', 'requestAnimationFrame', `return ${sentence}`)(page, frame);
}

test('一上来就成立：过', async () => assert.equal(await watch('page.on', { on: true }), true));

test('过一会儿才成立：等到了，过', async () => {
  const page = { on: false };
  setTimeout(() => { page.on = true; }, 300);
  assert.equal(await watch('page.on', page), true);
});

test('只成立一瞬（看第一遍时成立、第二遍已经不成立）：不过', async () => {
  let looks = 0;
  const page = { get on() { looks += 1; return looks === 1; } };
  assert.equal(await watch('page.on', page), false);
  assert.ok(looks > 50, `后来还一直看着：看了 ${looks} 遍`);
});

test('一直不成立、一直出错、结果不是正好 true：不过', async () => {
  const all = [watch('page.on', { on: false }), watch('page.gone.on', {}), watch('page.on', { on: '差了 3 像素' }), watch('page.on', { on: 1 })];
  assert.deepEqual(await Promise.all(all), [false, false, false, false]);
});

test('页面藏着、不出帧：照样看得完，不卡住', async () => {
  assert.equal(await watch('page.on', { on: true }, { shown: false }), true);
});
