// 改一段时，格子里的几个动作：打字、回车、退到上一格、删一行、添一行、粘贴。都是收下现在的几行，回改好的几行和光标该在哪。
import { isBlank, isFolded, isNext, isSplit, newId, readSheet, type Row } from './sheet';

/** 光标在哪一行、第几格、第几个字前面 */
export interface Caret {
  id: number;
  col: number;
  at: number;
}
export interface Edited {
  rows: readonly Row[];
  caret: Caret;
}

type Rows = readonly Row[];
const END = Number.MAX_SAFE_INTEGER;
const where = (rows: Rows, id: number) => rows.findIndex((row) => row.id === id);
const put = (cells: readonly string[], col: number, text: string) => cells.map((cell, i) => (i === col ? text : cell));
const swap = (rows: Rows, i: number, ...next: Row[]): Rows => [...rows.slice(0, i), ...next, ...rows.slice(i + 1)];
/** 一格里能写几行的 */
export const isLong = (row: Row) => row.look === 'code' || row.look === 'quote';
/** 光标到最后一格的末尾 */
export const endOf = (row: Row): Caret => ({ id: row.id, col: row.cells.length - 1, at: END });

/** 一行正文，前面空一行 */
export const plain = (text: string): Row => ({ id: newId(), look: 'text', form: 'plain', cells: [text], raw: null, above: 1, pre: '' });
/** 照这一行的样子添一行空的 */
function like(row: Row): Row {
  if (row.look === 'text' || isLong(row)) return plain('');
  const from = row.look === 'head' ? { ...row, look: 'table' as const, tails: undefined, post: undefined } : row;
  return { ...from, id: newId(), cells: row.cells.map(() => ''), raw: null, above: 0, bold: undefined, sep: undefined, follows: true };
}
/** 同一种的一行，只有一整句 */
const oneLine = (row: Row, text: string): Row => (row.look === 'text' ? plain(text) : { ...like(row), form: 'plain', cells: [text] });

export function typeIn(rows: Rows, id: number, col: number, text: string): Rows {
  return rows.map((row) => (row.id === id ? { ...row, raw: null, cells: put(row.cells, col, isLong(row) ? text : text.replace(/\s*\n\s*/g, ' ')) } : row));
}

export function addAfter(rows: Rows, id: number): Edited {
  const i = where(rows, id), made = like(rows[i]!);
  return { rows: swap(rows, i, rows[i]!, made), caret: { id: made.id, col: 0, at: 0 } };
}

/** 回车：后面还有格的去下一格；最后一格，左右分栏的添一行，一整句的从光标断成两行。空着的一项再按一下，出了这份清单，接着写正文 */
export function enter(rows: Rows, { id, col, at }: Caret): Edited {
  const i = where(rows, id), row = rows[i]!;
  if (row.look === 'head' && isFolded(row)) return { rows, caret: { id: rows[i + 1]!.id, col, at: 0 } };
  if (col < row.cells.length - 1) return { rows, caret: { id, col: col + 1, at: 0 } };
  if (isSplit(row.form)) return addAfter(rows, id);
  if (row.look !== 'text' && isBlank(row)) {
    const out = plain('');
    return { rows: swap(rows, i, out), caret: endOf(out) };
  }
  const text = row.cells[col]!, after = text.slice(at).trimStart();
  const next = after || row.form === 'title' ? oneLine(row, after) : like(row);
  const kept = after ? { ...row, raw: null, cells: put(row.cells, col, text.slice(0, at).trimEnd()) } : row;
  return { rows: swap(rows, i, kept, next), caret: { id: next.id, col: 0, at: 0 } };
}

/** 删掉一行：它前面空的让给下一行；表里一行都不剩了，表头跟着走。删光了留一行空的 */
export function remove(rows: Rows, id: number): Edited {
  const i = where(rows, id), next = rows[i + 1], lone = rows[i - 1]?.look === 'head' && next?.look !== 'table', from = lone ? i - 1 : i;
  const rest = [...rows.slice(0, from), ...(next ? [{ ...next, above: Math.max(next.above, rows[from]!.above) }, ...rows.slice(i + 2)] : [])];
  if (rest.length === 0) {
    const empty = plain('');
    return { rows: [empty], caret: endOf(empty) };
  }
  const near = rest[from]?.look === rows[i]!.look ? rest[from]! : (rest[from - 1] ?? rest[from]!);
  return { rows: rest, caret: near === rest[from] ? { id: near.id, col: 0, at: 0 } : endOf(near) };
}

/** 挨着的那一格：dir 是 -1 往前、1 往后；整行地走（上下键）时，左右分栏的停在同一栏 */
export function neighbour(rows: Rows, { id, col }: Pick<Caret, 'id' | 'col'>, dir: 1 | -1, byRow = false): Caret | null {
  const i = where(rows, id), at = dir < 0 ? END : 0;
  if (!byRow && rows[i]!.cells[col + dir] !== undefined) return { id, col: col + dir, at };
  // 折着排的表，表头写在每一格前面，走的时候跳过它
  const near = rows[i + dir], next = near?.look === 'head' && isFolded(near) ? rows[i + dir * 2] : near;
  if (!next) return null;
  const last = next.cells.length - 1;
  return { id: next.id, col: byRow && isSplit(next.form) ? Math.min(col, last) : dir < 0 ? last : 0, at };
}

/** 在一格开头按删除：整行空着的删掉；和上一行是同一种一整句的，接到它后面；别的只是退到上一格 */
export function back(rows: Rows, { id, col }: Pick<Caret, 'id' | 'col'>): Edited | null {
  const i = where(rows, id), row = rows[i]!, prev = rows[i - 1], to = neighbour(rows, { id, col }, -1);
  if (isBlank(row) && row.look !== 'head' && rows.length > 1 && col === 0) {
    const gone = remove(rows, id);
    return to && gone.rows.some((one) => one.id === to.id) ? { rows: gone.rows, caret: to } : gone;
  }
  if (!to) return null;
  if (row.form !== 'plain' || isLong(row) || prev?.look !== row.look || isSplit(prev.form) || prev.form === 'title') return { rows, caret: to };
  const before = prev.cells.at(-1)!, joined = { ...prev, raw: null, cells: put(prev.cells, prev.cells.length - 1, before + row.cells[0]!) };
  return { rows: [...rows.slice(0, i - 1), joined, ...rows.slice(i + 1)], caret: { ...to, at: before.length } };
}

const MARK = /^\s*(?:[-*+•·]|\d{1,3}[.)、])\s+/;
/** 粘贴好几行：一整句的地方一行变一行，粘进正文的照 MD 认出清单和表；分了栏的格子里接成一行。只有一行的回 null，照平常那样粘 */
export function paste(rows: Rows, { id, col, at }: Caret, end: number, pasted: string): Edited | null {
  const i = where(rows, id), row = rows[i]!, lines = pasted.replace(/\r\n?/g, '\n').split('\n').filter((line) => line.trim());
  if (isLong(row) || !/[\r\n]/.test(pasted.trim())) return null;
  const text = row.cells[col]!, before = text.slice(0, at), after = text.slice(end);
  if (isSplit(row.form) || col < row.cells.length - 1) {
    const said = before + lines.map((line) => line.trim()).join(' ');
    return { rows: typeIn(rows, id, col, said + after), caret: { id, col, at: said.length } };
  }
  const read = row.look === 'text' ? readSheet(pasted) : lines.map((line) => oneLine(row, line.replace(MARK, '').trim()));
  // 粘进正文的，一行就是一段；清单、表和别的之间空一行
  const apart = (one: Row, k: number) => row.look === 'text' && (one.look === 'text' || !isNext(read[k - 1], one));
  const made = read.map((one, k) => (apart(one, k) ? { ...one, above: Math.max(one.above, 1) } : one));
  const first = made[0]!, joins = first.look === row.look && first.form === 'plain';
  const head = { ...row, raw: null, cells: put(row.cells, col, joins ? before + first.cells[0]! : before) };
  const rest = joins ? made.slice(1) : made, tail = rest.at(-1), out = isBlank(head) ? rest : [{ ...head }, ...rest];
  if (tail && tail.look === row.look && tail.form === 'plain') {
    const said = tail.cells[0]!;
    out[out.length - 1] = { ...tail, raw: null, cells: [said + after] };
    return { rows: swap(rows, i, ...out), caret: { id: tail.id, col: 0, at: said.length } };
  }
  const more = after.trim() ? [oneLine(row, after)] : [];
  return { rows: swap(rows, i, ...out, ...more), caret: more[0] ? { id: more[0].id, col: 0, at: 0 } : endOf(out.at(-1)!) };
}
