// 从别处的一句话走进一个主题、一条收藏的原文：一打开就点中那一句、滚到眼前。只管这一回：看过就忘掉，再来照上回看到的样子。
import type { OriginalNote } from '../../bridge';
import { kbPage, navGo, navReplace, originalPage } from '../../nav';
import type { TopicPlan } from './plan';
import { restingAt } from './slide';
import { piecesOf } from './thread';

/** at：哪个主题的号、哪条收藏的 key */
let aimed: { at: string; from: string } | null = null;

/** 走进一个主题；from 是从哪儿来的：知识树上的一句，或知识库里的一个条目、条目里的一句。
 *  replace：眼前这一页没有东西可看，换掉它、不多记一步；root：从侧栏、⌘K 切过去的（不出「‹」） */
export function openTopic(topic: string, from?: string, { replace = false, root = false } = {}): void {
  aimed = from ? { at: topic, from } : null;
  const page = kbPage(['topic', topic]);
  if (replace) navReplace(page);
  else navGo(page, { root });
}

/** 看一条收藏的原文；topic 是从哪个主题看的，claim 是树上的哪一句：点中它在原文里的那一处 */
export function readOriginal(item: string, topic?: string, claim?: string): void {
  aimed = claim ? { at: item, from: claim } : null;
  navGo(originalPage(item, topic));
}

/** from 说的是这一页上哪一句：条目有几句进了这个主题的，取页上最前面那一句；已经不在了是 null */
export function claimFrom(plan: Pick<TopicPlan, 'byId' | 'order'>, from: string): string | null {
  const led = (id: string) => {
    const claim = plan.byId.get(id)!;
    // 不算数了的一句，去换成了的那一句
    return id === from || claim.was.includes(from) || claim.supports.some((one) => !one.removed && (one.entry === from || one.claim === from));
  };
  return plan.order.find(led) ?? null;
}

/** 这一页先点中哪一句；不是从哪一句走来的是 null */
export const aimOf = (topic: string, plan: TopicPlan) => (aimed?.at === topic ? claimFrom(plan, aimed.from) : null);

/** 原文那一页先点中第几处；不是从哪一句走来的、那一处已经不在了是 null */
export function noteAimed(item: string, notes: readonly Pick<OriginalNote, 'claim'>[]): number | null {
  const at = aimed?.at === item ? notes.findIndex((note) => note.claim === aimed!.from) : -1;
  return at < 0 ? null : at;
}

export function aimDone(): void {
  aimed = null;
}

/** 那一句停在窗口的几成处：旁边的依据往下摆得开 */
const REST = 0.3;
/** 露在这以上就算在眼前，不滚 */
const LOW = 0.6;

/** 要看那一句，该滚到哪；就在眼前、不在页上的是 null。spot 是页上哪一处，不写认正文里头一处 */
export const restFor = (scroller: HTMLElement, claim: string, spot: string | null = null) =>
  restAt(scroller, piecesOf(scroller.querySelector('.tp-art')!, { claim, spot })[0]);

/** 要看页上的这几个字，该滚到哪 */
export function restAt(scroller: HTMLElement, words: Element | null | undefined): number | null {
  const line = words?.getClientRects()[0];
  if (!line) return null;
  const { top, height } = scroller.getBoundingClientRect(), y = scroller.scrollTop + line.top - top;
  const seen = y - restingAt(scroller);
  return seen >= 0 && seen <= height * LOW ? null : y - height * REST;
}
