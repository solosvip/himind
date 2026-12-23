// 时间轴本身（DESIGN.md「十二」，照新原型 推特.js 的 scrubber）：列表那一栏右边一条窄道，就是这个列表的滚动条。
// - 一根横线一段时间（segments.ts 分），等间距、整组上下居中；放不下时最早的几年一年一根。不到三根时藏起来（窄道照样留着）。
// - 平时很淡，「你在这里」（眼前那条所在的一段）深一点、长一点；鼠标放上去像程序坞一样放大（离指针越近越长、越深，按高斯曲线衰减），
//   旁边的玻璃浮条写这一段的时间和条数。
// - 点一下或按住拖：跳到那一段的开头。点过以后焦点在轴上：↑↓ 一段一段地跳（停在一段中间时 ↑ 先回到这一段的开头），Esc 放开焦点。
// - 鼠标停在轴上时滚轮照样滚列表。
import { useEffect, useLayoutEffect, useMemo, useRef, useState, type RefObject } from 'react';
import { countText } from '../../shared';
import { tokenPx, tokenText } from '../../parts';
import { segmentText } from './railText';
import { layoutRail, mergeYears, segmentAt, type Segment } from './segments';

/** 眼前那条是什么时候存的；before 是它前面那条（更新的）：null 是它就是最新的，undefined 是不知道（装着的这一段从它开始） */
export interface Viewing {
  at: Date;
  before: Date | null | undefined;
}

/** 放大影响多远（按间距算，大约上下各三根） */
const SIGMA = 1.5;
/** 用键盘跳过以后，浮条停多久 */
const KEY_TIP = 1200;

interface RailProps {
  segments: readonly Segment[];
  viewing: Viewing | null;
  now: Date;
  scroller: RefObject<HTMLElement | null>;
  onJump(until: Date): void;
  eyeOffset(): number | null;
}

/** 眼前那条的上沿离第一条的位置不到这么多，算停在它开头 */
const AT_TOP = 4;

export function Rail({ segments, viewing, now, scroller, onJump, eyeOffset }: RailProps) {
  const box = useRef<HTMLDivElement>(null);
  const bar = useRef<HTMLDivElement>(null);
  const ticks = useRef<Array<HTMLElement | null>>([]);
  const [area, setArea] = useState(0);
  const [tip, setTip] = useState<{ k: number; on: boolean }>({ k: -1, on: false });
  const [drag, setDrag] = useState(false);
  /** 焦点是鼠标点来的：不画焦点那一圈 */
  const [byPointer, setByPointer] = useState(false);
  const jumped = useRef(-1);
  const tipTimer = useRef(0);

  const sizes = useMemo(() => ({ step: tokenPx('--rail-step'), min: tokenPx('--rail-step-min'), pad: tokenPx('--rail-pad') }), []);
  const look = useMemo(
    () => ({ rest: tokenPx('--rail-tick'), here: tokenPx('--rail-tick-here'), max: tokenPx('--rail-tick-max'), fade: parseFloat(tokenText('--rail-fade')) || 0, fadeHere: parseFloat(tokenText('--rail-fade-here')) || 0 }),
    [],
  );
  const segs = useMemo(() => mergeYears(segments, area, sizes), [segments, area, sizes]);
  const { ys, step, height } = useMemo(() => layoutRail(segs, area, sizes), [segs, area, sizes]);
  const shown = segs.length > 2 && area > 0;
  const here = viewing ? segmentAt(segs, viewing.at) : -1;
  // 眼前那条是不是这一段的第一条（它前面那条在别的段里，或者它就是最新的）
  const headHere = !!viewing && (viewing.before === null || (viewing.before !== undefined && segmentAt(segs, viewing.before) !== here));
  // 停在这一段开头：眼前是第一条，而且它的上沿就在第一条的位置（很高的一条滚进了中间，不算）
  const atHead = () => headHere && Math.abs(eyeOffset() ?? Infinity) < AT_TOP;

  // 这一条有多高：变了重新排
  useLayoutEffect(() => {
    const el = box.current;
    if (!el) return;
    const measure = () => setArea(el.clientHeight);
    measure();
    const watch = new ResizeObserver(measure);
    watch.observe(el);
    return () => watch.disconnect();
  }, []);

  // 鼠标停在轴上时滚轮照样滚列表（横着划留给前进后退）
  useEffect(() => {
    const el = bar.current;
    if (!el) return;
    const wheel = (event: WheelEvent) => {
      const sc = scroller.current;
      if (!sc || Math.abs(event.deltaY) < Math.abs(event.deltaX)) return;
      event.preventDefault();
      sc.scrollTop += event.deltaY;
    };
    el.addEventListener('wheel', wheel, { passive: false });
    return () => el.removeEventListener('wheel', wheel);
  }, [shown, scroller]);

  useEffect(() => () => clearTimeout(tipTimer.current), []);

  function magnify(y: number) {
    const { rest, here: me, max, fade, fadeHere } = look;
    ticks.current.forEach((el, k) => {
      if (!el) return;
      const d = (ys[k]! - y) / step;
      const f = Math.exp((-d * d) / (2 * SIGMA * SIGMA));
      el.style.width = `${Math.max(k === here ? me : rest, rest + (max - rest) * f)}px`;
      el.style.opacity = String(Math.max(k === here ? fadeHere : fade, fade + (1 - fade) * f));
    });
  }
  const relax = () =>
    ticks.current.forEach((el) => {
      if (el) el.style.width = el.style.opacity = '';
    });
  const nearest = (y: number) => ys.reduce((best, v, k) => (Math.abs(v - y) < Math.abs(ys[best]! - y) ? k : best), 0);
  const yOf = (event: { clientY: number }) => event.clientY - (bar.current?.getBoundingClientRect().top ?? 0);

  function showTip(k: number) {
    clearTimeout(tipTimer.current);
    setTip({ k, on: true });
  }
  function hideTip(after = 0) {
    clearTimeout(tipTimer.current);
    tipTimer.current = window.setTimeout(() => {
      if (bar.current?.matches(':hover') || bar.current?.classList.contains('drag')) return;
      setTip((was) => ({ ...was, on: false }));
      relax();
    }, after);
  }
  function jumpTo(k: number) {
    const seg = segs[k];
    if (!seg || k === jumped.current) return;
    jumped.current = k;
    onJump(seg.to);
  }

  ticks.current.length = segs.length;
  const tipSeg = segs[tip.k];
  return (
    <div ref={box} className="time-rail">
      {shown && (
        <div
          ref={bar}
          className={['time-rail-bar', drag && 'drag', tip.on && 'tip-on', byPointer && 'by-pointer'].filter(Boolean).join(' ')}
          style={{ height }}
          tabIndex={0}
          role="slider"
          aria-orientation="vertical"
          aria-label="时间轴：点按或拖动可跳转到相应时间，按上下方向键逐段跳转"
          aria-valuemin={0}
          aria-valuemax={segs.length - 1}
          aria-valuenow={Math.max(0, here)}
          aria-valuetext={segs[here] ? segmentText(segs[here], now) : undefined}
          onPointerMove={(event) => {
            const y = yOf(event);
            const k = nearest(y);
            magnify(y);
            if (k !== tip.k || !tip.on) showTip(k);
            if (drag) jumpTo(k);
          }}
          onPointerLeave={() => hideTip()}
          onBlur={() => setByPointer(false)}
          onPointerDown={(event) => {
            if (event.button !== 0) return;
            event.preventDefault();
            setByPointer(true);
            event.currentTarget.focus({ preventScroll: true });
            event.currentTarget.setPointerCapture(event.pointerId);
            setDrag(true);
            event.currentTarget.classList.add('drag');
            jumped.current = -1;
            const y = yOf(event);
            const k = nearest(y);
            magnify(y);
            showTip(k);
            jumpTo(k);
          }}
          onPointerUp={(event) => {
            setDrag(false);
            event.currentTarget.classList.remove('drag');
            hideTip();
          }}
          onPointerCancel={(event) => {
            setDrag(false);
            event.currentTarget.classList.remove('drag');
            hideTip();
          }}
          onKeyDown={(event) => {
            if (event.key === 'Escape') {
              event.preventDefault();
              event.currentTarget.blur();
              return;
            }
            if (event.key !== 'ArrowUp' && event.key !== 'ArrowDown') return;
            event.preventDefault();
            const from = Math.max(0, here);
            const k = event.key === 'ArrowDown' ? Math.min(segs.length - 1, from + 1) : atHead() ? Math.max(0, from - 1) : from;
            jumped.current = -1;
            jumpTo(k);
            magnify(ys[k]!);
            showTip(k);
            hideTip(KEY_TIP);
          }}
        >
          {segs.map((seg, k) => (
            <i
              key={`${seg.kind}:${seg.from.getTime()}`}
              ref={(el) => {
                ticks.current[k] = el;
              }}
              className={k === here ? 'time-rail-tick here' : 'time-rail-tick'}
              style={{ top: ys[k] }}
            />
          ))}
          <span className="time-rail-tip" style={{ top: ys[tip.k] ?? 0 }} aria-hidden="true">
            {tipSeg && segmentText(tipSeg, now)}
            {tipSeg && <em>{countText(tipSeg.count)}条</em>}
          </span>
        </div>
      )}
    </div>
  );
}
