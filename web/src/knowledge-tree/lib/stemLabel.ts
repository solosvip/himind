// 树上一根茎怎么说：一共几个什么（小卡上写的、读屏念的是同一个数），读屏把叶子一片一片念出来、先后和小卡里的名单一样。只有文字。
import type { Grain, Holds, PlanStem } from './plan';

const UNIT: Record<Grain, string> = { facet: '个方面', topic: '个主题', twig: '个下级分支', branch: '个分支' };

/** 「20 个主题」：没画成叶子的也算 */
export const howMany = ({ what, count }: Holds): string => `${count} ${UNIT[what]}`;

/** 一口气最多念几片：再多就只说一共多少，点进那一页一片一片都念得到 */
const SPOKEN = 8;

/** trunk：它那根主干的名字（一根主干一根茎时，茎自己不写名字） */
export function stemLabel(stem: Pick<PlanStem, 'name' | 'single' | 'holds'> & { leaves: readonly { name: string }[] }, trunk: string): string {
  // 一根茎就是一个主题、或者只有一片叶子的：点下去就进那一处，只念那一处
  if (stem.single || stem.leaves.length === 1) return stem.leaves[0]!.name;
  const names = stem.leaves.map((leaf) => leaf.name).reverse();
  const many = names.length > SPOKEN ? `等 ${howMany(stem.holds)}` : '';
  return `${stem.name || trunk}：${names.slice(0, SPOKEN).join('、')}${many}`;
}
