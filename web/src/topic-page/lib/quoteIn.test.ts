// 回收藏时标哪一句。
import { describe, expect, it } from 'vitest';
import type { Claim } from '../../bridge';
import { quoteIn } from './quoteIn';

const claim = (item: string, ...quotes: { text: string; state: 'found' | 'changed' | 'missing'; now?: string }[]) =>
  ({ supports: [{ item, quotes }] }) as unknown as Claim;

describe('回收藏时标哪一句', () => {
  const first = claim('x/1', { text: '水温用九十二度', state: 'found' });
  const picked = claim('x/1', { text: '闷蒸三十秒', state: 'changed', now: '闷蒸四十秒' });

  it('排在前面的说法先算，改过的原话标现在那一句', () => {
    expect(quoteIn([picked, first], 'x/1')).toBe('闷蒸四十秒');
  });

  it('选中那句没引这条收藏：标别的说法在里面引的', () => {
    expect(quoteIn([claim('web/2', { text: '别处的话', state: 'found' }), first], 'x/1')).toBe('水温用九十二度');
  });

  it('原文里找不到的原话不标', () => {
    expect(quoteIn([undefined, claim('x/1', { text: '删掉的一句', state: 'missing' })], 'x/1')).toBeUndefined();
  });
});
