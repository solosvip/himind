// 框里打了字，回车做什么、⌘↩ 做什么（纯函数）：一句话交给助手，几个词去搜，几个词哪儿都没有的才交给助手；认错了 ⌘↩ 是另一种。
// 放了条件的是在指定的地方搜，打一句话也先搜。展开着说过的话、拿着选中的一段字时，打什么都是跟助手说。
// 摆着一屏等他点的时候（FormBlocks.tsx），回车是把点好的交出去，打了字的一起带上；打的是问它的话，先答，那一屏还在。
// 只打了几个词去哪一页在 rows.ts 的 enterDoes。
import { asksBack } from './formPicks';
import { isAsk } from './isAsk';
import { byMeaning, enterDoes, enterText, type Enter, type EnterInput } from './rows';
import type { Found } from './useFound';

/** fill：把点好的一屏交出去 */
export type Does = Enter | 'ask' | 'fill';
/** ⌘↩ 做的：交给助手、只搜、跟点好的一起交出去 */
export type Other = 'ask' | 'list' | 'fill';

export interface WaysInput extends EnterInput {
  /** 展开着说过的话，或者拿着选中的一段字 */
  talking: boolean;
  /** 带着写好的标注：一个字不写也交得出去，写了的也不拿去搜 */
  noted: boolean;
  /** 助手摆着一屏等他点 */
  filling?: boolean;
}

const empty = ({ items, topics, claims, entries, prompts, failed }: Found) =>
  !failed && !items.length && !topics.length && !claims.length && !entries.length && !prompts.length;

/** 在指定的地方搜：放了来源、分类、作者、收藏时间里的哪一样 */
export const narrowedTo = ({ source, category, author, time }: EnterInput['query']) => [source, category, author, time].some((one) => one !== null);

export function waysOf({ talking, noted, filling, ...input }: WaysInput): { enter: Does; other: Other | null } {
  const { q, query, picking, on, found } = input;
  if (noted) return { enter: 'ask', other: null };
  if (filling && talking) return !q ? { enter: 'fill', other: null } : asksBack(q) ? { enter: 'ask', other: 'fill' } : { enter: 'fill', other: 'ask' };
  if (talking) return q ? { enter: 'ask', other: 'list' } : { enter: 'none', other: null };
  if (picking) return { enter: enterDoes(input), other: null };
  const search = { enter: enterDoes(input), other: q ? ('ask' as const) : null };
  if (on || narrowedTo(query)) return search;
  if (isAsk(q)) return { enter: 'ask', other: 'list' };
  // 照字哪儿都没有：能照意思再找的才留着「搜索」这一种
  return q && found && empty(found) ? { enter: 'ask', other: byMeaning(q, input.semantic) ? 'list' : null } : search;
}

/** 一上来就认定是跟助手说话，不去搜：打一个字搜一回也是白搜 */
export const justAsks = ({ q, query, talking }: Pick<WaysInput, 'q' | 'query' | 'talking'>) => talking || (!narrowedTo(query) && isAsk(q));

/** 框右边写回车会做什么；busy 是上一句还没答完 */
export function doesText(does: Does, busy: boolean, input: Parameters<typeof enterText>[1]): string {
  if (does === 'fill') return '';
  if (does !== 'ask') return enterText(does, input);
  return busy ? '等待上一句答完' : '交给助手';
}
