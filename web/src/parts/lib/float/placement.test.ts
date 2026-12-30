// 菜单、下一级、悬停说明摆在哪：靠窗口边时往里弹，不出窗口（docs/adr/0003，第 1 段第 07 张工单的验收）
import { describe, expect, it } from 'vitest';
import { placeAbove, placeAtPoint, placeBelow, placeBeside, placeSubmenu } from './placement';

const view = { width: 800, height: 600 };
const size = { width: 200, height: 150 };
const margin = 8;
const inside = (p: { left: number; top: number }) =>
  p.left >= margin && p.top >= margin && p.left + size.width <= view.width - margin && p.top + size.height <= view.height - margin;

describe('往上展开（播放器的「⋯」）', () => {
  it('在控制栏上面、右边对齐，从右下角长出来', () => {
    expect(placeAbove({ left: 560, top: 400, width: 40, height: 38 }, size, view, { align: 'end', gap: 6, margin })).toEqual({ left: 400, top: 244, origin: 'bottom right' });
  });
  it('上面放不下（视频挨着窗口顶）：放到下面，不出窗口', () => {
    const p = placeAbove({ left: 560, top: 100, width: 40, height: 38 }, size, view, { align: 'end', gap: 6, margin });
    expect(p).toEqual({ left: 400, top: 144, origin: 'top right' });
    expect(inside(p)).toBe(true);
  });
  it('下一级的底边不低过上一级的（防：往下掉，盖住控制栏）', () => {
    const parent = { left: 300, top: 200, width: 200, height: 120 };
    const options = { overlap: 4, paddingTop: 6, margin, floor: 320 };
    expect(placeSubmenu(parent, 290, size, view, options).top).toBe(170);
    expect(placeSubmenu(parent, 160, size, view, options).top).toBe(154);
  });
});

describe('贴着按钮展开', () => {
  const button = { left: 100, top: 100, width: 38, height: 38 };
  it('平时：在按钮下面、左边对齐，从左上角长出来', () => {
    expect(placeBelow(button, size, view, { gap: 6, margin })).toEqual({ left: 100, top: 144, origin: 'top left' });
  });
  it('右边对齐：菜单右边和按钮右边齐', () => {
    expect(placeBelow({ left: 500, top: 100, width: 38, height: 38 }, size, view, { align: 'end', gap: 6, margin })).toEqual({ left: 338, top: 144, origin: 'top right' });
  });
  it('居中：悬停说明在按钮正下方居中', () => {
    expect(placeBelow({ left: 400, top: 100, width: 40, height: 20 }, { width: 100, height: 20 }, view, { align: 'center', gap: 6, margin }).left).toBe(370);
  });
  it('按钮靠窗口底：下面放不下就翻到上面，从左下角长出来', () => {
    const low = { left: 100, top: 520, width: 38, height: 38 };
    const p = placeBelow(low, size, view, { gap: 6, margin });
    expect(p).toEqual({ left: 100, top: 520 - 6 - 150, origin: 'bottom left' });
    expect(inside(p)).toBe(true);
  });
  it('已经在上面的，里面变矮了再摆：还在上面；变得太高、上面放不下了才换（防：打字筛掉几行，面板从按钮上面翻到下面，正要点的那行跑了）', () => {
    const low = { left: 100, top: 400, width: 38, height: 38 }, options = { gap: 6, margin, up: true };
    expect(placeBelow(low, { width: 200, height: 60 }, view, options)).toEqual({ left: 100, top: 400 - 6 - 60, origin: 'bottom left' });
    expect(placeBelow({ ...low, top: 200 }, { width: 200, height: 240 }, view, options)).toMatchObject({ top: 244, origin: 'top left' });
  });
  it('按钮靠窗口右边：往里挪，不出窗口', () => {
    const p = placeBelow({ left: 760, top: 100, width: 38, height: 38 }, size, view, { gap: 6, margin });
    expect(p.left).toBe(800 - 8 - 200);
    expect(inside(p)).toBe(true);
  });
  it('上下都放不下（窗口很矮）：放下面，夹在窗口里', () => {
    const p = placeBelow({ left: 100, top: 60, width: 38, height: 38 }, size, { width: 800, height: 200 }, { gap: 6, margin });
    expect(p.top).toBe(200 - 8 - 150);
  });
});

describe('贴着正在改的那一格', () => {
  const beside = (cell: { left: number; top: number; width: number; height: number }, x = cell.left + 10, big = size, was?: number) =>
    placeBeside(cell, big, view, { x, gap: 6, margin, was });
  it('下面放得下放下面，放不下放上面', () => {
    expect(beside({ left: 100, top: 100, width: 180, height: 200 })).toMatchObject({ left: 100, top: 306, origin: 'top left' });
    expect(beside({ left: 100, top: 300, width: 180, height: 200 })).toMatchObject({ left: 100, top: 144, origin: 'bottom left' });
  });
  it('上下都不够高的放旁边：右边够就右边，不够左边（防：面板盖住正在换的那张图，看不见换成了什么）', () => {
    expect(beside({ left: 100, top: 120, width: 180, height: 400 })).toMatchObject({ left: 286, top: 120, origin: 'top left' });
    expect(beside({ left: 600, top: 100, width: 180, height: 480 })).toMatchObject({ left: 394, top: 100, origin: 'top right' });
  });
  it('很宽的一格：从鼠标点的那儿展开；比面板窄的，左边和它对齐', () => {
    expect(beside({ left: 20, top: 100, width: 700, height: 120 }, 430)).toMatchObject({ left: 430, top: 226 });
    expect(beside({ left: 20, top: 100, width: 700, height: 120 }, 780).left).toBe(592);
    expect(beside({ left: 300, top: 100, width: 150, height: 120 }, 420).left).toBe(300);
  });
  it('哪边都放不下：挑盖住最少的，不出窗口', () => {
    expect(beside({ left: 200, top: 60, width: 400, height: 480 }, 300, { width: 500, height: 500 })).toMatchObject({ left: 292, top: 60, origin: 'top left' });
  });
  it('里面变小了再摆：原来那一边还放得下就不换（防：图读出来的那一下，面板从右边跳到下面）', () => {
    const cell = { left: 100, top: 100, width: 180, height: 200 }, { side } = beside(cell, 110, { width: 200, height: 400 });
    expect(beside(cell, 110, size, side)).toMatchObject({ left: 286, top: 100, side });
    expect(beside(cell, 110, { width: 560, height: 150 }, side)).toMatchObject({ left: 100, top: 306 });
  });
});

describe('右键菜单', () => {
  it('平时：从鼠标那一点往右下展开', () => {
    expect(placeAtPoint({ x: 300, y: 200 }, size, view, { margin })).toEqual({ left: 300, top: 200, origin: 'top left' });
  });
  it('点在右下角：往左上展开，整个菜单还在窗口里', () => {
    const p = placeAtPoint({ x: 790, y: 590 }, size, view, { margin });
    expect(p).toEqual({ left: 590, top: 440, origin: 'bottom right' });
    expect(inside(p)).toBe(true);
  });
  it('点在左上角外面一点：夹回窗口里', () => {
    expect(inside(placeAtPoint({ x: 2, y: 2 }, size, view, { margin }))).toBe(true);
  });
});

describe('下一级', () => {
  const parent = { left: 100, top: 100, width: 220, height: 300 };
  it('平时：贴着上一级右边、叠一点，第一项和打开它的那一项对齐', () => {
    expect(placeSubmenu(parent, 180, size, view, { overlap: 4, paddingTop: 6, margin })).toEqual({ left: 316, top: 174, origin: 'top left', flipped: false });
  });
  it('右边放不下：翻到左边', () => {
    const p = placeSubmenu({ left: 520, top: 100, width: 220, height: 300 }, 180, size, view, { overlap: 4, paddingTop: 6, margin });
    expect(p).toMatchObject({ left: 520 - 200 + 4, flipped: true, origin: 'top right' });
    expect(inside(p)).toBe(true);
  });
  it('那一项靠窗口底：往上挪，不出窗口', () => {
    const p = placeSubmenu(parent, 560, size, view, { overlap: 4, paddingTop: 6, margin });
    expect(p.top).toBe(600 - 8 - 150);
  });
});
