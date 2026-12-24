// 列表的按键（DESIGN.md「交互」键盘）：每个操作是什么键照键表（web/src/shortcuts）。固定的只有 ↑↓（卡片墙上按眼睛看到的走，和按时间走的上一条、下一条分开认，第 32 张工单）。
// 图片墙上（wall，图片页第 01 张）多认几个：← → 是前后一张，⌘+ ⌘- ⌘0 调大小；别的列表里这几个键不接，留给浏览器。
// 认键的位置（code），中文输入法正在拼字时不算。
// 焦点在输入框里都不算；在滑块、分段切换、菜单这些自己认方向键的东西上，不带 ⌘ ⌃ 的也都留给它；
// 在按钮、链接、开关这些能按的东西上，空格和 ↩ 留给它（浏览器本来就是按它）；在放着的视频上，视频自己认的键留给它。
// ⌘C 选着字时是拷贝那段字，由 useWindowCommands 让给浏览器。
import { isComposing } from '../../parts';
import { comboOf, listActionFor, type ListAction } from '../../shortcuts';

export type ListKey = Exclude<ListAction, 'help'> | StepKey | WallKey;

/** 换着看：next、prev 按时间（图片墙上的 → ← 也是它们），down、up 是 ↓ ↑（一行一行的列表里和 next、prev 一样，卡片墙上去同一列正下方、正上方那张） */
export type StepKey = 'next' | 'prev' | 'down' | 'up';
export const isStep = (key: ListKey): key is StepKey => key === 'next' || key === 'prev' || key === 'down' || key === 'up';
/** 图片墙调大小 */
export type WallKey = 'larger' | 'smaller' | 'normal';

/** 焦点在什么上：typing 输入框；arrows 自己认方向键的（也能按）；pressable 能按的；player 放着的视频；other 别的（列表、详情的字、窗口本身） */
export type Focus = 'typing' | 'arrows' | 'pressable' | 'player' | 'other';

type Keys = Pick<KeyboardEvent, 'code' | 'key' | 'metaKey' | 'altKey' | 'shiftKey' | 'ctrlKey' | 'isComposing' | 'keyCode'>;

const ARROW_KEYS: Record<string, StepKey> = { ArrowDown: 'down', ArrowUp: 'up' };
/** 图片墙上才认的；⌘+ 按没按着 ⇧ 都算 */
const WALL_KEYS: Record<string, StepKey | WallKey> = {
  ArrowLeft: 'prev', ArrowRight: 'next', 'cmd+Equal': 'larger', 'shift+cmd+Equal': 'larger', 'cmd+Minus': 'smaller', 'cmd+Digit0': 'normal',
};
/** 能按的东西自己认的 */
const PRESS = new Set(['Space', 'Enter']);
/** 放着的视频自己认的（player 模块） */
const PLAYER_KEYS = new Set(['Space', 'ArrowUp', 'ArrowDown', 'ArrowLeft', 'ArrowRight', 'KeyM', 'KeyF']);

export function listKeyFor(event: Keys, focus: Focus, wall = false): ListKey | 'help' | null {
  if (isComposing(event) || event.key === 'Process' || focus === 'typing') return null;
  const combo = comboOf(event);
  if (!combo) return null;
  if (focus === 'arrows' && !event.metaKey && !event.ctrlKey) return null;
  if (focus === 'pressable' && PRESS.has(combo)) return null;
  if (focus === 'player' && PLAYER_KEYS.has(combo)) return null;
  return ARROW_KEYS[combo] ?? (wall ? WALL_KEYS[combo] : undefined) ?? listActionFor(combo);
}

const TYPING = 'input, textarea, select, [contenteditable]:not([contenteditable="false"])';
const ARROWS = '[role="slider"], [role="radio"], [role="radiogroup"], [role="tab"], [role="tablist"], [role="menu"], [role="menuitem"], [role="listbox"], [role="option"]';
const PRESSABLE = 'button, a[href], summary, [role="button"], [role="link"], [role="switch"], [role="checkbox"], [role="separator"][tabindex]';

const PLAYER = '.player[data-keys]';

export function focusOf(target: EventTarget | null): Focus {
  if (!(target instanceof Element)) return 'other';
  if (target.closest(TYPING)) return 'typing';
  if (target.closest(ARROWS)) return 'arrows';
  if (target.closest(PRESSABLE)) return 'pressable';
  if (target.closest(PLAYER)) return 'player';
  return 'other';
}
