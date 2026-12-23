// 快捷键（待定第 40 张）：全应用只认这一份键表——按键处理照它认，悬停说明、菜单、⌘K 里写的键照它写，设置「快捷键」改的也是它。对外只有这一个入口。
// 窗口的入口接上外框时 startShortcuts。
export { actionById, actionsIn, ADVANCED_KEY, GROUPS, type Action, type ActionId, type Group, type ListAction, type WindowAction } from './lib/actions';
export { comboOf, heldKeys, keysOf, pressing, textOf, type Combo, type KeyPress } from './lib/combo';
export { defaultOf, isChanged, menuKeys, pageOnlyKeys, type Keymap } from './lib/keymap';
export { assignKey, keyText, listActionFor, resetKeys, restoreKeys, startShortcuts, useKeymap, useKeysLoaded, useKeyText, windowActionFor } from './lib/keyStore';
export { refusal, takenBy } from './lib/rules';
