// 卡片墙怎么排（小红书、Instagram 的瀑布流，照新原型 图文.js 的 masonry）：列宽在 min–max 之间、尽量靠近 ideal，按宽度算几列；
// 列宽不取整，几列刚好铺满，左右两边留白一样。按新到旧从左到右放，每张放进当前最短的那一列（差不到半个像素算一样高，放左边那列）。
// 第一排上面只留 top（灰块多出的那一圈）。每张多高由调用的人按列宽算（图按比例放大、下面的字），这里只管摆。
// aligned（视频网格，第 33 张工单，照新原型 视频.js 的 grid）：不错开，一排排对齐——按新到旧从左到右排满一排再换下一排，每排上沿一样高，
// 下一排从这一排最高的那张下面开始。
// 只要一列的列表（most 写 1：知识库的写作方法、选题、知识点）：宽到 max 为止、靠左。
// 分段（知识库的提示词墙照用途分组）：breaks 里的那几张各开一段，几列从同一条线重新排起，段和段隔 apart；左边空出 lead 给段的名字。

export interface WallSpec {
  /** 列和列之间 */
  gap: number;
  /** 上下两张之间 */
  vgap: number;
  /** 左右两边留白 */
  pad: number;
  /** 第一排上面留多少 */
  top: number;
  /** 列宽最窄、最想要、最宽 */
  min: number;
  ideal: number;
  max: number;
  /** 一排排对齐（视频网格）；不写是错开排（瀑布流） */
  aligned?: boolean;
  /** 左边另外空出多宽 */
  lead?: number;
  /** 最少几列（窄了也不少于它） */
  least?: number;
  /** 最多几列：一行一条的列表写 1，宽出来的地方空着（列宽到 max 为止） */
  most?: number;
  /** 段和段之间 */
  apart?: number;
}

/** 一张卡片摆在哪：x、y 是左上角离卡片墙左上角多远 */
export interface Spot {
  x: number;
  y: number;
  w: number;
  h: number;
  /** 在第几列（从 0 起） */
  col: number;
}

export interface Wall {
  cols: number;
  colW: number;
  spots: Spot[];
  /** 整面墙多高（最长那一列的底，加上最后一张下面的 vgap） */
  height: number;
}

/** 这么宽放几列、每列多宽 */
export function columnsFor(width: number, spec: WallSpec): { cols: number; colW: number } {
  const inner = Math.max(spec.min, width - spec.pad * 2 - (spec.lead ?? 0));
  const colW = (n: number) => (inner - spec.gap * (n - 1)) / n;
  if (spec.most === 1) return { cols: 1, colW: Math.min(inner, spec.max) };
  let cols = Math.max(1, Math.round((inner + spec.gap) / (spec.ideal + spec.gap)));
  while (colW(cols) > spec.max) cols++;
  while (colW(cols) < spec.min && cols > 1) cols--;
  cols = Math.max(cols, spec.least ?? 1);
  return { cols, colW: colW(cols) };
}

/** 摆一面墙：heightOf(第几张, 列宽) 回这一张多高；breaks 是从哪几张起另开一段 */
export function layoutWall(
  count: number,
  width: number,
  spec: WallSpec,
  heightOf: (index: number, colW: number) => number,
  breaks?: ReadonlySet<number>,
): Wall {
  const { cols, colW } = columnsFor(width, spec);
  const spots: Spot[] = [];
  const left = spec.pad + (spec.lead ?? 0);
  if (spec.aligned) {
    let y = spec.top;
    for (let start = 0; start < count; start += cols) {
      let tallest = 0;
      for (let col = 0; col < cols && start + col < count; col++) {
        const h = heightOf(start + col, colW);
        spots.push({ x: left + col * (colW + spec.gap), y, w: colW, h, col });
        tallest = Math.max(tallest, h);
      }
      y += tallest + spec.vgap;
    }
    return { cols, colW, spots, height: y };
  }
  const bottoms = new Array<number>(cols).fill(spec.top);
  for (let i = 0; i < count; i++) {
    if (i > 0 && breaks?.has(i)) bottoms.fill(Math.max(...bottoms) - spec.vgap + (spec.apart ?? spec.vgap));
    let col = 0;
    for (let j = 1; j < cols; j++) if (bottoms[j]! < bottoms[col]! - 0.5) col = j;
    const h = heightOf(i, colW);
    const y = bottoms[col]!;
    spots.push({ x: left + col * (colW + spec.gap), y, w: colW, h, col });
    bottoms[col] = y + h + spec.vgap;
  }
  return { cols, colW, spots, height: Math.max(spec.top, ...bottoms) };
}

/** ↑↓ 按眼睛看到的走（新原型 卡片墙上下键.js）：同一列正下方、正上方那张；那一列到头了没有 */
export function vertical(wall: Wall, from: number, dir: 1 | -1): number | null {
  const at = wall.spots[from];
  if (!at) return null;
  let best: number | null = null;
  let bestY = 0;
  wall.spots.forEach((spot, i) => {
    if (spot.col !== at.col || i === from) return;
    if (dir > 0 ? spot.y <= at.y : spot.y >= at.y) return;
    if (best === null || (dir > 0 ? spot.y < bestY : spot.y > bestY)) {
      best = i;
      bestY = spot.y;
    }
  });
  return best;
}

/** 眼睛看得见（top 到 bottom 之间，含上下多画的）的是哪几张 */
export function visibleSpots(wall: Wall, top: number, bottom: number): number[] {
  const out: number[] = [];
  wall.spots.forEach((spot, i) => {
    if (spot.y + spot.h >= top && spot.y <= bottom) out.push(i);
  });
  return out;
}
