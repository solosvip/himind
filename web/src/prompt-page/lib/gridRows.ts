// 视频、前端那两面墙怎么排：一格一条，格子一样大，画面都是 16:9。一行几格照这一栏多宽分，窗口宽了是格子多一列，不是格子变很大。
import type { WallRow } from './wallPlan';

/** 两格之间；画面下面的细线和两行字一共多高；一格差不多多宽 */
export interface GridSpace {
  gutter: number;
  foot: number;
  cell: number;
}

/** 一行几格，画面多高 */
export function gridOf(width: number, { gutter, cell }: GridSpace): { columns: number; high: number } {
  const columns = Math.max(1, Math.round(width / cell));
  return { columns, high: Math.round((((width + gutter) / columns - gutter) * 9) / 16) };
}

/** count 条照先后一格格往下排，边都落在整数上 */
export function gridRows(count: number, width: number, space: GridSpace): WallRow[] {
  const { columns, high } = gridOf(width, space), height = high + space.foot, edge = (n: number) => Math.round(((width + space.gutter) * n) / columns);
  return Array.from({ length: Math.ceil(count / columns) }, (_, row) => ({
    height,
    boxes: Array.from({ length: Math.min(columns, count - row * columns) }, (_, n) => (
      { x: edge(n), y: 0, w: edge(n + 1) - space.gutter - edge(n), h: height })),
  }));
}
