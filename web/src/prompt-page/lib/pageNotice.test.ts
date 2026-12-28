import { expect, test } from 'vitest';
import type { ComingItem } from '../../prompts';
import { noticeOf } from './PageNotice';

const coming = (item: number, phase: ComingItem['phase'], problem: string | null = null): ComingItem => ({ item, phase, problem, kind: 'image', cover: null });
const none = { unset: false, stopped: null, coming: [] };

test('都好好的不说话；先说要用户动手的那件', () => {
  expect(noticeOf({ ...none, coming: [coming(1, 'finding'), coming(2, 'waiting', '稍后自动重试')] })).toBeNull();
  expect(noticeOf({ unset: true, stopped: '余额不足', coming: [coming(1, 'failed')] })).toMatchObject({ act: 'pick' });
  expect(noticeOf({ ...none, stopped: '余额不足', coming: [coming(1, 'failed')] })).toMatchObject({ act: 'retry', text: '提示词整理已暂停：余额不足' });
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
