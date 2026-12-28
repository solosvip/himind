// 画线的笔：同一根线的几个分岔攒成一笔画。画布换成假的，只记落了几笔、每一笔走了几段。
import { expect, test } from 'vitest';
import { strandPen, type Canvas } from './draw';
import type { Ink } from './scene';

const GREY: Ink = [10, 10, 10], GREEN: Ink = [0, 120, 0];
const path = Float64Array.from([0, 0, 10, 10, 20, 20]);

/** 每落一笔记一项：这一笔里起了几次头（几段） */
function fakeCanvas() {
  const strokes: number[] = [];
  let parts = 0;
  const quiet = () => {};
  const does: Record<string, () => void> = { beginPath: () => void (parts = 0), moveTo: () => void parts++, stroke: () => void strokes.push(parts) };
  const ctx = new Proxy({} as Record<string, unknown>, { get: (_, name: string) => does[name] ?? quiet, set: () => true });
  return { ctx: ctx as unknown as Canvas, strokes };
}

test('同一根线、样子一样的几段一笔画完；换了一根、换了颜色另起一笔（防：几个分岔共用的那一截叠着描，越描越深）', () => {
  const { ctx, strokes } = fakeCanvas(), pen = strandPen(ctx);
  pen.draw(path, GREY, 0.8, 0.26, 1, 'a');
  pen.draw(path, GREY, 0.8, 0.26, 1, 'a');
  pen.draw(path, GREY, 0.8, 0.26, 1, 'b');
  pen.draw(path, GREEN, 0.8, 0.26, 1, 'b');
  pen.lift();
  expect(strokes).toEqual([2, 1, 1]);
});

test('没写是哪一根的，一段一笔；看不见的不画', () => {
  const { ctx, strokes } = fakeCanvas(), pen = strandPen(ctx);
  pen.draw(path, GREY, 0.8, 0.26);
  pen.draw(path, GREY, 0.8, 0.26);
  pen.draw(path, GREY, 0.8, 0, 1, 'a');
  pen.draw(path, GREY, 0.8, 0.26, 0, 'a');
  pen.lift();
  pen.lift();
  expect(strokes).toEqual([1, 1]);
});
