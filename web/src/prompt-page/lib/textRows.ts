// 文字那一类怎么铺（提示词第 18 张）：一排一到四条，一格露着原文的头六行；一排多高照它里面最高的那格。
// 正在来的、当天刚存的排在这一组最前面，其余从高到低：长短差不多的挨着，一排里不高一块低一块。搜着、筛着、条数少不分组的照原来的先后。
import type { WallRow } from './wallPlan';

export interface Note {
  /** 露着的原文多高 */
  high: number;
  /** 正在来的 */
  coming: boolean;
  /** 当天刚存的 */
  today: boolean;
}

export interface NoteSpace {
  /** 一列和一列之间 */
  gap: number;
  /** 一格里原文上面一共多高 */
  top: number;
}

const HOUR = 3_600_000, DAY = 24 * HOUR;
/** 是不是同一天：照北京时间，不跟这台电脑的时区 */
export const sameDay = (one: Date, other: Date) => Math.floor((one.getTime() + 8 * HOUR) / DAY) === Math.floor((other.getTime() + 8 * HOUR) / DAY);

/** 一排几条 */
export const columnsOf = (width: number) => (width >= 1640 ? 4 : width >= 1000 ? 3 : width >= 640 ? 2 : 1);

/** sorted：照长短排，不照原来的先后 */
export function noteRows(some: readonly Note[], width: number, { gap, top }: NoteSpace, sorted: boolean): WallRow[] {
  const columns = columnsOf(width), edge = (n: number) => Math.round(((width + gap) * n) / columns);
  const all = sorted ? neatly(some, columns) : some.map((_, n) => n);
  return Array.from({ length: Math.ceil(all.length / columns) }, (_, row) => {
    const order = all.slice(row * columns, (row + 1) * columns), height = top + Math.max(...order.map((n) => some[n]!.high));
    return { height, order, boxes: order.map((_, k) => ({ x: edge(k), y: 0, w: edge(k + 1) - gap - edge(k), h: height })) };
  });
}

function neatly(some: readonly Note[], columns: number): number[] {
  const highOf = (n: number) => some[n]!.high, down = (a: number, b: number) => highOf(b) - highOf(a), all = some.map((_, n) => n);
  const coming = all.filter((n) => some[n]!.coming), fresh = (n: number) => !some[n]!.coming && some[n]!.today;
  const first = [...coming, ...all.filter(fresh).sort(down)], rest = all.filter((n) => !some[n]!.coming && !fresh(n)).sort(down);
  // 前面这些占不满一排的，拿不比它们高的补上；都比它们高就拿最矮的
  const left = first.length % columns, most = Math.max(...first.slice(first.length - left).map(highOf));
  for (let n = left; n > 0 && n < columns && rest.length; n++) {
    const found = rest.findIndex((one) => highOf(one) <= most);
    first.push(...rest.splice(found < 0 ? rest.length - 1 : found, 1));
  }
  return [...first, ...rest];
}
