// 去找到的那一页：在哪儿找都到那里，退得回来；再找一句也记一步。那一页要知道是刚搜过来的，还是退回来的。
import { kbPage, navGo } from '../../nav';

let sent: string | null = null;

export function goFind(q: string): void {
  sent = q;
  navGo(kbPage(['find', q]));
}

/** 是刚搜过来的，不是退回来的（画的时候问） */
export const justAsked = (q: string) => sent === q;
/** 那一页接住了 */
export const arrived = () => void (sent = null);
