import { describe, expect, it } from 'vitest';
import { columnsFor, layoutWall, vertical, visibleSpots, type WallSpec } from './masonry';

const SPEC: WallSpec = { gap: 16, vgap: 24, pad: 28, top: 8, min: 220, ideal: 250, max: 280 };

describe('卡片墙几列', () => {
  it('列宽尽量在 220–280 之间，几列刚好铺满（防列宽忽大忽小、右边空出一截）', () => {
    for (const width of [300, 520, 640, 800, 1000, 1200, 1600]) {
      const { cols, colW } = columnsFor(width, SPEC);
      const inner = width - SPEC.pad * 2;
      expect(colW * cols + SPEC.gap * (cols - 1)).toBeCloseTo(Math.max(SPEC.min, inner), 5);
      if (cols > 1) expect(colW).toBeGreaterThanOrEqual(SPEC.min);
      // 宽过 max 只在多放一列就窄过 min 时（两头顾不全时宁宽勿窄，和新原型一样）
      const more = (inner - SPEC.gap * cols) / (cols + 1);
      if (colW > SPEC.max) expect(more).toBeLessThan(SPEC.min);
    }
  });
  it('窄得只放得下一列也是一列，不是零列', () => {
    expect(columnsFor(200, SPEC).cols).toBe(1);
  });
});

describe('卡片墙怎么摆', () => {
  it('按新到旧从左到右放，每张放进当前最短的那一列', () => {
    const hs = [300, 200, 250, 100, 100];
    const wall = layoutWall(hs.length, 600, SPEC, (i) => hs[i]!);
    expect(wall.cols).toBe(2);
    // 第 4 张放进左列以后左列底 456，还比右列 506 短，第 5 张接着放左列
    expect(wall.spots.map((s) => s.col)).toEqual([0, 1, 1, 0, 0]);
    expect(wall.spots[0]!.y).toBe(SPEC.top);
    expect(wall.spots[2]!.y).toBe(SPEC.top + 200 + SPEC.vgap);
  });
  it('差不到半个像素算一样高，放左边那列（防两列一样高时卡片跳来跳去）', () => {
    const hs = [200, 200.3, 100];
    const wall = layoutWall(hs.length, 600, SPEC, (i) => hs[i]!);
    expect(wall.spots[2]!.col).toBe(0);
  });
  it('墙高是最长那一列的底；高按列宽算', () => {
    const wall = layoutWall(3, 600, SPEC, (_, w) => w);
    expect(wall.height).toBeCloseTo(SPEC.top + wall.colW * 2 + SPEC.vgap * 2, 5);
  });
});

describe('↑↓ 按眼睛看到的走', () => {
  const hs = [300, 100, 100, 100, 100, 100];
  const wall = layoutWall(hs.length, 600, SPEC, (i) => hs[i]!);
  it('↓ 去同一列正下方那张，不跳到旁边一栏', () => {
    const next = vertical(wall, 1, 1);
    expect(next).not.toBeNull();
    expect(wall.spots[next!]!.col).toBe(wall.spots[1]!.col);
    expect(wall.spots[next!]!.y).toBeGreaterThan(wall.spots[1]!.y);
  });
  it('↑ 回到同一列上面那张；第一排往上、最后一张往下没有', () => {
    const below = vertical(wall, 1, 1)!;
    expect(vertical(wall, below, -1)).toBe(1);
    expect(vertical(wall, 0, -1)).toBeNull();
    const last = wall.spots.reduce((a, s, i) => (s.col === 0 && s.y > wall.spots[a]!.y ? i : a), 0);
    expect(vertical(wall, last, 1)).toBeNull();
  });
});

describe('看得见哪几张', () => {
  it('只要碰到看得见的这一段就算（只画这几张）', () => {
    const wall = layoutWall(10, 300, SPEC, () => 100);
    const shown = visibleSpots(wall, 250, 400);
    expect(shown.length).toBeGreaterThan(0);
    expect(shown.every((i) => wall.spots[i]!.y <= 400 && wall.spots[i]!.y + 100 >= 250)).toBe(true);
    expect(shown).not.toContain(0);
  });
});

describe('视频网格：一排排对齐（第 33 张工单）', () => {
  const GRID: WallSpec = { ...SPEC, min: 240, ideal: 300, max: 300, aligned: true };
  it('从左到右排满一排再换下一排，每排上沿一样高，下一排从这一排最高的那张下面开始（防按瀑布流错开）', () => {
    const hs = [200, 240, 220, 180, 200];
    const wall = layoutWall(hs.length, 1000, GRID, (i) => hs[i]!);
    expect(wall.cols).toBe(3);
    expect(wall.spots.map((s) => s.col)).toEqual([0, 1, 2, 0, 1]);
    expect(wall.spots.slice(0, 3).every((s) => s.y === GRID.top)).toBe(true);
    expect(wall.spots[3]!.y).toBe(GRID.top + 240 + GRID.vgap);
    expect(wall.spots[4]!.y).toBe(wall.spots[3]!.y);
    expect(wall.height).toBe(GRID.top + 240 + GRID.vgap + 200 + GRID.vgap);
  });
  it('列宽在 240～300：窗口变宽先加列，不把卡片拉大；两头顾不全时宁宽勿窄（和新原型一样）', () => {
    for (const width of [700, 1000, 1400, 1900]) {
      const { cols, colW } = columnsFor(width, GRID);
      expect(colW).toBeGreaterThanOrEqual(240);
      if (colW > 300) expect((width - GRID.pad * 2 - GRID.gap * cols) / (cols + 1)).toBeLessThan(240);
    }
  });
  it('↑↓ 还是同一列正下方、正上方那张', () => {
    const wall = layoutWall(6, 1000, GRID, () => 200);
    expect(vertical(wall, 1, 1)).toBe(4);
    expect(vertical(wall, 4, -1)).toBe(1);
    expect(vertical(wall, 4, 1)).toBeNull();
  });
  it('一张都没有：墙只有上面那一圈高', () => {
    expect(layoutWall(0, 1000, GRID, () => 200).height).toBe(GRID.top);
  });
});

describe('分段的墙（知识库的提示词照用途分组）', () => {
  const spec: WallSpec = { ...SPEC, lead: 76, apart: 64, least: 2 };
  const hs = [300, 100, 120, 200];
  const wall = layoutWall(hs.length, 800, spec, (i) => hs[i]!, new Set([0, 2]));
  it('新的一段从同一条线重新排起，和上一段最长那一列隔开（防两组的卡片咬在一起）', () => {
    expect(wall.spots[2]!.col).toBe(0);
    expect(wall.spots[2]!.y).toBe(SPEC.top + 300 + 64);
    expect(wall.spots[3]!.y).toBe(wall.spots[2]!.y);
  });
  it('左边给段的名字空出一栏', () => {
    expect(wall.spots[0]!.x).toBe(SPEC.pad + 76);
  });
  it('再窄也不少于两列', () => {
    expect(columnsFor(320, spec).cols).toBe(2);
  });
});
