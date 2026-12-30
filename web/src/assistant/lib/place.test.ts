import { describe, expect, test } from 'vitest';
import { movedTo } from './moved';
import { placeOf, settled, wideOf, type PlaceInput, type Sizes } from './place';

const sizes: Sizes = { width: 340, height: 44, wide: 600, tall: 48, bottom: 22, margin: 24, edge: 12, top: 70, snap: 28 };
/** 1650 宽的窗口、侧栏开着、右边开着详情：列表那一栏 296 起、宽 648 */
const LIST: PlaceInput = { sizes, lane: { left: 296, width: 648 }, window: { width: 1650, height: 964 }, on: false, above: 0, seat: null, moved: null };
const middleOf = (input: PlaceInput) => {
  const { left, width } = placeOf(input);
  return left + width / 2;
};

describe('平常停在这一栏底下正中', () => {
  test('收着一小条，开着变宽、往上长，正中那条线不动', () => {
    expect(placeOf(LIST)).toEqual({ left: 450, bottom: 22, width: 340, height: 44, round: false });
    expect(placeOf({ ...LIST, on: true, above: 240 })).toEqual({ left: 320, bottom: 22, width: 600, height: 288, round: false });
  });

  test('这一栏窄了：开着时两边各留 24，收着的不比开着的宽', () => {
    const narrow = { ...LIST, lane: { left: 0, width: 360 }, window: { width: 360, height: 500 } };
    expect(wideOf(narrow)).toBe(312);
    expect(placeOf({ ...narrow, on: true })).toMatchObject({ left: 24, width: 312 });
    expect(placeOf(narrow)).toMatchObject({ left: 24, width: 312 });
  });

  test('窗口很矮、列着很多：不伸到工具栏上面去，底边也不出窗口（防：打字那一行掉到窗口外面）', () => {
    const { bottom } = placeOf({ ...LIST, window: { width: 1650, height: 400 }, on: true, above: 300 });
    expect(bottom).toBe(12);
  });
});

describe('页面说了停在哪', () => {
  test('对着它给的那条线、离底多远、最宽多少', () => {
    expect(placeOf({ ...LIST, seat: { x: 200, bottom: 92, width: 242 } })).toMatchObject({ left: 296 + 200 - 121, bottom: 92, width: 242 });
  });

  test('开着时靠边的往里挪，不压到旁边那一栏', () => {
    expect(placeOf({ ...LIST, on: true, seat: { x: 40 } }).left).toBe(296 + 24);
    expect(placeOf({ ...LIST, on: true, seat: { x: 640 } }).left).toBe(296 + 648 - 24 - 600);
  });

  test('收成一颗圆的，点开以后对着旁边那一条的正中（防：展开到这一栏正中，盖住右边写着的字）', () => {
    const seat = { x: 520, round: 324 };
    expect(placeOf({ ...LIST, seat })).toMatchObject({ left: 296 + 520 - 22, width: 44, height: 44, round: true });
    expect(placeOf({ ...LIST, seat, on: true })).toMatchObject({ width: 600, round: false });
    expect(middleOf({ ...LIST, seat, on: true })).toBe(296 + 324);
  });

  test('收成一颗圆的，在做事、刚答完时往右展开写出来，左边那一条不动（防：在主题页上说了一句，做到哪、答了什么都看不见）', () => {
    const lane = { left: 296, width: 1354 }, seat = { x: 737, round: 514 }, telling = true;
    expect(placeOf({ ...LIST, lane, seat, telling })).toEqual({ left: 296 + 737 - 22, bottom: 22, width: 340, height: 44, round: false });
    expect(placeOf({ ...LIST, lane, seat, telling, on: true })).toMatchObject({ width: 600, round: false });
    // 右边剩得少：窄一点；写不下几个字的还是一颗圆
    expect(placeOf({ ...LIST, lane: { left: 296, width: 1020 }, seat, telling })).toMatchObject({ left: 296 + 737 - 22, width: 281, round: false });
    expect(placeOf({ ...LIST, lane: { left: 296, width: 900 }, seat, telling })).toMatchObject({ width: 44, round: true });
  });
});

describe('拖过的', () => {
  test('哪一页都停在拖到的地方，不听页面的，也不收成圆（防：换一页就跟着那一页的正中挪走）', () => {
    const moved = movedTo(700, 300, 1650);
    for (const seat of [null, { x: 100 }, { x: 520, round: 324 }]) {
      expect(placeOf({ ...LIST, moved, seat })).toMatchObject({ bottom: 300, width: 340, round: false });
      expect(middleOf({ ...LIST, moved, seat, lane: { left: 0, width: 1650 } })).toBe(700);
    }
  });

  test('窗口变宽变窄都跟着近的那一边；窗口小了也整个露在里面', () => {
    const right = movedTo(1400, 22, 1650), left = movedTo(300, 22, 1650);
    expect(middleOf({ ...LIST, moved: right, window: { width: 1200, height: 700 } })).toBe(950);
    expect(middleOf({ ...LIST, moved: left, window: { width: 1200, height: 700 } })).toBe(300);
    const { left: x, width } = placeOf({ ...LIST, moved: right, window: { width: 520, height: 700 } });
    expect([x >= 12, x + width <= 520 - 12]).toEqual([true, true]);
    expect(placeOf({ ...LIST, moved: movedTo(700, 900, 1650), window: { width: 1650, height: 500 } }).bottom).toBe(500 - 70 - 44);
  });

  test('放回平常那儿附近就算放回去了，远一点的记下来', () => {
    const near = movedTo(620 + 20, 22 + 20, 1650), far = movedTo(620 + 40, 22, 1650);
    expect(settled(near, LIST)).toBeNull();
    expect(settled(far, LIST)).toBe(far);
  });
});
