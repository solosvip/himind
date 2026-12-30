// 框和说过的话：头一回画就开始要、跟着变。答完一句，照 after.ts 说的打开那一条、展开。
import { useEffect, useRef, useSyncExternalStore } from 'react';
import type { AssistantRef, WindowShell } from '../../bridge';
import { narrowedTo } from './ways';
import { afterwards } from './after';
import { bar, showTalk } from './bar';
import { talkData, type TalkData, type TalkState } from './talkData';

export interface TalkAround {
  /** 窗口现在停在哪：哪一页、开着哪条 */
  spot: string;
  here(ref: AssistantRef): boolean;
  onOpen(ref: AssistantRef, quote: string | undefined): void;
}

export function useTalk(shell: Pick<WindowShell, 'assistant' | 'subscribe'>, around: TalkAround): TalkState & { talks: TalkData } {
  const talks = talkData(shell), latest = useRef(around);
  latest.current = around;
  useEffect(() => {
    talks.start();
    return talks.onEnd((line, from) => {
      const { spot, here, onOpen } = latest.current, { on, text, query } = bar.get();
      const { open, show } = afterwards(line, { moved: from !== spot, typing: on && (text !== '' || narrowedTo(query)), here });
      if (show) showTalk();
      if (open) onOpen(open.ref, open.quote);
    });
  }, [talks]);
  return { ...useSyncExternalStore(talks.subscribe, talks.get), talks };
}
