// 主题页的一段里有哪几块。后台一个方面存一段标准 MD，分块照全应用认 MD 的那一套（markdown）；
// 下面这几样字还是标准 MD，只是排得不一样，说明书（SettleGuides.write）教 AI 照着写：
//   几格    - **350 亿**｜参数，每次用 30 亿[^s1]          每一项都是一个加黑的短词、一道 ｜、一句说明，还能再跟一段
//   两栏    - **专家**：不常用的放硬盘[^s2]               每一项都是一个加黑的名字、一个冒号
//   表      普通的表，哪一栏画横条、怎么对齐见 tables.ts
//   有争议的一件  整段就是 **标题**（标签）[^s3]，紧跟一串「几格」（几方各说什么），再后面的段落是怎么看
import { parseBlocks, type MdBlock } from '../../markdown';
import { textWidth } from '../../tweet';
import { marked, marker, markersAfterFence } from './marker';
import { citedIn, join, pieces, runs, type Line, type Piece } from './prose';
import type { Rows } from './rows/rows';
import { readTable, type Table } from './tables';
import { LONGEST_MYTH, type Choices, type Myths } from './verdict/read';

/** 普通的一块；note 是紧跟在表后面、给表做说明的那一段 */
export interface Plain {
  kind: 'p' | 'note' | 'list' | 'steps' | 'quote' | 'code';
  /** 段首加黑的那半句，和它挂着的说法 */
  lead: Line;
  /** 代码块里这一列放的是引到的出处 */
  lines: readonly Line[];
  /** 步骤从几开始 */
  start?: number;
  /** 代码块里原样的字 */
  code?: string;
}

/** 一格：大字一句，下面一行小字，还能再跟更小的一行 */
export interface Cell {
  big: string;
  says: readonly (readonly Piece[])[];
  claims: readonly string[];
}

export interface Grid {
  kind: 'grid';
  cells: readonly Cell[];
}

/** 两栏清单：左边名字，右边说法。wrong 只有「常见误解」里有：左边那句话是哪几句有误的 */
export interface Pairs {
  kind: 'pairs';
  rows: readonly { name: string; wrong: readonly string[]; line: Line }[];
}

/** 有争议的一件：几方各说什么，怎么看 */
export interface Clash {
  kind: 'clash';
  title: string;
  tag: string;
  claims: readonly string[];
  sides: readonly Cell[];
  reads: readonly Line[];
}

export type Block = Plain | Grid | Pairs | Clash | Table | Choices | Myths | Rows;

const CELL = /^\*\*([^*]+)\*\*\s*[｜|]\s*(.+)$/;
/** 冒号写在加黑里面、外面都算；中间是名字自己挂着的记号 */
const PAIR = /^\*\*([^*]+?)(?:[：:]\*\*|\*\*((?:\[\^[^\]\s]+\])*)\s*[：:])\s*(.+)$/;
const CLASH = /^\*\*([^*]+)\*\*\s*[（(]([^（）()]+)[）)]$/;
/** 一格的大字、一栏的名字最多几个字（中文一个算一个，英文、数字算半个多一点）：再长就排不成格子，照普通的清单排 */
const LONGEST_BIG = 10;
const LONGEST_NAME = 9;

function cellOf(text: string): Cell | null {
  const match = CELL.exec(text.replace(marker(), '').trim());
  if (!match || textWidth(match[1]!) > LONGEST_BIG) return null;
  const says = match[2]!.split(/[｜|]/).map((one) => one.trim()).filter(Boolean);
  return { big: match[1]!.trim(), says: says.map(pieces), claims: [...new Set(marked(text))] };
}

type Items = Extract<MdBlock, { k: 'list' }>['items'];
/** 清单怎么排：rows 是写了结论的一页，正文一行一件事，只有一条也排成两栏；myths 是「常见误解」，左边写的是一整句话，还能挂着记号 */
export type Shape = 'rows' | 'myths' | null;

function gridOf(items: Items): Grid | null {
  const cells = items.map((item) => (item.ordered ? null : cellOf(join(item.text))));
  return cells.every((one) => one !== null) ? { kind: 'grid', cells } : null;
}

function pairsOf(items: Items, shape: Shape): Pairs | null {
  if (!shape && items.length < 2) return null;
  const myths = shape === 'myths';
  const rows = items.map((item) => {
    const [, name, marks = '', says] = (item.ordered ? null : PAIR.exec(join(item.text))) ?? [];
    if (!name || !says || textWidth(name) > (myths ? LONGEST_MYTH : LONGEST_NAME) || (marks && !myths)) return null;
    return { name: name.trim(), wrong: marked(marks), line: runs(says) };
  });
  return rows.every((one) => one !== null) ? { kind: 'pairs', rows } : null;
}

function paragraph(line: string): Plain {
  // 加黑的半句后面紧跟着记号的，记号归这半句
  const lead = /^\*\*(.+?)\*\*((?:\[\^[^\]\s]+\])+[，。；：、？！]?)?\s*/.exec(line);
  return { kind: 'p', lead: lead ? runs(lead[1]! + (lead[2] ?? '')) : [], lines: [runs(lead ? line.slice(lead[0].length) : line)] };
}

/** 带号的和不带号的挨着写，分块时算一串：在换样的地方断开 */
function stretches(items: Items): Items[] {
  const out: Items[] = [];
  for (const item of items) {
    const last = out.at(-1);
    if (last && last[0]!.ordered === item.ordered) last.push(item);
    else out.push([item]);
  }
  return out;
}

/** 一串清单：带号的画成步骤，不带号的画成清单，挨着换了样就分开。写了结论的一页，步骤后面紧跟着的几行一件事，照样排成两栏 */
function lists(items: Items, shape: Shape): Block[] {
  const shaped = gridOf(items) ?? pairsOf(items, shape);
  if (shaped) return [shaped];
  const parts = shape === 'rows' ? stretches(items) : [];
  if (parts.length > 1) return parts.flatMap((part) => lists(part, shape));
  const out: (Plain & { lines: Line[] })[] = [];
  for (const item of items) {
    const kind = item.ordered ? 'steps' : 'list';
    if (out.at(-1)?.kind !== kind) out.push({ kind, lead: [], lines: [], ...(item.ordered && { start: item.num }) });
    out.at(-1)!.lines.push(runs(join(item.text)));
  }
  return out;
}

function shown(one: MdBlock, shape: Shape): Block[] {
  if (one.k === 'p') return [paragraph(join(one.lines))];
  if (one.k === 'h') return [{ kind: 'p', lead: runs(one.text), lines: [[]] }];
  if (one.k === 'quote') return [{ kind: 'quote', lead: [], lines: one.lines.map(runs) }];
  if (one.k === 'list') return lists(one.items, shape);
  if (one.k === 'table') return [readTable(one)];
  if (one.k === 'hr') return [];
  const marks = one.text.match(marker()) ?? [];
  return [{ kind: 'code', lead: [], code: one.text.replace(marker(), ''), lines: marks.length ? [runs(marks.join(''))] : [] }];
}

/** 这一段是不是一件争议的开头；后面得紧跟着几方 */
function clashAt(all: readonly MdBlock[], i: number): Clash | null {
  const [head, next] = [all[i], all[i + 1]];
  if (head?.k !== 'p' || next?.k !== 'list') return null;
  const line = join(head.lines), title = CLASH.exec(line.replace(marker(), '').trim()), sides = gridOf(next.items);
  if (!title || !sides) return null;
  return { kind: 'clash', title: title[1]!.trim(), tag: title[2]!.trim(), claims: [...new Set(marked(line))], sides: sides.cells, reads: [] };
}

/** 一段里只有记号、没有字：说的是它前面那一整块（代码、表） */
const onlyMarks = (one: MdBlock) => one.k === 'p' && join(one.lines).replace(marker(), '').trim() === '';

/** 代码块、表后面单独的一串记号归它；收下了返回换好的那一块 */
function withMarks(last: Block | undefined, one: MdBlock): Block | null {
  if (one.k !== 'p' || !onlyMarks(one)) return null;
  const marks = join(one.lines);
  if (last?.kind === 'code') return { ...last, lines: [...last.lines, runs(marks)] };
  if (last?.kind === 'table') return { ...last, claims: [...new Set([...last.claims, ...marked(marks)])] };
  return null;
}

/** 冒号收尾的最后一句：引出下面那一块的 */
const LEADS_ON = /(?:^|(?<=[。！？]))[^。！？]*[：:]\s*$/;

/** 紧跟在表后面、一处出处都没有、也没有加黑开头的一段，是给表做的说明；最后一句引出下面的，那一句照正文排 */
function noteOf(last: Block | undefined, one: MdBlock): Block[] | null {
  if (last?.kind !== 'table' || one.k !== 'p') return null;
  const text = join(one.lines), whole = paragraph(text), next = LEADS_ON.exec(text)?.[0] ?? '', said = text.slice(0, text.length - next.length);
  if (whole.lead.length || cited(whole).length) return null;
  return [...(said ? [{ ...paragraph(said), kind: 'note' as const }] : []), ...(next ? [paragraph(next)] : [])];
}

/** 收尾的三个反引号后面紧跟着记号的，挪到下一行，不然认不出代码块到哪完 */
export function readBlocks(text: string, shape: Shape = null): Block[] {
  const all = parseBlocks(text.replace(/\r\n?/g, '\n').replace(markersAfterFence(), '$1\n$2\n').split('\n'));
  const out: Block[] = [];
  for (let i = 0; i < all.length; i++) {
    const clash = clashAt(all, i);
    if (!clash) {
      const last = out.at(-1), marks = withMarks(last, all[i]!);
      if (marks) out.splice(-1, 1, marks);
      else out.push(...(noteOf(last, all[i]!) ?? shown(all[i]!, shape)));
      continue;
    }
    // 几方后面的段落都是怎么看，到下一件、下一块别的为止
    const reads: Line[] = [];
    for (i += 2; all[i]?.k === 'p' && !clashAt(all, i); i++) reads.push(runs(join((all[i] as { lines: string[] }).lines)));
    i--;
    out.push({ ...clash, reads });
  }
  return out;
}

/** 一块里引到的说法，按出现的先后，不重复 */
export function cited(block: Block): string[] {
  if (block.kind === 'rows') return block.rows.map((one) => one.claim);
  if (block.kind === 'grid') return [...new Set(block.cells.flatMap((one) => one.claims))];
  if (block.kind === 'choices') return [...new Set(block.rows.flatMap((one) => one.claims))];
  if (block.kind === 'pairs' || block.kind === 'myths') return [...new Set(block.rows.flatMap((one) => [...one.wrong, ...citedIn([one.line])]))];
  if (block.kind === 'table') return [...new Set([...block.claims, ...block.rows.flatMap((one) => one.claims)])];
  if (block.kind === 'clash') return [...new Set([...block.claims, ...block.sides.flatMap((one) => one.claims), ...citedIn(block.reads)])];
  return citedIn([block.lead, ...block.lines]);
}

/** 整块只有加黑的一句、没挂出处：讲的是它下面那一整段 */
export const isBrief = (block: Block | undefined): boolean =>
  block?.kind === 'p' && block.lead.length > 0 && !cited(block).length
  && !block.lines.some((line) => line.some((run) => [...run.body, ...run.tail].some((one) => one.text.trim())));
