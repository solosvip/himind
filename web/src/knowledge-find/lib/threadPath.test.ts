import { describe, expect, it } from 'vitest';
import { pointOn, POINTS } from '../../strands';
import { threadPath, type Bar } from './threadPath';

const FROM = [300, 420] as const;
const TO = [1000, 140] as const;
/** 一个竖写的名字，连着它底下的叶子 */
const bar = (x: number, top: number, bottom: number): Bar => ({ left: x - 9, right: x + 9, top, bottom });

/** 画出来的那条线上密密的一串点 */
const along = (path: number[]) => Array.from({ length: (POINTS - 1) * 12 }, (_, i) => pointOn(path, Math.floor(i / 12), (i % 12) / 12));
const crosses = (path: number[], { left, right, top, bottom }: Bar) => along(path).some(([x, y]) => x > left && x < right && y > top && y < bottom);
/** 走到 x 那儿有多高 */
const heightAt = (path: number[], x: number) => along(path).reduce((near, one) => (Math.abs(one[0] - x) < Math.abs(near[0] - x) ? one : near))[1];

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
    const heights = [0, 1, 2, 3].map((k) => heightAt(threadPath(FROM, TO, [name], k), 640));
    const gaps = heights.slice(1).map((y, i) => Math.abs(y - heights[i]!));
    expect(Math.min(...gaps)).toBeGreaterThan(3);
  });

  it('在叶子左边、在右边那一栏里的名字不算挡路', () => {
    expect(threadPath(FROM, TO, [bar(200, 0, 900), bar(1100, 0, 900)])).toEqual(threadPath(FROM, TO, []));
  });
});
