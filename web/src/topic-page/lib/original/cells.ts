// 原文里的表：一格里的字折不折行，几栏怎么分一行的宽。
import { textWidth } from '../../../tweet';
import type { Row, Span } from './rows';

/** 一格写到这么宽（几个字）还不折行 */
const WHOLE = 7;
/** 一个词、一串文件名，不到这么宽的不从中间断开 */
const WORD = 10;
/** 能折行的地方：空格、连字符后面，一个汉字后面 */
const BREAKS = /[\s-]+|(?<=\p{Script=Han})/u;

const textOf = (cell: readonly Span[] = []) => cell.map((one) => one.text).join('');

/** 短的整格不折行；长的折行（words：词不断开；any：里面有特别长的一串，那一串也断开，不把表撑宽） */
export function foldOf(cell: readonly Span[]): 'words' | 'any' | undefined {
  const text = textOf(cell);
  if (textWidth(text) <= WHOLE) return undefined;
  return text.split(BREAKS).some((word) => textWidth(word) > WORD) ? 'any' : 'words';
}

/** 每一栏分几份：照这一栏最长那格的字数开方，字多的宽一点，短的不会被挤没 */
export function sharesOf(rows: readonly Row[]): number[] {
  const cols = Math.max(...rows.map((row) => row.cells.length));
  return Array.from({ length: cols }, (_, col) => Math.sqrt(Math.max(1, ...rows.map((row) => textWidth(textOf(row.cells[col]))))));
}
