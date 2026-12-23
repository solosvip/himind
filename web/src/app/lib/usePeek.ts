// 侧栏收起后浮出来（DESIGN.md「布局」）：鼠标在窗口最左边停一下、点「显示侧栏」却放不下（开着详情、窗口不够宽）时，
// 侧栏浮在列表上面；鼠标往右离开它、点了别处、选了一项、按 Esc 就收回。浮出、收回都是整块从窗口左边外面滑进滑出。
// 拖着内容时（拖到分类上，第 13 张工单）由拖放叫 hold(true) 浮出来、拖的这一路不收，放完 hold(false) 收回。
// 离没离开看鼠标横着到了哪，不看它离没离开侧栏这个框：侧栏左边留着一条缝、浮出时又从左边滑进来，鼠标停在最左边会被它滑过、
// 判成「离开」，收回后又碰到感应带再浮出，来回抢（新原型实测每 0.63 秒一次）。按 Esc 收回后，鼠标要离开最左边再回来才会再浮出。
import { useEffect, useRef, useState } from 'react';
import { layerOpen, tokenMs, tokenPx } from '../../parts';

export type PeekState = 'in' | 'out' | null;

/** 鼠标在感应带上停多久才浮出 */
const SHOW_AFTER_MS = 150;
/** 鼠标往右离开以后多久收回 */
const HIDE_AFTER_MS = 400;
/** 鼠标离开最左边这么远，感应带才又灵 */
const EDGE_REARM_PX = 40;
/** 侧栏右边再往外这么远都还算在侧栏上 */
const SIDEBAR_SLACK_PX = 16;

export function usePeek(sidebar: () => HTMLElement | null, closed: boolean) {
  const [state, setState] = useState<PeekState>(null);
  const live = useRef(state);
  live.current = state;
  const timers = useRef({ show: 0, hide: 0, settle: 0 });
  const edgeOff = useRef(false);
  const held = useRef(false);
  // 鼠标停在边上要等一会儿才浮出：到时候看的是那时侧栏收没收着，不是开始等的时候（等的这会儿窗口可能拉宽、侧栏已经归位）
  const isClosed = useRef(closed);
  isClosed.current = closed;

  const show = () => {
    clearTimeout(timers.current.show);
    clearTimeout(timers.current.hide);
    timers.current.hide = 0;
    if (isClosed.current) setState('in');
  };
  const hide = () => {
    clearTimeout(timers.current.show);
    clearTimeout(timers.current.hide);
    timers.current.hide = 0;
    if (live.current !== 'in') return;
    setState('out');
    edgeOff.current = true;
    // 按时间收尾，不等「动画放完」的通知：窗口在后台时那个通知会被压着不发，侧栏就一直卡在半收的样子
    clearTimeout(timers.current.settle);
    // 多等的 40ms 是保险，不是动效的数
    timers.current.settle = window.setTimeout(() => setState((now) => (now === 'out' ? null : now)), tokenMs('--t-layout') + 40);
  };

  // 窗口拉宽到放得下了：浮着的侧栏直接归位
  useEffect(() => {
    if (!closed) setState(null);
  }, [closed]);

  useEffect(() => {
    const move = (event: PointerEvent) => {
      if (event.clientX > EDGE_REARM_PX) edgeOff.current = false;
      if (live.current !== 'in' || held.current) return;
      if (event.clientX <= tokenPx('--sidebar-w') + tokenPx('--win-inset') + SIDEBAR_SLACK_PX) {
        clearTimeout(timers.current.hide);
        timers.current.hide = 0;
      } else if (!timers.current.hide) {
        timers.current.hide = window.setTimeout(() => {
          timers.current.hide = 0;
          // 在它里面打字时不收（以后给分类改名、搜索框）
          if (!layerOpen() && !sidebar()?.contains(document.activeElement)) hide();
        }, HIDE_AFTER_MS);
      }
    };
    const down = (event: PointerEvent) => {
      if (live.current !== 'in' || held.current || !(event.target instanceof Node)) return;
      const inMenu = event.target instanceof Element && event.target.closest('[role="menu"]');
      if (!sidebar()?.contains(event.target) && !inMenu) hide();
    };
    document.addEventListener('pointermove', move);
    document.addEventListener('pointerdown', down, true);
    const all = timers.current;
    return () => {
      document.removeEventListener('pointermove', move);
      document.removeEventListener('pointerdown', down, true);
      clearTimeout(all.show);
      clearTimeout(all.hide);
      clearTimeout(all.settle);
    };
    // 只装一次；用到的现值都从 ref 里读
  }, []);

  /** 窗口最左边那条感应带 */
  const edgeProps = {
    onPointerEnter: () => {
      if (edgeOff.current) return;
      clearTimeout(timers.current.show);
      timers.current.show = window.setTimeout(show, SHOW_AFTER_MS);
    },
    onPointerLeave: () => {
      if (live.current !== 'in') clearTimeout(timers.current.show);
    },
  };

  /** 拖着内容：浮出来、拖的这一路不收（true）；放完收回（false） */
  const hold = (on: boolean) => {
    held.current = on;
    if (on) show();
    else hide();
  };

  return { state, show, hide, hold, edgeProps };
}
