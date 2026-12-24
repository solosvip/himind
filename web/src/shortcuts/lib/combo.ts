// 一组键：修饰键加一个键。记成一串字（「alt+cmd+KeyS」），修饰键照 ⌃⌥⇧⌘ 的先后写；认键的位置（code），
// 不认打出来的字：中文输入法、别的键盘布局下 ⌘[ 打出来可能是「【」。
export type Combo = string;
export type KeyPress = Pick<KeyboardEvent, 'code' | 'ctrlKey' | 'altKey' | 'shiftKey' | 'metaKey'>;

const MODIFIERS = ['ctrl', 'alt', 'shift', 'cmd'] as const;
const SIGNS: Record<string, string> = { ctrl: '⌃', alt: '⌥', shift: '⇧', cmd: '⌘' };
const NAMES: Record<string, string> = {
  Space: '空格', Enter: '↩', Backspace: '⌫', Escape: 'Esc', Tab: 'Tab',
  ArrowUp: '↑', ArrowDown: '↓', ArrowLeft: '←', ArrowRight: '→', Home: '↖', End: '↘', PageUp: '⇞', PageDown: '⇟',
  Backquote: '`', Minus: '-', Equal: '=', BracketLeft: '[', BracketRight: ']', Backslash: '\\', Semicolon: ';', Quote: "'", Comma: ',', Period: '.', Slash: '/',
};

const held = (event: KeyPress) => ({ ctrl: event.ctrlKey, alt: event.altKey, shift: event.shiftKey, cmd: event.metaKey });
/** 现在按住的修饰键；松开的那一颗不算（有的松开事件里它还记着按住） */
export const heldKeys = (event: KeyPress & Pick<KeyboardEvent, 'type' | 'key'>): string[] =>
  MODIFIERS.filter((one) => held(event)[one] && !(event.type === 'keyup' && KEY_NAMES[event.key] === one)).map((one) => SIGNS[one]!);
const KEY_NAMES: Record<string, string> = { Control: 'ctrl', Alt: 'alt', Shift: 'shift', Meta: 'cmd' };
/** 按下的是一颗修饰键，还没按别的 */
export const pressing = (event: KeyPress) => /^(Control|Alt|Shift|Meta|OS|CapsLock|Fn)/.test(event.code);

/** 存着的一串字是不是一组键（后台记着的可能是以后的写法） */
export function isCombo(text: string): boolean {
  const parts = text.split('+');
  const code = parts.pop()!;
  const order = parts.map((one) => MODIFIERS.indexOf(one as (typeof MODIFIERS)[number]));
  return keyName(code) !== null && !(code in SAME) && order.every((at, n) => at >= 0 && (n === 0 || at > order[n - 1]!));
}

/** 当成同一颗的：小键盘的回车、向前删的 ⌦ */
const SAME: Record<string, string> = { NumpadEnter: 'Enter', Delete: 'Backspace' };

/** 按下的是哪一组键；认不出来的键（媒体键、输入法的键）是 null */
export function comboOf(event: KeyPress): Combo | null {
  const code = SAME[event.code] ?? event.code;
  if (!keyName(code)) return null;
  return [...MODIFIERS.filter((one) => held(event)[one]), code].join('+');
}

function keyName(code: string): string | null {
  const plain = /^(?:Key([A-Z])|Digit(\d)|Numpad(\d)|(F\d{1,2}))$/.exec(code);
  return NAMES[code] ?? (plain ? plain.slice(1).find((one) => one !== undefined)! : null);
}

/** 一颗一颗键上写的字：['⌥', '⌘', 'S']；⇧/ 写「?」，键盘上就是这颗字；⌘= 照 Mac 的写法是「⌘+」 */
export function keysOf(combo: Combo): string[] {
  if (combo === 'shift+Slash') return ['?'];
  if (combo === 'cmd+Equal') return ['⌘', '+'];
  return combo.split('+').map((one) => SIGNS[one] ?? keyName(one) ?? one);
}
/** 连着写：「⌥⌘S」 */
export const textOf = (combo: Combo): string => keysOf(combo).join('');
