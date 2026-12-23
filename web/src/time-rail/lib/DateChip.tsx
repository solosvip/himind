// 滚动时浮出的日期（DESIGN.md「十二」长列表：推文一条接一条，不插日期行）：滚到离顶 CHIP_FROM 以下才出来，写眼前那条是哪天存的；
// 停下 CHIP_HOLD 后收起。照新原型 推特.js 的 dateChip。
import { useEffect, useState, type RefObject } from 'react';
import { chipText } from './railText';

/** 滚过这么多才浮出（刚离开顶上那一屏，日期看得到，用不着） */
const CHIP_FROM = 200;
/** 停下多久收起 */
const CHIP_HOLD = 1100;

export function DateChip({ at, now, scroller }: { at: Date | null; now: Date; scroller: RefObject<HTMLElement | null> }) {
  const [on, setOn] = useState(false);
  useEffect(() => {
    const sc = scroller.current;
    if (!sc) return;
    let timer = 0;
    const scrolled = () => {
      clearTimeout(timer);
      if (sc.scrollTop < CHIP_FROM) return setOn(false);
      setOn(true);
      timer = window.setTimeout(() => setOn(false), CHIP_HOLD);
    };
    sc.addEventListener('scroll', scrolled, { passive: true });
    return () => {
      sc.removeEventListener('scroll', scrolled);
      clearTimeout(timer);
    };
  }, [scroller]);
  // 日期也写在每一条上，这颗只是看着方便，读屏不念
  return (
    <div className={on && at ? 'date-chip on' : 'date-chip'} aria-hidden="true">
      {at ? chipText(at, now) : ''}
    </div>
  );
}
