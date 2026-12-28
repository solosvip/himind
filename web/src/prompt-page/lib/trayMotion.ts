// 合集在原地摊开、收起时的动法（提示词第 07 张）。排法一次摆到底：摊开是先换成新的排法再动，收起是照旧的排法走完了才换。
// 路上只有它下面的那些在动：照 --tray 往上让多少，摊开的那一块照它裁底边（wall.css），滚动量同时补，眼前那条线在屏幕上走一条直线。
// 合集可以很长（一百条有十来屏），一路全走会快得看不清：只走眼前露得出来的那一截，看不见的一下子到位。
// 前几条从合集那一格的小格子里飞到位，收的时候飞回去；别的淡进淡出。
import { reducedMotion, tokenMs } from '../../parts';
import { px } from './sizes';
import { flight, type Flight, type Rect, type WallMotion } from './wallMotion';
import type { WallPlan, WallTray } from './wallPlan';

/** 窗口底下多走这么一点：最后跳到位的那一下在看不见的地方 */
const BEYOND = 40;
/** 摊开以后，合集那一排的下沿最高让到工具栏下面这一截的几成处：上面还留着它那一排，看得出是从哪儿摊开的 */
const HIGHEST = 0.3;

/** 从小格子里飞出来的一条：a 是它那一小格在屏幕上的位置，part 是这一条里飞的那一块 */
export interface Flier {
  cell: HTMLElement;
  part: HTMLElement;
  a: Rect;
}

/** 摊开的那块画着的几样 */
export interface TrayParts {
  tray: HTMLElement;
  head: HTMLElement;
  cells: readonly HTMLElement[];
  fliers: readonly Flier[];
  /** 小格子里的画面和这一条怎么对上 */
  flight: Flight;
}

const rowOf = (plan: WallPlan, tray: WallTray) => plan.rows[plan.byKey.get(tray.key)!.row]!;

/** 淡进来、淡出去；淡出去的停在看不见，等着拿走 */
export function fade(el: Element, to: 0 | 1, delay = 0) {
  el.animate([{ opacity: 1 - to }, { opacity: to }], { duration: tokenMs('--t-swap'), delay, fill: to ? 'backwards' : 'forwards' });
}

/** 新的排法已经摆好（tray 在里面了）：从它那一排下面撑开 */
export function openTray(at: WallMotion, plan: WallPlan, tray: WallTray, { tray: el, head, cells, fliers, flight: how }: TrayParts, done: () => void) {
  const { area, base, lid, view } = at, full = tray.height + plan.gap, edge = base + rowOf(plan, tray).bottom, start = edge - area.scrollTop;
  // 整块摆得下的正好露全，摆不下的最多让到三成处；本来就更靠上的不动
  const aim = Math.min(start, Math.max(lid + view * HIGHEST, lid + view - full)), moves = Math.min(full, lid + view - aim + BEYOND);
  const flying = new Set(fliers.map((one) => one.cell));
  for (const one of [head, ...cells]) if (!flying.has(one)) fade(one, 1, 120);
  el.toggleAttribute('data-flying', fliers.length > 0);
  for (const { cell, part, a } of fliers) {
    flight(part, a, false, how);
    // 画面以外的（胶片底下的名字）淡进来
    if (part !== cell) for (const one of part.parentElement!.children) if (one !== part) fade(one, 1, 120);
  }
  at.run((e) => {
    at.shift(tray, -full + moves * e);
    area.scrollTop = edge - (start + (aim - start) * e);
  }, () => {
    at.shift(tray, 0);
    el.removeAttribute('data-flying');
    done();
  });
}

/** 收起以后滚到哪。back 是摊开以前的地方，摊开以后没滚过才有；滚过了的，合集那一格还看得见大半就原地不动，不然让它停在工具栏下面 */
export function restAfter({ area, base, lid, view }: WallMotion, plan: WallPlan, tray: WallTray, back: number | null): number {
  const { box } = plan.byKey.get(tray.key)!, top = area.scrollTop, its = base + box.y;
  const most = Math.max(0, area.scrollHeight - tray.height - plan.gap - area.clientHeight);
  const seen = Math.min(its + box.h, top + lid + view) - Math.max(its, top + lid) >= Math.min(box.h, view) / 2;
  return Math.min(most, Math.max(0, back ?? (seen ? top : its - lid - px('--sp-8'))));
}

/** 排法还是旧的：收回到那一排下面，停在 end。走完了在 done 里换成新的，位置正好一样；flown 是飞回小格子里的那几条 */
export function closeTray(at: WallMotion, plan: WallPlan, tray: WallTray, parts: TrayParts, end: number, done: (flown: ReadonlySet<HTMLElement>) => void) {
  const { area, base, lid, view } = at, full = tray.height + plan.gap, edge = base + rowOf(plan, tray).bottom, start = edge - area.scrollTop, aim = edge - end;
  // 滚得深的：上面那几排直接挪到窗口顶外面等着，里面的用位移补回来，看着还在原处；然后上下一起合拢，里面的淡掉
  const from = Math.max(0, start), deep = from - start, low = Math.max(deep, full - (lid + view - from + BEYOND));
  const fliers = deep ? [] : parts.fliers, flying = new Set(fliers.map((one) => one.cell));
  parts.tray.toggleAttribute('data-flying', fliers.length > 0);
  for (const el of [parts.head, ...parts.cells]) if (!flying.has(el)) fade(el, 0);
  for (const { cell, part, a } of fliers) {
    flight(part, a, true, parts.flight);
    if (part !== cell) for (const one of part.parentElement!.children) if (one !== part) fade(one, 0);
  }
  if (deep) parts.tray.style.setProperty('--tray-in', `${-deep}px`);
  at.hold(true);
  at.run((e) => {
    at.shift(tray, -low - (full - low) * e);
    area.scrollTop = edge - (from + (aim - from) * e);
  }, () => {
    at.hold(false);
    at.shift(tray, 0);
    done(reducedMotion() ? new Set() : flying);
  });
}
