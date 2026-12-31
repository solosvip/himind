// 窗口现在铺哪种纸、每种纸调到多少（第 1 段第 37 张工单）：记在后台的设置里（关掉再开还在，跟着资料库备份走）。
// 一开窗口先照上回记在本机网页里的样子画，再问后台要记着的、以后台为准：免得每回打开先闪一下白纸再换成选的纸。
// 在设置里改了马上画上，再存进后台；拖不透明度时每一帧都画，松手才存。没存上（后台没开、回了错）退回后台记着的那样，说为什么。
import { useSyncExternalStore } from 'react';
import type { Settings, SettingsChange, WindowShell } from '../../bridge';
import { DEFAULT_PAPER } from './papers';

export interface PaperState {
  /** 选的纸（名单里的名字；名单里没有的照默认画，见 paperById） */
  paper: string;
  /** 调过的纸各调到多少 */
  alphas: Readonly<Record<string, number>>;
  /** 读到后台记着的了（读到以前设置里的控件点不了） */
  loaded: boolean;
  /** 上回没存上的原因 */
  problem: string | null;
}

/** 本机网页里记的上回的样子（只为打开那一下不闪，丢了也没关系） */
const CACHE = 'himind.paper';

type Saved = Pick<PaperState, 'paper' | 'alphas'>;

function readCache(): Saved | null {
  try {
    const raw: unknown = JSON.parse(localStorage.getItem(CACHE) ?? 'null');
    if (typeof raw !== 'object' || raw === null) return null;
    const { paper, alphas } = raw as Record<string, unknown>;
    if (typeof paper !== 'string' || typeof alphas !== 'object' || alphas === null) return null;
    return { paper, alphas: Object.fromEntries(Object.entries(alphas).filter((entry): entry is [string, number] => typeof entry[1] === 'number')) };
  } catch {
    return null;
  }
}

function writeCache({ paper, alphas }: Saved) {
  try {
    localStorage.setItem(CACHE, JSON.stringify({ paper, alphas }));
  } catch {
    // 存不下（私密模式、存储被关）就下回再闪一下，不影响别的
  }
}

const fromSettings = (settings: Settings): Saved => ({ paper: settings.paper, alphas: settings.paperAlpha });

let saved: Saved = readCache() ?? { paper: DEFAULT_PAPER, alphas: {} };
let state: PaperState = { ...saved, loaded: false, problem: null };
let shell: WindowShell | null = null;
/** 正拖着的那一下（还没松手，不存；后台回话到了也不把它冲掉） */
let dragging: { paper: string; alpha: number } | null = null;
let pending: SettingsChange | null = null;
let saving = false;
const listeners = new Set<() => void>();

function set(next: PaperState) {
  state = next;
  if (!dragging) writeCache(next);
  for (const listener of listeners) listener();
}

/** 后台记着的，加上正拖着的那一下 */
const settled = (problem: string | null): PaperState => ({
  paper: saved.paper,
  alphas: dragging ? { ...saved.alphas, [dragging.paper]: dragging.alpha } : saved.alphas,
  loaded: true,
  problem,
});

async function load() {
  if (!shell) return;
  const result = await shell.settings.read();
  if (!result.ok || pending || saving) return;
  saved = fromSettings(result.value);
  set(settled(null));
}

function save(change: SettingsChange) {
  pending = { ...pending, ...change, ...(change.paperAlpha && { paperAlpha: { ...pending?.paperAlpha, ...change.paperAlpha } }) };
  if (saving || !shell) return;
  const to = shell;
  saving = true;
  void (async () => {
    while (pending) {
      const next = pending;
      pending = null;
      const result = await to.settings.change(next);
      if (result.ok) saved = fromSettings(result.value);
      // 存着的时候又改了：接着存那一回，这回的结果先不画
      if (pending) continue;
      set(result.ok ? settled(null) : settled(result.reason === 'offline' ? '无法连接后台，未能保存' : `保存失败：${result.message}`));
    }
    saving = false;
  })();
}

/** 接上外框：问后台要记着的；后台这会儿没开，等它开了再要；助手替用户换了纸，也是这样再要一回（shell.renew） */
export function startPaper(windowShell: WindowShell): () => void {
  shell = windowShell;
  void load();
  return windowShell.subscribe((event) => {
    if (event.type === 'agent' && event.online) void load();
  });
}

export function choosePaper(paper: string) {
  if (!state.loaded || paper === state.paper) return;
  set({ ...state, paper, problem: null });
  save({ paper });
}

/** 拖不透明度的每一帧：只画，不存 */
export function dragAlpha(paper: string, alpha: number) {
  if (!state.loaded) return;
  dragging = { paper, alpha };
  set({ ...state, alphas: { ...state.alphas, [paper]: alpha }, problem: null });
}

/** 松手、键盘挪一格：定下来，存 */
export function commitAlpha(paper: string, alpha: number) {
  if (!state.loaded) return;
  dragging = null;
  set({ ...state, alphas: { ...state.alphas, [paper]: alpha }, problem: null });
  save({ paperAlpha: { [paper]: alpha } });
}

/** 现在的样子（不在 React 里时读这个） */
export const paperState = (): PaperState => state;

export function usePaperState(): PaperState {
  return useSyncExternalStore((listener) => {
    listeners.add(listener);
    return () => listeners.delete(listener);
  }, paperState);
}
