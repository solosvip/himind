// 框和说过的话：头一回画就开始要、跟着变。答完一句，照 after.ts 说的打开那一条、展开；开始写一份报告、改写好的一份、归一遍类，人还在原处就收起聊天、换到那一页看着它做；正看着那一份的不动。
// 要带他去哪一页的也一样；在浏览器里打开、在访达里显示不换这扇窗口，人在哪都照做。
import { useEffect, useRef, useSyncExternalStore } from 'react';
import type { AssistantGoing, AssistantRef, WindowShell } from '../../bridge';
import { narrowedTo } from './ways';
import { afterwards } from './after';
import { batchRef } from './answer';
import { bar, foldBar, showTalk } from './bar';
import { talkData, type TalkData, type TalkState } from './talkData';

export interface TalkAround {
  /** 窗口现在停在哪：哪一页、开着哪条 */
  spot: string;
  here(ref: AssistantRef): boolean;
  /** 正开着每日检查的单子、一批改动 */
  onBatch: boolean;
  onOpen(ref: AssistantRef, quote: string | undefined): void;
  /** 去它要带他去的那一页，或者在浏览器、访达里打开 */
  onGoing(going: AssistantGoing): void;
}

export function useTalk(shell: Pick<WindowShell, 'assistant' | 'subscribe' | 'renew'>, around: TalkAround): TalkState & { talks: TalkData } {
  const talks = talkData(shell), latest = useRef(around);
  latest.current = around;
  useEffect(() => {
    talks.start();
    const typing = () => {
      const { on, text, query } = bar.get();
      return on && (text !== '' || narrowedTo(query));
    };
    const offWrite = talks.onWrite(({ doing }, from) => {
      const { spot, here, onOpen } = latest.current, { report, sort, what } = doing!, title = what ?? '';
      const ref: AssistantRef = sort ? batchRef({ id: sort.edit, title })
        : { kind: 'report', key: `r${report}`, id: report, title, author: null, source: null };
      if (from !== spot || typing() || here(ref)) return;
      foldBar();
      onOpen(ref, undefined);
    });
    const offGo = talks.onGo((goings, from) => {
      const { spot, onGoing } = latest.current, to = goings.findLast((one) => one.how === 'here');
      for (const one of goings) if (one.how !== 'here') onGoing(one);
      if (!to || from !== spot || typing()) return;
      foldBar();
      onGoing(to);
    });
    const offEnd = talks.onEnd((line, from) => {
      const { spot, here, onBatch, onOpen } = latest.current;
      const { open, show, fold } = afterwards(line, { moved: from !== spot, typing: typing(), onBatch, here });
      if (show) showTalk();
      if (fold) foldBar();
      if (open) onOpen(open.ref, open.quote);
    });
    return () => {
      offWrite();
      offGo();
      offEnd();
    };
  }, [talks]);
  return { ...useSyncExternalStore(talks.subscribe, talks.get), talks };
}
