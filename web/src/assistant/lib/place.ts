// 框停在哪、多大（纯函数）：收着是一小条，点进去变宽，上面列着东西时往上长；展开说过的话时照用户拉的那么大（sized.ts、pull.ts）。
// 平常在这一栏底下正中，页面另有讲究的照它的（seat.ts），用户拖过的停在拖到的地方。不管哪种都整个露在窗口里。
import type { Moved } from './moved';
import type { Seat } from './seat';
import type { Sized } from './sized';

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
  /** 离窗口顶至少留多少：工具栏底下再空一点 */
  top: number;
  /** 拖回平常那儿这么近就吸回去 */
  snap: number;
  /** 展开说过的话时：最窄、最矮；没拉过的最高占工具栏底下那一截的几成 */
  least: { width: number; height: number };
  share: number;
}

export interface PlaceInput {
  sizes: Sizes;
  /** 这一栏从哪起、多宽 */
  lane: { left: number; width: number };
  window: { width: number; height: number };
  on: boolean;
  /** 展开着说过的话：照用户拉的那么大 */
  talk: boolean;
  sized: Sized;
  /** 打字那一行上面列着的东西多高 */
  above: number;
  seat: Seat | null;
  moved: Moved | null;
  /** 收着的那一行有话要说：在做哪一步、答了什么 */
  telling?: boolean;
  /** 它说完了，底下摆着他可能会回的几句：没拉过的也能高到工具栏底下，少滚一点 */
  tall?: boolean;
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

/** 开着时多宽：上面列着的东西也照它排。拉过的能比这一栏宽，只管不出窗口 */
export function wideOf({ sizes, lane, window, talk, sized }: Pick<PlaceInput, 'sizes' | 'lane' | 'window' | 'talk' | 'sized'>): number {
  const most = window.width - sizes.edge * 2;
  if (talk && sized.width !== null) return between(Math.min(sizes.least.width, most), sized.width, most);
  return Math.min(sizes.wide, lane.width - sizes.margin * 2);
}

/** 展开说过的话时多高：拉过的就那么高（fixed）；没拉过的照说过的话长，长到 most 为止。最高是从工具栏底下到平常离底边那么多 */
export function heightOf({ sizes, window, sized, tall }: Pick<PlaceInput, 'sizes' | 'window' | 'sized' | 'tall'>): { fixed: number | null; most: number } {
  const whole = window.height - sizes.top - sizes.bottom, low = Math.min(sizes.least.height, whole);
  if (sized.full) return { fixed: whole, most: whole };
  if (sized.height !== null) return { fixed: between(low, sized.height, whole), most: whole };
  return { fixed: null, most: tall ? whole : between(low, Math.round(whole * sizes.share), whole) };
}

export function placeOf(input: PlaceInput): Place {
  const { sizes, lane, window, on, above, moved } = input, seat = moved ? null : input.seat;
  const open = on && input.talk, own = open ? input.sized.at : null;
  const small = !on && seat?.round !== undefined, half = sizes.height / 2;
  // 旁边那一条还在原处，只往没有东西的那一边展开
  const spread = small && input.telling ? Math.min(sizes.width, lane.width - sizes.margin - (seat.x - half)) : 0, round = small && spread < FEWEST;
  const wide = wideOf(input), width = on ? wide : round ? sizes.height : small ? spread : Math.min(sizes.width, wide, seat?.width ?? Infinity);
  const height = (open ? heightOf(input).fixed : null) ?? (on ? sizes.tall + above : sizes.height);
  // 一颗圆的点开以后在旁边那一条的地方展开：它这时让开了
  const home = lane.left + (seat ? (on ? (seat.round ?? seat.x) : small && !round ? seat.x - half + width / 2 : seat.x) : lane.width / 2);
  const spot = own ?? moved, middle = !spot ? home : spot.side === 'left' ? spot.x : window.width - spot.x;
  // 开着时不伸到旁边那一栏去，拉得比这一栏宽的往右边伸；挪过的只管不出窗口
  const held = on && !spot, room = lane.width - sizes.margin * 2, edge = window.width - sizes.edge;
  const to = held && width <= room ? lane.left + lane.width - sizes.margin : edge;
  const from = held ? Math.max(sizes.edge, Math.min(lane.left + sizes.margin, to - width)) : sizes.edge;
  const left = between(from, middle - width / 2, Math.max(from, to - width));
  const low = own?.bottom ?? moved?.bottom ?? seat?.bottom ?? sizes.bottom;
  const bottom = between(sizes.edge, low, Math.max(sizes.edge, window.height - sizes.top - height));
  return { left: Math.round(left), bottom: Math.round(bottom), width: Math.round(width), height: Math.round(height), round };
}

/** 在 to 那儿松手：离这一页本来停的地方很近，就算放回去了 */
export function settled(to: Moved, input: Omit<PlaceInput, 'moved'>): Moved | null {
  const home = placeOf({ ...input, moved: null }), here = placeOf({ ...input, moved: to });
  const dx = here.left + here.width / 2 - (home.left + home.width / 2), dy = here.bottom - home.bottom;
  return Math.abs(dx) < input.sizes.snap && Math.abs(dy) < input.sizes.snap ? null : to;
}
