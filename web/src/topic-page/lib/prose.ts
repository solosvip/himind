// 主题页的一段正文怎么读：标准 MD 的几样写法，和 [^s…] 这种出处记号。记号归它前面那一句话管；
// 记号写在标点前面还是后面，画出来都排在标点后面，记号不落到下一行开头。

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
  kind: 'p' | 'list' | 'quote';
  /** 段首加黑的那半句 */
  lead: string;
  lines: readonly (readonly Run[])[];
}

const INLINE = /\*\*(.+?)\*\*|`([^`]+)`|\[([^\]^]+)\]\((https?:[^)\s]+)\)/g;
const MARKS = /\[\^(s\d+)\]((?:\[\^s\d+\])*)([，。；：、？！）」』”.,;:?!)]*)/g;

export function pieces(text: string): Piece[] {
  const out: Piece[] = [];
  let at = 0;
  const plain = (to: number) => {
    if (to > at) out.push({ style: 'text', text: text.slice(at, to) });
  };
  for (const hit of text.matchAll(INLINE)) {
    plain(hit.index);
    if (hit[1] !== undefined) out.push({ style: 'bold', text: hit[1] });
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
  } else if (last) {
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

export function readBlock(text: string): Block {
  const rows = text.trim().split('\n');
  if (rows[0]!.startsWith('>')) return { kind: 'quote', lead: '', lines: rows.map((row) => runs(row.replace(/^>\s?/, ''))) };
  if (/^[-*] /.test(rows[0]!)) return { kind: 'list', lead: '', lines: rows.map((row) => runs(row.replace(/^[-*] /, ''))) };
  let line = rows.join('');
  const lead = /^\*\*(.+?)\*\*\s*/.exec(line);
  if (lead) line = line.slice(lead[0].length);
  return { kind: 'p', lead: lead?.[1] ?? '', lines: [runs(line)] };
}

/** 一段里引到的说法，按出现的先后，不重复 */
export function cited(block: Block): string[] {
  return [...new Set(block.lines.flatMap((line) => line.flatMap((run) => run.claims ?? [])))];
}
