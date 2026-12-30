// 底下的框在知识树底下站哪儿：根从它两边淌下去的那块石头上。
// 左边树、右边一栏的那两页（最近更新、找到的）：树在时站在树底下；窗口窄、树让开了，照平常停在底下正中。
import { useBarSeat } from '../../assistant';
import type { Size } from './grow';
import { stoneOf } from './grow';
import { useSize } from './view';

export function useAskUnder(tree: Size | null): void {
  const under = tree?.width ? stoneOf(tree) : null;
  useBarSeat(under && { x: under.cx, bottom: tree!.height - under.stone.top - under.stone.height, width: under.stone.half * 2 });
}

/** 回的挂在树那一块上 */
export function useAskPlace() {
  const [tree, beside] = useSize();
  useAskUnder(beside);
  return tree;
}
