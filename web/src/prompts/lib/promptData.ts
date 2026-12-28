// 「提示词」那一页的底子（提示词第 02 张）：存着的全部一次装进来（搜、筛、数、分组都在窗口里算），以后后台说哪几条变了就只再要那几条。
// 一扇窗口一份，头一回打开那一页才开始装；离开了照旧跟着变，再回来是现成的。正在来的几条只有收藏的编号，封面、是哪一类照编号去收藏里要。
import type { ComingPrompts, Item, Prompt, PromptCategory, PromptKind, WindowShell } from '../../bridge';
import { createStore, showToast } from '../../parts';

export interface ComingItem extends ComingPrompts {
  /** 猜它是哪一类：有视频的先当视频，有图的当图片，别的当文字；整理好了落到真的那一类 */
  kind: PromptKind;
  cover: { src: string | null; width: number; height: number } | null;
}

export interface PromptsState {
  status: 'loading' | 'ready' | 'offline' | 'failed';
  message: string | null;
  /** 新存的在前 */
  prompts: readonly Prompt[];
  categories: readonly PromptCategory[];
  coming: readonly ComingItem[];
  stopped: string | null;
  unset: boolean;
  manual: boolean;
}

export interface PromptData {
  get(): PromptsState;
  subscribe(listener: () => void): () => void;
  /** 开始装、跟着变；叫几回都一样 */
  start(): void;
  /** 从这几条收藏里来的，照收藏的先后、原文的先后；还没装好的等装好 */
  from(items: readonly number[]): Promise<Prompt[]>;
  /** 整份重新要来（没要到时点「重试」） */
  again(): void;
  star(id: number, starred: boolean): Promise<void>;
  retry(): Promise<void>;
}

type DataShell = Pick<WindowShell, 'prompts' | 'subscribe' | 'lookup'>;

const START: PromptsState = {
  status: 'loading', message: null, prompts: [], categories: [], coming: [], stopped: null, unset: false, manual: false,
};
const made = new WeakMap<WindowShell['prompts'], PromptData>();

export function promptData(shell: DataShell): PromptData {
  const known = made.get(shell.prompts);
  if (known) return known;
  const data = createPromptData(shell);
  made.set(shell.prompts, data);
  return data;
}

/** 新存的在前；一条收藏里的几条照原文的先后（和后台排的一样） */
const newer = (a: Prompt, b: Prompt) => b.saved.getTime() - a.saved.getTime() || (b.item ?? 0) - (a.item ?? 0) || a.id - b.id;

export function createPromptData(shell: DataShell): PromptData {
  const store = createStore(START);
  const set = (change: Partial<PromptsState>) => store.set({ ...store.get(), ...change });
  /** 整份都要；要哪几条；只有在来的动了也要问一回 */
  let whole = false, moved = false, running: Promise<void> | null = null, started = false;
  const ids = new Set<number>();
  /** 在来的那几条收藏长什么样，要过的留着 */
  const looks = new Map<number, Pick<ComingItem, 'kind' | 'cover'>>();

  function ask(which: readonly number[] | null) {
    if (which) for (const id of which) ids.add(id);
    else whole = true;
    moved = true;
    running ??= work();
  }

  async function work() {
    while (moved) {
      const only = whole ? null : [...ids];
      whole = moved = false;
      ids.clear();
      const reply = await shell.prompts.list(only ?? undefined);
      if (!reply.ok) {
        // 要来过的照旧摆着（后台没开另有一行说）。漏了哪几条说不清了：下回再问就整份要
        whole = true;
        if (store.get().status !== 'ready') set({ status: reply.reason === 'offline' ? 'offline' : 'failed', message: reply.message });
        continue;
      }
      const { prompts, categories, stopped, unset, manual } = reply.value, asked = new Set(only);
      const coming = await dress(reply.value.coming), before = store.get().prompts;
      const next = only ? (only.length ? [...before.filter((one) => !asked.has(one.id)), ...prompts].sort(newer) : before) : prompts;
      set({ status: 'ready', message: null, prompts: next, categories, coming, stopped, unset, manual });
    }
    running = null;
  }

  async function dress(coming: readonly ComingPrompts[]): Promise<ComingItem[]> {
    const fresh = coming.map((one) => one.item).filter((id) => !looks.has(id));
    if (fresh.length) {
      const found = await shell.lookup(fresh);
      if (found.ok) for (const item of found.value) looks.set(item.id, lookOf(item));
    }
    return coming.map((one) => ({ ...one, ...(looks.get(one.item) ?? { kind: 'text', cover: null }) }));
  }

  function start() {
    if (started) return;
    started = true;
    shell.subscribe((event) => {
      if (event.type === 'prompts') ask(event.ids);
      else if ((event.type === 'agent' && event.online) || (event.type === 'changed' && event.ids === null)) ask(null);
    });
    ask(null);
  }

  return {
    get: store.get,
    subscribe: store.subscribe,
    start,
    async from(items) {
      start();
      await running;
      return items.flatMap((item) => store.get().prompts.filter((one) => one.item === item));
    },
    again: () => ask(null),
    async star(id, starred) {
      const mark = (on: boolean) => set({ prompts: store.get().prompts.map((one) => (one.id === id ? { ...one, starred: on } : one)) });
      mark(starred);
      const done = await shell.prompts.star(id, starred);
      if (done.ok) return;
      mark(!starred);
      showToast(done.reason === 'offline' ? '无法连接后台，操作未完成' : done.message, { icon: 'alert' });
    },
    async retry() {
      const done = await shell.prompts.retry();
      if (!done.ok) showToast(done.reason === 'offline' ? '无法连接后台，未能重试' : `未能重试：${done.message}`, { icon: 'alert' });
    },
  };
}

function lookOf(item: Item): Pick<ComingItem, 'kind' | 'cover'> {
  const film = item.media.some((one) => one.kind !== 'image') || !!item.video || !!item.note?.video;
  const first = item.media[0], cover = item.note?.cover ?? item.video?.cover ?? (first && { src: first.thumb, width: first.width, height: first.height });
  return { kind: film ? 'video' : cover ? 'image' : 'text', cover: cover ?? null };
}
