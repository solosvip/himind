// 从别处的一句话走进一个主题：主题页一打开就点中那一句、滚到眼前。只管这一回：看过就忘掉，再来照上回看到的样子。
import { kbPage, navGo } from '../../nav';
import type { TopicPlan } from './plan';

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

/** 那一句不在眼前就滚过去 */
export function showClaim(scroller: HTMLElement, claim: string): void {
  const line = scroller.querySelector(`.tp-art [data-claim~="${claim}"]`)?.getClientRects()[0];
  if (!line) return;
  const view = scroller.getBoundingClientRect();
  const y = line.top - view.top;
  if (y >= 0 && y <= view.height * LOW) return;
  scroller.scrollTop += y - view.height * REST;
}
