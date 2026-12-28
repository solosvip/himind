// 一个会滚的框自己滚到一处：和墙的展开是同一条曲线；回一个能中途停下的函数。减少动态效果时直接到。
import { reducedMotion } from '../../parts';
import { tween } from './tween';

export function slide(box: HTMLElement, to: number): () => void {
  const from = box.scrollTop, end = Math.min(box.scrollHeight - box.clientHeight, Math.max(0, to)), none = () => undefined;
  if (reducedMotion() || Math.abs(end - from) < 1) {
    box.scrollTop = end;
    return none;
  }
  const stop = tween((e) => void (box.scrollTop = from + (end - from) * e), none);
  box.addEventListener('wheel', stop, { once: true, passive: true });
  return () => {
    box.removeEventListener('wheel', stop);
    stop();
  };
}
