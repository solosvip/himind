// 左边那一列题目，怎么才算指着一条：鼠标在它上面停住一小会儿。正往右边那一栏走的，斜着擦过别的题目不算，要多停一会儿才算；
// 页面自己滚、鼠标没动的，从底下经过的都不算。
import { useEffect, useMemo, useRef, type PointerEvent } from 'react';

const STAY_MS = 24;
/** 正往右走的 */
const PASS_MS = 160;

export interface Point {
  x: number;
  y: number;
}

/** 往右走得比上下多：是去右边那一栏的，不是在挑题目 */
export const passing = (from: Point, to: Point) => to.x > from.x && to.x - from.x > Math.abs(to.y - from.y) * 1.2;

export interface Pointing {
  onPointerMove(event: PointerEvent): void;
  onPointerLeave(): void;
  /** 正等着的不算了（点了、按了键） */
  cancel(): void;
}

/** busy：页面正在滚，或者开着菜单、小面板。能指的那一行上写着 data-prompt（提示词）或者 data-bundle（合集），回它的 data-row */
export function usePointing(busy: () => boolean, onPoint: (row: string) => void): Pointing {
  const latest = useRef({ busy, onPoint });
  latest.current = { busy, onPoint };
  const last = useRef<Point | null>(null), timer = useRef(0), cancel = () => window.clearTimeout(timer.current);
  useEffect(() => cancel, []);
  return useMemo(() => ({
    cancel,
    onPointerMove({ clientX: x, clientY: y, target }) {
      const was = last.current;
      if (was && was.x === x && was.y === y) return;
      last.current = { x, y };
      cancel();
      const row = target instanceof Element ? target.closest<HTMLElement>('[data-prompt], [data-bundle]')?.dataset.row : undefined;
      if (row === undefined) return;
      const reached = () => !latest.current.busy() && latest.current.onPoint(row);
      timer.current = window.setTimeout(reached, was && passing(was, { x, y }) ? PASS_MS : STAY_MS);
    },
    onPointerLeave() {
      cancel();
      last.current = null;
    },
  }), []);
}
