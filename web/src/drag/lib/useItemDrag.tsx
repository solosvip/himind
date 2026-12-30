// 把内容拖到侧栏上（新原型 拖放.js，docs/adr/0009：拖起来的小卡片由网页自己画）：按住一条直接拖，在正文字上要先按住一小会儿
// （免得和选字冲突）。拖起来时缩成一张小卡片（头像、名字、开头一句）跟着光标走，带一点跟随的惯性；选了几条时是一叠卡片带数量（第 16 张工单）。
// 能放的地方写着 data-drop（侧栏的分类「cat:编号」、拖着时才有的「newcat」、废纸篓「trash」，第 15 张工单）：拖到上面它出灰块、轻轻一弹，
// 卡片下面一条深灰小字说松手会怎样（「放进「AI 工具」」）。松手卡片飞进那个落点的数字、缩小淡掉，再交给 onDrop；Esc 或在别处松手，飞回原处。
// 侧栏收着时，拖了一会儿它自己浮出来（onPeek），放完再收回去。松手这一下不算点开那一条。
// 拖到能滚的落点区（写着 data-drop-scroll 的，侧栏）的上下边附近，它自己滚（和访达的侧栏一样），离边越近滚得越快：
// 废纸篓、靠下的分类被挤到看不见的地方时也拖得过去（第 15 张工单）。
// 用法：给要拖的列表（list），每一行写 data-item-id；行里写着 data-drag-hold 的地方（正文）要先按住一会儿；按钮、链接、输入框按下去不拖（按钮上写了 data-drag-ok 的照拖）。
import { useEffect, useRef, useState, type ReactNode } from 'react';
import { createPortal } from 'react-dom';
import { Icon, type IconName } from '../../icons';
import { animate, Avatar, celebrate, flyTo, tokenMs } from '../../parts';
import './drag.css';

/** 卡片上画什么；不写 avatar 的不画头像 */
export interface DragCard {
  avatar?: string | null;
  name: string;
  seed?: string;
  text: string;
}

export interface ItemDragOptions {
  /** 要拖的列表那一块 */
  list(): HTMLElement | null;
  /** 按住的是这一条：拖哪几条（选了几条时是选着的那些，第 16 张工单） */
  idsFor(id: number): number[];
  card(id: number): DragCard | null;
  /** 落点写的那个（cat:3、newcat）怎么说 */
  describe(drop: string, target: HTMLElement): { icon: IconName; text: string } | null;
  /** 放下了：drop 是落点写的那个，target 是落点那一块 */
  onDrop(drop: string, ids: number[], target: HTMLElement): void;
  /** 侧栏收着时浮出来（true）、放完收回去（false） */
  onPeek(on: boolean): void;
}

/** 挪多远才算拖起来 */
const START_PX = 4;
/** 在正文字上按住多久才能拖 */
const HOLD_MS = 300;
/** 拖了多久侧栏浮出来、放完多久收回去（新原型） */
const PEEK_IN_MS = 240;
const PEEK_OUT_MS = 650;
/** 卡片跟光标的那点惯性：每一帧走剩下距离的这么多 */
const FOLLOW = 0.38;
/** 卡片在光标右下多远（光标不压着卡片，也看得见下面的落点） */
const OFFSET_X = 14;
const OFFSET_Y = 10;
/** 离能滚的落点区上下边多近开始自己滚，贴着边时一帧滚多少 */
const SCROLL_EDGE = 48;
const SCROLL_MAX = 14;

/** 拖到能滚的落点区的上下边附近：滚一下；滚了回 true */
function autoScroll(x: number, y: number): boolean {
  const area = document.elementFromPoint(x, y)?.closest<HTMLElement>('[data-drop-scroll]');
  if (!area) return false;
  const box = area.getBoundingClientRect();
  const speed = (gap: number) => Math.ceil(((SCROLL_EDGE - Math.max(gap, 0)) / SCROLL_EDGE) * SCROLL_MAX);
  const above = y - box.top;
  const below = box.bottom - y;
  const step = above < SCROLL_EDGE ? -speed(above) : below < SCROLL_EDGE ? speed(below) : 0;
  if (step === 0) return false;
  const before = area.scrollTop;
  area.scrollTop += step;
  return area.scrollTop !== before;
}

type Session = { ids: number[]; cards: DragCard[] };

/** over：光标下的落点写的那个（cat:3、newcat），不在落点上是 null；layer：跟着光标走的小卡片 */
export function useItemDrag(options: ItemDragOptions): { dragging: boolean; over: string | null; layer: ReactNode } {
  const [session, setSession] = useState<Session | null>(null);
  const [label, setLabel] = useState<{ icon: IconName; text: string } | null>(null);
  const token = useRef<HTMLDivElement>(null);
  const latest = useRef(options);
  latest.current = options;
  // 卡片眼下在哪、要去哪（光标）；一帧一帧追
  const motion = useRef({ x: 0, y: 0, tx: 0, ty: 0, raf: 0 });
  const [live, setLive] = useState(false);
  const [over, setOver] = useState<string | null>(null);

  useEffect(() => {
    const down = (e: PointerEvent) => {
      const root = latest.current.list();
      if (e.button !== 0 || e.metaKey || e.ctrlKey || e.shiftKey || e.altKey || !root || !(e.target instanceof Element)) return;
      const row = e.target.closest<HTMLElement>('[data-item-id]');
      const held = e.target.closest('button, a, input, textarea, [data-no-drag]');
      if (!row || !root.contains(row) || (held && !held.hasAttribute('data-drag-ok'))) return;
      const id = Number(row.dataset.itemId);
      const x0 = e.clientX;
      const y0 = e.clientY;
      const onText = !!e.target.closest('[data-drag-hold]');
      let ok = !onText;
      let started = false;
      let target: HTMLElement | null = null;
      let ids: number[] = [];
      let peek = 0;
      const hold = onText
        ? window.setTimeout(() => {
            ok = true;
            row.dataset.lifting = '';
            getSelection()?.removeAllRanges();
          }, HOLD_MS)
        : 0;

      const place = () => {
        const m = motion.current;
        if (token.current) token.current.style.transform = `translate(${m.x + OFFSET_X}px, ${m.y + OFFSET_Y}px)`;
      };
      const tick = () => {
        const m = motion.current;
        m.x += (m.tx - m.x) * FOLLOW;
        m.y += (m.ty - m.y) * FOLLOW;
        place();
        // 滚了以后光标下面换了一行：重新看落在哪
        if (started && autoScroll(m.tx, m.ty)) aim(m.tx, m.ty);
        m.raf = requestAnimationFrame(tick);
      };
      const start = (ev: PointerEvent) => {
        started = true;
        clearTimeout(hold);
        delete row.dataset.lifting;
        ids = latest.current.idsFor(id);
        const cards = ids.slice(0, 3).flatMap((one) => latest.current.card(one) ?? []);
        if (!cards.length) return stop();
        getSelection()?.removeAllRanges();
        document.documentElement.dataset.dragging = '';
        const m = motion.current;
        m.x = m.tx = ev.clientX;
        m.y = m.ty = ev.clientY;
        setSession({ ids, cards });
        setLabel(null);
        setLive(true);
        for (const one of ids) document.querySelector(`[data-item-id="${one}"]`)?.setAttribute('data-drag-src', '');
        peek = window.setTimeout(() => latest.current.onPeek(true), PEEK_IN_MS);
        m.raf = requestAnimationFrame(tick);
        addEventListener('keydown', esc, true);
      };
      const follow = (ev: PointerEvent) => {
        const m = motion.current;
        m.tx = ev.clientX;
        m.ty = ev.clientY;
        aim(ev.clientX, ev.clientY);
      };
      /** 光标下面是哪个落点 */
      const aim = (x: number, y: number) => {
        const under = document.elementFromPoint(x, y);
        const t = under?.closest<HTMLElement>('[data-drop]') ?? null;
        if (t === target) return;
        if (target) delete target.dataset.dropHover;
        target = t;
        if (t) {
          t.dataset.dropHover = '';
          animate(t, [{ transform: 'scale(1)' }, { transform: 'scale(1.02)' }, { transform: 'scale(1)' }], { duration: tokenMs('--t-control') });
        }
        setOver(t?.dataset.drop ?? null);
        setLabel(t ? latest.current.describe(t.dataset.drop ?? '', t) : null);
      };
      const move = (ev: PointerEvent) => {
        if (started) return follow(ev);
        if (Math.hypot(ev.clientX - x0, ev.clientY - y0) < START_PX) return;
        if (!ok) return stop();
        start(ev);
        follow(ev);
      };
      /** 拖完收尾：卡片飞到 to 那一块（落点的数字，或者原来那一行），飞完拿掉 */
      const finish = (to: DOMRect, scaleTo: number) => {
        const m = motion.current;
        cancelAnimationFrame(m.raf);
        clearTimeout(peek);
        removeEventListener('keydown', esc, true);
        delete document.documentElement.dataset.dragging;
        for (const el of document.querySelectorAll<HTMLElement>('[data-drop-hover]')) delete el.dataset.dropHover;
        for (const el of document.querySelectorAll<HTMLElement>('[data-drag-src]')) delete el.dataset.dragSrc;
        setLive(false);
        setOver(null);
        window.setTimeout(() => latest.current.onPeek(false), PEEK_OUT_MS);
        // 松手时别让这一下变成「点开」
        const eat = (ev: MouseEvent) => {
          ev.stopPropagation();
          ev.preventDefault();
        };
        addEventListener('click', eat, { capture: true, once: true });
        window.setTimeout(() => removeEventListener('click', eat, true), 0);
        const el = token.current;
        if (!el) return setSession(null);
        void flyTo(el, to, { scaleTo }).then(() => setSession(null));
      };
      const cancel = () => finish(row.isConnected ? row.getBoundingClientRect() : new DOMRect(x0, y0, 0, 0), 0.9);
      const up = () => {
        if (!started) return stop();
        stop();
        const t = target;
        if (!t) return cancel();
        const count = t.querySelector('.nav-row-count') ?? t;
        finish(count.getBoundingClientRect(), 0.3);
        const drop = t.dataset.drop ?? '';
        // 卡片快飞到了再放进去：数字在卡片落进去的那一下变
        window.setTimeout(() => {
          celebrate(t.querySelector('.nav-row-lead') ?? t);
          latest.current.onDrop(drop, ids, t);
        }, tokenMs('--t-control') * 0.6);
      };
      const esc = (ev: KeyboardEvent) => {
        if (ev.key !== 'Escape') return;
        ev.stopPropagation();
        ev.preventDefault();
        stop();
        cancel();
      };
      /** 不再听这一下按住 */
      const stop = () => {
        clearTimeout(hold);
        delete row.dataset.lifting;
        removeEventListener('pointermove', move, true);
        removeEventListener('pointerup', up, true);
        removeEventListener('pointercancel', abort, true);
        removeEventListener('dragstart', noNative, true);
      };
      const abort = () => {
        if (!started) return stop();
        stop();
        cancel();
      };
      // 按住的这一下由这里管：浏览器自己的拖（拖图片、拖选中的字）不起来，不然它一起来这边就收到「取消」
      const noNative = (ev: DragEvent) => {
        if (ok) ev.preventDefault();
      };
      addEventListener('dragstart', noNative, true);
      addEventListener('pointermove', move, true);
      addEventListener('pointerup', up, true);
      addEventListener('pointercancel', abort, true);
    };
    document.addEventListener('pointerdown', down);
    return () => document.removeEventListener('pointerdown', down);
  }, []);

  // 画在整页最外面：画在哪个列表里，都不会被它裁掉、被侧栏盖住
  const layer = session && createPortal(
    <div
      ref={token}
      className="drag-token"
      data-many={session.ids.length > 1 || undefined}
      data-target={label ? '' : undefined}
      style={{ transform: `translate(${motion.current.x + OFFSET_X}px, ${motion.current.y + OFFSET_Y}px)` }}
      aria-hidden
    >
      <div className="drag-token-in">
        {session.cards.map((card, i) => (
          <div key={i} className="drag-card" data-i={i}>
            <div className="drag-card-head">
              {card.avatar !== undefined && <Avatar src={card.avatar} name={card.name} seed={card.seed ?? card.name} size="xs" />}
              <b>{card.name}</b>
            </div>
            {card.text && <div className="drag-card-text">{card.text}</div>}
          </div>
        ))}
        {session.ids.length > 1 && <span className="drag-badge">{session.ids.length}</span>}
        <div className="drag-label">
          {label && <Icon name={label.icon} size="md" />}
          {label?.text}
        </div>
      </div>
    </div>,
    document.body,
  );
  return { dragging: live, over, layer };
}
