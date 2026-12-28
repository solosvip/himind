// 一行字照查过的几句切成一截一截：每一截归哪几句，哪几句到这里说完、后面长叶子。
// 两句挨着、一句套在另一句里、同一句分在好几行里，都照所有的边切开，谁也不盖住谁。
import type { OriginalNote } from '../../../bridge';
import { BARE_URL } from '../../../markdown';
import { lastWord } from '../prose';
import type { Row } from './rows';

export interface Cut {
  text: string;
  /** 归哪几句（第几处批注）：原话短的在前，画线照头一个；没查过的字是空的 */
  notes: readonly number[];
  /** 哪几句到这里说完 */
  ends: readonly number[];
  /** 有叶子跟着的：末尾那个词、紧跟的标点单拿出来，和叶子绑在一起不折行 */
  tail: string;
  stop: string;
}

/** 紧跟在后面、不能落到下一行开头的标点 */
const STOP = /^[，。；：、？！）」』”》】.,;:?!)]+/;
const ENDS_IN_URL = new RegExp(`(?:${BARE_URL.source})$`);

interface Place {
  note: number;
  from: number;
  to: number;
}

/** 几行 → 每行几格 → 每格几截 */
export function cutRows(rows: readonly Row[], notes: readonly Pick<OriginalNote, 'at'>[]): Cut[][][] {
  const places = new Map<number, Place[]>();
  notes.forEach(({ at }, note) => at.forEach(({ block, from, to }) => places.set(block, [...(places.get(block) ?? []), { note, from, to }])));
  const last = new Map<number, { notes: number[]; ends: number[]; text: string }>();
  const made = rows.map((row) =>
    row.cells.map((cell) => {
      const own = places.get(row.block) ?? [];
      return cell.flatMap((span) => {
        const end = span.from + span.text.length;
        const near = own.filter((one) => one.from < end && one.to > span.from);
        const edges = [...new Set([span.from, end, ...near.flatMap((one) => [Math.max(one.from, span.from), Math.min(one.to, end)])])].sort((a, b) => a - b);
        return edges.slice(1).map((to, i) => {
          const from = edges[i]!, over = near.filter((one) => one.from <= from && one.to >= to).sort((a, b) => a.to - a.from - (b.to - b.from));
          const cut = { text: span.text.slice(from - span.from, to - span.from), notes: [...new Set(over.map((one) => one.note))], ends: [] as number[] };
          if (cut.text.trim()) for (const note of cut.notes) last.set(note, cut);
          return cut;
        });
      });
    }),
  );
  for (const [note, cut] of [...last].sort(([a], [b]) => a - b)) cut.ends.push(note);
  return made.map((cells) => cells.map(bind));
}

/** 有叶子跟着的那几截：末尾的词拿出来，后面没查过的字开头要是标点，也挪过来 */
function bind(cuts: readonly { text: string; notes: number[]; ends: number[] }[]): Cut[] {
  let moved = 0;
  return cuts.map((cut, i) => {
    const text = cut.text.slice(moved);
    moved = 0;
    if (!cut.ends.length) return { ...cut, text, tail: '', stop: '' };
    const next = cuts[i + 1], stop = (next && !next.notes.length && STOP.exec(next.text)?.[0]) || '';
    moved = stop.length;
    // 网址拆成两截就点不开了
    const at = ENDS_IN_URL.test(text) ? text.length : text.length - lastWord(text);
    return { ...cut, text: text.slice(0, at), tail: text.slice(at), stop };
  });
}
