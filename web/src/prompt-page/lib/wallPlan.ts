// 一面墙怎么排（图片、视频都照它）：一组一个标题，下面一排一排；哪一格摆在哪全是照尺寸算出来的数，不量页面。
// 空着的组也有标题，说一声空着：刚建好的分类，里面还没有。
// 只画看得见的那几排、在哪一排下面展开、点了分类滑到哪、变宽变窄时钉住谁，都照这份数。
import type { ShelfKey } from '../../prompts';
import type { Box } from './mosaic';

export interface WallGroup<E> {
  /** 不分组时是 null，没有标题 */
  key: ShelfKey | null;
  name: string;
  /** 标题后面写几条：正在来的不算进去 */
  count: number;
  entries: readonly E[];
}

/** 排好的一排：多高，几格各摆在哪（从这一排的左上角算）；不照先后摆的写明每格是这一组的第几条 */
export interface WallRow {
  height: number;
  boxes: readonly Box[];
  order?: readonly number[];
}

export interface WallCell {
  key: string;
  /** 在哪一组 */
  shelf: ShelfKey | null;
  /** 在第几排：展开的那块开在这一排下面 */
  row: number;
  /** 从墙的左上角算 */
  box: Box;
}

export interface WallHead {
  key: ShelfKey;
  name: string;
  count: number;
  /** 里面一条都没有，也没有正在来的 */
  empty: boolean;
  y: number;
}

/** 空着的一组，标题后面不写数，写这个 */
export const EMPTY = '暂无提示词';

export interface WallPlan {
  height: number;
  /** 一排和一排之间；展开的那块上下也各留这么多 */
  gap: number;
  heads: readonly WallHead[];
  /** 每一排的上沿、下沿 */
  rows: readonly { top: number; bottom: number }[];
  /** 从前到后 */
  cells: readonly WallCell[];
  byKey: ReadonlyMap<string, WallCell>;
}

export interface WallSpace {
  /** 标题那一行连它下面的空 */
  head: number;
  /** 上一组最后一排到下一组的标题 */
  between: number;
  /** 一排和一排之间 */
  gap: number;
}

type Arrange<E> = (entries: readonly E[]) => readonly WallRow[];

export function planWall<E extends { key: string }>(groups: readonly WallGroup<E>[], arrange: Arrange<E>, space: WallSpace): WallPlan {
  const heads: WallHead[] = [], rows: { top: number; bottom: number }[] = [], cells: WallCell[] = [];
  let y = 0;
  for (const { key, name, count, entries } of groups) {
    if (key === null && !entries.length) continue;
    if (rows.length || heads.length) y += space.between;
    if (key !== null) {
      heads.push({ key, name, count, empty: !entries.length, y });
      y += space.head;
    }
    let at = 0;
    arrange(entries).forEach(({ height, boxes, order }, index) => {
      if (index) y += space.gap;
      boxes.forEach((box, k) => cells.push({ key: entries[order?.[k] ?? at + k]!.key, shelf: key, row: rows.length, box: { ...box, y: y + box.y } }));
      at += boxes.length;
      rows.push({ top: y, bottom: y + height });
      y += height;
    });
  }
  return { height: y, gap: space.gap, heads, rows, cells, byKey: new Map(cells.map((one) => [one.key, one])) };
}

/** 重排时眼前头一条挪去了别的组、没有了：不跟着它走，让眼前别的大多数留在原处。moves 是它们各往下挪了多少，回滚动量该补多少；
    挪得都不一样的照挪得最少的，一条都没留下的不补 */
export function steadyBy(moves: readonly number[]): number {
  const times = new Map<number, number>();
  for (const one of moves) times.set(one, (times.get(one) ?? 0) + 1);
  return [...times].sort(([a, n], [b, m]) => m - n || Math.abs(a) - Math.abs(b))[0]?.[0] ?? 0;
}

/** 滚到这儿时在看哪一组：标题已经过了 line 的最后一组；头一组还没过的是 null。below：一处往下多挪了多少（展开着的） */
export function shelfAt(heads: readonly Pick<WallHead, 'key' | 'y'>[], line: number, below: (y: number) => number = () => 0): ShelfKey | null {
  let now: ShelfKey | null = null;
  for (const { key, y } of heads) if (y + below(y) <= line) now = key;
  return now;
}
