import { describe, expect, it } from 'vitest';
import { pointOn, POINTS } from '../../strands';
import type { Bar, Passed } from './passSides';
import { threadPath } from './threadPath';

const FROM = [300, 420] as const;
const TO = [1000, 140] as const;
/** 一个竖写的名字，连着它底下的叶子 */
const bar = (x: number, top: number, bottom: number): Bar => ({ left: x - 9, right: x + 9, top, bottom });

/** 画出来的那条线上密密的一串点 */
const along = (path: number[]) => Array.from({ length: (POINTS - 1) * 12 }, (_, i) => pointOn(path, Math.floor(i / 12), (i % 12) / 12));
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

describe('从叶子引到右边的线', () => {
  it('起在叶子上、落在名字前面，一路往右不折回', () => {
    const path = threadPath(FROM, TO, []);
    expect([path.slice(0, 2), path.slice(-2)]).toEqual([[...FROM], [...TO]]);
    const xs = path.filter((_, i) => i % 2 === 0);
    expect(xs.every((x, i) => i === 0 || x > xs[i - 1]!)).toBe(true);
  });

  it('路上有写着的名字：绕过去，不压在字上', () => {
    const free = threadPath(FROM, TO, []);
    const names = [450, 600, 760].map((x) => bar(x, heightAt(free, x) - 60, heightAt(free, x) + 60));
    const path = threadPath(FROM, TO, names);
    expect(names.map((one) => crosses(free, one))).toEqual([true, true, true]);
    expect(names.map((one) => crosses(path, one))).toEqual([false, false, false]);
  });

  it('挨着的两个名字从同一边过（防：一上一下拐出个陡坡）', () => {
    const [a, b] = [bar(600, 180, 330), bar(640, 170, 340)];
    const path = threadPath(FROM, TO, [a, b]);
    const above = (one: Bar) => heightAt(path, (one.left + one.right) / 2) < one.top;
    expect(above(a)).toBe(above(b));
  });

  it('名字一直顶到最上面的，从底下过', () => {
    const top = bar(640, 4, 330);
    expect(heightAt(threadPath(FROM, TO, [top]), 640)).toBeGreaterThan(top.bottom);
  });

  it('几根一起绕过同一个名字时错开（防：六根并成一根，看不出谁连着谁）', () => {
    const name = bar(640, 150, 400);
    const passed: Passed = new Map();
    const heights = Array.from({ length: 4 }, () => heightAt(threadPath(FROM, TO, [name], passed), 640)).sort((a, b) => a - b);
    const gaps = heights.slice(1).map((y, i) => y - heights[i]!);
    expect(Math.min(...gaps)).toBeGreaterThan(3);
  });

  it('一路往下走的，两个名字中间接着往下（防：贴着两个名字的上头拉成一截平台）', () => {
    const path = threadPath([384, 386], [1076, 506], [bar(742, 448, 498), bar(905, 448, 498)]);
    expect(heightAt(path, 742)).toBeLessThan(448);
    expect(heightAt(path, 905)).toBeGreaterThan(498);
    expect(heightAt(path, 870) - heightAt(path, 770)).toBeGreaterThan(30);
  });

  it('名字紧挨着叶子：整根跟着弯过去（防：在名字边上折一下）', () => {
    const name = { left: 421, right: 434, top: 192, bottom: 352 };
    const path = threadPath([374, 337], [736, 361], [name]);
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
    const path = threadPath([432, 309], [720, 110], names);
    expect(names.map((one) => crosses(path, one))).toEqual([false, false, false, false]);
    expect(sharpest(path)).toBeLessThan(1.5);
  });

  it('怎么走都过不去时压着一点过去，不甩出老远', () => {
    const names = [
      { left: 1224, right: 1242, top: 340, bottom: 440 },
      { left: 1241, right: 1254, top: 142, bottom: 337 },
    ];
    const ys = threadPath([1179, 330], [1720, 410], names).filter((_, i) => i % 2 === 1);
    expect([Math.min(...ys) > 280, Math.max(...ys) < 460]).toEqual([true, true]);
  });

  it('在叶子左边、在右边那一栏里的名字不算挡路', () => {
    expect(threadPath(FROM, TO, [bar(200, 0, 900), bar(1100, 0, 900)])).toEqual(threadPath(FROM, TO, []));
  });
});
