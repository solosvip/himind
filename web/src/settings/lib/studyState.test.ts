import { describe, expect, it } from 'vitest';
import type { StudyState } from '../../bridge';
import { dollars, expected, moneyText, studyRows } from './studyState';

const NOW = new Date('2026-11-10T09:00:00+08:00');
const state = (change: Partial<StudyState> = {}): StudyState => ({
  on: true, offered: true, today: 0, waiting: 0, filling: 0, held: 0, failed: 0, older: 0, month: { items: 0, money: null }, each: null, week: null,
  stopped: null, paused: null, until: null, ...change,
});
const worth = (amount: number) => ({ paid: null, worth: amount });
const said = (change: Partial<StudyState>) => studyRows(state(change), NOW).map(({ key, label, desc, buttons }) => [key, label, desc, buttons.join()]);

describe('自动读取那几行写什么', () => {
  it('关着时只有开关；开着、什么都没有也不多写', () => {
    expect(studyRows(state({ on: false, older: 420, month: { items: 5, money: null } }), NOW)).toEqual([]);
    expect(said({})).toEqual([]);
  });

  it('钱：小数越大写得越粗；真付的和订阅折合的分开说（防：订阅用户以为被扣了钱）', () => {
    expect([0, 0.004, 0.123, 9.5, 26.42, 1234.5].map(dollars)).toEqual(
      ['不到 0.01 美元', '不到 0.01 美元', '0.12 美元', '9.50 美元', '26.4 美元', '1,235 美元']);
    expect(moneyText({ paid: 1.25, worth: 0.3 })).toBe('接口费用约 1.25 美元，订阅额度约合 0.30 美元');
    expect([moneyText(null), expected(state(), 200), expected(state({ each: worth(0.12) }), 0)]).toEqual(['', '', '']);
    expect(expected(state({ each: worth(0.12) }), 200)).toBe('预计消耗约合 24 美元的订阅额度');
  });

  it('一次存入太多：先说多了几条、大约多少，两颗按钮；没读过的不编一个数', () => {
    expect(said({ held: 200, each: { paid: 0.013, worth: null } })).toEqual(
      [['held', '新存入 200 条，等待确认', '一次存入较多，预计产生接口费用约 2.60 美元', 'skip,start']]);
    expect(said({ held: 31 })[0]![2]).toBe('一次存入较多，确认后开始读取');
  });

  it('读着：还剩几条；补读的能停；等模型的写等到几点；停住的写为什么、能重试，没读成的那行不再重复一颗重试', () => {
    expect(said({ waiting: 2 })).toEqual([['now', '正在读取，还剩 2 条', '逐条读取，期间可正常使用', '']]);
    expect(said({ waiting: 60, filling: 58 })[0]![3]).toBe('stop');
    expect(said({ waiting: 3, paused: '模型繁忙，稍后自动继续', until: '2026-11-10T09:05:00+08:00' })[0]!.slice(1, 3)).toEqual(
      ['等待读取，还剩 3 条', expect.stringMatching(/^模型繁忙，.*:05 自动继续$/)]);
    expect(said({ waiting: 3, failed: 2, stopped: '余额不足' })).toEqual([['now', '自动读取已停止，还剩 3 条', '余额不足', 'retry']]);
    expect(said({ waiting: 3, stopped: '余额不足', until: '2026-11-10T09:05:00+08:00' })[0]![2]).toMatch(/^余额不足（.*:05 自动重试）$/);
    expect(said({ failed: 2 })).toEqual([['failed', '2 条收藏未能读取', '多次尝试仍未成功', 'retry']]);
  });

  it('花了多少：今天几条、这个月几条和多少钱、这一周的额度到几成；以前收的写还有几条、全读大约多少', () => {
    const week = { used: 0.374, resets: '2026-11-13T01:00:00Z' };
    expect(said({ today: 4, month: { items: 38, money: worth(4.56) }, each: worth(0.12), week, older: 420 })).toEqual([
      ['used', '今天已读取 4 条', '本月共 38 条，订阅额度约合 4.56 美元，本周额度已用 37%', ''],
      ['older', '420 条以前的收藏尚未读取', '全部读取预计消耗约合 50.4 美元的订阅额度', 'older'],
    ]);
  });
});
