// 在页上滑过去：点目录、点题目下面那排叶子都走这里。
// 滑的路上要照位置摆东西的（右边的依据）问 restingAt：照滑到的地方摆，不照路过的地方摆。
import { reducedMotion } from '../../parts';
import { clamp } from '../../strands';

const goals = new WeakMap<Element, number>();
/** 滑得再远，这么久也到了（毫秒） */
const LONGEST = 1500;

/** 滑到离顶 top 的地方，交回真停得到的地方：页底不够长时停在页底 */
export function slideTo(view: HTMLElement, top: number): number {
  const goal = clamp(top, 0, view.scrollHeight - view.clientHeight);
  const stop = () => {
    if (goals.get(view) === goal) goals.delete(view);
    view.removeEventListener('scroll', look);
    view.removeEventListener('wheel', stop);
  };
  const look = () => {
    if (Math.abs(view.scrollTop - goal) < 2) stop();
  };
  goals.set(view, goal);
  view.addEventListener('scroll', look, { passive: true });
  // 滑到一半自己动手滚：不再等它滑到
  view.addEventListener('wheel', stop, { passive: true });
  setTimeout(stop, LONGEST);
  view.scrollTo({ top: goal, behavior: reducedMotion() ? 'auto' : 'smooth' });
  return goal;
}

/** 停着就是现在滚到的地方，正滑着就是要滑到的地方 */
export const restingAt = (view: Element): number => goals.get(view) ?? view.scrollTop;
