// 主题页的一段正文怎么读：标准 MD 的几样写法，和 [^s…] 这种出处记号。记号归它前面那一句话管；
// 记号写在标点前面还是后面，画出来都排在标点后面，记号不落到下一行开头。
import { BARE_URL, parseBlocks, type MdBlock } from '../../markdown';

export interface Piece {
  style: 'text' | 'bold' | 'code' | 'link';
  text: string;
  /** 链接指到哪 */
  url?: string;
}

export interface Say {
  /** 这一句挂着哪几条说法 */
  claims: readonly string[];
  /** 除了最后一个字的那些 */
  body: readonly Piece[];
  /** 最后一个字和后面的标点：和记号绑在一起，不拆行 */
  tail: readonly Piece[];
}

export type Run = Say | { claims: null; body: readonly Piece[]; tail: readonly Piece[] };

export interface Block {
  kind: 'p' | 'list' | 'steps' | 'quote' | 'code';
  /** 段首加黑的那半句 */
  lead: string;
  /** 代码块里这一列放的是引到的出处 */
  lines: readonly (readonly Run[])[];
  /** 步骤从几开始 */
  start?: number;
  /** 代码块里原样的字 */
  code?: string;
}

// 加黑、等宽、MD 链接，和直接写在句子里的网址
const INLINE = new RegExp(`\\*\\*(.+?)\\*\\*|\`([^\`]+)\`|\\[([^\\]^]+)\\]\\((https?:[^)\\s]+)\\)|(${BARE_URL.source})`, 'g');
const MARKS = /\[\^(s\d+)\]((?:\[\^s\d+\])*)([，。；：、？！）」』”.,;:?!)]*)/g;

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

/** 从末尾摘下一个字，和后面的标点放一起 */
function split(body: Piece[], punctuation: string): { body: Piece[]; tail: Piece[] } {
  const last = body.at(-1);
  const tail: Piece[] = [];
  if (last?.style === 'text') {
    const chars = [...last.text];
    tail.push({ style: 'text', text: chars.pop()! });
    body = chars.length ? [...body.slice(0, -1), { style: 'text', text: chars.join('') }] : body.slice(0, -1);
  } else if (last && last.style !== 'link') {
    // 长网址不能整条绑着不换行，只绑后面的标点
    tail.push(last);
    body = body.slice(0, -1);
  }
  if (punctuation) tail.push({ style: 'text', text: punctuation });
  return { body, tail };
}

function runs(line: string): Run[] {
  const out: Run[] = [];
  let at = 0;
  for (const hit of line.matchAll(MARKS)) {
    const claims = [hit[1]!, ...[...hit[2]!.matchAll(/\[\^(s\d+)\]/g)].map((one) => one[1]!)];
    out.push({ claims, ...split(pieces(line.slice(at, hit.index)), hit[3]!) });
    at = hit.index + hit[0].length;
  }
  if (at < line.length) out.push({ claims: null, body: pieces(line.slice(at)), tail: [] });
  return out;
}

const MARKER = /\[\^s\d+\]/g;
/** 收尾的三个反引号后面紧跟着记号：挪到下一行，不然认不出代码块到哪完 */
const AFTER_FENCE = /^([ \t]*`{3,})[ \t]*((?:\[\^s\d+\])+)/gm;

/** 换行接起来：中文直接接；两边是英文、数字（左边也算英文标点）的补一个空格，不然两个词粘在一起 */
const join = (lines: readonly string[]) =>
  lines.reduce((all, line) => (/[A-Za-z0-9.,;:!?]$/.test(all) && /^[A-Za-z0-9]/.test(line) ? `${all} ${line}` : all + line), '');

function paragraph(line: string): Block {
  const lead = /^\*\*(.+?)\*\*\s*/.exec(line);
  return { kind: 'p', lead: lead?.[1] ?? '', lines: [runs(lead ? line.slice(lead[0].length) : line)] };
}

/** 一串清单：带号的画成步骤，不带号的画成清单，挨着换了样就分开 */
function lists(items: readonly { ordered: boolean; num: number; text: readonly string[] }[]): Block[] {
  const out: (Block & { lines: (readonly Run[])[] })[] = [];
  for (const item of items) {
    const kind = item.ordered ? 'steps' : 'list';
    if (out.at(-1)?.kind !== kind) out.push({ kind, lead: '', lines: [], ...(item.ordered && { start: item.num }) });
    out.at(-1)!.lines.push(runs(join(item.text)));
  }
  return out;
}

function shown(one: MdBlock): Block[] {
  if (one.k === 'p') return [paragraph(join(one.lines))];
  if (one.k === 'h') return [{ kind: 'p', lead: one.text, lines: [[]] }];
  if (one.k === 'quote') return [{ kind: 'quote', lead: '', lines: one.lines.map(runs) }];
  if (one.k === 'list') return lists(one.items);
  if (one.k === 'table') return [{ kind: 'list', lead: '', lines: [one.head, ...one.rows].map((cells) => runs(cells.join(' | '))) }];
  if (one.k === 'hr') return [];
  const marks = one.text.match(MARKER) ?? [];
  return [{ kind: 'code', lead: '', code: one.text.replace(MARKER, ''), lines: marks.length ? [runs(marks.join(''))] : [] }];
}

/** 后台一个方面存一段字，里头可以有几块：分块照全应用认 MD 的那一套（markdown），出处记号在这里认 */
export function readBlocks(text: string): Block[] {
  return parseBlocks(text.replace(/\r\n?/g, '\n').replace(AFTER_FENCE, '$1\n$2\n').split('\n')).flatMap(shown);
}

/** 一段里引到的说法，按出现的先后，不重复 */
export function cited(block: Block): string[] {
  return [...new Set(block.lines.flatMap((line) => line.flatMap((run) => run.claims ?? [])))];
}
