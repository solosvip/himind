// 纸的名单和怎么画（第 1 段第 37 张工单，照新原型 检查/纸的不透明度.js 改写）
import { expect, test } from 'vitest';
import { isPaperName } from '../../bridge';
import { alphaOf, DEFAULT_PAPER, MAX_ALPHA, MIN_ALPHA, paperById, paperLayer, PAPERS, seesThrough } from './papers';

test('名单：白、米灰、淡蓝（白排第一，待定第 45 张）；名字都是后台记得下的写法', () => {
  expect(PAPERS.map((paper) => paper.name)).toEqual(['白', '米灰', '淡蓝']);
  // 防：名单里写了个后台拒收的名字，选了以后永远存不上
  expect(PAPERS.every((paper) => isPaperName(paper.id))).toBe(true);
  expect(new Set(PAPERS.map((paper) => paper.id)).size).toBe(PAPERS.length);
});

test('没选过是白纸；后台记着名单里没有的纸（以后删掉的那种）也当白纸', () => {
  expect(DEFAULT_PAPER).toBe('white');
  expect(paperById('white').name).toBe('白');
  expect(paperById('paper-deleted-later').name).toBe('白');
  // 防：以前选过侧栏色、透明的，打开以后画不出纸
  expect(['side', 'none'].map((id) => paperById(id).name)).toEqual(['白', '白']);
  // 以前选过淡蓝的，打开还是淡蓝（名字没变）
  expect(paperById('blue').name).toBe('淡蓝');
});

test('不透明度：没调过是拉满；调过的照调过的，夹在 75%～100% 里', () => {
  const mi = paperById('mi');
  // 最透 75%：真窗口里后面是黑的时，再透纸上的次要小字就不到 4.5:1
  expect([MIN_ALPHA, MAX_ALPHA]).toEqual([75, 100]);
  expect(alphaOf(mi, {})).toBe(100);
  // 每种纸各记各的：调白纸不影响米灰
  expect(alphaOf(mi, { white: 40 })).toBe(100);
  expect(alphaOf(mi, { mi: 80 })).toBe(80);
  // 防：以前调到 30%～75% 的（新原型的最透是 30%），照旧画一张透得看不清字的纸
  expect(alphaOf(mi, { mi: 40 })).toBe(75);
  expect(alphaOf(mi, { mi: 10 })).toBe(75);
  expect(alphaOf(mi, { mi: 120 })).toBe(100);
});

test('画法：拉满就是令牌的颜色（和改纸以前一模一样）；往回拉按不透明度和透明混', () => {
  expect(paperLayer(paperById('white'), 100)).toBe('linear-gradient(var(--paper-white), var(--paper-white))');
  expect(paperLayer(paperById('mi'), 80)).toBe('linear-gradient(color-mix(in srgb, var(--paper-mi) 80%, transparent), color-mix(in srgb, var(--paper-mi) 80%, transparent))');
});

test('画法：淡蓝从顶上的淡蓝往下淡成白，停在令牌写的位置；往回拉两头一起变透', () => {
  expect(paperLayer(paperById('blue'), 100)).toBe('linear-gradient(var(--paper-blue-top), var(--paper-white) var(--paper-blue-stop))');
  expect(paperLayer(paperById('blue'), 75)).toBe(
    'linear-gradient(color-mix(in srgb, var(--paper-blue-top) 75%, transparent), color-mix(in srgb, var(--paper-white) 75%, transparent) var(--paper-blue-stop))',
  );
});

test('透不透出玻璃：拉满不透，往回拉过就透', () => {
  expect(seesThrough(100)).toBe(false);
  expect(seesThrough(99)).toBe(true);
  expect(seesThrough(MIN_ALPHA)).toBe(true);
});
