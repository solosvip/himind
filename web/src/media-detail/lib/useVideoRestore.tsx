// 视频详情里的视频放不出来（待定第 163 张，照图文详情视频笔记那一块 note-detail/lib/NoteVideo.tsx）：原网站的换成「原视频已不可访问」；
// 本机的打不开、只在备份里的写「本机文件已丢失」，字下面一颗「从备份恢复」；右键里也多这一项（排在下载那几项前面）。
// 本机的打不开、备份里也没有照旧是播放器。只在备份里的那几个交给 media-files 记着（holdBackup），点了「从备份恢复」的样子、问后台都是它那一份。
import { useEffect, useState, type ReactNode } from 'react';
import type { DetailBackup, MediaFile } from '../../bridge';
import { holdBackup, restorable, restoreEntries, RestoreAction } from '../../media-files';
import { localLostLabel, unavailableLabel, type MenuEntry } from '../../parts';

export interface VideoRestore {
  /** 放不出来时替换图上的字；放得出来、本机打不开备份里也没有的是 undefined（照旧是播放器） */
  label: string | undefined;
  /** 替换图上字下面那一行（「从备份恢复」）；不在备份里是 null */
  action: ReactNode;
  /** 播放器说放不出来 */
  onError(): void;
  /** 右键里加的那一项 */
  entries(): MenuEntry[];
}

/** 地址是原网站的（没下的抖音视频） */
const fromSite = (src: string) => /^https?:\/\//.test(src);

/** play、file、backup 是详情给的；详情还没要到是 null */
export function useVideoRestore(item: number, play: string | null, file: MediaFile | null, backup: DetailBackup | null): VideoRestore {
  useEffect(() => holdBackup(item, backup), [item, backup]);
  useEffect(() => () => holdBackup(item, null), [item]);
  // 放不出来的是哪个地址：地址换了（下好了、取回来了）照新的重来
  const [broken, setBroken] = useState<string | null>(null);
  const files = { video: file?.name ?? null };
  const action = backup && restorable(backup, files) ? <RestoreAction item={item} backup={backup} /> : null;
  const failed = play !== null && (file?.state === 'gone' || broken === play);
  const local = action ? localLostLabel(backup?.damaged) : undefined;
  const label = !failed ? undefined : file?.state === 'gone' || fromSite(play) ? unavailableLabel('video') : local;
  return { label, action, onError: () => setBroken(play), entries: () => restoreEntries(item, files) };
}
