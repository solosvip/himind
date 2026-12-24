// 放大看的那几层图（图片页第 01 张）：眼前开着的一张，加上正在让开的、正在缩回墙上的。只算谁在、怎么来的，动画在 PhotoBig.tsx。
// - 点开：新的一张从墙上长大；上一张还在缩回去的由它自己缩完，点的就是它，就从眼下的地方接着长大。
// - 换一张：旧的往一边让开，新的从另一边进来；按住方向键连着换，直接换、不等动画。
// - 换了一页（从别处退回来时本来就开着）：不从墙上飞，直接摆好。
export type Enter = 'grow' | 'turn' | 'cut' | 'fade';

export interface Layer<T> {
  key: number;
  item: T;
  /** 整张列表里的第几张（从 0 数）：换的时候靠它知道往哪边翻 */
  at: number;
  /** on 开着；out 正在让开；home 正在缩回墙上 */
  role: 'on' | 'out' | 'home';
  /** 怎么来的 */
  enter: Enter;
  /** 往后翻 1、往前翻 -1 */
  dir: 1 | -1;
}

export interface Held<T> {
  page: string;
  layers: readonly Layer<T>[];
  /** 下一层的号 */
  next: number;
  /** 上一回换张是什么时候（毫秒） */
  turned: number;
}

export const NONE = { page: '', layers: [], next: 1, turned: -Infinity } as const;

/** 开着的变成 item（null 是关上）以后，这几层变成什么；swap 是换一张的动画多长，比它还快地接着换就直接换 */
export function follow<T extends { id: number }>(was: Held<T>, to: { page: string; item: T | null; at: number; now: number; swap: number }): Held<T> {
  const { item, at, page } = to;
  const add = (enter: Enter, dir: 1 | -1, layers: readonly Layer<T>[], turned = was.turned): Held<T> => ({
    page,
    turned,
    next: was.next + 1,
    layers: [...layers, { key: was.next, item: item!, at, role: 'on', enter, dir }],
  });
  if (was.page !== page) return item ? add('fade', 1, []) : { ...was, page, layers: [] };
  const on = was.layers.find((one) => one.role === 'on');
  const others = was.layers.filter((one) => one !== on);
  if (!item) return on ? { ...was, layers: [...others, { ...on, role: 'home' }] } : was;
  if (on?.item.id === item.id) {
    if (on.item === item && on.at === at) return was;
    return { ...was, layers: was.layers.map((one) => (one === on ? { ...on, item, at } : one)) };
  }
  if (on) {
    const dir = at < on.at ? -1 : 1;
    const homing = others.filter((one) => one.role === 'home');
    if (to.now - was.turned < to.swap) return add('cut', dir, homing, to.now);
    return add('turn', dir, [...homing, { ...on, role: 'out', dir }], to.now);
  }
  const back = others.find((one) => one.item.id === item.id && one.role === 'home');
  // 不挪先后：页面上挪了地方，正在放的动画会断；谁在上面由样式照 role 定
  if (back) return { ...was, layers: was.layers.map((one) => (one === back ? { ...back, item, at, role: 'on' } : one)) };
  return add('grow', 1, others);
}

/** 这一层放完了 */
export const without = <T>(was: Held<T>, key: number): Held<T> => ({ ...was, layers: was.layers.filter((one) => one.key !== key) });
