// 文字那一类怎么滚：左边那一列题目跟着页面滚，右边那一栏停在工具栏下面、一直长到窗口底（上面的大字滚走了，它就更高）。
// 记着看到哪、说是滚到哪一组、去一组；题目多了少了、变宽变窄时，眼前头一条留在原处（它挪去了别的组、没有了，就让眼前别的大多数不动），
// 别的滑过去。换了搜的、筛的，从头看起。
// 位置都照排版量（offsetTop），不量眼前看见的：正滑着的时候量，也是落定的地方。滑动、工具栏盖着多高这些和墙是同一份（WallMotion）。
import { recallPlace, rememberPlace } from '../../long-list';
import type { ShelfKey } from '../../prompts';
import { glide } from './glide';
import { px } from './sizes';
import { WallMotion } from './wallMotion';
import { shelfAt, steadyBy } from './wallPlan';
import { fadeEdges } from './wordColumns';

/** 停下来多久才算不在滚了 */
const STILL_MS = 140;
/** 窗口再矮，全文也露这么高，多出来的跟着页面滚 */
const LEAST = 120;
/** 眼前上下多远以内的才滑，再远的直接到位 */
const NEAR = 200;

/** 左边的一行：题目、正在来的、一组的标题（shelf 是哪一组）；of 是在哪一组里 */
interface Row {
  el: HTMLElement;
  key: string;
  shelf: ShelfKey | null;
  of: ShelfKey | null;
  y: number;
  h: number;
}

interface Laid {
  asked: string;
  /** 整块从滚动内容的哪儿开始 */
  base: number;
  rows: readonly Row[];
}

export interface DeskScrollOptions {
  /** 记住看到哪用的名字；resume：接着上回看到的地方 */
  place: string;
  resume: boolean;
  /** 右边那一栏，和里面装全文的框；一条题目都没有时是 null */
  pane(): { pane: HTMLElement; box: HTMLElement } | null;
  /** 滚到哪一组了 */
  onShelf(key: ShelfKey | null): void;
}

export class DeskScroll {
  private readonly motion: WallMotion;
  private readonly resized: ResizeObserver;
  private laid: Laid | null = null;
  private eye;
  /** 刚点的那一组：滑着、到了以后都亮它，自己再滚才不算 */
  private aimed: ShelfKey | null = null;
  private seen = { top: 0, at: -STILL_MS };

  /** root 里每一行写着 data-row，标题另写 data-shelf */
  constructor(private readonly root: HTMLElement, private readonly area: HTMLElement, private readonly options: DeskScrollOptions) {
    this.motion = new WallMotion(root, area);
    this.eye = (options.resume && recallPlace(options.place)) || ('top' as const);
    // 上面那几个大字、那一行提示变高变矮，窗口变高变矮：右边那一栏跟着
    this.resized = new ResizeObserver(() => this.fit());
    this.resized.observe(area);
    const page = root.closest('.prompts-page');
    if (page) this.resized.observe(page);
    area.addEventListener('scroll', this.onScroll, { passive: true });
    area.addEventListener('wheel', this.onWheel, { passive: true });
  }

  quit() {
    this.motion.quit();
    this.resized.disconnect();
    this.area.removeEventListener('scroll', this.onScroll);
    this.area.removeEventListener('wheel', this.onWheel);
  }

  /** 滚着、滑着：这时从鼠标底下经过的不算指着它 */
  get busy() {
    return this.motion.moving || performance.now() - this.seen.at < STILL_MS;
  }

  private onScroll = () => {
    const at = performance.now();
    if (!this.motion.moving && at - this.seen.at > STILL_MS) this.aimed = null;
    this.seen.at = at;
    this.look();
  };

  private onWheel = () => {
    this.aimed = null;
    this.motion.letGo();
  };

  /** 题目重新排过了。still：正拖着窗口，直接到位 */
  lay(asked: string, still: boolean) {
    const { motion, area, laid: was, eye } = this, { sliding } = motion, top = this.seen.top, rows = this.measure();
    motion.stop();
    const { base } = motion, olds = new Map(was?.rows.map((one) => [one.key, one]));
    const stayed = rows.filter((one) => !was || olds.get(one.key)?.of === one.of);
    this.laid = { asked, base, rows };
    if (was && was.asked !== asked) area.scrollTop = 0;
    else if (eye === 'top') area.scrollTop = was ? top : 0;
    else {
      const seen = (y: number) => y > top && y < top + area.clientHeight;
      const moves = stayed.flatMap(({ key, y }) => (was && seen(was.base + olds.get(key)!.y) ? [y - olds.get(key)!.y] : []));
      // 谁都不在原来那组了（忽然分了组、不分了）：还是照头一条
      const its = (moves.length ? stayed : rows).find((one) => one.key === eye.key);
      area.scrollTop = its ? base + its.y - eye.offset : was ? base + top - was.base + steadyBy(moves) : 0;
    }
    if (was && !still) this.carry(was, top);
    this.look();
    // 正滑去一组时排法变了：照新的接着去
    if (sliding && was?.asked === asked) this.toShelf(this.aimed, false);
  }

  /** 从 was 那时候屏幕上的地方滑到现在的地方；原来不在眼前的、新来的原地淡进来 */
  private carry(was: Laid, top: number) {
    const { area } = this, { base, rows } = this.laid!, now = area.scrollTop, near = (y: number) => y > -NEAR && y < area.clientHeight + NEAR;
    const before = new Map(was.rows.map((one) => [one.key, was.base + one.y - top]));
    for (const { el, key, y } of rows) {
      const to = base + y - now, from = before.get(key), box = (at: number) => ({ x: 0, y: at, w: 1, h: 1 });
      if (near(to)) glide(el, from !== undefined && near(from) ? box(from) : null, box(to), false);
    }
  }

  private measure(): Row[] {
    let of: ShelfKey | null = null;
    return [...this.root.querySelectorAll<HTMLElement>('[data-row]')].map((el) => {
      const { row, shelf: at } = el.dataset, shelf = at === undefined ? null : at === 'recent' ? at : Number(at);
      of = shelf ?? of;
      return { el, key: row!, shelf, of, y: el.offsetTop, h: el.offsetHeight };
    });
  }

  /** 滚到哪了：记下来，说是哪一组 */
  private look() {
    const { area, motion, options } = this, laid = this.laid;
    if (!laid) return;
    const top = (this.seen.top = area.scrollTop), base = (laid.base = motion.base), line = top + motion.lid - base;
    const first = line <= 0 ? undefined : laid.rows.find((one) => one.shelf === null && one.y + one.h > line);
    this.eye = first ? { key: first.key, offset: base + first.y - top } : 'top';
    rememberPlace(options.place, this.eye);
    // 快到底的几组滚不到最上面：到底了算最后一组
    const heads = laid.rows.flatMap(({ shelf, y }) => (shelf === null ? [] : [{ key: shelf, y }]));
    const ended = top + area.clientHeight > area.scrollHeight - 3, { aimed } = this;
    const on = top < px('--sp-48') ? null : ended ? (heads.at(-1)?.key ?? null) : shelfAt(heads, line + px('--sp-48'));
    options.onShelf(heads.some((one) => one.key === aimed) ? aimed : on);
    this.fit();
  }

  /** 右边那一栏从它现在的上沿长到窗口底，离底边留一点；还有没露完的字，框自己接住滚轮和空格 */
  fit() {
    const at = this.options.pane();
    if (!at) return;
    const { area, motion } = this, { pane, box } = at, gap = px('--sp-24');
    const rest = motion.base + parseFloat(getComputedStyle(pane).marginTop), top = Math.max(rest - area.scrollTop, motion.lid + gap);
    const high = `${Math.max(box.offsetTop + Math.min(box.scrollHeight, LEAST), Math.floor(area.clientHeight - top - gap))}px`;
    if (pane.style.maxHeight !== high) pane.style.maxHeight = high;
    fadeEdges(box);
    const more = box.scrollHeight > box.clientHeight + 1;
    if (more && !box.hasAttribute('tabindex')) box.tabIndex = 0;
    else if (!more) box.removeAttribute('tabindex');
  }

  /** 去一组的开头（null 是最上面）；jump 直接到，不滑 */
  toShelf(key: ShelfKey | null, jump: boolean) {
    const heads = this.laid?.rows.filter((one) => one.shelf !== null) ?? [], head = heads.find((one) => one.shelf === key);
    this.aimed = head?.shelf ?? null;
    // 头一组就是最上面；别的停在工具栏下面一点
    this.motion.scrollTo(!head || head === heads[0] ? 0 : this.motion.base + head.y - this.motion.lid - px('--sp-24'), jump);
    this.look();
  }

  /** 让一条题目露出来：头一条是回到最上面，一组的头一条连标题一起露 */
  reveal(key: string) {
    const rows = this.laid?.rows ?? [], index = rows.findIndex((one) => one.key === key), its = rows[index];
    if (!its) return;
    const { area, motion } = this, { base } = motion, above = rows[index - 1], from = above && above.shelf !== null ? above.y : its.y;
    const low = base + its.y + its.h + px('--sp-48') - area.clientHeight, high = base + from - motion.lid - px('--sp-24');
    const to = rows.find((one) => one.shelf === null) === its ? 0 : Math.min(high, Math.max(low, area.scrollTop));
    if (Math.abs(to - area.scrollTop) < 1) return;
    motion.stop();
    area.scrollTop = to;
  }
}
