// 图片墙（图片页第 01 张，照原型「一行行对齐」）：每行一样高、左右顶到边，怎么排在 photoRows.ts，这里管画和滚。
// - 每张多高照原图的宽高算得准，不用画出来再量；只画看得见的那些（上下各多画 OVERSCAN）。
// - 多宽由外壳给（width 是变完以后的宽）：侧栏一开一合就照新的宽排、一次滑到位，不等它停下来再抖一下；拖窗口时一帧帧直接到位。
// - 换一档大小（zoom）、换宽：每张从原来的位置滑到新位置，指着的那张（keep）停在原来的高度，没有指着的就是正中那张；
//   滑得远的从别的图底下过去。本来在最顶上的还在最顶上。换了一批数据只钉住眼前那张，不滑。
// - 分了段的（按月）：标题停在工具栏下沿，下一段来了再顶走。图很少时不分段（photoRows.ts 定）。
// - 记住看到哪、滚进眼里、↑↓ 按眼睛看到的走，和卡片墙（CardWall.tsx）同一套对外的样子。
import { Fragment, useImperativeHandle, useLayoutEffect, useMemo, useReducer, useRef, useState, type CSSProperties, type ReactNode, type Ref } from 'react';
import { reducedMotion, RowList, scrollParent, tokenMs, tokenPx, tokenText } from '../../parts';
import type { CardWallHandle } from './CardWall';
import type { RowKey } from './heights';
import { recall, remember, type Spot } from './memory';
import { layoutPhotos, photoStep, photoSteps, type PhotoBox, type PhotoSize, type PhotoWall } from './photoRows';
import './rowWall.css';

/** 看得见的上下各多画多少像素 */
const OVERSCAN = 640;

export interface RowWallProps<R> {
  rows: readonly R[];
  rowKey(row: R): RowKey;
  /** 原图多大 */
  sizeOf(row: R): PhotoSize;
  /** 这一栏多宽（变完以后的） */
  width: number;
  /** 比默认那一档大几档（负的是小几档） */
  zoom: number;
  /** 换档时停在原来高度的那张；没有就是正中那张 */
  keep?(): RowKey | null;
  /** 一共几档、现在第几档（从 0 起，小的在前）：给滑块 */
  onSteps?(steps: { count: number; at: number; start: number }): void;
  /** 分段：这一段是第几张到第几张（不含），标题里写什么 */
  sections?: readonly { key: string; from: number; to: number; head: ReactNode }[];
  /** 画一张：把 style（摆在哪、多大）和 data-card-key 放上去 */
  renderTile(row: R, index: number, place: { style: CSSProperties; key: RowKey; box: PhotoBox }): ReactNode;
  place: string;
  /** rows 是不是从整张列表的第一条开始 */
  fromStart: boolean;
  /** 眼前那张是 rows 里的第几张 */
  onView?(index: number): void;
  /** 找到滚动区了（双指开合这些要在整块地方认）；回一个收拾的 */
  onArea?(area: HTMLElement): () => void;
  label: string;
  className?: string;
  header?: ReactNode;
  ref?: Ref<CardWallHandle>;
}

interface Laid<R> {
  wall: PhotoWall;
  rows: readonly R[];
  order: ReadonlyMap<string, number>;
  inner: number;
  zoom: number;
}

export function RowWall<R>(props: RowWallProps<R>) {
  const { rows, rowKey, zoom, sections } = props;
  const latest = useRef(props);
  latest.current = props;
  const root = useRef<HTMLDivElement>(null);
  const box = useRef<HTMLOListElement>(null);
  const area = useRef<HTMLElement | null>(null);
  const [view, setView] = useState({ height: 0, bar: 0 });
  const [top, setTop] = useState(0);
  const [, redraw] = useReducer((n: number) => n + 1, 0);
  const spec = useMemo(() => {
    const [gap, head, between] = [tokenPx('--sp-16'), tokenPx('--photo-head-h'), tokenPx('--sp-32')];
    return { gap, head, between, pad: tokenPx('--row-x'), top: tokenPx('--wall-top') };
  }, []);
  /** 工具栏下面那条线离滚动区顶多远；工具栏的下沿（标题停在那儿） */
  const line = useRef(0);
  const bar = useRef(0);
  /** 墙的上沿在滚动内容里的哪儿（上面可能还有说明、资料卡） */
  const [lead, setLead] = useState(0);

  const pin = useRef<Spot | null | undefined>(undefined);
  if (pin.current === undefined) pin.current = recall(props.place);
  /** 要滚进眼里、还不在 rows 里的那张 */
  const coming = useRef<RowKey | null>(null);
  /** 最近一次看清楚时滚到哪 */
  const noted = useRef(0);
  const laid = useRef<Laid<R> | null>(null);
  const reported = useRef<{ rows: readonly R[]; index: number } | null>(null);
  /** 正在滑的那一下：原来看得见、滑完就不在眼前的那几张也先画着 */
  const [leaving, setLeaving] = useState<ReadonlySet<string> | null>(null);
  const settled = useRef(0);

  const order = useMemo(() => new Map(rows.map((row, i) => [String(rowKey(row)), i])), [rows, rowKey]);
  const inner = Math.max(0, Math.round(props.width - spec.pad * 2 - view.bar));
  const sizes = useMemo(() => rows.map((row) => latest.current.sizeOf(row)), [rows]);
  const room = Math.max(0, view.height - line.current - spec.top - tokenPx('--sp-24'));
  const steps = useMemo(() => photoSteps(sizes, inner, room, spec.gap), [sizes, inner, room, spec]);
  const at = Math.min(steps.list.length - 1, Math.max(0, steps.start + zoom));
  const wall = useMemo(
    () => (inner > 0 && view.height > 0 ? layoutPhotos(sizes, inner, steps.list[at]!, spec, sections) : { boxes: [], heads: [], height: 0 }),
    [sizes, inner, view.height, steps, at, spec, sections],
  );
  useLayoutEffect(() => latest.current.onSteps?.({ count: steps.list.length, at, start: steps.start }), [steps, at]);

  /** 墙的上沿在滚动内容里的哪儿 */
  const baseOf = (sc: HTMLElement) => (box.current ? box.current.getBoundingClientRect().top - sc.getBoundingClientRect().top + sc.scrollTop : 0);
  /** 滚到 from 时，露在工具栏下面、排得最前的那张 */
  function eyeAt(w: PhotoWall, from: number, base: number): number {
    const eye = from + line.current - base;
    return w.boxes.findIndex((one) => one.y + one.h > eye);
  }
  function spotNow(): Spot | null {
    const sc = area.current;
    const now = laid.current;
    if (!sc || !now) return null;
    if (sc.scrollTop < 1 && latest.current.fromStart) return 'top';
    const base = baseOf(sc);
    const i = eyeAt(now.wall, sc.scrollTop, base);
    return i < 0 ? null : { key: latest.current.rowKey(now.rows[i]!), offset: base + now.wall.boxes[i]!.y - sc.scrollTop };
  }

  /** 看得见的是哪几张 */
  const seenIn = (w: PhotoWall, from: number, spare: number) => {
    const high = view.height;
    const out: number[] = [];
    w.boxes.forEach((one, i) => {
      if (one.y + one.h > from - spare && one.y < from + high + spare) out.push(i);
    });
    return out;
  };

  // 摆好了（第一次、换宽、换档、换了一批、要滚到哪张）：定滚到哪，该滑的滑
  useLayoutEffect(() => {
    const sc = area.current;
    if (!sc || !wall.boxes.length) return;
    const was = laid.current;
    const now: Laid<R> = { wall, rows, order, inner, zoom };
    laid.current = now;
    const base = baseOf(sc);
    if (Math.abs(base - lead) >= 1) setLead(base);
    // 墙变矮、被浏览器往回夹到底的，照夹之前的位置算；人自己滚过的照现在的
    const clamped = sc.scrollTop < noted.current && sc.scrollTop >= sc.scrollHeight - sc.clientHeight - 1;
    const from = clamped ? noted.current : sc.scrollTop;
    const arrived = coming.current !== null && order.has(String(coming.current));
    if (arrived) {
      pin.current = { key: coming.current!, offset: line.current + spec.top + (wall.heads.length ? spec.head : 0) };
      coming.current = null;
    }
    const spot = pin.current;
    pin.current = null;
    if (spot === 'top') sc.scrollTop = 0;
    else if (spot) {
      const i = order.get(String(spot.key));
      if (i !== undefined) sc.scrollTop = base + wall.boxes[i]!.y - spot.offset;
    } else if (was && was.wall !== wall) {
      const kept = keptBy(was, now, from, base);
      if (kept !== null) sc.scrollTop = kept;
      if (was.rows === rows) slide(was, now, from, sc.scrollTop);
    }
    noted.current = sc.scrollTop;
    report();
    if (Math.abs(sc.scrollTop - top) >= 1) setTop(sc.scrollTop);
  });

  /** 换了摆法以后滚到哪，眼前的才不跳 */
  function keptBy(was: Laid<R>, now: Laid<R>, from: number, base: number): number | null {
    if (from < 1 && latest.current.fromStart && was.rows === now.rows) return 0;
    if (from < 1 && latest.current.fromStart) return null;
    const zoomed = was.zoom !== now.zoom;
    const held = zoomed ? (latest.current.keep?.() ?? null) : null;
    const middle = from + sizeOfView() / 2 - base;
    let i = held === null ? -1 : (was.order.get(String(held)) ?? -1);
    if (i < 0) i = zoomed ? nearest(was.wall, middle) : eyeAt(was.wall, from, base);
    // 原来那张不在了：往后找还在的
    for (; i >= 0 && i < was.rows.length; i++) {
      const to = now.order.get(String(rowKey(was.rows[i]!)));
      if (to === undefined) continue;
      const [a, b] = [was.wall.boxes[i]!, now.wall.boxes[to]!];
      return zoomed ? from + b.y + b.h / 2 - a.y - a.h / 2 : from + b.y - a.y;
    }
    return null;
  }
  const sizeOfView = () => area.current?.clientHeight ?? 0;

  function slide(was: Laid<R>, now: Laid<R>, from: number, to: number) {
    const ms = tokenMs('--t-layout');
    const still = reducedMotion() || ms < 1 || root.current?.closest('[data-resizing]') !== null;
    if (still || (was.inner === now.inner && was.zoom === now.zoom)) return;
    const base = area.current ? baseOf(area.current) : 0;
    const keys = [...seenIn(was.wall, from - base, 0), ...seenIn(now.wall, to - base, 0)].map((i) => String(rowKey(rows[i]!)));
    // 上一下还没滑完又来一下：从眼前看得见的位置接着滑
    const seen = new Map<string, DOMMatrix>();
    for (const el of flying()) seen.set(el.dataset.cardKey ?? `#${el.dataset.headKey}`, new DOMMatrix(getComputedStyle(el).transform));
    move.current = { was, now, shift: to - from, ms, seen };
    setLeaving(new Set([...keys, ...seen.keys()]));
    clearTimeout(settled.current);
    settled.current = window.setTimeout(() => setLeaving(null), ms + 40);
  }

  /** 能滑的：每一张、每个月的标题 */
  const movers = () => [...(root.current?.querySelectorAll<HTMLElement>('.row-wall-box > *, [data-head-key]') ?? [])];
  const running = useRef(new WeakMap<HTMLElement, Animation>());
  const flying = () => movers().filter((el) => running.current.get(el)?.playState === 'running');

  // 要滑的那几张都画出来了：一起从原来的位置滑过去
  const move = useRef<{ was: Laid<R>; now: Laid<R>; shift: number; ms: number; seen: Map<string, DOMMatrix> } | null>(null);
  useLayoutEffect(() => {
    const it = move.current;
    move.current = null;
    if (!it || !box.current) return;
    const how = { duration: it.ms, easing: tokenText('--ease-layout') };
    for (const el of movers()) {
      const { cardKey: key, headKey } = el.dataset;
      const boxOf = ({ wall: w, order: o }: Laid<R>) => (key === undefined ? w.heads.find((head) => head.key === headKey) : w.boxes[o.get(key) ?? -1]);
      const [a, b] = [boxOf(it.was), boxOf(it.now)];
      if (!a || !b) continue;
      const m = it.seen.get(key ?? `#${headKey}`) ?? new DOMMatrix();
      const x = ('x' in a && 'x' in b ? a.x - b.x : 0) + m.e;
      const y = a.y - b.y + it.shift + m.f;
      const size = 'w' in a && 'w' in b ? ` scale(${(a.w * m.a) / b.w}, ${(a.h * m.d) / b.h})` : '';
      // 滑得远的从别的底下过去
      if (size) el.style.zIndex = String(-Math.min(999, Math.round(Math.hypot(x, y))));
      running.current.get(el)?.cancel();
      const run = el.animate([{ transform: `translate(${x}px, ${y}px)${size}` }, { transform: 'none' }], how);
      running.current.set(el, run);
      void run.finished.then(
        () => el.style.removeProperty('z-index'),
        () => undefined,
      );
    }
  }, [leaving]);
  useLayoutEffect(() => () => clearTimeout(settled.current), []);

  /** 记下看到哪、告诉外面眼前是哪张 */
  function report() {
    const spot = spotNow();
    if (!spot) return;
    remember(latest.current.place, spot);
    const now = laid.current!;
    const index = spot === 'top' ? 0 : now.order.get(String(spot.key))!;
    if (reported.current?.rows === now.rows && reported.current.index === index) return;
    reported.current = { rows: now.rows, index };
    latest.current.onView?.(index);
  }

  function reveal(key: RowKey, atStart = false) {
    const sc = area.current;
    const now = laid.current;
    const i = now?.order.get(String(key));
    if (!sc || !now || i === undefined) {
      coming.current = key;
      return;
    }
    coming.current = null;
    const one = now.wall.boxes[i]!;
    const y = baseOf(sc) + one.y - sc.scrollTop;
    const lead = line.current + (now.wall.heads.length ? spec.head : 0) + spec.top;
    const low = sc.clientHeight - (parseFloat(getComputedStyle(sc).scrollPaddingBottom) || 0) - spec.top;
    if (!atStart && y >= lead - 0.5 && y + one.h <= low + 0.5) return;
    pin.current = { key, offset: atStart || y < lead || one.h > low - lead ? lead : low - one.h };
    redraw();
  }

  const calls = useRef({ reveal, report, spotNow });
  calls.current = { reveal, report, spotNow };
  useImperativeHandle(
    props.ref,
    () => ({
      reveal: (key, start) => calls.current.reveal(key, start),
      eyeOffset: () => {
        const now = calls.current.spotNow();
        return now === null ? null : now === 'top' ? 0 : now.offset - line.current - (laid.current?.wall.heads.length ? spec.head : 0);
      },
      vertical: (key, dir) => {
        const now = laid.current;
        const i = now?.order.get(String(key));
        const to = !now || i === undefined ? null : photoStep(now.wall, i, dir > 0 ? 'down' : 'up');
        return to === null ? null : latest.current.rowKey(now!.rows[to]!);
      },
    }),
    [],
  );

  // 找到滚动区，听它滚动、变高变矮
  useLayoutEffect(() => {
    const sc = scrollParent(root.current);
    if (!sc) return;
    area.current = sc;
    line.current = parseFloat(getComputedStyle(sc).scrollPaddingTop) || 0;
    bar.current = parseFloat(getComputedStyle(sc).paddingTop) || 0;
    const measure = () => {
      const next = { height: sc.clientHeight, bar: sc.offsetWidth - sc.clientWidth };
      setView((was) => (was.height === next.height && was.bar === next.bar ? was : next));
    };
    measure();
    let frame = 0;
    const onScroll = () => {
      coming.current = null;
      if (frame) return;
      frame = requestAnimationFrame(() => {
        frame = 0;
        noted.current = sc.scrollTop;
        calls.current.report();
        setTop(sc.scrollTop);
      });
    };
    const resized = new ResizeObserver(measure);
    sc.addEventListener('scroll', onScroll, { passive: true });
    resized.observe(sc);
    const leave = latest.current.onArea?.(sc);
    return () => {
      leave?.();
      sc.removeEventListener('scroll', onScroll);
      resized.disconnect();
      cancelAnimationFrame(frame);
      area.current = null;
    };
  }, []);

  const from = top - (lead || line.current + spec.top);
  /** 标题停在工具栏下沿了没有：滚过了它、还没滚出它这一段 */
  const stuck = (head: { y: number; h: number }) => from + bar.current >= head.y && from + bar.current < head.y + head.h;
  const shown = new Set(seenIn(wall, from, OVERSCAN));
  for (const key of leaving ?? []) {
    const i = order.get(key);
    if (i !== undefined) shown.add(i);
  }
  // 刚换了摆法的这一回：原来看得见的先都留着（下面定了滚到哪才知道谁滑走），不拆了重画，图不会闪一下
  const last = laid.current;
  if (last && last.wall !== wall && last.rows === rows) for (const i of seenIn(last.wall, from, 0)) shown.add(i);
  return (
    <div ref={root} className={props.className ? `row-wall ${props.className}` : 'row-wall'} data-moving={leaving ? '' : undefined}>
      {props.header}
      <div className="row-wall-inner" style={{ height: wall.height }}>
        {wall.heads.map((head, k) => (
          <div key={head.key} className="row-wall-sec" style={{ top: head.y, height: head.h }}>
            <div className="row-wall-head" data-head-key={head.key} data-stuck={stuck(head) ? '' : undefined}>
              {sections?.[k]?.head}
            </div>
          </div>
        ))}
        <RowList ref={box} className="row-wall-box" aria-label={props.label}>
          {[...shown].sort((a, b) => a - b).map((i) => {
            const row = rows[i]!;
            const one = wall.boxes[i];
            if (!one) return null;
            const key = rowKey(row);
            const style = { left: one.x, top: one.y, width: one.w, height: one.h };
            return <Fragment key={key}>{props.renderTile(row, i, { key, box: one, style })}</Fragment>;
          })}
        </RowList>
      </div>
    </div>
  );
}

/** 离这一条线最近的是哪张 */
function nearest(wall: PhotoWall, line: number): number {
  let best = -1;
  let gap = Infinity;
  wall.boxes.forEach((one, i) => {
    const off = Math.abs(one.y + one.h / 2 - line);
    if (off < gap) {
      gap = off;
      best = i;
    }
  });
  return best;
}
