// 墙的动法：在一排下面分开一块、合上、换到另一条，和重排时一格格滑到新位置。
// 展开的那块盖在墙上，它下面的都照它现在多高往下让（--push-a、--push-b：换到另一条时一块在收、一块在开，各占一个）；
// 让的时候滚动量跟着补，正看着的那条线在屏幕上走一条直线，不跳。位置全从排好的数（wallPlan）算，动的时候不量页面。
// 合集摊开、收起也用这里的几样，怎么走在 trayMotion：它下面的往上让多少写在 --tray 里。
import { reducedMotion, tokenMs, tokenText } from '../../parts';
import { px } from './sizes';
import { tween } from './tween';
import type { WallPlan, WallTray } from './wallPlan';

export interface OpenPanel {
  /** 第几回展开：同一条合上再开是新的一块 */
  serial: number;
  /** 哪一格 */
  key: string;
  /** 正看着它的第几张 */
  face: number;
}

/** 现在开着的，和正在收的 */
export interface Panels {
  now: OpenPanel | null;
  old: OpenPanel | null;
}

export interface Laid {
  plan: WallPlan;
  panels: Panels;
  /** 画着哪几格 */
  drawn: ReadonlySet<string>;
}

const PUSH = ['--push-a', '--push-b'] as const;
export const slotOf = (panel: OpenPanel) => (panel.serial % 2) as 0 | 1;
export const SLOT_NAMES = ['a', 'b'] as const;

/** 一块开在哪一排的下沿；那一条已经不在墙上了是 null */
export function edgeOf(plan: WallPlan, panel: OpenPanel | null): number | null {
  const cell = panel && plan.byKey.get(panel.key);
  return cell ? plan.rows[cell.row]!.bottom : null;
}

/** 墙里从上往下 y 的一处，上面开着哪几块；写了 from 的只要开在它下面的（摊开着的合集自己让过了，里面的只再让开在它里面的） */
export const abovePanels = (plan: WallPlan, { now, old }: Panels, y: number, from = -Infinity): OpenPanel[] =>
  [now, old].filter((one): one is OpenPanel => {
    const edge = edgeOf(plan, one);
    return edge !== null && edge <= y && edge > from;
  });

const clamp = (value: number, low: number, high: number) => Math.min(high, Math.max(low, value));

export class WallMotion {
  /** 两块现在各让出多高（连它下面那条缝） */
  private pushes: [number, number] = [0, 0];
  private halt: (() => void) | null = null;
  /** 一下走完；只是在滑（没有东西要变高变矮）时是 null，停在哪算哪 */
  private finish: (() => void) | null = null;
  /** 展开以前滚到哪：合上时能回去就回去 */
  private backs = new Map<number, number>();
  /** 正在摊开、收起的合集：从哪儿往下的，现在往上让多少（负的） */
  private shifted: { from: number; by: number } | null = null;

  /** stays：点开一条，点着的那格留在原处，看不全的才往上挪 */
  constructor(readonly root: HTMLElement, readonly area: HTMLElement, private readonly stays = false) {}

  get moving() {
    return this.halt !== null;
  }

  /** 正滑到一处去（不是在展开、合上） */
  get sliding() {
    return this.halt !== null && this.finish === null;
  }

  /** 工具栏盖着多高 */
  get lid() {
    return parseFloat(getComputedStyle(this.area).paddingTop) || 0;
  }

  /** 工具栏下面露着多高 */
  get view() {
    return this.area.clientHeight - this.lid;
  }

  /** 墙从滚动内容的哪儿开始。照排版量：正滑着的时候量，也是它落定的地方 */
  get base() {
    let y = 0;
    for (let one: HTMLElement | null = this.root; one && one !== this.area; one = one.offsetParent as HTMLElement | null) y += one.offsetTop;
    return y;
  }

  private push(slot: 0 | 1, height: number) {
    this.pushes[slot] = height;
    this.root.style.setProperty(PUSH[slot], `${height}px`);
  }

  /** 一个合集下面的都往上让这么多；0 是到位了 */
  shift({ top, height }: WallTray, by: number) {
    this.shifted = by ? { from: top + height, by } : null;
    this.root.style.setProperty('--tray', `${by}px`);
  }

  /** 收起合集的路上撑住整块的高，走完再放开：页面一边变短一边滚，短到滚不了那么下面时浏览器会半路拽一下 */
  hold(on: boolean) {
    this.root.style.minHeight = on ? `${this.root.offsetHeight}px` : '';
  }

  /** 墙里 y 的一处，现在往下让了多少 */
  pushed({ plan, panels }: Laid, y: number): number {
    const by = this.shifted && y >= this.shifted.from ? this.shifted.by : 0;
    return abovePanels(plan, panels, y).reduce((sum, one) => sum + this.pushes[slotOf(one)], by);
  }

  /** 展开着的那块的上沿，从墙的上沿算 */
  panelTop({ plan, panels }: Laid, panel: OpenPanel): number {
    const edge = edgeOf(plan, panel) ?? 0, { now, old } = panels, other = panel === now ? old : now, its = edgeOf(plan, other);
    // 同一排换一条：新的在上，收的那块被它往下推
    const above = other !== null && its !== null && (panel === now ? its < edge : its <= edge);
    return edge + plan.gap + (above ? this.pushes[slotOf(other)] : 0);
  }

  /** 直接摆好，不动 */
  settle({ plan, panels: { now } }: Laid, high: number) {
    this.stop();
    for (const slot of [0, 1] as const) this.push(slot, now && slotOf(now) === slot ? high + plan.gap : 0);
  }

  /** 正动着的一下走完 */
  stop() {
    this.halt?.();
    this.halt = null;
    const { finish } = this;
    this.finish = null;
    finish?.();
  }

  /** 这一页不画了 */
  quit() {
    this.halt?.();
    this.halt = this.finish = null;
  }

  /** 照同一条曲线从 0 走到 1。done：走完了，或者半路要它当场走完；没有的停在哪算哪 */
  run(step: (e: number) => void, done: (() => void) | null) {
    const end = () => {
      this.halt = this.finish = null;
      done?.();
    };
    // 减少动态效果：直接到位，展开的那块自己淡进来
    if (reducedMotion()) return void (step(1), end());
    step(0);
    this.halt = tween(step, end);
    this.finish = done && (() => {
      step(1);
      end();
    });
  }

  /** opening 展开、closing 收起（两样都有是换一条）；high：展开那块多高 */
  unfold(laid: Laid, opening: OpenPanel | null, closing: OpenPanel | null, high: number, done: () => void) {
    this.stop();
    const { area, base, lid, view } = this, { plan } = laid, { gap } = plan;
    const row = (panel: OpenPanel) => plan.rows[plan.byKey.get(panel.key)!.row]!;
    const from = closing ? this.pushes[slotOf(closing)] : 0, to = opening ? high + gap : 0;
    const set = (e: number) => {
      if (closing) this.push(slotOf(closing), from * (1 - e));
      if (opening) this.push(slotOf(opening), to * e);
    };
    set(0);
    if (opening) {
      const its = row(opening), tall = its.bottom - its.top, before = closing && plan.byKey.has(closing.key) ? row(closing) : null;
      const above = before !== null && before.bottom < its.bottom, edge = (e: number) => base + its.bottom + gap + (above ? from * (1 - e) : 0);
      // 不在眼前的（从别处点过来）：先把那一排摆到眼前。换一条时下一条就挨着，滑得到的不跳
      const seen = edge(0) - area.scrollTop, near = closing ? 2 * view : 0;
      if (seen < lid - near || seen - tall > lid + view + near) area.scrollTop = edge(0) - lid - Math.min(tall + gap, view * 0.6);
      const start = edge(0) - area.scrollTop, aim = this.stays ? this.keep(start, high, tall + gap) : lid + Math.max(0, (view - high) / 2);
      const back = closing && before === its ? this.backs.get(closing.serial) : undefined;
      this.backs.set(opening.serial, back ?? area.scrollTop);
      this.run((e) => {
        set(e);
        area.scrollTop = edge(e) - (start + (aim - start) * e);
      }, done);
    } else if (closing) {
      const its = edgeOf(plan, closing) === null ? null : row(closing);
      if (!its) return set(1), done();
      const { box } = plan.byKey.get(closing.key)!, top = base + box.y, back = this.backs.get(closing.serial) ?? area.scrollTop;
      // 回到展开以前的地方；在那儿它露不到一半的（本来就只露一条边、中间换过别的条），挪到整张露出来
      const bare = Math.min(top + box.h, back + lid + view) - Math.max(top, back + lid);
      const end = bare >= Math.min(box.h, view) / 2 ? back
        : Math.min(top - lid - px('--sp-8'), Math.max(back, top + box.h - lid - view + px('--sp-24')));
      const edge = base + its.bottom, start = edge - area.scrollTop, aim = edge - end;
      this.run((e) => {
        set(e);
        area.scrollTop = edge - (start + (aim - start) * e);
      }, done);
    }
  }

  /** 展开的那块上沿停在哪：点着的那格不动；底下露不全的，往上挪到露全，最多挪到那一格顶着工具栏。above：那一格连它下面的缝多高 */
  private keep(start: number, high: number, above: number): number {
    const { lid, view } = this, top = lid + px('--sp-12') + above, from = start < lid ? top : start, end = lid + view - px('--row-x');
    return from + high <= end ? from : Math.max(Math.min(from, top), end - high);
  }

  /** 展开着的那块自己变高变矮（换看另一张）：上沿不动，放不下了才往上让 */
  resize(laid: Laid, panel: OpenPanel, high: number) {
    this.stop();
    const slot = slotOf(panel), from = this.pushes[slot], to = high + laid.plan.gap;
    if (Math.abs(to - from) < 1) return;
    const { area, lid, view } = this, edge = this.base + this.panelTop(laid, panel), start = edge - area.scrollTop;
    const aim = this.stays && start < lid ? this.inside(start, from - laid.plan.gap, high) : clamp(start, lid, Math.max(lid, lid + view - high));
    const still = () => undefined;
    this.run((e) => {
      this.push(slot, from + (to - from) * e);
      area.scrollTop = edge - (start + (aim - start) * e);
    }, still);
  }

  /** 读到长长一条的半截时它变高变矮：填几个字的不动；换了一份的，照读到几成找回差不多的地方 */
  private inside(start: number, was: number, now: number): number {
    return Math.abs(now - was) < px('--sp-48') ? start : this.lid - ((this.lid - start) * now) / was;
  }

  /** 滑到滚动量 to：很远的先跳到附近，只滑最后一段 */
  scrollTo(to: number, jump: boolean) {
    this.stop();
    const { area } = this, near = area.clientHeight * 0.7, end = clamp(to, 0, area.scrollHeight - area.clientHeight), far = end - area.scrollTop;
    if (jump || reducedMotion()) return void (area.scrollTop = end);
    if (Math.abs(far) > near) area.scrollTop = end - Math.sign(far) * near;
    const start = area.scrollTop;
    this.run((e) => void (area.scrollTop = start + (end - start) * e), null);
  }

  /** 手一滚就不滑了，停在这儿；正在展开、合上的走完它 */
  letGo() {
    if (!this.finish) this.stop();
  }
}

/** 屏幕上的一块 */
export type Rect = Pick<DOMRect, 'left' | 'top' | 'width' | 'height'>;

/** 画面从墙上的 a 那么大、那个地方长大到展开的那块里；back 是缩回去 */
export function fly(panel: HTMLElement, a: Rect | null, back: boolean) {
  const target = panel.querySelector<HTMLElement>('[data-fly]');
  if (target && a) flight(target, a, back, { round: [px('--r-float'), px('--r-float')], lead: 0.5 });
}

export interface Flight {
  /** 圆角：在 a 那儿多大，到位了多大 */
  round: readonly [small: number, big: number];
  /** 在 a 那儿只露得出一截的，露哪一截：0 是开头，0.5 是正中 */
  lead: number;
}

/** 一块东西从 a 那么大、那个地方长到它自己的位置，被裁着的那一圈跟着放开；back 是缩回去 */
export function flight(target: HTMLElement, a: Rect, back: boolean, { round: [small, big], lead }: Flight) {
  const b = target.getBoundingClientRect();
  if (reducedMotion() || !a.width || !b.width) return;
  const k = Math.max(a.width / b.width, a.height / b.height), [x, y] = [b.width - a.width / k, b.height - a.height / k];
  const [left, top] = [x * lead, y * lead], origin = { transformOrigin: '0 0' };
  const from = {
    ...origin, transform: `translate(${a.left - left * k - b.left}px, ${a.top - top * k - b.top}px) scale(${k})`,
    clipPath: `inset(${top}px ${x - left}px ${y - top}px ${left}px round ${small / k}px)`,
  };
  const to = { ...origin, transform: 'none', clipPath: `inset(0px 0px 0px 0px round ${big}px)` };
  target.animate(back ? [to, from] : [from, to], { duration: tokenMs('--t-layout'), easing: tokenText('--ease-layout'), fill: back ? 'forwards' : 'none' });
}
