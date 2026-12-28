// 排好的树画成什么样：什么颜色、多粗、谁盖着谁。颜色照设计规范的令牌读进来，越新越亮，越老越像墨。
import type { Dot, Ink, Leaf, Scene, Strand } from '../../strands';
import type { Grown, GrownStrand } from './grow';
import type { Limbed } from './limb';
import type { PlanLeaf } from './plan';

export interface Inks {
  /** 老线、老点的墨绿 */
  ink: Ink;
  /** 线往新走的三档 */
  silk: readonly [Ink, Ink, Ink];
  /** 叶子从老到新四档 */
  leaf: readonly [Ink, Ink, Ink, Ink];
  /** 还没归类的空心点那一圈 */
  hollow: Ink;
  /** 有争议、有误的 */
  red: Ink;
  paper: Ink;
}

/** 「#RRGGBB」读成红绿蓝（打包时会把 #FFFFFF 压成 #fff，三位的也认）；别的写法是写错了 */
export function hexInk(text: string): Ink {
  const hex = /^#([0-9a-f]{3}|[0-9a-f]{6})$/i.exec(text.trim())?.[1];
  if (!hex) throw new Error(`颜色要写成 #RRGGBB：${text}`);
  const full = hex.length === 3 ? [...hex].map((one) => one + one).join('') : hex;
  return [0, 2, 4].map((at) => parseInt(full.slice(at, at + 2), 16)) as unknown as Ink;
}

/** read 给令牌名（不带 --），回它的值 */
export function inksFrom(read: (token: string) => string): Inks {
  const ink = (token: string) => hexInk(read(token));
  return {
    ink: ink('c-kb-ink'),
    silk: [ink('c-kb-silk-1'), ink('c-kb-silk-2'), ink('c-kb-silk-3')],
    leaf: [ink('c-kb-leaf-1'), ink('c-kb-leaf-2'), ink('c-kb-leaf-3'), ink('c-kb-leaf-4')],
    hollow: ink('c-text-3'),
    red: ink('c-kb-red'),
    paper: ink('c-block'),
  };
}

/** 线分四档：最近更新的、最新那一组来的、再早一组的、更老的 */
const THREADS = [
  { width: 0.55, alpha: 0.58 },
  { width: 0.65, alpha: 0.66 },
  { width: 0.95, alpha: 0.85 },
  { width: 1.05, alpha: 0.9 },
] as const;

const threadTier = ({ fresh, heap }: GrownStrand, newest: number) => (fresh ? 3 : heap === newest ? 2 : heap === newest - 1 ? 1 : 0);

const DAY = 86400000;

/** 叶子从老到新四档：最近更新的、一周内的、一个月内的、更早的 */
export function leafTier({ fresh, updatedAt }: Pick<PlanLeaf, 'fresh' | 'updatedAt'>, now: number): 0 | 1 | 2 | 3 {
  if (fresh) return 3;
  const age = now - Date.parse(updatedAt);
  return age <= 7 * DAY ? 2 : age <= 30 * DAY ? 1 : 0;
}

/** 土里的点多大：实心的和空心的 */
const DOT = 1.65;
const HOLLOW = 1.45;

export function pictureOf(grown: Grown, inks: Inks, now: string): Scene {
  const at = new Map(grown.stems.map((stem, i) => [stem.key, i / Math.max(1, grown.stems.length - 1)]));
  const newest = Math.max(...grown.strands.map((strand) => strand.heap), 0);
  const threads = [inks.ink, ...inks.silk] as const;
  const strands = grown.strands
    .map((strand) => ({ strand, tier: threadTier(strand, newest) }))
    // 新的画在上头
    .sort((a, b) => a.tier - b.tier)
    .map(({ strand, tier }): Strand => ({
      key: strand.key,
      kin: strand.kin,
      path: strand.path,
      ink: threads[tier]!,
      ...THREADS[tier]!,
      order: at.get(strand.stem)!,
    }));
  const today = Date.parse(now);
  const leaves = grown.stems.flatMap((stem) =>
    stem.leaves.map((leaf): Leaf => ({
      key: leaf.key,
      under: leaf.kin,
      x: stem.x,
      y: stem.y - leaf.up,
      radius: leaf.radius,
      turn: leaf.turn,
      fill: inks.leaf[leafTier(leaf, today)],
      vein: 0.3,
      alpha: 1,
      order: at.get(stem.key)!,
    })),
  );
  const dots = grown.soil.dots.map((dot): Dot =>
    dot.used
      ? { key: dot.key, x: dot.x, y: dot.y, radius: DOT, fill: dot.fresh ? inks.silk[1] : inks.ink, alpha: 1 }
      : { key: dot.key, x: dot.x, y: dot.y, radius: HOLLOW, fill: inks.paper, edge: inks.hollow, alpha: 1 },
  );
  return { strands, leaves, dots };
}

/** 一层那一页：线的颜色照它那一行多新；穿过叶子的那一小截是墨色的 */
export function limbPicture(limbed: Limbed, inks: Inks, now: string): Scene {
  const today = Date.parse(now);
  const threads = [inks.ink, ...inks.silk] as const;
  const strands = limbed.strands
    .map((strand) => ({ strand, tier: leafTier(strand, today) }))
    .sort((a, b) => a.tier - b.tier)
    .map(({ strand, tier }): Strand => ({
      key: strand.key,
      kin: strand.kin,
      path: strand.path,
      ink: threads[tier]!,
      width: THREADS[tier]!.width * 1.25,
      alpha: THREADS[tier]!.alpha,
      order: strand.order,
    }));
  const bars = limbed.rows.map((row): Strand => ({
    key: `row:${row.key}`,
    kin: row.kin,
    path: row.bar,
    ink: inks.ink,
    width: row.more ? 1.1 : 0.9,
    alpha: 0.5,
    order: row.y / limbed.height,
  }));
  const leaves = limbed.rows.flatMap((row) =>
    row.leaves.map((leaf): Leaf => ({
      key: leaf.key,
      under: row.kin,
      x: leaf.x,
      y: leaf.y,
      radius: leaf.radius,
      turn: leaf.turn,
      fill: inks.leaf[leafTier(leaf, today)],
      vein: 0.34,
      alpha: 1,
      order: row.y / limbed.height,
    })),
  );
  return { strands: [...strands, ...bars], leaves, dots: [] };
}
