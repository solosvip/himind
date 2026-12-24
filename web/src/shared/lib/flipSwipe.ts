// 两指横划翻一张（看大图、图文的几张图、图片页放大看共用）：一次划动只翻一张，惯性里手指又划一下马上算下一次，手停了不冷却。
// 到头了这一次也算用掉。滚轮事件一个个交给它；拦不拦浏览器自己的滚动由用的地方定。
import { oneSwipe } from './oneSwipe';

/** 一次划动横着累计划过多少才翻 */
const STEP = 60;

export const flipSwipe = (flip: (dir: 1 | -1) => void) =>
  oneSwipe<{ moved: number }>({
    restartDuringMomentum: true,
    cooldownAfterEnd: 0,
    beginGesture: () => ({ moved: 0 }),
    onStart: (cur, _event, again) => {
      if (again) cur.moved = 0;
    },
    onWheel: (cur, event, mark) => {
      if (mark.used()) return;
      cur.moved += event.deltaX;
      if (Math.abs(cur.moved) < STEP) return;
      flip(cur.moved > 0 ? 1 : -1);
      mark.use();
    },
  });
