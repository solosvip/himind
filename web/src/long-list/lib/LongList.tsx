// 长列表（DESIGN.md「规模」，照 新原型/虚拟列表.js）：只画滚动区里看得见的那几十行（上下再各多画 OVERSCAN），没画的用上下两块空白撑出高度。
// 行高不固定：先估、画出来后量真实的（heights.ts）。眼前那一行（露在工具栏下面的第一行）只在人滚动时换：
// 量完、换了一批行（分段装的往上往下接着装）、宽度变了、某一行自己变高了，都把它钉回屏幕上原来的位置，画面不跳。
// 停在整张列表最顶上时不钉：新来的出现在最上面。
// 每个列表记住看到哪（place，memory.ts）：滚完记一笔，换页回来（列表重新挂上）摆回原处。换 place 要换一个 LongList（给它 key）。
// 滚动区是外面那一栏的：离列表最近、能上下滚的那一层，列表自己找；工具栏下面那条线照滚动区的 scroll-padding-top。
// 要把哪一行滚进眼里（键盘换着看、时间轴跳过去），叫 ref 上的 reveal：它给一个要钉的行，和钉回去走同一条路，不直接改滚动位置。
// header：列表最上面的一块（作者页的资料卡，第 14 张工单），画在第一行上面、跟着一起滚；它变高变矮也重新量、钉回眼前那一行。
import { Fragment, useImperativeHandle, useLayoutEffect, useMemo, useReducer, useRef, useState, type ReactNode, type Ref } from 'react';
import { flushSync } from 'react-dom';
import { RowList, scrollParent } from '../../parts';
import { createHeights, type RowKey } from './heights';
import { recall, remember, type Spot } from './memory';
import './longList.css';

/** 看得见的上下各多画多少像素（滚快了也不露白） */
const OVERSCAN = 900;
/** 一次滚动、换批以后最多接着再画几遍去对准（估的和量的差得多时要多画一两遍；防来回画个没完） */
const MAX_PASSES = 6;
/** 报眼前那一行时，往工具栏下面那条线下多认几像素：把一行钉在线上时，上一行的下沿也压在线上，
 *  行高带小数、滚动位置取整，差零点几像素就认成上一行（时间轴跳到一段的开头，「你在这里」还亮在上一段） */
const EYE_SLACK = 4;

export interface LongListProps<R> {
  rows: readonly R[];
  rowKey(row: R): RowKey;
  /** 一行没画出来以前估它多高（width 是滚动区里放内容的宽） */
  estimate(row: R, width: number): number;
  /** 画一行：给一个 ListRow（RowList 里的一项）；index 是它在 rows 里排第几 */
  renderRow(row: R, index: number): ReactNode;
  /** 记住看到哪用的名字（每个列表一个，比如页面）：换页回来照它摆回 */
  place: string;
  /** rows 是不是从整张列表的第一条开始：是，停在最顶上时新来的出现在最上面；不是（分段装的中间一段），停在顶上也钉住眼前那条 */
  fromStart: boolean;
  /** 每次画完、滚完：眼前那一行（露在工具栏下面的第一行）是 rows 里的第几行 */
  onView?(index: number): void;
  className?: string;
  /** 读屏念的列表名字 */
  label: string;
  /** 第一行上面的一块，跟着列表滚 */
  header?: ReactNode;
  ref?: Ref<LongListHandle>;
}

export interface LongListHandle {
  /** 把这一行滚进眼里（DESIGN.md「布局」列表的开头）：整条本来就看得见的不动；在上面、钻到工具栏底下的，停在第一条的位置（工具栏下面那条线）；
   *  在下面的露出下沿，离滚动区底边 scroll-padding-bottom，太高放不下也停在第一条的位置。
   *  还不在 rows 里的（数据正在装以它为中心的一段），来了停在第一条的位置；等着时人先滚了就算了。
   *  start：不管看不看得见，都停在第一条的位置（时间轴跳到一段的开头） */
  reveal(key: RowKey, start?: boolean): void;
  /** 眼前那一行的上沿离工具栏下面那条线多远：0 是正好停在第一条的位置，负的是滚进了它中间；还没画出来是 null */
  eyeOffset(): number | null;
}

/** 滚动区的样子：滚到哪、多高、列表第一行在滚动内容里的哪儿、工具栏下面那条线离滚动区顶多远 */
interface View {
  top: number;
  height: number;
  base: number;
  line: number;
}

/** 页面上画着的是哪一批里的哪几行 */
interface Drawn<R> {
  rows: readonly R[];
  start: number;
  end: number;
}

export function LongList<R>(props: LongListProps<R>) {
  const latest = useRef(props);
  latest.current = props;
  const { rows } = props;
  const heights = useMemo(
    () => createHeights<R>((row) => latest.current.rowKey(row), (row, width) => latest.current.estimate(row, width)),
    [],
  );
  const root = useRef<HTMLDivElement>(null);
  const header = useRef<HTMLDivElement>(null);
  const head = useRef<HTMLDivElement>(null);
  const tail = useRef<HTMLDivElement>(null);
  const body = useRef<HTMLOListElement>(null);
  const area = useRef<HTMLElement | null>(null);
  const [scroller, setScroller] = useState<HTMLElement | null>(null);
  const [, redraw] = useReducer((n: number) => n + 1, 0);
  const view = useRef<View>({ top: 0, height: 0, base: 0, line: 0 });
  /** 下一次画完要钉到的那一行，钉好就清掉（换页回来先是记着的那一行）；没有就钉 last */
  const pin = useRef<Spot | null | undefined>(undefined);
  if (pin.current === undefined) pin.current = recall(props.place);
  /** 最近一次看清楚的眼前那一行：人滚完、钉好以后记一笔 */
  const last = useRef<Spot | null>(null);
  /** 行高是照多宽估的、量的（滚动区里放内容的宽：不算左右的内边距，比如给时间轴让出的窄道） */
  const width = useRef(0);
  /** 滚动区左右的内边距加起来 */
  const inset = useRef(0);
  const widthOf = (sc: HTMLElement) => sc.clientWidth - inset.current;
  /** 钉回去时改成的滚动位置：下一帧会报一次「滚了」，那不是人滚的 */
  const wrote = useRef<number | null>(null);
  /** 被浏览器往回夹之前滚到哪：跳得远、眼前没有哪一行可钉时，垫好空白照它还回去 */
  const cut = useRef<number | null>(null);
  const seen = useRef<readonly R[] | null>(null);
  const drawn = useRef<Drawn<R>>({ rows, start: 0, end: -1 });
  /** 上一次钉好时画着的是哪几行 */
  const settled = useRef<Drawn<R> | null>(null);
  const passes = useRef(0);
  const reported = useRef<{ rows: readonly R[]; index: number } | null>(null);
  /** 要滚进眼里、还不在 rows 里的那一行 */
  const coming = useRef<RowKey | null>(null);

  const indexOf = (list: readonly R[], key: RowKey) => list.findIndex((row) => latest.current.rowKey(row) === key);

  // 换了一批行（页面上这时还是旧的一批）：画完照换之前的眼前那一行钉；等着的那一行来了，钉它
  if (seen.current !== rows) {
    heights.setRows(rows);
    seen.current = rows;
    if (coming.current !== null && indexOf(rows, coming.current) >= 0) {
      pin.current = { key: coming.current, offset: view.current.line };
      coming.current = null;
    }
  }

  function rangeAt(y: number): { start: number; end: number } {
    if (heights.count === 0) return { start: 0, end: -1 };
    const { base, height } = view.current;
    const start = heights.indexAt(y - base - OVERSCAN);
    const end = Math.min(heights.count - 1, Math.max(start, heights.indexAt(y - base + height + OVERSCAN)));
    return { start, end };
  }

  /** 这一遍要滚到哪：要钉的那一行在估的位置上，没有要钉的就是现在滚到的地方 */
  function intendedTop(): number {
    const spot = pin.current ?? last.current;
    if (spot === 'top') return 0;
    if (spot) {
      const i = indexOf(rows, spot.key);
      if (i >= 0) return view.current.base + heights.offset(i) - spot.offset;
    }
    return view.current.top;
  }

  /** 眼前那一行现在在哪 */
  function spotNow(): Spot | null {
    const sc = area.current;
    const list = body.current;
    if (!sc || !list) return null;
    if (sc.scrollTop < 1 && latest.current.fromStart) return 'top';
    const top = sc.getBoundingClientRect().top;
    const { rows: shown, start } = drawn.current;
    const els = list.children;
    for (let k = 0; k < els.length; k++) {
      const box = els[k]!.getBoundingClientRect();
      const row = shown[start + k];
      if (row !== undefined && box.bottom > top + view.current.line) return { key: latest.current.rowKey(row), offset: box.top - top };
    }
    return null;
  }

  /** 量一下眼前那一行记下来，也替这个列表记住看到哪（换页回来照它摆回）。
   *  aimed：刚钉回去时想钉的那个位置。行高带小数（配图照比例算高）、滚动位置只能取整，钉完差着不到 1 像素：
   *  还是那一行就照想钉的记，不照量到的记——不然窗口每变一次宽窄差一点，几次下来就攒成看得出的一跳 */
  function noteSpot(aimed?: Spot | null) {
    const now = spotNow();
    const near = !!aimed && aimed !== 'top' && !!now && now !== 'top' && now.key === aimed.key && Math.abs(now.offset - aimed.offset) < 1;
    last.current = near ? aimed : now;
    if (last.current) remember(latest.current.place, last.current);
  }

  /** 滚动位置变了（人滚的、别处直接改的）：眼前那一行跟着换。画着的几行和宽度都和上次钉好时一样，就照页面上量；
   *  正在变宽变窄（详情滑开的那几帧）、刚换了行，页面上文字已经重新折行、还没钉回去，量不准：
   *  照挪了多少算——还是上次那一行，它离顶的距离跟着挪 */
  function follow() {
    const sc = area.current;
    if (!sc) return;
    const before = view.current.top;
    const moved = sc.scrollTop - before;
    if (moved === 0) return;
    view.current.top = sc.scrollTop;
    // 往回挪了、正好停在最底：是页面变短了、浏览器把滚动位置往回夹（刚换了画哪几行、上面的空白还没垫成新的，或者卸掉了上面的一段），
    // 不是人滚的。眼前那一行还照原来的钉；当成人滚的，照挪了多少算出的位置是错的，钉回去就被推回去一大段（第 1 段第 41 张工单）
    if (moved < 0 && sc.scrollTop >= sc.scrollHeight - sc.clientHeight - 1) {
      cut.current ??= before;
      return;
    }
    cut.current = null;
    const { rows: shown, start, end } = drawn.current;
    const same = settled.current;
    if (same?.rows === shown && same.start === start && same.end === end && widthOf(sc) === width.current) return noteSpot();
    const spot = last.current;
    last.current = spot && spot !== 'top' ? { key: spot.key, offset: spot.offset - moved } : null;
  }

  /** 画完、滚完、变了大小以后：量画着的几行，垫上下的空白，把要钉的那一行钉回去；该画的几行变了就再画一遍。
   *  now：滚动、变大小时叫的，要再画就当场画完（不然一下跳很远时，这一帧画出去的是还没换上新行的空白） */
  function settle(now = false) {
    const sc = area.current;
    const list = body.current;
    const above = head.current;
    const below = tail.current;
    if (!sc || !list || !above || !below) return;
    const { rows: shown, start, end } = drawn.current;
    const { rowKey } = latest.current;
    // 有人直接改了滚动位置、还没报上来（比如把哪一行滚进眼里）：当人滚的算
    follow();
    // 宽度变了（窗口拉宽拉窄、侧栏开合）：估的全部重估，量过的只留画着的几行（下面马上重量）。
    // 哪条路先碰上新宽度就在哪换：外壳照新宽度重排时列表跟着重画，常比 ResizeObserver 先到，
    // 这时文字已经重新折行、还没钉回去，不能照它记眼前那一行
    if (widthOf(sc) !== width.current) {
      width.current = widthOf(sc);
      heights.setWidth(width.current, new Set(shown.slice(start, end + 1).map((row) => rowKey(row))));
    }
    const els = list.children;
    for (let k = 0; k < els.length; k++) {
      const row = shown[start + k];
      if (row !== undefined) heights.measure(rowKey(row), els[k]!.getBoundingClientRect().height);
    }
    above.style.height = `${heights.offset(start)}px`;
    below.style.height = `${heights.offset(heights.count) - heights.offset(end + 1)}px`;
    const top = sc.getBoundingClientRect().top;
    view.current.base = above.getBoundingClientRect().top - top + sc.scrollTop;

    const spot = pin.current ?? last.current;
    const was = sc.scrollTop;
    if (spot === 'top') sc.scrollTop = 0;
    else if (spot) {
      const i = indexOf(shown, spot.key);
      const el = i >= start && i <= end ? els[i - start] : undefined;
      if (el) {
        const off = el.getBoundingClientRect().top - top - spot.offset;
        if (Math.abs(off) > 0.5) sc.scrollTop += off;
      } else if (i >= 0) {
        sc.scrollTop = view.current.base + heights.offset(i) - spot.offset;
      }
    } else if (cut.current !== null) sc.scrollTop = cut.current;
    if (sc.scrollTop !== was) wrote.current = sc.scrollTop;
    view.current.top = sc.scrollTop;

    const want = rangeAt(sc.scrollTop);
    if ((want.start !== start || want.end !== end) && passes.current < MAX_PASSES) {
      passes.current += 1;
      if (now) flushSync(redraw);
      else redraw();
      return;
    }
    passes.current = 0;
    pin.current = null;
    cut.current = null;
    noteSpot(spot);
    settled.current = drawn.current;
    const index = heights.indexAt(sc.scrollTop + view.current.line + EYE_SLACK - view.current.base);
    const before = reported.current;
    if (!before || before.rows !== shown || before.index !== index) {
      reported.current = { rows: shown, index };
      latest.current.onView?.(index);
    }
  }

  function reveal(key: RowKey, atStart = false) {
    const sc = area.current;
    const all = latest.current.rows;
    const i = indexOf(all, key);
    if (!sc || i < 0) {
      coming.current = key;
      return;
    }
    coming.current = null;
    const { line } = view.current;
    const { rows: shown, start, end } = drawn.current;
    const el = shown === all && i >= start && i <= end ? body.current?.children[i - start] : undefined;
    let offset = line;
    if (el && !atStart) {
      const box = el.getBoundingClientRect();
      const y = box.top - sc.getBoundingClientRect().top;
      if (y >= line - 0.5 && y + box.height <= sc.clientHeight + 0.5) return;
      const room = sc.clientHeight - (parseFloat(getComputedStyle(sc).scrollPaddingBottom) || 0);
      if (y > line) offset = Math.max(line, room - box.height);
    }
    pin.current = { key, offset };
    redraw();
  }

  function eyeOffset(): number | null {
    const sc = area.current;
    const list = body.current;
    if (!sc || !list) return null;
    const line = sc.getBoundingClientRect().top + view.current.line;
    for (const el of list.children) {
      const box = el.getBoundingClientRect();
      if (box.bottom > line + EYE_SLACK) return box.top - line;
    }
    return null;
  }

  // 滚动、变大小的监听只挂一次，叫的总是最新的这几个
  const act = useRef({ settle, follow, reveal, eyeOffset });
  act.current = { settle, follow, reveal, eyeOffset };
  useImperativeHandle(props.ref, () => ({ reveal: (key, start) => act.current.reveal(key, start), eyeOffset: () => act.current.eyeOffset() }), []);

  const range = scroller ? rangeAt(intendedTop()) : { start: 0, end: -1 };

  // 每画一遍：记下画的是哪几行，再量、垫空白、钉回
  useLayoutEffect(() => {
    drawn.current = { rows, start: range.start, end: range.end };
    act.current.settle();
  });

  // 找到滚动区，听它滚动、变大小；某一行自己变高了（以后图片加载出来、展开全文）列表跟着变高，也重新量
  useLayoutEffect(() => {
    const sc = scrollParent(root.current);
    const list = body.current;
    if (!sc || !list) return;
    area.current = sc;
    const style = getComputedStyle(sc);
    view.current = { top: sc.scrollTop, height: sc.clientHeight, base: 0, line: parseFloat(style.scrollPaddingTop) || 0 };
    inset.current = (parseFloat(style.paddingLeft) || 0) + (parseFloat(style.paddingRight) || 0);
    width.current = widthOf(sc);
    heights.setWidth(width.current, new Set());
    setScroller(sc);
    let frame = 0;
    const onScroll = () => {
      // 钉回去时自己改的位置报上来了：不是人滚的，钉好时已经记过眼前那一行
      const own = sc.scrollTop === wrote.current;
      wrote.current = null;
      if (own) return;
      coming.current = null;
      act.current.follow();
      if (frame) return;
      frame = requestAnimationFrame(() => {
        frame = 0;
        act.current.settle(true);
      });
    };
    const resized = new ResizeObserver(() => {
      view.current.height = sc.clientHeight;
      act.current.settle(true);
    });
    sc.addEventListener('scroll', onScroll, { passive: true });
    resized.observe(sc);
    resized.observe(list);
    if (header.current) resized.observe(header.current);
    return () => {
      sc.removeEventListener('scroll', onScroll);
      resized.disconnect();
      cancelAnimationFrame(frame);
      area.current = null;
    };
  }, [heights]);

  return (
    <div ref={root} className={props.className ? `long-list ${props.className}` : 'long-list'}>
      <div ref={header} className="long-list-header">
        {props.header}
      </div>
      <div ref={head} aria-hidden="true" />
      <RowList ref={body} aria-label={props.label}>
        {rows.slice(range.start, range.end + 1).map((row, k) => (
          <Fragment key={props.rowKey(row)}>{props.renderRow(row, range.start + k)}</Fragment>
        ))}
      </RowList>
      <div ref={tail} aria-hidden="true" />
    </div>
  );
}
