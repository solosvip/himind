import { expect, test } from 'vitest';
import type { Prompt } from '../../bridge';
import { faceOf, fillIn, fillsIn, hasFaces, inChinese, inFace, laidBy } from './face';
import { filledText } from './fill';
import { createView } from './view';

const slotsIn = (text: string) => [...text.matchAll(/\[[^\]]+\]/g)].map((one) => ({ at: one.index, length: one[0].length }));
const TEXT = 'A [SHADE] lamp in [CITY], [CITY] again, [TINT] light', ZH = '[城市]里一盏[颜色]的灯，又是[城市]，[颜色]的光';
/** 中文里的四处依次是原文的第几处：先后不一样，两种颜色译成了一样的 */
const OF = [1, 0, 2, 3];
const segment = (at: number) => ({ start: at, end: at + 1, at, length: 1, line: null });
const made = (over: Partial<Prompt> = {}): Prompt => ({
  id: 7, kind: 'image', category: 1, filed: false, title: '巷子里的夜', line: null, text: TEXT, foreign: true,
  chinese: { text: ZH, slots: slotsIn(ZH).map((one, n) => ({ ...one, of: OF[n]! })), segments: [] }, translation: null, model: null,
  references: 0, slots: slotsIn(TEXT), segments: [], media: [], item: 7, source: 'x', author: '', handle: null, url: '', published: null,
  saved: new Date(0), starred: false, heard: null, collection: null, steps: [], trashed: null, ...over,
});

test('中文的那份只换了字，一直是同一份（防：每问一回都是新的，墙上那一格跟着重画）', () => {
  const prompt = made(), chinese = inChinese(prompt)!;
  expect(chinese).toMatchObject({ id: 7, title: '巷子里的夜', text: ZH });
  expect(inChinese(prompt)).toBe(chinese);
  expect([faceOf(prompt), faceOf(chinese)]).toEqual(['original', 'chinese']);
  expect(inChinese(made({ chinese: null }))).toBeNull();
});

test('有中文的、外文能翻的才能换着看；废纸篓里的不翻（防：扔掉的还花钱翻一遍）', () => {
  const trashed = new Date(0), none = { chinese: null };
  expect([made(), made(none), made({ trashed }), made({ ...none, trashed }), made({ ...none, foreign: false })].map(hasFaces))
    .toEqual([true, true, true, false, false]);
});

test('平时看中文，还没有中文的看原文；换过的照他换的。搜的词写在另一份里的先给那一份，自己换回去的照他换的，换一个词再重新看', () => {
  const view = createView(), prompt = made(), face = () => faceOf(inFace(prompt, view.get()));
  expect(faceOf(inFace(made({ chinese: null }), view.get()))).toBe('original');
  const seen = [face()];
  view.narrow({ q: 'lamp' });
  seen.push(face());
  view.look(7, 'chinese');
  seen.push(face());
  view.narrow({ q: 'lamp poster' });
  seen.push(face());
  // 题目里的两份都有：还是平时看的那份
  view.narrow({ q: '巷子' });
  seen.push(face());
  view.look(7, 'original');
  view.narrow({ q: '' });
  seen.push(face());
  view.narrow({ q: '灯' });
  seen.push(face());
  expect(seen).toEqual(['chinese', 'original', 'chinese', 'original', 'chinese', 'original', 'chinese']);
});

test('填的字两份通用：照原文那几处的名字记，译成一样的两处一起填；填回原样的不算填过', () => {
  const view = createView(), prompt = made(), chinese = inChinese(prompt)!, fills = () => view.get().fills.get(7);
  fillIn(view, prompt, '[CITY]', '旧港');
  expect(filledText(chinese, fillsIn(chinese, fills()))).toBe('旧港里一盏[颜色]的灯，又是旧港，[颜色]的光');
  fillIn(view, chinese, '[颜色]', '青');
  expect(fills()).toEqual({ '[CITY]': '旧港', '[SHADE]': '青', '[TINT]': '青' });
  expect(filledText(prompt, fillsIn(prompt, fills()))).toBe('A 青 lamp in 旧港, 旧港 again, 青 light');
  fillIn(view, chinese, '[颜色]', '[颜色]');
  expect(fills()).toEqual({ '[CITY]': '旧港' });
  // 没动过的一直是同一份：全文不用重画
  expect(fillsIn(chinese, fills())).toBe(fillsIn(chinese, fills()));
});

test('墙照原文那几段排，换着看时不动；中文对不上段的照中文排', () => {
  const same = made({ segments: [segment(0), segment(1)], chinese: { text: ZH, slots: [], segments: [segment(2), segment(3)] } });
  const lost = made({ segments: [segment(0), segment(1)], chinese: { text: ZH, slots: [], segments: [] } });
  expect(laidBy(inChinese(same)!)).toBe(same);
  expect(laidBy(inChinese(lost)!)).toBe(inChinese(lost));
  expect(laidBy(same)).toBe(same);
});
