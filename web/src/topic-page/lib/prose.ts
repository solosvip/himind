// 主题页的一行字怎么读：加黑、等宽、网址，和 [^s…] 这种出处记号。记号归它前面那一句话管；
// 记号写在标点前面还是后面，画出来都排在标点后面，记号不落到下一行开头。一段里分几块在 blocks.ts。
import { BARE_URL } from '../../markdown';
import { wordChunks } from '../../shared';
import { marked, markersWithPunctuation } from './marker';

export interface Piece {
  style: 'text' | 'bold' | 'code' | 'link';
  text: string;
  /** 链接指到哪 */
  url?: string;
}

export interface Say {
  /** 这一句挂着哪几条说法 */
  claims: readonly string[];
  /** 除了最后一个词的那些 */
  body: readonly Piece[];
  /** 最后一个词和后面的标点：和记号绑在一起，不拆行 */
  tail: readonly Piece[];
}

export type Run = Say | { claims: null; body: readonly Piece[]; tail: readonly Piece[] };

/** 一行：一句一句 */
export type Line = readonly Run[];

// 加黑、等宽、MD 链接，和直接写在句子里的网址
const INLINE = new RegExp(`\\*\\*(.+?)\\*\\*|\`([^\`]+)\`|\\[([^\\]^]+)\\]\\((https?:[^)\\s]+)\\)|(${BARE_URL.source})`, 'g');

export function pieces(text: string): Piece[] {
  const out: Piece[] = [];
  let at = 0;
  const plain = (to: number) => {
    if (to > at) out.push({ style: 'text', text: text.slice(at, to) });
  };
  for (const hit of text.matchAll(INLINE)) {
    plain(hit.index);
    if (hit[5] !== undefined) out.push({ style: 'link', text: hit[5], url: hit[5] });
    else if (hit[1] !== undefined) out.push({ style: 'bold', text: hit[1] });
    else if (hit[2] !== undefined) out.push({ style: 'code', text: hit[2] });
    else out.push({ style: 'link', text: hit[3]!, url: hit[4]! });
    at = hit.index + hit[0].length;
  }
  plain(text.length);
  return out;
}

/** 看末尾这么多字就够切出最后一个词 */
const NEAR = 24;
/** 比这长的词（多半是英文）不整个绑着：一行里剩得少时会空出一大截 */
const LONG_WORD = 10;

/** 末尾那个词几个字：连着标点和记号一起不折行，叶子不落单，词也不从中间断开 */
function lastWord(text: string): number {
  const word = wordChunks(text.slice(-NEAR)).at(-1) ?? '';
  return word.length <= LONG_WORD ? word.length : 1;
}

/** 从末尾摘下一个词，和后面的标点放一起 */
function split(body: Piece[], punctuation: string): { body: Piece[]; tail: Piece[] } {
  const last = body.at(-1);
  const tail: Piece[] = [];
  if (last?.style === 'text') {
    const cut = last.text.length - lastWord(last.text);
    tail.push({ style: 'text', text: last.text.slice(cut) });
    body = cut > 0 ? [...body.slice(0, -1), { style: 'text', text: last.text.slice(0, cut) }] : body.slice(0, -1);
  } else if (last && last.style !== 'link') {
    // 长网址不能整条绑着不换行，只绑后面的标点
    tail.push(last);
    body = body.slice(0, -1);
  }
  if (punctuation) tail.push({ style: 'text', text: punctuation });
  return { body, tail };
}

export function runs(line: string): Run[] {
  const out: Run[] = [];
  let at = 0;
  for (const hit of line.matchAll(markersWithPunctuation())) {
    out.push({ claims: marked(hit[1]!), ...split(pieces(line.slice(at, hit.index)), hit[2]!) });
    at = hit.index + hit[0].length;
  }
  if (at < line.length) out.push({ claims: null, body: pieces(line.slice(at)), tail: [] });
  return out;
}

/** 几行里引到的说法，照出现的先后，不重复 */
export const citedIn = (lines: readonly Line[]): string[] => [...new Set(lines.flatMap((line) => line.flatMap((run) => run.claims ?? [])))];

/** 换行接起来：中文直接接；两边是英文、数字（左边也算英文标点）的补一个空格，不然两个词粘在一起 */
export const join = (lines: readonly string[]) =>
  lines.reduce((all, line) => (/[A-Za-z0-9.,;:!?]$/.test(all) && /^[A-Za-z0-9]/.test(line) ? `${all} ${line}` : all + line), '');
