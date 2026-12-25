// GitHub 首页那面墙的排版（GitHub这条线第 11 张，照搬 HiGitHub 的 layout）：给墙多宽、分哪几堆，算出每一块在哪、多大。纯计算，尺寸从令牌读好传进来。
// 坐标都是整数像素，封面正好 2:1；大小跟着剩下几个走：平时一排好几个，剩得少了就更大、多写几行。

/** 平时、剩得不多、只剩十来个、就剩一个 */
export type Tier = 's' | 'm' | 'l' | 'x';

export interface TierSize {
  /** 一块最窄多少：照它算一排放几个 */
  min: number;
  gapX: number;
  gapY: number;
  /** 封面下面的字一共多高 */
  text: number;
}

export interface WallSizes {
  /** 第一堆上面留多少（没有标题时月份写在这里） */
  top: number;
  heading: number;
  groupGap: number;
  /** 月份写在那一块上面多少 */
  labelUp: number;
  /** 就剩一个时封面最宽、整块最宽 */
  soloCover: number;
  soloWidth: number;
  tiers: Record<'s' | 'm' | 'l', TierSize>;
}

export interface Box {
  x: number;
  y: number;
  w: number;
  h: number;
  coverW: number;
  tier: Tier;
}

export interface WallGroup<T> {
  key: string;
  items: readonly T[];
  tier: Tier;
  heading?: string;
  /** 收着：只写标题 */
  collapsed?: boolean;
  /** 每个月第一块上面写月份 */
  months?: boolean;
}

export interface WallLabel {
  key: string;
  x: number;
  y: number;
  text: string;
  /** 换了一年的写全、深一点 */
  year: boolean;
}

export interface WallLayout {
  boxes: Map<number, Box>;
  /** 照眼睛看到的先后 */
  order: number[];
  labels: WallLabel[];
  /** 每一堆的标题在哪；没标题的没有 */
  headings: Map<string, number>;
  height: number;
}

/** 剩几个用哪一档 */
export const tierFor = (count: number): Tier => (count === 1 ? 'x' : count > 48 ? 's' : count > 12 ? 'm' : 'l');

const even = (n: number) => n - (n % 2);
const columnsIn = (width: number, { min, gapX }: TierSize) => Math.floor((width + gapX) / (min + gapX));

/** 这一档在这么宽里排不下两列就换小一档（开着详情时墙会变窄） */
export function fitting(tier: 's' | 'm' | 'l', width: number, sizes: WallSizes): 's' | 'm' | 'l' {
  if (tier === 'l' && columnsIn(width, sizes.tiers.l) < 2) return fitting('m', width, sizes);
  return tier === 'm' && columnsIn(width, sizes.tiers.m) < 2 ? 's' : tier;
}

/** 一行几列、每列从哪开始、一块多宽：除不尽剩下的几个像素摊进列和列之间，两边和输入框、时间轴严格对齐 */
export function columnsOf(width: number, size: TierSize): { xs: number[]; tile: number } {
  const count = Math.max(1, columnsIn(width, size));
  const tile = even(Math.floor((width - (count - 1) * size.gapX) / count));
  const spare = count > 1 ? width - tile * count - (count - 1) * size.gapX : 0;
  const xs: number[] = [];
  for (let col = 0, x = 0; col < count; col += 1) {
    xs.push(x);
    if (count > 1) x += tile + size.gapX + Math.floor(spare / (count - 1)) + (col < spare % (count - 1) ? 1 : 0);
  }
  return { xs, tile };
}

interface Placed {
  id: number;
  savedAt: Date;
}

/** width 是墙里放得了东西的宽（不带左右留白） */
export function wallLayout<T extends Placed>(groups: readonly WallGroup<T>[], width: number, sizes: WallSizes): WallLayout {
  const layout: WallLayout = { boxes: new Map(), order: [], labels: [], headings: new Map(), height: 0 };
  // 头一堆有标题时上面不写月份，不用留那一截
  let y = groups[0]?.heading ? sizes.top - sizes.labelUp : sizes.top;
  for (const group of groups) {
    if (group.heading) {
      layout.headings.set(group.key, y);
      y += sizes.heading;
    }
    const [only] = group.items;
    if (group.collapsed || !only) continue;
    if (group.tier === 'x') {
      const coverW = even(Math.min(sizes.soloCover, Math.floor(width * 0.46)));
      layout.boxes.set(only.id, { x: 0, y, w: Math.min(width, sizes.soloWidth), h: coverW / 2, coverW, tier: 'x' });
      layout.order.push(only.id);
      y += coverW / 2 + sizes.groupGap;
      continue;
    }
    const tier = fitting(group.tier, width, sizes);
    const size = sizes.tiers[tier];
    const { xs, tile } = columnsOf(width, size);
    const h = tile / 2 + size.text;
    let last = { month: -1, year: -1 };
    group.items.forEach((item, index) => {
      const x = xs[index % xs.length]!;
      const top = y + Math.floor(index / xs.length) * (h + size.gapY);
      layout.boxes.set(item.id, { x, y: top, w: tile, h, coverW: tile, tier });
      layout.order.push(item.id);
      const now = { month: item.savedAt.getMonth(), year: item.savedAt.getFullYear() };
      if (group.months && (now.month !== last.month || now.year !== last.year)) {
        const year = now.year !== last.year;
        const text = year ? `${now.year} 年 ${now.month + 1} 月` : `${now.month + 1} 月`;
        layout.labels.push({ key: `${now.year}-${now.month}`, x, y: top - sizes.labelUp, text, year });
        last = now;
      }
    });
    const rows = Math.ceil(group.items.length / xs.length);
    y += rows * h + (rows - 1) * size.gapY + sizes.groupGap;
  }
  layout.height = y;
  return layout;
}

/** 正下方（dir 1）、正上方（-1）的那一块；没有是 null */
export function verticalStep({ boxes, order }: WallLayout, from: number, dir: 1 | -1): number | null {
  const now = boxes.get(from);
  if (!now) return null;
  let best: { id: number; cost: number } | null = null;
  for (const id of order) {
    const box = boxes.get(id)!;
    const away = (box.y - now.y) * dir;
    if (away <= 4) continue;
    const cost = away * 4 + Math.abs(box.x + box.w / 2 - now.x - now.w / 2);
    if (!best || cost < best.cost) best = { id, cost };
  }
  return best && best.id;
}
