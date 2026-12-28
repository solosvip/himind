// 能读字的地方（收藏的详情、提示词的全文）点右键出什么（待定第 48 张，2026-11-28 用户定）：选中的字上、链接上、能打字的地方照旧出系统的
// （拷贝、查询、打开链接……）；别的地方出这一条的菜单（和它的「更多」、列表里的右键是同一份）。详情里图上、视频上最前面多几项
// （看大图、存原尺寸图片、下载视频：那些零件自己经 addContextEntries 加上，这里取出来）。
// 「点在选中的字上」照按下鼠标那一刻判：macOS 上右键时浏览器先把点到的那个词选上再出菜单，到出菜单时再看，点在哪个字上都像选中了字。
// 出这一条的菜单时，选中的字还原成按下之前那样（不然菜单开着，后面多一个灰着的词）。
import { useRef, type MouseEvent } from 'react';
import { contextEntries } from './contextEntries';
import type { MenuEntry } from './menuModel';

export type Box = Pick<DOMRect, 'left' | 'top' | 'right' | 'bottom'>;

/** 点的那一点落没落在这几块（选中的字一行一块）里 */
export function insideBoxes(boxes: Iterable<Box>, x: number, y: number): boolean {
  for (const box of boxes) if (x >= box.left && x <= box.right && y >= box.top && y <= box.bottom) return true;
  return false;
}

/** 点在这些上照旧出系统的：链接、输入框、能编辑的 */
const SYSTEM = 'a[href], input, textarea, select, [contenteditable]:not([contenteditable="false"])';
const systemWanted = (target: EventTarget | null) => target instanceof Element && target.closest(SYSTEM) !== null;

type Pressed = { inSelection: boolean; ranges: Range[] };

function snapshot(x: number, y: number): Pressed {
  const selection = getSelection();
  if (!selection) return { inSelection: false, ranges: [] };
  const ranges = Array.from({ length: selection.rangeCount }, (_, n) => selection.getRangeAt(n).cloneRange());
  return { inSelection: !selection.isCollapsed && ranges.some((range) => insideBoxes(range.getClientRects(), x, y)), ranges };
}

function restore(ranges: readonly Range[]) {
  const selection = getSelection();
  if (!selection) return;
  selection.removeAllRanges();
  for (const range of ranges) selection.addRange(range);
}

type Open = (at: { x: number; y: number }, extra: readonly MenuEntry[], target: Element) => void;

/** 接在装着字的那一块上：open 出这一条的菜单，extra 是图、视频上多的那几项（放最前面）；on：点在这儿出不出，不写哪儿都出 */
export function useContextMenu(open: Open, on: (target: Element) => boolean = () => true) {
  const pressed = useRef<Pressed | null>(null);
  return {
    onMouseDown(event: MouseEvent<HTMLElement>) {
      // 右键、按着 Control 点（Mac 的右键）才记；左键点了以后再用键盘叫出菜单，照那一刻的选中判
      pressed.current = event.button === 2 || event.ctrlKey ? snapshot(event.clientX, event.clientY) : null;
    },
    onContextMenu(event: MouseEvent<HTMLElement>) {
      const before = pressed.current ?? snapshot(event.clientX, event.clientY);
      pressed.current = null;
      const target = event.target as Element;
      if (event.defaultPrevented || before.inSelection || systemWanted(target) || !on(target)) return;
      event.preventDefault();
      restore(before.ranges);
      open({ x: event.clientX, y: event.clientY }, contextEntries(event), target);
    },
  };
}
