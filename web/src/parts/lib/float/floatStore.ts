// 浮起来的东西（菜单、小面板；以后弹出窗口）同一时间只开一个：开新的先关旧的。
// 谁开着放在这里，FloatLayer 照它画；关掉的那个留到淡出画完再拿掉（出现、消失的东西必须动，DESIGN.md「动效」）。
import type { ReactNode } from 'react';
import { createStore } from '../store';
import type { MenuEntry } from './menuModel';

export type MenuAnchor = HTMLElement | { x: number; y: number };

export type OpenMenu = {
  kind: 'menu';
  id: number;
  at: MenuAnchor;
  entries: readonly MenuEntry[];
  align: 'start' | 'end';
  /** 浮在视频上的：深色玻璃，和控制栏一样 */
  tone?: 'dark';
  /** 往上展开，底边让开这一块、右边和它对齐（播放器的控制栏；没有控制栏时是按钮自己） */
  above?: HTMLElement;
  /** 一打开就高亮哪一项（下拉选择打开时停在现在选的那一项上） */
  initial?: number;
  /** 右键点的那一条：菜单开着时它写着 data-context（列表的行照它画一圈强调色的框；不是选中，菜单关掉就没了） */
  target?: HTMLElement;
  /** 贴着谁：打开它的按钮、右键点的那一条（没说是哪条的，照鼠标底下那一样）。它跟着滚走了菜单才收（useShut） */
  anchor: Element | null;
  /** 关掉以后焦点还给谁：按钮打开的还给按钮，右键菜单还给原来有焦点的地方 */
  returnFocus: HTMLElement | null;
};

/** 小面板（DESIGN.md「零件」：放进分类那种，上面搜索框、下面一列）：贴着按钮下方展开，里面画什么由开它的给 */
export type OpenPanel = {
  kind: 'panel';
  id: number;
  at: HTMLElement;
  align: 'start' | 'end';
  /** 读屏软件念的名字 */
  label: string;
  /** 换到别的软件去再回来，还开着（要去浏览器里拷贝链接的） */
  stays?: boolean;
  /** at 不是按钮，是右键点的那一格，x 是点在哪：面板不盖住它，开着时它写着 data-context（画一圈），点它也是关 */
  spot?: { x: number };
  content: (close: () => void) => ReactNode;
  returnFocus: HTMLElement | null;
};

export type OpenFloat = OpenMenu | OpenPanel;

type State = { open: OpenFloat | null; leaving: readonly OpenFloat[] };

const store = createStore<State>({ open: null, leaving: [] });
let nextId = 1;

export const floatStore = { subscribe: store.subscribe, snapshot: store.get };

/** 现在有没有浮起来的东西开着（悬停说明这时不出） */
export const anyOpen = () => store.get().open !== null;

export type MenuOptions = { align?: 'start' | 'end'; initial?: number; target?: HTMLElement; tone?: 'dark'; above?: HTMLElement };

/** 打开一个菜单：at 是按钮（贴着它下方展开）或一个点（右键菜单，从鼠标那一点展开）；打开它的按钮会写上 aria-expanded */
export function openMenu(at: MenuAnchor, entries: readonly MenuEntry[], { align = 'start', initial, target, tone, above }: MenuOptions = {}) {
  // 再点一下打开它的按钮：收起
  const open = store.get().open;
  if (open && at instanceof HTMLElement && open.at === at) {
    closeFloat();
    return;
  }
  const active = document.activeElement instanceof HTMLElement ? document.activeElement : null;
  const returnFocus = at instanceof HTMLElement ? at : active;
  const anchor = at instanceof HTMLElement ? at : (target ?? document.elementFromPoint(at.x, at.y));
  closeFloat({ instant: true });
  store.set({ ...store.get(), open: { kind: 'menu', id: nextId++, at, entries, align, tone, above, initial, target, anchor, returnFocus } });
}

/** 打开一个小面板，贴着 at 下方；再点一下同一颗按钮收起。content 拿到 close，选完了自己关 */
export function openPanel(
  at: HTMLElement,
  content: (close: () => void) => ReactNode,
  { align = 'start', label, stays, spot }: Pick<OpenPanel, 'label' | 'stays' | 'spot'> & { align?: 'start' | 'end' },
) {
  const open = store.get().open;
  if (open && open.at === at) {
    closeFloat();
    return;
  }
  const returnFocus = at.isConnected ? at : document.activeElement instanceof HTMLElement ? document.activeElement : null;
  closeFloat({ instant: true });
  store.set({ ...store.get(), open: { kind: 'panel', id: nextId++, at, align, label, stays, spot, content, returnFocus } });
}

/** 关掉开着的那个；instant：不等淡出（开新的、窗口大小变了）；only：开着的还是这一个才关（等后台回话才关的，这期间可能已经换成别的了） */
export function closeFloat({ instant = false, only }: { instant?: boolean; only?: number } = {}) {
  const { open, leaving } = store.get();
  if (!open || (only !== undefined && open.id !== only)) return;
  store.set({ open: null, leaving: instant ? leaving : [...leaving, open] });
}

/** 淡出画完了，拿掉 */
export function goneMenu(id: number) {
  const { open, leaving } = store.get();
  if (leaving.some((menu) => menu.id === id)) store.set({ open, leaving: leaving.filter((menu) => menu.id !== id) });
}
