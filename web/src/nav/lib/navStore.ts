// 现在在哪一页、详情开着哪条、能不能前进后退：整扇窗口一份，放在页面外面，侧栏、工具栏、按键、两指横划都叫这里的函数。
// 画面用 useNav() 订阅。怎么记步见 history.ts。
// 整页重开以后落回哪一页（记在 sessionStorage，读不到就回首页）：
// - navReload（第 30 张：从备份还原换上了数据库，列表、侧栏、设置全要重读）先记下要落的那一页再重开，只用一回；
// - 网页进程被系统关掉（内存紧的时候），外框重开网页、地址带 ?reopened（WebController、AppAddress.reopened，待定第 144 张）：
//   这时来不及记，所以每换一页都记一回，重开以后回到原来那一页、设置的同一栏，不跳回首页。
//   sessionStorage 跟着这一个网页走，进程被关、重开时还在（2026-12-14 实测）；平常打开不带 ?reopened，照旧落在首页。
import { useSyncExternalStore } from 'react';
import { SOURCES } from '../../sources';
import { back, follow, forward, go, open, pageKey, returnTo, start, replace, type NavState, type Page, type Trail } from './history';

/** 打开就是来源名单里的第一个来源的全部（这一段只有 X） */
const HOME: Page = { source: SOURCES[0].id, path: [] };

/** navReload 要落的那一页（只用一回） */
const RETURN_KEY = 'himind.nav.return';
/** 现在在哪一页（每换一页记一回，外框重开网页时用） */
const PAGE_KEY = 'himind.nav.page';

/** 开起来到哪一页：navReload 记下的；外框重开的回到原来那一页；都没有就是首页 */
function first(): Page {
  return read(RETURN_KEY, true) ?? (reopened() ? read(PAGE_KEY, false) : null) ?? HOME;
}

/** 这一回是不是外框重开的。读完把地址里的 ?reopened 去掉：不然以后再整页重开（location.reload 照原地址开）也当成外框重开的 */
function reopened(): boolean {
  try {
    const url = new URL(location.href);
    if (!url.searchParams.has('reopened')) return false;
    url.searchParams.delete('reopened');
    history.replaceState(history.state, '', url);
    return true;
  } catch {
    return false;
  }
}

function read(key: string, once: boolean): Page | null {
  try {
    const raw = sessionStorage.getItem(key);
    if (once) sessionStorage.removeItem(key);
    const page: unknown = raw ? JSON.parse(raw) : null;
    if (isPage(page)) return { source: page.source, path: page.path };
  } catch {
    // 存不了、读不了就回首页
  }
  return null;
}

function write(key: string, page: Page) {
  try {
    sessionStorage.setItem(key, JSON.stringify(page));
  } catch {
    // 存不了：重开时落在首页
  }
}

const isPage = (value: unknown): value is Page =>
  typeof value === 'object' && value !== null && typeof (value as Page).source === 'string' && Array.isArray((value as Page).path) && (value as Page).path.every((part) => typeof part === 'string');

let state = start(first());
write(PAGE_KEY, state.page);
const listeners = new Set<() => void>();

const leaving = new Set<(from: Page, to: Page) => void>();

/** 换页以前叫一声：这时画面还是走之前那一页（知识库走进去的过渡在这时拍下它） */
export function navBeforeChange(watch: (from: Page, to: Page) => void) {
  leaving.add(watch);
  return () => void leaving.delete(watch);
}

const crossing = new Set<(to: number) => void>();

/** 同一页里从一条点到相近的另一条、再退回来以前叫一声，带着要打开的那条：这时画面还是走之前那一条（useBrowse 在这时换上动画） */
export function navBeforeTrail(watch: (to: number) => void) {
  crossing.add(watch);
  return () => void crossing.delete(watch);
}

function set(next: NavState | null): boolean {
  if (!next || next === state) return false;
  if (pageKey(next.page) !== pageKey(state.page)) {
    for (const watch of leaving) watch(state.page, next.page);
    write(PAGE_KEY, next.page);
  } else if (next.past !== state.past && next.detail !== null) {
    for (const watch of crossing) watch(next.detail);
  }
  state = next;
  for (const listener of listeners) listener();
  return true;
}

const subscribe = (listener: () => void) => {
  listeners.add(listener);
  return () => {
    listeners.delete(listener);
  };
};
const snapshot = () => state;

export const useNav = () => useSyncExternalStore(subscribe, snapshot);

/** 到一个页面；root：从侧栏切过去的（不出「‹」） */
export const navGo = (page: Page, options: { root?: boolean } = {}) => set(go(state, page, options));
/** 退一步；没有可退的回 false */
export const navReplace = (page: Page) => set(replace(state, page));
export const navBack = () => set(back(state));
export const navForward = () => set(forward(state));
/** 回到那一页（看原文的那一页回主题页） */
export const navReturn = (page: Page) => set(returnTo(state, page));
/** 从开着的一条点到相近的另一条：记一步，「‹」退回来 */
export const navFollow = (trail: Trail) => set(follow(state, trail));
/** 出设置（侧栏顶上的「返回」、Esc）：回到进设置之前那一页；万一没有可退的，回到打开时那一页 */
export const navLeaveSettings = () => navBack() || set(go(state, HOME, { root: true }));
/** 整页重开，开起来落在 page 这一页 */
export function navReload(page: Page) {
  write(RETURN_KEY, page);
  location.reload();
}
/** 在这一页里开一条、换一条；null 是关掉详情 */
export const navOpen = (detail: number | null) => set(open(state, detail));
