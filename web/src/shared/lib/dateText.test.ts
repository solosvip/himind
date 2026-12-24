import { describe, expect, it, vi } from 'vitest';
import { agoText, dateText, dayDate, fullTimeText, nextTimeText } from './dateText';

// 检查机器是零时区，「少写一天」只在西边的时区出
vi.stubEnv('TZ', 'America/Los_Angeles');

// 「现在」固定成新原型用的那一刻：2026-10-18 上午 10:00（本机时区）
const now = new Date(2026, 9, 18, 10, 0);
const at = (y: number, m: number, d: number, h = 12, min = 0) => new Date(y, m - 1, d, h, min);

describe('dateText：日期全应用一种写法', () => {
  it('今年的不写年份', () => {
    // 防：今年的日期也带上年份，列表里一长串
    expect(dateText(at(2026, 10, 17), now)).toBe('10月17日');
  });
  it('往年的写年份', () => {
    // 防：去年的和今年的看起来一样，分不清是哪年
    expect(dateText(at(2025, 10, 17), now)).toBe('2025年10月17日');
  });
});

describe('agoText：列表里一天以内写多久以前', () => {
  it('不到一分钟写「刚刚」', () => {
    expect(agoText(at(2026, 10, 18, 9, 59), new Date(2026, 9, 18, 9, 59, 30))).toBe('刚刚');
  });
  it('一小时以内写几分钟前', () => {
    expect(agoText(at(2026, 10, 18, 9, 35), now)).toBe('25分钟前');
  });
  it('一天以内写几小时前', () => {
    expect(agoText(at(2026, 10, 17, 22, 0), now)).toBe('12小时前');
  });
  it('不往上凑整', () => {
    // 防：59 分半显示成「60分钟前」、23 小时半显示成「24小时前」
    expect(agoText(new Date(2026, 9, 18, 9, 0, 30), now)).toBe('59分钟前');
    expect(agoText(at(2026, 10, 17, 10, 30), now)).toBe('23小时前');
  });
  it('超过一天改写日期', () => {
    // 防：三天前的还写「72小时前」
    expect(agoText(at(2026, 10, 15, 10, 0), now)).toBe('10月15日');
  });
});

describe('nextTimeText：下次备份、几点自动继续', () => {
  it('今天写几点、明天写「明天」、再往后写日期', () => {
    // 防：明天三点写成「3:00」，以为是今天
    expect(nextTimeText(at(2026, 10, 18, 15), now)).toBe('15:00');
    expect(nextTimeText(at(2026, 10, 19, 3, 5), now)).toBe('明天 3:05');
    expect(nextTimeText(at(2026, 10, 21, 3), now)).toBe('10月21日 3:00');
  });
});

describe('fullTimeText：悬停在详情的日期上看几点几分', () => {
  it('年份总写，时分补零', () => {
    // 防：9:05 写成「9:5」；今年的也要知道是哪年（悬停说明是看清楚用的）
    expect(fullTimeText(at(2026, 10, 18, 9, 5))).toBe('2026年10月18日 09:05');
  });
});

describe('dayDate：只有日子的（查证日期）', () => {
  it('按这台电脑上的那一天读（防：西边的时区少写一天）', () => {
    expect(new Date('2026-12-20').getDate()).toBe(19); // 时区设上了才试得出来
    expect(dateText(dayDate('2026-12-20'), now)).toBe('12月20日');
  });
});
