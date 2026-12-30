// 用户把框拖到哪了：框的正中离窗口左边或者右边多远（记近的那一边，窗口变宽变窄都跟着它）、框底离窗口底边多远。
// 拖过以后哪一页都停在那儿。没拖过、拖回平常停的地方是 null。下次打开 himind 还在。
import { createStore } from '../../parts';

export interface Moved {
  side: 'left' | 'right';
  x: number;
  bottom: number;
}

const KEY = 'himind.askbar';

/** 框的正中在 middle 那条竖线上 */
export const movedTo = (middle: number, bottom: number, width: number): Moved =>
  middle < width / 2 ? { side: 'left', x: middle, bottom } : { side: 'right', x: width - middle, bottom };

function read(): Moved | null {
  try {
    const { side, x, bottom } = JSON.parse(localStorage.getItem(KEY) ?? 'null') ?? {};
    return (side === 'left' || side === 'right') && Number.isFinite(x) && Number.isFinite(bottom) ? { side, x, bottom } : null;
  } catch {
    return null;
  }
}

export const moved = createStore<Moved | null>(read());

/** 拖完了记下来；拖着的时候只放在手里（moved.set） */
export function keepMoved(to: Moved | null) {
  moved.set(to);
  if (to) localStorage.setItem(KEY, JSON.stringify(to));
  else localStorage.removeItem(KEY);
}
