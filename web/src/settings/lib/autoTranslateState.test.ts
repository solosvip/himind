import { describe, expect, it } from 'vitest';
import type { AutoTranslate } from '../../bridge';
import { translateCost, translateRows } from './autoTranslateState';

const now = new Date(2026, 11, 30, 11, 0);
const none: AutoTranslate = { on: true, items: 0, prompts: 0, letters: 0, waiting: 0, filling: 0, failed: 0, stopped: null, held: null, until: null };
const rows = (change: Partial<AutoTranslate>, subscribed = false) =>
  translateRows({ ...none, ...change }, subscribed, now).map(({ label, desc, action }) => [label, desc, action]);

describe('「翻译」下面那几行', () => {
  it('没有要说的一行都不出', () => {
    expect(rows({})).toEqual([]);
  });

  it('以前存的先说几条、多少字母、大概多少钱，点了才翻（防：一打开就花掉一笔钱）', () => {
    expect(rows({ items: 57, prompts: 17, letters: 280_000 }))
      .toEqual([['57 条收藏、17 条提示词尚未翻译', '共 28 万个字母，接口费用约 2～28 元，视所选模型而定', 'fill']]);
    expect(rows({ prompts: 3, letters: 900 })).toEqual([['3 条提示词尚未翻译', '共 900 个字母，接口费用不到 1 元，视所选模型而定', 'fill']]);
    expect(translateCost(60_000, false)).toBe('共 6 万个字母，接口费用不超过 6 元，视所选模型而定');
    expect(translateCost(280_000, true)).toBe('共 28 万个字母，使用订阅中的额度，不另行收费');
  });

  it('在翻：补翻的能停，新存的写着不用管', () => {
    expect(rows({ waiting: 70, filling: 69 })).toEqual([['正在翻译，还剩 70 条', '逐条翻译，期间可正常使用', 'stop']]);
    expect(rows({ waiting: 1 })).toEqual([['正在翻译，还剩 1 条', '逐条翻译，期间可正常使用', null]]);
  });

  it('自己会好的写几点接着，不红；要用户去改的红字写原因、能重试；没翻成的另起一行', () => {
    const until = new Date(2026, 11, 30, 11, 20);
    expect(rows({ waiting: 2, held: '模型繁忙，稍后自动继续', until })).toEqual([['等待翻译，还剩 2 条', '模型繁忙，11:20 自动继续', null]]);
    const stopped = translateRows({ ...none, waiting: 2, stopped: '余额不足', failed: 3 }, false, now);
    expect(stopped.map(({ label, desc, tone, action }) => [label, desc, tone, action])).toEqual([['自动翻译已停止，还剩 2 条', '余额不足', 'error', 'retry']]);
    expect(rows({ waiting: 2, stopped: '余额不足', until })[0]![1]).toBe('余额不足（11:20 自动重试）');
    expect(rows({ failed: 3, items: 5 }).map(([label, , action]) => [label, action]))
      .toEqual([['3 条内容未能翻译', 'retry'], ['5 条收藏尚未翻译', 'fill']]);
  });
});
