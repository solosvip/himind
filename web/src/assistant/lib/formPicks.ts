// 摆出来的一屏（FormBlocks.tsx）点了哪几样：换页、收起框、先问它一句再回来，点过的都还在；交出去以前只记在这扇窗口里。
// 动手点过的另记一份（touched）：交出去时后台分得清哪几样是用户自己定的，哪几样是助手摆好、他没动的。
import { useSyncExternalStore } from 'react';
import type { AssistantForm, FormBlock, FormPicks } from '../../bridge';
import { createStore } from '../../parts';

export interface Filled {
  picks: FormPicks;
  touched: readonly string[];
}

/** 一摆出来什么样：收藏照助手勾好的，写进哪一页先是头一页，别的一样都没点（推荐的只写「推荐」） */
function first(block: FormBlock): string[] {
  if (block.kind === 'items') return block.items.filter((one) => one.on).map((one) => one.id);
  return block.kind === 'page' ? [block.pages[0]!.id] : [];
}
export const startOf = (form: AssistantForm): Filled => ({ picks: Object.fromEntries(form.blocks.map((one) => [one.id, first(one)])), touched: [] });

/** 点了 block 里的 id：几样里挑几样的点一下勾上、再点去掉，写进哪一页的换过去 */
export function pressed({ picks, touched }: Filled, block: FormBlock, id: string): Filled {
  const was = picks[block.id] ?? [], key = `${block.id}/${id}`;
  const now = block.kind === 'page' ? [id] : was.includes(id) ? was.filter((one) => one !== id) : [...was, id];
  return { picks: { ...picks, [block.id]: now }, touched: touched.includes(key) ? touched : [...touched, key] };
}

/** 他自己点了几样：框里那颗「已选 2 项」。收藏、写进哪一页是一摆出来就有的，不算 */
export const countOf = (form: AssistantForm, { picks }: Filled) =>
  form.blocks.reduce((sum, { kind, id }) => sum + (kind === 'choices' || kind === 'table' ? (picks[id]?.length ?? 0) : 0), 0);

const QUESTION = /[？?]\s*$|(?:吗|呢|么|没有|是什么|为什么|怎么样)\s*$|^(?:为什么|为啥|什么是|怎么|是不是|有没有|能不能|可不可以|哪|谁|这.{0,4}(?:是什么|什么意思)|how|what|why|who|which|is|are|does|do|can)/i;
/** 摆着一屏的时候打的一句：是问它的先答，不是的跟着点好的一起交出去 */
export const asksBack = (q: string) => QUESTION.test(q.trim());

const kept = createStore<Readonly<Record<number, Filled>>>({});
const none: Filled = { picks: {}, touched: [] };
const starts = new WeakMap<AssistantForm, Filled>();

function filledOf(form: AssistantForm): Filled {
  const now = kept.get()[form.id] ?? starts.get(form) ?? startOf(form);
  starts.set(form, now);
  return now;
}
export const useFilled = (form: AssistantForm | null) => useSyncExternalStore(kept.subscribe, () => (form ? filledOf(form) : none));
export const press = (form: AssistantForm, block: FormBlock, id: string) => kept.set({ ...kept.get(), [form.id]: pressed(filledOf(form), block, id) });
