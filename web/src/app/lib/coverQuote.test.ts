import { expect, test } from 'vitest';
import { coverConfirm, totalPrice } from './coverQuote';

const quote = { count: 12, kept: 0, going: 0, price: 0.24, parallel: 4 };

test('几张一共多少钱：小数的零头不写出来（防：写成 0.7200000000000001 元）', () => {
  expect(totalPrice(0.24, 3)).toBe(0.72);
  expect(totalPrice(0.07, 380)).toBe(26.6);
  expect(totalPrice(0, 5)).toBe(0);
});

test('重做前问的：几张、约多少元；下过单的不算钱，正在画的不重复画；没填价格的不编一个数', () => {
  const many = coverConfirm(quote, null);
  expect(many.title).toBe('重做 12 个项目的封面？');
  expect(many.facts).toEqual([['生成图片', '12 张'], ['费用', '约 2.88 元']]);
  expect(many.detail).toBe('最多同时生成 4 张。原来的封面会保留，可随时换回。');
  const mixed = coverConfirm({ count: 1, kept: 2, going: 3, price: null, parallel: 4 }, null);
  expect(mixed.title).toBe('重做 3 个项目的封面？');
  expect(mixed.facts).toEqual([
    ['生成图片', '1 张'], ['费用', '按接口的价格计费'], ['继续获取', '2 张此前已提交，不再计费'], ['正在重做', '3 个，不重复生成'],
  ]);
  expect(mixed.detail).toBe('原来的封面会保留，可随时换回。');
  // 挑了两个、一个正在画：不写名字（防：写成正在画的那一个）
  expect(coverConfirm({ ...quote, count: 1, going: 1 }, null).title).toBe('重做 1 个项目的封面？');
  expect(coverConfirm({ ...quote, count: 0, kept: 1 }, 'tiny-lamp')).toMatchObject({
    title: '重做「tiny-lamp」的封面？', facts: [['继续获取', '1 张此前已提交，不再计费']],
  });
});
