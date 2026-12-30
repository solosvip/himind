// 一个拆解方向、它拆出来的东西在窗口里怎么叫。拆出来的都长在知识树上的那一样（自带的「知识点」）没有自己的一页：
// 勾它写「长到知识树」，拆出来的叫「说法」、照句数数。用户给它改过名的，照他的。
import type { Direction } from '../../bridge';

type Named = Pick<Direction, 'name' | 'label'>;

export const SAYING = '说法';

/** 勾上它会怎样 */
export const GROWS = '拆成一句句说法，核对后写进知识树';

/** 一句都没长上去的那一份，写在本来写方向的地方 */
export const OFF_TREE = '未归入知识树';

export const labelOf = ({ name, label }: Named): string => label ?? name;

/** 「提示词 2 条」「正在拆解：提示词」里的那个词 */
export const thingOf = ({ name, label }: Named): string => (label === null ? name : SAYING);

/** 拆出了多少：说法照句数，别的照条数；什么都没有是空的 */
export function gotText(says: number, others: number): string {
  const rest = others && (says ? `${others} 条其他内容` : `${others} 条`);
  return [says && `${says} 句${SAYING}`, rest].filter(Boolean).join('、');
}
