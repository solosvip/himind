import { describe, expect, test } from 'vitest';
import type { EditBatch, EditPlace, EditRow } from '../../bridge';
import { changesOf, chartOf, countsOf, didText, isTitled, leadText, shownIn, sortedOf, spotOf, tabsOf } from './readEdits';

let next = 1;
const place = (id: number | null, name: string, up: string | null = null): EditPlace => ({ id, name, up });
const row = (item: number | null, change: Partial<EditRow> = {}): EditRow => ({
  ...{ id: next++, kind: 'filed', state: 'done', item, place: null, from: [], to: [], options: [] },
  ...{ on: false, text: null, was: null, known: null, prompt: null, quote: null, mine: false, why: null, note: null, ...change },
});
const [cook, photo, camp] = [place(1, '做菜'), place(2, '影像'), place(9, '露营')];
const made = (change: Partial<EditRow> = {}) => row(null, { kind: 'made', place: camp, ...change });
const batch = (rows: EditRow[], change: Partial<EditBatch> = {}): EditBatch => ({
  id: 3, kind: 'sort', title: '整理尚未归类的', state: 'done', problem: null, beganAt: new Date(0), total: 20, seen: 20, unsorted: 10,
  counts: new Map([[1, 4], [2, 8]]), looked: null, rows, ...change,
});
const order = ({ id }: EditPlace) => [2, 1, 9].indexOf(id ?? 0);

describe('归过一遍类的，分四格', () => {
  const rows = [
    row(11, { to: [cook] }), row(12, { to: [photo] }), row(13, { to: [cook] }), made(), row(14, { to: [camp] }),
    row(15, { from: [cook], to: [photo] }), row(16, { from: [photo], to: [cook], mine: true }), row(17, { state: 'unsure', options: [cook, photo] }),
  ];

  test('归好的照侧栏的顺序，正看着它归的照先来后到（防：看着看着，新的一组插到上面去）', () => {
    const names = (sorted: ReturnType<typeof sortedOf>) => sorted.fit.map((one) => one.place.name);
    expect(names(sortedOf(batch(rows), order))).toEqual(['影像', '做菜']);
    expect(names(sortedOf(batch(rows)))).toEqual(['做菜', '影像']);
    const sorted = sortedOf(batch(rows), order);
    expect(countsOf(sorted)).toEqual({ fit: 3, made: 1, wrong: 2, ask: 1 });
    expect([sorted.wrong.ai.map((one) => one.item), sorted.wrong.mine.map((one) => one.item)]).toEqual([[15], [16]]);
  });

  test('新建的那一类撤掉了没有编号，还认得出是它；拿不准的点过放哪，仍在「拿不准」', () => {
    const gone = place(null, '露营');
    const undone = [made({ place: gone, state: 'undone' }), row(14, { to: [gone], state: 'undone' }), row(17, { to: [cook], options: [cook] })];
    const sorted = sortedOf(batch(undone), order);
    expect([sorted.fit.length, sorted.made[0]?.rows.length, sorted.ask.length]).toEqual([0, 1, 1]);
  });

  test('照标注给新建的那一类改了名：先放的几条、改名以后放进去的，还是同一类，右边也是一行（防：改个名，裂成两类）', () => {
    const later = place(9, '出门露营'), renamed = [made(), row(14, { to: [camp] }), row(15, { to: [later] })];
    const { fit, made: own } = sortedOf(batch(renamed), order);
    expect([fit.length, own.map((one) => one.rows.length)]).toEqual([0, [2]]);
    expect(chartOf(batch(renamed), order).bars.map((one) => one.now)).toEqual([2]);
  });

  test('照标注改好的一处现在在哪一格，在不在收着的那几条里（防：换到别的格子去了，用户以为没改）', () => {
    const [shelf, wrong] = [made(), row(31, { from: [cook], to: [photo] })], many = [21, 22, 23, 24].map((id) => row(id, { to: [cook] }));
    const sorted = sortedOf(batch([...many, shelf, row(30, { to: [camp] }), wrong]), order), shut = sorted.fit[0]!.key, none = new Set<string>();
    expect([many[0]!, many[3]!, shelf, wrong].map((one) => spotOf(sorted, one.id, none))).toEqual([
      { tab: 'fit', shut: null }, { tab: 'fit', shut }, { tab: 'made', shut: null }, { tab: 'wrong', shut: null },
    ]);
    expect(spotOf(sorted, many[3]!.id, new Set([shut]))).toEqual({ tab: 'fit', shut: null });
    expect(spotOf(sorted, 9999, none)).toBeNull();
  });

  test('没查放错的不列那一格，只查了放错的就那一格', () => {
    const none = { fit: 0, made: 0, wrong: 0, ask: 0 };
    expect(tabsOf({ unsorted: 10, total: 10 }, none)).toEqual(['fit', 'made', 'ask']);
    expect(tabsOf({ unsorted: 0, total: 30 }, none)).toEqual(['wrong']);
    expect(tabsOf({ unsorted: 0, total: 30 }, { ...none, ask: 2 })).toEqual(['wrong', 'ask']);
  });

  test('一组先列三条，展开了才算后面的：换着看下一条照这个走', () => {
    const many = sortedOf(batch([21, 22, 23, 24].map((id) => row(id, { to: [cook] }))), order), [shelf] = many.fit;
    expect(shownIn(many, 'fit', new Set())).toEqual([21, 22, 23]);
    expect(shownIn(many, 'fit', new Set([shelf!.key]))).toEqual([21, 22, 23, 24]);
  });

  test('最上面那句照眼下的样子写：撤了几条、拿不准的还剩几条（防：点着放好了三条，还写着 7 条拿不准）', () => {
    const say = (rows: EditRow[], tab: 'fit' | 'made' | 'wrong' | 'ask', change: Partial<EditBatch> = {}) =>
      leadText(batch(rows, change), tab, sortedOf(batch(rows), order));
    expect(say(rows, 'fit')).toBe('20 条都看过了，这 3 条放进了现有的分类。');
    expect(say([row(1, { to: [cook] }), row(2, { to: [cook], state: 'undone' })], 'fit')).toBe('20 条都看过了，这 1 条放进了现有的分类；撤销了 1 条。');
    expect(say(rows, 'fit', { state: 'stopped', seen: 8 })).toBe('看了 8 / 20 条，已停止。这 3 条放进了现有的分类。');
    expect(say(rows, 'made', { state: 'failed', problem: '余额不足' })).toBe('这 1 条现有的分类都放不进，新建了一个。');
    expect(say(rows, 'wrong')).toBe('已经分好的里面，这 2 条放错了，已改好。');
    const unsure = (id: number) => row(id, { state: 'unsure', options: [cook] }), put = (id: number) => row(id, { to: [cook], options: [cook] });
    expect(say([unsure(1), unsure(2)], 'ask')).toBe('这 2 条拿不准，没有动。点一下放进哪一类。');
    expect(say([unsure(1), put(2)], 'ask')).toBe('还有 1 条拿不准，没有动。点一下放进哪一类。');
    expect(say([put(1), put(2)], 'ask')).toBe('拿不准的 2 条都放好了。');
    expect(say([], 'wrong')).toBe('已经分好的里面，没有放错的。');
    expect(say(rows, 'fit', { state: 'running', seen: 8 })).toBe('看了 8 / 20 条');
  });

  test('右边每类几条：新建的在最上面，其余照多了几条排；撤一处只有它自己变，先后不动', () => {
    const chart = chartOf(batch(rows), order), names = chart.bars.map((one) => one.place.name);
    expect(chart.unsorted).toEqual({ was: 10, now: 6 });
    expect(chart.bars.map((one) => [one.place.name, one.was, one.now])).toEqual([['露营', 0, 1], ['做菜', 4, 6], ['影像', 8, 9]]);
    const less = chartOf(batch(rows.map((one, at) => (at < 3 && one.to[0] === cook ? { ...one, state: 'undone' } : one))), order);
    expect(less.bars.map((one) => one.place.name), '防：撤一处，右边几条跟着跳').toEqual(names);
    expect([less.bars[1]!.now, less.most, less.unsorted!.now]).toEqual([4, chart.most, 8]);
    const none = chartOf(batch(rows.map((one) => ({ ...one, state: 'undone' as const }))), order);
    expect(none.bars[0], '连新建的也撤了：还占着那一行，不再写「新建」').toMatchObject({ made: true, gone: true, now: 0 });
    expect(chartOf(batch(rows, { unsorted: 0 }), order).unsorted, '只查放错的').toBeNull();
  });
});

test('点名改的：改分类自己的另列，同一条改了几样的摆在一起', () => {
  const { own, items } = changesOf(batch([made(), row(5, { to: [camp] }), row(6, { kind: 'starred', on: true }), row(5, { kind: 'starred', on: true })]));
  expect(own.map((one) => one.kind)).toEqual(['made']);
  expect([...items].map(([id, rows]) => [id, rows.length])).toEqual([[5, 2], [6, 1]]);
});

test('改了什么写成几个字：标星、改名、挪到哪、并进哪', () => {
  const said = [
    row(1, { kind: 'starred', on: true }), row(1, { kind: 'trashed', on: false }), row(null, { kind: 'renamed', place: photo, text: '影视' }),
    row(null, { kind: 'moved', place: cook, from: [photo], to: [] }), row(null, { kind: 'merged', place: cook, to: [photo] }),
    row(1, { kind: 'reason', text: '写作用', on: false }),
  ].map((one) => didText(one));
  expect(said).toEqual(['已标星', '已放回', '「影像」改名为「影视」', '「做菜」从「影像」下面挪到了最上层', '「做菜」并进了「影像」', '去掉了收藏原因「写作用」']);
});

test('改知识库、改提示词的写成几个字：哪一页、哪一句、改成什么；整页的和一句的说法不同', () => {
  const page = { topic: 'n1', name: '手冲咖啡', claim: null, said: null, section: null, passage: null }, claim = { ...page, claim: 's1', said: '水温 92 度' };
  const said = [
    row(null, { kind: 'worded', known: { ...page, claim: 's1' }, was: '一分半', text: '两分钟' }),
    row(null, { kind: 'worded', known: { ...page, section: '结论' }, was: '一分半', text: '' }),
    row(null, { kind: 'marked', known: claim, was: 'single', text: 'wrong' }),
    row(null, { kind: 'moved', known: claim, was: '手冲咖啡', text: '烧水' }), row(null, { kind: 'moved', known: page, was: '做饭', text: '喝的' }),
    row(null, { kind: 'removed', known: claim }), row(null, { kind: 'removed', known: page }),
    row(null, { kind: 'noted', known: page, was: '旧简介' }), row(null, { kind: 'starred', known: page, on: true }),
    row(null, { kind: 'renamed', prompt: { id: 3, title: '雪夜' }, was: '写一段雪夜', text: '雪夜' }),
    row(null, { kind: 'moved', prompt: { id: 3, title: '雪夜' }, was: '文字 › 其他', text: '文字 › 写作' }),
    row(null, { kind: 'trashed', prompt: { id: null, title: '雪夜' }, on: true }),
  ].map((one) => didText(one));
  expect(said).toEqual([
    '「手冲咖啡」里的一句改为「两分钟」', '「手冲咖啡」的「结论」里，去掉了「一分半」', '「手冲咖啡」里的「水温 92 度」标为有误', '「水温 92 度」挪到了「烧水」',
    '「手冲咖啡」挪到了「喝的」', '从「手冲咖啡」拿掉了「水温 92 度」', '删除了主题「手冲咖啡」', '去掉了「手冲咖啡」的简介', '「手冲咖啡」已标星',
    '提示词「写一段雪夜」改名为「雪夜」', '提示词「雪夜」挪到了「文字 › 写作」', '提示词「雪夜」已移到废纸篓',
  ]);
});

test('几处全在同一页、题目上写着是哪一页：一行行不再重复页名（防：五行都从「手冲咖啡」念起）', () => {
  const page = { topic: 'n1', name: '手冲咖啡', claim: null, said: null, section: null, passage: null }, claim = { ...page, claim: 's1', said: '水温 92 度' };
  const rows = [
    row(null, { kind: 'worded', known: { ...page, claim: 's1' }, was: '一分半', text: '两分钟' }),
    row(null, { kind: 'worded', known: { ...page, section: '结论' }, was: '大概', text: '' }),
    row(null, { kind: 'marked', known: claim, was: 'single', text: 'wrong' }), row(null, { kind: 'moved', known: claim, was: '手冲咖啡', text: '烧水' }),
    row(null, { kind: 'removed', known: claim }), row(null, { kind: 'noted', known: page, was: '旧简介', text: '新简介' }),
    row(null, { kind: 'starred', known: page, on: true }), row(null, { kind: 'moved', known: page, was: '做饭', text: '喝的' }),
  ];
  expect(rows.map((one) => didText(one, isTitled({ title: '修改「手冲咖啡」', rows })))).toEqual([
    '「一分半」改为「两分钟」', '「结论」里，去掉了「大概」', '「水温 92 度」标为有误', '「水温 92 度」挪到了「烧水」',
    '拿掉了「水温 92 度」', '简介改为「新简介」', '已标星', '挪到了「喝的」',
  ]);
  const other = row(null, { kind: 'starred', known: { ...page, name: '烧水' }, on: true });
  const apart = [{ title: '修改「手冲咖啡」', rows: [...rows, other] }, { title: '改几处', rows }, { title: '标星', rows: [] }];
  expect(apart.map(isTitled), '混着别的页、题目上没写的照旧写全').toEqual([false, false, false]);
});
