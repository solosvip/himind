import { expect, test } from 'vitest';
import { projectColor } from './projectColor';
import { starChart } from './starChart';

const svg = (color: string, id = '910000001', name = 'tiny-lamp') =>
  decodeURIComponent(starChart({ id, owner: 'made-up-author', name, color, icon: 'github' }));
/** 星星、连线在哪 */
const places = (text: string) => [...text.matchAll(/ (?:cx|cy|points|d|x1|y1|x2|y2)="([^"]*)"/g)].map((one) => one[1]).join(' ');

test('同一个项目每次画出来一个字不差，换了颜色星星还在原处；别的项目是另一张（防：关掉再开换了一张，认不出来）', () => {
  expect(svg('#2563EB')).toBe(svg('#2563EB'));
  expect(svg('#DB2777')).not.toBe(svg('#2563EB'));
  expect(places(svg('#DB2777'))).toBe(places(svg('#2563EB')));
  expect(places(svg('#2563EB', '910000002'))).not.toBe(places(svg('#2563EB')));
});

test('名字里的特殊记号照写成字（防：一个 & 让整张图画不出来）', () => {
  expect(svg('#2563EB', '1', 'a<b>&"c')).toContain('a&lt;b>&amp;"c');
});

test('特别长的名字缩小到放得下，再长就省略', () => {
  const long = svg('#2563EB', '1', 'an-extremely-long-repository-name-for-testing-truncation');
  expect(long).toContain('…');
  expect(long).not.toContain('truncation<');
});

const category = (id: number, path: string, parent: number | null = null) => ({ id, path, parent });

test('颜色照分类：先建好的各有一种，子分类跟着上一层，没归类的、「其他」是灰的', () => {
  expect(projectColor(category(1, '开发与编程'))).toBe('#2563EB');
  expect(projectColor(category(2, '开发与编程 › 命令行', 1))).toBe('#2563EB');
  expect(projectColor(undefined)).toBe('#6B7280');
  expect(projectColor(category(3, '其他'))).toBe('#6B7280');
});

test('自己建的照编号取，改名不变色，子分类和上一层一样', () => {
  expect(projectColor(category(40, '周末想玩的'))).toBe(projectColor(category(40, '有空再看')));
  expect(projectColor(category(41, '周末想玩的 › 游戏', 40))).toBe(projectColor(category(40, '周末想玩的')));
});
