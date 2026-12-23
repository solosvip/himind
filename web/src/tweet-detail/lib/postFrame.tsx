// 推文和 Reddit 帖子的详情共用的那一层（Reddit这条线第 02 张；原来都写在推文详情里，挪出来两边一起用，各自只管怎么排）：
// 向后台要详情（useDetail）、翻译（useTranslate）、图和视频的下载导出（videoDownload）、长文代码块的「复制」（copyText）、
// 只在备份里的图片视频（detailShell、media-files 的 holdBackup）、从按意思搜的结果点开时滚到命中的那张图（tweet 模块的 focus），
// 和删评论（第 11 张）：点了立即彻底删，提示条说删了几条；没删成说为什么。
import { useCallback, useEffect, useMemo, useRef, type ReactElement } from 'react';
import type { CommentPick, Detail, Item, SemanticMedia, Shell } from '../../bridge';
import { holdBackup } from '../../media-files';
import { showToast } from '../../parts';
import { MediaFocusContext, type MediaFocus } from '../../tweet';
import { CopyContext } from './copyText';
import { ShellContext } from './detailShell';
import { videoName } from './detailVideos';
import { useDetail, type DetailState } from './useDetail';
import { TranslatingContext, useTranslate, type Translating } from './useTranslate';
import { makeVideoActions, VideoActionsContext } from './videoDownload';

export interface PostFrame {
  state: DetailState;
  /** 开着的这一条的详情：还没要到、手里还是上一条的那份时是 null */
  shown: Detail | null;
  translating: Translating | null;
  open(url: string): void;
  /** 删几条评论或者只留作者本人的；回删成没有（没删成提示条已经说了） */
  removeComments(pick: CommentPick): Promise<boolean>;
  /** 包在详情外面：里面的图、视频、「翻译」那一行、复制都经它拿外框和开着的是哪一条 */
  wrap(children: ReactElement): ReactElement;
}

export function usePostFrame(shell: Shell, item: Item, onPickModel?: () => void, hit?: SemanticMedia): PostFrame {
  const mediaFocus = useFocus(item.id, hit);
  const [state, put] = useDetail(shell, item);
  const shown = state.phase === 'ready' && state.detail.id === item.id ? state.detail : null;
  const translating = useTranslate(shell, item.id, shown, put, onPickModel);
  const videoActions = useMemo(() => makeVideoActions(shell, item.id, (file) => videoName(shown, file)), [shell, item.id, shown]);
  const backup = shown?.backup ?? null;
  const files = useMemo(() => ({ shell, item: item.id, backup }), [shell, item.id, backup]);
  // 只在备份里的（备份整理第 10 张）：右键菜单在点的那一刻照这份判有没有「从备份恢复」
  useEffect(() => holdBackup(item.id, backup), [item.id, backup]);
  useEffect(() => () => holdBackup(item.id, null), [item.id]);
  const copy = useCallback(
    (text: string) => {
      shell.copyText(text);
      showToast('已复制', { icon: 'copy' });
    },
    [shell],
  );
  return {
    state,
    shown,
    translating,
    open: (url) => shell.openLink(url),
    removeComments: (pick) => deleteComments(shell, item.id, pick),
    wrap: (children) => (
      <MediaFocusContext.Provider value={mediaFocus}>
        <TranslatingContext.Provider value={translating}>
          <ShellContext.Provider value={files}>
            <VideoActionsContext.Provider value={videoActions}>
              <CopyContext.Provider value={copy}>{children}</CopyContext.Provider>
            </VideoActionsContext.Provider>
          </ShellContext.Provider>
        </TranslatingContext.Provider>
      </MediaFocusContext.Provider>
    ),
  };
}

/** 这一条、这张图只滚过去一回（换一条、换一张再滚） */
function useFocus(item: number, hit: SemanticMedia | undefined): MediaFocus | null {
  const claimed = useRef<string | null>(null);
  const name = hit?.name;
  const second = hit?.second ?? null;
  return useMemo(() => {
    if (name === undefined) return null;
    const key = `${item}/${name}`;
    return {
      name,
      second,
      claim() {
        if (claimed.current === key) return false;
        claimed.current = key;
        return true;
      },
    };
  }, [item, name, second]);
}

async function deleteComments(shell: Shell, item: number, pick: CommentPick): Promise<boolean> {
  const result = await shell.deleteComments(item, pick);
  if (!result.ok) {
    showToast(`删除失败：${result.reason === 'offline' ? '无法连接后台' : result.message}`, { icon: 'alert' });
    return false;
  }
  const n = result.value.length;
  if (n > 0) showToast('keep' in pick ? `已删除其他人的 ${n} 条评论，重新抓取时会跳过` : `已删除 ${n} 条评论，重新抓取时会跳过`, { icon: 'trash' });
  return true;
}
