// 摆出来的一屏（FormBlocks.tsx）点了哪几样：换页、收起框、先问它一句再回来，点过的都还在；交出去以前只记在这扇窗口里。
// 问他的那一件点了哪几样，下面跟着换：摆哪几条收藏、写成哪几页（shownOf）。
// 动手点过的另记一份（touched）：交出去时后台分得清哪几样是用户自己定的，哪几样是助手摆好、他没动的。
import { useSyncExternalStore } from 'react';
import type { AssistantForm, FormBlock, FormPicks } from '../../bridge';
import { createStore } from '../../parts';

export interface Filled {
  picks: FormPicks;
  touched: readonly string[];
}

/** 一摆出来什么样：胶囊、收藏照助手弄好的，问他的那一件一样都没点（推荐的只写「推荐」） */
function first(block: FormBlock): string[] {
  if (block.kind === 'labels') return block.labels.filter((one) => one.on).map((one) => one.id);
  return block.kind === 'items' ? block.items.filter((one) => one.on).map((one) => one.id) : [];
}
export const startOf = (form: AssistantForm): Filled => ({ picks: Object.fromEntries(form.blocks.map((one) => [one.id, first(one)])), touched: [] });

/** 点了 block 里的 id：点一下勾上、再点去掉。「不写」这种的选了它别的都去掉，选了别的它去掉 */
export function pressed({ picks, touched }: Filled, block: FormBlock, id: string): Filled {
  const was = picks[block.id] ?? [], key = `${block.id}/${id}`;
  const lone = block.kind === 'choices' ? block.choices.filter((one) => one.alone).map((one) => one.id) : [];
  const now = was.includes(id) ? was.filter((one) => one !== id) : lone.includes(id) ? [id] : [...was.filter((one) => !lone.includes(one)), id];
  return { picks: { ...picks, [block.id]: now }, touched: touched.includes(key) ? touched : [...touched, key] };
}

const choicesOf = (form: AssistantForm) => form.blocks.flatMap((one) => (one.kind === 'choices' ? one.choices : []));
const picksOf = (form: AssistantForm, { picks }: Filled) => form.blocks.flatMap((one) => (one.kind === 'choices' ? (picks[one.id] ?? []) : []));
/** 他自己点了几样：框里那颗「已选 2 项」。胶囊、收藏是一摆出来就有的，不算 */
export const countOf = (form: AssistantForm, filled: Filled) => picksOf(form, filled).length;

/** 交出去那颗按钮写什么：他点过、打过字的是写；一样都没点的照推荐；只点了「不用写」的是它自己那几个字 */
export function sendOf(form: AssistantForm, filled: Filled, said: string): string {
  const on = picksOf(form, filled);
  return choicesOf(form).find((one) => one.alone && on.includes(one.id))?.alone ?? (on.length || said ? form.send : form.rest);
}

/** 照他点的那几样（没点的照推荐的）该摆出来的：别的收藏、别的页收着，一行都不剩的那一块不画 */
export function shownOf(form: AssistantForm, filled: Filled): FormBlock[] {
  const own = picksOf(form, filled), on = new Set(own.length ? own : choicesOf(form).filter((one) => one.suggested).map((one) => one.id));
  const fits = ({ when }: { when: readonly string[] }) => when.length === 0 || when.some((id) => on.has(id));
  return form.blocks.flatMap((block): FormBlock[] => {
    if (block.kind === 'items') { const items = block.items.filter(fits); return items.length ? [{ ...block, items }] : []; }
    if (block.kind === 'gaps') { const gaps = block.gaps.filter(fits); return gaps.length ? [{ ...block, gaps }] : []; }
    if (block.kind === 'pages') { const pages = block.pages.filter(fits); return pages.length ? [{ ...block, pages }] : []; }
    return [block];
  });
}

/** 交出去的：收着没摆出来的收藏不算勾着 */
export function handed(form: AssistantForm, filled: Filled): Filled {
  const live = new Map(shownOf(form, filled).map((one) => [one.id, one.kind === 'items' ? one.items.map((it) => it.id) : null]));
  return { ...filled, picks: Object.fromEntries(Object.entries(filled.picks).map(([id, on]) => {
    const only = live.get(id);
    return [id, only ? on.filter((one) => only.includes(one)) : live.has(id) ? on : []];
  })) };
}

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
