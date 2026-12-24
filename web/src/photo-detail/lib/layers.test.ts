import { describe, expect, it } from 'vitest';
import { follow, NONE, without, type Held } from './layers';

interface Pic { id: number }
const pics: Pic[] = [0, 1, 2, 3, 4].map((id) => ({ id }));
const swap = 180;
type Step = [at: number | null, now: number, page?: string];
/** 一步步走，回每一步以后的几层 */
const walk = (...steps: Step[]): Held<Pic> => {
  let held: Held<Pic> = follow<Pic>(NONE, { page: '图片', item: null, at: 0, now: 0, swap });
  for (const [at, now, page = '图片'] of steps) held = follow(held, { page, item: at === null ? null : pics[at]!, at: at ?? 0, now, swap });
  return held;
};
const said = (held: Held<Pic>) => held.layers.map((one) => `${one.item.id} ${one.role} ${one.enter} ${one.dir}`);

describe('放大看的几层图', () => {
  it('点开从墙上长大，关上缩回墙上', () => {
    expect(said(walk([1, 1000]))).toEqual(['1 on grow 1']);
    expect(said(walk([1, 1000], [null, 2000]))).toEqual(['1 home grow 1']);
  });

  it('还在往回缩时又点它：还是那一层接着长大（防：另起一层，图先跳回墙上）', () => {
    const back = walk([1, 1000], [null, 2000], [1, 2100]);
    expect(said(back)).toEqual(['1 on grow 1']);
    expect(back.layers[0]!.key).toBe(walk([1, 1000]).layers[0]!.key);
  });

  it('还在往回缩时点了别的：那一张自己缩完，新的从墙上长大', () => {
    expect(said(walk([1, 1000], [null, 2000], [3, 2100]))).toEqual(['1 home grow 1', '3 on grow 1']);
  });

  it('换一张：往后翻、往前翻各往一边', () => {
    expect(said(walk([1, 1000], [2, 2000]))).toEqual(['1 out grow 1', '2 on turn 1']);
    expect(said(walk([1, 1000], [0, 2000]))).toEqual(['1 out grow -1', '0 on turn -1']);
  });

  it('按住方向键连着换：直接换，不攒下一层层没放完的（防：一路按过去叠着十几张图）', () => {
    const run = walk([0, 1000], [1, 2000], [2, 2035], [3, 2070], [4, 2105]);
    expect(said(run)).toEqual(['4 on cut 1']);
    // 停一下再按，又有动画
    expect(said(walk([0, 1000], [1, 2000], [2, 2035], [3, 2300]))).toEqual(['2 out cut 1', '3 on turn 1']);
  });

  it('删掉了一张，后面的顶上来：从右边进来', () => {
    const was = walk([2, 1000]);
    expect(said(follow(was, { page: '图片', item: pics[3]!, at: 2, now: 2000, swap }))).toEqual(['2 out grow 1', '3 on turn 1']);
  });

  it('换了页：上一页的都不要了；到了就开着的直接摆好，不从墙上飞', () => {
    expect(said(walk([1, 1000], [2, 2000, '分类']))).toEqual(['2 on fade 1']);
    expect(said(walk([1, 1000], [null, 2000, '推文']))).toEqual([]);
  });

  it('同一张只是标了星：还是那一层，内容换新的', () => {
    const was = walk([1, 1000]);
    const starred = { id: 1, starred: true };
    const now = follow(was, { page: '图片', item: starred, at: 1, now: 2000, swap });
    expect(now.layers).toHaveLength(1);
    expect(now.layers[0]).toMatchObject({ key: was.layers[0]!.key, item: starred });
    // 什么都没变就还是原来那份，不引着页面一直重画
    expect(follow(now, { page: '图片', item: starred, at: 1, now: 3000, swap })).toBe(now);
  });

  it('放完的一层拿掉', () => {
    const was = walk([1, 1000], [2, 2000]);
    expect(said(without(was, was.layers[0]!.key))).toEqual(['2 on turn 1']);
  });
});
