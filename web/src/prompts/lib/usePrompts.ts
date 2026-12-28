// 「提示词」那一页几处（大字、工具栏、墙、侧栏）共用的：存着的、现在看哪一类搜什么、照它挑出来的三类各有哪些。挑一回大家用。
import { useEffect, useSyncExternalStore } from 'react';
import { PROMPT_KINDS, type Prompt, type PromptKind, type WindowShell } from '../../bridge';
import { termsOf } from './match';
import { promptData, type PromptData, type PromptsState } from './promptData';
import { choose } from './shelves';
import { promptView, type PromptView, type ViewStore } from './view';

export type Found = Readonly<Record<PromptKind, readonly Prompt[]>>;

/** 只看标星时取消了星的，留在原处，换了搜的、筛的才走 */
export function createFinder(): (state: PromptsState, view: PromptView) => Found {
  let asked = '', stay = new Set<number>();
  let last: { prompts: PromptsState['prompts']; categories: PromptsState['categories']; found: Found } | null = null;
  return ({ prompts, categories }, { q, starred, models }) => {
    const now = JSON.stringify([q, starred, models]);
    if (last && now === asked && last.prompts === prompts && last.categories === categories) return last.found;
    if (now !== asked) stay = new Set();
    asked = now;
    const terms = termsOf(q);
    const of = (kind: PromptKind) => choose(prompts, kind, { terms, starred, model: models[kind] }, categories, stay);
    const found = Object.fromEntries(PROMPT_KINDS.map((kind) => [kind, of(kind)])) as Record<PromptKind, Prompt[]>;
    if (starred) for (const { id } of Object.values(found).flat()) stay.add(id);
    last = { prompts, categories, found };
    return found;
  };
}

const finders = new WeakMap<WindowShell['prompts'], ReturnType<typeof createFinder>>();

export interface Prompts {
  data: PromptData;
  state: PromptsState;
  store: ViewStore;
  view: PromptView;
  found: Found;
}

export function usePrompts(shell: WindowShell): Prompts {
  const data = promptData(shell), store = promptView(shell);
  useEffect(() => data.start(), [data]);
  const state = useSyncExternalStore(data.subscribe, data.get), view = useSyncExternalStore(store.subscribe, store.get);
  let finder = finders.get(shell.prompts);
  if (!finder) finders.set(shell.prompts, (finder = createFinder()));
  return { data, state, store, view, found: finder(state, view) };
}
