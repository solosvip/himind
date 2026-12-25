import { describe, expect, test } from 'vitest';
import { monthKey, monthOf, monthsCue, parseTimeCue } from './timeCue';

const today = new Date(2026, 11, 9, 15);
const label = (said: string, now = today) => parseTimeCue(said, now).cue?.label ?? null;

describe('从一句话里认出大概什么时候（GitHub这条线第 11 张）', () => {
  test.each([
    ['上个月', '2026 年 11 月'], ['上上个月', '2026 年 10 月'], ['2024年12月', '2024 年 12 月'], ['去年', '2025 年'],
    ['去年上半年', '2025 年 1 – 6 月'], ['去年冬天', '2025.12 – 2026.02'], ['3 月份', '2026 年 3 月'], ['今天', '12 月 9 日'],
    ['上周', '11 月 30 日 – 12 月 6 日'], ['最近三天', '12 月 6 日 – 12 月 9 日'], ['夏天', '2026 年 6 – 8 月'],
  ])('「%s」是 %s', (said, shown) => expect(label(said)).toBe(shown));

  test('还没到的月份说的是去年那个；范围不伸到今天以后（防：时间轴右边选中一截空的）', () => {
    expect(label('11 月', new Date(2026, 4, 2))).toBe('2025 年 11 月');
    expect(parseTimeCue('今年 12 月', new Date(2026, 11, 1)).cue!.to).toEqual(new Date(2026, 11, 1, 23, 59, 59, 999));
    expect(label('明年 2027 年', today)).toBeNull();
  });

  test('认出来的那几个字从要搜的话里拿掉；没说时间的原样留着', () => {
    expect(parseTimeCue('上个月 点的 字幕', today)).toMatchObject({ rest: '点的 字幕', cue: { said: '上个月' } });
    expect(parseTimeCue('视频 字幕', today)).toEqual({ cue: null, rest: '视频 字幕' });
  });

  test('时间轴上从右往左拖也一样；第几个月来回换算不差', () => {
    const [may, august] = [monthKey(new Date(2026, 4, 9)), monthKey(new Date(2026, 7, 1))];
    expect(monthsCue(august, may)).toEqual(monthsCue(may, august));
    expect(monthsCue(may, august)).toMatchObject({ from: new Date(2026, 4, 1), to: new Date(2026, 7, 31, 23, 59, 59, 999), label: '2026 年 5 – 8 月' });
    expect(monthOf(monthKey(new Date(2025, 0, 31)))).toEqual(new Date(2025, 0, 1));
  });
});
