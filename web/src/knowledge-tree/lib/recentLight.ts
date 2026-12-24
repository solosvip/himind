// 最近更新点中的那一回，树上亮什么：只亮这一条收藏自己的——从它收进来那天的那一组点里出来，到每个动到的主题各一根，
// 别的线和叶子退得很淡。数据里线是按组数的，分不出哪一根是这条收藏的：那一组到那片叶子的线里固定挑一根；一根都没有就只亮叶子。
import { drawDot, drawLeaf, drawStrand, type Leaf, type Scene, type Strand } from '../../strands';
import type { Grown } from './grow';
import type { Spot } from './lit';
import type { Inks } from './picture';
import { ramp } from './play';
import { tuftOf } from './seat';
import { hash } from './seeded';

export interface Picked {
  strands: ReadonlySet<string>;
  leaves: ReadonlySet<string>;
  dots: ReadonlySet<string>;
}

/** day 是那条收藏收进来的那一天（自己改的那种没有）；seed 让同一回每次挑中同一根 */
export function pickLines(grown: Pick<Grown, 'stems' | 'strands' | 'soil'>, spots: readonly Spot[], day: string | undefined, seed: string): Picked {
  const heap = day === undefined ? undefined : tuftOf(grown.soil, day)?.heap;
  const [strands, leaves, dots] = [new Set<string>(), new Set<string>(), new Set<string>()];
  for (const spot of spots) {
    const stem = grown.stems.find((one) => one.key === spot.stem);
    if (!stem) continue;
    const under = stem.leaves.map((leaf) => leaf.key).filter((key) => spot.leaf === null || stem.single || key === spot.leaf);
    const own = grown.strands.filter((strand) => strand.heap === heap && strand.stem === stem.key && under.includes(strand.leaf));
    // 有的线没分到点：能从点里出来的优先
    const dotted = own.filter((strand) => strand.dot !== null);
    const from = dotted.length ? dotted : own;
    const one = from[(hash(`${seed}|${spot.stem}|${spot.leaf}`) >>> 0) % from.length];
    if (!one) {
      for (const key of under) leaves.add(key);
      continue;
    }
    strands.add(one.key);
    // 一根茎就是一个主题：几片一起亮。只亮线长到的那片，看着像补的正好是那一面，数据里其实分不出来
    for (const key of stem.single ? under : [one.leaf]) leaves.add(key);
    if (one.dot) dots.add(one.dot);
  }
  return { strands, leaves, dots };
}

/** 别的线、叶子、点退到几成；亮着的线多粗、起头那个点多大 */
const DIM = { width: 0.55, alpha: 0.13, leaf: 0.2, dot: 0.2, hollow: 0.55 };
const LIT = { width: 1.35, radius: 2.1 };

export interface RecentScene {
  /** 退下去的整棵树 */
  base: Scene;
  /** 盖在上面的那几根和那几片 */
  lit: { strands: readonly Strand[]; leaves: readonly Leaf[] };
  /** 放完以后的样子：换页时照它走 */
  whole: Scene;
}

export function recentScene(scene: Scene, picked: Picked, inks: Inks): RecentScene {
  const bright = inks.silk[2];
  const base: Scene = {
    strands: scene.strands
      .filter((strand) => !picked.strands.has(strand.key))
      .map((strand) => ({ ...strand, ink: inks.ink, width: DIM.width, alpha: DIM.alpha })),
    leaves: scene.leaves.map((leaf) => ({ ...leaf, fill: inks.leaf[0], alpha: DIM.leaf })),
    dots: scene.dots.map((dot) =>
      picked.dots.has(dot.key) ? { ...dot, fill: bright, radius: LIT.radius } : { ...dot, alpha: dot.edge ? DIM.hollow : DIM.dot },
    ),
  };
  const lit = {
    strands: scene.strands
      .filter((strand) => picked.strands.has(strand.key))
      .map((strand) => ({ ...strand, ink: bright, width: LIT.width, alpha: 1, lit: true })),
    leaves: scene.leaves.filter((leaf) => picked.leaves.has(leaf.key)).map((leaf) => ({ ...leaf, fill: inks.leaf[3], alpha: 1 })),
  };
  const on = new Map(lit.leaves.map((leaf) => [leaf.key, leaf]));
  const whole = { strands: [...base.strands, ...lit.strands], leaves: base.leaves.map((leaf) => on.get(leaf.key) ?? leaf), dots: base.dots };
  return { base, lit, whole };
}

/** 叶子亮到几成：跟着线亮起来（.86 到 1）；没有线要长的一上来就亮，不干等；早就亮着的不再亮一遍 */
export function popOf(t: number, { lines, kept }: { lines: boolean; kept: boolean }): number {
  if (kept) return 1;
  return lines ? ramp(t, 0.86, 1) : ramp(t, 0, 0.22);
}

/** 放到第几成的样子：线从土里长到叶子（.46 到 .92），叶子跟着亮起来。kept 是换上这一回之前就亮着的几片，faded 是这会儿退淡的几片 */
export function paintRecent(
  ctx: CanvasRenderingContext2D,
  { base, lit }: RecentScene,
  t: number,
  kept: ReadonlySet<string>,
  faded: ReadonlySet<string>,
): void {
  const line = ramp(t, 0.46, 0.92);
  ctx.lineJoin = 'bevel';
  for (const strand of base.strands) drawStrand(ctx, strand.path, strand.ink, strand.width, strand.alpha);
  for (const strand of lit.strands) drawStrand(ctx, strand.path, strand.ink, strand.width, strand.alpha, line);
  for (const leaf of base.leaves) drawLeaf(ctx, leaf);
  for (const leaf of lit.leaves) {
    const pop = popOf(t, { lines: lit.strands.length > 0, kept: kept.has(leaf.key) });
    drawLeaf(ctx, { ...leaf, alpha: pop * (faded.has(leaf.key) ? DIM.leaf : 1), radius: leaf.radius * (0.6 + 0.4 * pop) });
  }
  for (const dot of base.dots) drawDot(ctx, dot);
  ctx.globalAlpha = 1;
}
