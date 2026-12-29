import { describe, expect, test } from 'vitest';
import type { PromptMedium } from '../../bridge';
import { pictureRows, ratioName, shotsOf, tierOf, wallFaces, wallRatio } from './pictureRows';

const GAP = 8;
const some = (n: number, from = 0) => Array.from({ length: n }, (_, k) => [0.8, 1.5, 0.67, 1, 1.78, 0.56, 1.33][(from + k) % 7]!);
/** 每一张在第几排的哪儿 */
const spots = (ratios: readonly number[], width: number, tier = tierOf(width, 900)) => pictureRows(ratios, width, tier, GAP);
const ofLast = (rows: ReturnType<typeof spots>, count: number) => {
  const kept: typeof rows = [];
  for (let left = count, at = rows.length - 1; left > 0; at--) left -= kept[kept.push(rows[at]!) - 1]!.boxes.length;
  return kept;
};

describe('一组怎么分成一排排', () => {
  test('又存了新的：以前的四十八张一张都不挪（防：每存一条，整面墙重新洗一遍牌）', () => {
    const before = some(53), after = [1.25, ...before];
    expect(ofLast(spots(after, 1786), 48)).toEqual(ofLast(spots(before, 1786), 48));
  });

  test('一张不少、先后不变；最前面剩得太少的和下一段一起排，不单吊着一两张', () => {
    for (const n of [1, 3, 24, 25, 27, 50, 73]) {
      const rows = spots(some(n), 1786);
      expect(rows.reduce((sum, one) => sum + one.boxes.length, 0)).toBe(n);
      if (n > 4) expect(rows[0]!.boxes.length).toBeGreaterThanOrEqual(4);
    }
  });

  test('挨着的两排的竖缝不会只差几像素；为了对齐，一张最多裁掉一点点边', () => {
    const ratios = Array.from({ length: 120 }, (_, k) => [2 / 3, 0.75, 1, 16 / 9, 9 / 16, 4 / 3, 1.5, 0.8, 0.71, 1.91][(k * 7 + (k >> 3)) % 10]!);
    for (const width of [1786, 1500, 1144]) {
      const rows = spots(ratios, width), seen = rows.flatMap((one) => one.boxes);
      const edge = (row: number, at: (box: (typeof seen)[number]) => boolean) => rows[row]!.boxes.filter((box) => box.x && at(box)).map((box) => box.x);
      const near = rows.slice(1).flatMap((_, k) =>
        edge(k, (box) => box.y + box.h === rows[k]!.height).flatMap((a) => edge(k + 1, (box) => !box.y).filter((b) => a !== b && Math.abs(a - b) <= 5)));
      expect(near).toEqual([]);
      seen.forEach(({ w, h }, k) => expect(Math.abs(Math.log(w / h / ratios[k]!))).toBeLessThanOrEqual(0.07));
    }
  });

  test('拖窗口时排法不换，图跟着变大变小（防：每挪一点整面墙换一次排法）', () => {
    const tier = tierOf(1700, 900), at = (width: number) => spots(some(24), width, tier);
    expect(at(1720).map((one) => one.boxes.length)).toEqual(at(1660).map((one) => one.boxes.length));
    expect(tierOf(1720, 910)).toEqual(tier);
    expect(at(1720)[0]!.height).toBeGreaterThan(at(1660)[0]!.height);
  });
});

describe('一条里的几张图', () => {
  const medium = (over: Partial<PromptMedium>): PromptMedium => ({
    role: 'image', src: 'file:a', url: 'https://example.com/a.jpg', small: null, width: 1600, height: 900,
    seconds: null, frames: [], sheet: false, ...over,
  });

  test('墙上用裁掉白边的小图、照它的比例；点开看的是原样', () => {
    const small = { src: 'file:small', width: 700, height: 800 };
    expect(shotsOf({ media: [medium({ small, width: 1000, height: 1000 })] })).toEqual([
      { small: 'file:small', width: 700, height: 800, full: 'file:a', fullWidth: 1000, fullHeight: 1000, sheet: false },
    ]);
  });

  test('参考图不上墙；没有效果图的才用封面；都没有的是空的', () => {
    const reference = medium({ role: 'reference' }), cover = medium({ role: 'cover', src: 'file:cover' });
    expect(shotsOf({ media: [medium({}), reference, cover] })).toHaveLength(1);
    expect(shotsOf({ media: [reference, cover] }).map((one) => one.full)).toEqual(['file:cover']);
    expect(shotsOf({ media: [reference] })).toEqual([]);
  });

  test('整张拼图墙上翻不到（防：鼠标划到右半边，自己那一格变成六张拼在一起的）', () => {
    expect(wallFaces(shotsOf({ media: [medium({}), medium({ sheet: true }), medium({})] }))).toEqual([0, 2]);
  });

  test('还没下下来的照原网站的地址画；多大都不知道的当它是 4:3', () => {
    const [shot] = shotsOf({ media: [medium({ src: null, width: null, height: null })] });
    expect(shot).toMatchObject({ small: 'https://example.com/a.jpg', full: 'https://example.com/a.jpg' });
    expect(shot!.width / shot!.height).toBeCloseTo(4 / 3);
  });

  test('特别长、特别扁的在墙上夹住（防：一排里别的图被挤得没法摆）；说比例时差一点点的叫平常的名字', () => {
    expect([wallRatio({ width: 100, height: 900 }), wallRatio({ width: 900, height: 100 }), wallRatio({ width: 300, height: 200 })]).toEqual([1 / 3, 3.5, 1.5]);
    expect([ratioName(1080, 603), ratioName(1080, 1080), ratioName(832, 1248), ratioName(1200, 1500)]).toEqual(['16:9', '1:1', '2:3', '4:5']);
  });
});
