// 一块一块认（照新原型 MD排版.js）：开头 --- 包起来的属性区不显示；%% 注释 %%（整行的、好几行的）不显示；代码块；标题（# 和下一行 === / ---）；
// 分隔线；表格（第二行定对齐）；引用（> 开头，[!类型] 是提示框）；列表（缩进是下一层，- [ ] 是待办）；段落（段里换一行就是换一行）。
// 认出来的是一串块，字原样留着，交给 document.ts 排。

export type Align = 'left' | 'center' | 'right' | null;

export interface ListLine {
  /** 缩进多宽（tab 算 4 格） */
  ind: number;
  ordered: boolean;
  num: number;
  /** 这一项的几行（接着上一项写的算这一项的下一行） */
  text: string[];
}

export type Block =
  | { k: 'p'; lines: string[] }
  | { k: 'h'; lv: number; text: string }
  | { k: 'hr' }
  | { k: 'code'; text: string; lang: string }
  | { k: 'table'; head: string[]; align: Align[]; rows: string[][] }
  | { k: 'quote'; lines: string[] }
  | { k: 'list'; items: ListLine[] };

const FENCE = /^ {0,3}(`{3,}|~{3,})(.*)$/;
const HEAD = /^ {0,3}(#{1,6})(?:[ \t]+(.*?))?(?:[ \t]+#+)?[ \t]*$/;
const HR = /^ {0,3}([-*_])(?:[ \t]*\1){2,}[ \t]*$/;
const QUOTE = /^ {0,3}>/;
const ITEM = /^([ \t]*)([-*+]|\d{1,9}[.)])(?:[ \t]+(.*))?$/;
const SETEXT = /^ {0,3}(=+|-+)[ \t]*$/;
const DELIM = /^ {0,3}\|?[ \t]*:?-+:?[ \t]*(?:\|[ \t]*:?-+:?[ \t]*)*\|?[ \t]*$/;

/** 第 i 行起是不是一张表：这一行和下一行都有竖线，下一行全是横线 */
export const isTable = (L: readonly string[], i: number) => L[i]!.includes('|') && i + 1 < L.length && L[i + 1]!.includes('|') && DELIM.test(L[i + 1]!);
const isItem = (l: string) => ITEM.test(l) && !HR.test(l);
const starts = (L: string[], i: number) => FENCE.test(L[i]!) || HEAD.test(L[i]!) || HR.test(L[i]!) || QUOTE.test(L[i]!) || isItem(L[i]!) || isTable(L, i);
const width = (ws: string) => ws.replace(/\t/g, '    ').length;

/** 表里的一行拆成一格一格；写成 \| 的是字里的竖线 */
export function cells(row: string): string[] {
  let s = row.trim();
  if (s.startsWith('|')) s = s.slice(1);
  if (s.endsWith('|') && !s.endsWith('\\|')) s = s.slice(0, -1);
  return s.split(/(?<!\\)\|/).map((c) => c.trim().replace(/\\\|/g, '|'));
}

const alignOf = (x: string): Align => (/^:-+:$/.test(x) ? 'center' : /^-+:$/.test(x) ? 'right' : /^:-+$/.test(x) ? 'left' : null);

/** 拆成行，去掉开头 --- 包起来的属性区（标签、日期这些） */
export function lines(text: string): string[] {
  const L = text.replace(/\r\n?/g, '\n').split('\n');
  const end = /^---[ \t]*$/.test(L[0] ?? '') ? L.findIndex((l, j) => j > 0 && /^(---|\.\.\.)[ \t]*$/.test(l)) : -1;
  return end > 0 ? L.slice(end + 1) : L;
}

export function parseBlocks(L: string[]): Block[] {
  const out: Block[] = [];
  for (let i = 0; i < L.length; ) {
    const l = L[i]!;
    const c = l.trim();
    let m: RegExpMatchArray | null;
    if (!c) {
      i++;
      continue;
    }
    if (c.startsWith('%%')) {
      const n = c.split('%%').length - 1;
      if (n === 1) {
        for (i++; i < L.length && !L[i]!.includes('%%'); i++);
        i++;
        continue;
      }
      if (n === 2 && c.endsWith('%%')) {
        i++;
        continue;
      }
    }
    // ``` 后面写的是语言；同一行里还有 ` 的是行内代码
    if ((m = l.match(FENCE)) && !(m[1]![0] === '`' && m[2]!.includes('`'))) {
      const close = new RegExp(`^ {0,3}${m[1]![0] === '`' ? '`' : '~'}{${m[1]!.length},}[ \\t]*$`);
      const body: string[] = [];
      for (i++; i < L.length && !close.test(L[i]!); i++) body.push(L[i]!);
      i++;
      out.push({ k: 'code', text: body.join('\n'), lang: m[2]!.trim().split(/\s+/)[0] ?? '' });
      continue;
    }
    if ((m = l.match(HEAD))) {
      out.push({ k: 'h', lv: m[1]!.length, text: (m[2] ?? '').trim() });
      i++;
      continue;
    }
    if (HR.test(l)) {
      out.push({ k: 'hr' });
      i++;
      continue;
    }
    if (isTable(L, i)) {
      const head = cells(l);
      const align = cells(L[i + 1]!).map(alignOf);
      const rows: string[][] = [];
      for (i += 2; i < L.length && L[i]!.trim() && L[i]!.includes('|') && !QUOTE.test(L[i]!) && !HEAD.test(L[i]!); i++) rows.push(cells(L[i]!));
      out.push({ k: 'table', head, align, rows });
      continue;
    }
    if (QUOTE.test(l)) {
      const q: string[] = [];
      for (; i < L.length && QUOTE.test(L[i]!); i++) q.push(L[i]!.replace(/^ {0,3}> ?/, ''));
      out.push({ k: 'quote', lines: q });
      continue;
    }
    if (isItem(l)) {
      const items: ListLine[] = [];
      while (i < L.length) {
        const s = L[i]!;
        const it = s.match(ITEM);
        if (it && !HR.test(s)) {
          items.push({ ind: width(it[1]!), ordered: /\d/.test(it[2]!), num: parseInt(it[2]!, 10), text: [it[3] ?? ''] });
          i++;
          continue;
        }
        // 接着上一项写的
        if (s.trim()) {
          if (starts(L, i)) break;
          items[items.length - 1]!.text.push(s.trim());
          i++;
          continue;
        }
        // 空行：后面还是这一串（下一项，或者缩进着接着写）就不断开
        let j = i;
        while (j < L.length && !L[j]!.trim()) j++;
        if (j < L.length && (isItem(L[j]!) || /^[ \t]{2,}\S/.test(L[j]!))) {
          i = j;
          continue;
        }
        break;
      }
      out.push({ k: 'list', items });
      continue;
    }
    // 段落：一直到空行或者别的块；下一行是 === 或 --- 的，这一段是标题（和 Obsidian 一样）
    let p: string[] | null = [c];
    for (i++; i < L.length && L[i]!.trim(); i++) {
      if ((m = L[i]!.match(SETEXT))) {
        out.push({ k: 'h', lv: m[1]![0] === '=' ? 1 : 2, text: p.join(' ') });
        p = null;
        i++;
        break;
      }
      if (starts(L, i)) break;
      p.push(L[i]!.trim());
    }
    if (p) out.push({ k: 'p', lines: p });
  }
  return out;
}
