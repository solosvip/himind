// 一份报告里的出处（纯函数）：正文从头到尾哪几处指着哪一条，排到第几处；小数字不单独落到下一行；复制出来的那份字。
import type { Report, ReportBlock, ReportSource } from '../../bridge';
import { bareText, citedBits, dateText, type Bit } from '../../shared';

/** 正文里的一处：指着第几条（从 1 数）、照抄的那句 */
export interface Spot {
  n: number;
  source: ReportSource;
  quote: string | undefined;
}

/** 一块里要写字的几截，照从上到下的先后 */
export function textsOf(block: ReportBlock): string[] {
  switch (block.kind) {
    case 'heading':
    case 'text': return [block.text];
    case 'list': return block.items.flatMap((one) => [one.text, ...one.figures.map((figure) => figure.text)]);
    case 'table': return [...block.head, ...block.rows.flat()];
    case 'figures': return block.figures.map((one) => one.text);
  }
}

type Numbers = (key: string) => number | null;
/** 编号是第几条；不在里面的回 null */
export function numbersOf(sources: readonly ReportSource[]): Numbers {
  const at = new Map(sources.map((one, n) => [one.key, n + 1]));
  return (key) => at.get(key) ?? null;
}

/** 正文里的每一处，从头到尾 */
export function spotsOf({ blocks, sources }: Pick<Report, 'blocks' | 'sources'>): Spot[] {
  const numberOf = numbersOf(sources);
  return blocks.flatMap(textsOf).flatMap((text) => citedBits(text, numberOf))
    .flatMap((bit) => (bit.kind === 'cite' ? [{ n: bit.n, source: sources[bit.n - 1]!, quote: bit.quote }] : []));
}

/** 一截字，或者连在一起不拆开的几样：前面两个字（英文、数字是整个词）、小数字、后面的标点 */
export type Glued = Bit | { kind: 'glue'; bits: Bit[] };

const TAIL = /[A-Za-z0-9.%]+$|.{1,2}$/su;
const STOP = /^[，。；：、！？）」』,.;:!?)]+/;

export function glued(bits: readonly Bit[]): Glued[] {
  const out: Glued[] = [], rest = [...bits];
  while (rest.length) {
    const one = rest.shift()!;
    if (one.kind === 'text') {
      out.push(one);
      continue;
    }
    const group: Bit[] = [one], before = out.at(-1);
    while (rest[0]?.kind === 'cite') group.push(rest.shift()!);
    if (before?.kind === 'text') {
      const word = TAIL.exec(before.text)?.[0];
      if (word) {
        out.pop();
        if (word.length < before.text.length) out.push({ ...before, text: before.text.slice(0, -word.length) });
        group.unshift({ ...before, text: word });
      }
    }
    const after = rest[0], stop = after?.kind === 'text' ? STOP.exec(after.text)?.[0] : undefined;
    if (stop && after?.kind === 'text') {
      group.push({ ...after, text: stop });
      if (stop.length < after.text.length) rest[0] = { ...after, text: after.text.slice(stop.length) };
      else rest.shift();
    }
    out.push({ kind: 'glue', bits: group });
  }
  return out;
}

/** 复制出来的：MD，出处写成 [3]，最后列出是哪几条 */
export function reportText(report: Report, now: Date): string {
  const numberOf = numbersOf(report.sources);
  const words = (text: string) =>
    citedBits(text, numberOf).map((bit) => (bit.kind === 'cite' ? `[${bit.n}]` : bit.strong ? `**${bit.text}**` : bit.text)).join('');
  const cell = (text: string) => words(text).replaceAll('|', '\\|');
  const row = (cells: readonly string[]) => `| ${cells.map(cell).join(' | ')} |`;
  const block = (one: ReportBlock): string | null => {
    switch (one.kind) {
      case 'heading': return `## ${words(one.text)}`;
      case 'text': return words(one.text);
      case 'list': return one.items.map((item, at) => `${one.ordered ? `${at + 1}.` : '-'} ${words(item.text)}`).join('\n');
      case 'table': return [row(one.head), row(one.head.map(() => '---')), ...one.rows.map(row)].join('\n');
      case 'figures': return null;
    }
  };
  const sources = report.sources.map((one, at) => {
    const title = bareText(titleOf(one)).replace(/\s+/g, ' ').slice(0, 80);
    return `${at + 1}. ${[title, one.item?.authorName, one.item?.url ?? one.url].filter(Boolean).join('，')}`;
  });
  const parts = [`# ${report.title}`, dateText(report.beganAt, now), ...report.blocks.map(block), '## 来源', sources.join('\n')];
  return parts.filter((one) => one !== null).join('\n\n');
}

export const titleOf = (one: ReportSource) => one.item?.lead.trim() || one.title;
