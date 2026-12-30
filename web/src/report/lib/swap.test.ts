import { expect, test } from 'vitest';
import type { Report, ReportBlock } from '../../bridge';
import { changingAt, swapped } from './swap';

const say = (text: string, changing?: true): ReportBlock => ({ kind: 'text', text, ...(changing && { changing }) });
const was = [say('一'), say('二', true), say('三')];

test('改好了的是哪几块：前后没动的不算（防：改一段，整份报告都闪一下）', () => {
  expect(swapped(was, [say('一'), say('二，细一点'), say('三')])).toEqual({ from: 1, after: 1, end: 2 });
  expect(swapped(was, [say('一'), say('二'), say('二半'), say('三')]), '原来那段留着、多了一段：只亮多出来的').toEqual({ from: 2, after: 1, end: 3 });
  expect(swapped(was, [say('一'), say('三')]), '拿掉一段：没有要亮的，后面的往上挪').toEqual({ from: 1, after: 1, end: 1 });
  expect(swapped(was, [say('一'), say('二'), say('三')]), '只是改完了、没变').toBeNull();
  expect(swapped([say('一'), say('一')], [say('一')])).toEqual({ from: 1, after: 0, end: 1 });
});

test('一步步里的一步也各算一截：只动那一步，前后几步不算（防：细化第二步，整串都闪）', () => {
  const step = (text: string) => ({ text: text.replace('改', ''), figures: [], ...(text.includes('改') && { changing: true as const }) });
  const steps = (...texts: string[]): ReportBlock => ({ kind: 'list', ordered: true, items: texts.map(step) });
  const list = [say('一'), steps('折', '撑改', '压'), say('三')];
  expect(changingAt({ blocks: list } as Report)).toBe(2);
  expect(changingAt({ blocks: was } as Report)).toBe(1);
  expect(changingAt({ blocks: [say('一'), steps('折')] } as Report)).toBe(-1);
  expect(swapped(list, [say('一'), steps('折', '撑开一点', '压'), say('三')])).toEqual({ from: 2, after: 2, end: 3 });
  expect(swapped(list, [say('一'), steps('折', '撑', '再撑', '压'), say('三')]), '一步拆成两步').toEqual({ from: 3, after: 2, end: 4 });
  expect(swapped(list, [say('一'), steps('折', '撑', '压'), say('三')])).toBeNull();
});
