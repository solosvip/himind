// 详情里只在备份里的图片、视频（备份整理第 10 张）：替换图上「从备份恢复」那一行、视频上点右键多的那一项，照详情带着的那份（media-files 写）。
// 推文、推文串、评论、长文里的图都经这里，和开着的是哪一条收藏一起从上下文拿（detailShell.ts）。
import type { DetailBackup } from '../../bridge';
import { restorable, restoreEntries, RestoreAction } from '../../media-files';
import type { StackRestore, StackShown } from '../../tweet';

const names = (one: StackShown) => ({ image: one.file, video: one.video?.file });

/** 这一条有只在备份里的：给图片格子的那份；没有是 undefined */
export function stackRestore(item: number, backup: DetailBackup | null | undefined): StackRestore | undefined {
  if (!backup) return undefined;
  return {
    action: (one, extra) => (restorable(backup, names(one)) ? <RestoreAction item={item} backup={backup} extra={extra} /> : null),
    entries: (one) => restoreEntries(item, names(one)),
  };
}
