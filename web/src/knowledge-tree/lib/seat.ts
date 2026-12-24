// 某一天收进来的那条落在土里哪一点：最近更新从选中的那一条引一根线下去用。
import type { Grown } from './grow';
import { brightOf, type Spot } from './lit';

/** 那一天那一组里亮着线的点，没有亮的取整组的；都取最上面一排靠中间的。一组都没有时没有 */
export function seatOf(grown: Pick<Grown, 'soil' | 'stems' | 'strands'>, spots: readonly Spot[], day: string): { x: number; y: number } | null {
  const { tufts, dots } = grown.soil;
  const tuft = tufts.filter((one) => one.start <= day).at(-1) ?? tufts[0];
  if (!tuft) return null;
  const here = dots.filter((dot) => dot.heap === tuft.heap);
  const lit = new Set(brightOf(grown, spots).bright.map((strand) => strand.dot));
  const own = here.filter((dot) => lit.has(dot.key));
  const off = (x: number) => Math.abs(x - tuft.x);
  const [first] = [...(own.length ? own : here)].sort((a, b) => a.y - b.y || off(a.x) - off(b.x));
  return first ? { x: first.x, y: first.y } : { x: tuft.x, y: grown.soil.top };
}
