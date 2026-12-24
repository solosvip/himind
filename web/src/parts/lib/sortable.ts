// 拖动排序（DESIGN.md「交互」分类排序，照新原型 拖动排序.js）：按住那一行直接拖就能换位置，不要把手。侧栏的分类、设置里的拆解方向都用它，
// 浮起来、让开的样子各自的样式表写（.sort-lift、.sort-shift、.sort-settle，拖着时外面那一块有 data-sorting）。
// 按下没挪动（不到 4 像素）就松手，还是「点开」这个分类；拖起来时这一行浮起来跟着手上下走（拖动中的影子），别的行平滑让开；
// 往下拖时看它的下边、往上拖时看它的上边，越过别的行的一半就和它换位。松手落到新位置，Esc 取消（滑回原处）。
// 能排的是写着 data-sort 的那几块（照现在的顺序），只和挨着放在一起的换：子分类放在上一层那一块里面，按住上一层带着它们一起走，按住子分类只在那几个里换；块里写着 data-no-sort 的地方（「⋯」按钮）按下去不排，正在写名字时也不排。
import { useEffect, useRef, type RefObject } from 'react';
import { tokenMs } from './cssToken';

/** 挪多远才算拖起来 */
const START_PX = 4;

export interface SortableOptions {
  onMove(from: number, to: number, key: string): void;
  disabled: boolean;
}

export function useSortable(list: RefObject<HTMLElement | null>, { onMove, disabled }: SortableOptions) {
  const moved = useRef(onMove);
  moved.current = onMove;
  useEffect(() => {
    const root = list.current;
    if (!root || disabled) return;
    const down = (e: PointerEvent) => {
      if (e.button !== 0 || e.metaKey || e.shiftKey || e.ctrlKey || !(e.target instanceof Element)) return;
      const row = e.target.closest<HTMLElement>('[data-sort]');
      if (!row || !root.contains(row) || e.target.closest('[data-no-sort], input')) return;
      const blocks = [...row.parentElement!.children].filter((one): one is HTMLElement => one instanceof HTMLElement && one.dataset.sort !== undefined);
      const i = blocks.indexOf(row);
      if (i < 0) return;
      const x0 = e.clientX;
      const y0 = e.clientY;
      let on = false;
      let j = i;
      let top: number[] = [];
      let slot: number[] = [];

      const begin = () => {
        on = true;
        top = blocks.map((b) => b.getBoundingClientRect().top);
        // 每一块占多高：到下一块的顶为止（行间的空隙也算进去），最后一块就是它自己的高
        slot = blocks.map((b, k) => (k + 1 < blocks.length ? top[k + 1]! - top[k]! : b.getBoundingClientRect().height));
        root.dataset.sorting = '';
        blocks.forEach((b, k) => b.classList.add(k === i ? 'sort-lift' : 'sort-shift'));
        getSelection()?.removeAllRanges();
      };
      // 拖着的那块挪到第 to 块的位置时，它要往下（正）或往上（负）走多少
      const offset = (to: number) => (to > i ? slot.slice(i + 1, to + 1).reduce((a, b) => a + b, 0) : -slot.slice(to, i).reduce((a, b) => a + b, 0));
      const move = (ev: PointerEvent) => {
        if (!on) {
          if (Math.hypot(ev.clientX - x0, ev.clientY - y0) < START_PX) return;
          begin();
        }
        const dy = Math.max(top[0]! - top[i]!, Math.min(ev.clientY - y0, offset(blocks.length - 1)));
        blocks[i]!.style.transform = `translateY(${dy}px)`;
        const y1 = top[i]! + dy;
        const y2 = y1 + slot[i]!;
        j = i;
        for (let k = i + 1; k < blocks.length; k++) if (y2 >= top[k]! + slot[k]! / 2) j = k;
        for (let k = i - 1; k >= 0; k--) if (y1 <= top[k]! + slot[k]! / 2) j = k;
        blocks.forEach((b, k) => {
          if (k === i) return;
          const s = i < j && k > i && k <= j ? -slot[i]! : j < i && k >= j && k < i ? slot[i]! : 0;
          b.style.transform = s ? `translateY(${s}px)` : '';
        });
      };
      const finish = (keep: boolean) => {
        removeEventListener('pointermove', move, true);
        removeEventListener('pointerup', up, true);
        removeEventListener('pointercancel', cancel, true);
        removeEventListener('keydown', esc, true);
        if (!on) return;
        const to = keep ? j : i;
        const lifted = blocks[i]!;
        lifted.classList.replace('sort-lift', 'sort-settle');
        lifted.style.transform = `translateY(${offset(to)}px)`;
        if (!keep) for (const b of blocks) if (b !== lifted) b.style.transform = '';
        // 松手时别让这一下变成「点开」
        const eat = (ev: MouseEvent) => {
          ev.stopPropagation();
          ev.preventDefault();
        };
        addEventListener('click', eat, { capture: true, once: true });
        setTimeout(() => removeEventListener('click', eat, true), 0);
        setTimeout(() => {
          delete root.dataset.sorting;
          blocks.forEach((b) => {
            b.classList.remove('sort-shift', 'sort-settle', 'sort-lift');
            b.style.transform = '';
          });
          if (to !== i) moved.current(i, to, row.dataset.sort!);
        }, tokenMs('--t-control'));
      };
      const up = () => finish(true);
      const cancel = () => finish(false);
      const esc = (ev: KeyboardEvent) => {
        if (ev.key !== 'Escape') return;
        ev.stopPropagation();
        ev.preventDefault();
        finish(false);
      };
      addEventListener('pointermove', move, true);
      addEventListener('pointerup', up, true);
      addEventListener('pointercancel', cancel, true);
      addEventListener('keydown', esc, true);
    };
    root.addEventListener('pointerdown', down);
    return () => root.removeEventListener('pointerdown', down);
  }, [list, disabled]);
}
