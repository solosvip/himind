// 设置里的「高级」那一页（待定第 37 张）：放只给少数人用的功能（现在只有导入旧推文），平常藏着，照 macOS 按住 ⌥ 才看得到的老规矩。
// 按 ⌥⌘,、按住 ⌥ 点菜单里的「高级设置」：露出来并直接打开它；记在后台的设置里（advanced），关掉窗口再开还露着。
// 这一页最下面「隐藏高级设置」：收回去，回到设置的第一页。⌘K 里没有它（⌘K 不列设置的各页）。
// 露不露是整个窗口一份：侧栏的分页、地址里写的是哪一页（tabs.ts 的 tabByName）都照它；开窗口和后台又在了的时候问一回后台。
import { useEffect, useSyncExternalStore } from 'react';
import type { WindowShell } from '../../bridge';
import { navGo, SETTINGS } from '../../nav';

/** 「高级」那一页的名字（tabs.ts 里那一行、地址里都用它） */
export const ADVANCED = '高级';

let shown = false;
const listeners = new Set<() => void>();
/** 记下露不露（下面几个都走它；导出只给小测试用） */
export function markAdvanced(on: boolean) {
  if (shown === on) return;
  shown = on;
  for (const listener of listeners) listener();
}
const subscribe = (listener: () => void) => {
  listeners.add(listener);
  return () => void listeners.delete(listener);
};

/** 现在露不露（tabs.ts 照它列） */
export const advancedShown = () => shown;

/** App 叫一次：开窗口时、后台又在了时问后台露不露；变了让叫它的地方重画 */
export function useAdvanced(shell: WindowShell): boolean {
  useEffect(() => {
    const ask = () => void shell.settings.read().then((result) => result.ok && markAdvanced(result.value.advanced));
    ask();
    return shell.subscribe((event) => {
      if (event.type === 'agent' && event.online) ask();
    });
  }, [shell]);
  return useSyncExternalStore(subscribe, advancedShown);
}

/** ⌥⌘,、「高级设置」：露出来、打开它、记进后台 */
export function openAdvanced(shell: WindowShell) {
  markAdvanced(true);
  navGo({ source: SETTINGS, path: [ADVANCED] }, { root: true });
  void shell.settings.change({ advanced: true });
}

/** 「隐藏高级设置」：收回去、回到设置的第一页、记进后台 */
export function hideAdvanced(shell: WindowShell, home: string) {
  markAdvanced(false);
  navGo({ source: SETTINGS, path: [home] }, { root: true });
  void shell.settings.change({ advanced: false });
}
