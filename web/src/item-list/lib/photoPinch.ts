// 图片墙上双指开合（图片页第 01 张）：张开大一档、捏拢小一档。网页里有两种说法，外框给哪种都认：
// 按着 ⌃ 的滚轮（一点点地给，攒够 STEP 换一档），Safari 那一套 gesture（给的是比开始时大了几倍）。
import { zoomBy } from './photoZoom';

/** 攒多少换一档 */
const STEP = 32;
/** 比上一档张开、捏拢到几倍换一档 */
const OPEN = 1.25;
const CLOSE = 0.8;

type Gesture = Event & { scale: number };

/** 在 el 上认；回一个收拾的 */
export function listenPinch(el: HTMLElement): () => void {
  let saved = 0;
  let from = 1;
  const wheel = (event: WheelEvent) => {
    if (!event.ctrlKey) return;
    event.preventDefault();
    // 换了方向从头攒
    if (saved * event.deltaY < 0) saved = 0;
    saved += event.deltaY;
    if (Math.abs(saved) < STEP) return;
    zoomBy(saved < 0 ? 1 : -1);
    saved = 0;
  };
  const start = (event: Event) => {
    event.preventDefault();
    from = 1;
  };
  const change = (event: Event) => {
    event.preventDefault();
    const { scale } = event as Gesture;
    const grown = scale / from;
    if (grown < OPEN && grown > CLOSE) return;
    zoomBy(grown > 1 ? 1 : -1);
    from = scale;
  };
  el.addEventListener('wheel', wheel, { passive: false });
  el.addEventListener('gesturestart', start);
  el.addEventListener('gesturechange', change);
  return () => {
    el.removeEventListener('wheel', wheel);
    el.removeEventListener('gesturestart', start);
    el.removeEventListener('gesturechange', change);
  };
}
