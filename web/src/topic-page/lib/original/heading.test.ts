// 看原文那一页的题目写哪份条目、哪天查的（第 13 张知识库工单）。
import { expect, test } from 'vitest';
import { checkedOn, checkedWords, rankEntries, type Entry } from './heading';

const entry = (id: string, verdict: string | null = null): Entry => ({ id, title: id, summary: '', verdict, why: null, onTree: true });
const note = (entry: string, topic: string, on: readonly string[] = []) =>
  ({ entry, topic: { id: topic, name: topic }, checked: on.map((day) => ({ on: day })) });
const rank = (entries: Entry[], notes: ReturnType<typeof note>[], topic?: string) =>
  rankEntries({ entries, notes } as unknown as Parameters<typeof rankEntries>[0], topic).map((one) => one.id);

test('一条收藏拆出好几份：题目写和这个主题有关的那份；都没关系时先写有总评的，再看查过的句数', () => {
  const entries = [entry('甲'), entry('乙', '大体可信'), entry('丙'), entry('丁')], notes = [note('丙', '水温'), note('甲', '滤杯'), note('甲', '滤杯'), note('丁', '滤杯')];
  expect(rank(entries, notes, '水温')).toEqual(['丙', '乙', '甲', '丁']);
  expect(rank(entries, notes)).toEqual(['乙', '甲', '丙', '丁']);
});

test('一样的照原来的先后，给来的那份名单不动', () => {
  const entries = [entry('甲'), entry('乙')];
  expect(rank(entries, [])).toEqual(['甲', '乙']);
  rank(entries, [note('乙', '水温')], '水温');
  expect(entries.map((one) => one.id)).toEqual(['甲', '乙']);
});

test('写最近一回是哪天查的；一处都没查过的是空的', () => {
  const on = (...days: string[][]) => checkedOn(days.map((day) => note('甲', '水温', day)) as unknown as Parameters<typeof checkedOn>[0]);
  expect(on(['2026-12-03', '2026-12-20'], ['2026-12-11'])).toBe('2026-12-20');
  expect(on([], [])).toBeNull();
});

test('叶子那一排末尾写哪天查证的；没翻过网页、有总评的不写「未查证」（防：写着「大体可信」，旁边又说没查过）', () => {
  const words = (entries: Entry[], notes: ReturnType<typeof note>[]) =>
    checkedWords({ entries, notes } as unknown as Parameters<typeof checkedWords>[0], new Date(2026, 11, 30));
  expect(words([entry('甲')], [note('甲', '水温', ['2026-12-20'])])).toBe('12月20日查证');
  expect(words([entry('甲')], [note('甲', '水温')])).toBe('未查证');
  expect(words([entry('甲', '大体可信')], [note('甲', '水温')])).toBeNull();
  expect(words([entry('甲'), entry('乙', '大体可信')], [note('甲', '水温')])).toBeNull();
  expect(words([entry('甲')], [])).toBeNull();
});
