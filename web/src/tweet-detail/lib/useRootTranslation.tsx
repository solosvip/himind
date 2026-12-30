// 只要「翻译」这一样的详情（普通网页的正文，网页这条线第 06 张）：向后台要详情、翻译，「翻译」那一行和推文、Reddit 是同一颗。
// 「从备份恢复」、图的下载导出这些网页详情自己管，这里不接（接了会和它抢着交备份那一份）。
import type { ReactElement } from 'react';
import type { Item, Post, Shell } from '../../bridge';
import { TranslateLine } from './TranslateLine';
import { useDetail } from './useDetail';
import { TranslatingContext, useTranslate } from './useTranslate';

export interface RootTranslation {
  /** 详情还没要到 */
  loading: boolean;
  /** 详情里原文的那一份（标题照它：列表那一行翻过以后是译文）；还没要到是 null */
  original: Post | null;
  /** 现在该画成中文的那一份；没翻过、切回了原文的是 null（照原来画） */
  translated: Post | null;
  /** 「翻译」那一行；不能翻、也没译文的是 null */
  line: ReactElement | null;
}

/** brief：「翻译」那一行放在标题条里，没翻成的原因放进悬停说明 */
export function useRootTranslation(shell: Shell, item: Item, onPickModel?: () => void, brief = false): RootTranslation {
  const [state, put] = useDetail(shell, item);
  const detail = state.phase === 'ready' && state.detail.id === item.id ? state.detail : null;
  const translating = useTranslate(shell, item.id, detail, put, onPickModel);
  const stored = detail?.root ?? null;
  const shown = stored && translating ? translating.view(stored) : stored;
  return {
    loading: state.phase === 'loading' && !item.needsCompletion,
    original: stored,
    translated: shown === stored ? null : shown,
    line:
      stored && translating?.line(stored) ? (
        <TranslatingContext.Provider value={translating}>
          <TranslateLine post={stored} brief={brief} />
        </TranslatingContext.Provider>
      ) : null,
  };
}
