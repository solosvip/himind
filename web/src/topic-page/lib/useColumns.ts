// 内容区多宽开几栏：主题页、看一条收藏原文的那一页一样。三栏里很宽、挤一挤各换一套尺寸（样式里的 data-fit）；
// 两栏时来源挪到题目下面，一栏时右边那些也排进正文里。
import { useSize } from '../../knowledge-tree';

const THREE = 880;
const TWO = 700;
const WIDE = 1400;
const TIGHT = 1140;

export function useColumns() {
  const [ref, size] = useSize();
  const width = size?.width ?? 0;
  const columns = width >= THREE ? 3 : width >= TWO ? 2 : 1;
  const fit = columns < 3 ? undefined : width >= WIDE ? 'wide' : width < TIGHT ? 'tight' : undefined;
  return { ref, size, columns, fit } as const;
}
