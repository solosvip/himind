import { describe, expect, it } from 'vitest';
import { big, blanks, facts, filmOf, host, initial, phrases, savedRate, ticks } from './text';

describe('要换的那几处', () => {
  it('三种方括号都标出来，别的字原样（防复制的人看不出哪里要改）', () => {
    const out = blanks('主角是【豆子名】，〔花色〕的猫，[herb name] in a pot, [1] 不算');
    expect(out.filter((one) => one.blank).map((one) => one.text)).toEqual(['【豆子名】', '〔花色〕', '[herb name]']);
    expect(out.map((one) => one.text).join('')).toBe('主角是【豆子名】，〔花色〕的猫，[herb name] in a pot, [1] 不算');
  });
});

describe('视频提示词那一行', () => {
  const row = (text: string, seconds?: number, cuts?: number[]) => ({
    title: '片子',
    fields: [{ name: '适用模型', text: '视频模型' }],
    take: { text, more: false, url: null, seconds: seconds ?? null, cuts: cuts ?? null },
  });
  it('换两次以上镜头写几个镜头', () => {
    expect(facts(row('0-4秒：…', 15, [4, 9]))).toBe('视频模型 · 15 秒 · 3 个镜头');
  });
  it('一镜到底的不写镜头数，也不画刻度', () => {
    expect(facts(row('一镜到底', 30, [4, 9]))).toBe('视频模型 · 30 秒 · 一镜到底');
    expect(filmOf(row('one-take', 30, [4]))?.cuts).toEqual([]);
  });
  it('不是视频的只写适用模型', () => {
    expect(facts(row('把长文改成五条'))).toBe('视频模型');
  });
});

describe('数', () => {
  it('缺看过的人数就没有比例（防画出一根假线）', () => {
    expect(savedRate({ views: null, saves: 3 })).toBeNull();
    expect(savedRate(null)).toBeNull();
    expect(savedRate({ views: 200, saves: 5 })).toBeCloseTo(2.5);
  });
  it('上万写万', () => {
    expect(big(12345)).toBe('1.2 万');
    expect(big(120000)).toBe('12 万');
    expect(big(9999)).toBe('9,999');
  });
  it('网址只留站名', () => {
    expect(host('https://www.example.com/a/b')).toBe('example.com');
  });
});

describe('工具那一格的首字', () => {
  it('跳过开头的引号和符号，字母大写（防格子里写个引号）', () => {
    expect([initial('「手冲」记录'), initial('brew timer'), initial('《 》')]).toEqual(['手', 'B', '·']);
  });
});

describe('标题折行', () => {
  it('照标点分段、标点跟着前一段（防逗号跑到下一行开头）', () => {
    expect(phrases('先问毛病，第二句就给原因')).toEqual(['先问毛病，', '第二句就给原因']);
  });
});

describe('时间线上的竖道', () => {
  const film = (seconds: number, cuts: number[]) => ({ seconds, cuts, oneTake: false });
  it('开头、换镜头处、结尾各一道，下面写从第几秒起', () => {
    expect(ticks(film(15, [4, 9])).map((one) => one.label)).toEqual(['0', '4', '9', '15 秒']);
  });
  it('挤在一起的、贴着结尾的只画竖道不写秒数（防数字叠成一团）', () => {
    expect(ticks(film(30, [6, 6.5, 7, 29])).map((one) => one.label)).toEqual(['0', '6', null, null, null, '30 秒']);
  });
  it('超出片长的切点不画', () => {
    expect(ticks(film(10, [0, 12])).map((one) => one.at)).toEqual([0, 10]);
  });
});
