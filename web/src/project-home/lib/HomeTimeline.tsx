// 首页的时间轴（GitHub这条线第 11 张，照搬 HiGitHub 的 timeline）：一个月一根柱子，高低是那个月收了几个；给了条件时，对得上的那一截是深色。
// 点一个月、按住拖一段，墙就只留那一段；再点一次那个月取消。键盘：← → 换一个月，按着 ⇧ 是加长，Esc 取消。
// 鼠标停在墙上一块时，它那个月下面亮一个点（mark）。
import { useImperativeHandle, useLayoutEffect, useMemo, useRef, useState, type KeyboardEvent, type PointerEvent, type Ref } from 'react';
import { tokenPx } from '../../parts';
import { barAt, barHeight, barPlaces, yearMarks } from './timelineBars';
import { monthOf } from './timeCue';
import './homeTimeline.css';

export type MonthSpan = readonly [from: number, to: number];
export interface TimelineHandle {
  mark(month: number | null): void;
}

export interface HomeTimelineProps {
  /** 从哪个月画到哪个月 */
  first: number;
  last: number;
  width: number;
  months: ReadonlyMap<number, number>;
  lit: ReadonlyMap<number, number> | null;
  selected: MonthSpan | null;
  onSelect(span: MonthSpan | null): void;
  ref?: Ref<TimelineHandle>;
}

const monthText = (key: number) => `${monthOf(key).getFullYear()} 年 ${monthOf(key).getMonth() + 1} 月`;

export function HomeTimeline({ first, last, width, months, lit, selected, onSelect, ref }: HomeTimelineProps) {
  const plot = useRef<HTMLDivElement>(null);
  const [hover, setHover] = useState<number | null>(null);
  const [mark, setMark] = useState<number | null>(null);
  const [dragging, setDragging] = useState(false);
  const [byPointer, setByPointer] = useState(false);
  const drag = useRef<{ start: number; last: number; moved: boolean } | null>(null);
  useImperativeHandle(ref, () => ({ mark: setMark }), []);

  const count = last - first + 1;
  const places = useMemo(() => barPlaces(count, width), [count, width]);
  const sizes = useMemo(() => ({ min: tokenPx('--home-bar-min'), max: tokenPx('--home-bar-max') }), []);
  const most = Math.max(1, ...months.values());
  const years = useMemo(() => yearMarks(first, places, width), [first, places, width]);
  const at = (event: PointerEvent) => first + barAt(event.clientX - plot.current!.getBoundingClientRect().left, places);
  const span = (a: number, b: number): MonthSpan => [Math.min(a, b), Math.max(a, b)];

  function down(event: PointerEvent<HTMLDivElement>) {
    if (event.button !== 0) return;
    const month = at(event);
    drag.current = { start: month, last: month, moved: false };
    event.currentTarget.setPointerCapture(event.pointerId);
    event.currentTarget.focus({ preventScroll: true });
    setDragging(true);
    setByPointer(true);
    event.preventDefault();
  }
  function move(event: PointerEvent<HTMLDivElement>) {
    const month = at(event), now = drag.current;
    setHover(month);
    if (!now || month === now.last) return;
    now.last = month;
    now.moved = true;
    onSelect(span(now.start, month));
  }
  function up(event: PointerEvent<HTMLDivElement>) {
    const now = drag.current;
    drag.current = null;
    setDragging(false);
    if (!now || now.moved || event.type === 'pointercancel') return;
    const again = selected && selected[0] === now.start && selected[1] === now.start;
    onSelect(again ? null : span(now.start, now.start));
  }
  function onKeyDown(event: KeyboardEvent) {
    setByPointer(false);
    const clamp = (month: number) => Math.max(first, Math.min(last, month));
    if (event.key === 'Escape' && selected) onSelect(null);
    else if (event.key === 'ArrowLeft' || event.key === 'ArrowRight') {
      const step = event.key === 'ArrowLeft' ? -1 : 1;
      if (!selected) onSelect([last, last]);
      else if (event.shiftKey) onSelect(step < 0 ? [clamp(selected[0] - 1), selected[1]] : [selected[0], clamp(selected[1] + 1)]);
      else onSelect([clamp(selected[0] + step), clamp(selected[0] + step)]);
    } else return;
    event.preventDefault();
    event.stopPropagation();
  }

  const { xs, bar } = places;
  // 选中的那一段左右各比柱子多出一点，到了最边上就贴边
  const box = selected && {
    left: Math.max(0, xs[Math.max(0, selected[0] - first)]! - 4),
    right: Math.min(width, xs[Math.min(count - 1, selected[1] - first)]! + bar + 4),
  };
  return (
    <div className="home-time" data-lit={lit ? '' : undefined}>
      <div
        ref={plot}
        className="home-time-plot part-focus"
        role="slider"
        tabIndex={0}
        aria-label="按收藏时间筛选"
        aria-valuemin={0}
        aria-valuemax={count - 1}
        aria-valuenow={(selected?.[1] ?? last) - first}
        aria-valuetext={selected ? `${monthText(selected[0])}到 ${monthText(selected[1])}` : '全部时间'}
        data-dragging={dragging || undefined}
        data-by-pointer={byPointer || undefined}
        onBlur={() => setByPointer(false)}
        onPointerDown={down}
        onPointerMove={move}
        onPointerUp={up}
        onPointerCancel={up}
        onPointerLeave={() => !drag.current && setHover(null)}
        onKeyDown={onKeyDown}
      >
        {box && <div className="home-time-span" style={{ left: box.left, width: box.right - box.left }} />}
        {xs.map((left, i) => {
          const month = first + i, total = months.get(month) ?? 0;
          return (
            <div
              key={month}
              className="home-time-month"
              style={{ left, width: bar }}
              data-out={(selected && (month < selected[0] || month > selected[1])) || undefined}
              data-hover={hover === month || undefined}
              data-mark={mark === month || undefined}
            >
              <i style={{ height: barHeight(total, most, sizes) }} />
              {lit && <i className="home-time-hit" style={{ height: barHeight(lit.get(month) ?? 0, most, sizes) }} />}
            </div>
          );
        })}
        {hover !== null && (
          <Tip month={hover} at={xs[hover - first]! + bar / 2} width={width} total={months.get(hover) ?? 0} hit={lit ? (lit.get(hover) ?? 0) : null} />
        )}
      </div>
      <div className="home-time-years" aria-hidden="true">
        {years.map(({ x, year }) => (
          <span key={year} style={{ left: x }}>
            {year}
          </span>
        ))}
      </div>
    </div>
  );
}

/** 停在一根上时，上面的小条：哪个月、几个；不伸出两头 */
function Tip({ month, at, width, total, hit }: { month: number; at: number; width: number; total: number; hit: number | null }) {
  const self = useRef<HTMLDivElement>(null);
  useLayoutEffect(() => {
    const el = self.current;
    if (!el) return;
    const half = el.offsetWidth / 2;
    el.style.left = `${Math.round(Math.max(half, Math.min(width - half, at)) - half)}px`;
  });
  return (
    <div ref={self} className="home-time-tip">
      <b>{monthText(month)}</b>
      <span>{hit === null ? `${total} 个` : `符合 ${hit} 个，共 ${total} 个`}</span>
    </div>
  );
}
