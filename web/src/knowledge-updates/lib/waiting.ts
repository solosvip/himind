// 待归类那一页怎么分组、办过的几项怎么留在原处、几条收藏的线往哪收。
import type { WaitingCell, WaitingStack, WaitingTwin } from '../../bridge';

/** 办过的一项：做了什么写一句，撤销用这一回的编号；gone 是不归类（整项变淡、叶子收起来） */
export interface Done {
  readonly text: string;
  readonly turn: string;
  readonly gone: boolean;
  /** 这一下是键盘按的：焦点才挪到「撤销」上，鼠标点的不挪（挪了会多一圈蓝框） */
  readonly byKey?: boolean;
}

/**
 * 办过的那几项后台不再给，还要留在原处能撤销：照上一回摆的顺序、办的时候的样子留着（跟着后台换新的，会跳到别的组里去），
 * 没办过又不再给的拿掉，新来的插在后台排在它前面那一项的后面。
 */
export function keep<T extends { readonly id: string }>(before: readonly T[], rows: readonly T[], done: ReadonlyMap<string, Done>): T[] {
  const fresh = new Map(rows.map((row) => [row.id, row]));
  const out = before.filter((row) => fresh.has(row.id) || done.has(row.id)).map((row) => (done.has(row.id) ? row : fresh.get(row.id)!));
  const have = new Set(out.map((row) => row.id));
  rows.forEach((row, index) => {
    if (have.has(row.id)) return;
    const above = index ? out.findIndex((one) => one.id === rows[index - 1]!.id) : -1;
    out.splice(above + 1, 0, row);
    have.add(row.id);
  });
  return out;
}

/** 一对没有自己的号：拿两页的号合起来认 */
export const paired = (twins: readonly WaitingTwin[]) => twins.map((twin) => ({ ...twin, id: twin.pages.map((page) => page.id).join('+') }));

/** 一摞一共几页，归在里面几页下面的也算 */
export const pagesIn = ({ pages }: Pick<WaitingStack, 'pages'>) => pages.reduce((sum, page) => sum + 1 + page.below, 0);

/** 等着主干点头的那一组：没地方放的几摞也在这里 */
export const TRUNKS = '确认主干';
/** 够单独开一个主题的要几条收藏 */
export const ENOUGH = 3;

export interface Group {
  readonly name: string;
  readonly rows: readonly WaitingCell[];
}

/** 等着新主干的排最前：主干不点头，条数再多也归不上去。组名和知识树头一天「如何开始」的第三步同一个说法 */
export function grouped(rows: readonly WaitingCell[]): Group[] {
  const placed = rows.filter((row) => !row.trunk), enough = (row: WaitingCell) => row.sources.length >= ENOUGH;
  return [
    { name: TRUNKS, rows: rows.filter((row) => row.trunk) },
    { name: '可以新建主题', rows: placed.filter(enough) },
    { name: '收藏还不够', rows: placed.filter((row) => !enough(row)) },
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

/** 线开头平着走几成、从几成起又是平的：几根收到一起以后有一小段共用的直茎，再进叶子 */
const FLAT = { from: 0.06, to: 0.86 };

/** 从 (x0, y0) 到 (x1, y1) 的一根线：弯都在中间那一段 */
export function bend(x0: number, y0: number, x1: number, y1: number): string {
  const at = (part: number) => x0 + (x1 - x0) * part;
  const [a, b] = [at(FLAT.from), at(FLAT.to)];
  const third = (b - a) / 3;
  const n = (value: number) => Math.round(value * 100) / 100;
  return `M${x0} ${y0}H${n(a)}C${n(a + third)} ${y0} ${n(b - third)} ${y1} ${n(b)} ${y1}H${x1}`;
}
