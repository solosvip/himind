// 图片墙的一排怎么排：每张保持原比例、一点不裁，缝处处一样宽，一排的上下左右四边都齐。
// 一排里的几张用「并排」和「上下叠」一层层套起来。每张的比例定了，整棵套法就只有一个解：并排的几块一样高，叠着的几块一样宽，
// 每一块都能写成「宽 = a × 高 + b」，一路算到最外面，照墙的宽反推出高。
// 四到六张的套法不多，全列出来比；七八张的有几千种，挑两百来种比。哪种最匀称、有一张当主角，就用哪种。
// 只算数，不碰页面：同样几张图、同样宽，每回排得一样。

/** 套法：数字是这一排里的第几张。最外一层并排，往里一层上下叠，再往里又并排，轮着来 */
export type Plan = number | readonly Plan[];

export interface Box {
  x: number;
  y: number;
  w: number;
  h: number;
}

/** 一排多大才好看（像素），照墙多宽、窗口多高定（mosaicSizes） */
export interface MosaicSizes {
  /** 照多宽挑的套法 */
  width: number;
  gap: number;
  /** 平均一张多大（面积） */
  area: number;
  /** 一张的短边最好不小于它 */
  least: number;
  /** 一排的高最好在 low 和 tall 之间 */
  low: number;
  tall: number;
  /** 剩得太少、凑不成一排的，最高多高 */
  few: number;
  /** 一排放几张 */
  from: number;
  to: number;
}

/** 一排：放第 from 张到第 to 张（不含），怎么套；plan 是 null 的是剩下的几张排一行 */
export interface Band {
  from: number;
  to: number;
  plan: Plan | null;
}

/** 七八张的挑这么多种比 */
const SOME = 220;

/** 墙多宽、窗口露着多高 → 一排多大 */
export function mosaicSizes(width: number, view: number, gap: number): MosaicSizes {
  const across = width >= 1900 ? 5 : width >= 1240 ? 4.4 : width >= 900 ? 3.4 : width >= 600 ? 2.6 : 2, unit = width / across;
  const [from, to] = width >= 600 ? [4, 8] : [3, 6];
  return {
    width, gap, area: unit * unit * 1.02, least: Math.min(190, unit * 0.56), low: unit * 0.95, tall: Math.max(unit * 1.2, Math.min(view * 0.78, unit * 2.3)),
    few: unit * 1.15, from, to,
  };
}

const known = new Map<number, readonly Plan[]>();

/** n 张能有哪些套法：最外一层并排，至少分成两块 */
function plansOf(n: number): readonly Plan[] {
  let all = known.get(n);
  if (!all) {
    all = n > 6 ? spread(grown(0, n), SOME) : grown(0, n);
    known.set(n, all);
  }
  return all;
}

/** 从第 from 张起 n 张，分成两块以上的全部分法；每一块要么是一张，要么再往里分 */
function grown(from: number, n: number): readonly Plan[] {
  if (n === 1) return [from];
  const whole: Plan[] = [];
  const cut = (at: number, parts: readonly Plan[]) => {
    const left = from + n - at;
    if (!left) return void (parts.length > 1 && whole.push(parts));
    for (let size = parts.length ? left : n - 1; size >= 1; size--) for (const part of grown(at, size)) cut(at + size, [...parts, part]);
  };
  cut(from, []);
  return whole;
}

/** 匀着挑出 count 种 */
const spread = (all: readonly Plan[], count: number) =>
  all.length <= count ? all : Array.from({ length: count }, (_, k) => all[Math.floor((k * all.length) / count)]!);

/** 一块的宽和高的关系：宽 = a × 高 + b */
interface Line {
  a: number;
  b: number;
}

/** 照最里面往外算；算过的一层层存在 lines 里（顺序和 place 走的一样），摆的时候不用再算 */
function lineOf(plan: Plan, row: boolean, ratios: readonly number[], first: number, gap: number, lines: Line[]): Line {
  if (typeof plan === 'number') return { a: ratios[first + plan]!, b: 0 };
  const slot = lines.push({ a: 0, b: 0 }) - 1, gaps = gap * (plan.length - 1);
  let a = 0, b = 0;
  for (const part of plan) {
    const one = lineOf(part, !row, ratios, first, gap, lines);
    if (row) (a += one.a), (b += one.b);
    else (a += 1 / one.a), (b += one.b / one.a);
  }
  return (lines[slot] = row ? { a, b: b + gaps } : { a: 1 / a, b: (b - gaps) / a });
}

function place(plan: Plan, row: boolean, box: Box, ratios: readonly number[], first: number, gap: number, lines: Line[], at: { line: number }, boxes: Box[]) {
  if (typeof plan === 'number') return void (boxes[plan] = box);
  at.line += 1;
  let { x, y } = box;
  for (const part of plan) {
    const { a, b } = typeof part === 'number' ? { a: ratios[first + part]!, b: 0 } : lines[at.line]!;
    const one = row ? { x, y, w: a * box.h + b, h: box.h } : { x, y, w: box.w, h: (box.w - b) / a };
    place(part, !row, one, ratios, first, gap, lines, at, boxes);
    if (row) x += one.w + gap;
    else y += one.h + gap;
  }
}

/** 照一种套法摆满 width 宽 */
function fill(plan: Plan, ratios: readonly number[], first: number, width: number, gap: number): { height: number; boxes: Box[] } {
  const lines: Line[] = [], { a, b } = lineOf(plan, true, ratios, first, gap, lines), height = (width - b) / a, boxes: Box[] = [];
  place(plan, true, { x: 0, y: 0, w: width, h: height }, ratios, first, gap, lines, { line: 0 }, boxes);
  return { height, boxes };
}

/** 大小该怎么分：一张主角，别的差不多大。从大到小，加起来是 n */
const shares = Array.from({ length: 9 }, (_, n) => {
  const some = Array.from({ length: n }, (_, k) => (k === 0 ? 2.1 : 1.12 - (0.34 * k) / n)), sum = some.reduce((x, y) => x + y, 0);
  return some.map((one) => (one * n) / sum);
});

/** 主角让给有画面的：没有配图的（一张写着字的纸）比平均大、和它们排在一起的图比平均小，都扣这么多倍 */
const HUMBLE = 8;

/** 第 first 张起 n 张排成一排，哪种套法最好；cost 越小越好 */
function best(ratios: readonly number[], first: number, n: number, sizes: MosaicSizes, papers: readonly boolean[]): { plan: Plan; cost: number } | null {
  const { width, gap, area, least, low, tall } = sizes, want = shares[n]!;
  let win: { plan: Plan; cost: number } | null = null;
  for (const plan of plansOf(n)) {
    const lines: Line[] = [], { a, b } = lineOf(plan, true, ratios, first, gap, lines), height = (width - b) / a;
    if (!(height > 40)) continue;
    let cost = height > tall ? ((height - tall) / 70) ** 2 : height < low ? ((low - height) / 60) ** 2 : 0;
    // 光是高矮就已经不如手上这种的，不往下算
    if (win && cost / n >= win.cost) continue;
    const boxes: Box[] = [];
    place(plan, true, { x: 0, y: 0, w: width, h: height }, ratios, first, gap, lines, { line: 0 }, boxes);
    if (boxes.some((one) => one.w < 40 || one.h < 40)) continue;
    const areas = boxes.map((one) => one.w * one.h).sort((x, y) => y - x), mixed = boxes.some((_, k) => papers[first + k]);
    for (let k = 0; k < n; k++) {
      const { w, h } = boxes[k]!, short = Math.min(w, h * 1.15);
      if (short < least) cost += ((least - short) / 36) ** 2;
      cost += Math.log(areas[k]! / (want[k]! * area)) ** 2;
      if (mixed) cost += HUMBLE * Math.max(0, Math.log((w * h) / area) * (papers[first + k] ? 1 : -1)) ** 2;
    }
    cost /= n;
    if (!win || cost < win.cost) win = { plan, cost };
  }
  return win;
}

/** 几张图分成几排：在哪儿断最匀称就在哪儿断。papers：哪几张是没有配图的 */
export function bandsOf(ratios: readonly number[], sizes: MosaicSizes, papers: readonly boolean[] = []): Band[] {
  const n = ratios.length;
  if (n < sizes.from) return n ? [{ from: 0, to: n, plan: null }] : [];
  /** 排到第 end 张为止，最好的那种一共多少、最后一排从哪张起 */
  const upTo: ({ cost: number; band: Band | null } | null)[] = [{ cost: 0, band: null }];
  for (let end = 1; end <= n; end++) {
    let win: { cost: number; band: Band } | null = null;
    for (let count = sizes.from; count <= Math.min(sizes.to, end); count++) {
      const before = upTo[end - count], one = before && best(ratios, end - count, count, sizes, papers);
      const cost = one ? before.cost + one.cost : Infinity;
      if (one && (!win || cost < win.cost)) win = { cost, band: { from: end - count, to: end, plan: one.plan } };
    }
    upTo.push(win);
  }
  const bands: Band[] = [];
  for (let end = n; end > 0; ) {
    const band = upTo[end]?.band;
    if (!band) return [{ from: 0, to: n, plan: null }];
    bands.unshift(band);
    end = band.from;
  }
  return bands;
}

/** 边取整像素：挨着的两张之间永远正好是 gap，最右、最下也正好齐 */
const snap = ({ x, y, w, h }: Box): Box => {
  const left = Math.round(x), top = Math.round(y);
  return { x: left, y: top, w: Math.round(x + w) - left, h: Math.round(y + h) - top };
};

type Edges = Pick<MosaicSizes, 'gap' | 'few'>;

/** 剩下的几张撑满一整排，最多比平常高这么多：差一点就满的不撑，右边缺一小条，看着像没对齐 */
const STRETCH = 1.25;

/** 照真的宽把一排摆出来 */
export function bandBoxes({ from, to, plan }: Band, ratios: readonly number[], width: number, sizes: Edges): { height: number; boxes: Box[] } {
  const { gap, few } = sizes;
  if (plan !== null) {
    const { height, boxes } = fill(plan, ratios, from, width, gap);
    return { height: Math.round(height), boxes: boxes.map(snap) };
  }
  // 剩得太少：不硬撑满，靠左排一行；差一点就满的撑满
  const some = ratios.slice(from, to), full = (width - gap * (some.length - 1)) / some.reduce((x, y) => x + y, 0), height = full <= few * STRETCH ? full : few;
  let x = 0;
  const boxes = some.map((ratio) => {
    const box = { x, y: 0, w: ratio * height, h: height };
    x += box.w + gap;
    return snap(box);
  });
  return { height: Math.round(height), boxes };
}
