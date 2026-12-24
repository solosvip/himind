// 最近更新点中一回以后的那一幕放到几成：线先从那一条落进土里，再顺着长到叶子，叶子亮起来。开了「减弱动态效果」直接摆好。
import { reducedMotion, tokenMs } from '../../parts';
import { clamp } from '../../strands';

/** at 起到现在放到几成（0 到 1） */
export function playedSince(at: number): number {
  const ms = tokenMs('--t-grow');
  return reducedMotion() || !(ms > 0) ? 1 : clamp((performance.now() - at) / ms, 0, 1);
}

/** 在第几成到第几成之间出来的那一样，这时候出来了几成 */
export function ramp(t: number, from: number, to: number): number {
  const part = clamp((t - from) / (to - from), 0, 1);
  return part * part * (3 - 2 * part);
}

/** 一帧帧画到放完；回收手的那一个 */
export function playFrom(at: number, draw: (t: number) => void): () => void {
  let frame = 0;
  const step = () => {
    const t = playedSince(at);
    draw(t);
    if (t < 1) frame = requestAnimationFrame(step);
  };
  step();
  return () => cancelAnimationFrame(frame);
}
