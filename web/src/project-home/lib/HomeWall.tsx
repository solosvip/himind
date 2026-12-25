// 首页那面封面墙（GitHub这条线第 11 张，照搬 HiGitHub 的 wall）：照排版算好的位置摆（wallLayout.ts），只画看得见的那些。
// 条件一变：留下的从原来的位置、大小滑到新的，新来的原地淡入，走了的原地淡出；原来不在眼前的不飞过来。
// 已经滚进墙里时条件变了，回到墙的开头（输入框还停在顶上）。开关详情、收放侧栏时墙变宽变窄：选中的那块看得见就它不动，不然眼前头一块不动。
import { useEffect, useImperativeHandle, useLayoutEffect, useMemo, useReducer, useRef, useState, type ReactNode, type Ref } from 'react';
import type { Item } from '../../bridge';
import { Icon } from '../../icons';
import type { ItemListHandle } from '../../item-list';
import { recallPlace, rememberPlace } from '../../long-list';
import { Button, reducedMotion, RowList, scrollParent, tokenMs, tokenPx, tokenText } from '../../parts';
import type { HomeGroup } from './derive';
import { wallSizes } from './sizes';
import { verticalStep, wallLayout, type Box, type WallLayout } from './wallLayout';
import './homeWall.css';

/** 看不见的上下各多画多少 */
const OVERSCAN = 400;
const LEAVE_MS = 180;

export interface HomeWallProps {
  groups: readonly HomeGroup[];
  /** 墙里放得了东西的宽 */
  width: number;
  /** 条件写成一串：变了就回到墙的开头 */
  asked: string;
  /** 记住看到哪用的名字 */
  place: string;
  /** 选中的（点开的） */
  selected: number | null;
  /** 还收着没有：移到废纸篓的已经收起来了，不再淡出一遍 */
  stays(id: number): boolean;
  onView(id: number): void;
  onFold(key: string): void;
  /** 点了哪一堆标题右边的按钮 */
  onAct(key: string): void;
  /** 在第一排再按 ↑ */
  onTop(): void;
  renderTile(item: Item, box: Box, spot: { key: number; index: number; leaving: boolean }): ReactNode;
  ref?: Ref<ItemListHandle>;
}

interface Laid {
  layout: WallLayout;
  /** 那时画着的 */
  drawn: ReadonlySet<number>;
  width: number;
  asked: string;
  selected: number | null;
}

export function HomeWall(props: HomeWallProps) {
  const latest = useRef(props);
  latest.current = props;
  const { groups, width, asked } = props;
  const root = useRef<HTMLDivElement>(null);
  const list = useRef<HTMLOListElement>(null);
  const area = useRef<HTMLElement | null>(null);
  const [top, setTop] = useState(0);
  const [, redraw] = useReducer((n: number) => n + 1, 0);
  const layout = useMemo(() => wallLayout(groups, width, wallSizes()), [groups, width]);
  const items = useMemo(() => new Map(groups.flatMap((group) => group.items.map((item) => [item.id, item]))), [groups]);

  const laid = useRef<Laid | null>(null);
  /** 正在淡出的 */
  const ghosts = useRef(new Map<number, { item: Item; box: Box }>());
  const known = useRef(items);
  /** 眼前那一块离滚动区顶多远：换页回来、墙变了摆回去 */
  const pin = useRef(recallPlace(props.place));
  const eye = useRef<{ key: number; offset: number } | 'top'>('top');
  /** 上一回看的时候，墙从滚动内容的哪儿开始 */
  const start = useRef(0);

  // 墙在滚动内容里的哪儿（上面的输入框、分类条、时间轴换行时跟着变）
  const baseOf = (sc: HTMLElement) => (root.current ? root.current.getBoundingClientRect().top - sc.getBoundingClientRect().top + sc.scrollTop : 0);
  /** 工具栏和缩起来的输入框一共盖住多少 */
  const lidOf = (sc: HTMLElement) => (parseFloat(getComputedStyle(sc).paddingTop) || 0) + tokenPx('--home-find-stuck-h');

  const sc = area.current;
  const base = sc ? baseOf(sc) : 0;
  const [from, to] = [top - base - OVERSCAN, top - base + (sc?.clientHeight ?? 0) + OVERSCAN];
  const drawn = layout.order.filter((id) => {
    const box = layout.boxes.get(id)!;
    return box.y + box.h > from && box.y < to;
  });
  // 换了一版：原来画着、现在不在眼前的，留在原处淡出去
  const was = laid.current;
  if (was && was.layout !== layout) {
    const now = new Set(drawn);
    const jump = was.asked !== asked && sc !== null && sc.scrollTop > base - lidOf(sc);
    for (const id of was.drawn) {
      const item = known.current.get(id), box = was.layout.boxes.get(id);
      if (!now.has(id) && item && box && !jump && was.width === width && props.stays(id) && !reducedMotion()) ghosts.current.set(id, { item, box });
    }
    for (const id of now) ghosts.current.delete(id);
  }
  known.current = items;

  /** 记下眼前那一块：底边过了盖住的那一条、排得最前的 */
  function look() {
    const now = area.current;
    const last = laid.current;
    if (!now || !last) return;
    const here = baseOf(now), lid = lidOf(now);
    start.current = here;
    // 墙的开头还露着：算在最顶上，上面多了几行也不跟着滚
    const id = now.scrollTop <= here - lid ? undefined : last.layout.order.find((one) => {
      const box = last.layout.boxes.get(one)!;
      return box.y + box.h > now.scrollTop + lid - here;
    });
    eye.current = id === undefined ? 'top' : { key: id, offset: here + last.layout.boxes.get(id)!.y - now.scrollTop };
    rememberPlace(latest.current.place, eye.current);
    const first = id ?? last.layout.order[0];
    if (first !== undefined) latest.current.onView(first);
  }

  useLayoutEffect(() => {
    const now = area.current;
    const el = list.current;
    if (!now || !el || width <= 0) return;
    const before = laid.current;
    if (before?.layout === layout) {
      laid.current = { ...before, drawn: new Set(drawn), selected: before.selected };
      return;
    }
    const here = baseOf(now), lid = lidOf(now), seen = now.scrollTop;
    let jumped = false;
    let kept: number | null = null;
    if (before && before.asked !== asked) {
      if (now.scrollTop > here - lid) {
        now.scrollTop = Math.max(0, here - lid);
        jumped = true;
      }
    } else {
      const chosen = before && before.width !== width && props.selected !== null ? before.layout.boxes.get(props.selected) : undefined;
      const at = chosen ? start.current + chosen.y - seen : 0;
      const inView = chosen !== undefined && at + chosen.h > lid && at < now.clientHeight;
      // 刚点开的、键盘刚走到的，原来不在眼前也露出来
      if (inView || (chosen && before?.selected !== props.selected)) kept = props.selected;
      const spot = inView && kept !== null ? { key: kept, offset: at } : before ? eye.current : pin.current;
      const box = spot && spot !== 'top' ? layout.boxes.get(Number(spot.key)) : undefined;
      if (box && spot && spot !== 'top') now.scrollTop = here + box.y - spot.offset;
      if (layout.order.length) pin.current = null;
    }
    laid.current = { layout, drawn: new Set(drawn), width, asked, selected: props.selected };
    if (kept !== null) reveal(kept);
    look();
    if (Math.abs(now.scrollTop - top) >= 1) setTop(now.scrollTop);
    if (before && before.layout.order.length > 0) move(el, before, now.scrollTop - seen, jumped);
  });

  /** 滑过去、淡进来、淡出去 */
  function move(el: HTMLElement, before: Laid, shift: number, jumped: boolean) {
    // 拖着窗口、分隔线变宽窄：跟手，不滑
    if (reducedMotion() || el.closest('.win')?.hasAttribute('data-resizing')) return ghosts.current.clear();
    const timing = { duration: tokenMs('--t-layout'), easing: tokenText('--ease-layout') };
    let entered = 0;
    for (const tile of el.children) {
      const id = Number((tile as HTMLElement).dataset.itemId);
      const old = before.layout.boxes.get(id), box = layout.boxes.get(id);
      if (ghosts.current.has(id)) {
        const run = tile.animate([{ opacity: 1 }, { opacity: 0, transform: 'scale(.95)' }], { duration: LEAVE_MS, easing: 'ease', fill: 'forwards' });
        run.onfinish = () => ghosts.current.delete(id) && redraw();
        continue;
      }
      if (!box) continue;
      if (!old || !before.drawn.has(id) || jumped) {
        const delay = Math.min(entered++ * 12, 240);
        tile.animate([{ opacity: 0, transform: 'translateY(10px) scale(.98)' }, { opacity: 1, transform: 'none' }], { ...timing, delay, fill: 'backwards' });
        continue;
      }
      // 上一下还没滑完又来一下：接着眼前看得见的
      const m = tile.getAnimations().some((one) => one.playState === 'running') ? new DOMMatrix(getComputedStyle(tile).transform) : new DOMMatrix();
      for (const run of tile.getAnimations()) run.cancel();
      const x = old.x + m.e - box.x, y = old.y + m.f - box.y + shift, k = (old.w * m.a) / box.w;
      if (Math.abs(x) < 0.5 && Math.abs(y) < 0.5 && Math.abs(k - 1) < 0.002) continue;
      tile.animate([{ transform: `translate(${x}px, ${y}px) scale(${k})` }, { transform: 'none' }], timing);
    }
    root.current?.querySelectorAll('.home-month, .home-heading').forEach((one) => one.animate([{ opacity: 0 }, { opacity: 1 }], timing));
  }

  useLayoutEffect(() => {
    const now = scrollParent(root.current);
    if (!now) return;
    area.current = now;
    setTop(now.scrollTop);
    redraw();
    let frame = 0;
    const onScroll = () => {
      frame ||= requestAnimationFrame(() => {
        frame = 0;
        calls.current.look();
        setTop(now.scrollTop);
      });
    };
    const resized = new ResizeObserver(redraw);
    resized.observe(now);
    now.addEventListener('scroll', onScroll, { passive: true });
    return () => {
      now.removeEventListener('scroll', onScroll);
      resized.disconnect();
      cancelAnimationFrame(frame);
      area.current = null;
    };
  }, []);

  /** 整块看得见就不动；不然往上停在输入框下面，往下露出整块 */
  function reveal(id: number, atStart = false) {
    const now = area.current;
    const box = laid.current?.layout.boxes.get(id);
    if (!now || !box) return;
    const lead = lidOf(now) + wallSizes().labelUp + tokenPx('--sp-12');
    const y = baseOf(now) + box.y - now.scrollTop, room = now.clientHeight - tokenPx('--sp-32');
    if (!atStart && y >= lead && y + box.h <= room) return;
    now.scrollTop += atStart || y < lead || box.h > room - lead ? y - lead : y + box.h - room;
    // 当场记下新的位置：等滚动事件才记的话，紧跟着来的一次重排会照旧位置摆回去
    look();
  }

  const calls = useRef({ look, reveal });
  calls.current = { look, reveal };
  useImperativeHandle(
    props.ref,
    () => ({
      reveal: (id, start) => calls.current.reveal(Number(id), start),
      eyeOffset: () => null,
      vertical: (id, dir) => {
        const next = laid.current && verticalStep(laid.current.layout, Number(id), dir);
        if (next === null && dir < 0) latest.current.onTop();
        return next;
      },
    }),
    [],
  );
  // 上面几行变高变矮（子分类那一行出来了）：照新的位置再看一眼画哪些
  const lastBase = useRef(base);
  useEffect(() => {
    const now = area.current;
    if (now && Math.abs(baseOf(now) - lastBase.current) >= 1) {
      lastBase.current = baseOf(now);
      redraw();
    }
  });

  const indexes = useMemo(() => new Map(layout.order.map((id, index) => [id, index])), [layout]);
  return (
    <div ref={root} className="home-wall" style={{ height: layout.height }}>
      <div aria-hidden="true">
        {layout.labels.filter((one) => one.y > from && one.y < to).map((one) => (
          <span key={one.key} className="home-month" data-year={one.year || undefined} style={{ left: one.x, top: one.y }}>
            {one.text}
          </span>
        ))}
      </div>
      {groups.map((group) => {
        const y = layout.headings.get(group.key);
        if (y === undefined) return null;
        return <Heading key={group.key} group={group} top={y} onFold={() => props.onFold(group.key)} onAct={() => props.onAct(group.key)} />;
      })}
      <RowList ref={list} aria-label="GitHub 收藏" style={{ height: layout.height }}>
        {drawn.map((id) => props.renderTile(items.get(id)!, layout.boxes.get(id)!, { key: id, index: indexes.get(id)!, leaving: false }))}
        {[...ghosts.current].map(([id, { item, box }]) => props.renderTile(item, box, { key: id, index: -1, leaving: true }))}
      </RowList>
    </div>
  );
}

function Heading({ group, top, onFold, onAct }: { group: HomeGroup; top: number; onFold(): void; onAct(): void }) {
  const inside = (
    <>
      <b>{group.heading}</b>
      {group.note && <span>{group.note}</span>}
      {group.folds && <Icon name="chevronD" size="sm" />}
    </>
  );
  return group.folds ? (
    <button type="button" className="home-heading part-focus" data-group={group.key} style={{ top }} aria-expanded={!group.collapsed} onClick={onFold}>
      {inside}
    </button>
  ) : (
    <div className="home-heading" data-group={group.key} style={{ top }}>
      {inside}
      {group.action && (
        <Button size="sm" onClick={onAct}>
          {group.action}
        </Button>
      )}
    </div>
  );
}
