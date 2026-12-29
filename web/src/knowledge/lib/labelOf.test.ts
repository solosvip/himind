import { describe, expect, test } from 'vitest';
import { gotText, labelOf, thingOf } from './labelOf';

describe('拆解方向怎么叫', () => {
  test('长在树上的那一样：勾它写「长到知识树」，拆出来的叫「说法」；别的就是它的名字（防：左栏没有「知识点」了，窗口里还写着它）', () => {
    const points = { name: '知识点', label: '长到知识树' }, prompts = { name: '提示词', label: null };
    expect([labelOf(points), thingOf(points)]).toEqual(['长到知识树', '说法']);
    expect([labelOf(prompts), thingOf(prompts)]).toEqual(['提示词', '提示词']);
  });

  test('用户改过名的照他的（后台这时不带叫法）', () => {
    const mine = { name: '要记的', label: null };
    expect([labelOf(mine), thingOf(mine)]).toEqual(['要记的', '要记的']);
  });
});

describe('拆出了多少', () => {
  test('说法照句数，别的照条数；只有一样时不写「其他」（防：一条收藏拆出十七句，写成「1 条」）', () => {
    expect(gotText(17, 3)).toBe('17 句说法、3 条其他内容');
    expect(gotText(17, 0)).toBe('17 句说法');
    expect(gotText(0, 3)).toBe('3 条');
    expect(gotText(0, 0)).toBe('');
  });
});
