// 「提示词」这一页现在看哪一类、搜什么、筛什么、展开着哪条、可替换的地方填了什么、外文的看原文还是中文：一扇窗口一份，不进前进后退。
// 去看原来那条收藏、再「‹」回来，还是原来的样子；关掉 himind 就没了。侧栏的分类、工具栏、墙都看这一份。
// 废纸篓（bin，提示词第 06 张）也是这一页，同样的几类、同样的墙，只画里面的；它里面不分组，也没有只看标星、只看哪个模型。
// 合集（提示词第 07 张）摊开着哪几个也在这里：各开各的，换一类、搜起来都收好。
import type { PromptKind, WindowShell } from '../../bridge';
import { createStore } from '../../parts';
import type { Fills } from './fill';
import type { ShelfKey } from './shelves';

/** 要去哪：一组（null 是最上面），一条，或者摊开着的一个合集。墙画好了走过去，去过就清掉 */
export type Aim = { shelf: ShelfKey | null } | { prompt: number } | { bundle: string };

/** 外文的一条看哪份（face.ts） */
export type Face = 'original' | 'chinese';

export interface PromptView {
  kind: PromptKind;
  /** 看的是废纸篓里的 */
  bin: boolean;
  q: string;
  starred: boolean;
  /** 只看哪个模型的：几类各选各的 */
  models: Readonly<Record<PromptKind, string | null>>;
  /** 滚到哪一组了（侧栏亮它）；最上面、没分组时是 null */
  at: ShelfKey | null;
  /** 展开着哪条；文字那一类是正读着哪条，停在合集那一行上时是合集的 key */
  open: number | string | null;
  /** 展开着的是一套时，正看着哪一步；看的是成品自己、换了一条是 null */
  step: number | null;
  /** 摊开着哪几个合集，后摊开的在后 */
  spread: readonly string[];
  aim: Aim | null;
  /** 可替换的地方换成了什么：提示词的编号 → 原文里的字 → 换上的字 */
  fills: ReadonlyMap<number, Fills>;
  /** 自己换过的看哪份，没换过的看原文；q 是换的那会儿搜着什么 */
  faces: ReadonlyMap<number, { face: Face; q: string }>;
}

const ANY = { image: null, video: null, web: null, text: null } as const;
/** 什么都不筛 */
const WIDE = { q: '', starred: false, models: ANY };
/** 从头看起 */
const AFRESH = { at: null, open: null, step: null, spread: [] };
const START: PromptView = { kind: 'image', bin: false, ...WIDE, ...AFRESH, aim: null, fills: new Map(), faces: new Map() };

export interface ViewStore {
  get(): PromptView;
  subscribe(listener: () => void): () => void;
  set(change: Partial<PromptView>): void;
  /** 去一类；写了 shelf 是去那一组，搜着、筛着的先放开。已经在这一类、没写 shelf 的回最上面。在废纸篓里的先出来 */
  go(kind: PromptKind, shelf?: ShelfKey): void;
  /** 点工具栏上的「图片」「视频」「前端」「文字」：换一类，在不在废纸篓里照旧 */
  turn(kind: PromptKind): void;
  /** 去废纸篓，先看里面的哪一类；已经在里面的回最上面 */
  toBin(kind: PromptKind): void;
  /** 去一条，展开它：搜的、筛的都放开。它在合集里的写上是哪个，先摊开 */
  show(kind: PromptKind, prompt: number, bundle?: string | null): void;
  /** 去一个合集，摊开它，不展开里面的 */
  toBundle(kind: PromptKind, bundle: string): void;
  /** 摊开一个合集、收起它；本来就是那样的不动 */
  spread(bundle: string, on: boolean): void;
  /** 换搜的字、只看标星、只看哪个模型：展开着的收起来 */
  narrow(change: Partial<Pick<PromptView, 'q' | 'starred' | 'models'>>): void;
  /** 搜的、筛的都放开；本来就没有的回 false */
  clear(): boolean;
  /** 把一条里的 raw 换成 to；换回原样、清空了的不记 */
  fill(prompt: number, raw: string, to: string): void;
  /** 一条里换过的全变回去 */
  unfill(prompt: number): void;
  /** 换成看哪一份 */
  look(prompt: number, face: Face): void;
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
  const top: Aim = { shelf: null };
  const set = (change: Partial<PromptView>) => {
    const was = store.get(), turned = change.open !== undefined && change.open !== was.open;
    store.set({ ...was, ...(turned && { step: null }), ...change });
  };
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
      const view = store.get(), moved = kind !== view.kind || view.bin;
      set({
        kind,
        bin: false,
        aim: moved && shelf === undefined ? null : { shelf: shelf ?? null },
        // 就在这一类里去另一组：摊开着的合集照旧摊着，不然眼前的一收，要去的地方跟着跑
        ...(moved ? AFRESH : shelf !== undefined && { at: null, open: null }),
        ...((view.bin || (shelf !== undefined && narrowed(view, kind))) && WIDE),
      });
    },
    turn: (kind) => set(kind === store.get().kind ? { aim: top } : { kind, aim: null, ...AFRESH }),
    toBin: (kind) => set(store.get().bin ? { aim: top } : { kind, bin: true, aim: null, ...AFRESH, ...WIDE }),
    show: (kind, prompt, bundle) => set({ kind, bin: false, aim: { prompt }, ...AFRESH, ...WIDE, ...(bundle && { spread: [bundle] }) }),
    toBundle: (kind, bundle) => set({ kind, bin: false, aim: { bundle }, ...AFRESH, ...WIDE, spread: [bundle] }),
    spread(bundle, on) {
      const { spread } = store.get();
      if (spread.includes(bundle) !== on) set({ spread: on ? [...spread, bundle] : spread.filter((one) => one !== bundle) });
    },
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
    look: (prompt, face) => set({ faces: new Map(store.get().faces).set(prompt, { face, q: store.get().q }) }),
  };
}
