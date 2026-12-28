// 一条收藏的原文摆成纸上的样子：一行行、一截截；原文删了、改得找不到了的那几句，拿当时的原话接在最后，照样画线。
import type { Original, OriginalPlace } from '../../../bridge';
import { cutRows, type Cut } from './cuts';
import { rowsOf, type Row } from './rows';

export interface SheetText {
  rows: readonly Row[];
  /** 每一行几格、每格几截 */
  cuts: readonly (readonly (readonly Cut[])[])[];
  /** 从第几行起是原文里找不到的那几句 */
  lost: number;
  /** 哪几行上有查过的话 */
  noted: ReadonlySet<number>;
}

const plain = (text: string, block: number): Row[] => {
  let at = 0;
  return text.split('\n').flatMap((line): Row[] => {
    const from = at + line.length - line.trimStart().length, said = line.trim();
    at += line.length + 1;
    return said ? [{ block, kind: 'text', level: 0, quoted: false, top: false, cells: [[{ from, text: said }]], shots: [] }] : [];
  });
};

export function sheetOf({ text, notes }: Pick<Original, 'text' | 'notes'>): SheetText {
  const blocks = text ?? [], lost: string[] = [];
  // 几句引着同一句原话的，只写一遍；没留下原话的，写他说的大意
  const placed = notes.map(({ at, quotes, text: said }): { at: readonly OriginalPlace[] } => {
    if (at.length) return { at };
    return {
      at: (quotes.length ? quotes : [said]).map((quote) => {
        if (!lost.includes(quote)) lost.push(quote);
        return { block: blocks.length + lost.indexOf(quote), from: 0, to: quote.length };
      }),
    };
  });
  const found = rowsOf(blocks, placed.flatMap((one) => one.at));
  const rows = [...found, ...lost.flatMap((quote, i) => plain(quote, blocks.length + i))], cuts = cutRows(rows, placed);
  const noted = new Set(cuts.flatMap((cells, i) => (cells.some((cell) => cell.some((cut) => cut.notes.length)) ? [i] : [])));
  return { rows, cuts, lost: found.length, noted };
}

/** 一处批注现在在原文里是怎么写的：去那条收藏时标出来。原文里找不到的没法标 */
export function wordsAt({ text, notes }: Pick<Original, 'text' | 'notes'>, note: number | null): string | undefined {
  const at = note === null ? undefined : notes[note]?.at[0];
  return at && text?.[at.block]?.slice(at.from, at.to);
}
