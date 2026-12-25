// GitHub 首页的底子（GitHub这条线第 11 张）：收着的全部项目一次装进来（几百上千个，找、数、分堆都在窗口里算），连同每个的介绍、话题；
// 输入框里打的字、时间轴上拖的一段也在这里，换到另一个分类还在。一扇窗口一份，几个分类页共用（homeFeed.ts 照各页的条件挑）。
// 后台说哪几个变了就只再要那几个。意思相近的：打开了语义搜索，停下来不打字以后才去问。
import type { Category, HomeFacts, Item, Result, Shell } from '../../bridge';
import { createFeedCore, type FeedCore } from '../../item-list';
import { showToast } from '../../parts';
import { memoryYieldText } from '../../shared';
import type { HomeQuery, Similar } from './derive';
import { createFinder, indexWords, termsOf, type Finder, type Words } from './match';
import { parseAddress } from './link';
import { parseTimeCue } from './timeCue';

const SOURCE = 'github';
/** 后台一次最多给几条 */
const PAGE = 3000;
/** 停多久算打完了 */
export const TYPING_PAUSE = 500;

export interface HomeState {
  facts: ReadonlyMap<number, HomeFacts>;
  categories: readonly Category[];
  query: HomeQuery;
  similar: Similar;
}

export interface HomeData {
  readonly core: FeedCore;
  readonly state: HomeState;
  start(): void;
  stop(): void;
  subscribe(listener: () => void): () => void;
  setQuery(change: Partial<HomeQuery>): void;
  setCategories(list: readonly Category[]): void;
  /** 刚收进来的都看过了，和大家排在一起 */
  shelve(): Promise<void>;
  /** 每个项目写到哪了再问一回（刚选了写介绍的模型） */
  refresh(): void;
  /** 打开了语义搜索没有 */
  setSemantic(on: boolean): void;
  /** 照装着的全部项目找 */
  find: Finder;
}

const BLANK: HomeQuery = { text: '', range: null, weakOpen: false };
const OFF: Similar = { text: '', phase: 'off', ids: [] };

const made = new WeakMap<Shell, HomeData>();
export function homeData(shell: Shell): HomeData {
  const known = made.get(shell);
  if (known) return known;
  const data = createHomeData(shell);
  made.set(shell, data);
  return data;
}

/** Esc：输入框里的字、拖出来的时间都清掉；本来就没有时回 false */
export function clearHome(shell: Shell): boolean {
  const data = made.get(shell);
  if (!data || (!data.state.query.text && !data.state.query.range)) return false;
  data.setQuery(BLANK);
  return true;
}

/** 换成找这句话（点了一个标签）；拖出来的时间去掉 */
export const findInHome = (shell: Shell, text: string) => homeData(shell).setQuery({ ...BLANK, text });

function createHomeData(shell: Shell): HomeData {
  let state: HomeState = { facts: new Map(), categories: [], query: BLANK, similar: OFF };
  const listeners = new Set<() => void>();
  const tell = () => {
    for (const listener of listeners) listener();
  };
  const change = (next: Partial<HomeState>) => {
    state = { ...state, ...next };
    tell();
  };

  let wantAll = false;
  let running = false;
  const wantIds = new Set<number>();
  const core = createFeedCore(shell, { items: [], start: 0, total: 0, counted: true, status: 'loading', held: null }, {
    all() {
      wantAll = true;
      kick();
    },
    ids(ids) {
      for (const id of ids) wantIds.add(id);
      kick();
    },
  });
  core.shared.subscribe(tell);

  function kick() {
    if (!running) void work();
  }
  async function work() {
    running = true;
    while (wantAll || wantIds.size > 0) {
      const ids = [...wantIds];
      wantIds.clear();
      if (!wantAll) await update(ids);
      else {
        wantAll = false;
        await reload();
      }
    }
    running = false;
  }

  async function everything(): Promise<Result<Item[]>> {
    const items: Item[] = [];
    for (;;) {
      const last = items.at(-1);
      const page = await shell.page({ source: SOURCE, limit: PAGE, at: last && { before: last.id } });
      if (!page.ok) return page;
      items.push(...page.value.items);
      if (page.value.items.length < PAGE) return { ok: true, value: items };
    }
  }

  async function reload() {
    const [items, facts] = await Promise.all([everything(), shell.projectHome.read()]);
    // 介绍没要到时照旧摆着项目，只是只能按名字和那句话找
    if (facts.ok) state = { ...state, facts: new Map(facts.value.map((one) => [one.id, one])) };
    if (!items.ok) return core.failed(items);
    core.set({ items: items.value, start: 0, total: items.value.length, counted: true, status: 'ready' });
  }

  async function update(ids: number[]) {
    const [found, facts] = await Promise.all([shell.lookup(ids), shell.projectHome.read(ids)]);
    if (!found.ok) return core.failed(found);
    const asked = new Set(ids);
    const fresh = found.value.filter((item) => item.source === SOURCE && !item.trashed);
    const here = new Set(fresh.map((item) => item.id));
    if (facts.ok) {
      const next = new Map([...state.facts].filter(([id]) => !asked.has(id)));
      for (const one of facts.value) next.set(one.id, one);
      state = { ...state, facts: next };
    }
    // 没有了的、挪进废纸篓的拿掉；正在收起来的先留着（收完由 drop 拿）
    const stays = core.state.items.filter((item) => !asked.has(item.id) || (core.leaving.has(item.id) && !here.has(item.id)));
    const items = [...stays, ...fresh].sort((a, b) => b.savedAt.getTime() - a.savedAt.getTime() || b.id - a.id);
    const heldGone = core.heldId !== null && asked.has(core.heldId) && !here.has(core.heldId) && !core.leaving.has(core.heldId);
    core.set({ ...core.state, items, total: items.length, status: 'ready', held: heldGone ? null : undefined });
  }

  // 找意思相近的
  let semantic = false;
  let timer: ReturnType<typeof setTimeout> | undefined;
  function seek() {
    const { text } = state.query;
    const rest = parseAddress(text) ? '' : parseTimeCue(text, new Date()).rest.trim();
    const wanted = semantic && rest.length >= 2 && termsOf(rest).length ? rest : '';
    if (wanted === state.similar.text) return;
    clearTimeout(timer);
    state = { ...state, similar: wanted ? { text: wanted, phase: 'asking', ids: [] } : OFF };
    if (wanted) timer = setTimeout(() => void ask(wanted), TYPING_PAUSE);
  }
  async function ask(text: string) {
    let result = await shell.semantic({ source: SOURCE, search: { q: text } });
    // 头一回要加载模型：等它好了再拿结果；等的时候又改了字就算了
    while (result.ok && result.value.preparing && state.similar.text === text) {
      result = await shell.semantic({ source: SOURCE, search: { q: text }, wait: true });
    }
    if (result.ok && result.value.paused) showToast(memoryYieldText(result.value.paused), { icon: 'info' });
    if (state.similar.text !== text) return;
    change({ similar: { text, phase: 'done', ids: result.ok ? result.value.items.map((item) => item.id) : [] } });
  }

  // 每个项目能找的字，条目、介绍、分类都没变的不重算
  type Indexed = ReturnType<typeof indexWords>;
  let indexed = new Map<number, { item: Item; facts: HomeFacts | undefined; categories: readonly Category[]; words: Indexed }>();
  let finder: { items: readonly Item[]; facts: HomeState['facts']; categories: readonly Category[]; find: Finder } | null = null;
  const find: Finder = (said) => {
    const { items } = core.state;
    if (finder?.items !== items || finder.facts !== state.facts || finder.categories !== state.categories) {
      const names = new Map(state.categories.map((one) => [one.id, one.name]));
      indexed = new Map(items.map((item) => {
        const facts = state.facts.get(item.id), last = indexed.get(item.id);
        if (last?.item === item && last.facts === facts && last.categories === state.categories) return [item.id, last];
        return [item.id, { item, facts, categories: state.categories, words: indexWords(item.id, wordsOf(item, facts, names)) }];
      }));
      finder = { items, facts: state.facts, categories: state.categories, find: createFinder([...indexed.values()].map((one) => one.words)) };
    }
    return finder.find(said);
  };

  let users = 0;
  return {
    core,
    get state() {
      return state;
    },
    start() {
      users += 1;
      core.shared.start();
    },
    // 换到另一个分类是先停后开：晚一步再停，不把全部项目重要一遍
    stop() {
      users -= 1;
      queueMicrotask(() => {
        if (users === 0) core.shared.stop();
      });
    },
    subscribe(listener) {
      listeners.add(listener);
      return () => listeners.delete(listener);
    },
    setQuery(next) {
      state = { ...state, query: { ...state.query, ...next } };
      seek();
      tell();
    },
    async shelve() {
      const done = await shell.projectHome.shelve();
      if (!done.ok) showToast(done.reason === 'offline' ? '无法连接后台，操作未完成' : done.message, { icon: 'alert' });
    },
    refresh() {
      wantAll = true;
      kick();
    },
    setCategories(list) {
      if (list !== state.categories) change({ categories: list });
    },
    setSemantic(on) {
      if (on === semantic) return;
      semantic = on;
      seek();
      tell();
    },
    find,
  };
}

/** 一个项目能找的字 */
function wordsOf(item: Item, facts: HomeFacts | undefined, categories: ReadonlyMap<number, string>): Words {
  const intro = facts?.intro;
  const some = (text: string | null | undefined) => (text ? [text] : []);
  // 只写「要」的：写上「不用部署」，搜「部署」就会把不用部署的也全找出来
  const usage = intro?.usage && [...intro.usage.forms, ...(intro.usage.selfHost ? ['需自行部署'] : []), ...(intro.usage.needsKey ? ['需填写密钥'] : [])];
  return {
    name: [item.lead],
    line: some(intro?.line ?? item.article?.summary),
    tags: [...new Set([...(intro?.tags ?? []), ...(intro?.tech ?? [])])],
    aliases: intro?.aliases ?? [],
    owner: [item.authorHandle],
    category: item.categories.flatMap((id) => some(categories.get(id))),
    language: some(item.article?.where),
    abilities: intro?.abilities ?? [],
    scenes: intro?.scenes ?? [],
    usage: usage || [],
    topics: facts?.topics ?? [],
    description: some(facts?.description),
    about: some(intro?.about),
  };
}
