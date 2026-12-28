// 「提示词」这一页现在看哪一类、搜什么、筛什么、展开着哪条、可替换的地方填了什么：一扇窗口一份，不进前进后退。
// 去看原来那条收藏、再「‹」回来，还是原来的样子；关掉 himind 就没了。侧栏的分类、工具栏、墙都看这一份。
import type { PromptKind, WindowShell } from '../../bridge';
import { createStore } from '../../parts';
import type { Fills } from './fill';
import type { ShelfKey } from './shelves';

/** 要去哪：一组（null 是最上面），或者一条。墙画好了走过去，去过就清掉 */
export type Aim = { shelf: ShelfKey | null } | { prompt: number };

export interface PromptView {
  kind: PromptKind;
  q: string;
  starred: boolean;
  /** 只看哪个模型的：三类各选各的 */
  models: Readonly<Record<PromptKind, string | null>>;
  /** 滚到哪一组了（侧栏亮它）；最上面、没分组时是 null */
  at: ShelfKey | null;
  /** 展开着哪条 */
  open: number | null;
  aim: Aim | null;
  /** 可替换的地方换成了什么：提示词的编号 → 原来的字 → 换上的字 */
  fills: ReadonlyMap<number, Fills>;
}

const ANY = { image: null, video: null, text: null } as const;
/** 什么都不筛 */
const WIDE = { q: '', starred: false, models: ANY };
/** 从头看起 */
const AFRESH = { at: null, open: null };
const START: PromptView = { kind: 'image', ...WIDE, ...AFRESH, aim: null, fills: new Map() };

export interface ViewStore {
  get(): PromptView;
  subscribe(listener: () => void): () => void;
  set(change: Partial<PromptView>): void;
  /** 去一类；写了 shelf 是去那一组，搜着、筛着的先放开。已经在这一类、没写 shelf 的回最上面 */
  go(kind: PromptKind, shelf?: ShelfKey): void;
  /** 去一条，展开它：搜的、筛的都放开 */
  show(kind: PromptKind, prompt: number): void;
  /** 换搜的字、只看标星、只看哪个模型：展开着的收起来 */
  narrow(change: Partial<Pick<PromptView, 'q' | 'starred' | 'models'>>): void;
  /** 搜的、筛的都放开；本来就没有的回 false */
  clear(): boolean;
  /** 把一条里的 raw 换成 to；换回原样、清空了的不记 */
  fill(prompt: number, raw: string, to: string): void;
  /** 一条里换过的全变回原文 */
  unfill(prompt: number): void;
}

const views = new WeakMap<WindowShell['prompts'], ViewStore>();

export function promptView({ prompts }: Pick<WindowShell, 'prompts'>): ViewStore {
  const known = views.get(prompts);
  if (known) return known;
  const made = createView();
  views.set(prompts, made);
  return made;
}

/** 正搜着、筛着这一类 */
export const narrowed = (view: PromptView, kind = view.kind) => view.q.trim() !== '' || view.starred || view.models[kind] !== null;

export function createView(): ViewStore {
  const store = createStore(START);
  const set = (change: Partial<PromptView>) => store.set({ ...store.get(), ...change });
  const refill = (prompt: number, to: Fills) => {
    const fills = new Map(store.get().fills);
    if (Object.keys(to).length) fills.set(prompt, to);
    else fills.delete(prompt);
    set({ fills });
  };
  return {
    get: store.get,
    subscribe: store.subscribe,
    set,
    go(kind, shelf) {
      const view = store.get(), moved = kind !== view.kind;
      set({
        kind,
        aim: moved && shelf === undefined ? null : { shelf: shelf ?? null },
        ...((moved || shelf !== undefined) && AFRESH),
        ...(shelf !== undefined && narrowed(view, kind) && WIDE),
      });
    },
    show: (kind, prompt) => set({ kind, aim: { prompt }, ...AFRESH, ...WIDE }),
    narrow: (change) => set({ ...AFRESH, ...change }),
    clear() {
      const view = store.get();
      if (!view.q && !view.starred && Object.values(view.models).every((one) => one === null)) return false;
      set({ ...AFRESH, ...WIDE });
      return true;
    },
    fill(prompt, raw, to) {
      const { [raw]: _was, ...rest } = store.get().fills.get(prompt) ?? {};
      refill(prompt, to.trim() && to !== raw ? { ...rest, [raw]: to } : rest);
    },
    unfill: (prompt) => refill(prompt, {}),
  };
}
