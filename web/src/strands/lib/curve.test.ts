import { describe, expect, it } from 'vitest';
import { POINTS, pointOn, SEGMENTS, shifted, trace, type Path, type Pen } from './curve';

/** 把画了什么记下来，不真画 */
function recorder() {
  const start: number[] = [];
  const ends: [number, number][] = [];
  const pen: Pen = {
    moveTo: (x, y) => void start.push(x, y),
    bezierCurveTo: (_a, _b, _c, _d, x, y) => void ends.push([x, y]),
  };
  return { pen, start, ends };
}

/** 从 (0, 0) 直直走到 (170, 0) 的一根线 */
const straight: Path = Array.from({ length: POINTS }, (_, i) => [i * 10, 0]).flat();

describe('一根线', () => {
  it('从骨架的头一个点画到最后一个点', () => {
    const { pen, start, ends } = recorder();
    trace(pen, straight);
    expect(start).toEqual([0, 0]);
    expect(ends).toHaveLength(SEGMENTS);
    expect(ends.at(-1)![0]).toBeCloseTo(170, 6);
    expect(ends.at(-1)![1]).toBeCloseTo(0, 6);
  });

  it('只画一半时停在半路上，不越过去', () => {
    const { pen, ends } = recorder();
    trace(pen, straight, 0.5);
    expect(ends.at(-1)![0]).toBeGreaterThan(60);
    expect(ends.at(-1)![0]).toBeLessThan(110);
  });

  it('越长越往前，一帧接一帧不倒退', () => {
    const reach = [0.1, 0.3, 0.5, 0.7, 0.9, 1].map((part) => {
      const { pen, ends } = recorder();
      trace(pen, straight, part);
      return ends.at(-1)![0];
    });
    expect([...reach].sort((a, b) => a - b)).toEqual(reach);
  });

  it('量某一段经过哪里，和画出来的是同一条线', () => {
    const bent: Path = Array.from({ length: POINTS }, (_, i) => [i * 10, (i % 5) * 7]).flat();
    const { pen, ends } = recorder();
    trace(pen, bent);
    // 画的第 i 段收在骨架第 i 个点附近
    const [x, y] = pointOn(bent, 6, 0);
    expect(ends[6]![0]).toBeCloseTo(x, 6);
    expect(ends[6]![1]).toBeCloseTo(y, 6);
  });

  it('整根挪动时每个点挪一样多', () => {
    const moved = shifted(straight, 5, -3);
    expect(moved).toHaveLength(POINTS * 2);
    expect([moved[0], moved[1]]).toEqual([5, -3]);
    expect([moved[34], moved[35]]).toEqual([175, -3]);
  });
});
