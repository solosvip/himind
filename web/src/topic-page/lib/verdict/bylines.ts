// 正文里一行一件事，每行后面用小灰字写这是谁说的、哪天说的。挨着几行都是同一个人同一天说的，只在头一行写。
// 以前写的那种一段段的页，只有里面一行一件事的几行写。
// 只有一处来源的话多，信不信先看是谁说的。
import type { Claim, SourceItem } from '../../../bridge';
import { dateText } from '../../../shared';
import { cited, type Block } from '../blocks';
import { nameOf } from '../From';
import { BRIEF, type TopicPlan } from '../plan';
import { citedIn } from '../prose';

type Sources = ReadonlyMap<string, SourceItem>;

/** 一行没有出处：收藏里没人这么说，是 AI 写这一页时自己补的 */
const ADDED = 'AI 补的';

/** 标题跟在一行后面写，最多几个字 */
const TITLE = 16;

/** 没写作者的（自己拖进来的文件、没署名的网页）写标题：只写「文件」，几份分不开 */
function calledOf(from: SourceItem): string {
  const words = [...from.title];
  const title = words.length > TITLE ? `${words.slice(0, TITLE).join('').trimEnd()}…` : from.title; // 省略号例外：截断的标题
  return from.author || title || nameOf(from);
}

/** 几句话是谁说的、最早哪天说的，一个人一截：写明了是谁说的写那个人，没写明的就是那条收藏的作者。
 *  原文没写哪天发的，写明是哪天存的，不当成他说的日子；同一天的几个人写在一起。
 *  有人直接这么说的，补充的、说得相反的不算他说的；换掉了旧说法的一句，原来那几处也跟在后面 */
export function saidBy(claims: readonly Pick<Claim, 'supports'>[], sources: Sources, now: Date): string[] {
  const first = new Map<string, { on: Date; saved: boolean }>();
  const sayers = claims.flatMap(({ supports }) => {
    const live = supports.filter((one) => !one.removed), direct = live.filter((one) => one.relation === 'same');
    return direct.length ? direct : live;
  });
  for (const { item, who } of sayers) {
    const from = sources.get(item);
    if (!from) continue;
    const name = who ?? calledOf(from), saved = from.publishedAt === null, on = new Date(from.publishedAt ?? from.savedAt), was = first.get(name);
    if (!was || (saved === was.saved ? on < was.on : was.saved)) first.set(name, { on, saved });
  }
  const byDay = new Map<string, string[]>();
  for (const [name, { on, saved }] of first) {
    const day = `${saved ? '存于 ' : ''}${dateText(on, now)}`;
    byDay.set(day, [...(byDay.get(day) ?? []), name]);
  }
  return [...byDay].map(([day, names]) => `${names.join('、')} · ${day}`);
}

/** 一块里哪几处各算一行，各引着哪几句。表、命令整块算一处；紧跟着说明的，写在说明后面 */
function rowsOf(block: Block, next: Block | undefined, at: string, after: string): [string, readonly string[]][] {
  if (block.kind === 'rows') return block.rows.map((row, i) => [`${at}.${i}`, [row.claim]]);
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
      const lines = blocks.flatMap((block, i) => (plan.judged || block.kind === 'rows' ? rowsOf(block, blocks[i + 1], `${id}.${i}`, `${id}.${i + 1}.0`) : []));
      for (const [at, ids] of lines) {
        const claims = ids.flatMap((one) => plan.byId.get(one) ?? []), added = claims.length > 0 && claims.every((one) => !one.supports.length);
        const people = added ? [ADDED] : saidBy(claims, sources, now), said = people.join('，');
        if (!said || said === was) continue;
        out.set(at, people);
        was = said;
      }
    }
  }
  return out;
}
