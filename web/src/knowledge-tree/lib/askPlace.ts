// 左边树、右边一栏的那两页（最近更新、找到的）：框由页面自己放，树里那一个不出。树在时站在树底下，根从它两边淌下去；
// 窗口窄、树让开了，留在底下正中。一直是同一个框，窗口拖窄拖宽，打着的字和焦点都在。
import { lowStone } from './AskBox';
import { stoneOf } from './grow';
import { useSize } from './view';

export function useAskPlace() {
  const [page, whole] = useSize();
  const [tree, beside] = useSize();
  const place = beside?.width ? stoneOf(beside) : whole && { cx: whole.width / 2, stone: lowStone(whole) };
  return { page, tree, place };
}
