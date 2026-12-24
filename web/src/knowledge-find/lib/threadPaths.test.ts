import { describe, expect, it } from 'vitest';
import { pointOn } from '../../strands';
import type { Bar } from './passSides';
import { GAP, threadPaths, type Point, type Thread } from './threadPaths';

const VIEW = [0, 900] as const;
const FROM = [300, 420] as const;
const TO = [1000, 140] as const;
/** 一个竖写的名字，连着它底下的叶子 */
const bar = (x: number, top: number, bottom: number): Bar => ({ left: x - 9, right: x + 9, top, bottom });
/** 只有一片叶子的那根线 */
const single = (from: Point, to: Point, bars: readonly Bar[] = []) => threadPaths([[{ from, to }]], bars, VIEW)[0]![0]!;
/** 一根枝上 n 片叶子，从下往上长；右边的名字从上到下落在 knots 这几个高度 */
const stem = (n: number, knots: readonly number[]): Thread[] =>
  knots.slice(0, n).map((y, i) => ({ from: [300 + (i % 2 ? -6 : 6), 420 - 14 * i], to: [1000, y] }));
const bundle = (threads: readonly Thread[], bars: readonly Bar[] = []) => threadPaths([threads], bars, VIEW)[0]!;
const FIVE = stem(5, [112, 361, 506, 616, 753]);

/** 画出来的那条线上密密的一串点 */
const along = (path: number[]) => Array.from({ length: (path.length / 2 - 1) * 12 }, (_, i) => pointOn(path, Math.floor(i / 12), (i % 12) / 12));
const crosses = (path: number[], { left, right, top, bottom }: Bar) => along(path).some(([x, y]) => x > left && x < right && y > top && y < bottom);
/** 走到 x 那儿有多高 */
const heightAt = (path: number[], x: number) => along(path).reduce((near, one) => (Math.abs(one[0] - x) < Math.abs(near[0] - x) ? one : near))[1];
/** 最急的一处：每走一个像素转多少度 */
function sharpest(path: number[]): number {
  const points = along(path).filter((_, i) => i % 2 === 0);
  const legs = points.slice(1).map(([x, y], i) => [x - points[i]![0], y - points[i]![1]] as const);
  const turns = legs.slice(1).map(([x, y], i) => {
    const [u, v] = legs[i]!;
    const turn = Math.abs(Math.atan2(u * y - v * x, u * x + v * y)) * (180 / Math.PI);
    return turn / ((Math.hypot(x, y) + Math.hypot(u, v)) / 2);
  });
  return Math.max(...turns);
}

describe('从叶子引到右边的线：单根的', () => {
  it('起在叶子上、落在名字前面，一路往右不折回', () => {
    const path = single(FROM, TO);
    expect([path.slice(0, 2), path.slice(-2)]).toEqual([[...FROM], [...TO]]);
    const xs = path.filter((_, i) => i % 2 === 0);
    expect(xs.every((x, i) => i === 0 || x > xs[i - 1]!)).toBe(true);
  });

  it('路上有写着的名字：绕过去，不压在字上', () => {
    const free = single(FROM, TO);
    const names = [450, 600, 760].map((x) => bar(x, heightAt(free, x) - 60, heightAt(free, x) + 60));
    const path = single(FROM, TO, names);
    expect(names.map((one) => crosses(free, one))).toEqual([true, true, true]);
    expect(names.map((one) => crosses(path, one))).toEqual([false, false, false]);
  });

  it('挨着的两个名字从同一边过（防：一上一下拐出个陡坡）', () => {
    const [a, b] = [bar(600, 180, 330), bar(640, 170, 340)];
    const path = single(FROM, TO, [a, b]);
    const above = (one: Bar) => heightAt(path, (one.left + one.right) / 2) < one.top;
    expect(above(a)).toBe(above(b));
  });

  it('名字一直顶到最上面的，从底下过', () => {
    const top = bar(640, 4, 330);
    expect(heightAt(single(FROM, TO, [top]), 640)).toBeGreaterThan(top.bottom);
  });

  it('几股一起绕过同一个名字时错开（防：六根并成一根，看不出谁连着谁）', () => {
    const name = bar(640, 150, 400);
    const groups = [0, 1, 2, 3].map(() => [{ from: FROM, to: TO }]);
    const heights = threadPaths(groups, [name], VIEW).map(([path]) => heightAt(path!, 640)).sort((a, b) => a - b);
    const gaps = heights.slice(1).map((y, i) => y - heights[i]!);
    expect(Math.min(...gaps)).toBeGreaterThan(3);
  });

  it('一路往下走的，两个名字中间接着往下（防：贴着两个名字的上头拉成一截平台）', () => {
    const path = single([384, 386], [1076, 506], [bar(742, 448, 498), bar(905, 448, 498)]);
    expect(heightAt(path, 742)).toBeLessThan(448);
    expect(heightAt(path, 905)).toBeGreaterThan(498);
    expect(heightAt(path, 870) - heightAt(path, 770)).toBeGreaterThan(30);
  });

  it('两个名字一高一低挨着：一路往上走，不钻到前一个底下再翻上来（防：线上鼓出一个尖钩）', () => {
    // 头一个远远在底下、碰不着；第二个在线本来要走的地方，第三个比它低
    const names = [{ left: 406, right: 419, top: 438, bottom: 555 }, { left: 444, right: 457, top: 285, bottom: 420 },
      { left: 497, right: 516, top: 378, bottom: 468 }];
    const path = single([382, 375], [1076, 112], names);
    expect(Math.max(...along(path).map(([, y]) => y))).toBeLessThan(376);
    expect(names.map((one) => crosses(path, one))).toEqual([false, false, false]);
  });

  it('名字紧挨着叶子：整根跟着弯过去（防：在名字边上折一下）', () => {
    const name = { left: 421, right: 434, top: 192, bottom: 352 };
    const path = single([374, 337], [736, 361], [name]);
    expect(crosses(path, name)).toBe(false);
    expect(sharpest(path)).toBeLessThan(0.7);
  });

  it('几个名字左右叠着：不压字，也不急拐（防：一个从上头、一个从底下，中间没地方转身）', () => {
    const names = [
      { left: 458, right: 476, top: 297, bottom: 341 },
      { left: 553, right: 571, top: 297, bottom: 341 },
      { left: 570, right: 583, top: 127, bottom: 232 },
      { left: 594, right: 607, top: 204, bottom: 335 },
    ];
    const path = single([432, 309], [720, 110], names);
    expect(names.map((one) => crosses(path, one))).toEqual([false, false, false, false]);
    expect(sharpest(path)).toBeLessThan(1.5);
  });

  it('怎么走都过不去时压着一点过去，不甩出老远', () => {
    const names = [
      { left: 1224, right: 1242, top: 340, bottom: 440 },
      { left: 1241, right: 1254, top: 142, bottom: 337 },
    ];
    const ys = single([1179, 330], [1720, 410], names).filter((_, i) => i % 2 === 1);
    expect([Math.min(...ys) > 280, Math.max(...ys) < 460]).toEqual([true, true]);
  });

  it('在叶子左边、在右边那一栏里的名字不算挡路', () => {
    expect(single(FROM, TO, [bar(200, 0, 900), bar(1100, 0, 900)])).toEqual(single(FROM, TO));
  });
});

describe('同一根枝上的几根收成一股', () => {
  it('出叶子走一小段就并在一起、挨着走，各落在自己的名字前面', () => {
    const paths = bundle(FIVE);
    const heights = paths.map((path) => heightAt(path, 450));
    heights.slice(1).forEach((y, i) => expect(y - heights[i]!).toBeCloseTo(GAP, 0));
    expect(paths.map((path) => path.slice(-2))).toEqual(FIVE.map(({ to }) => [...to]));
    expect(paths.map((path) => path.slice(0, 2))).toEqual(FIVE.map(({ from }) => [...from]));
  });

  it('叶子的上下和名字的先后反着：在并拢的那一小段里换完（防：散开时才交叉）', () => {
    const heights = bundle(FIVE).map((path) => heightAt(path, 396));
    expect([...heights].sort((a, b) => a - b)).toEqual(heights);
    // 给的顺序乱着也一样，回的和给的对得上
    const [order, paths] = [[2, 0, 4, 1, 3], bundle(FIVE)];
    expect(bundle(order.map((i) => FIVE[i]!))).toEqual(order.map((i) => paths[i]));
  });

  it('绕名字整股一起绕，不拆开各走各的', () => {
    const name = bar(560, 300, 460);
    const heights = bundle(FIVE, [name]).map((path) => heightAt(path, 560));
    expect(heights.every((y) => y < name.top) || heights.every((y) => y > name.bottom)).toBe(true);
    expect(Math.max(...heights) - Math.min(...heights)).toBeLessThan(GAP * 4 + 2);
  });

  it('散开那一段一根也不交叉，几十种摆法都一样', () => {
    let seed = 7;
    const rnd = () => (seed = (seed * 48271) % 2147483647) / 2147483647;
    for (let k = 0; k < 60; k++) {
      const n = 2 + Math.floor(rnd() * 5);
      let y = 60 + rnd() * 80;
      const knots = Array.from({ length: n }, () => (y += 60 + rnd() * 90) - 60);
      const names = Array.from({ length: Math.floor(rnd() * 5) }, () => {
        const [left, top] = [360 + rnd() * 580, 120 + rnd() * 400];
        return { left, right: left + 14 + rnd() * 8, top, bottom: top + 60 + rnd() * 140 };
      });
      const paths = bundle(stem(n, knots), names);
      for (let x = 400; x <= 996; x += 4) {
        const heights = paths.map((path) => heightAt(path, x));
        heights.slice(1).forEach((below, i) => expect(below, `第 ${k} 种摆法，x=${x}`).toBeGreaterThanOrEqual(heights[i]! - 0.5));
      }
    }
  });
});
