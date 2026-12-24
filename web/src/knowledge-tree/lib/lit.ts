// 停在一片叶子上：它的线亮起来、一直亮到土里，同一根茎上别的照旧，整棵树其余的退下去。
import type { Ink, Scene } from '../../strands';
import type { Grown } from './grow';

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

export function litScene(scene: Scene, grown: Pick<Grown, 'stems' | 'strands'>, spot: Spot, lit: Ink): Scene {
  const stem = grown.stems.find((one) => one.key === spot.stem);
  if (!stem) return scene;
  const one = stem.leaves.length > 1 && !stem.single ? spot.leaf : null;
  const own = new Set(grown.strands.filter((strand) => strand.stem === spot.stem).map((strand) => strand.key));
  const bright = grown.strands.filter((strand) => strand.stem === spot.stem && (one === null || strand.leaf === one));
  const brightKeys = new Set(bright.map((strand) => strand.key));
  const dots = new Set(bright.map((strand) => strand.dot));
  const leaves = new Set(stem.leaves.map((leaf) => leaf.key));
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
