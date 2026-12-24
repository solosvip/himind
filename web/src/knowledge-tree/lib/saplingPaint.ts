// 把小树苗画到画布上：线从土里长到叶子里，叶子跟着显出一圈虚线。t 是长到几成。
import { drawDot, drawLeaf, drawStrand } from '../../strands';
import type { Inks } from './picture';
import { ramp } from './play';
import type { Sapling } from './sapling';

/** 还没拆过的淡淡一根；拆过的和长大以后最近更新的那几根一样 */
const PALE = { width: 0.6, alpha: 0.24 };
const SPLIT = { width: 1.05, alpha: 0.9 };

export function paintSapling(pen: CanvasRenderingContext2D, { leaves, lines, soil }: Sapling, inks: Inks, t: number): void {
  pen.lineJoin = 'bevel';
  // 叶子垫在底下，线进了叶子就是叶脉
  for (const leaf of leaves) drawLeaf(pen, { ...leaf, fill: inks.paper, edge: inks.hollow, vein: 0, alpha: ramp(t, 0.72, 1) });
  for (const split of [false, true]) {
    const { width, alpha } = split ? SPLIT : PALE;
    for (const line of lines) {
      if (line.fresh === split) drawStrand(pen, line.path, split ? inks.silk[1] : inks.ink, width, alpha, ramp(t, line.late * 0.16, 0.8 + line.late * 0.14));
    }
  }
  for (const { x, y, used } of soil.dots) {
    drawDot(pen, used ? { x, y, radius: 1.65, fill: inks.silk[1], alpha: 1 } : { x, y, radius: 1.45, fill: inks.paper, edge: inks.hollow, alpha: 1 });
  }
  pen.globalAlpha = 1;
}
