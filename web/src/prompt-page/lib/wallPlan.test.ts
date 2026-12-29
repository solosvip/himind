import { expect, test } from 'vitest';
import { keepPlan, planWall, shelfAt, steadyBy } from './wallPlan';

const space = { head: 44, between: 64, gap: 8, lid: 76, foot: 32 };
/** 两个一排，每排 100 高 */
const pairs = (entries: readonly { key: string }[]) =>
  Array.from({ length: Math.ceil(entries.length / 2) }, (_, row) => ({
    height: 100, boxes: entries.slice(row * 2, row * 2 + 2).map((_one, k) => ({ x: k * 58, y: 0, w: 50, h: 100 })),
  }));
const entries = (...keys: string[]): { key: string; spread?: { key: string }[]; turn?: number }[] => keys.map((key) => ({ key }));

test('一组一个标题，一排排往下摆', () => {
  const plan = planWall([
    { key: 'recent', name: '最近', count: 3, entries: entries('a', 'b', 'c') },
    { key: 9, name: '海报', count: 1, entries: entries('d') },
  ], pairs, space);
  expect(plan.heads).toEqual([{ key: 'recent', name: '最近', count: 3, empty: false, y: 0 }, { key: 9, name: '海报', count: 1, empty: false, y: 316 }]);
  expect(plan.rows).toEqual([{ top: 44, bottom: 144 }, { top: 152, bottom: 252 }, { top: 360, bottom: 460 }]);
  expect(plan.cells.map((one) => [one.key, one.row, one.box.x, one.box.y])).toEqual([['a', 0, 0, 44], ['b', 0, 58, 44], ['c', 1, 0, 152], ['d', 2, 0, 360]]);
  expect(plan.height).toBe(460);
});

test('空着的一组只有标题，和前后隔得一样开（防：刚建的分类哪儿都没有；两个标题叠在一起）', () => {
  const plan = planWall([
    { key: 7, name: '水彩', count: 0, entries: [] },
    { key: 9, name: '海报', count: 1, entries: entries('a') },
    { key: 12, name: '木刻', count: 0, entries: [] },
  ], pairs, space);
  expect(plan.heads.map((one) => [one.name, one.empty, one.y])).toEqual([['水彩', true, 0], ['海报', false, 108], ['木刻', true, 316]]);
  expect([plan.rows, plan.height]).toEqual([[{ top: 152, bottom: 252 }], 360]);
});

test('摊开着的合集：里面的接在它那一排下面，后面的往下让；收着时一点地方不占（防：摊开以后两排叠在一起）', () => {
  const [a, b, c] = entries('a', 'b', 'c'), group = (spread: boolean) => [
    { key: null, name: '', count: 6, entries: [a!, { ...b!, ...(spread && { spread: entries('x', 'y', 'z') }) }, c!] },
  ];
  const plan = planWall(group(true), pairs, space);
  // 那一块从 108 起：上面留 76，两排各 100、中间隔 8，底下留 32
  expect(plan.trays).toEqual([{ key: 'b', top: 108, height: 316 }]);
  expect(plan.cells.map((one) => [one.key, one.tray, one.row, one.box.y])).toEqual([
    ['a', null, 0, 0], ['b', null, 0, 0], ['x', 'b', 1, 184], ['y', 'b', 1, 184], ['z', 'b', 2, 292], ['c', null, 3, 432],
  ]);
  expect(plan.height).toBe(532);
  const shut = planWall(group(false), pairs, space);
  expect([shut.trays, shut.height, shut.byKey.get('c')!.box.y]).toEqual([[], 208, 108]);
});

test('同一排的两个合集都摊开：一块接一块不重叠，后摊开的紧挨着那一排（防：点了第二个，它摊在几屏以外，像没反应）', () => {
  const [a, b] = entries('a', 'b'), some = [{ ...a!, spread: entries('x'), turn: 0 }, { ...b!, spread: entries('y'), turn: 1 }];
  const { trays, height } = planWall([{ key: null, name: '', count: 2, entries: some }], pairs, space);
  expect(trays).toEqual([{ key: 'b', top: 108, height: 208 }, { key: 'a', top: 324, height: 208 }]);
  expect(height).toBe(532);
});

test('排出来一样的还用原来那份，真变了才换（防：标一颗星、换看中文，墙以为重排了，正滑着的停在半路）', () => {
  const plan = (...keys: string[]) => planWall([{ key: 9, name: '海报', count: keys.length, entries: entries(...keys) }], pairs, space);
  const first = plan('a', 'b', 'c'), more = plan('a', 'b', 'c', 'd');
  expect(keepPlan(null, first)).toBe(first);
  expect(keepPlan(first, plan('a', 'b', 'c'))).toBe(first);
  expect(keepPlan(first, more)).toBe(more);
});

test('不分组的没有标题，从最上面摆起', () => {
  const plan = planWall([{ key: null, name: '', count: 2, entries: entries('a', 'b') }], pairs, space);
  expect([plan.heads, plan.cells[0]!.box.y, plan.height]).toEqual([[], 0, 100]);
});

test('不照先后摆的一排（后面的提上来补空）：每一格还是它自己那条（防：点开的是另一条）', () => {
  const box = (x: number) => ({ x, y: 0, w: 50, h: 100 });
  const rows = () => [{ height: 100, boxes: [box(0), box(58)], order: [0, 2] }, { height: 100, boxes: [box(0)], order: [1] }];
  const plan = planWall([{ key: null, name: '', count: 3, entries: entries('a', 'b', 'c') }], rows, space);
  expect(plan.cells.map((one) => [one.key, one.row, one.box.x])).toEqual([['a', 0, 0], ['c', 0, 58], ['b', 1, 0]]);
});

test('每一格写着自己在哪一组；眼前头一条挪走了，别的大多数挪多少就补多少（防：给一条换个分类，整面墙跟着它跑到底下去）', () => {
  const plan = planWall([
    { key: 'recent', name: '最近', count: 1, entries: entries('a') },
    { key: 9, name: '海报', count: 1, entries: entries('b') },
  ], pairs, space);
  expect(plan.cells.map((one) => one.shelf)).toEqual(['recent', 9]);
  // 头两样：两格都是 -142；谁也不一样，照动得最少的。末一样：眼前的一条都没留下，不补
  expect([steadyBy([-234, -142, 90, -142]), steadyBy([-147, 361, 86, -92]), steadyBy([])]).toEqual([-142, 86, 0]);
});

test('滚到哪一组：标题过了那条线才算；展开着的把后面的往下推（防：展开一条，侧栏亮到下一组去）', () => {
  const heads = [{ key: 'recent' as const, name: '最近', count: 3, y: 0 }, { key: 9, name: '海报', count: 1, y: 316 }];
  expect([shelfAt(heads, -1), shelfAt(heads, 0), shelfAt(heads, 315), shelfAt(heads, 316)]).toEqual([null, 'recent', 'recent', 9]);
  expect(shelfAt(heads, 400, (y) => (y > 100 ? 500 : 0))).toBe('recent');
});
