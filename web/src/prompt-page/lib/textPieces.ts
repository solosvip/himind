// 一条提示词的字切成几截画出来：可替换的地方、搜到的词、作者用来加粗加重的星号、每段开头写着的时间，和不许折行的参数。只切不改：几截接起来就是原文。
import type { Prompt, PromptSegment } from '../../bridge';
import { hitsIn, type Stretch } from '../../prompts';

export interface Piece {
  kind: 'plain' | 'slot' | 'mark' | 'dim' | 'clock' | 'tight';
  /** 从原文第几个字起 */
  at: number;
  text: string;
  /** 可替换的地方里有搜的词 */
  hit?: boolean;
}

/** 成对的星号：`**重点**` 的两头，不是乘号、列表前面的那种 */
const STARS = /\*\*|(?<![*\w])\*(?=[^\s*])|(?<=[^\s*])\*(?![*\w])/g;
/** 画图参数连它的值：`--ar 16:9`、`--style raw`。照平常的规矩会从「--」后面折断。长的不管，窄的地方放不下 */
const PARAMETER = /(?<![\w-])--[a-z]{1,10}(?: [\w.:][\w.:/-]{0,7}(?![\w.:/-]))?(?![a-z])/gi;
const meets = (a: Stretch, b: Stretch) => a[0] < b[1] && a[1] > b[0];

/** 「0–3s」「SHOT 1 (0–5 seconds)」「第1镜 0:03–0:08」：一段开头写着时间的那几个字，前面加粗的星号不算 */
const CLOCK = /^(\*{0,2})[^\n]{0,24}?\d[\d:.]*\s*(?:seconds?|secs?|s|秒)?\s*(?:[–—~～\-至到]|to)\s*\d[\d:.]*(?:\s*(?:seconds?|secs?|s|秒)(?![a-z]))?[)）\]】]?/i;

/** 这一段的时间写在字里的哪一截；认不出来的是 null */
export function clockIn(text: string, { at, length }: PromptSegment): Stretch | null {
  const found = CLOCK.exec(text.slice(at, at + length));
  return found && [at + found[1]!.length, at + found[0].length];
}

interface Asked {
  from?: number;
  to?: number;
  terms?: readonly string[];
  /** 单独切出来的时间 */
  clock?: Stretch | null;
}

export function piecesOf({ text, slots }: Pick<Prompt, 'text' | 'slots'>, { from = 0, to = text.length, terms = [], clock }: Asked = {}): Piece[] {
  const marks: { kind: Piece['kind']; span: Stretch; hit?: boolean }[] = [], hits = hitsIn(text, terms);
  for (const { at, length } of [...slots].sort((a, b) => a.at - b.at)) {
    const span = [at, at + length] as const;
    if (marks.length && meets(marks.at(-1)!.span, span)) continue;
    marks.push({ kind: 'slot', span, ...(hits.some((one) => meets(one, span)) && { hit: true }) });
  }
  const free = (span: Stretch, among = marks) => !among.some((one) => meets(one.span, span));
  if (clock && free(clock)) marks.push({ kind: 'clock', span: clock });
  const taken = marks.slice();
  for (const span of hits) if (free(span, taken)) marks.push({ kind: 'mark', span });
  const now = marks.slice();
  for (const star of text.matchAll(STARS)) {
    const span = [star.index, star.index + star[0].length] as const;
    if (free(span, now)) marks.push({ kind: 'dim', span });
  }
  for (const one of text.matchAll(PARAMETER)) {
    const span = [one.index, one.index + one[0].length] as const;
    if (free(span, now)) marks.push({ kind: 'tight', span });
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

/** 照时间段切成几块，从头接到尾；beat 是第几段，段和段之间、开头末尾没写时间的是 null */
export function blocksOf({ text, segments }: Pick<Prompt, 'text' | 'segments'>): { from: number; to: number; beat: number | null }[] {
  const blocks: { from: number; to: number; beat: number | null }[] = [];
  let end = 0;
  const upTo = (to: number, beat: number | null) => {
    if (to > end) blocks.push({ from: end, to, beat });
    end = Math.max(end, to);
  };
  for (const [beat, { at, length }] of segments.entries()) {
    if (at < end) continue;
    upTo(at, null);
    upTo(at + length, beat);
  }
  upTo(text.length, null);
  return blocks;
}

/** 代码、JSON 那种：用等宽字，行首的空格留着 */
export const isCode = (text: string) => /^[{[]/.test(text) && /"\s*:/.test(text.slice(0, 400));
