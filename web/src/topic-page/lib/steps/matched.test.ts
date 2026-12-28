// 换一步前后认出是不是同一样东西：认对了就从原来的地方挪过去，认错了会从别处飞过来。
import { expect, test } from 'vitest';
import { matched, type Thing } from './matched';

const thing = (text: string, claims = '', sort = '段') => ({ sort, text, claims: new Set(claims.split(' ').filter(Boolean)) }) satisfies Thing;

test('字没变的认字：前面插了一段新的，后面的不跟着错一位（防：换一步，每一段都从上一段的地方滑过来）', () => {
  const before = [thing('先磨细'), thing('再降温')];
  expect(matched(before, [thing('新来的', 's9'), thing('先磨细'), thing('再降温')])).toEqual([null, 0, 1]);
});

test('字一样的有几份：照先后一份对一份，不抢同一份', () => {
  const twice = [thing('同一句'), thing('同一句')];
  expect(matched(twice, twice)).toEqual([0, 1]);
  expect(matched([thing('同一句')], twice)).toEqual([0, null]);
});

test('多了半句的那一段照挂着的说法认；说法一句都对不上的是新来的（防：原来就有的一段闪一下重新出来）', () => {
  const before = [thing('先磨细。', 's1'), thing('水要滚。', 's2')];
  expect(matched(before, [thing('水要滚，盖上盖。', 's2 s3'), thing('先磨细，再降温。', 's1 s4'), thing('换滤杯。', 's5')])).toEqual([1, 0, null]);
});

test('字一样的先认，剩下的才照说法认（防：两段挂着同一句，互相认反）', () => {
  const before = [thing('开头提一句', 's1'), thing('细说', 's1')];
  expect(matched(before, [thing('细说', 's1'), thing('开头提一句，再加半句', 's1 s2')])).toEqual([1, 0]);
});

test('没挂说法、只剩一个对一个的也算同一个（「来自 2 条收藏」变成「来自 3 条收藏」）；剩下不止一个的不猜', () => {
  expect(matched([thing('来自 2 条收藏')], [thing('来自 3 条收藏')])).toEqual([0]);
  expect(matched([thing('甲'), thing('乙')], [thing('丙')])).toEqual([null]);
  expect(matched([thing('甲')], [thing('乙'), thing('丙')])).toEqual([null, null]);
  expect(matched([thing('甲', 's1')], [thing('乙')])).toEqual([null]);
});

test('不是一类的不认：表里的一行不会变成一段（防：换一步，一行字从表里飞出来）', () => {
  expect(matched([thing('小号', 's1', '行')], [thing('小号', 's1', '段')])).toEqual([null]);
});
