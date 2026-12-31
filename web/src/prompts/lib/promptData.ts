// 「提示词」那一页的底子（提示词第 02 张）：存着的全部一次装进来（搜、筛、数、分组都在窗口里算），以后后台说哪几条变了就只再要那几条。
// 一扇窗口一份，头一回打开那一页才开始装；离开了照旧跟着变，再回来是现成的。正在来的几条只有收藏的编号，封面、是哪一类照编号去收藏里要，图下好了再要一回。
// 移到废纸篓的另成一份（trash）。用户改了什么，窗口里先改上（patch），不等后台；怎么改在 change.ts。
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
  /** 新存的在前；废纸篓里的不在里面 */
  prompts: readonly Prompt[];
  /** 废纸篓里的，后移进去的在前 */
  trash: readonly Prompt[];
  /** 一类里照先后，「其他」在最后 */
  categories: readonly PromptCategory[];
  coming: readonly ComingItem[];
  stopped: string | null;
  unset: boolean;
  manual: boolean;
  /** 用户关掉了「保存后自动识别提示词」 */
  off: boolean;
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
  /** 这几条重新要来，要到了（没要成也）回话 */
  renew(ids: readonly number[]): Promise<void>;
  retry(): Promise<void>;
  /** 窗口里先改上，不等后台，一条、几条都行；回的是改回去（后台没改成） */
  patch(which: number | readonly number[], change: Partial<Prompt>): () => void;
  /** 分类也是；回的是改回去 */
  shelve(next: (was: readonly PromptCategory[]) => readonly PromptCategory[]): () => void;
}

type DataShell = Pick<WindowShell, 'prompts' | 'subscribe' | 'lookup'>;

const START: PromptsState = {
  status: 'loading', message: null, prompts: [], trash: [], categories: [], coming: [], stopped: null, unset: false, manual: false, off: false,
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
const laterBinned = (a: Prompt, b: Prompt) => b.trashed!.getTime() - a.trashed!.getTime() || newer(a, b);

/** 和手里那份一模一样的照用手里的：墙、侧栏不用跟着重排（窗口里先改上的，后台过一会儿还要再说一遍） */
const kept = <T>(was: T, now: T): T => (JSON.stringify(was) === JSON.stringify(now) ? was : now);
const keptList = <T>(was: readonly T[], now: readonly T[]) => (was.length === now.length && was.every((one, n) => one === now[n]) ? was : now);

export function createPromptData(shell: DataShell): PromptData {
  const store = createStore(START);
  const set = (change: Partial<PromptsState>) => store.set({ ...store.get(), ...change });
  const all = () => [...store.get().prompts, ...store.get().trash];
  /** 外面的和废纸篓里的分开，各排各的 */
  const split = (every: readonly Prompt[]): Pick<PromptsState, 'prompts' | 'trash'> => ({
    prompts: keptList(store.get().prompts, every.filter((one) => !one.trashed).sort(newer)),
    trash: keptList(store.get().trash, every.filter((one) => one.trashed).sort(laterBinned)),
  });
  /** 整份都要；要哪几条；只有在来的动了也要问一回 */
  let whole = false, moved = false, running: Promise<void> | null = null, started = false;
  const ids = new Set<number>();
  /** 在来的那几条收藏长什么样，要过的留着；图还没下好的下回再要 */
  const looks = new Map<number, Pick<ComingItem, 'kind' | 'cover'>>();
  const blank = (item: number) => looks.get(item)?.cover?.src === null;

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
      const { prompts, stopped, unset, manual, off } = reply.value, coming = await dress(reply.value.coming), was = store.get();
      set({
        status: 'ready', message: null, ...(only ? some(only, prompts) : split(prompts)), stopped, unset, manual, off,
        categories: kept(was.categories, reply.value.categories), coming: kept<readonly ComingItem[]>(was.coming, coming),
      });
    }
    running = null;
  }

  /** 只要来这几条的：别的照旧，要了没有的是删掉了 */
  function some(ids: readonly number[], came: readonly Prompt[]) {
    const asked = new Set(ids), had = new Map(all().map((one) => [one.id, one]));
    return split([...all().filter((one) => !asked.has(one.id)), ...came.map((one) => kept(had.get(one.id) ?? one, one))]);
  }

  async function dress(coming: readonly ComingPrompts[]): Promise<ComingItem[]> {
    const fresh = coming.map((one) => one.item).filter((id) => !looks.has(id) || blank(id));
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
      else if (event.type === 'changed' && store.get().coming.some(({ item }) => event.ids?.includes(item) && blank(item))) ask([]);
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
    async renew(ids) {
      ask(ids);
      await running;
    },
    async retry() {
      const done = await shell.prompts.retry();
      if (!done.ok) showToast(done.reason === 'offline' ? '无法连接后台，未能重试' : `未能重试：${done.message}`, { icon: 'alert' });
    },
    patch(which, change) {
      const ids = new Set([which].flat()), was = new Map(all().map((one) => [one.id, one]));
      const put = (next: (id: number) => Partial<Prompt>) => set(split(all().map((one) => (ids.has(one.id) ? { ...one, ...next(one.id) } : one))));
      put(() => change);
      return () => put((id) => Object.fromEntries(Object.keys(change).flatMap((key) => (was.has(id) ? [[key, was.get(id)![key as keyof Prompt]]] : []))));
    },
    shelve(next) {
      const was = store.get().categories;
      set({ categories: next(was) });
      return () => set({ categories: was });
    },
  };
}

function lookOf(item: Item): Pick<ComingItem, 'kind' | 'cover'> {
  const film = item.media.some((one) => one.kind !== 'image') || !!item.video || !!item.note?.video;
  const first = item.media[0], cover = item.note?.cover ?? item.video?.cover ?? (first && { src: first.thumb, width: first.width, height: first.height });
  return { kind: film ? 'video' : cover ? 'image' : 'text', cover: cover ?? null };
}
