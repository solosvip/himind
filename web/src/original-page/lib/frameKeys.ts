// 原版框里按的键交不交给窗口（公众号这条线第 03 张：焦点落进框里以后窗口的快捷键收不到）。只给 frame.ts 用，和它一起单独打包，
// 不能引用窗口那边的文件（见 frame.ts 开头）：一组键的写法照键表（shortcuts 模块的 comboOf）抄了一份，两边由 frameKeys.test.ts 对着。
// 交不交只看几样事实（frame.ts 从网页里读），好测：
//   - 外面说归窗口的那几组键（shortcuts 的 pageOnlyKeys）才交，别的留在框里（菜单栏的键由菜单栏接，⌘Q、Tab 照系统的）；
//   - 输入法正在拼字、焦点在能打字的地方不交；焦点在原版的链接上，空格、回车归链接（和窗口里 app 的 listKeys 一样）；
//   - 原版里选着字时 ⌘C 是拷贝那段字，不交（和窗口里 useWindowCommands 一样）。
// 比 listKeys 少两条，是有意的：原版自带的程序不跑，里面的滑块、播放器这些点了也不动，方向键、空格交给窗口才有用；框里也没有 himind 的播放器。

type Press = Pick<KeyboardEvent, 'code' | 'ctrlKey' | 'altKey' | 'shiftKey' | 'metaKey'>;

const MODIFIERS = [
  ['ctrlKey', 'ctrl'],
  ['altKey', 'alt'],
  ['shiftKey', 'shift'],
  ['metaKey', 'cmd'],
] as const;
/** 当成同一颗的：小键盘的回车、向前删的 ⌦ */
const SAME: Record<string, string> = { NumpadEnter: 'Enter', Delete: 'Backspace' };
/** 能按的东西自己认的 */
const PRESS = new Set(['Space', 'Enter']);
const COPY = 'cmd+KeyC';

/** 按下的是哪一组键（修饰键照 ⌃⌥⇧⌘ 的先后，认键的位置）；认不出的键写出来也对不上外面给的，就不交 */
export const frameCombo = (event: Press): string =>
  [...MODIFIERS.filter(([field]) => event[field]).map(([, name]) => name), SAME[event.code] ?? event.code].join('+');

export interface KeyFacts {
  combo: string;
  /** 输入法正在拼字 */
  composing: boolean;
  /** 焦点在能打字的地方 */
  typing: boolean;
  /** 焦点在能按的东西上（链接、按钮） */
  pressable: boolean;
  /** 原版里选着一段字 */
  textSelected: boolean;
}

export function forwards(facts: KeyFacts, wanted: ReadonlySet<string>): boolean {
  if (facts.composing || facts.typing || !wanted.has(facts.combo)) return false;
  if (facts.pressable && PRESS.has(facts.combo)) return false;
  return !(facts.combo === COPY && facts.textSelected);
}

/** 焦点在什么上（照窗口里 listKeys 的认法，原版里只会有这几样） */
export const TYPING = 'input, textarea, select, [contenteditable]:not([contenteditable="false"])';
export const PRESSABLE = 'button, a[href], summary, [role="button"], [role="link"]';
