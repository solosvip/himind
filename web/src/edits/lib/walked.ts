// 走到知识库里去看的是哪一处改动：从聊天里、从「改动」那一页走过去时记下，主题页照它把改过的字画出来（useEdited）。
// 只管走来的这一回：离开那一页就忘掉（外壳换了页叫 leaveWalked），再来是干净的一页。
import { useSyncExternalStore } from 'react';
import type { EditBatch, EditRow, EditSpot } from '../../bridge';
import { createStore } from '../../parts';
import { openTopic } from '../../topic-page';

export interface Walked extends EditSpot {
  batch: number;
  /** 是哪一处；从聊天里来的只知道在哪一句，认出来以后记上 */
  row: number | null;
}

export const walked = createStore<Walked | null>(null);

/** 去看它；here 是窗口里正开着的主题，已经在那一页的不换页 */
export function walkTo(to: Walked, here: string | undefined) {
  walked.set(to);
  if (to.topic !== here) openTopic(to.topic, to.claim ?? undefined);
}

/** 现在开着的是 topic（不在主题页上不写）：走来看的不是它，就忘掉 */
export const leaveWalked = (topic: string | undefined) => void (walked.get() && walked.get()!.topic !== topic && walked.set(null));

export const useWalked = () => useSyncExternalStore(walked.subscribe, walked.get);

/** 是这一批里的哪一处。同一句改过几回的，看最后那一回 */
export const rowAt = ({ rows }: Pick<EditBatch, 'rows'>, { row, topic, claim }: Walked): EditRow | undefined =>
  row === null ? rows.findLast(({ known, state }) => known?.topic === topic && known.claim === claim && state === 'done') : rows.find((one) => one.id === row);
