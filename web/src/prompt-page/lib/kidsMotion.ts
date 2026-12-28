// 文字那一列里合集摊开、收起的动法（提示词第 07 张）：从它那一行下面撑开、收回去，下面的跟着让。
// 合集可以很长，一路全走会快得看不清：只走眼前露得出来的那一截，窗口底下的一下子到位。
import type { WallMotion } from './wallMotion';
import { px } from './sizes';

/** 窗口底下多走这么一点：最后跳到位的那一下在看不见的地方 */
const BEYOND = 40;
/** 挨着窗口底摊开的，往上让到里面露得出这么多（占工具栏下面那一截的几成） */
const SHOWN = 0.5;

/** 合集自己那一行，和下面装着里面几条的框 */
export interface Kids {
  row: HTMLElement;
  box: HTMLElement;
}

const topIn = ({ area }: WallMotion, el: HTMLElement) => el.getBoundingClientRect().top - area.getBoundingClientRect().top;

/** 里面的在不在眼前：不在的不用动，换掉就是 */
export function kidsSeen(at: WallMotion, { box }: Kids): boolean {
  const top = topIn(at, box);
  return top < at.lid + at.view && top + box.offsetHeight > at.lid;
}

/** 里面的已经摆好了：从它那一行下面撑开 */
export function openKids(at: WallMotion, { row, box }: Kids, done: () => void) {
  const { area, lid, view } = at, full = box.offsetHeight, top = topIn(at, box), from = area.scrollTop;
  const up = Math.max(0, Math.min(top - lid - row.offsetHeight, top + Math.min(full, view * SHOWN) - lid - view));
  const moves = Math.min(full, lid + view - top + up + BEYOND);
  box.dataset.moving = '';
  at.run((e) => {
    box.style.height = `${moves * e}px`;
    if (up) area.scrollTop = from + up * e;
  }, () => {
    box.style.height = '';
    delete box.dataset.moving;
    done();
  });
}

/** 收回到它那一行下面，走完了留着零高，等换成没有它的。滚得深的：那一行正停在工具栏下面，就收在那儿，底下的合上来。
    收完页面变短、滚不到这么下面的，一路平着挪到滚得到的地方 */
export function closeKids(at: WallMotion, { row, box }: Kids, done: () => void) {
  const { area, lid, view } = at, full = box.offsetHeight, top = topIn(at, box), deep = Math.max(0, lid + row.offsetHeight - top);
  const moves = Math.min(full - deep, lid + view - top - deep + BEYOND), from = area.scrollTop - deep;
  const most = Math.max(0, area.scrollHeight - full - area.clientHeight), aim = Math.min(most, Math.max(0, from - (deep ? px('--sp-24') : 0)));
  at.hold(true);
  box.dataset.moving = '';
  // 里面已经滚过去的那一截不走：框矮这么多，字往上挪这么多，看着还在原处
  (box.firstElementChild as HTMLElement).style.translate = `0 ${-deep}px`;
  at.run((e) => {
    box.style.height = `${moves * (1 - e)}px`;
    if (deep || aim !== from) area.scrollTop = from + (aim - from) * e;
  }, () => {
    at.hold(false);
    done();
  });
}
