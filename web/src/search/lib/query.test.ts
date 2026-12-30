// 搜索条件：写进地址、读回来一样；收藏时间那几段从哪天到哪天；结果页的标题
import { describe, expect, test } from 'vitest';
import { isSentence, NO_QUERY, readQuery, searchFilter, searchTitle, timeRange, TIMES, writeQuery, type SearchQuery } from './query';

const ymd = (date: Date) => `${date.getFullYear()}-${date.getMonth() + 1}-${date.getDate()}`;

test('打的是不是一句话：和后台 AskedWords 一样认（AskedWordsTests 里是同一组例子）；一两个词、人名、@账号不算，照时间排', () => {
  for (const q of ['旧自行车改电动要花多少钱', 'how to fix an old bike', '周老师 讲长记忆那篇', '机器学习入门']) expect(isSentence(q), q).toBe(true);
  for (const q of ['提示词工程', '自行车 电动', '@zhou_note', 'GPT-4o 价格', '人工智能', '', '？！']) expect(isSentence(q), q).toBe(false);
});

describe('写进地址、读回来', () => {
  test('几样条件写进去读回来一样；字去掉头尾空白；没写的不写进去', () => {
    const query: SearchQuery = { q: '提示词 Prompt', category: 3, author: 'u-amu', time: '上个月', what: null, comments: false };
    expect(readQuery(writeQuery(query))).toEqual(query);
    // 按意思搜（搜索第 05 张）：搜什么、含评论也写进去读回来一样
    const meaning: SearchQuery = { ...query, what: '文字', comments: true };
    expect(readQuery(writeQuery(meaning))).toEqual(meaning);
    expect(readQuery(writeQuery({ ...NO_QUERY, q: '  词  ' }))).toEqual({ ...NO_QUERY, q: '词' });
    expect(writeQuery({ ...NO_QUERY, time: '本周' })).not.toContain('q=');
  });

  test('防：字里有 & = / ? # 这些，读回来断成几截', () => {
    for (const q of ['a&b=c', '路径/文件?x#y', '100% 有效', '+号']) expect(readQuery(writeQuery({ ...NO_QUERY, q })).q).toBe(q);
    expect(writeQuery({ ...NO_QUERY, q: 'a/b' })).not.toContain('/');
  });

  test('防：没写搜什么时含评论也当没写（关键词搜索不比评论，地址里不该留着它）', () => {
    expect(writeQuery({ ...NO_QUERY, q: '词', comments: true })).not.toContain('评论');
    expect(readQuery('q=词&含评论=1').comments).toBe(false);
    expect(readQuery('q=词&搜=声音')).toEqual({ ...NO_QUERY, q: '词' });
  });

  test('读不懂的那一项当没写，别的照用（不让整页打不开）', () => {
    expect(readQuery('q=a&分类=abc&时间=前年&作者=')).toEqual({ ...NO_QUERY, q: 'a' });
    expect(readQuery('分类=-2')).toEqual(NO_QUERY);
    expect(readQuery('')).toEqual(NO_QUERY);
  });
});

describe('收藏时间', () => {
  // 2026-11-18 是星期三
  const now = new Date(2026, 10, 18, 15, 30);
  test.each([
    ['今天', '2026-11-18', '2026-11-19'],
    ['昨天', '2026-11-17', '2026-11-18'],
    ['本周', '2026-11-16', '2026-11-23'],
    ['上周', '2026-11-9', '2026-11-16'],
    ['本月', '2026-11-1', '2026-12-1'],
    ['上个月', '2026-10-1', '2026-11-1'],
    ['今年', '2026-1-1', '2027-1-1'],
    ['去年', '2025-1-1', '2026-1-1'],
  ] as const)('%s：%s 零点（含）到 %s 零点（不含）', (time, from, to) => {
    const range = timeRange(time, now);
    expect([ymd(range.from), ymd(range.to)]).toEqual([from, to]);
    expect(range.from.getHours()).toBe(0);
  });

  test('一周从周一开始：星期天算这一周的最后一天（防：照 getDay 从星期天算起，星期天搜「本周」只剩一天）', () => {
    const sunday = new Date(2026, 10, 22, 9);
    expect(ymd(timeRange('本周', sunday).from)).toBe('2026-11-16');
    expect(ymd(timeRange('上周', new Date(2026, 10, 16, 0, 0)).from)).toBe('2026-11-9');
  });

  test('一月里的「上个月」是去年十二月', () => {
    const range = timeRange('上个月', new Date(2027, 0, 5));
    expect([ymd(range.from), ymd(range.to)]).toEqual(['2026-12-1', '2027-1-1']);
  });

  test('交给后台的：有字给 q，有时间给 from、to，都没有是空的', () => {
    expect(searchFilter({ ...NO_QUERY, q: '词' }, now)).toEqual({ q: '词' });
    expect(searchFilter({ ...NO_QUERY, time: '今天' }, now)).toEqual(timeRange('今天', now));
    expect(searchFilter({ ...NO_QUERY, category: 2 }, now)).toEqual({});
    expect(TIMES).toHaveLength(8);
  });
});

test('结果页的标题把条件都写出来；名字还不知道时写「分类」「作者」；什么都没有叫「搜索」', () => {
  const names = { category: (id: number) => (id === 3 ? '生图提示词' : undefined), author: (id: string) => (id === 'u-amu' ? '工具箱阿木' : undefined) };
  expect(searchTitle({ q: '提示词', category: 3, author: 'u-amu', time: '本周', what: null, comments: false }, names)).toBe('搜索「提示词」 · 生图提示词 · 工具箱阿木 · 本周收藏的');
  expect(searchTitle({ ...NO_QUERY, q: '讲长记忆的', what: '文字', comments: true }, names)).toBe('搜索「讲长记忆的」 · 含评论');
  expect(searchTitle({ ...NO_QUERY, q: '提示词' }, names)).toBe('搜索「提示词」');
  expect(searchTitle({ ...NO_QUERY, category: 9, author: 'u-x' }, names)).toBe('分类 · 作者');
  expect(searchTitle(NO_QUERY, names)).toBe('搜索');
});
