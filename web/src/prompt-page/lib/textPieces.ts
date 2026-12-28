// 一条提示词的字切成几截画出来：可替换的地方、搜到的词、作者用来加粗加重的星号。只切不改：几截接起来就是原文。
import type { Prompt } from '../../bridge';
import { hitsIn, type Stretch } from '../../prompts';

export interface Piece {
  kind: 'plain' | 'slot' | 'mark' | 'dim';
  /** 从原文第几个字起 */
  at: number;
  text: string;
  /** 可替换的地方里有搜的词 */
  hit?: boolean;
}

/** 成对的星号：`**重点**` 的两头，不是乘号、列表前面的那种 */
const STARS = /\*\*|(?<![*\w])\*(?=[^\s*])|(?<=[^\s*])\*(?![*\w])/g;
const meets = (a: Stretch, b: Stretch) => a[0] < b[1] && a[1] > b[0];

interface Asked {
  from?: number;
  to?: number;
  terms?: readonly string[];
}

export function piecesOf({ text, slots }: Pick<Prompt, 'text' | 'slots'>, { from = 0, to = text.length, terms = [] }: Asked = {}): Piece[] {
  const marks: { kind: Piece['kind']; span: Stretch; hit?: boolean }[] = [], hits = hitsIn(text, terms);
  for (const { at, length } of [...slots].sort((a, b) => a.at - b.at)) {
    const span = [at, at + length] as const;
    if (marks.length && meets(marks.at(-1)!.span, span)) continue;
    marks.push({ kind: 'slot', span, ...(hits.some((one) => meets(one, span)) && { hit: true }) });
  }
  const free = (span: Stretch, among = marks) => !among.some((one) => meets(one.span, span));
  const taken = marks.slice();
  for (const span of hits) if (free(span, taken)) marks.push({ kind: 'mark', span });
  const now = marks.slice();
  for (const star of text.matchAll(STARS)) {
    const span = [star.index, star.index + star[0].length] as const;
    if (free(span, now)) marks.push({ kind: 'dim', span });
  }
  const pieces: Piece[] = [];
  let at = from;
  const plain = (end: number) => end > at && pieces.push({ kind: 'plain', at, text: text.slice(at, end) });
  for (const { kind, span, hit } of marks.sort((a, b) => a.span[0] - b.span[0])) {
    const start = Math.max(from, span[0]), end = Math.min(to, span[1]);
    if (end <= start || start < at) continue;
    plain(start);
    pieces.push({ kind, at: start, text: text.slice(start, end), ...(hit && { hit }) });
    at = end;
  }
  plain(to);
  return pieces;
}

/** 代码、JSON 那种：用等宽字，行首的空格留着 */
export const isCode = (text: string) => /^[{[]/.test(text) && /"\s*:/.test(text.slice(0, 400));
