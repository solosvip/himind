// 框停在哪、多大（纯函数）：收着是一小条，点进去变宽，上面列着东西时往上长。平常在这一栏底下正中，页面另有讲究的照它的（seat.ts），
// 用户拖过的停在拖到的地方。不管哪种都整个露在窗口里。
import type { Moved } from './moved';
import type { Seat } from './seat';

export interface Sizes {
  /** 收着：宽、高 */
  width: number;
  height: number;
  /** 开着：最宽、打字那一行多高 */
  wide: number;
  tall: number;
  /** 离底边 */
  bottom: number;
  /** 开着时离这一栏两边至少留多少；收着、拖着时离窗口边 */
  margin: number;
  edge: number;
  /** 离窗口顶至少留多少（工具栏） */
  top: number;
  /** 拖回平常那儿这么近就吸回去 */
  snap: number;
}

export interface PlaceInput {
  sizes: Sizes;
  /** 这一栏从哪起、多宽 */
  lane: { left: number; width: number };
  window: { width: number; height: number };
  on: boolean;
  /** 打字那一行上面列着的东西多高 */
  above: number;
  seat: Seat | null;
  moved: Moved | null;
  /** 收着的那一行有话要说：在做哪一步、答了什么 */
  telling?: boolean;
}

export interface Place {
  left: number;
  bottom: number;
  width: number;
  height: number;
  /** 只是一颗圆 */
  round: boolean;
}

/** 收成一颗圆的有话要说时往右展开，少于这么宽写不下几个字，还是一颗圆 */
const FEWEST = 240;

const between = (low: number, value: number, high: number) => Math.max(low, Math.min(high, value));

/** 开着时多宽：上面列着的东西也照它排 */
export const wideOf = ({ sizes, lane }: Pick<PlaceInput, 'sizes' | 'lane'>) => Math.min(sizes.wide, lane.width - sizes.margin * 2);

export function placeOf(input: PlaceInput): Place {
  const { sizes, lane, window, on, above, moved } = input, seat = moved ? null : input.seat;
  const small = !on && seat?.round !== undefined, half = sizes.height / 2;
  // 旁边那一条还在原处，只往没有东西的那一边展开
  const spread = small && input.telling ? Math.min(sizes.width, lane.width - sizes.margin - (seat.x - half)) : 0, round = small && spread < FEWEST;
  const wide = wideOf(input), width = on ? wide : round ? sizes.height : small ? spread : Math.min(sizes.width, wide, seat?.width ?? Infinity);
  const height = on ? sizes.tall + above : sizes.height;
  // 一颗圆的点开以后在旁边那一条的地方展开：它这时让开了
  const home = lane.left + (seat ? (on ? (seat.round ?? seat.x) : small && !round ? seat.x - half + width / 2 : seat.x) : lane.width / 2);
  const middle = !moved ? home : moved.side === 'left' ? moved.x : window.width - moved.x;
  // 开着时不伸到旁边那一栏去；拖过的只管不出窗口
  const [from, to] = on && !moved ? [lane.left + sizes.margin, lane.left + lane.width - sizes.margin] : [sizes.edge, window.width - sizes.edge];
  const left = between(from, middle - width / 2, Math.max(from, to - width));
  const bottom = between(sizes.edge, moved?.bottom ?? seat?.bottom ?? sizes.bottom, Math.max(sizes.edge, window.height - sizes.top - height));
  return { left: Math.round(left), bottom: Math.round(bottom), width: Math.round(width), height: Math.round(height), round };
}

/** 在 to 那儿松手：离这一页本来停的地方很近，就算放回去了 */
export function settled(to: Moved, input: Omit<PlaceInput, 'moved'>): Moved | null {
  const home = placeOf({ ...input, moved: null }), here = placeOf({ ...input, moved: to });
  const dx = here.left + here.width / 2 - (home.left + home.width / 2), dy = here.bottom - home.bottom;
  return Math.abs(dx) < input.sizes.snap && Math.abs(dy) < input.sizes.snap ? null : to;
}
