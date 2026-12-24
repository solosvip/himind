import { describe, expect, it } from 'vitest';
import { growTree } from './grow';
import { cardAt, leafAt, recentTopics } from './peek';
import { SINCE, testTree } from './testTree';

const measure = (text: string, size: number) => [...text].length * size;
const tree = testTree({ trunks: [3, 3, 3], topics: [8], heaps: 4 });
const grown = growTree(tree, { width: 1440, height: 900 }, measure, SINCE);
// 主题超过六十个，一根茎才是一个分支、一片叶子一个主题
const many = grown.stems.find((stem) => !stem.single && stem.leaves.length > 3)!;

describe('指针指着哪片叶子', () => {
  it('指在每片叶子中间，认出的就是那一片（防：停在上头那片、卡里说的是底下那片）', () => {
    for (const leaf of many.leaves) {
      const angle = (leaf.turn * Math.PI) / 180;
      const x = many.x + Math.sin(angle) * leaf.radius * 0.6;
      const y = many.y - leaf.up - Math.cos(angle) * leaf.radius * 0.6;
      expect(leafAt(many, x, y)?.key).toBe(leaf.key);
    }
  });
  it('停在叶子上头的名字上，不指哪一片', () => {
    expect(leafAt(many, many.x, many.y - many.tall - 30)).toBeNull();
  });
});

describe('小卡放哪', () => {
  const stem = { x: 700, y: 500, radius: 13, tall: 120 };
  const card = { width: 324, height: 220 };
  const field = { from: 0, to: 1140, bottom: 640 };

  it('右边放得下放右边，放不下放左边，都不盖住这根茎（防：卡挡住正看的叶子）', () => {
    expect(cardAt(stem, card, field).left).toBeGreaterThan(stem.x + stem.radius);
    const near = cardAt({ ...stem, x: 1000 }, card, field);
    expect(near.left + card.width).toBeLessThan(1000 - stem.radius);
  });
  it('不掉到提问的框下面、不顶出上头（防：卡被提问框盖住、半截在工具栏里）', () => {
    expect(cardAt({ ...stem, y: 640 }, card, field).top + card.height).toBeLessThanOrEqual(field.bottom);
    expect(cardAt({ ...stem, y: 60 }, card, field).top).toBe(8);
  });
  it('左右滚过的树，照看得见的那一截放（防：卡放在屏幕外面）', () => {
    const scrolled = { from: 900, to: 2040, bottom: 640 };
    expect(cardAt({ ...stem, x: 920 }, card, scrolled).left).toBeGreaterThanOrEqual(scrolled.from + 16);
  });
});

describe('一处底下最近更新的主题', () => {
  it('把几层底下的都算上，最近更新的在前', () => {
    const trunk = tree.trunks[0]!;
    const found = recentTopics(tree.trunks, trunk.id);
    expect(found).toHaveLength(trunk.topics);
    const times = found.map((topic) => topic.updatedAt);
    expect(times).toEqual([...times].sort().reverse());
  });
  it('没有这一处就是空的', () => {
    expect(recentTopics(tree.trunks, '没有')).toEqual([]);
  });
});
