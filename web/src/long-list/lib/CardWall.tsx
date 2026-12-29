// 卡片墙（小红书、Instagram 的瀑布流，第 1 段第 32 张工单，照新原型 图文.js）：几列错开排，按新到旧从左到右、每张放进最短的那一列（masonry.ts）。
// 和长列表一样只画看得见的那些（上下再各多画 OVERSCAN）：每张多高先估、画出来后量真的，量的和估的不一样就重新摆，眼前那张钉在原处。
// 宽度变了：外面那一栏正在滑着变宽变窄（详情开关、侧栏收放，endWidth.ts）就马上照变完的宽度排，卡片和那一栏用同一条曲线一起滑到新位置；
// 拖窗口、拖分隔线等宽度停下来再排、再滑（减少动态效果时直接到位）。眼前那张钉在原处，选中的那张原来看得见的换完还看得见。
// 每面墙记住看到哪（place，和长列表同一份记忆），换页回来摆回。要把哪张滚进眼里叫 reveal；键盘 ↑↓ 按眼睛看到的走（vertical：同一列正下方、正上方那张）。
// 列宽的范围从卡片墙自己的样式里读（--wall-col-min、--wall-col-w、--wall-col-max，cardWall.css 默认是图文卡片的，视频网格改成自己的；
// 上下两张隔多远 --wall-vgap，图片墙改小）；
// aligned 是一排排对齐（视频网格，第 33 张工单），不写是错开排。
// sections 是分段：每段左边一栏放它的名字（知识库的提示词墙照用途分组），左边空出多宽读 --wall-lead。
// moves 是名单里少了几张、多了几张时动着换（crossing.ts）。
import { Fragment, useImperativeHandle, useLayoutEffect, useMemo, useReducer, useRef, useState, type CSSProperties, type ReactNode, type Ref } from 'react';
import { reducedMotion, RowList, scrollParent, tokenMs, tokenPx, tokenText } from '../../parts';
import { crossOver, lookBefore, type Before } from './crossing';
import { endWidth } from './endWidth';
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
  /** 选中的那张：变宽变窄时它原来看得见，变完还看得见 */
  keep?: RowKey;
  className?: string;
  /** 读屏念的名字 */
  label: string;
  /** 卡片上面的一块（作者页的资料卡），跟着一起滚 */
  header?: ReactNode;
  /** 一排排对齐（视频网格）；不写是错开排（瀑布流） */
  aligned?: boolean;
  /** 分段：from 是这一段第一张在 rows 里排第几（从小到大），head 画在这一段左边 */
  sections?: readonly { key: string; from: number; head: ReactNode }[];
  /** 名单里少了几张、多了几张时动着换：留下的滑过去，走的淡出，来的淡入（知识库的选题） */
  moves?: boolean;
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
  const set = (name: string) => {
    const value = parseFloat(style?.getPropertyValue(name) ?? '');
    return Number.isFinite(value) ? value : undefined;
  };
  const col = (name: string, token: string) => set(name) ?? tokenPx(token);
  return {
    gap: col('--wall-gap', '--sp-16'),
    vgap: col('--wall-vgap', '--sp-24'),
    pad: col('--wall-pad', '--row-x'),
    top: tokenPx('--wall-top'),
    lead: set('--wall-lead'),
    least: set('--wall-cols-min'),
    most: set('--wall-cols-max'),
    apart: set('--wall-apart'),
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
  const laid = useRef<{ width: number; wall: Wall; order: ReadonlyMap<string, number> } | null>(null);
  /** 正在滑的那一下 */
  const flying = useRef(new WeakMap<Element, Animation>());
  /** 要动着换时，换之前画着哪几张 */
  const before = useRef<Before | null>(null);
  /** 换宽之前每段的名字停在哪 */
  const heads = useRef<number[]>([]);
  /** 每张排第几（画着的卡片上写的键是一串字）。几万张时滚一下找几十回，不能一张张比 */
  const order = useRef<{ rows: readonly R[]; at: ReadonlyMap<string, number> } | null>(null);
  if (order.current?.rows !== rows) order.current = { rows, at: new Map(rows.map((row, i) => [String(rowKey(row)), i])) };
  /** 工具栏下面那条线离滚动区顶多远 */
  const line = useRef(0);

  const breaks = props.sections?.map((one) => one.from).join(' ');
  const wall = useMemo(
    () =>
      layoutWall(
        rows.length,
        width,
        spec,
        (i, colW) => {
          const row = rows[i]!;
          const seen = measured.current.get(rowKey(row));
          return seen && Math.abs(seen.w - colW) < 0.5 ? seen.h : latest.current.estimate(row, colW);
        },
        breaks ? new Set(breaks.split(' ').map(Number)) : undefined,
      ),
    // version：量出新的高以后重算（measured 是可变的）
    [rows, rowKey, width, spec, version, breaks],
  );
  const act = useRef({ wall });
  act.current.wall = wall;
  const indexOf = (key: RowKey | undefined) => order.current!.at.get(String(key)) ?? -1;

  // 换了一批（等着的那张来了就钉它，停在第一条的位置）
  const seen = useRef(rows);
  if (seen.current !== rows) {
    seen.current = rows;
    if (props.moves && box.current) before.current = lookBefore(box.current);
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
      const i = indexOf((el as HTMLElement).dataset.cardKey);
      const spot = wall.spots[i];
      if (!spot) continue;
      const h = (el as HTMLElement).offsetHeight;
      if (Math.abs(h - spot.h) > 0.5) {
        measured.current.set(latest.current.rowKey(latest.current.rows[i]!), { w: wall.colW, h });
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
    // 变宽变窄之前滚到哪：钉回去要挪滚动条，卡片从哪滑过来连这一截一起算
    const seenTop = clamped ? mark.top : sc.scrollTop;
    const spot = pin.current ?? last.current;
    if (spot === 'top') sc.scrollTop = 0;
    else if (spot) {
      const i = indexOf(spot.key);
      if (i >= 0) sc.scrollTop = base + wall.spots[i]!.y - spot.offset;
    }
    // 换了宽、列数变了：选中的那张原来看得见的，换完还看得见（点第二排的一张，详情一开它不会掉到窗口下面去）
    const [was, keep] = [laid.current, latest.current.keep];
    if (!pin.current && was && was.width !== width && keep !== undefined) {
      const old = was.wall.spots[was.order.get(String(keep)) ?? -1], one = wall.spots[indexOf(keep)];
      /** 滚到 at 时这一张露出几成 */
      const shown = (card: Wall['spots'][number], at: number) =>
        Math.max(0, Math.min(card.y + card.h, at + sc.clientHeight - base) - Math.max(card.y, at + line.current - base)) / card.h;
      const stop = old && one && shown(one, sc.scrollTop) < shown(old, seenTop) - 0.01 ? stopOf(sc, one) : null;
      if (stop !== null) sc.scrollTop = base + one!.y - stop;
    }
    pin.current = null;
    note();
    if (last.current) remember(latest.current.place, last.current);
    slide(list, sc.scrollTop - seenTop);
    if (Math.abs(sc.scrollTop - top) >= 1) setTop(sc.scrollTop);
    const now = last.current;
    const eye = now === 'top' ? 0 : now ? indexOf(now.key) : -1;
    const told = reported.current;
    if (eye >= 0 && (!told || told.rows !== latest.current.rows || told.index !== eye)) {
      reported.current = { rows: latest.current.rows, index: eye };
      latest.current.onView?.(eye);
    }
  });

  /** 照这个宽排：先记下眼前那张，排好钉回去 */
  function lay(to: number) {
    if (Math.abs(widthNow.current - to) < 0.5) return;
    note();
    heads.current = headsOf().map((el) => el.getBoundingClientRect().top);
    widthNow.current = to;
    setWidth(to);
  }

  /** 外面那一栏正在滑着变宽变窄（详情开关、侧栏收放）：马上照变完的宽排；滑完、或者半路被拦回去，都再对一次真的宽 */
  function follow(self: HTMLElement): boolean {
    const going = endWidth(self);
    if (!going) return false;
    lay(going.to);
    if (followed.current !== going.done) {
      followed.current = going.done;
      // 滑完：变完的那一帧可能还算在过渡里，之后不再变就不会再来。
      // 被拦回去：详情刚关上又马上打开，慢的机器上宽度还一下没动，就不会再报大小——不对的话卡片墙一直照另一头的宽排着、伸出列表
      // （2026-11-26 CI 上偶发「按 ↓（第 2 下）」没过，待定第 15 张）。拦回去时有新的过渡在走就跟新的，没有就照现在的宽
      const recheck = () => {
        if (self.isConnected && !calls.current.follow(self)) calls.current.lay(self.clientWidth);
      };
      going.done.then(recheck, recheck);
    }
    return true;
  }

  /** 宽度变了、名单换了（moves）：画着的卡片从眼前的位置、大小滑到新的（图片墙同理，RowWall 的 slide）。shift 是钉回眼前那张时滚动条挪了多少。
   *  一条占整行的（知识库里只排一列的那几面）只挪不缩放：里面多是字，缩放会忽大忽小；知识点那页还照眼前的位置画连线 */
  function slide(list: HTMLOListElement, shift: number) {
    const was = laid.current, turned = before.current;
    laid.current = { width, wall, order: order.current!.at };
    before.current = null;
    if (was && turned) crossOver(list, turned, was.order, order.current!.at, shift);
    if (!was || (was.width === width && !turned) || reducedMotion()) return;
    const single = was.wall.cols === 1 && wall.cols === 1;
    const moves = [...list.children].flatMap((el) => {
      const key = (el as HTMLElement).dataset.cardKey!;
      const from = was.wall.spots[was.order.get(key) ?? -1], to = wall.spots[indexOf(key)];
      if (!from || !to || turned?.drawn.has(key) === false) return [];
      // 上一下还没滑完又来一下：接着眼前看得见的
      const m = flying.current.get(el)?.playState === 'running' ? new DOMMatrix(getComputedStyle(el).transform) : new DOMMatrix();
      const x = from.x + m.e - to.x, y = from.y + m.f - to.y + shift, k = single ? 1 : (was.wall.colW * m.a) / wall.colW;
      return Math.abs(x) < 0.5 && Math.abs(y) < 0.5 && Math.abs(k - 1) < 0.002 ? [] : [{ el, start: `translate(${x}px, ${y}px) scale(${k})` }];
    });
    const timing = { duration: tokenMs('--t-layout'), easing: tokenText('--ease-layout') };
    // 每段的名字也跟着滑；正停在顶上的本来就没动
    if (was.width !== width) headsOf().forEach((el, k) => {
      const y = (heads.current[k] ?? 0) - el.getBoundingClientRect().top;
      if (heads.current[k] !== undefined && Math.abs(y) >= 0.5) moves.push({ el, start: `translateY(${y}px)` });
    });
    for (const { el, start } of moves) flying.current.set(el, el.animate([{ transform: start }, { transform: 'none' }], timing));
  }
  const headsOf = () => [...(root.current?.querySelectorAll('.card-wall-rail > *') ?? [])];

  /** 这一张停在离滚动区顶多远才整张看得见；已经看得见的回 null。atStart：一律停在第一条的位置。
   *  往上：灰块的上沿停在第一条的位置；往下：露出整张（灰块的下沿离滚动区底边 scroll-padding-bottom） */
  function stopOf(sc: HTMLElement, one: Wall['spots'][number], atStart = false): number | null {
    const y = baseOf(sc) + one.y - sc.scrollTop;
    const lead = line.current + spec.top;
    const room = sc.clientHeight - (parseFloat(getComputedStyle(sc).scrollPaddingBottom) || 0) - spec.top;
    if (!atStart && y >= lead - 0.5 && y + one.h <= room + 0.5) return null;
    return atStart || y < lead || one.h > room - lead ? lead : room - one.h;
  }

  function reveal(key: RowKey, atStart = false) {
    const sc = area.current;
    const i = indexOf(key);
    if (!sc || i < 0) {
      coming.current = key;
      return;
    }
    coming.current = null;
    const stop = stopOf(sc, act.current.wall.spots[i]!, atStart);
    if (stop === null) return;
    pin.current = { key, offset: stop };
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
        const i = indexOf(key);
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
      // 外面那一栏正在滑着变宽变窄：照变完的宽排；不然（拖窗口、拖分隔线）等宽度停下来再排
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
      {width > 0 && props.sections && (
        <div className="card-wall-rails">
          {props.sections.map((section, k) => {
            const inside = wall.spots.slice(section.from, props.sections![k + 1]?.from);
            if (!inside.length) return null;
            const top = inside[0]!.y;
            return (
              <div key={section.key} className="card-wall-rail" style={{ top, height: Math.max(...inside.map((one) => one.y + one.h)) - top }}>
                {section.head}
              </div>
            );
          })}
        </div>
      )}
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
