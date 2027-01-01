// 展开说过的话时，用户把框拉成了多宽、多高。没拉过的是 null：宽照平常的，高跟着窗口走（place.ts 的 heightOf）。
// 拉过左右两边的连着记下拉完停在哪：收着的那一小条照旧停在它原来的地方。下次打开 himind 还是这么大。
import { createStore } from '../../parts';
import { movedTo, type Moved } from './moved';

export interface Sized {
  width: number | null;
  height: number | null;
  /** 拉到了最高：窗口多高都顶到工具栏底下。拉到最高以前是多高，height 里还留着 */
  full: boolean;
  /** 拉过左右两边以后，框的正中停在哪；bottom 是 null 的照收着的那一条 */
  at: (Omit<Moved, 'bottom'> & { bottom: number | null }) | null;
}

export const PLAIN: Sized = { width: null, height: null, full: false, at: null };
const KEY = 'himind.askbar.size';
const px = (value: unknown) => (typeof value === 'number' && Number.isFinite(value) ? value : null);

function read(): Sized {
  try {
    const { width, height, full, at } = JSON.parse(localStorage.getItem(KEY) ?? 'null') ?? {}, x = px(at?.x);
    return {
      width: px(width), height: px(height), full: full === true,
      at: x !== null && (at.side === 'left' || at.side === 'right') ? { side: at.side, x, bottom: px(at.bottom) } : null,
    };
  } catch {
    return PLAIN;
  }
}

export const sized = createStore<Sized>(read());

/** 拉完了记下来；拉着的时候只放在手里（sized.set） */
export function keepSized(to: Sized) {
  sized.set(to);
  if (to.width === null && to.height === null && !to.full && !to.at) localStorage.removeItem(KEY);
  else localStorage.setItem(KEY, JSON.stringify(to));
}

/** 框的正中在 middle 那条竖线上 */
export function sizedAt(middle: number, width: number, bottom: number | null): Sized['at'] {
  const { side, x } = movedTo(middle, 0, width);
  return { side, x, bottom };
}
