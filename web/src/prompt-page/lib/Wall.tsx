// 一面墙（四类都照它）：照排好的数（wallPlan）摆，只画看得见的那几排；点开一格，在它那一排下面分开一块。
// 重排时（搜、筛、变宽变窄、来了新的）留下的滑到新位置；展开着的那块上沿不动，没展开的，摊开着的合集上沿露着时它不动，再没有就是
// 眼前头一格不动（它挪去了别的组、没有了，就让眼前别的大多数不动）。换了搜的、筛的，从头看起。
// 记着看到哪：去看原来那条收藏、再回来（resume），还在原处，展开着的还开着（直接摆好，不再动一遍）。
// 展开的那块多高由它自己量好了报上来（report）；怎么让开、怎么滑在 wallMotion、glide。
// 摊开着的合集（plan 里的 trays）是墙里的一块，里面的格子和外面的是同一种，照样点开、换条、滑；摊开、收起那一下由外面先叫 spread、gather，
// 再换排法，动法在 useTrayMotion。
import { useImperativeHandle, useLayoutEffect, useMemo, useRef, useState, type MouseEvent, type ReactNode, type Ref } from 'react';
import { recallPlace, rememberPlace } from '../../long-list';
import type { ShelfKey } from '../../prompts';
import { layerOpen, scrollParent } from '../../parts';
import { glide } from './glide';
import type { Box } from './mosaic';
import { px } from './sizes';
import { useTrayMotion } from './useTrayMotion';
import { abovePanels, edgeOf, fly, SLOT_NAMES, slotOf, WallMotion, type Flight, type Laid, type OpenPanel, type Panels, type Rect } from './wallMotion';
import { EMPTY, shelfAt, steadyBy, type WallCell, type WallPlan, type WallTray } from './wallPlan';
import './wall.css';

/** 看不见的上下各多画多少；滚多少才重新算一回画哪几排 */
const OVERSCAN = 600, STEP = 200;
/** 停下来多久才算不在滚了 */
const STILL_MS = 140;
/** 记住看到哪时，展开着的那块叫这个；摊开着的合集是这个再接上它的 key */
const OPEN = '展开', TRAY = '摊开 ';
/** 合集那一块的上沿在工具栏下面这几成以内，算正看着它 */
const WATCHED = 0.75;

export interface CellState {
  /** 画面在展开的那块里 */
  out: boolean;
  /** 缩回来时先是第几张 */
  face: number;
  /** 页面自己在动（滚着、正展开），或者开着菜单、小面板：这时从鼠标底下经过的不算指着它 */
  busy(): boolean;
}

export interface PanelState {
  /** 正在收 */
  gone: boolean;
  /** 一打开这一页它就开着：直接摆好 */
  still: boolean;
  /** 报多高 */
  report(high: number): void;
  onFace(face: number): void;
}

export interface WallHandle {
  /** 去一组的开头（null 是最上面）；jump 直接到，不滑 */
  toShelf(key: ShelfKey | null, jump: boolean): void;
  /** 上面的东西变高变矮了，滚动量已经补好 */
  moved(): void;
  /** 展开着的这一条收完了（这一页不画了也算） */
  folded(key: string): Promise<void>;
  /** 下一回的排法里，这个合集要摊开：从它那一排下面撑开。先叫它，再换排法 */
  spread(key: string): void;
  /** 收起这个合集：走完了才回话，这时换成没有它的排法，位置正好一样。没摊开着的当场回话 */
  gather(key: string): Promise<void>;
  /** 直接滚到这一格（从别处点过来的） */
  toCell(key: string): void;
}

export interface WallProps {
  plan: WallPlan;
  /** 铺的是字：点开一条，点着的那格尽量留在原处（不把展开的那块滑到正中），样子在 textCell.css、unfoldText.css */
  notes: boolean;
  label: string;
  /** 内容多宽；0 是还没量到 */
  width: number;
  /** 搜的、筛的写成一串：变了从头看起 */
  asked: string;
  /** 记住看到哪用的名字 */
  place: string;
  /** 接着上回看到的地方；不写从最上面看起（换到另一类） */
  resume: boolean;
  /** 展开着哪一格；face 是点开那一刻它露着的那张，keyed 是用键盘点开的 */
  open: { key: string; face: number; keyed: boolean } | null;
  /** 正拖着窗口：直接到位 */
  resizing: boolean;
  /** 点开、收起时画面从墙上的哪一块飞起来、缩回哪一块；不写是那一格的画面（data-face） */
  faceAt?(key: string, cell: HTMLElement): Rect | null;
  /** 新来的这一格从哪一格的位置长出来（正在来的那几条，好了换成提示词） */
  bornAt(key: string): string | null;
  /** 滚到哪一组了 */
  onShelf(key: ShelfKey | null): void;
  /** 墙上不管点了哪儿，都先问它一声：不算的它自己拦下 */
  onTap(event: MouseEvent): void;
  renderCell(key: string, cell: CellState): ReactNode;
  renderPanel(panel: OpenPanel, state: PanelState): ReactNode;
  /** 摊开着的合集头上那一行（最外面写着 data-tray-top） */
  renderTray(key: string): ReactNode;
  /** 合集那一格的小格子里的画面，和里面那一条怎么对上 */
  flight: Flight;
  ref?: Ref<WallHandle>;
}

interface Before extends Laid {
  asked: string;
  high: number;
  base: number;
  /** 展开的那块里，画面和字各在哪（从那块的左上角算） */
  parts: ReadonlyMap<string, Box>;
}

interface PanelsState extends Panels {
  asked: string;
  /** 用到第几个号了 */
  last: number;
  /** 这一号是一打开这一页就开着的 */
  still: number;
}

export function Wall(props: WallProps) {
  const latest = useRef(props);
  latest.current = props;
  const { plan, width, asked, open } = props;
  const root = useRef<HTMLDivElement>(null);
  const motion = useRef<WallMotion | null>(null);
  const before = useRef<Before | null>(null);
  const highs = useRef(new Map<number, number>());
  const eye = useRef((props.resume && recallPlace(props.place)) || 'top');
  const aimed = useRef<ShelfKey | null>(null);
  const scrolled = useRef({ top: 0, at: 0 });
  /** 合上以后焦点回到哪一格 */
  const refocus = useRef<string | null>(null);
  /** 等着哪一条收完 */
  const folding = useRef<{ key: string; done(): void }[]>([]);
  const [seen, setSeen] = useState<{ top: number; height: number } | null>(null);
  const [focused, setFocused] = useState<string | null>(null);

  const [state, setState] = useState<PanelsState>(() => ({ asked, now: open && { serial: 1, key: open.key, face: open.face }, old: null, last: 1, still: 1 }));
  if ((open?.key ?? null) !== (state.now?.key ?? null) || state.asked !== asked) {
    const same = open?.key === state.now?.key, serial = state.last + 1;
    setState({
      ...state, asked, last: serial,
      now: same ? state.now : open && { serial, key: open.key, face: open.face },
      old: same || state.asked !== asked ? null : state.now,
    });
  }
  const { now, old } = state;
  const panels = useMemo<Panels>(() => ({ now, old }), [now, old]);

  // 画哪几格：眼前这几排，加上展开着的、焦点在的（滚出去了也留着）
  const trays = useTrayMotion({ root, motion, before, plan, flight: props.flight });
  const base = before.current?.base ?? 0;
  const held = [now, old].flatMap((one) => plan.byKey.get(one?.key ?? '')?.row ?? []);
  const drawn = !seen ? [] : plan.cells.filter((cell) => {
    const { key, row, box } = cell, from = seen.top - base - OVERSCAN, to = seen.top - base + seen.height + OVERSCAN;
    const push = abovePanels(plan, panels, box.y).reduce((sum, one) => sum + (highs.current.get(one.serial) ?? 0), 0);
    return (box.y + box.h + push > from && box.y < to) || held.includes(row) || key === focused || trays.keeps(cell, seen.height + OVERSCAN);
  });

  useLayoutEffect(() => {
    const el = root.current, area = scrollParent(el);
    if (!el || !area) return;
    motion.current = new WallMotion(el, area, latest.current.notes);
    let frame = 0;
    const onScroll = () => {
      const at = performance.now();
      // 自己滚的：刚点的那个分类不再一直亮着
      if (!motion.current?.moving && at - scrolled.current.at > STILL_MS) aimed.current = null;
      scrolled.current.at = at;
      frame ||= requestAnimationFrame(() => {
        frame = 0;
        calls.current.look();
      });
    };
    const onWheel = () => {
      aimed.current = null;
      motion.current?.letGo();
    };
    const resized = new ResizeObserver(() => calls.current.look(true));
    resized.observe(area);
    area.addEventListener('scroll', onScroll, { passive: true });
    area.addEventListener('wheel', onWheel, { passive: true });
    return () => {
      motion.current?.quit();
      motion.current = null;
      for (const { done } of folding.current.splice(0)) done();
      resized.disconnect();
      area.removeEventListener('scroll', onScroll);
      area.removeEventListener('wheel', onWheel);
      cancelAnimationFrame(frame);
    };
  }, []);

  const panelEl = (panel: OpenPanel | null) => (panel ? root.current?.querySelector<HTMLElement>(`[data-serial="${panel.serial}"]`) : null) ?? null;
  const cellEl = (key: string) => root.current?.querySelector<HTMLElement>(`[data-cell="${CSS.escape(key)}"]`) ?? null;

  /** 滚到哪了：记下来，说是哪一组，该画哪几排。
      resized：窗口刚变大变小、上面的字折了行；眼前那一处照变之前记的，排好新的再摆回原处 */
  function look(resized = false) {
    const at = motion.current, laid = before.current;
    if (!at || !laid) return;
    const { area, lid } = at, top = (scrolled.current.top = area.scrollTop);
    laid.base = at.base;
    if (!resized) {
      eye.current = inSight(at, laid, top);
      rememberPlace(latest.current.place, eye.current);
    }
    // 快到底的几组滚不到最上面：到底了算最后一组，刚点的那组照样亮它
    const ended = top + area.clientHeight > area.scrollHeight - 3, { heads } = laid.plan, under = (y: number) => at.pushed(laid, y);
    const on = top < px('--sp-48') ? null : ended ? (heads.at(-1)?.key ?? null) : shelfAt(heads, top + lid + px('--sp-48') - laid.base, under);
    latest.current.onShelf(heads.some((one) => one.key === aimed.current) ? aimed.current : on);
    const step = Math.round(top / STEP) * STEP;
    if (seen?.top !== step || seen.height !== area.clientHeight) setSeen({ top: step, height: area.clientHeight });
  }

  /** 眼前是哪一处、离滚动区上沿多远：展开着的那块，没展开就是摊开着的合集、露着的头一格；还没滚过头一格的是 top */
  function inSight(at: WallMotion, laid: Before, top: number) {
    if (laid.panels.now) return { key: OPEN, offset: laid.base + at.panelTop(laid, laid.panels.now) - top };
    const line = top + at.lid - laid.base, seen = (y: number) => y - line + at.lid;
    if (line <= 0) return 'top';
    const tray = laid.plan.trays.find(({ top: y }) => y > line && y < line + at.view * WATCHED);
    if (tray) return { key: TRAY + tray.key, offset: seen(tray.top) };
    const first = laid.plan.cells.find(({ box }) => box.y + box.h + at.pushed(laid, box.y) > line);
    return first ? { key: first.key, offset: seen(first.box.y) } : 'top';
  }

  /** 眼前那一处现在在墙的哪儿；头一格挪去了别的组（was 是原来的排法）、没有了的是 null */
  function spotNow(laid: Laid, was: Laid | null): number | null {
    const at = motion.current!, spot = eye.current;
    if (spot === 'top') return null;
    if (laid.panels.now) return at.panelTop(laid, laid.panels.now) - spot.offset;
    const key = String(spot.key), cell = plan.byKey.get(key), tray = plan.trays.find((one) => TRAY + one.key === key);
    if (tray) return tray.top + at.pushed(laid, tray.top) - spot.offset;
    return cell && (!was || was.plan.byKey.get(key)?.shelf === cell.shelf) ? cell.box.y + at.pushed(laid, cell.box.y) - spot.offset : null;
  }

  /** 排法变了：量好原来在屏幕上哪，摆好新的，再滑过去 */
  function replan(at: WallMotion, was: Before, laid: Before) {
    const top = scrolled.current.top, onScreen = (y: number, h: number) => y + h > -STEP && y < at.area.clientHeight + STEP;
    const place = (from: Laid, wall: number, scroll: number) => (key: string): Box | null => {
      const cell = from.drawn.has(key) ? from.plan.byKey.get(key) : undefined;
      return cell ? { ...cell.box, y: wall + cell.box.y + at.pushed(from, cell.box.y) - scroll } : null;
    };
    const olds = new Map([...was.drawn].flatMap((key) => {
      const box = place(was, was.base, top)(key);
      return box && onScreen(box.y, box.h) ? [[key, box] as const] : [];
    }));
    const headsWere = new Map(was.plan.heads.map((one) => [one.key, was.base + one.y + at.pushed(was, one.y) - top]));
    const trayIn = (from: Laid, wall: number, scroll: number, { top, height }: WallTray): Box => {
      const by = at.pushed(from, top);
      return { x: 0, y: wall + top + by - scroll, w: 1, h: height + at.pushed(from, top + height) - by };
    };
    const traysWere = new Map(was.plan.trays.map((one) => [one.key, trayIn(was, was.base, top, one)]));
    const panelWas = was.panels.now && was.base + at.panelTop(was, was.panels.now) - top;
    const wasOpen = was.panels.now;
    at.settle(laid, laid.high);
    laid.base = at.base;
    const from = top - was.base, moves = [...olds].flatMap(([key, { y, h }]) => {
      const cell = plan.byKey.get(key), shown = y + h > at.lid && y < at.area.clientHeight;
      return shown && cell?.shelf === was.plan.byKey.get(key)!.shelf ? [Math.round(cell.box.y - from - y)] : [];
    });
    // 谁都不在原来那组了（忽然分了组、不分了）：还是照头一格
    const spot = spotNow(laid, moves.length ? was : null) ?? from + steadyBy(moves);
    at.area.scrollTop = was.asked !== laid.asked ? 0 : eye.current === 'top' ? top : laid.base + spot;
    const scroll = at.area.scrollTop;
    if (latest.current.resizing || !was.plan.cells.length) return;
    const newly = place(laid, laid.base, scroll);
    for (const el of root.current!.querySelectorAll<HTMLElement>('[data-cell]')) {
      const key = el.dataset.cell!, box = newly(key);
      if (!box || !onScreen(box.y, box.h)) continue;
      const born = olds.has(key) || was.plan.byKey.has(key) ? key : latest.current.bornAt(key);
      glide(el, (born !== null && olds.get(born)) || null, box);
    }
    for (const el of root.current!.querySelectorAll<HTMLElement>('[data-shelf]')) {
      const head = plan.heads.find((one) => String(one.key) === el.dataset.shelf);
      if (!head) continue;
      const y = laid.base + head.y + at.pushed(laid, head.y) - scroll, from = headsWere.get(head.key), box = { x: 0, w: 1, h: 1 };
      glide(el, from === undefined ? null : { ...box, y: from }, { ...box, y }, false);
    }
    // 摊开着的合集：灰底跟着挪、跟着长高，头上那一行从它停着的地方挪过去（它停在工具栏下面，最多跟到这一块的底）
    for (const tray of plan.trays) {
      const [back, mark, head] = root.current!.querySelector<HTMLElement>(`[data-tray="${CSS.escape(tray.key)}"]`)!.children as unknown as HTMLElement[];
      const from = traysWere.get(tray.key) ?? null, box = trayIn(laid, laid.base, scroll, tray), above = mark!.offsetHeight, high = head!.offsetHeight;
      const stand = ({ y, h }: Box): Box => ({ x: 0, y: Math.min(Math.max(y + above, at.lid), y + h - high), w: 1, h: 1 });
      glide(back!, from, box);
      glide(head!, from && stand(from), stand(box), false);
    }
    // 展开着的那块：画面从原来那么大长成新的，字挪过去
    const el = laid.panels.now && laid.panels.now.serial === wasOpen?.serial ? panelEl(laid.panels.now) : null;
    if (!el || panelWas === null) return;
    const down = panelWas - (laid.base + at.panelTop(laid, laid.panels.now!) - scroll), parts = partsOf(el), slides = sameSplit(was.parts, parts);
    for (const [name, box] of parts) {
      const from = was.parts.get(name), part = el.querySelector<HTMLElement>(`[data-part="${name}"]`);
      // 换上了别的图的，画面自己在长（data-grows）
      if (from && part && !('grows' in part.dataset)) glide(part, slides ? { ...from, y: from.y + down } : null, box, name === 'face');
    }
  }

  useLayoutEffect(() => {
    const at = motion.current, was = before.current;
    if (!at || width <= 0) return;
    const high = now ? (highs.current.get(now.serial) ?? 0) : 0, el = panelEl(now), parts = el ? partsOf(el) : new Map<string, Box>();
    const laid: Before = { plan, panels, asked, high, parts, drawn: new Set(drawn.map((one) => one.key)), base: was?.base ?? at.base };
    before.current = laid;
    if (!was) {
      at.settle(laid, high);
      const spot = spotNow(laid, null);
      at.area.scrollTop = spot === null ? 0 : at.base + spot;
    } else {
      const { sliding } = at, changed = was.plan !== plan || was.asked !== asked;
      if (changed && was.asked === asked && trays.turned(was.plan)) {
        at.settle(laid, high);
        laid.base = at.base;
      } else if (changed) {
        const midway = at.moving && !sliding;
        trays.drop();
        // 正展开、收起的时候名单又来了一遍：当场走完了，照走完停的地方重排；照还没动的时候摆，那块就卡在窗口底边
        if (midway) eye.current = inSight(at, was, (scrolled.current.top = at.area.scrollTop));
        replan(at, was, laid);
      }
      trays.go();
      // 正滑去一组时排法变了：照新的接着去
      if (sliding && was.plan !== plan && was.asked === asked) toShelf(aimed.current, false);
      const opening = now && now.serial !== was.panels.now?.serial ? now : null;
      const closing = old && old.serial === was.panels.now?.serial ? old : null;
      if (opening || closing) turn(at, laid, opening, closing);
      else if (was.plan === plan && now) {
        // 里面换了一张、换了一段：画面宽了窄了，字那一栏从原来的地方滑过去
        const side = el?.querySelector<HTMLElement>('[data-part="side"]'), [from, to] = [was.parts.get('side'), parts.get('side')];
        const same = now.serial === was.panels.now?.serial && !latest.current.resizing;
        if (same && side && from && to) glide(side, sameSplit(was.parts, parts) ? from : null, to, false);
        if (Math.abs(high - was.high) >= 1) at.resize(laid, now, high);
      }
    }
    // 收完了：焦点回到原来那一格
    if (!old && refocus.current) {
      cellEl(refocus.current)?.querySelector<HTMLElement>('[data-face]')?.focus({ preventScroll: true });
      refocus.current = null;
    }
    const waiting = folding.current, still = ({ key }: { key: string }) => key === now?.key || key === old?.key;
    folding.current = waiting.filter(still);
    for (const one of waiting) if (!still(one)) one.done();
    look();
  });

  /** 展开、收起、换一条 */
  function turn(at: WallMotion, laid: Before, opening: OpenPanel | null, closing: OpenPanel | null) {
    const [next, last] = [panelEl(opening), panelEl(closing)], inside = last?.contains(document.activeElement) ?? false;
    aimed.current = null;
    at.unfold(laid, opening, closing, laid.high, () => {
      // 停在哪当场记下，不等滚动那一声：名单赶在它前面来，又会照没动的时候摆
      calls.current.look();
      if (!closing) return;
      if (!opening && inside) refocus.current = closing.key;
      highs.current.delete(closing.serial);
      setState((was) => (was.old?.serial === closing.serial ? { ...was, old: null } : was));
    });
    if (opening && next) {
      fly(next, faceOf(opening.key), false);
      if (inside || latest.current.open?.keyed) next.querySelector<HTMLElement>('[data-main]')?.focus({ preventScroll: true });
    } else if (closing && last) fly(last, faceOf(closing.key), true);
  }

  function toShelf(key: ShelfKey | null, jump: boolean) {
    const at = motion.current, laid = before.current;
    if (!at || !laid) return;
    at.stop();
    const { heads } = laid.plan, index = heads.findIndex((one) => one.key === key), head = heads[index];
    aimed.current = head ? head.key : null;
    // 头一组就是最上面；别的停在工具栏下面一点
    at.scrollTo(!head || index === 0 ? 0 : at.base + head.y + at.pushed(laid, head.y) - at.lid - px('--sp-32'), jump);
    look();
  }

  function faceOf(key: string): Rect | null {
    const cell = cellEl(key);
    if (!cell) return null;
    return latest.current.faceAt ? latest.current.faceAt(key, cell) : (cell.querySelector('[data-face]')?.getBoundingClientRect() ?? null);
  }

  function toCell(key: string) {
    const at = motion.current, cell = plan.byKey.get(key);
    if (at && cell) at.scrollTo(at.base + plan.rows[cell.row]!.top - at.lid - px('--sp-32'), true);
  }

  const calls = useRef({ look, toShelf, toCell, trays });
  calls.current = { look, toShelf, toCell, trays };
  useImperativeHandle(props.ref, () => ({
    moved: () => calls.current.look(true),
    folded: (key) => new Promise((done) => void folding.current.push({ key, done })),
    toShelf: (key, jump) => calls.current.toShelf(key, jump),
    toCell: (key) => calls.current.toCell(key),
    spread: (key) => calls.current.trays.spread(key),
    gather: (key) => calls.current.trays.gather(key),
  }), []);

  const busy = useRef(() => (motion.current?.moving ?? false) || performance.now() - scrolled.current.at < STILL_MS || layerOpen()).current;
  /** 照上面开着的几块往下让；在摊开着的合集里的，合集那一块已经替它让过外面的了 */
  const below = (y: number, tray?: WallTray) => ({
    ...Object.fromEntries(abovePanels(plan, panels, y, tray?.top).map((one) => [`data-below-${SLOT_NAMES[slotOf(one)]}`, ''])),
    ...(!tray && trays.under(y) && { 'data-below-tray': '' }),
  });
  const order = useMemo(() => orderOf(plan.cells), [plan]);
  const cellOf = ({ key, box }: WallCell, tray?: WallTray) => {
    const panel = now?.key === key ? now : !now && old?.key === key ? old : null, { at, all } = order.get(key)!;
    const out = panel ? (panel === old ? 'back' : '') : undefined;
    return (
      <div key={key} role="listitem" className="prompt-cell" data-cell={key} data-out={out} {...below(box.y, tray)}
        aria-posinset={at} aria-setsize={all} style={{ left: box.x, top: box.y - (tray?.top ?? 0), width: box.w, height: box.h }}>
        {props.renderCell(key, { out: panel !== null, face: panel?.face ?? 0, busy })}
      </div>
    );
  };
  const trayOf = (tray: WallTray) => {
    const { key, top, height } = tray, inside = abovePanels(plan, panels, top + height, top).map((one) => [`data-in-${SLOT_NAMES[slotOf(one)]}`, '']);
    return (
      <div key={TRAY + key} role="listitem" className="prompt-tray" data-tray={key} data-moving={trays.moves(key) ? '' : undefined}
        {...below(top)} {...Object.fromEntries(inside)} style={{ top, '--tray-h': `${height}px` } as React.CSSProperties}>
        <i className="prompt-tray-back" aria-hidden="true" />
        {props.renderTray(key)}
        <div role="list">{drawn.filter((one) => one.tray === key).map((one) => cellOf(one, tray))}</div>
      </div>
    );
  };
  // 摊开的一块接在它那一排后面：Tab 键从合集那一格往下走，先到它里面
  const listed = [
    ...drawn.filter((one) => one.tray === null).map((one) => ({ row: one.row, node: cellOf(one) })),
    ...plan.trays.map((tray) => ({ row: plan.byKey.get(tray.key)!.row + 0.5, node: trayOf(tray) })),
  ].sort((a, b) => a.row - b.row);
  return (
    <div ref={root} className="prompt-wall" data-open={now ? '' : undefined} data-notes={props.notes ? '' : undefined} onClickCapture={props.onTap}
      style={{ '--wall-h': `${plan.height}px`, '--wall-gap': `${plan.gap}px` } as React.CSSProperties}
      onFocus={(event) => setFocused(event.target.closest<HTMLElement>('[data-cell]')?.dataset.cell ?? null)} onBlur={() => setFocused(null)}>
      {plan.heads.map(({ key, name, count, empty, y }) => (
        <h2 key={key} className="prompt-shelf" data-shelf={key} {...below(y)} style={{ top: y }}>
          {name}
          {(count > 0 || empty) && <span>{count || EMPTY}</span>}
        </h2>
      ))}
      <div role="list" aria-label={props.label}>{listed.map((one) => one.node)}</div>
      {[old, now].map((panel) => {
        const edge = edgeOf(plan, panel);
        if (!panel || edge === null) return null;
        const { serial } = panel, gone = panel === old, still = serial === state.still, other = gone ? now : old, its = edgeOf(plan, other);
        const pushed = other && its !== null && (gone ? its <= edge : its < edge) ? { [`data-below-${SLOT_NAMES[slotOf(other)]}`]: '' } : {};
        return (
          <section key={serial} className="prompt-unfold" data-serial={serial} data-slot={SLOT_NAMES[slotOf(panel)]} data-gone={gone ? '' : undefined}
            data-still={still ? '' : undefined} {...pushed} inert={gone} style={{ top: edge + plan.gap }}>
            {props.renderPanel(panel, {
              gone, still,
              report: (high) => void highs.current.set(serial, high),
              onFace: (face) => setState((was) => (was.now?.serial === serial ? { ...was, now: { ...was.now, face } } : was)),
            })}
          </section>
        );
      })}
    </div>
  );
}

/** 每一格是第几个、一共几个：外面的一份，每个摊开着的合集里面各一份 */
function orderOf(cells: readonly WallCell[]): Map<string, { at: number; all: number }> {
  const counts = new Map<string | null, number>(), placed = cells.map(({ key, tray }) => {
    const at = (counts.get(tray) ?? 0) + 1;
    counts.set(tray, at);
    return { key, tray, at };
  });
  return new Map(placed.map(({ key, tray, at }) => [key, { at, all: counts.get(tray)! }]));
}

/** 画面从无到有、从有到无的，字那一栏整个重排了：不滑过去，在新的地方淡进来 */
const sameSplit = (was: ReadonlyMap<string, Box>, now: ReadonlyMap<string, Box>) => was.has('face') === now.has('face');

/** 展开的那块里，画面和字排在哪。照排版量，不照眼前看见的：正飞着、滑着的时候量，也是它落定的地方 */
function partsOf(panel: HTMLElement): Map<string, Box> {
  return new Map([...panel.querySelectorAll<HTMLElement>('[data-part]')].map((el) => {
    let x = 0, y = 0;
    for (let one: HTMLElement | null = el; one && one !== panel; one = one.offsetParent as HTMLElement | null) {
      x += one.offsetLeft;
      y += one.offsetTop;
    }
    return [el.dataset.part!, { x, y, w: el.offsetWidth, h: el.offsetHeight }];
  }));
}
