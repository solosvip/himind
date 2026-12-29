// 外文的一条点了「中文」（提示词第 08 张）：还没有中文的叫后台翻，翻着时隔一会儿问一句翻到几成；翻好、名单里也有了才换过去看。
// 离开这一页、换看别的，照旧翻完。没翻成的还看着原文，说一声为什么；翻到一半断了的，翻好的几段后台留着，再点接着翻。
import type { WindowShell } from '../../bridge';
import { createStore } from '../../parts';
import { showTranslateRefused } from '../../translate-flow';
import { promptData, type PromptData } from './promptData';
import { promptView, type ViewStore } from './view';

/** 隔多久问一回翻到几成 */
const ASK_MS = 1000;

export interface Translating {
  /** 正在翻的：提示词的编号 → 翻到几成 */
  get(): ReadonlyMap<number, number>;
  subscribe(listener: () => void): () => void;
  /** 翻这一条，翻好了换过去；正翻着的不再翻一遍。pickModel：没选模型时，提示条上那颗按钮去哪 */
  run(id: number, pickModel: () => void): Promise<void>;
}

type Api = Pick<WindowShell['prompts'], 'translate' | 'translating'>;

const made = new WeakMap<WindowShell['prompts'], Translating>();

export function promptTranslating(shell: WindowShell): Translating {
  const known = made.get(shell.prompts);
  if (known) return known;
  const one = createTranslating(shell.prompts, promptData(shell), promptView(shell));
  made.set(shell.prompts, one);
  return one;
}

export function createTranslating(api: Api, data: Pick<PromptData, 'renew'>, view: Pick<ViewStore, 'look'>): Translating {
  const store = createStore<ReadonlyMap<number, number>>(new Map());
  const set = (id: number, percent: number | null) => {
    const next = new Map(store.get());
    if (percent === null) next.delete(id);
    else next.set(id, percent);
    store.set(next);
  };

  /** 隔一会儿问一句翻到几成；回一个不再问的函数，问的那会儿翻完了的也不再记 */
  function watch(id: number): () => void {
    let on = true;
    const timer = setInterval(() => void api.translating(id).then((now) => {
      if (on && now.ok && now.value > store.get().get(id)!) set(id, now.value);
    }), ASK_MS);
    return () => {
      on = false;
      clearInterval(timer);
    };
  }

  return {
    get: store.get,
    subscribe: store.subscribe,
    async run(id, pickModel) {
      if (store.get().has(id)) return;
      set(id, 0);
      const quit = watch(id), done = await api.translate(id);
      if (done.ok) await data.renew([id]);
      const half = store.get().get(id)! > 0;
      quit();
      set(id, null);
      if (done.ok) view.look(id, 'chinese');
      else showTranslateRefused(done, pickModel, half);
    },
  };
}
