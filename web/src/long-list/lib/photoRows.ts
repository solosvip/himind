// 图片墙一行行怎么排（图片页第 01 张，2026-12-23 用户从三个原型里选的「一行行对齐」）：只算每张放在哪，不碰页面。
// - 一行里的图一样高，左右两头正好顶到边，缝处处一样宽；位置全是整数点，除不尽的零头分在各张里。
// - 不是塞满一行换一行：一整段一起断（像排字），让每一行的高都离想要的近。
// - 差一点点的比例（1.61 和 1.60）归到同一档，上下两行的竖缝才对得上：只从底下裁，最多 2%；左右各裁不到 0.4%。
// - 特别扁的（宽是高的 3 倍以上）自己占一整行，调小到一行里放得下了就和别的排在一起；特别长的（手机长截图）墙上只露上半截；
//   很小的（长边不到 480）不放大，四周垫一块底。
// - 最后剩一两张、撑满会大得离谱的，照想要的高靠左放，不硬撑。
// - 分了段的（按月）各段各排：装着的那一段换了一批，只有头尾两段要重排，中间的不动。
// - 图很少（不到 FEW 张、没有特别扁的）不分段，把所有分法都试一遍，挑正好铺满一屏的。

export interface PhotoSize {
  /** 原图多大；还不知道的写 0，当正方形 */
  w: number;
  h: number;
}

/** plain 一般的；long 很长的截图；pano 很扁的横条；small 很小的图 */
export type PhotoKind = 'plain' | 'long' | 'pano' | 'small';

export interface Rect {
  x: number;
  y: number;
  w: number;
  h: number;
}

export interface PhotoBox extends Rect {
  kind: PhotoKind;
  /** 很小的图在自己那一格里摆在哪（不放大） */
  inner?: Rect;
}

export interface PhotoSection {
  key: string;
  /** 从第几张到第几张（不含） */
  from: number;
  to: number;
}

export interface PhotoWall {
  /** 和传进来的图一一对应 */
  boxes: PhotoBox[];
  /** 每一段：标题放在 y，整段多高 */
  heads: { key: string; y: number; h: number }[];
  height: number;
}

/** 一档大小：想要一行多高；cuts 是图很少时已经挑好的分法 */
export interface PhotoStep {
  target: number;
  cuts?: Cut[];
}
type Cut = readonly [from: number, to: number];

export interface PhotoSpec {
  gap: number;
  /** 段的标题那一行多高 */
  head: number;
  /** 上一段和下一段之间 */
  between: number;
}

/** 不到这么多张算很少 */
export const FEW = 14;
/** 滑块一共几档、默认第几档 */
const SCALES = [0.35, 0.5, 0.71, 1, 1.41, 2, 2.83];

const HOUSE = [0.75, 0.8, 1, 1.25, 4 / 3, 1.5, 1.6, 16 / 9, 1.9, 2];
const NEAR = 0.02;
const SIDES = 0.008;
const PANO = 3;
const PANO_MIN_H = 56;
/** 照想要的高排，占不到一行的这么多，就不用自己占一行 */
const PANO_FITS = 0.6;
const LONG = 0.42;
const LONG_SHOWN = 0.625;
const SMALL = 480;
const SMALL_SHOWN = [0.8, 1.6] as const;
const SMALL_FILL = 0.62;
/** 撑满会高过想要的这么多倍，就不撑 */
const LOOSE = 1.9;
/** 挨着的几行只差这么一点，拉成一样高 */
const LEVEL = 1.01;

const clamp = (low: number, x: number, high: number) => Math.min(high, Math.max(low, x));
const sumOf = (list: readonly number[]) => list.reduce((a, b) => a + b, 0);
const ratioOf = (p: PhotoSize) => (p.w > 0 && p.h > 0 ? p.w / p.h : 1);

export function photoKind(p: PhotoSize): PhotoKind {
  const r = ratioOf(p);
  if (p.w > 0 && p.h > 0 && Math.max(p.w, p.h) <= SMALL) return 'small';
  return r >= PANO ? 'pano' : r <= LONG ? 'long' : 'plain';
}

function snap(ratio: number): number {
  let best = ratio;
  let gap = NEAR;
  for (const house of HOUSE) {
    const off = Math.log(ratio / house);
    if (Math.abs(off) < gap && off <= SIDES) {
      gap = Math.abs(off);
      best = house;
    }
  }
  return best;
}

/** 墙上露出来的那一块，宽比高 */
export function shownRatio(p: PhotoSize): number {
  const kind = photoKind(p);
  if (kind === 'long') return LONG_SHOWN;
  if (kind === 'small') return clamp(SMALL_SHOWN[0], ratioOf(p), SMALL_SHOWN[1]);
  return kind === 'pano' ? ratioOf(p) : snap(ratioOf(p));
}

/** 和 like 同一个奇偶：摆正中时两边留白一样，不差半个点 */
export const evenLike = (n: number, like: number) => {
  const whole = Math.round(n);
  return (whole - like) % 2 ? whole - 1 : whole;
};

/** 很小的图在一块 w × h 的底里：不超过原来大小，四周留出空 */
export function smallIn(p: PhotoSize, w: number, h: number): Rect {
  const k = Math.min(1, (w * SMALL_FILL) / p.w, (h * SMALL_FILL) / p.h);
  const [a, b] = [evenLike(p.w * k, w), evenLike(p.h * k, h)];
  return { x: (w - a) / 2, y: (h - b) / 2, w: a, h: b };
}

/** 整段一起断行：每行的高离 target 越近越好 */
function breakRows(ratios: readonly number[], width: number, gap: number, target: number): Cut[] {
  const cost = [0];
  const from = [0];
  for (let end = 1; end <= ratios.length; end++) {
    cost.push(Infinity);
    from.push(end - 1);
    let sum = 0;
    for (let start = end - 1; start >= 0; start--) {
      sum += ratios[start]!;
      const high = (width - gap * (end - start - 1)) / sum;
      if (high < target * 0.45 && end - start > 1) break;
      const off = Math.log(high / target);
      const total = cost[start]! + off * off * (off > 0 ? 1.15 : 1);
      if (total < cost[end]!) {
        cost[end] = total;
        from[end] = start;
      }
    }
  }
  const cuts: Cut[] = [];
  for (let end = ratios.length; end > 0; end = from[end]!) cuts.unshift([from[end]!, end]);
  return cuts;
}

/** 正好断成 rows 行 */
function breakInto(ratios: readonly number[], width: number, gap: number, rows: number): Cut[] {
  const n = ratios.length;
  const target = (width * rows - gap * (n - rows)) / sumOf(ratios);
  const cost = Array.from({ length: rows + 1 }, () => new Array<number>(n + 1).fill(Infinity));
  const from = Array.from({ length: rows + 1 }, () => new Array<number>(n + 1).fill(0));
  cost[0]![0] = 0;
  for (let row = 1; row <= rows; row++)
    for (let end = row; end <= n; end++)
      for (let start = row - 1; start < end; start++) {
        const off = Math.log((width - gap * (end - start - 1)) / sumOf(ratios.slice(start, end)) / target);
        // 高出来的那几行尽量放在上面
        const total = cost[row - 1]![start]! + off * off * (1 + (off > 0 ? row * 0.03 : 0));
        if (total < cost[row]![end]! - 1e-9) {
          cost[row]![end] = total;
          from[row]![end] = start;
        }
      }
  const cuts: Cut[] = [];
  for (let row = rows, end = n; row > 0; end = from[row]![end]!, row--) cuts.unshift([from[row]![end]!, end]);
  return cuts;
}

/** 图很少：所有分法都试一遍。依次要：正好铺满一屏；最矮那一行也不小；头一行最大；
 *  一屏放不下的，最后一行露出一截，不刚好断在窗口底边（会以为就这么多） */
function oneScreen(ratios: readonly number[], width: number, height: number, gap: number): Cut[] {
  let best: { score: number; cuts: Cut[] } | null = null;
  for (let mask = 0; mask < 1 << (ratios.length - 1); mask++) {
    const cuts: Cut[] = [];
    for (let i = 1, start = 0; i <= ratios.length; i++)
      if (i === ratios.length || mask & (1 << (i - 1))) {
        cuts.push([start, i]);
        start = i;
      }
    const highs = cuts.map(([a, b]) => (width - gap * (b - a - 1)) / sumOf(ratios.slice(a, b)));
    const total = sumOf(highs) + gap * (cuts.length - 1);
    const [least, most] = [Math.min(...highs), Math.max(...highs)];
    let score = total > height ? 1 - (total / height - 1) * 0.6 : total / height;
    score -= (most / least - 1) * 0.05 + Math.max(0, 1 - least / 240) * 0.8;
    if (highs[0]! >= most - 1) score += 0.12;
    if (total > height) {
      let end = 0;
      for (const high of highs) {
        end += high;
        if (end > height - 60 && end < height + 40) score -= 0.3;
        end += gap;
      }
    }
    if (!best || score > best.score) best = { score, cuts };
  }
  return best?.cuts ?? [];
}

/** 能调的几档，从小到大；start 是没调过时用哪一档 */
export function photoSteps(photos: readonly PhotoSize[], width: number, height: number, gap: number): { list: PhotoStep[]; start: number } {
  if (photos.length === 0 || photos.length >= FEW || photos.some((p) => photoKind(p) === 'pano')) {
    const middle = clamp(220, width * 0.225, 460);
    return { list: SCALES.map((k) => ({ target: Math.round(middle * k) })), start: SCALES.indexOf(1) };
  }
  const ratios = photos.map(shownRatio);
  const n = ratios.length;
  const best = oneScreen(ratios, width, height, gap);
  const counts = Array.from({ length: n }, (_, i) => i + 1).filter((k) => k <= 6 || k === n || k === best.length);
  const list = counts.map((rows) => ({
    target: (width * rows - gap * (n - rows)) / sumOf(ratios),
    cuts: rows === best.length ? best : breakInto(ratios, width, gap, rows),
  }));
  return { list, start: counts.indexOf(best.length) };
}

interface Line {
  /** 这一行是哪几张 */
  at: number[];
  xs: number[];
  ws: number[];
  h: number;
  loose: boolean;
}

/** 一行：同一个高排开，宽加起来正好 width */
function fillLine(at: number[], ratios: readonly number[], width: number, gap: number, target: number, chosen: boolean): Line {
  const room = width - gap * (at.length - 1);
  const sum = sumOf(ratios);
  const high = Math.round(room / sum);
  if (!chosen && high > target * LOOSE) {
    const h = Math.round(target);
    const ws = ratios.map((r) => Math.round(h * r));
    return { at, h, ws, xs: ws.map((_, i) => sumOf(ws.slice(0, i)) + gap * i), loose: true };
  }
  const xs: number[] = [];
  const ws: number[] = [];
  let used = 0;
  ratios.forEach((r, i) => {
    const start = Math.round((used / sum) * room);
    used += r;
    xs.push(start + gap * i);
    ws.push(Math.round((used / sum) * room) - start);
  });
  return { at, xs, ws, h: high, loose: false };
}

/** 挨着的几行高矮只差一点点：都收到最矮那一行（从底下裁不到 1%） */
function level(lines: Line[]) {
  for (let start = 0; start < lines.length; ) {
    let low = lines[start]!.h;
    let high = low;
    let end = start + 1;
    for (; end < lines.length; end++) {
      const h = lines[end]!.h;
      if (lines[start]!.loose || lines[end]!.loose || Math.max(high, h) / Math.min(low, h) > LEVEL) break;
      low = Math.min(low, h);
      high = Math.max(high, h);
    }
    for (; start < end; start++) lines[start]!.h = low;
  }
}

/** 摆一面墙。sections 不给（或者这一档已经挑好了分法）就是一整段、没有标题 */
export function layoutPhotos(photos: readonly PhotoSize[], width: number, step: PhotoStep, spec: PhotoSpec, sections?: readonly PhotoSection[]): PhotoWall {
  const boxes = new Array<PhotoBox>(photos.length);
  const heads: PhotoWall['heads'] = [];
  const { gap } = spec;
  let y = 0;

  const put = (from: number, to: number) => {
    const wide: number[] = [];
    const flat: number[] = [];
    const alone = (p: PhotoSize) => photoKind(p) === 'pano' && step.target * ratioOf(p) > width * PANO_FITS;
    for (let i = from; i < to; i++) (alone(photos[i]!) ? wide : flat).push(i);
    const pano = (i: number) => {
      const h = Math.max(PANO_MIN_H, Math.round(width / ratioOf(photos[i]!)));
      boxes[i] = { x: 0, y, w: width, h, kind: 'pano' };
      y += h + gap;
    };
    const ratios = flat.map((i) => shownRatio(photos[i]!));
    const cuts = step.cuts ?? breakRows(ratios, width, gap, step.target);
    const lines = cuts.map(([a, b]) => fillLine(flat.slice(a, b), ratios.slice(a, b), width, gap, step.target, step.cuts !== undefined));
    level(lines);
    for (const line of lines) {
      // 特别扁的不拆散别的行：插在它前后那一行的后面
      while (wide.length && wide[0]! < line.at[0]!) pano(wide.shift()!);
      line.at.forEach((i, k) => {
        const kind = photoKind(photos[i]!);
        const box: PhotoBox = { x: line.xs[k]!, y, w: line.ws[k]!, h: line.h, kind };
        if (kind === 'small') box.inner = smallIn(photos[i]!, box.w, box.h);
        boxes[i] = box;
      });
      y += line.h + gap;
    }
    for (const i of wide) pano(i);
    y -= gap;
  };

  if (!sections || step.cuts) {
    if (photos.length) put(0, photos.length);
    return { boxes, heads, height: y };
  }
  sections.forEach((section, k) => {
    if (k) y += spec.between;
    const top = y;
    y += spec.head;
    put(section.from, section.to);
    heads.push({ key: section.key, y: top, h: y - top });
  });
  return { boxes, heads, height: y };
}

/** 方向键走到哪一张：左右是前后一张，上下是上一排、下一排里正对着的那张；到头了是 null */
export function photoStep(wall: PhotoWall, from: number, key: 'left' | 'right' | 'up' | 'down'): number | null {
  const me = wall.boxes[from];
  if (!me) return null;
  if (key === 'left') return from > 0 ? from - 1 : null;
  if (key === 'right') return from < wall.boxes.length - 1 ? from + 1 : null;
  const middle = me.x + me.w / 2;
  let best: number | null = null;
  let score = Infinity;
  wall.boxes.forEach((box, i) => {
    const dy = key === 'down' ? box.y - (me.y + me.h) : me.y - (box.y + box.h);
    if (dy < 0) return;
    const dx = middle < box.x ? box.x - middle : Math.max(0, middle - box.x - box.w);
    if (dy * 4 + dx < score) {
      score = dy * 4 + dx;
      best = i;
    }
  });
  return best;
}
