// 按住展开着的框的哪一边拉，拉出来多大（纯函数）：拉哪一边就动哪一边，对面那一边不动。
// 上边最高拉到工具栏底下，到了那儿附近就算拉到最高，窗口变高也跟着顶到那儿。双击回到平常那么大。
import type { Place, PlaceInput } from './place';
import { PLAIN, sizedAt, type Sized } from './sized';

export type Edge = 'top' | 'left' | 'right' | 'top-left' | 'top-right';

const between = (low: number, value: number, high: number) => Math.max(low, Math.min(high, value));

/** from 是按下去那一刻框在哪、多大，sized 是那一刻记着的；x、y 是手挪了多少 */
export function pulled(edge: Edge, from: Place, { x, y }: { x: number; y: number }, { sizes, window, moved, sized }: Omit<PlaceInput, 'on'>): Sized {
  let next = sized;
  if (edge.startsWith('top')) {
    const whole = window.height - sizes.top - sizes.bottom, room = window.height - sizes.top - from.bottom;
    const height = between(Math.min(sizes.least.height, room), from.height - Math.round(y), room), full = height > whole - sizes.edge;
    // 挪到过别处的：底边留在按下去那一刻的地方
    const at = next.at ?? (moved && sizedAt(from.left + from.width / 2, window.width, null));
    next = { ...next, full, height: full ? next.height : height, at: at && moved ? { ...at, bottom: from.bottom } : next.at };
  }
  if (edge === 'top') return next;
  const right = from.left + from.width, least = Math.min(sizes.least.width, from.width);
  const a = edge.endsWith('left') ? between(sizes.edge, from.left + Math.round(x), right - least) : from.left;
  const b = edge.endsWith('right') ? between(from.left + least, right + Math.round(x), window.width - sizes.edge) : right;
  return { ...next, width: b - a, at: sizedAt((a + b) / 2, window.width, moved ? from.bottom : null) };
}

/** 双击那一边：上边在平常那么高和最高之间换，左右两边回到平常那么宽，两个角都回去 */
export function restored(edge: Edge, sized: Sized): Sized {
  if (edge === 'left' || edge === 'right') return { ...sized, width: null, at: null };
  if (edge !== 'top') return PLAIN;
  return sized.full || sized.height !== null ? { ...sized, full: false, height: null } : { ...sized, full: true };
}
