// 菜单里有什么、键盘怎么在里面走：只算数，不碰页面，好单独测。
import type { IconName } from '../../../icons';

export type MenuEntry =
  | {
      kind?: 'item';
      label: string;
      icon?: IconName;
      /** 打勾的一项（N 选一、开着的选项）；一组里有一项写了它，这一组都留出打勾那一列 */
      checked?: boolean;
      /** N 选一的一组里的一项（下拉选择、排序方式）：读屏软件念成单选；不写是能单独开关的一项 */
      radio?: boolean;
      shortcut?: string;
      danger?: boolean;
      disabled?: boolean;
      /** 同一行右边的短字：有下一级的项写现在选的是什么（装在小胶囊里，不用点开就知道），别的项写个数（「约 18 MB」） */
      value?: string;
      /** 名字下面小一号的一句说明（「开始使用」清单里写做了有什么用）；短的用 value，别换行 */
      detail?: string;
      submenu?: readonly MenuEntry[];
      onSelect?: () => void;
    }
  /** 一行里直接挑的几样（播放速度、清晰度）：不多、字短才用它，挑了菜单不关；几样多的用下一级 */
  | { kind: 'choices'; label: string; options: readonly { label: string; checked: boolean; onSelect: () => void }[] }
  | { kind: 'separator' }
  | { kind: 'heading'; label: string };

export type MenuItemEntry = Extract<MenuEntry, { label: string; kind?: 'item' }>;

export type MenuChoicesEntry = Extract<MenuEntry, { kind: 'choices' }>;

export const isItem = (entry: MenuEntry): entry is MenuItemEntry => entry.kind === undefined || entry.kind === 'item';

/** 能停的项（不含分隔线、小标题、灰掉的；直接挑的那种行也能停）在 entries 里的位置 */
export function stops(entries: readonly MenuEntry[]): number[] {
  return entries.flatMap((entry, i) => (entry.kind === 'choices' || (isItem(entry) && !entry.disabled) ? [i] : []));
}

/** ↑↓ 走一步（头尾接上）；还没高亮的时候，↓ 到第一项、↑ 到最后一项 */
export function step(entries: readonly MenuEntry[], current: number, direction: 1 | -1): number {
  const at = stops(entries);
  if (at.length === 0) return -1;
  const k = at.indexOf(current);
  if (k < 0) return direction > 0 ? at[0]! : at[at.length - 1]!;
  return at[(k + direction + at.length) % at.length]!;
}

export const first = (entries: readonly MenuEntry[]) => stops(entries)[0] ?? -1;
export const last = (entries: readonly MenuEntry[]) => stops(entries).at(-1) ?? -1;

/** 打字跳到这几个字开头的项：一个字从当前项的下一项找起，连着快打几个字时从当前项找起（还在这一项上就不动） */
export function jump(entries: readonly MenuEntry[], current: number, typed: string): number {
  const at = stops(entries);
  if (at.length === 0 || !typed) return current;
  const k = Math.max(0, at.indexOf(current));
  const from = typed.length > 1 ? k : k + (at.includes(current) ? 1 : 0);
  const want = typed.toLowerCase();
  for (let n = 0; n < at.length; n++) {
    const i = at[(from + n) % at.length]!;
    const entry = entries[i];
    if (entry && entry.kind !== 'separator' && entry.label.toLowerCase().startsWith(want)) return i;
  }
  return current;
}

/** 这一组要不要留出打勾那一列 */
export const hasChecks = (entries: readonly MenuEntry[]) => entries.some((entry) => isItem(entry) && entry.checked !== undefined);
