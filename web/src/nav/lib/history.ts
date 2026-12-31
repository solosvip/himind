// 前进后退（DESIGN.md「交互」返回）：和浏览器一样，换一个页面记一步（从侧栏切过去也算），同一个列表里换着看哪一条不算。
// 每个页面记着离开时开着哪一条，怎么回来都摆回原样。⌘[ ⌘]、两指横划、工具栏的「‹」都走这里。
// 设置是专门的一页（2026-11-18 用户定）：在设置里换着看哪一页不记步，「返回」一下就回到进设置之前那一页。
// 这里只有纯函数：给一个样子、做一件事，回一个新样子；画面和按键在 navStore 和用它的地方。

import { categorySet } from '../../bridge';

/** 一个页面：哪个来源，来源里的哪一部分（[] 是全部；[TRASH]；[ARCHIVE]；[UNSORTED]；['分类', 编号]；['作者', 账号]）；设置也是一页（SETTINGS） */
export interface Page {
  source: string;
  path: readonly string[];
}

/** 废纸篓那一页在 path 里的写法 */
export const TRASH = '废纸篓';

export const inTrash = (page: Page) => page.path[0] === TRASH;

/** GitHub 的归档那一页在 path 里的写法（GitHub这条线第 14 张） */
export const ARCHIVE = '归档';

export const inArchive = (page: Page) => page.path[0] === ARCHIVE;

/** 一个分类那一页在 path 里的写法：[CATEGORY, 编号]（第 13 张工单） */
export const CATEGORY = '分类';

/** 这一页是哪个分类的（不是分类的页是 null） */
export function categoryOf(page: Page): number | null {
  if (page.path[0] !== CATEGORY || page.path.length !== 2) return null;
  const id = Number(page.path[1]);
  return Number.isInteger(id) && id > 0 ? id : null;
}

export const categoryPage = (source: string, id: number): Page => ({ source, path: [CATEGORY, String(id)] });

/** 尚未归类那一页在 path 里的写法（待定第 31 张）：[UNSORTED]。它不是一个真的分类，是照「一个分类都没进」筛出来的，各来源各算各的 */
export const UNSORTED = '尚未归类';
export const inUnsorted = (page: Page) => page.path[0] === UNSORTED && page.path.length === 1;
export const unsortedPage = (source: string): Page => ({ source, path: [UNSORTED] });

/** 作者那几页在 path 里的写法（第 14 张工单）：作者目录 [AUTHOR]，一个作者的作者页 [AUTHOR, 作者编号] */
export const AUTHOR = '作者';

/** 作者页是哪个作者的；不是作者页是 null */
export function authorOf(page: Page): string | null {
  return page.path[0] === AUTHOR && page.path.length === 2 && page.path[1] ? page.path[1] : null;
}

export const inDirectory = (page: Page) => page.path[0] === AUTHOR && page.path.length === 1;
export const authorPage = (source: string, id: string): Page => ({ source, path: [AUTHOR, id] });
export const directoryPage = (source: string): Page => ({ source, path: [AUTHOR] });

/** 搜索结果那一页在 path 里的写法（第 18 张工单）：[SEARCH, 条件]。条件怎么写是搜索模块的事（search 的 writeQuery），这里只当一串字存着；
 *  换了条件是换了一页（记一步，「‹」退回上一组条件） */
export const SEARCH = '搜索';

export const inSearch = (page: Page) => page.path[0] === SEARCH && page.path.length === 2;
/** 搜索结果页的条件那一串；不是搜索结果页是 null */
export const searchText = (page: Page): string | null => (inSearch(page) ? page.path[1]! : null);
export const searchPage = (source: string, text: string): Page => ({ source, path: [SEARCH, text] });

/** 点侧栏的另一个来源（⌘数字也是）去哪：正在看某个分类、尚未归类、废纸篓时，到新来源的同一个分类、尚未归类、废纸篓（新原型 外壳.js 的 goSource）；
 *  两个来源用的不是同一套分类（图片、GitHub 各有自己的，图片页第 02 张）时没有同一个分类，到新来源的全部；
 *  别的（作者页这种只属于一个来源的）到新来源的全部。点的就是正在看的来源：回到它的全部 */
export function sourcePage(current: Page, source: string): Page {
  const elsewhere = current.source !== source && ![SETTINGS, KB, PROMPTS, ASSISTANT].includes(current.source);
  const sameCategory = categoryOf(current) !== null && categorySet(current.source) === categorySet(source);
  const keep = elsewhere && (sameCategory || inUnsorted(current) || (inTrash(current) && current.path.length === 1));
  return { source, path: keep ? current.path : [] };
}

/** 设置不是哪个来源，自己算一页：{ source: SETTINGS, path: [第几页的名字] }（第 21 张工单） */
export const SETTINGS = '设置';

export const inSettings = (page: Page) => page.source === SETTINGS;

/** 收件箱也不是哪个来源，自己算一页（公众号这条线第 09 张）：{ source: INBOX, path: [] } */
export const INBOX = '收件箱';

export const inInbox = (page: Page) => page.source === INBOX;
export const inboxPage = (): Page => ({ source: INBOX, path: [] });

/** 知识库也不是哪个来源，自己算一页：{ source: KB, path: [] 知识树 | ['node', 编号] 一个主干、分支、下级分支 }。 */
export const KB = '知识库';

export const inKb = (page: Page) => page.source === KB;
export const kbPage = (path: readonly string[] = []): Page => ({ source: KB, path });

/** 看一条收藏的原文那一页：[ORIGINAL, 收藏的 key, 从哪个主题看的]；没长到树上的收藏没有主题 */
export const ORIGINAL = 'original';
export const originalPage = (key: string, topic?: string): Page => kbPage([ORIGINAL, key, ...(topic ? [topic] : [])]);
/** 知识库的这一页说的是哪个主题：主题页，和从它点进去看的原文 */
export const topicAt = ([kind, id, topic]: readonly string[]): string | undefined => (kind === 'topic' ? id : kind === ORIGINAL ? topic : undefined);

/** 提示词也自己算一页：看哪一类、搜什么不进前进后退（prompts 的 promptView 记着） */
export const PROMPTS = '提示词';

export const inPrompts = (page: Page) => page.source === PROMPTS;
export const promptsPage = (): Page => ({ source: PROMPTS, path: [] });

/** 助手也自己算一页：{ source: ASSISTANT, path: [] } 是写过的报告，[REPORT, 编号] 是其中一份，[EDIT] 是改过的全部、[EDIT, 编号] 是其中一批，
 *  [CHECK] 是每日检查，[BIN] 是报告的废纸篓（和各来源的 TRASH 不是一回事，不叫一个名字） */
export const ASSISTANT = '助手';
const REPORT = '报告', EDIT = '改动', BIN = '报告废纸篓';
/** 每天把新存的看一遍，像是不对的列成的那张单子 */
export const CHECK = '每日检查';

export const inAssistant = (page: Page) => page.source === ASSISTANT;
export const assistantPage = (): Page => ({ source: ASSISTANT, path: [] });
export const reportPage = (id: number): Page => ({ source: ASSISTANT, path: [REPORT, String(id)] });
export const editPage = (id: number): Page => ({ source: ASSISTANT, path: [EDIT, String(id)] });

export const editsPage = (): Page => ({ source: ASSISTANT, path: [EDIT] });
export const binPage = (): Page => ({ source: ASSISTANT, path: [BIN] });
export const checkPage = (): Page => ({ source: ASSISTANT, path: [CHECK] });
export const inCheck = (page: Page) => inAssistant(page) && page.path[0] === CHECK;
export const inEdits = (page: Page) => inAssistant(page) && page.path[0] === EDIT && page.path.length === 1;
export const inBin = (page: Page) => inAssistant(page) && page.path[0] === BIN;

const partOf = (page: Page, kind: string): number | null => {
  if (!inAssistant(page) || page.path[0] !== kind) return null;
  const id = Number(page.path[1]);
  return Number.isInteger(id) && id > 0 ? id : null;
};
/** 这一页是哪一份报告、哪一批改动；不是的是 null */
export const reportOf = (page: Page) => partOf(page, REPORT);
export const editOf = (page: Page) => partOf(page, EDIT);

/** 从开着的一条点到了别的一条（GitHub 的相近的项目）：从哪条、到哪条。name 写在「返回 …」里 */
export interface Trail {
  from: { id: number; name: string };
  to: number;
}

/** trail 是同一页里从一条点到另一条的那一步；平常换一页的没有 */
interface Step {
  page: Page;
  deep: boolean;
  trail?: Trail;
}

export interface NavState {
  page: Page;
  /** 详情里开着哪一条（没开是 null） */
  detail: number | null;
  /** 从内容里点进来的（点作者、#分类……）：工具栏最左边出「‹」。从侧栏切过来的不出（侧栏是最上一层） */
  deep: boolean;
  /** 「‹」退回到哪一页（没有可退的是 null） */
  backTo: Page | null;
  /** 「‹」退回到同一页里的哪一条（最近一步是从那条点过来的）；最近一步是换页、没有可退的是 null */
  trail: Trail | null;
  past: readonly Step[];
  ahead: readonly Step[];
  /** 每个页面离开时开着哪一条 */
  memory: ReadonlyMap<string, number | null>;
  /** 这一页是第一次来、还没说定开不开哪一条：进列表自动打开第一条只在这时做（DESIGN.md「交互」）。开一条、关上都算说定了 */
  fresh: boolean;
}

const MAX_STEPS = 200;

export const pageKey = (page: Page) => [page.source, ...page.path].join('/');
export const samePage = (a: Page, b: Page) => pageKey(a) === pageKey(b);

export function start(page: Page): NavState {
  return { page, detail: null, deep: false, backTo: null, trail: null, past: [], ahead: [], memory: new Map(), fresh: true };
}

/** 到一个页面。root：从侧栏切过去的 */
export function go(state: NavState, page: Page, { root = false }: { root?: boolean }): NavState {
  if (samePage(state.page, page)) return state;
  if (inSettings(state.page) && inSettings(page)) return { ...state, page };
  const past = [...state.past, here(state)].slice(-MAX_STEPS);
  return arrive(state, page, !root, past, []);
}

/** 这一页没了（主题被合并掉了）：原地换成别的页，不记步 */
export function replace(state: NavState, page: Page): NavState {
  return samePage(state.page, page) ? state : arrive(state, page, state.deep, state.past, state.ahead);
}

export function back(state: NavState): NavState | null {
  const to = state.past.at(-1);
  if (!to) return null;
  return arrive(state, to.page, to.deep, state.past.slice(0, -1), [...state.ahead, { ...here(state), trail: to.trail }], to.trail?.from.id);
}

export function forward(state: NavState): NavState | null {
  const to = state.ahead.at(-1);
  if (!to) return null;
  return arrive(state, to.page, to.deep, [...state.past, { ...here(state), trail: to.trail }], state.ahead.slice(0, -1), to.trail?.to);
}

/** 从开着的一条点到相近的另一条：还在这一页，列表不动，记一步（在列表里换着看不记） */
export function follow(state: NavState, trail: Trail): NavState {
  return arrive(state, state.page, state.deep, [...state.past, { ...here(state), trail }].slice(-MAX_STEPS), [], trail.to);
}

/** 回到 page：上一步就是它的退回去，不多记一步；不是的走过去 */
export function returnTo(state: NavState, page: Page): NavState {
  const last = state.past.at(-1);
  return last && samePage(last.page, page) ? back(state)! : go(state, page, {});
}

export const canGo = (state: NavState, dir: 'back' | 'forward') => (dir === 'back' ? state.past : state.ahead).length > 0;

/** 在这一页里开一条、换一条、关掉（id 是 null）：不记步。新来的页面没开就说不开，也是 open(null) */
export function open(state: NavState, detail: number | null): NavState {
  return detail === state.detail && !state.fresh ? state : { ...state, detail, fresh: false };
}

const here = (state: NavState): Step => ({ page: state.page, deep: state.deep });

/** opens：到了打开哪一条；不写就照那一页离开时开着的 */
function arrive(state: NavState, page: Page, deep: boolean, past: readonly Step[], ahead: readonly Step[], opens?: number): NavState {
  const memory = new Map(state.memory).set(pageKey(state.page), state.detail);
  const key = pageKey(page);
  const last = past.at(-1);
  return {
    ...{ page, detail: opens ?? memory.get(key) ?? null, deep, past, ahead, memory },
    ...{ backTo: last?.page ?? null, trail: last?.trail ?? null, fresh: opens === undefined && !memory.has(key) },
  };
}
