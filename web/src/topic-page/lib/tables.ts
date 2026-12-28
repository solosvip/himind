// 主题页里的表：哪一栏是名字、数、一段话，数靠哪边对齐，哪一栏在底下画横条。
// 表头写成「内存（横条，满 64 GB）」的那一栏画横条，没写满是多少的，拿这一栏最大的当满；第一格加黑的那一行标亮。
import type { MdBlock } from '../../markdown';
import { textWidth } from '../../tweet';
import { marked, marker } from './marker';
import { pieces, type Piece } from './prose';

export interface Column {
  name: string;
  /** 第一栏是名字；一格不长、大半写着数的是数；别的是一段话 */
  kind: 'name' | 'number' | 'text';
  /** 数排在最后一段话后面的靠右，前面的靠左；一段话都没有的全靠右 */
  end: boolean;
  /** 夹在名字和最后一段话中间的，字淡一档 */
  quiet: boolean;
}

export interface Row {
  cells: readonly (readonly Piece[])[];
  /** 这一行哪一格引到的都算 */
  claims: readonly string[];
  best: boolean;
  /** 横条多长：占满的几成；这一格没有数是 null */
  part: number | null;
}

export interface Table {
  kind: 'table';
  columns: readonly Column[];
  rows: readonly Row[];
  /** 写在表头里的出处：管整张表 */
  claims: readonly string[];
  /** 画横条的是第几栏 */
  bar: number | null;
  /** 只有名字、画横条的数、至多一句短话：排成一行一条的榜，话跟在横条后面。值是那句话的那一栏，没有是 -1 */
  rank: number | null;
}

/** 一格最宽到这么多个汉字，还算是一个数 */
const NUMBER_WIDTH = 6.5;
/** 榜上跟在横条后面的话最多这么长 */
const NOTE_WIDTH = 16;
const BAR = /^(.*?)\s*[（(]\s*横条\s*(?:[，,、；;]\s*满\s*([^（）()]+?)\s*)?[）)]$/;
const UNITS: Record<string, number> = { 千: 1e3, 万: 1e4, 亿: 1e8, KB: 1e3, MB: 1e6, GB: 1e9, TB: 1e12 };

const bare = (text: string) => text.replace(marker(), '').replace(/\*\*|`/g, '').trim();
const isNumber = (text: string) => /^(?:约|大约|超过|不到|至少|最多|最少)?\s*[~≈<>≤≥+$¥€-]*\s*\d/.test(text) || (textWidth(text) <= NUMBER_WIDTH && /\d/.test(text));

/** 一格里头一个数，和它后面跟着的单位 */
function amount(text: string): { value: number; unit: number | null } | null {
  const match = /(\d[\d,]*(?:\.\d+)?)\s*(千|万|亿|[KMGT]B)?/i.exec(bare(text));
  return match ? { value: Number(match[1]!.replaceAll(',', '')), unit: match[2] ? UNITS[match[2].toUpperCase()]! : null } : null;
}

/** 一栏各格占满的几成。满是多少没写单位的，照这一栏用的单位 */
function parts(cells: readonly string[], full: string | undefined): (number | null)[] {
  const found = cells.map(amount), known = found.find((one) => one?.unit)?.unit ?? 1;
  const size = (one: ReturnType<typeof amount>) => (one ? one.value * (one.unit ?? known) : null);
  const sizes = found.map(size), most = (full && size(amount(full))) || Math.max(...sizes.map((one) => one ?? 0));
  return sizes.map((one) => (one === null || !(most > 0) ? null : Math.min(1, one / most)));
}

export function readTable({ head, rows }: Extract<MdBlock, { k: 'table' }>): Table {
  const width = head.length, cells = rows.map((row) => Array.from({ length: width }, (_, i) => row[i] ?? ''));
  const heads = head.map(bare), drawn = heads.map((one) => BAR.exec(one)), found = drawn.findIndex((one, i) => i > 0 && one !== null);
  const bar = found > 0 ? found : null;
  const kinds = heads.map((_, i): Column['kind'] => {
    if (i === 0) return 'name';
    const column = cells.map((row) => bare(row[i]!)).filter(Boolean);
    const short = column.every((one) => textWidth(one) <= NUMBER_WIDTH + 1);
    return i === bar || (column.length > 0 && short && column.filter(isNumber).length * 2 >= column.length) ? 'number' : 'text';
  });
  const last = kinds.lastIndexOf('text');
  const long = (i: number) => Math.max(...cells.map((row) => textWidth(bare(row[i]!))));
  const rest = kinds.map((_, i) => i).filter((i) => i > 0 && i !== bar);
  const ranked = bar !== null && rest.length <= 1 && rest.every((i) => kinds[i] === 'text' && long(i) <= NOTE_WIDTH);
  const sizes = bar === null ? [] : parts(cells.map((row) => row[bar]!), drawn[bar]![2]);
  return {
    kind: 'table',
    columns: heads.map((name, i) => ({
      name: drawn[i]?.[1] ?? name,
      kind: kinds[i]!,
      end: kinds[i] === 'number' && i > last,
      quiet: i > 0 && i !== bar && i <= last,
    })),
    rows: cells.map((row, k) => ({
      cells: row.map((cell) => pieces(cell.replace(marker(), '').trim())),
      claims: [...new Set(row.flatMap(marked))],
      best: /^\*\*[^*]+\*\*$/.test(row[0]!.replace(marker(), '').trim()),
      part: sizes[k] ?? null,
    })),
    claims: [...new Set(head.flatMap(marked))],
    bar,
    rank: ranked ? (rest[0] ?? -1) : null,
  };
}
