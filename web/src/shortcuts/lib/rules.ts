// 哪些键不能用、和谁撞了。
import { actionById, ACTIONS, ADVANCED_KEY, type Action, type ActionId } from './actions';
import { textOf, type Combo } from './combo';

/** 系统占着的：按了轮不到 himind，或者人人都知道它是干什么的 */
const SYSTEM = new Set([
  'cmd+KeyQ', 'cmd+KeyW', 'cmd+KeyH', 'alt+cmd+KeyH', 'cmd+KeyM', 'cmd+Tab', 'shift+cmd+Tab', 'cmd+Backquote', 'cmd+Space', 'ctrl+Space', 'ctrl+cmd+Space', 'alt+cmd+Escape',
  'cmd+KeyX', 'cmd+KeyV', 'shift+cmd+KeyZ', 'shift+cmd+Digit3', 'shift+cmd+Digit4', 'shift+cmd+Digit5', 'ctrl+cmd+KeyF', 'ctrl+cmd+KeyQ', 'shift+cmd+KeyQ',
  'ctrl+ArrowUp', 'ctrl+ArrowDown', 'ctrl+ArrowLeft', 'ctrl+ArrowRight',
]);
/** himind 里固定的：改不了，也不能拿来用 */
const FIXED: Record<string, string> = {
  Escape: '关闭和取消', Tab: '切换焦点', 'shift+Tab': '切换焦点', ArrowUp: '上一条', ArrowDown: '下一条', ArrowLeft: '上一张图片', ArrowRight: '下一张图片', Backspace: '删除文字',
  [ADVANCED_KEY]: '高级设置', 'cmd+KeyO': '添加文件', 'cmd+Equal': '调大图片', 'cmd+Minus': '调小图片', 'cmd+Digit0': '恢复图片默认大小',
};
for (let n = 1; n <= 9; n += 1) FIXED[`cmd+Digit${n}`] = '切换侧栏';
/** 固定的键里留在焦点所在处的：切焦点、删字，还有菜单栏自己接的 ⌘O。别的（↑↓ ← →、Esc、⌘1–9、高级设置、图片的 ⌘+ ⌘- ⌘0）都是窗口里的网页自己接，见 keymap 的 pageOnlyKeys */
const STAYS = new Set(['Tab', 'shift+Tab', 'Backspace', 'cmd+KeyO']);
export const pageFixedKeys = (): Combo[] => Object.keys(FIXED).filter((one) => !STAYS.has(one));

/** 这组键给这个操作行不行；行是 null，不行是一句为什么 */
export function refusal(action: Action, combo: Combo): string | null {
  if (SYSTEM.has(combo)) return `${textOf(combo)} 已被系统占用`;
  if (FIXED[combo]) return `${textOf(combo)} 已固定用于「${FIXED[combo]}」`;
  if (action.scope === 'window' && !/(^|\+)(cmd|ctrl)\+/.test(combo)) return '此操作的快捷键需包含 ⌘ 或 ⌃';
  return null;
}

/** 这组键现在归别的哪个操作 */
export const takenBy = (keymap: Readonly<Record<ActionId, Combo | null>>, id: ActionId, combo: Combo): Action | null => {
  const other = ACTIONS.find((one) => one.id !== id && keymap[one.id] === combo);
  return other ? actionById(other.id) : null;
};
