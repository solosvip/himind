// 原文一段段的字分成页上的一行行：标题、列表、引用、表、代码各认出来，行首的记号、行末附的网址不画。
// 每一截字都记着它是那一段里的第几个字，查过的话照这个落在页上。
import type { KnowledgeMedia, OriginalPlace } from '../../../bridge';

/** 一截看得见的字，from 是它在那一段里的第几个字 */
export interface Span {
  from: number;
  text: string;
}

export type Shot = Pick<KnowledgeMedia, 'kind' | 'n'>;

export interface Row {
  /** 第几段 */
  block: number;
  kind: 'head' | 'text' | 'item' | 'cells' | 'code' | 'rule';
  /** 标题是几级，列表、接在列表下面的字缩进几层 */
  level: number;
  /** 在引用里 */
  quoted: boolean;
  /** 表头 */
  top: boolean;
  /** 平常只有一格；表里一格一格。一格里夹着图的，前后各一截 */
  cells: readonly (readonly Span[])[];
  shots: readonly Shot[];
}

const FENCE = /^[ >]*```/;
const QUOTE = /^(?:\s*>\s?)+/;
const HEAD = /^\s{0,3}(#{1,6})\s+/;
const RULE = /^\s*(?:([-*_])\s*)(?:\1\s*){2,}$/;
const ITEM = /^(\s*)[-*+]\s+/;
const BAR = /^\s*:?-+:?\s*$/;
/** 后台把一行里的网址都挪到行末，附在这一对括号里 */
const LINKS = /\s*〔链接：.*〕$/;
const SHOT = /〔(图|视频) (\d+)〕/g;

/** 一段里从第 at 个字起的一行。from、to 之间是要画的那一截，图拿出来单放 */
function spansOf(line: string, at: number, from: number, to: number): { spans: Span[]; shots: Shot[] } {
  const spans: Span[] = [], shots: Shot[] = [];
  const add = (a: number, b: number) => {
    const raw = line.slice(a, b), text = raw.trim();
    if (text) spans.push({ from: at + a + raw.indexOf(text), text });
  };
  let done = from;
  for (const hit of line.slice(from, to).matchAll(SHOT)) {
    add(done, from + hit.index);
    shots.push({ kind: hit[1] === '图' ? 'image' : 'video', n: Number(hit[2]) });
    done = from + hit.index + hit[0].length;
  }
  add(done, to);
  return { spans, shots };
}

/** listed：前面正列着一条一条的，缩进着写的接着算那一条的话；隔了一段也算 */
function readBlock(text: string, block: number, places: readonly OriginalPlace[], listed: boolean): { rows: Row[]; listed: boolean } {
  const rows: Row[] = [];
  let code = false, at = 0;
  for (const line of text.split(/[\n\u2028]/)) {
    const start = at;
    at += line.length + 1;
    const base = { block, level: 0, quoted: false, top: false, shots: [] };
    if (FENCE.test(line)) {
      // 一行里开了又关的照样是代码；只开、只关的那一行不画
      const open = line.match(FENCE)![0].length, close = line.lastIndexOf('```');
      if (line.split('```').length % 2 === 0) code = !code;
      else rows.push({ ...base, kind: 'code', cells: [spansOf(line, start, open, close).spans] });
      continue;
    }
    if (code) {
      rows.push({ ...base, kind: 'code', cells: [line.trim() ? [{ from: start, text: line }] : []] });
      continue;
    }
    // 他引的那句就在网址里的，网址留着
    const links = line.search(LINKS), bare = links < 0 ? line.length : links;
    const kept = places.some((one) => one.block === block && one.from < start + line.length && one.to > start + bare);
    const end = kept ? line.length : bare;
    const quote = line.match(QUOTE)?.[0].length ?? 0, quoted = quote > 0, body = line.slice(quote, end);
    const row = (kind: Row['kind'], skip: number, level: number) => {
      const { spans, shots } = spansOf(line, start, quote + skip, end);
      if (spans.length || shots.length) rows.push({ ...base, kind, level, quoted, cells: [spans], shots });
    };
    if (RULE.test(body)) {
      rows.push({ ...base, kind: 'rule', quoted, cells: [] });
      continue;
    }
    if (body.trimStart().startsWith('|')) {
      const cells = cellsOf(line, start, quote, end);
      if (!cells.bar) rows.push({ ...base, kind: 'cells', quoted, cells: cells.spans });
      else if (rows.at(-1)?.kind === 'cells') rows[rows.length - 1] = { ...rows.at(-1)!, top: true };
      continue;
    }
    const head = body.match(HEAD), item = body.match(ITEM);
    if (head) row('head', head[0].length, head[1]!.length);
    else if (item) row('item', item[0].length, Math.floor(item[1]!.length / 2));
    else {
      const lead = body.match(/^[ \t]*/)![0].length;
      row('text', 0, listed && lead >= 2 ? Math.max(1, Math.floor(lead / 2)) : 0);
      listed &&= lead >= 2;
    }
    listed ||= Boolean(item);
  }
  return { rows, listed };
}

/** 表里的一行一格一格切开；bar 是表头底下那一行横杠 */
function cellsOf(line: string, at: number, from: number, to: number): { spans: Span[][]; bar: boolean } {
  const cuts = [...line.slice(from, to).matchAll(/\|/g)].map((hit) => from + hit.index);
  const last = line.slice(cuts.at(-1)! + 1, to).trim() ? [to] : [];
  const edges = [...cuts, ...last], parts = edges.slice(1).map((end, i) => [edges[i]! + 1, end] as const);
  return { spans: parts.map(([a, b]) => spansOf(line, at, a, b).spans), bar: parts.length > 0 && parts.every(([a, b]) => BAR.test(line.slice(a, b))) };
}

/** places 是查过的话落在哪 */
export function rowsOf(blocks: readonly string[], places: readonly OriginalPlace[]): Row[] {
  let listed = false;
  return blocks.flatMap((text, i) => {
    const read = readBlock(text, i, places, listed);
    listed = read.listed;
    return read.rows;
  });
}

/** 一行几个字，空白不算 */
export const sizeOf = (row: Row): number => row.cells.flat().reduce((sum, one) => sum + one.text.replace(/\s/g, '').length, 0);
