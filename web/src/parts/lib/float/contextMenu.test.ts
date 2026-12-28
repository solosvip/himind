import { describe, expect, it } from 'vitest';
import { insideBoxes } from './contextMenu';

// 选中了两行字：第一行 100～300，第二行 100～180
const lines = [
  { left: 100, top: 10, right: 300, bottom: 30 },
  { left: 100, top: 30, right: 180, bottom: 50 },
];

describe('右键点在不在选中的字上', () => {
  it('点在哪一行上都算（防：选中两行，在第二行上点右键出成这一条的菜单，拷贝不了）', () => {
    expect(insideBoxes(lines, 150, 20)).toBe(true);
    expect(insideBoxes(lines, 170, 40)).toBe(true);
  });

  it('点在选中的字外面不算：第二行后面空着的地方、上面一行（防：选了一段字以后，在空白处点右键还是系统的）', () => {
    expect(insideBoxes(lines, 250, 40)).toBe(false);
    expect(insideBoxes(lines, 150, 5)).toBe(false);
    expect(insideBoxes([], 150, 20)).toBe(false);
  });
});
