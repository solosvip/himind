// 从别处的一句话走进一个主题：主题页一打开就点中那一句、滚到眼前。只管这一回：看过就忘掉，再来照上回看到的样子。
import { kbPage, navGo } from '../../nav';
import type { TopicPlan } from './plan';
import { restingAt } from './slide';
import { piecesOf } from './thread';

let aimed: { topic: string; from: string } | null = null;

/** 走进一个主题；from 是从哪儿来的：知识树上的一句，或知识库里的一个条目、条目里的一句 */
export function openTopic(topic: string, from?: string): void {
  aimed = from ? { topic, from } : null;
  navGo(kbPage(['topic', topic]));
}

/** from 说的是这一页上哪一句：条目有几句进了这个主题的，取页上最前面那一句；已经不在了是 null */
export function claimFrom(plan: Pick<TopicPlan, 'byId' | 'order'>, from: string): string | null {
  const led = (id: string) => {
    const claim = plan.byId.get(id)!;
    return id === from || claim.supports.some((one) => !one.removed && (one.entry === from || one.claim === from));
  };
  return plan.order.find(led) ?? null;
}

/** 这一页先点中哪一句；不是从哪一句走来的是 null */
export const aimOf = (topic: string, plan: TopicPlan) => (aimed?.topic === topic ? claimFrom(plan, aimed.from) : null);

export function aimDone(): void {
  aimed = null;
}

/** 那一句停在窗口的几成处：旁边的依据往下摆得开 */
const REST = 0.3;
/** 露在这以上就算在眼前，不滚 */
const LOW = 0.6;

/** 要看那一句，该滚到哪；就在眼前、不在页上的是 null */
export const restFor = (scroller: HTMLElement, claim: string) => restAt(scroller, piecesOf(scroller.querySelector('.tp-art')!, { claim, spot: null })[0]);

/** 要看页上的这几个字，该滚到哪 */
export function restAt(scroller: HTMLElement, words: Element | null | undefined): number | null {
  const line = words?.getClientRects()[0];
  if (!line) return null;
  const { top, height } = scroller.getBoundingClientRect(), y = scroller.scrollTop + line.top - top;
  const seen = y - restingAt(scroller);
  return seen >= 0 && seen <= height * LOW ? null : y - height * REST;
}
