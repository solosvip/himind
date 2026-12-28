// 原文里找不到的那几句接在纸的最后；去那条收藏时标现在的写法（第 13 张知识库工单）。
import { expect, test } from 'vitest';
import type { Original, OriginalNote } from '../../../bridge';
import { sheetOf, wordsAt } from './sheetText';

const note = (over: Partial<OriginalNote>) => ({ at: [], quotes: [], text: '他说的大意', ...over }) as unknown as OriginalNote;
const original = (text: string[] | null, ...notes: OriginalNote[]) => ({ text, notes }) as unknown as Original;
const words = ({ rows }: ReturnType<typeof sheetOf>) => rows.map((row) => row.cells.flat().map((one) => one.text).join(''));

test('原文还在、有一句改没了：那句照当时的原话接在最后，照样画线；几句引着同一句的只写一遍', () => {
  const gone = { quotes: ['闷一分钟'] };
  const sheet = sheetOf(original(['先磨细一格，别的先别动'], note({ at: [{ block: 0, from: 0, to: 5 }], quotes: ['先磨细一格'] }), note(gone), note(gone)));
  expect(words(sheet)).toEqual(['先磨细一格，别的先别动', '闷一分钟']);
  expect(sheet.lost).toBe(1);
  expect([...sheet.noted]).toEqual([0, 1]);
  expect(sheet.cuts[1]!.flat().flatMap((one) => one.ends)).toEqual([1, 2]);
});

test('原文彻底没了：列当时的原话；没留下原话的写他说的大意（防：打开是一张白纸）', () => {
  const sheet = sheetOf(original(null, note({ quotes: ['滤纸不用冲', '一次冲三杯'] }), note({ text: '水温别超过九十度' })));
  expect(words(sheet)).toEqual(['滤纸不用冲', '一次冲三杯', '水温别超过九十度']);
  expect(sheet.lost).toBe(0);
});

test('原话有好几行：一行一行接着写，字的位置还对得上', () => {
  const sheet = sheetOf(original([], note({ quotes: ['  用了多少\n\n怎么冲的'] })));
  expect(words(sheet)).toEqual(['用了多少', '怎么冲的']);
  expect(sheet.cuts.every((cells) => cells.flat().every((one) => one.notes.length === 1))).toBe(true);
});

test('去那条收藏标的是现在原文里的写法，不是当时的；原文里找不到的、没点着哪一处的不标', () => {
  const one = original(['酸就先磨细两格'], note({ at: [{ block: 0, from: 2, to: 7 }], quotes: ['先磨细一格'] }), note({ quotes: ['闷一分钟'] }));
  expect(wordsAt(one, 0)).toBe('先磨细两格');
  expect(wordsAt(one, 1)).toBeUndefined();
  expect(wordsAt(one, null)).toBeUndefined();
  expect(wordsAt(original(null, note({ at: [] })), 0)).toBeUndefined();
});
