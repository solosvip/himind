// 某一天收进来的那条落在土里哪一点：最近更新从选中的那一条引一根线下去用。
import type { Soil, Tuft } from './soil';

/** 那一天落在哪一组：组是照起头那天排的；比最老的还早归最老那一组 */
export const tuftOf = (soil: Pick<Soil, 'tufts'>, day: string): Tuft | undefined =>
  soil.tufts.filter((one) => one.start <= day).at(-1) ?? soil.tufts[0];

/** 那一天那一组里亮着线的点，没有亮的取整组的；都取最上面一排靠中间的。一组都没有时没有 */
export function seatOf(soil: Soil, lit: ReadonlySet<string>, day: string): { x: number; y: number } | null {
  const tuft = tuftOf(soil, day);
  if (!tuft) return null;
  const here = soil.dots.filter((dot) => dot.heap === tuft.heap);
  const own = here.filter((dot) => lit.has(dot.key));
  const off = (x: number) => Math.abs(x - tuft.x);
  const [first] = [...(own.length ? own : here)].sort((a, b) => a.y - b.y || off(a.x) - off(b.x));
  return first ? { x: first.x, y: first.y } : { x: tuft.x, y: soil.top };
}
