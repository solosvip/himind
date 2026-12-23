// 假外框读的新原型编造数据（第 13 张决策票）：真的那份读得进来，换成后台回列表的样子，最近存的在前。
import { expect, test } from 'vitest';
import source from '../../../../../新原型/数据-收藏.js?raw';
import { parseItems } from '../protocol';
import { manyItems, prototypeItems } from './prototypeItems';

function loadPrototype(): unknown {
  const page: { HMC?: unknown } = {};
  new Function('window', source)(page);
  return page.HMC;
}

test('新原型里的推文都换得过来，网页读得懂', () => {
  const items = prototypeItems(loadPrototype());
  expect(items.length).toBeGreaterThan(10);
  // 防：编造数据的样子变了（比如时间写法），假外框回的列表网页读不懂，浏览器里的检查才发现
  const parsed = parseItems({ items });
  expect(parsed).not.toBeNull();
  expect(new Set(items.map((item) => item.id)).size).toBe(items.length);
  const saved = items.map((item) => item.saved_at);
  expect(saved).toEqual([...saved].sort().reverse());
  expect(items.every((item) => item.source === 'x' && item.author_handle && item.lead)).toBe(true);
});

test('作者名字、头像、配图、互动数照新原型的编：没照片的作者没有头像（画单字头像）；配图宽高照原图', () => {
  const items = prototypeItems({
    authors: { a: { name: '工具箱阿木', pic: 26 }, b: { name: '小蓝' } },
    items: [
      { source: 'tweet', author: 'a', saved: '2026-10-18 09:42', published: '2026-10-17 08:00', text: '两张图', images: [{ w: 1200, h: 800 }, { w: 900, h: 1200 }], stats: { reply: 128, repost: 860, like: 5400, view: '41万' } },
      { source: 'tweet', author: 'b', saved: '2026-10-18 08:00', published: '2026-10-17 08:00', text: '没图', stats: { reply: 1, repost: 2, like: 3, view: '2.1万' } },
      { source: 'tweet', author: 'c', saved: '2026-10-18 07:00', published: '2026-10-17 08:00', text: '作者不在名单里' },
    ],
  });
  expect(items.map((item) => item.author_name)).toEqual(['工具箱阿木', '小蓝', 'c']);
  expect(items[0]!.avatar).toMatch(/^data:image\/svg\+xml/);
  expect(items[1]!.avatar).toBeNull();
  expect(items[0]!.media?.map(({ kind, width, height }) => ({ kind, width, height }))).toEqual([
    { kind: 'image', width: 1200, height: 800 },
    { kind: 'image', width: 900, height: 1200 },
  ]);
  // 防：两张图画成同一张（看不出网格排对没有）
  expect(items[0]!.media?.[0]?.thumb).not.toBe(items[0]!.media?.[1]?.thumb);
  expect(items[0]!.stats).toEqual({ replies: 128, reposts: 860, likes: 5400, views: 410_000 });
  expect(items[1]!.stats?.views).toBe(21_000);
  expect(items[2]!.media).toEqual([]);
  expect(items[2]!.stats).toBeNull();
  // 网页读得懂
  expect(parseItems({ items })).not.toBeNull();
});

test('只要推文，别的来源不要；时间照本地时间读', () => {
  const items = prototypeItems({
    items: [
      { source: 'tweet', author: 'a', saved: '2026-10-18 09:42', published: '2026-10-17 08:00', text: '早' },
      { source: 'wechat', author: 'b', saved: '2026-10-19 09:42', published: '2026-10-19 09:42', text: '公众号' },
      { source: 'tweet', author: 'c', saved: '2026-10-18 10:00', published: '2026-10-18 10:00', text: '晚' },
    ],
  });
  expect(items.map((item) => item.lead)).toEqual(['晚', '早']);
  expect(new Date(items[1]!.saved_at).getHours()).toBe(9);
  expect(() => prototypeItems({ items: [{ source: 'tweet', author: 'a', saved: '昨天', published: '昨天', text: '' }] })).toThrow('读不懂');
});

test('压测：复制到要的条数，一轮比一轮早，编号不重、从新到旧排好', () => {
  const base = prototypeItems({
    items: [
      { source: 'tweet', author: 'a', saved: '2026-10-18 09:42', published: '2026-10-17 08:00', text: '早' },
      { source: 'tweet', author: 'c', saved: '2026-10-20 10:00', published: '2026-10-18 10:00', text: '晚' },
    ],
  });
  const many = manyItems(base, 7);
  expect(many.length).toBe(7);
  expect(many.slice(0, 2)).toEqual(base);
  expect(new Set(many.map((item) => item.id)).size).toBe(7);
  const saved = many.map((item) => item.saved_at);
  // 防：复制出来的和原来的同一时刻、交错着排，往下滚看着像重复的
  expect(saved).toEqual([...saved].sort().reverse());
  expect(new Set(saved).size).toBe(7);
  expect(manyItems(base, 1)).toEqual(base.slice(0, 1));
});

test('压测多于 1 万条：按比例压紧，整张还是 1 万条时那几年，照样从新到旧、不同时刻', () => {
  const base = prototypeItems({
    items: [
      { source: 'tweet', author: 'a', saved: '2026-10-18 09:42', published: '2026-10-17 08:00', text: '早' },
      { source: 'tweet', author: 'c', saved: '2026-10-20 10:00', published: '2026-10-18 10:00', text: '晚' },
    ],
  });
  const ten = manyItems(base, 10000);
  const hundred = manyItems(base, 100000);
  const years = (list: typeof ten) => (Date.parse(list[0]!.saved_at) - Date.parse(list.at(-1)!.saved_at)) / (365 * 24 * 60 * 60 * 1000);
  // 防：10 万条一路编回几十年前（每轮挪一天，5 万轮就是一百多年），时间轴全是用户不会有的年份
  expect(Math.abs(years(hundred) - years(ten))).toBeLessThan(0.1);
  expect(hundred[0]!.saved_at).toBe(base[0]!.saved_at);
  const saved = hundred.map((item) => Date.parse(item.saved_at));
  expect(saved.every((t, i) => i === 0 || t < saved[i - 1]!)).toBe(true);
  expect(hundred.every((item) => Date.parse(item.published_at) <= Date.parse(item.saved_at))).toBe(true);
  // 1 万条及以下不压紧（已有的检查照旧）：第一轮就是原来那几条
  expect(ten.slice(0, 2)).toEqual(base);
});
