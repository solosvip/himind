// 正文里一行一件事，每行后面用小灰字写这是谁说的、哪天说的。挨着几行都是同一个人同一天说的，只在头一行写。
// 只有一处来源的话多，信不信先看是谁说的。
import type { Claim, SourceItem } from '../../../bridge';
import { dateText } from '../../../shared';
import { cited, type Block } from '../blocks';
import { nameOf } from '../From';
import { BRIEF, type TopicPlan } from '../plan';
import { citedIn } from '../prose';

type Sources = ReadonlyMap<string, SourceItem>;

/** 几句话是谁说的、最早哪天说的，一个人一截：写明了是谁说的写那个人，没写明的就是那条收藏的作者。
 *  原文没写哪天发的，只写名字，不拿存下的日子顶上；同一天的几个人写在一起 */
export function saidBy(claims: readonly Claim[], sources: Sources, now: Date): string[] {
  const first = new Map<string, Date | null>();
  for (const { item, who, removed } of claims.flatMap((claim) => claim.supports)) {
    const from = sources.get(item);
    if (removed || !from) continue;
    const name = who ?? nameOf(from), on = from.publishedAt === null ? null : new Date(from.publishedAt), was = first.get(name);
    if (!was || (on && on < was)) first.set(name, on);
  }
  const byDay = new Map<string, string[]>();
  for (const [name, on] of first) {
    const day = on ? dateText(on, now) : '';
    byDay.set(day, [...(byDay.get(day) ?? []), name]);
  }
  return [...byDay].map(([day, names]) => [names.join('、'), day].filter(Boolean).join(' · '));
}

/** 一块里哪几处各算一行，各引着哪几句。表、命令整块算一处；紧跟着说明的，写在说明后面 */
function rowsOf(block: Block, next: Block | undefined, at: string, after: string): [string, readonly string[]][] {
  if (block.kind === 'pairs') return block.rows.map((row, i) => [`${at}.${i}`, citedIn([row.line])]);
  if (block.kind === 'list' || block.kind === 'steps' || block.kind === 'p') return block.lines.map((line, i) => [`${at}.${i}`, citedIn([line])]);
  if (block.kind === 'table' || block.kind === 'code') return [[next?.kind === 'note' ? after : at, cited(block)]];
  return [];
}

/** 正文哪几处（data-spot）后面写什么 */
export function bylinesOf(plan: TopicPlan, sources: Sources, now: Date): ReadonlyMap<string, readonly string[]> {
  const out = new Map<string, readonly string[]>();
  for (const { parts, use } of plan.sections) {
    if (BRIEF.has(use)) continue;
    let was = '';
    for (const { id, blocks } of parts) {
      for (const [at, ids] of blocks.flatMap((block, i) => rowsOf(block, blocks[i + 1], `${id}.${i}`, `${id}.${i + 1}.0`))) {
        const people = saidBy(ids.flatMap((one) => plan.byId.get(one) ?? []), sources, now), said = people.join('，');
        // 不知道哪天的，前面刚写过这个人就不再写
        if (!said || said === was || was.startsWith(`${said} · `)) continue;
        out.set(at, people);
        was = said;
      }
    }
  }
  return out;
}
