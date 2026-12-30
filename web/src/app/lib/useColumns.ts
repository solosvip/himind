// 几栏各多宽（从 App.tsx 拆出来）：照窗口多宽、侧栏、详情开没开、这一页是什么算（layout.ts），拖分隔线拖出来的也记在这里。
import { useState } from 'react';
import type { DividerProps } from './Divider';
import { useDividerWant } from './Divider';
import { computeLayout, stageWidth, wallWidth, type LayoutInput } from './layout';
import { layoutSizes, useWindowWidth } from './useWindow';

export interface ColumnsInput {
  /** 你要侧栏开着 */
  sidebar: boolean;
  /** 开着哪条详情 */
  opened: boolean;
  /** 铺满窗口阅读 */
  full: boolean;
  kind: Pick<LayoutInput, 'photo' | 'original' | 'project' | 'settings' | 'beside'>;
  /** 列表那一栏也是一面墙，铺满时照墙的宽算（图片墙、提示词） */
  wall: boolean;
}

export function useColumns({ sidebar, opened, full, kind, wall }: ColumnsInput) {
  const { width, resizing } = useWindowWidth(), { wanted, want } = useDividerWant(kind.beside), [dragging, onDragging] = useState(false);
  const filled = full && opened;
  const layoutWith = (sidebarWanted: boolean, detailOpen = opened, wide = filled) =>
    computeLayout({ width, sizes: layoutSizes(), sidebarWanted, detailOpen, full: wide, ...wanted, ...kind });
  const layout = layoutWith(sidebar);
  // 列表那一栏变完以后多宽：大图铺满窗口时墙照没铺满的宽排着，缩回去不用重排
  const still = layoutWith(sidebar, opened, false);
  const laneWidth = still.list ?? (wall ? wallWidth : stageWidth)(width, layoutSizes(), still.sidebar === 'open');
  const list = layout.list ?? 0, { detail } = layout;
  const divider: DividerProps = {
    list, detail, original: kind.original, sidebar: layout.sidebar, onDragging,
    onWant: want(kind.project ? 'project' : kind.original ? 'page' : 'list', list + detail),
  };
  return { width, resizing, dragging, filled, layout, layoutWith, laneWidth, divider, beside: kind.beside && still.mode === 'split' };
}
