// 现在每个操作是什么键：默认的，加上用户在设置「快捷键」里改过的。
import { ACTIONS, actionById, type ActionId, type ListAction, type WindowAction } from './actions';
import { isCombo, textOf, type Combo } from './combo';
import { pageFixedKeys, refusal } from './rules';

/** null：没有快捷键（被别的操作拿走了） */
export type Keymap = Readonly<Record<ActionId, Combo | null>>;
/** 后台记着的：只有改过的，操作 → 键，没有快捷键的写空字 */
export type KeyChanges = Readonly<Record<string, string>>;

export const DEFAULTS = Object.fromEntries(ACTIONS.map((one) => [one.id, one.combo])) as Keymap;
/** 这个操作默认的键 */
export const defaultOf = (id: ActionId): Combo => DEFAULTS[id]!;

/** 改过的照改过的；读不懂的、不许用的当没改过；别的操作改用了的键，默认是它的就没有快捷键了（一个键只归一个操作） */
export function keymapOf(changes: KeyChanges): Keymap {
  const map = {} as Record<ActionId, Combo | null>;
  const used = new Set<Combo>();
  const changed = ACTIONS.filter(({ id }) => {
    const combo = changes[id];
    if (combo === undefined || (combo !== '' && (!isCombo(combo) || refusal(actionById(id), combo) !== null || used.has(combo)))) return false;
    map[id] = combo === '' ? null : combo;
    if (combo) used.add(combo);
    return true;
  });
  for (const { id, combo } of ACTIONS) if (!changed.some((one) => one.id === id)) map[id] = used.has(combo) ? null : combo;
  return map;
}

/** 只留改过的，交给后台记 */
export const changesOf = (keymap: Keymap): KeyChanges =>
  Object.fromEntries(ACTIONS.filter(({ id }) => keymap[id] !== DEFAULTS[id]).map(({ id }) => [id, keymap[id] ?? '']));

/** 给这个操作换成这组键；别的操作正用着的，从它那里拿走 */
export function withKey(keymap: Keymap, id: ActionId, combo: Combo): Keymap {
  const rest = Object.fromEntries(Object.entries(keymap).map(([key, old]) => [key, old === combo ? null : old])) as Keymap;
  return { ...rest, [id]: combo };
}

export const isChanged = (keymap: Keymap, id: ActionId) => keymap[id] !== DEFAULTS[id];

/** 这组键是列表、详情里的哪个操作 */
export const listActionIn = (keymap: Keymap, combo: Combo) => find(keymap, combo, 'list') as ListAction | null;
/** 这组键是窗口（菜单栏）的哪个操作 */
export const windowActionIn = (keymap: Keymap, combo: Combo) => find(keymap, combo, 'window') as WindowAction | null;
const find = (keymap: Keymap, combo: Combo, scope: 'list' | 'window') => ACTIONS.find((one) => one.scope === scope && keymap[one.id] === combo)?.id ?? null;

/**
 * 窗口里的网页自己接、菜单栏不接的键：列表、详情里的操作现在各是什么键（没有快捷键的不算），加上固定的 ↑↓ ← →、Esc、⌘1–9、高级设置、图片的 ⌘+ ⌘- ⌘0。
 * 窗口那一组（menuKeys）菜单栏也接，不在这里。焦点在别的文档里（公众号原版的框）时，照它把这些键交回窗口。
 */
export const pageOnlyKeys = (keymap: Keymap): Combo[] => [
  ...new Set([...ACTIONS.filter((one) => one.scope === 'list').flatMap(({ id }) => (keymap[id] ? [keymap[id]] : [])), ...pageFixedKeys()]),
];

/** 界面上写的键；没有快捷键是 undefined，那里就不写 */
export const textIn = (keymap: Keymap, id: ActionId): string | undefined => (keymap[id] === null ? undefined : textOf(keymap[id]));

/** 菜单栏那几项各是什么键（外框照它改菜单）；没有快捷键的写空字 */
export const menuKeys = (keymap: Keymap): Record<WindowAction, string> =>
  Object.fromEntries(ACTIONS.filter((one) => one.scope === 'window').map(({ id }) => [id, keymap[id] ?? ''])) as Record<WindowAction, string>;
