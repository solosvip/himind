// 墙里合集摊开、收起的那一下（提示词第 07 张）：谁在动、路上要多画哪几格、走完了说一声。怎么动在 trayMotion。
// 摊开：先叫 spread，再换成摊开着它的排法，照新的排法从它那一排下面撑开。
// 收起：先叫 gather，照旧的排法收回去；走完了它回话，外面再换成没有它的排法，这时位置正好一样，不用再动。
import { useReducer, useRef, type RefObject } from 'react';
import { closeTray, fade, openTray, restAfter, type TrayParts } from './trayMotion';
import type { Flight, Laid, WallMotion } from './wallMotion';
import type { WallCell, WallPlan } from './wallPlan';

/** 路上露出来的，上下多画这么多 */
const AROUND = 200;
/** 摊开以后滚了不到这么多，算没滚过 */
const STAYED = 2;

interface Moving {
  key: string;
  on: boolean;
  /** ready：等排法换过来（摊开）、等要露出来的画好（收起）；over：收完了，等换成没有它的排法 */
  phase: 'ready' | 'going' | 'over';
  /** 原来看得见的、收完以后看得见的：路上一直画着 */
  keep: ReadonlySet<string>;
  /** 收完停在哪 */
  end: number;
  /** 飞回小格子里的；焦点在里面，收完交给合集那一格 */
  flown: ReadonlySet<string>;
  focused: boolean;
  done(): void;
}

export interface TrayMotion {
  spread(key: string): void;
  gather(key: string): Promise<void>;
  /** 这一格现在看不见，路上要露出来；room：窗口底下算到多远 */
  keeps(cell: WallCell, room: number): boolean;
  /** 这个合集正在摊开、收起 */
  moves(key: string): boolean;
  /** 墙里 y 的一处在正动着的合集下面 */
  under(y: number): boolean;
  /** 排法从 was 换成现在这份，换的就是它：摆好，不用照平常那样滑 */
  turned(was: WallPlan): boolean;
  /** 摆好了：该动的动起来 */
  go(): void;
  /** 路上排法又变了别的：当场走完，照平常滑 */
  drop(): void;
}

interface TrayMotionInput {
  root: RefObject<HTMLElement | null>;
  motion: RefObject<WallMotion | null>;
  /** 上一回摆成什么样 */
  before: RefObject<Laid | null>;
  plan: WallPlan;
  flight: Flight;
}

export function useTrayMotion({ root, motion, before, plan, flight }: TrayMotionInput): TrayMotion {
  const moving = useRef<Moving | null>(null), backs = useRef(new Map<string, { from: number; to: number }>());
  const [, again] = useReducer((count: number) => count + 1, 0);
  const find = (all: WallPlan, key: string | undefined) => all.trays.find((one) => one.key === key);
  const now = moving.current, tray = find(plan, now?.key);
  const elOf = (name: 'tray' | 'cell', key: string) => root.current!.querySelector<HTMLElement>(`[data-${name}="${CSS.escape(key)}"]`);

  function partsOf(key: string): TrayParts {
    const el = elOf('tray', key)!, cells = [...el.querySelectorAll<HTMLElement>('[data-cell]')];
    const minis = new Map([...elOf('cell', key)!.querySelectorAll<HTMLElement>('[data-mini]')].map((one) => [one.dataset.mini!, one]));
    const fliers = cells.flatMap((cell) => {
      const from = minis.get(cell.dataset.cell!);
      return from ? [{ cell, part: cell.querySelector<HTMLElement>('[data-flier]') ?? cell, a: from.getBoundingClientRect() }] : [];
    });
    return { tray: el, head: el.querySelector<HTMLElement>('[data-tray-top]')!, cells, fliers, flight };
  }

  return {
    moves: (key) => now?.key === key,
    under: (y) => tray !== undefined && y >= tray.top + tray.height,
    keeps: ({ key, tray: its, box }, room) => now !== null && (now.keep.has(key) || (now.on && its === now.key && box.y - (tray?.top ?? 0) < room)),
    turned(was) {
      const had = find(was, now?.key) !== undefined;
      return now !== null && (now.on ? now.phase === 'ready' && !had && tray !== undefined : now.phase === 'over' && had && tray === undefined);
    },
    drop() {
      motion.current?.stop();
      const { current } = moving;
      moving.current = null;
      if (current?.phase === 'ready') current.done();
    },
    spread(key) {
      motion.current?.stop();
      const keep = before.current?.drawn ?? new Set<string>();
      // 眼前换了样子：别的合集摊开以前停在哪，不再算数
      backs.current.clear();
      moving.current = { key, on: true, phase: 'ready', keep, end: 0, flown: new Set(), focused: false, done: () => undefined };
    },
    gather: (key) => new Promise((done) => {
      const at = motion.current;
      at?.stop();
      const laid = before.current, its = laid && find(laid.plan, key);
      if (!at || !its) return done();
      const back = backs.current.get(key), { area } = at, stayed = back && Math.abs(area.scrollTop - back.to) < STAYED;
      const end = restAfter(at, laid.plan, its, stayed ? back.from : null), low = its.top + its.height, top = end - at.base - AROUND;
      const shown = laid.plan.cells.filter(({ tray: inside, box }) => {
        const y = box.y - (box.y >= low ? its.height + laid.plan.gap : 0);
        return inside === null && y + box.h > top && y < top + area.clientHeight + 2 * AROUND;
      });
      const focused = elOf('tray', key)?.contains(document.activeElement) ?? false, keep = new Set([...laid.drawn, ...shown.map((one) => one.key)]);
      moving.current = { key, on: false, phase: 'ready', keep, end, flown: new Set(), focused, done };
      backs.current.delete(key);
      again();
    }),
    go() {
      const { current } = moving, at = motion.current;
      if (!current || !at) return;
      const { key, on, phase } = current;
      if (phase === 'over' && !tray) {
        // 换好了：没飞回来的小画面淡进来
        moving.current = null;
        const cell = elOf('cell', key);
        for (const one of cell?.querySelectorAll<HTMLElement>('[data-mini]') ?? []) if (!current.flown.has(one.dataset.mini!)) fade(one, 1);
        if (current.focused) cell?.querySelector<HTMLElement>('[data-face]')?.focus({ preventScroll: true });
        return;
      }
      if (phase !== 'ready' || !tray) return;
      current.phase = 'going';
      if (on) {
        const from = at.area.scrollTop;
        openTray(at, plan, tray, partsOf(key), () => {
          moving.current = null;
          backs.current.set(key, { from, to: at.area.scrollTop });
          again();
        });
      } else {
        closeTray(at, plan, tray, partsOf(key), current.end, (flown) => {
          current.phase = 'over';
          current.flown = new Set([...flown].map((one) => one.dataset.cell!));
          current.done();
        });
      }
    },
  };
}
