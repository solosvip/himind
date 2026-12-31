import { expect, test } from 'vitest';
import type { ComingItem } from '../../prompts';
import { hide, noticeOf } from './PageNotice';

const coming = (item: number, phase: ComingItem['phase'], problem: string | null = null): ComingItem => ({ item, phase, problem, kind: 'image', cover: null });
const none = { unset: false, stopped: null, coming: [], manual: false, off: false };

test('都好好的不说话；先说要用户动手的那件', () => {
  expect(noticeOf({ ...none, coming: [coming(1, 'finding'), coming(2, 'waiting', '稍后自动重试')] })).toBeNull();
  expect(noticeOf({ unset: true, stopped: '余额不足', coming: [coming(1, 'failed')], manual: true, off: false })).toMatchObject({ pick: 'promptGather' });
  expect(noticeOf({ ...none, stopped: '余额不足', coming: [coming(1, 'failed')], manual: true })).toMatchObject({ pick: null, text: '提示词整理已暂停：余额不足（稍后自动重试）' });
});

test('没给「自动归类」选模型的说一声，按钮选的是它；有没成的先说没成的；他自己关掉自动识别的不说', () => {
  expect(noticeOf({ ...none, manual: true })).toMatchObject({ pick: 'quickDecide', text: '未选择自动归类的模型，新收藏中的提示词不会自动识别' });
  expect(noticeOf({ ...none, coming: [coming(1, 'failed')], manual: true })).toMatchObject({ pick: null });
  expect(noticeOf({ ...none, manual: true, off: true })).toBeNull();
});

test('没成的写几条；都是同一个原因才写原因（防：三条里两条是别的原因，也说成超时）', () => {
  expect(noticeOf({ ...none, coming: [coming(1, 'failed', '超时'), coming(2, 'failed', '超时')] })?.text).toBe('2 条收藏的提示词整理失败：超时');
  expect(noticeOf({ ...none, coming: [coming(1, 'failed', '超时'), coming(2, 'failed', '余额不足')] })?.text).toBe('2 条收藏的提示词整理失败');
});

test('收起来以后同一件事不再提：先后不一样还是同一件，多了一条才算新的', () => {
  const mark = (...items: number[]) => noticeOf({ ...none, coming: items.map((item) => coming(item, 'failed')) })!.mark;
  expect(mark(7, 12)).toBe(mark(12, 7));
  expect(mark(7, 12, 30)).not.toBe(mark(7, 12));
});

test('收起一件，不把别的收起来的又翻出来（防：两行轮着冒，怎么都关不完）', () => {
  const state = { ...none, coming: [coming(7, 'failed')], manual: true };
  let hidden = hide([], noticeOf(state)!.mark);
  expect(noticeOf(state, hidden)?.pick).toBe('quickDecide');
  hidden = hide(hidden, noticeOf(state, hidden)!.mark);
  expect(noticeOf(state, hidden)).toBeNull();
  // 又多了一条没成的：只说这一件，再收起来，前面收起的「自动归类」不会回来
  const more = { ...state, coming: [coming(7, 'failed'), coming(8, 'failed')] };
  expect(noticeOf(more, hidden)?.text).toBe('2 条收藏的提示词整理失败');
  expect(noticeOf(more, hide(hidden, noticeOf(more, hidden)!.mark))).toBeNull();
});
