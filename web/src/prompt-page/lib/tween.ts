// 几样东西要一起一帧一帧动时用（展开的那块变高、底下的让开、滚动量跟着补）：快慢和样式里的 ease-layout 是同一条曲线。
import { tokenMs, tokenText } from '../../parts';

let curve: readonly number[] | null = null;

/** ease-layout 写成一串点：linear(0, .059, …, 1)。走到 t（0 到 1）时是多少 */
function spring(t: number): number {
  curve ??= (tokenText('--ease-layout').match(/-?[\d.]+/g) ?? ['0', '1']).map(Number);
  const at = Math.min(1, Math.max(0, t)) * (curve.length - 1), k = Math.min(curve.length - 2, Math.floor(at));
  return curve[k]! + (curve[k + 1]! - curve[k]!) * (at - k);
}

/** 从 0 走到 1，每一帧叫一次 frame；回一个能中途停下的函数（停了不叫 done） */
export function tween(frame: (e: number) => void, done: () => void): () => void {
  const ms = Math.max(1, tokenMs('--t-layout')), start = performance.now();
  let id = 0;
  const tick = (now: number) => {
    const t = Math.min(1, Math.max(0, (now - start) / ms));
    frame(spring(t));
    if (t < 1) id = requestAnimationFrame(tick);
    else done();
  };
  id = requestAnimationFrame(tick);
  return () => cancelAnimationFrame(id);
}
