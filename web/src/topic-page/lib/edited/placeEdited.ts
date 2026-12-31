// 助手刚改过的一处，画在原来的句子里（纯函数）：旧的划掉、新的挨着写。改了哪几个字，照改以前、改以后的两份字比出来：头尾一样的不动，切口不落在一个词、一个数中间；
// 差得太多的整句划掉、整句写新的。同一句在页上好几处的只画一处，先认正文里的；页上没有照原样写着它的（只引到它）、认不准是哪几个字的不画，旧的写在小卡上。
import type { ReactNode } from 'react';
import { wordChunks } from '../../../shared';
import { cited, isBrief, type Block, type Cell } from '../blocks';
import { BRIEF, saidIn, type Chosen, type Part, type TopicPlan } from '../plan';
import { pieces, split, withDates, type Line, type Piece } from '../prose';

/** 刚改过的一处 */
export interface Edited {
  /** 换了就滑到它眼前、一样样亮出来；撤了的是 null，不滑 */
  key: string | null;
  /** 改的是哪一句说法、哪一段正文；改的是这一页自己（名字、简介、放在哪）的，两样都是 null */
  claim: string | null;
  passage: string | null;
  /** 改以前、改以后的字；改的不是字的是 null */
  was: string | null;
  now: string | null;
  /** 撤了：页上又是原来的字，不画，小卡还在 */
  off: boolean;
  /** 旁边那一块：凭什么改的、标注、撤销。drawn：旧的字已经画在句子里了 */
  card(drawn: boolean): ReactNode;
}

export interface Placed {
  plan: TopicPlan;
  drawn: boolean;
  /** 点中页上哪一处，小卡跟着它的依据；没有哪一句好点的是 null */
  chosen: Chosen | null;
  /** 没有哪一句好点的，小卡写在哪一段下面；说的是这一页自己的是 null */
  part: string | null;
}

/** 页上写着字的一截：一句话、一格里的一行 */
interface Held {
  spot: string;
  /** 一整条结论 */
  whole: boolean;
  claims: readonly string[];
  pieces: readonly Piece[];
}

/** 换成别的字；不换回 null */
type Swap = (held: Held) => readonly Piece[] | null;

const textOf = (all: readonly Piece[]) => all.map((one) => one.text).join('');

/** 末尾那几个字连着后面的叶子不拆行；改过的那几个字可能很长，不能整截绑着，只绑一个看不见的连接符 */
const bound = (all: readonly Piece[]) =>
  all.at(-1)?.style === 'edit' ? { body: all, tail: [{ style: 'text' as const, text: '\u2060' }] } : split([...all], '');

const inLine = (line: Line, at: string, swap: Swap): Line => line.map((run, i) => {
  const next = swap({ spot: `${at}.${i}`, whole: false, claims: run.claims ?? [], pieces: [...run.body, ...run.tail] });
  return next ? { ...run, ...bound(next), edited: true } : run;
});

/** 一块里的字一截一截过一遍；spot 和画的时候写的（Chunk.tsx、Say.tsx）一样 */
function inBlock(block: Block, at: string, swap: Swap): Block {
  const line = (one: Line, i: number | string) => inLine(one, `${at}.${i}`, swap);
  const says = (all: Held['pieces'], spot: string, claims: Held['claims'], whole = false) => swap({ spot, whole, claims, pieces: all }) ?? all;
  const cells = (all: readonly Cell[], from: string) => all.map((one, i) => ({ ...one, says: one.says.map((say) => says(say, `${from}.${i}`, one.claims)) }));
  switch (block.kind) {
    case 'rows': return { ...block, rows: block.rows.map((row, i) => ({ ...row, line: line(row.line, i) })) };
    case 'pairs': return { ...block, rows: block.rows.map((row, i) => ({ ...row, line: line(row.line, i) })) };
    case 'myths': return { ...block, rows: block.rows.map((row, i) => ({ ...row, line: line(row.line, i) })) };
    case 'grid': return { ...block, cells: cells(block.cells, at) };
    case 'clash': return { ...block, sides: cells(block.sides, `${at}.side`), reads: block.reads.map(line) };
    case 'table': return { ...block, rows: block.rows.map((row, i) => ({ ...row, cells: row.cells.map((one) => says(one, `${at}.${i}`, row.claims)) })) };
    case 'choices': return { ...block, rows: block.rows.map((row, i) => {
      const own = (one: Held['pieces']) => says(one, `${at}.${i}`, row.claims, true);
      return { ...row, when: row.when.map(own), pick: own(row.pick), cost: own(row.cost) };
    }) };
    case 'code': return block;
    default: return { ...block, lead: line(block.lead, 'lead'), lines: block.lines.map(line) };
  }
}

/** 哪几个地方能下刀：词和词之间，词和挨着它的标点之间 */
function cuts(text: string): Set<number> {
  const at = new Set([0]);
  let end = 0;
  for (const one of wordChunks(text)) {
    const [close] = /[\s.,;:?!)]*$/.exec(one)!;
    at.add(end + one.length - close.length).add(end + one.length);
    end += one.length;
  }
  // 折行时把标点两边绑在一块的（「94 度，低了」）：中文标点前后都能切
  for (const { 0: mark, index } of text.matchAll(/[，。；：、？！（）「」『』“”《》]/g)) at.add(index).add(index + mark.length);
  return at;
}

/** 两份字头上、尾上各有几个字一样 */
export function sameEnds(was: string, now: string): [head: number, tail: number] {
  const [a, b] = [cuts(was), cuts(now)], most = Math.min(was.length, now.length);
  let head = 0, tail = 0;
  while (head < most && was[head] === now[head]) head++;
  while (tail < most - head && was.at(-1 - tail) === now.at(-1 - tail)) tail++;
  while (!a.has(head) || !b.has(head)) head--;
  while (tail && (!a.has(was.length - tail) || !b.has(now.length - tail))) tail--;
  return [head, tail];
}

/** 一样的不到这么多分之一，整句换 */
const FEW = 3;

/** 从第几个字到第几个字 */
function slice(all: readonly Piece[], from: number, to: number): Piece[] {
  let at = 0;
  return all.flatMap((one) => {
    const text = one.text.slice(Math.max(0, from - at), Math.max(0, to - at));
    at += one.text.length;
    return text ? [{ ...one, text }] : [];
  });
}

/** 一整句从 was 改成 now，不在页上也能画（SaidChange.tsx） */
export const redline = (was: string, now: string): Piece[] => redrawn([{ style: 'text', text: now }], 0, was, now, true);

/** at 起写着 now 的那几个字，原来是 was：画成旧的划掉、新的挨着写。whole：说的是一整句，差得太多就整句换 */
function redrawn(all: readonly Piece[], at: number, was: string, now: string, whole: boolean): Piece[] {
  const text = textOf(all), after = text.length - at - now.length, old = text.slice(0, at) + was + text.slice(at + now.length);
  let [head, tail] = sameEnds(old, text);
  const kept = Math.max(0, head - at) + Math.max(0, tail - after);
  if (whole && kept * FEW < Math.max(was.length, now.length)) [head, tail] = [Math.min(head, at), Math.min(tail, after)];
  const edit: Piece = { style: 'edit', text: text.slice(head, text.length - tail), was: old.slice(head, old.length - tail) };
  return [...slice(all, 0, head), edit, ...slice(all, text.length - tail, text.length)];
}

/** 库里的字印在页上是什么样：日子照今天写，不带记号、加黑 */
const shown = (text: string, today: Date) => textOf(pieces(withDates(text.replace(/\[\^[^\]\s]+\]/g, ''), today))).trim();
const unstopped = (text: string) => text.replace(/[\s。；，、.;,]+$/, '');

const countIn = (text: string, words: string) => text.split(words).length - 1;

export function placeEdited(plan: TopicPlan, { claim, passage, was, now, off }: Omit<Edited, 'key' | 'card'>, today: Date): Placed {
  const body = plan.sections.toSorted((a, b) => Number(BRIEF.has(a.use)) - Number(BRIEF.has(b.use))).flatMap((one) => one.parts);
  const words = (text: string) => (claim ? unstopped(shown(text, today)) : shown(text, today));
  // fresh 是页上现在该写着的
  const [old, fresh] = was === null || now === null ? ['', ''] : off ? [words(now), words(was)] : [words(was), words(now)];
  const known = (ids: readonly string[]) => ids.find((id) => plan.byId.has(id));
  const at = (id: string | undefined, spot: string | null = null, whole = false): Chosen | null => (id ? { claim: id, spot, ...(whole && { whole }) } : null);

  type Spot = Held & { part: Part; block: number; nth: number };
  const held = (part: Part) => part.blocks.flatMap((block, i) => {
    const all: Spot[] = [];
    // 收着的一节，段首那半句写在名字后面，正文里没有它
    if (!(plan.folded && i === 0 && isBrief(block))) inBlock(block, `${part.id}.${i}`, (one) => (all.push({ ...one, part, block: i, nth: all.length }), null));
    return all;
  });
  const spots = !fresh || old === fresh ? [] : body.filter((one) => claim || one.id === passage).flatMap(held);
  const writes = spots.filter((one) => textOf(one.pieces).includes(fresh) && (!claim || one.claims.includes(claim)));
  // 换了几个字的：同样的字这一段里不止一处，认不准是哪一处
  const hit = claim || writes.reduce((sum, one) => sum + countIn(textOf(one.pieces), fresh), 0) === 1 ? writes[0] : undefined;

  if (hit) {
    const { part, block, nth, spot, whole } = hit, chosen = at(known(hit.claims), spot, whole) ?? at(known(cited(part.blocks[block]!)));
    if (off) return { plan, drawn: false, chosen, part: part.id };
    let seen = 0;
    const swap: Swap = (one) => (seen++ === nth ? redrawn(one.pieces, textOf(one.pieces).indexOf(fresh), old, fresh, claim !== null) : null);
    const next = { ...part, blocks: part.blocks.map((one, i) => (i === block ? inBlock(one, `${part.id}.${i}`, swap) : one)) };
    const sections = plan.sections.map((one) => (one.parts.includes(part) ? { ...one, parts: one.parts.map((had) => (had === part ? next : had)) } : one));
    return { plan: { ...plan, sections }, drawn: true, chosen, part: part.id };
  }
  if (claim) {
    const here = at(known([claim])), said = plan.byId.get(claim)?.text ?? '';
    const listed = [...body.flatMap((one) => one.more), ...plan.loose, ...plan.unused].some((one) => one.id === claim);
    if (!listed || off || !fresh || old === fresh || !said.includes(fresh)) return { plan, drawn: false, chosen: here, part: null };
    const pieces = redrawn([{ style: 'text', text: said }], said.indexOf(fresh), old, fresh, true);
    return { plan: { ...plan, redrawn: { claim, pieces } }, drawn: true, chosen: here, part: null };
  }
  const part = body.find((one) => one.id === passage);
  return { plan, drawn: false, chosen: part ? at(known(saidIn(part))) : null, part: part?.id ?? null };
}
