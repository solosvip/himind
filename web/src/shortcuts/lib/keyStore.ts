// 窗口现在用的那份键（待定第 40 张）：改过的记在后台的设置里（关掉再开还在，跟着资料库备份走）。
// 一开窗口先照上回记在本机网页里的用，再问后台要记着的、以后台为准：后台没开时改过的键也管用。
// 在设置里改了马上生效，再存进后台；没存上（后台没开、回了错）退回后台记着的那样，说为什么。
import { useSyncExternalStore } from 'react';
import type { WindowShell } from '../../bridge';
import type { ActionId } from './actions';
import type { Combo } from './combo';
import { changesOf, DEFAULTS, keymapOf, listActionIn, textIn, windowActionIn, withKey, type KeyChanges, type Keymap } from './keymap';

/** 本机网页里记的上回改过的键 */
const CACHE = 'himind.shortcuts';

function readCache(): KeyChanges {
  try {
    const raw: unknown = JSON.parse(localStorage.getItem(CACHE) ?? '{}');
    if (typeof raw !== 'object' || raw === null) return {};
    return Object.fromEntries(Object.entries(raw).filter((entry): entry is [string, string] => typeof entry[1] === 'string'));
  } catch {
    return {};
  }
}
function writeCache(keymap: Keymap) {
  try {
    localStorage.setItem(CACHE, JSON.stringify(changesOf(keymap)));
  } catch {
    // 存不下（私密模式、存储被关）就下回先用默认的，问到后台再换，不影响别的
  }
}

let saved: Keymap = keymapOf(readCache());
let now = saved;
let loaded = false;
let shell: WindowShell | null = null;
let tell: (problem: string) => void = () => {};
let saving = false;
let again = false;
const listeners = new Set<() => void>();

function set(next: Keymap) {
  now = next;
  writeCache(next);
  for (const listener of listeners) listener();
}
function subscribe(listener: () => void) {
  listeners.add(listener);
  return () => void listeners.delete(listener);
}

async function load() {
  const from = shell;
  if (!from) return;
  const result = await from.settings.read();
  if (!result.ok || saving) return;
  saved = keymapOf(result.value.shortcuts);
  loaded = true;
  set(saved);
}

function change(next: Keymap) {
  set(next);
  if (saving) again = true;
  else void save();
}
async function save() {
  const to = shell;
  if (!to) return;
  saving = true;
  do {
    again = false;
    const result = await to.settings.change({ shortcuts: changesOf(now) });
    if (result.ok) saved = keymapOf(result.value.shortcuts);
    // 存着的时候又改了：接着存那一回，这回的结果先不画
    if (again) continue;
    if (!result.ok) {
      set(saved);
      tell(result.reason === 'offline' ? '无法连接后台，未能保存快捷键' : `快捷键保存失败：${result.message}`);
    }
  } while (again);
  saving = false;
}

/** 接上外框：问后台要记着的；后台这会儿没开，等它开了再要。没存上时 onProblem 说一句 */
export function startShortcuts(windowShell: WindowShell, onProblem: (problem: string) => void): () => void {
  shell = windowShell;
  tell = onProblem;
  void load();
  return windowShell.subscribe((event) => {
    if (event.type === 'agent' && event.online && !loaded) void load();
  });
}

/** 给这个操作换成这组键；别的操作正用着的，从它那里拿走 */
export const assignKey = (id: ActionId, combo: Combo) => change(withKey(now, id, combo));
/** 换成这一份（撤销用） */
export const restoreKeys = (keymap: Keymap) => change(keymap);
/** 全部恢复默认；回原来的那一份，好撤销 */
export function resetKeys(): Keymap {
  const old = now;
  change(DEFAULTS);
  return old;
}

export const currentKeymap = (): Keymap => now;
export const useKeymap = (): Keymap => useSyncExternalStore(subscribe, currentKeymap);
/** 读到后台记着的了（读到以前设置里的键点不了） */
export const useKeysLoaded = (): boolean => useSyncExternalStore(subscribe, () => loaded);

export const listActionFor = (combo: Combo) => listActionIn(now, combo);
export const windowActionFor = (combo: Combo) => windowActionIn(now, combo);
/** 界面上写的键（悬停说明、菜单、⌘K）；没有快捷键是 undefined，那里就不写 */
export const keyText = (id: ActionId): string | undefined => textIn(now, id);
/** 组件里用：键改了跟着重画 */
export function useKeyText(): (id: ActionId) => string | undefined {
  const keymap = useKeymap();
  return (id) => textIn(keymap, id);
}
