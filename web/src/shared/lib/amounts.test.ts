// 一个数和它的单位怎么认：正文、大标题折行都照它。
import { describe, expect, it } from 'vitest';
import { amounts } from './amounts';

describe('数和它的单位', () => {
  const whole = (text: string) => amounts(text).flatMap((one) => (one.whole ? [one.text] : []));

  it('连着，一段范围也连着，拆开以后一个字不少（防：「占 2」落在行尾，「GB」跑到下一行）', () => {
    const text = '约占 2 GB，写了 188 个词，要 21–25 GB、6～7 天，快 1.5 倍，共 7,719 道';
    expect(whole(text)).toEqual(['2 GB', '188 个', '21–25 GB', '6～7 天', '1.5 倍', '7,719 道']);
    expect(amounts(text).map((one) => one.text).join('')).toBe(text);
    // 量词照 MEASURES，两个字的单位整个算
    expect(whole('现在 8 处全中，70 题对 54 题，烧到 92 度，等 5 分钟，花 3 美元，0.4 版本的第 3 步')).toEqual(
      ['8 处', '70 题', '54 题', '92 度', '5 分钟', '3 美元', '0.4 版本', '第 3 步'],
    );
    expect(whole('倒 240 毫升水，滤纸宽 12 厘米，豆子 1.5 公斤，铺 30 平方米'), '两个字、三个字的单位也不拆开').toEqual(
      ['240 毫升', '12 厘米', '1.5 公斤', '30 平方米'],
    );
  });

  it('型号、日期里的数，后面不是单位的不算（防：一长串都不许折，行尾空出一大截）', () => {
    for (const text of ['Nimbus Q4-35B 版', 'RTX 5090 显卡', 'v1.2 和旧版', '2026-12-28 存的', '35GB 左右', '分数是 73.62']) expect(whole(text), text).toEqual([]);
  });
});
