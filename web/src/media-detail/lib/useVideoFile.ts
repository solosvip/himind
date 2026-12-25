// 资料库记着的平台视频（抖音这条线第 03 张，哔哩哔哩这条线第 06 张）：播放器「⋯」和视频上的右键里单独下载、删除已下载的、导出，和推文、公众号、小红书的视频一样
// （菜单的样子、问后台、提示条都是 media-files 那一份）。只记了一档，不分清晰度。
// 下好了后台说这一条变了，详情重要一遍，地址换成本机那份，播放器接着放到的地方放。
import type { MouseEvent } from 'react';
import type { Item, MediaFile, Shell } from '../../bridge';
import { downloadFile, exportVideo, removeFile, useFileState, videoFileEntries, type FileState } from '../../media-files';
import { addContextEntries, type MenuEntry } from '../../parts';
import { saveName } from '../../viewer';

export interface VideoFile {
  /** 下没下（检查照它看） */
  state: FileState;
  /** 下载；没下成的再试一回 */
  download(): void;
  menu(): readonly MenuEntry[];
  onContextMenu(event: MouseEvent<HTMLElement>): void;
}

/** file 是详情给的（本机的文件、资料库没记的是 null，这时也回 null：菜单照旧没有这几项）；
 *  episode：多集的是第几集、一共几集，导出来的名字带上第几集 */
export function useVideoFile(shell: Shell, item: Item, file: MediaFile | null, episode: { page: number; total: number } | null = null): VideoFile | null {
  const one = file ? { item: item.id, name: file.name } : undefined;
  const [state, setState] = useFileState(shell, one, file?.state ?? 'remote');
  if (!one) return null;
  const run = {
    download: () => {
      const before = state;
      setState('pending');
      void downloadFile(shell, one, '视频', () => setState(before));
    },
    remove: () =>
      void removeFile(shell, one, '视频').then((removed) => {
        if (removed) setState('remote');
      }),
    // 只记了一档，几 p 写 0（后台不看它）；名字照作者和发布日期起，和小红书视频笔记的一样
    exportTo: () => {
      const name = saveName(item.authorHandle, item.publishedAt, episode?.page ?? 1, episode?.total ?? 1, '视频');
      exportVideo(item.id, { file: one.name, lines: 0, name });
    },
  };
  return {
    state,
    download: run.download,
    menu: () => videoFileEntries(state, run, false),
    onContextMenu: (event) => addContextEntries(event, videoFileEntries(state, run, true)),
  };
}
