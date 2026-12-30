// 照标注改好的几处：头一处不在眼前就滚过去，每一处都亮一下。
import { reducedMotion, scrollParent, tokenPx } from '../../parts';

export function light(rows: readonly number[]) {
  const all = rows.flatMap((id) => [...document.querySelectorAll<HTMLElement>(`[data-edit-spot="${id}"]`)]), [first] = all, pane = first && scrollParent(first);
  if (!first || !pane) return;
  const at = first.getBoundingClientRect(), box = pane.getBoundingClientRect();
  if (at.top < box.top + tokenPx('--tb-band') || at.bottom > box.bottom - tokenPx('--ask-room')) {
    first.scrollIntoView({ block: 'center', behavior: reducedMotion() ? 'auto' : 'smooth' });
  }
  for (const one of all) {
    // 点名改的一条，整条都亮
    const el = one.closest<HTMLElement>('.item-row') ?? one;
    el.addEventListener('animationend', () => delete el.dataset.editLit, { once: true });
    el.dataset.editLit = '';
  }
}
