// 改一段时，框里一行一格：一段标准 MD 拆成一行一行、一格一格（星号、减号、竖线、步骤的号都不露出来），存的时候拼回去。
// 没动过的行照原样写回，动过的照说明书教 AI 的那几种写法写（blocks.ts 开头那几样），排出来还是原来那种样子。
// 收下的是换过记号的字（edits.ts）：出处写成〔1〕，跟着它前面的字走。一格里怎么改在 edit.ts。
import { isTable, tableCells } from '../../../markdown';
import { textWidth } from '../../../tweet';

/** 哪种块：一段话、引用、清单、步骤、表头、表里的一行、代码 */
export type Look = 'text' | 'quote' | 'list' | 'steps' | 'head' | 'table' | 'code';
/** 一行分几格：一整句；标题；加黑的半句，后面跟着话；名字和说明；大字和下面几行小字；表的一行 */
export type Form = 'plain' | 'title' | 'lead' | 'pair' | 'cells' | 'row';

export interface Row {
  /** 画在页上认它用的，不存 */
  id: number;
  look: Look;
  form: Form;
  cells: readonly string[];
  /** 原来怎么写的；改过、新添的是 null */
  raw: string | null;
  /** 前面空几行 */
  above: number;
  /** 这一行开头不给人看的几个字：缩进、「- 」、「## 」、代码块的头一行 */
  pre: string;
  /** 收在末尾不给人看的：代码块的末一行、表头下面那行横线 */
  post?: string;
  /** 步骤：原来写的是几、号后面那个点；接着上一步数的 follows 是真，删了中间一步、插了一步，后面的号跟着变 */
  num?: number;
  dot?: string;
  follows?: boolean;
  /** 加黑的半句和后面的话中间原来空了什么 */
  sep?: string;
  /** 表里整格加黑的几格；表头里「（横条，满 64 GB）」这一截画的时候才用，不给人看 */
  bold?: readonly boolean[];
  tails?: readonly string[];
  /** 这一串（一张表、一份清单）每一栏最长的那格几个字宽：照它定栏宽，打着字时不变 */
  wide?: readonly number[];
}

let last = 0;
export const newId = () => ++last;

const FENCE = /^ {0,3}(`{3,}|~{3,})(.*)$/;
const HEAD = /^( {0,3}#{1,6}[ \t]+)(.*?)[ \t]*$/;
const QUOTE = /^ {0,3}> ?/;
const ITEM = /^([ \t]*)(?:([-*+][ \t]+)|(\d{1,9})([.)][ \t]+))(.*)$/;
const REFS = '(?:〔\\d+〕)*';
const CELLS = new RegExp(`^\\*\\*([^*]+)\\*\\*(${REFS})\\s*[｜|]\\s*(.+)$`);
const PAIR = new RegExp(`^\\*\\*([^*]+?)(?:[：:]\\*\\*|\\*\\*(${REFS})\\s*[：:])\\s*(.+)$`);
const LEAD = /^\*\*(.+?)\*\*((?:〔\d+〕)+[，。；：、？！]?)?(\s*)(.*)$/;
/** 一整格都加黑的，后面至多跟着记号 */
const WHOLE = new RegExp(`^\\*\\*([^*]+)\\*\\*(${REFS})$`);
/** 表头里说明这一栏画横条的那一截（tables.ts 的 BAR） */
const BAR = /\s*[（(]\s*横条[^（）()]*[）)](?=(?:〔\d+〕)*$)/;
/** 句末挂着的记号和它后面的标点：写回去时放在加黑的外面 */
const HELD = /^(.*?)((?:〔\d+〕)+[，。；：、？！]?)?$/s;

type Shape = Pick<Row, 'form' | 'cells'> & { sep?: string };
function shapeOf(text: string, item: boolean): Shape {
  const cells = item && CELLS.exec(text);
  if (cells) return { form: 'cells', cells: [cells[1]!.trim() + cells[2]!, ...cells[3]!.split(/\s*[｜|]\s*/)] };
  const pair = item && PAIR.exec(text);
  if (pair) return { form: 'pair', cells: [pair[1]!.trim() + (pair[2] ?? ''), pair[3]!] };
  const lead = LEAD.exec(text);
  if (!lead) return { form: 'plain', cells: [text] };
  const words = lead[1]! + (lead[2] ?? '');
  return { form: 'lead', cells: lead[4] ? [words, lead[4]] : [words], sep: lead[3] };
}

/** 多于这么多栏的表左右排不开：一行的几格折着排，每格前面写着是哪一栏，表头不单独占一行 */
const SIDE_BY_SIDE = 3;
export const isFolded = (row: Row) => row.form === 'row' && row.cells.length > SIDE_BY_SIDE;
/** 左右排成几栏的 */
export const isSplit = (form: Form) => form === 'pair' || form === 'cells' || form === 'row';

/** 一串里每一栏最长的那格 */
function measure(run: Row[]): void {
  const wide: number[] = [];
  const split = run.filter((row) => isSplit(row.form));
  for (const row of split) row.cells.forEach((cell, i) => (wide[i] = Math.max(wide[i] ?? 0, textWidth(cell))));
  for (const row of split) row.wide = wide;
}

/** 是不是同一串里挨着的：同一种，或者表头下面的头一行 */
export const isNext = (a: Row | undefined, b: Row) => a?.look === b.look || (a?.look === 'head' && b.look === 'table');
/** 挨着的同一种算一串：一份清单、一张表、几步 */
export function runsOf(rows: readonly Row[]): Row[][] {
  const out: Row[][] = [];
  rows.forEach((row, i) => (isNext(rows[i - 1], row) ? out.at(-1)!.push(row) : out.push([row])));
  return out;
}

export function readSheet(text: string): Row[] {
  const lines = text.replace(/\r\n?/g, '\n').split('\n'), rows: Row[] = [];
  let above = 0, columns = 0, step = 0;
  const add = (row: Omit<Row, 'id' | 'above'>) => {
    rows.push({ id: newId(), above, ...row });
    above = 0;
  };
  for (let i = 0; i < lines.length; i++) {
    const line = lines[i]!, fence = FENCE.exec(line), heading = HEAD.exec(line);
    if (!line.trim()) {
      above++;
      columns = 0;
    } else if (fence && !(fence[1]!.startsWith('`') && fence[2]!.includes('`'))) {
      // 收尾那行后面可能紧跟着记号，和它一起收着
      const close = new RegExp(`^ {0,3}${fence[1]![0]}{${fence[1]!.length},}[ \\t]*${REFS}[ \\t]*$`), from = i + 1;
      for (i++; i < lines.length && !close.test(lines[i]!); i++);
      const body = lines.slice(from, i).join('\n'), post = lines[i];
      add({ look: 'code', form: 'plain', cells: [body], raw: lines.slice(from - 1, i + 1).join('\n'), pre: line, post: post ?? fence[1]! });
    } else if (isTable(lines, i)) {
      const heads = tableCells(line), tails = heads.map((one) => BAR.exec(one)?.[0] ?? '');
      const cells = heads.map((one) => one.replace(BAR, ''));
      add({ look: 'head', form: 'row', cells, tails, raw: `${line}\n${lines[i + 1]!}`, pre: '', post: lines[i + 1]! });
      columns = cells.length;
      i++;
    } else if (columns && line.includes('|') && !QUOTE.test(line) && !heading) {
      // 少写了几格的补齐，不然那几栏没处填
      const written = tableCells(line), short = Array<string>(Math.max(0, columns - written.length)).fill('');
      const found = [...written, ...short].map((one) => WHOLE.exec(one) ?? one);
      const cells = found.map((one) => (typeof one === 'string' ? one : one[1]!.trim() + one[2]!));
      add({ look: 'table', form: 'row', cells, bold: found.map((one) => typeof one !== 'string'), raw: line, pre: '' });
    } else if (QUOTE.test(line)) {
      const from = i;
      for (; i + 1 < lines.length && QUOTE.test(lines[i + 1]!); i++);
      const said = lines.slice(from, i + 1);
      add({ look: 'quote', form: 'plain', cells: [said.map((one) => one.replace(QUOTE, '')).join('\n')], raw: said.join('\n'), pre: '> ' });
    } else if (heading) {
      add({ look: 'text', form: 'title', cells: [heading[2]!], raw: line, pre: heading[1]! });
    } else {
      columns = 0;
      const item = ITEM.exec(line);
      if (!item) {
        const said = line.trim();
        add({ look: 'text', ...shapeOf(said, false), raw: line, pre: line.slice(0, line.indexOf(said)) });
        continue;
      }
      const num = item[3] === undefined ? undefined : Number(item[3]), shape = shapeOf(item[5]!.trim(), true);
      if (num === undefined) add({ look: 'list', ...shape, raw: line, pre: item[1]! + item[2]! });
      else {
        add({ look: 'steps', ...shape, raw: line, pre: item[1]!, dot: item[4]!, num, follows: num === step + 1 });
        step = num;
      }
    }
  }
  for (const run of runsOf(rows)) measure(run);
  return rows;
}

/** 每一步写几号；别的不写号的是 0 */
export function numbersOf(rows: readonly Row[]): number[] {
  let step = 0;
  return rows.map((row) => (row.look === 'steps' ? (step = row.follows === false ? row.num! : step + 1) : 0));
}

export const isBlank = (row: Row) => row.cells.every((cell) => !cell.trim());

/** 加黑的字和它后面挂着的记号 */
function boldly(cell: string, plainEnd = false): string {
  const [, words = '', held = ''] = HELD.exec(cell.trim().replaceAll('**', '')) ?? [];
  const said = plainEnd ? words.trim().replace(/[：:]$/, '') : words.trim();
  return said ? `**${said}**${held}` : held;
}

function saidIn(row: Row): string {
  const cells = row.cells.map((cell) => cell.trim()), [first = '', second = ''] = cells;
  if (row.form === 'lead') {
    if (!first || !second) return first ? boldly(first) : second;
    return `${boldly(first)}${row.sep ?? ' '}${second}`;
  }
  if (row.form === 'pair') return first && second ? `${boldly(first, true)}：${second}` : first ? boldly(first) : second;
  if (row.form === 'cells') {
    // 竖线是分格用的，自己打的换成斜线
    const [big = '', ...says] = cells.map((cell) => cell.replace(/[｜|]/g, '／'));
    return [big && boldly(big), ...says].filter(Boolean).join('｜');
  }
  return first;
}

function lineOf(row: Row, num: number): string {
  if (row.raw !== null && (row.look !== 'steps' || num === row.num)) return row.raw;
  if (row.look === 'code') return [row.pre, ...(row.cells[0] ? [row.cells[0]] : []), row.post].join('\n');
  if (row.look === 'quote') return row.cells[0]!.trim().split('\n').map((line) => (row.pre + line).trimEnd()).join('\n');
  if (row.look === 'steps') return `${row.pre}${num}${row.dot}${saidIn(row)}`;
  if (row.form !== 'row') return row.pre + saidIn(row);
  const cells = row.cells.map((cell, i) => {
    const said = (row.bold?.[i] ? boldly(cell) : cell.trim()).replaceAll('|', '\\|');
    return said + (row.tails?.[i] ?? '');
  });
  return `| ${cells.join(' | ')} |${row.look === 'head' ? `\n${row.post}` : ''}`;
}

/** 拼回一段 MD。空着的行不写；一行都没有了的表，表头也不写 */
export function writeSheet(rows: readonly Row[]): string {
  const said = rows.filter((row) => row.look === 'head' || !isBlank(row));
  const kept = said.filter((row, i) => row.look !== 'head' || said[i + 1]?.look === 'table');
  const numbers = numbersOf(kept);
  return kept.map((row, i) => '\n'.repeat(i === 0 ? 0 : row.above + 1) + lineOf(row, numbers[i]!)).join('');
}
