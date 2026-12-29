// 一面墙怎么排（图片、视频都照它）：一组一个标题，下面一排一排；哪一格摆在哪全是照尺寸算出来的数，不量页面。
// 空着的组也有标题，说一声空着：刚建好的分类，里面还没有。
// 摊开着的合集（提示词第 07 张）：在它那一排下面多出一块（WallTray），头上一行名字，下面照样一排一排，和外面的格子是同一份。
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
  /** 在哪个摊开着的合集里 */
  tray: string | null;
}

/** 摊开着的一个合集占的那一块 */
export interface WallTray {
  /** 合集那一格的 */
  key: string;
  top: number;
  height: number;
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
  /** 每一排的上沿、下沿；合集里的几排接在它那一排后面 */
  rows: readonly { top: number; bottom: number }[];
  trays: readonly WallTray[];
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
  /** 摊开的合集：上沿到里面头一排（上面的空、名字那一行），最后一排到下沿 */
  lid: number;
  foot: number;
}

type Arrange<E> = (entries: readonly E[]) => readonly WallRow[];

/** 里面有东西要摊开的一格写着 spread；没摊开的、不是合集的不写。turn：第几个摊开的 */
export interface WallEntry<E> {
  key: string;
  spread?: readonly E[];
  turn?: number;
}

export function planWall<E extends WallEntry<E>>(groups: readonly WallGroup<E>[], arrange: Arrange<E>, space: WallSpace): WallPlan {
  const heads: WallHead[] = [], rows: { top: number; bottom: number }[] = [], trays: WallTray[] = [], cells: WallCell[] = [];
  let y = 0;
  /** 一排排往下摆；一排里有摊开着的合集，它那一块接在这一排下面。摊开着几个的，刚摊开的紧挨着这一排：不然点了它，它摊在几屏以外，像没反应 */
  const lay = (entries: readonly E[], shelf: ShelfKey | null, tray: string | null) => {
    let at = 0;
    arrange(entries).forEach(({ height, boxes, order }, index) => {
      if (index) y += space.gap;
      const its = boxes.map((_, k) => entries[order?.[k] ?? at + k]!);
      boxes.forEach((box, k) => cells.push({ key: its[k]!.key, shelf, row: rows.length, box: { ...box, y: y + box.y }, tray }));
      at += boxes.length;
      rows.push({ top: y, bottom: y + height });
      y += height;
      for (const { key, spread } of its.filter((one) => one.spread).sort((a, b) => (b.turn ?? 0) - (a.turn ?? 0))) {
        const top = (y += space.gap);
        y += space.lid;
        lay(spread!, shelf, key);
        y += space.foot;
        trays.push({ key, top, height: y - top });
      }
    });
  };
  for (const { key, name, count, entries } of groups) {
    if (key === null && !entries.length) continue;
    if (rows.length || heads.length) y += space.between;
    if (key !== null) {
      heads.push({ key, name, count, empty: !entries.length, y });
      y += space.head;
    }
    lay(entries, key, null);
  }
  return { height: y, gap: space.gap, heads, rows, trays, cells, byKey: new Map(cells.map((one) => [one.key, one])) };
}

/** 排出来和原来一模一样的（只改了题目、标了星、换看中文），还用原来那一份：墙看它是不是同一份，认有没有重排 */
export function keepPlan(was: WallPlan | null, now: WallPlan): WallPlan {
  const told = ({ byKey: _, ...rest }: WallPlan) => JSON.stringify(rest);
  return was && told(was) === told(now) ? was : now;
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
