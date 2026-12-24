// 待归类那一页怎么分组、办过的几项怎么留在原处、几条收藏的线往哪收。
import type { WaitingCell } from '../../bridge';

/** 办过的一项：做了什么写一句，撤销用这一回的编号；gone 是不归类（整项变淡、叶子收起来） */
export interface Done {
  readonly text: string;
  readonly turn: string;
  readonly gone: boolean;
}

/**
 * 办过的那几项后台不再给，还要留在原处能撤销：照上一回摆的顺序留着，没办过又不再给的拿掉，新来的插在后台排在它前面那一项的后面。
 */
export function keep(before: readonly WaitingCell[], rows: readonly WaitingCell[], done: ReadonlyMap<string, Done>): WaitingCell[] {
  const fresh = new Map(rows.map((row) => [row.id, row]));
  const out = before.filter((row) => fresh.has(row.id) || done.has(row.id)).map((row) => fresh.get(row.id) ?? row);
  const have = new Set(out.map((row) => row.id));
  rows.forEach((row, index) => {
    if (have.has(row.id)) return;
    const above = index ? out.findIndex((one) => one.id === rows[index - 1]!.id) : -1;
    out.splice(above + 1, 0, row);
    have.add(row.id);
  });
  return out;
}

/** 够单独开一个主题的要几条收藏 */
export const ENOUGH = 3;

export interface Group {
  readonly name: string;
  readonly rows: readonly WaitingCell[];
}

export function grouped(rows: readonly WaitingCell[]): Group[] {
  const enough = (row: WaitingCell) => row.sources.length >= ENOUGH;
  return [
    { name: '可以新建主题', rows: rows.filter(enough) },
    { name: '收藏还不够', rows: rows.filter((row) => !enough(row)) },
  ].filter((group) => group.rows.length > 0);
}

/** 左边一条收藏高多少、两条之间空多少、来源那一行高多少 */
export interface Pitch {
  readonly row: number;
  readonly gap: number;
  readonly head: number;
}

/** 几条收藏来源那一行的中线高，收拢到叶子的高（头尾两条的正中） */
export function converge(count: number, pitch: Pitch): { from: number[]; leaf: number } {
  const from = Array.from({ length: count }, (_, i) => i * (pitch.row + pitch.gap) + pitch.head / 2);
  return { from, leaf: count ? (from[0]! + from[count - 1]!) / 2 : pitch.head / 2 };
}

/** 从 (x0, y0) 到 (x1, y1) 的一根线：两头都是平着出去、平着进来 */
export function bend(x0: number, y0: number, x1: number, y1: number): string {
  const mid = (x0 + x1) / 2;
  return `M${x0} ${y0}C${mid} ${y0} ${mid} ${y1} ${x1} ${y1}`;
}
