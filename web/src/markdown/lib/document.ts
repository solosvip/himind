// 整篇排成什么（照新原型 MD排版.js）：第一行是 # 标题的，标题放到文件头上；文档里最大的一级标题算「一节」（目录第一级），
// 下一级是节里的小标题（目录第二级），再小的不进目录；同名的两节，后一节记成「名字 2」。
// 一级标题只有一个、又不在第一行的（说明书开头爱先放一张图）是整篇的名字：它和下一级一起算「节」，不然别的全成了它的小标题。
// 引用、提示框里面的标题不分节、不进目录。> [!类型] 是提示框，按类型配颜色、图标；没写标题的用类型的中文名。
// 列表按缩进排成几层；同一层里有编号的、没编号的分开排；- [ ] / - [x] 是待办（只看不改：改要改你自己的文件）。
// 这里只出数据（好测），排成元素在 MarkdownBody。
import type { IconName } from '../../icons';
import { lines, parseBlocks, type Align, type Block, type ListLine } from './blocks';
import { inline, plain, type Inline } from './inline';

/** 目录里的标题那一项（点了回到最上面）的编号 */
export const TITLE_ID = '__title';

export interface TocEntry {
  t: string;
  id: string;
  lv: 1 | 2;
}

export type CalloutTone = 'tip' | 'success' | 'warning' | 'danger' | 'example';

export interface ListGroup {
  ordered: boolean;
  /** 有编号的、不从 1 起的从几起 */
  start: number | null;
  items: ListNode[];
}

export interface ListNode {
  /** 待办：做完了没有；不是待办是 null */
  done: boolean | null;
  lines: Inline[][];
  kids: ListGroup[];
}

export type MdNode =
  | { k: 'p'; lines: Inline[][] }
  /** 节里的小标题（3，进目录）和再小的（4）；引用、提示框里的标题没有编号 */
  | { k: 'h'; level: 3 | 4; id: string | null; text: Inline[] }
  | { k: 'hr' }
  | { k: 'code'; text: string; /** ``` 后面写的语言（「python」）；没写是空的 */ lang: string }
  | { k: 'table'; head: Inline[][]; align: Align[]; rows: Inline[][][] }
  | { k: 'quote'; body: MdNode[] }
  | { k: 'callout'; tone: CalloutTone; icon: IconName; title: Inline[]; body: MdNode[] }
  | { k: 'list'; groups: ListGroup[] };

export interface MdSection {
  id: string;
  heading: Inline[];
  body: MdNode[];
}

export interface MdDoc {
  /** 放到文件头上的标题；第一行不是 # 标题的没有 */
  title: string | null;
  toc: TocEntry[];
  /** 所有的标题（「#某一节」的链接按它找） */
  heads: { t: string; id: string }[];
  /** 第一节前面的 */
  lead: MdNode[];
  sections: MdSection[];
}

// 提示框的类型（Obsidian 的名字和别名）→ [颜色那一类, 图标, 没写标题时的标题]；不认识的类型样子同「笔记」，标题写它自己的名字
const KINDS = new Map<string, [CalloutTone, IconName, string]>();
(
  [
    ['tip', 'doc', '笔记', 'note'],
    ['tip', 'toc', '摘要', 'abstract summary tldr'],
    ['tip', 'info', '信息', 'info'],
    ['tip', 'check', '待办', 'todo'],
    ['tip', 'spark', '提示', 'tip hint'],
    ['tip', 'spark', '重要', 'important'],
    ['success', 'check', '完成', 'success check done'],
    ['warning', 'help', '问题', 'question help faq'],
    ['warning', 'alert', '注意', 'warning caution attention'],
    ['danger', 'close', '失败', 'failure fail missing'],
    ['danger', 'alert', '危险', 'danger error'],
    ['danger', 'alert', '缺陷', 'bug'],
    ['example', 'book', '例子', 'example'],
    ['example', 'quote', '引用', 'quote cite'],
  ] as const
).forEach(([tone, icon, name, keys]) => keys.split(' ').forEach((k) => KINDS.set(k, [tone, icon, name])));

function quote(q: string[]): MdNode {
  const m = (q[0] ?? '').match(/^\[!([^\]\s]+)\][+-]?[ \t]*(.*)$/);
  if (!m) return { k: 'quote', body: nested(parseBlocks(q)) };
  const [tone, icon, name] = KINDS.get(m[1]!.toLowerCase()) ?? (['tip', 'doc', m[1]!] as const);
  return { k: 'callout', tone, icon, title: m[2] ? inline(m[2]) : [{ k: 'text', text: name }], body: nested(parseBlocks(q.slice(1))) };
}

type Tree = ListLine & { kids: Tree[] };

function group(xs: Tree[]): ListGroup[] {
  const out: ListGroup[] = [];
  for (const x of xs) {
    const last = out[out.length - 1];
    const node = listNode(x);
    if (last && last.ordered === x.ordered) last.items.push(node);
    else out.push({ ordered: x.ordered, start: x.ordered && x.num !== 1 ? x.num : null, items: [node] });
  }
  return out;
}

function listNode(x: Tree): ListNode {
  const t = (x.text[0] ?? '').match(/^\[(.)\](?:[ \t]+(.*))?$/);
  const text = t ? [t[2] ?? '', ...x.text.slice(1)] : x.text;
  return { done: t ? t[1] !== ' ' : null, lines: text.map(inline), kids: group(x.kids) };
}

function list(items: ListLine[]): MdNode {
  const root: Tree = { ind: -1, ordered: false, num: 1, text: [], kids: [] };
  const stack: Tree[] = [root];
  for (const one of items) {
    const x: Tree = { ...one, kids: [] };
    while (stack[stack.length - 1]!.ind >= x.ind) stack.pop();
    stack[stack.length - 1]!.kids.push(x);
    stack.push(x);
  }
  return { k: 'list', groups: group(root.kids) };
}

function block(t: Exclude<Block, { k: 'h' }>): MdNode | null {
  switch (t.k) {
    case 'p':
      return t.lines.some((s) => s.replace(/%%[\s\S]*?%%/g, '').trim()) ? { k: 'p', lines: t.lines.map(inline) } : null;
    case 'hr':
      return { k: 'hr' };
    case 'code':
      return { k: 'code', text: t.text, lang: t.lang };
    case 'quote':
      return quote(t.lines);
    case 'list':
      return list(t.items);
    case 'table':
      return { k: 'table', head: t.head.map(inline), align: t.align, rows: t.rows.map((r) => t.head.map((_, j) => inline(r[j] ?? ''))) };
  }
}

/** 引用、提示框里面：标题不分节、不进目录 */
function nested(toks: Block[]): MdNode[] {
  const out: MdNode[] = [];
  for (const t of toks) {
    if (t.k !== 'h') {
      const one = block(t);
      if (one) out.push(one);
    } else if (t.text) out.push({ k: 'h', level: 4, id: null, text: inline(t.text) });
  }
  return out;
}

export function parseMarkdown(text: string): MdDoc {
  const toks = parseBlocks(lines(text));
  const heads: { t: string; id: string }[] = [];
  let title: string | null = null;
  const first = toks[0];
  if (first && first.k === 'h' && first.lv === 1 && first.text) {
    toks.shift();
    title = plain(first.text);
    heads.push({ t: title, id: TITLE_ID });
  }
  const levels = toks.flatMap((t) => (t.k === 'h' && t.text ? [t.lv] : []));
  const inner = levels.filter((one) => one > 1);
  const named = inner.length > 0 && inner.length === levels.length - 1;
  const top = named ? Math.min(...inner) : levels.length ? Math.min(...levels) : 0;
  const used = new Set([TITLE_ID]);
  const uniq = (id: string) => {
    let u = id;
    for (let n = 2; used.has(u); n++) u = `${id} ${n}`;
    used.add(u);
    return u;
  };
  const lead: MdNode[] = [];
  const sections: MdSection[] = [];
  const toc: TocEntry[] = [];
  let cur = '';
  const add = (node: MdNode | null) => {
    if (!node) return;
    const sec = sections[sections.length - 1];
    (sec ? sec.body : lead).push(node);
  };
  for (const t of toks) {
    if (t.k !== 'h') {
      add(block(t));
      continue;
    }
    if (!t.text) continue;
    const txt = plain(t.text);
    if (t.lv <= top) {
      const id = uniq(txt);
      cur = txt;
      sections.push({ id, heading: inline(t.text), body: [] });
      toc.push({ t: txt, id, lv: 1 });
      heads.push({ t: txt, id });
      continue;
    }
    const id = uniq(`${cur}/${txt}`);
    const sub = t.lv === top + 1;
    add({ k: 'h', level: sub ? 3 : 4, id, text: inline(t.text) });
    if (sub) toc.push({ t: txt, id, lv: 2 });
    heads.push({ t: txt, id });
  }
  return { title, toc, heads, lead, sections };
}

// 「#某一节」怎么对上小标题：不管大小写和标点，空格当连字符（Obsidian 写原样的标题，别的编辑器写 my-heading 这样的）。
// 连着几个连字符算一个、两头的不算：GitHub 把「安装 & 使用」写成 安装--使用，把开头的表情写成一个连字符
const slug = (s: string) =>
  s
    .trim()
    .toLowerCase()
    .replace(/[^\p{L}\p{N}\s-]/gu, '')
    .replace(/[\s-]+/g, '-')
    .replace(/^-|-$/g, '');

/** 「#某一节」指的是第几个标题（[[#一节#节里的小标题]] 指的是最后那一级）；这篇里没有是 -1。
 *  同名的几节，GitHub 从第二个起写成 名字-1、名字-2 */
export function headIndex(doc: MdDoc, name: string): number {
  const k = slug(name.split('#').pop() ?? '');
  const all = doc.heads.map((x) => slug(x.t));
  const at = all.indexOf(k);
  const again = k.match(/^(.+)-(\d+)$/);
  if (at >= 0 || !again) return at;
  return all.flatMap((one, n) => (one === again[1] ? [n] : []))[Number(again[2])] ?? -1;
}

/** 「#某一节」指的是哪个标题的编号；这篇里没有是 null */
export const findHead = (doc: MdDoc, name: string): string | null => doc.heads[headIndex(doc, name)]?.id ?? null;

/** 拖进来的 MD 没写摘要：取正文第一段（跳过属性区、标题、列表、引用），去掉写法记号，最多 80 个字 */
export function mdSummary(text: string): string {
  for (const t of parseBlocks(lines(text))) {
    if (t.k !== 'p') continue;
    const s = plain(t.lines.join(' ')).trim();
    if (s) return s.slice(0, 80);
  }
  return '';
}
