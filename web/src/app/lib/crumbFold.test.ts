// 工具栏那条路放不下时收几层（第 38 张知识库工单）。防的是：760 宽时每一段只剩一个字，认不出是哪儿。
import { expect, test } from 'vitest';
import { foldOf } from './crumbFold';

/** 五层，每层 80 宽、隔 20；「…」连着箭头 40 */
const FIVE = { starts: [0, 100, 200, 300, 400], end: 480, more: 40 };

test('放得下就全写着；放不下从最前面收，少收一层是一层', () => {
  expect([480, 479, 420, 419, 320, 319].map((room) => foldOf(FIVE, room))).toEqual([0, 1, 1, 2, 2, 3]);
});

test('再窄也留着最后两层；只有两层的一层都不收', () => {
  expect(foldOf(FIVE, 50)).toBe(3);
  expect(foldOf({ starts: [0, 100], end: 480, more: 40 }, 50)).toBe(0);
  expect(foldOf({ starts: [0], end: 480, more: 40 }, 50)).toBe(0);
});
