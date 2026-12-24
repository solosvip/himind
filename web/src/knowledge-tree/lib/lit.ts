// 点亮树上的几处：它们的线亮起来、一直亮到土里，同一根茎上别的照旧，整棵树其余的退下去。
// 停在一片叶子上是一处；最近更新里选中一回，是那一回动到的几处。
import type { Ink, Scene } from '../../strands';
import type { Grown } from './grow';
import type { Plan, PlanStem } from './plan';

export interface Spot {
  /** 哪根茎 */
  stem: string;
  /** 茎上哪片叶子；停在名字上是 null，整根茎都亮 */
  leaf: string | null;
}

/** 别的线、别的叶子、没连着的点各退到几成 */
const DIM = { strand: 0.34, leaf: 0.26, dot: 0.5 };
/** 亮着的线多粗 */
const LIT_WIDTH = 1.2;

/** 点着的几处落在哪几根茎上，和其中要亮的那些线 */
function brightOf(grown: Pick<Grown, 'stems' | 'strands'>, spots: readonly Spot[]) {
  const held = spots.flatMap((spot) => {
    const stem = grown.stems.find((one) => one.key === spot.stem);
    return stem ? [{ stem, leaf: stem.leaves.length > 1 && !stem.single ? spot.leaf : null }] : [];
  });
  const bright = grown.strands.filter((strand) => held.some((one) => one.stem.key === strand.stem && (one.leaf === null || one.leaf === strand.leaf)));
  return { held, bright };
}

export function litSpots(scene: Scene, grown: Pick<Grown, 'stems' | 'strands'>, spots: readonly Spot[], lit: Ink): Scene {
  const { held, bright } = brightOf(grown, spots);
  if (!held.length) return scene;
  const own = new Set(grown.strands.filter((strand) => held.some((one) => one.stem.key === strand.stem)).map((strand) => strand.key));
  const brightKeys = new Set(bright.map((strand) => strand.key));
  const dots = new Set(bright.map((strand) => strand.dot));
  const leaves = new Set(held.flatMap((one) => one.stem.leaves.map((leaf) => leaf.key)));
  return {
    strands: scene.strands
      .map((strand) => {
        if (brightKeys.has(strand.key)) return { ...strand, ink: lit, width: LIT_WIDTH, alpha: 1 };
        return own.has(strand.key) ? strand : { ...strand, alpha: strand.alpha * DIM.strand };
      })
      // 亮着的画在最上头
      .sort((a, b) => Number(brightKeys.has(a.key)) - Number(brightKeys.has(b.key))),
    leaves: scene.leaves.map((leaf) => (leaves.has(leaf.key) ? leaf : { ...leaf, alpha: DIM.leaf })),
    dots: scene.dots.map((dot) => (dots.has(dot.key) ? { ...dot, fill: lit } : { ...dot, alpha: DIM.dot })),
  };
}

export const litScene = (scene: Scene, grown: Pick<Grown, 'stems' | 'strands'>, spot: Spot, lit: Ink): Scene =>
  litSpots(scene, grown, [spot], lit);

/** 几处内容在树上落在哪：每处给一串号，从最具体的往大里数（主题、分支、主干），头一个画出来了的就是它 */
export function spotsFor(
  grown: { stems: readonly Pick<PlanStem, 'key' | 'target' | 'leaves' | 'trunk'>[]; plan: Pick<Plan, 'trunks'> },
  chains: readonly (readonly string[])[],
): Spot[] {
  const spotsOf = (id: string): Spot[] => {
    for (const stem of grown.stems) {
      if (stem.target.id === id) return [{ stem: stem.key, leaf: null }];
      const leaf = stem.leaves.find((one) => one.target.id === id);
      if (leaf) return [{ stem: stem.key, leaf: leaf.key }];
    }
    return grown.stems.filter((stem) => grown.plan.trunks[stem.trunk]?.id === id).map((stem) => ({ stem: stem.key, leaf: null }));
  };
  return chains.flatMap((chain) => {
    for (const id of chain) {
      const found = spotsOf(id);
      if (found.length) return found;
    }
    return [];
  });
}
