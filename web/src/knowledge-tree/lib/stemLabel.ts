// 树上一根茎读屏念什么：先念它自己的名字，再把上面的叶子一片一片念出来，先后和小卡里的名单一样。只有文字。
import type { PlanStem } from './plan';

/** 一口气最多念几片：再多就只说一共多少，点进那一页一片一片都念得到 */
const SPOKEN = 8;

/** trunk：它那根主干的名字（一根主干一根茎时，茎自己不写名字）；unit：一片叶子代表什么，「个主题」这样 */
export function stemLabel(stem: Pick<PlanStem, 'name' | 'single'> & { leaves: readonly { name: string }[] }, trunk: string, unit: string): string {
  // 一根茎就是一个主题、或者只有一片叶子的：点下去就进那一处，只念那一处
  if (stem.single || stem.leaves.length === 1) return stem.leaves[0]!.name;
  const names = stem.leaves.map((leaf) => leaf.name).reverse();
  const many = names.length > SPOKEN ? `等 ${names.length} ${unit}` : '';
  return `${stem.name || trunk}：${names.slice(0, SPOKEN).join('、')}${many}`;
}
