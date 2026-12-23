// 卡片墙（小红书、Instagram 的瀑布流，第 1 段第 32 张工单，照新原型 图文.js）：几列错开排，按新到旧从左到右、每张放进最短的那一列（masonry.ts）。
// 和长列表一样只画看得见的那些（上下再各多画 OVERSCAN）：每张多高先估、画出来后量真的，量的和估的不一样就重新摆，眼前那张钉在原处。
// 宽度变了：外面那一栏正在滑着变宽变窄（详情开关）就马上照变完的宽度排，卡片和那一栏用同一条曲线一起滑到新位置；拖窗口、拖分隔线、侧栏收起
// 等宽度停下来再排、再滑（减少动态效果时直接到位）。眼前那张钉在原处。
// 每面墙记住看到哪（place，和长列表同一份记忆），换页回来摆回。要把哪张滚进眼里叫 reveal；键盘 ↑↓ 按眼睛看到的走（vertical：同一列正下方、正上方那张）。
// 列宽的范围从卡片墙自己的样式里读（--wall-col-min、--wall-col-w、--wall-col-max，cardWall.css 默认是图文卡片的，视频网格改成自己的；
// 上下两张隔多远 --wall-vgap，图片墙改小）；
// aligned 是一排排对齐（视频网格，第 33 张工单），不写是错开排。
import { Fragment, useImperativeHandle, useLayoutEffect, useMemo, useReducer, useRef, useState, type CSSProperties, type ReactNode, type Ref } from 'react';
import { reducedMotion, RowList, scrollParent, tokenMs, tokenPx, tokenText } from '../../parts';
import type { RowKey } from './heights';
import type { LongListHandle } from './LongList';
import { layoutWall, vertical, visibleSpots, type Wall, type WallSpec } from './masonry';
import { recall, remember, type Spot } from './memory';
import './cardWall.css';

/** 看得见的上下各多画多少像素 */
const OVERSCAN = 900;
/** 量出来和估的不一样时最多接着重摆几遍 */
const MAX_PASSES = 6;
/** 宽度多久不变算停下来（详情滑开、拖窗口的那几帧不逐帧重排） */
const SETTLE_MS = 90;

export interface CardWallProps<R> {
  rows: readonly R[];
  rowKey(row: R): RowKey;
  /** 一张没画出来以前估它多高（colW 是列宽） */
  estimate(row: R, colW: number): number;
  /** 画一张：给一个 ListRow，把 style（摆在哪、多宽）和 data-card-key 放上去 */
  renderCard(row: R, index: number, place: { style: CSSProperties; key: RowKey }): ReactNode;
  /** 记住看到哪用的名字（每面墙一个） */
  place: string;
  /** rows 是不是从整张列表的第一条开始 */
  fromStart: boolean;
  /** 每次画完、滚完：眼前那张（露在工具栏下面、排得最前的那张）是 rows 里的第几张 */
  onView?(index: number): void;
  className?: string;
  /** 读屏念的名字 */
  label: string;
  /** 卡片上面的一块（作者页的资料卡），跟着一起滚 */
  header?: ReactNode;
  /** 一排排对齐（视频网格）；不写是错开排（瀑布流） */
  aligned?: boolean;
  /** 放在卡片墙最外面那一层上的（竖屏视频的 data-tall） */
  data?: Record<`data-${string}`, string | undefined>;
  ref?: Ref<CardWallHandle>;
}

/** 卡片墙总给 vertical；写成可有可无，好和长列表共用一个 ref（列表那边按有没有它决定 ↑↓ 怎么走） */
export interface CardWallHandle extends LongListHandle {
  /** ↑↓：同一列正下方、正上方那张；到头了是 null */
  vertical?(key: RowKey, dir: 1 | -1): RowKey | null;
}

/** 列宽从卡片墙自己的样式里读（还没画出来时读图文卡片的令牌） */
const specOf = (self: HTMLElement | null, aligned: boolean): WallSpec => {
  const style = self ? getComputedStyle(self) : null;
  const col = (name: string, token: string) => parseFloat(style?.getPropertyValue(name) ?? '') || tokenPx(token);
  return {
    gap: tokenPx('--sp-16'),
    vgap: col('--wall-vgap', '--sp-24'),
    pad: tokenPx('--row-x'),
    top: tokenPx('--wall-top'),
    min: col('--wall-col-min', '--card-col-min'),
    ideal: col('--wall-col-w', '--card-col-w'),
    max: col('--wall-col-max', '--card-col-max'),
    aligned,
  };
};

export function CardWall<R>(props: CardWallProps<R>) {
  const latest = useRef(props);
  latest.current = props;
  const { rows, rowKey } = props;
  const root = useRef<HTMLDivElement>(null);
  const box = useRef<HTMLOListElement>(null);
  const area = useRef<HTMLElement | null>(null);
  const [width, setWidth] = useState(0);
  const widthNow = useRef(0);
  /** 正跟着的那一次滑动（滑完再对一次宽，同一次只对一回） */
  const followed = useRef<Promise<unknown> | null>(null);
  const [top, setTop] = useState(0);
  /** 量出新的高以后加一，重新摆 */
  const [version, remeasured] = useReducer((n: number) => n + 1, 0);
  const [, redraw] = useReducer((n: number) => n + 1, 0);
  // 换了样式（抖音的竖屏网格和横屏的列宽不一样）跟着重读；第一次画出来以前 root 还没有，量出宽以后再读一次
  const aligned = props.aligned === true;
  const spec = useMemo(() => specOf(root.current, aligned), [props.className, props.data?.['data-tall'], aligned, width > 0]);
  const measured = useRef(new Map<RowKey, { w: number; h: number }>());
  /** 下一次摆好要钉到的那张（换页回来先是记着的那张） */
  const pin = useRef<Spot | null | undefined>(undefined);
  if (pin.current === undefined) pin.current = recall(props.place);
  /** 最近一次看清楚的眼前那张 */
  const last = useRef<Spot | null>(null);
  /** 记下 last 那一刻滚到哪、照哪一版墙（记完到画出来之间可能又滚过，见下面钉回去那里） */
  const noted = useRef<{ top: number; wall: Wall; rows: readonly R[] } | null>(null);
  const passes = useRef(0);
  /** 要滚进眼里、还不在 rows 里的那张 */
  const coming = useRef<RowKey | null>(null);
  const reported = useRef<{ rows: readonly R[]; index: number } | null>(null);
  /** 上一次摆好时每张在哪、照多宽摆的：宽度变了让卡片从那里滑过去 */
  const laid = useRef<{ width: number; at: Map<RowKey, { x: number; y: number }> } | null>(null);
  /** 工具栏下面那条线离滚动区顶多远 */
  const line = useRef(0);

  const wall = useMemo(
    () =>
      layoutWall(rows.length, width, spec, (i, colW) => {
        const row = rows[i]!;
        const seen = measured.current.get(rowKey(row));
        return seen && Math.abs(seen.w - colW) < 0.5 ? seen.h : latest.current.estimate(row, colW);
      }),
    // version：量出新的高以后重算（measured 是可变的）
    [rows, rowKey, width, spec, version],
  );
  const act = useRef({ wall });
  act.current.wall = wall;
  const indexOf = (key: RowKey) => latest.current.rows.findIndex((row) => latest.current.rowKey(row) === key);

  // 换了一批（等着的那张来了就钉它，停在第一条的位置）
  const seen = useRef(rows);
  if (seen.current !== rows) {
    seen.current = rows;
    if (coming.current !== null && indexOf(coming.current) >= 0) {
      pin.current = { key: coming.current, offset: line.current + spec.top };
      coming.current = null;
    }
  }

  /** 卡片墙的上沿在滚动内容里的哪儿 */
  const baseOf = (sc: HTMLElement) => (box.current ? box.current.getBoundingClientRect().top - sc.getBoundingClientRect().top + sc.scrollTop : 0);

  /** 眼前那张：底边过了工具栏下面那条线、排得最前的那张 */
  function spotNow(w = act.current.wall, all = latest.current.rows): Spot | null {
    const sc = area.current;
    if (!sc || !box.current) return null;
    if (sc.scrollTop < 1 && latest.current.fromStart) return 'top';
    const base = baseOf(sc);
    const eye = sc.scrollTop + line.current - base;
    const i = w.spots.findIndex((one) => one.y + one.h > eye);
    const row = all[i];
    return row === undefined ? null : { key: latest.current.rowKey(row), offset: base + w.spots[i]!.y - sc.scrollTop };
  }

  /** 记下眼前那张 */
  function note() {
    const sc = area.current;
    last.current = spotNow();
    if (sc) noted.current = { top: sc.scrollTop, wall: act.current.wall, rows: latest.current.rows };
  }

  // 每画一遍：量画着的几张，和摆的时候用的高不一样就重摆；把要钉的那张钉回去；宽度变了让卡片滑过去；报眼前那张
  useLayoutEffect(() => {
    const sc = area.current;
    const list = box.current;
    if (!sc || !list || width <= 0) return;
    // 详情开关时列表那一栏在这一次画的时候就开始滑了：不等 ResizeObserver（它要等下一帧），这里就照变完的宽排、卡片和那一栏一起滑
    // （和长列表一样，哪条路先碰上新宽度就在哪换）；换了宽会再画一遍，这一遍不用量
    if (root.current && follow(root.current) && Math.abs(widthNow.current - width) >= 0.5) return;
    let changed = false;
    for (const el of list.children) {
      const key = Number((el as HTMLElement).dataset.cardKey);
      const spot = wall.spots[indexOf(key)];
      if (!spot) continue;
      const h = (el as HTMLElement).offsetHeight;
      if (Math.abs(h - spot.h) > 0.5) {
        measured.current.set(key, { w: wall.colW, h });
        changed = true;
      }
    }
    if (changed && passes.current < MAX_PASSES) {
      passes.current += 1;
      remeasured();
      return;
    }
    passes.current = 0;
    const base = baseOf(sc);
    // 记下以后又滚过、滚动事件还没报上来（宽度停稳记了一回、React 稍后才画，中间人滚到了别处）：当人滚的，照记的时候那一版墙重新认，
    // 不然照老位置钉回去、把人拽回原处（长列表的 follow 同理）。页面变短、被浏览器往回夹到底的不算滚过
    const mark = noted.current;
    const clamped = mark !== null && sc.scrollTop < mark.top && sc.scrollTop >= sc.scrollHeight - sc.clientHeight - 1;
    if (mark && !clamped && Math.abs(sc.scrollTop - mark.top) >= 1) last.current = spotNow(mark.wall, mark.rows);
    const spot = pin.current ?? last.current;
    if (spot === 'top') sc.scrollTop = 0;
    else if (spot) {
      const i = indexOf(spot.key);
      if (i >= 0) sc.scrollTop = base + wall.spots[i]!.y - spot.offset;
    }
    pin.current = null;
    note();
    if (last.current) remember(latest.current.place, last.current);
    slide(list);
    if (Math.abs(sc.scrollTop - top) >= 1) setTop(sc.scrollTop);
    const now = last.current;
    const eye = now === 'top' ? 0 : now ? indexOf(now.key) : -1;
    const was = reported.current;
    if (eye >= 0 && (!was || was.rows !== latest.current.rows || was.index !== eye)) {
      reported.current = { rows: latest.current.rows, index: eye };
      latest.current.onView?.(eye);
    }
  });

  /** 照这个宽排：先记下眼前那张，排好钉回去 */
  function lay(to: number) {
    if (Math.abs(widthNow.current - to) < 0.5) return;
    note();
    widthNow.current = to;
    setWidth(to);
  }

  /** 外面那一栏正在滑着变宽变窄（详情开关）：马上照变完的宽排；滑完、或者半路被拦回去，都再对一次真的宽 */
  function follow(self: HTMLElement): boolean {
    const moving = endWidth(self);
    if (!moving) return false;
    lay(moving.to);
    if (followed.current !== moving.done) {
      followed.current = moving.done;
      // 滑完：变完的那一帧可能还算在过渡里，之后不再变就不会再来。
      // 被拦回去：详情刚关上又马上打开，慢的机器上宽度还一下没动，就不会再报大小——不对的话卡片墙一直照另一头的宽排着、伸出列表
      // （2026-11-26 CI 上偶发「按 ↓（第 2 下）」没过，待定第 15 张）。拦回去时有新的过渡在走就跟新的，没有就照现在的宽
      const recheck = () => {
        if (self.isConnected && !calls.current.follow(self)) calls.current.lay(self.clientWidth);
      };
      moving.done.then(recheck, recheck);
    }
    return true;
  }

  /** 宽度变了：画着的卡片从上一次摆的位置滑到新位置 */
  function slide(list: HTMLOListElement) {
    const before = laid.current;
    const at = new Map<RowKey, { x: number; y: number }>();
    wall.spots.forEach((one, i) => at.set(latest.current.rowKey(latest.current.rows[i]!), { x: one.x, y: one.y }));
    laid.current = { width, at };
    if (!before || before.width === width || reducedMotion()) return;
    const ms = tokenMs('--dur-layout');
    if (ms < 1) return;
    for (const el of list.children) {
      const key = Number((el as HTMLElement).dataset.cardKey);
      const from = before.at.get(key);
      const to = at.get(key);
      if (!from || !to || (Math.abs(from.x - to.x) < 0.5 && Math.abs(from.y - to.y) < 0.5)) continue;
      el.animate([{ transform: `translate(${from.x - to.x}px, ${from.y - to.y}px)` }, { transform: 'none' }], { duration: ms, easing: tokenText('--ease-layout') });
    }
  }

  function reveal(key: RowKey, atStart = false) {
    const sc = area.current;
    const i = indexOf(key);
    if (!sc || i < 0) {
      coming.current = key;
      return;
    }
    coming.current = null;
    const one = act.current.wall.spots[i]!;
    const y = baseOf(sc) + one.y - sc.scrollTop;
    // 往上：灰块的上沿停在第一条的位置；往下：露出整张（灰块的下沿离滚动区底边 scroll-padding-bottom）
    const lead = line.current + spec.top;
    const room = sc.clientHeight - (parseFloat(getComputedStyle(sc).scrollPaddingBottom) || 0) - spec.top;
    if (!atStart && y >= lead - 0.5 && y + one.h <= room + 0.5) return;
    pin.current = { key, offset: atStart || y < lead || one.h > room - lead ? lead : room - one.h };
    redraw();
  }

  function eyeOffset(): number | null {
    const now = spotNow();
    return now === null ? null : now === 'top' ? 0 : now.offset - line.current;
  }

  const calls = useRef({ reveal, eyeOffset, note, lay, follow });
  calls.current = { reveal, eyeOffset, note, lay, follow };
  useImperativeHandle(
    props.ref,
    () => ({
      reveal: (key, start) => calls.current.reveal(key, start),
      eyeOffset: () => calls.current.eyeOffset(),
      vertical: (key, dir) => {
        const all = latest.current.rows;
        const i = all.findIndex((row) => latest.current.rowKey(row) === key);
        const to = i < 0 ? null : vertical(act.current.wall, i, dir);
        return to === null ? null : latest.current.rowKey(all[to]!);
      },
    }),
    [],
  );

  // 找到滚动区，听它滚动、变宽变窄
  useLayoutEffect(() => {
    const sc = scrollParent(root.current);
    const self = root.current;
    if (!sc || !self) return;
    area.current = sc;
    line.current = parseFloat(getComputedStyle(sc).scrollPaddingTop) || 0;
    widthNow.current = self.clientWidth;
    setWidth(self.clientWidth);
    setTop(sc.scrollTop);
    let frame = 0;
    let timer = 0;
    const onScroll = () => {
      coming.current = null;
      if (frame) return;
      frame = requestAnimationFrame(() => {
        frame = 0;
        calls.current.note();
        if (last.current) remember(latest.current.place, last.current);
        setTop(sc.scrollTop);
      });
    };
    const resized = new ResizeObserver(() => {
      clearTimeout(timer);
      // 外面那一栏正在滑着变宽变窄：照变完的宽排；不然（拖窗口、拖分隔线、侧栏收起）等宽度停下来再排
      if (!calls.current.follow(self)) timer = window.setTimeout(() => calls.current.lay(self.clientWidth), SETTLE_MS);
    });
    sc.addEventListener('scroll', onScroll, { passive: true });
    resized.observe(self);
    return () => {
      sc.removeEventListener('scroll', onScroll);
      resized.disconnect();
      cancelAnimationFrame(frame);
      clearTimeout(timer);
      area.current = null;
    };
  }, []);

  const height = area.current?.clientHeight ?? 0;
  const shown = width > 0 ? visibleSpots(wall, top - OVERSCAN, top + height + OVERSCAN) : [];
  return (
    <div ref={root} className={props.className ? `card-wall ${props.className}` : 'card-wall'} {...props.data}>
      {props.header}
      <RowList ref={box} className="card-wall-box" aria-label={props.label} style={{ height: wall.height }}>
        {shown.map((i) => {
          const row = rows[i]!;
          const one = wall.spots[i]!;
          const key = rowKey(row);
          return <Fragment key={key}>{props.renderCard(row, i, { key, style: { left: one.x, top: one.y, width: one.w } })}</Fragment>;
        })}
      </RowList>
    </div>
  );
}

/** 外面哪一层正在用 CSS 过渡改宽度（详情开关时列表那一栏）：变完以后 self 有多宽、什么时候变完；没有在变的是 null */
function endWidth(self: HTMLElement): { to: number; done: Promise<unknown> } | null {
  for (let el: HTMLElement | null = self; el && el !== document.body; el = el.parentElement) {
    for (const anim of el.getAnimations()) {
      if (!(anim instanceof CSSTransition) || anim.transitionProperty !== 'width' || anim.playState === 'finished' || anim.playState === 'idle') continue;
      const frames = anim.effect instanceof KeyframeEffect ? anim.effect.getKeyframes() : [];
      const end = lengthOf(String(frames.at(-1)?.width ?? ''), el.parentElement);
      if (end !== null) return { to: self.clientWidth + end - parseFloat(getComputedStyle(el).width), done: anim.finished };
    }
  }
  return null;
}

/** 过渡的终点写的宽：像素照写；百分比照外面那一层放内容的宽算（列表那一栏关上详情时是 100%） */
function lengthOf(value: string, parent: HTMLElement | null): number | null {
  const n = parseFloat(value);
  if (!Number.isFinite(n)) return null;
  if (value.endsWith('px')) return n;
  if (!value.endsWith('%') || !parent) return null;
  const style = getComputedStyle(parent);
  return ((parent.clientWidth - parseFloat(style.paddingLeft) - parseFloat(style.paddingRight)) * n) / 100;
}
