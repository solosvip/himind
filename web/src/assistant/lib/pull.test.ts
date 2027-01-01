import { describe, expect, test } from 'vitest';
import { movedTo } from './moved';
import { placeOf, type PlaceInput, type Sizes } from './place';
import { pulled, restored, type Edge } from './pull';
import { PLAIN, type Sized } from './sized';

const sizes: Sizes = {
  width: 340, height: 44, wide: 720, tall: 48, bottom: 22, margin: 12, edge: 12, top: 82, snap: 28, least: { width: 360, height: 240 }, share: 0.75,
};
/** 右边开着详情，展开着，说过的话不多：308 到 932，高 400 */
const TALK: PlaceInput = {
  sizes, lane: { left: 296, width: 648 }, window: { width: 1650, height: 964 }, on: true, talk: true, sized: PLAIN, above: 352, seat: null, moved: null,
};
/** 从 input 那样按住 edge 拉 x、y，拉完四条边在哪 */
function after(edge: Edge, x: number, y: number, input: PlaceInput = TALK) {
  const sized = pulled(edge, placeOf(input), { x, y }, input), { left, width, bottom, height } = placeOf({ ...input, sized });
  return { sized, left, right: left + width, bottom, top: input.window.height - bottom - height };
}

describe('拉哪一边动哪一边，对面不动', () => {
  test('按下去没动：四条边都在原地（防：一按就跳）', () => {
    for (const edge of ['top', 'left', 'right', 'top-left', 'top-right'] as const) {
      expect(after(edge, 0, 0)).toMatchObject({ left: 308, right: 932, bottom: 22, top: 964 - 22 - 400 });
    }
  });

  test('上边往上是变高，底下不动；左右的手抖不算', () => {
    expect(after('top', 40, -200)).toMatchObject({ left: 308, right: 932, bottom: 22, top: 342 });
  });

  test('右边往右伸到详情上，左边往左伸到侧栏上，都跟着手（防：拉宽三十，它两头各长十五）', () => {
    expect(after('right', 200, 90)).toMatchObject({ left: 308, right: 1132, top: 542 });
    expect(after('left', -200, 90)).toMatchObject({ left: 108, right: 932, top: 542 });
  });

  test('两个角：高和宽一起', () => {
    expect(after('top-right', 100, -100)).toMatchObject({ left: 308, right: 1032, top: 442 });
    expect(after('top-left', 50, 50)).toMatchObject({ left: 358, right: 932, top: 592 });
  });

  test('不出窗口、不进工具栏，也不小过最小的', () => {
    expect(after('top-right', 9000, -9000)).toMatchObject({ left: 308, right: 1638, top: 82 });
    expect(after('top-left', 9000, 9000)).toMatchObject({ left: 572, right: 932, top: 702 });
  });
});

describe('拉到最高', () => {
  test('离工具栏十二以内就算，窗口变高也顶上去；原来拉的多高还留着', () => {
    const before = { ...TALK, sized: { ...PLAIN, height: 500 } }, { sized } = after('top', 0, -365, before);
    expect(sized).toEqual({ ...PLAIN, height: 500, full: true });
    expect(after('top', 0, -340, before).sized).toMatchObject({ full: false, height: 840 });
  });

  test('从最高往下拉：从工具栏底下跟着手下来', () => {
    expect(after('top', 0, 300, { ...TALK, sized: { ...PLAIN, full: true } })).toMatchObject({ top: 382, bottom: 22, sized: { full: false, height: 560 } });
  });
});

describe('挪到过别处的', () => {
  const moved = movedTo(1000, 300, 1650), there = { ...TALK, moved };
  test('底边离窗口底下三百：拉高也不往下掉，最高到工具栏', () => {
    expect(after('top', 0, -100, there)).toMatchObject({ bottom: 300, top: 964 - 300 - 500, left: 688, right: 1312 });
    expect(after('top', 0, -9000, there)).toMatchObject({ bottom: 300, top: 82 });
  });

  test('拉到最高以后再往下拉：底边停在按下去那一刻的地方（防：上边往下，底边也跟着往上跑）', () => {
    expect(after('top', 0, 200, { ...there, sized: { ...PLAIN, full: true } })).toMatchObject({ bottom: 22, top: 282 });
  });
});

describe('双击', () => {
  const big: Sized = { width: 900, height: 700, full: false, at: { side: 'left', x: 700, bottom: null } };
  test('上边：在平常和最高之间换，宽不动', () => {
    expect(restored('top', big)).toEqual({ ...big, height: null });
    expect(restored('top', PLAIN)).toEqual({ ...PLAIN, full: true });
    expect(restored('top', { ...PLAIN, full: true })).toEqual(PLAIN);
  });

  test('左右两边：回到平常那么宽，高不动；角上都回去', () => {
    expect(restored('right', big)).toEqual({ ...PLAIN, height: 700 });
    expect(restored('top-left', big)).toEqual(PLAIN);
  });
});
