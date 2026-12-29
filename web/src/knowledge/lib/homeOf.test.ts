import { expect, test } from 'vitest';
import { homeOf } from './homeOf';

test('长在知识树上的那一样去它长进的头一个主题；有自己一页的、一句都没长上去的照旧去条目页（防：点一条提示词，跳到了主题页）', () => {
  const topics = [{ id: 'n1', name: '水温' }, { id: 'n2', name: '滤杯' }];
  expect(homeOf({ direction: { onTree: true }, topics })).toEqual({ id: 'n1', name: '水温' });
  expect(homeOf({ direction: { onTree: true }, topics: [] })).toBeUndefined();
  expect(homeOf({ direction: { onTree: false }, topics })).toBeUndefined();
});
