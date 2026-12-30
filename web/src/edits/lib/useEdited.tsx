// 主题页要的「刚改过的一处」：走来看的那一处改动（walked.ts），改了哪几个字给主题页去画，旁边那张小卡在这里做。
import { useEffect, useMemo, useSyncExternalStore } from 'react';
import type { AssistantRef, WindowShell } from '../../bridge';
import type { Edited } from '../../topic-page';
import { EditedCard } from './EditedCard';
import { editFeed } from './editFeed';
import { rowAt, useWalked, walked } from './walked';

const never = () => () => {};

/** topic 是正开着的那一页；onOpen 去看凭的那条收藏。没有要看的是 null；标星不用看，工具栏上那颗星就是 */
export function useEdited(shell: WindowShell, topic: string, onOpen: (item: AssistantRef, quote: string) => void): Edited | null {
  const now = useWalked(), at = now?.topic === topic ? now : null, feed = at && editFeed(shell, at.batch);
  const batch = useSyncExternalStore(feed?.subscribe ?? never, () => feed?.batch() ?? null);
  useEffect(() => {
    feed?.start();
    return () => feed?.stop();
  }, [feed]);
  const row = (at && batch && rowAt(batch, at)) || null;
  // 撤了、挪走了以后它在的页会变：头一回认出来就记住是哪一处
  useEffect(() => {
    if (at && row && at.row === null) walked.set({ ...at, row: row.id });
  }, [at, row]);
  return useMemo(() => {
    if (!feed || !row?.known || row.kind === 'starred') return null;
    const { id, kind, state, was, text, known: { claim, passage } } = row, off = state !== 'done', worded = kind === 'worded';
    return {
      key: off ? null : `${id} ${text}`, claim, passage, off, was: worded ? (was ?? '') : null, now: worded ? (text ?? '') : null,
      card: (drawn) => <EditedCard {...{ feed, row, drawn, onOpen }} />,
    };
  }, [feed, row]);
}
