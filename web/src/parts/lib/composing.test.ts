// 拼音打到一半（待定第 142 张）：WebKit 拼完那一下 isComposing 已经是 false、按键编号还是 229，两种都算；
// 网页里认按键的地方一律用 isComposing()，不直接看那个属性（防：哪一处又只看属性，拼完按的 ↩ 被当成「存」、Esc 被当成关窗口）。
// 各处按了以后没动静，在网页检查里按（web/checks/imeKeys.sh）。
import { expect, test } from 'vitest';
import { isComposing } from './composing';

test('正在拼、拼完那一下（按键编号 229）都算；平常按的不算', () => {
  expect(isComposing({ isComposing: true, keyCode: 229 })).toBe(true);
  expect(isComposing({ isComposing: false, keyCode: 229 })).toBe(true);
  expect(isComposing({ isComposing: false, keyCode: 13 })).toBe(false);
  expect(isComposing({ isComposing: false, keyCode: 27 })).toBe(false);
});

test('认按键的地方都用 isComposing()，没有直接看属性的', () => {
  const sources = import.meta.glob<string>(['/src/**/*.{ts,tsx}', '!/src/**/*.test.*', '!/src/design-spec/**', '!/src/**/fake/**'], {
    query: '?raw',
    import: 'default',
    eager: true,
  });
  expect(Object.keys(sources).length).toBeGreaterThan(300);
  // 它自己；公众号原版的框单独打包、不引用窗口那边，照它另写了一份（passKeys.ts 里写着）
  const own = new Set(['/src/parts/lib/composing.ts', '/src/original-page/lib/passKeys.ts']);
  const found = Object.entries(sources)
    .filter(([file]) => !own.has(file))
    .flatMap(([file, text]) => text.split('\n').flatMap((line, i) => (/\.isComposing\b/.test(line) ? [`${file}:${i + 1}`] : [])));
  expect(found).toEqual([]);
  expect(sources['/src/original-page/lib/passKeys.ts']).toContain('event.keyCode === 229');
});
