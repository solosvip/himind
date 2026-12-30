// 助手答的一段话怎么排（纯函数）：一段段的话、一行一个的几点；里面指着哪一条的记号 [[编号|原话]] 换成小数字，
// 指着的几样照头一回出现的先后另列在下面，点小数字、点那一样都是去看它。后来删了的（refs 里没有）那个记号不露。
// 规矩里叫它别写标题、粗体，写了的也认，不把星号、井号露给用户看。
import type { AssistantLine, AssistantRef } from '../../bridge';

export type Bit =
  | { kind: 'text'; text: string; strong?: boolean }
  /** n 是第几样（从 1 数），quote 是照抄的那句原话 */
  | { kind: 'cite'; n: number; quote: string | undefined };

export type Part = { kind: 'say'; bits: Bit[] } | { kind: 'points'; ordered: boolean; points: Bit[][] };

/** 指着的一样；quote 是头一回指着它时抄的那句 */
export interface Cited {
  ref: AssistantRef;
  quote: string | undefined;
}

export interface Answer {
  parts: Part[];
  cited: Cited[];
  /** 小数字露不露：从头到尾只指着一处的，下面那一样就够了 */
  numbered: boolean;
}

const MARK = String.raw`\[\[([^[\]|\n]+)(?:\|((?:(?!\]\])[^\n])+))?\]\]`;
const CITE = new RegExp(MARK, 'g');
const POINT = /^\s*(?:([-•*])\s+|\d+(?:[.)]\s+|、))/;
const STRONG = /\*\*([^*\n]+)\*\*/g;
/** 冒号后面直接跟着的一个或几个记号 */
const AFTER_COLON = new RegExp(`([:：][ \\t]*)((?:${MARK}[ \\t]*[、，,和]?[ \\t]*)+)`, 'g');
/** 记号前后都收了句的 */
const TWICE = new RegExp(`([。！？!?][」』”"]?(?:[ \\t]*${MARK})+)[ \\t]*[。；;]`, 'g');
const inner = (words: string) => words.replace(/[「」]/g, (one) => (one === '「' ? '『' : '』'));

/** 去掉记号也读得通：记号里的字用户看不到，模型常当他看得到，写成「他说：[[x/1|别天天浇水]]。」。冒号后面的露出那句原话，没抄原话的露名字 */
function readable({ answer, refs }: Pick<AssistantLine, 'answer' | 'refs'>): string {
  const names = new Map(refs.map((one) => [one.key, one.title]));
  const spoken = (mark: string, key: string, quote: string | undefined) => {
    const words = quote ?? names.get(key.trim());
    return words ? `「${inner(words)}」${mark}` : mark;
  };
  return answer.replace(AFTER_COLON, (_, colon: string, marks: string) => colon + marks.replace(CITE, spoken)).replace(TWICE, '$1');
}

export function readAnswer({ answer, refs }: Pick<AssistantLine, 'answer' | 'refs'>): Answer {
  const known = new Map(refs.map((one) => [one.key, one])), cited: Cited[] = [], spots = new Set<string>();
  const cite = (key: string, quote: string | undefined): Bit | null => {
    const ref = known.get(key.trim());
    if (!ref) return null;
    spots.add(`${ref.key}|${quote ?? ''}`);
    let at = cited.findIndex((one) => one.ref.key === ref.key);
    if (at < 0) at = cited.push({ ref, quote }) - 1;
    else cited[at]!.quote ??= quote;
    return { kind: 'cite', n: at + 1, quote };
  };

  const bitsOf = (line: string) => {
    const bits: Bit[] = [];
    let from = 0;
    for (const found of line.matchAll(CITE)) {
      bits.push(...wordsOf(line.slice(from, found.index)));
      const one = cite(found[1]!, found[2]);
      if (one) bits.push(one);
      from = found.index + found[0].length;
    }
    return [...bits, ...wordsOf(line.slice(from))];
  };

  const parts: Part[] = [];
  let open = false;
  for (const line of readable({ answer, refs }).split('\n')) {
    if (!line.trim()) {
      open = false;
      continue;
    }
    const point = POINT.exec(line), last = parts.at(-1);
    if (!point) parts.push({ kind: 'say', bits: bitsOf(line.trim().replace(/^#{1,6}\s+/, '')) });
    else {
      const ordered = !point[1], bits = bitsOf(line.slice(point[0].length).trim());
      if (open && last?.kind === 'points' && last.ordered === ordered) last.points.push(bits);
      else parts.push({ kind: 'points', ordered, points: [bits] });
    }
    open = true;
  }
  return { parts, cited, numbered: spots.size > 1 };
}

function wordsOf(text: string): Bit[] {
  const bits: Bit[] = [];
  let from = 0;
  for (const found of text.matchAll(STRONG)) {
    if (found.index > from) bits.push({ kind: 'text', text: text.slice(from, found.index) });
    bits.push({ kind: 'text', text: found[1]!, strong: true });
    from = found.index + found[0].length;
  }
  if (from < text.length) bits.push({ kind: 'text', text: text.slice(from) });
  return bits;
}

/** 一行写得下的样子：框收着时写它 */
export const plainAnswer = (line: Pick<AssistantLine, 'answer' | 'refs'>) =>
  readable(line).replace(CITE, '').replace(STRONG, '$1').split('\n')
    .map((one) => one.replace(POINT, '').replace(/^#{1,6}\s+/, '').trim()).filter(Boolean).join(' ');

/** 正在答的那一句在做哪一步 */
export function doingText({ doing }: Pick<AssistantLine, 'doing'>): string {
  switch (doing?.kind) {
    case 'think': return '正在思考';
    case 'search': return doing.what ? `正在查找「${doing.what}」` : '正在查找';
    case 'read': return doing.what ? `正在阅读「${doing.what}」` : '正在阅读原文';
    case 'tree': return '正在查看知识树';
    default: return '正在回答';
  }
}

/** 答完了、停下了、没答成，框收着时那一行写什么 */
export function endText(line: Pick<AssistantLine, 'state' | 'answer' | 'problem' | 'refs'>): string {
  if (line.state === 'failed') return line.problem ?? '未能回答';
  return line.state === 'stopped' ? '已停止' : plainAnswer(line);
}
