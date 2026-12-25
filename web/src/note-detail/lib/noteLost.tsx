// 图文详情里一张图、视频笔记的视频打不开时（待定第 163 张，照推文详情 tweet/lib/MediaStack.tsx、VideoCell.tsx）：
// 替换图上写什么、字下面放不放「从备份恢复」（只在备份里的那几张，后台详情带着的 backup，和推文详情同一份）。
import type { DetailBackup, NoteFileState, NoteImage } from '../../bridge';
import { restorable, RestoreAction } from '../../media-files';
import { EXPIRED_LABEL, localLostLabel, unavailableLabel } from '../../parts';
import type { ViewImage } from '../../viewer';

/** 开着的是哪一条收藏、它只在备份里的那几个文件 */
export interface NoteRestore {
  item: number;
  backup: DetailBackup | null;
  /** 这个来源的原地址几天就失效（Instagram这条线第 04 张）：后台说拿不到了的是没下载、过了期 */
  expires?: boolean;
}

/** 没下载、原地址过了期 */
const lapsed = (one: { state: NoteFileState }, { expires }: Pick<NoteRestore, 'expires'>) => expires === true && one.state === 'gone';

/** 图从哪里拿：过了期的不再去要，直接画替换图 */
export const imageSrc = (one: NoteImage, restore: NoteRestore): string | null => (lapsed(one, restore) ? null : one.src);

/** 地址是原网站的（不下载、在下、没下成的都还从原网站看）：看大图里打不开时也写「原图已不可访问」，导出时先说「正在从原网站获取原图」 */
export const fromSite = (src: string | null) => src !== null && /^https?:\/\//.test(src);

/** 打不开时替换图上的字：没下载、原地址过了期的写「未下载，原地址已失效」；原网站的（不下载的、后台说原网站拿不到了的）写「原图已不可访问」「原视频已不可访问」；
 *  本机的打不开、备份里有写「本机文件已丢失」；本机的打不开、备份里也没有不画替换图（照旧露浅灰底，和推文一样） */
export function lostLabel(
  kind: 'image' | 'video', one: { src: string | null; state: NoteFileState }, inBackup: boolean, restore: Pick<NoteRestore, 'backup' | 'expires'>,
): string | undefined {
  if (lapsed(one, restore)) return EXPIRED_LABEL;
  return one.state === 'gone' || fromSite(one.src) ? unavailableLabel(kind) : inBackup ? localLostLabel(restore.backup?.damaged) : undefined;
}

/** 看大图、右键里的这一张（轮播、评论里的图共用）：叫什么、是不是还从原网站看、资料库里是哪个文件、备份里有没有原图 */
export const viewImage = (one: NoteImage, name: string, restore: NoteRestore): ViewImage => ({
  src: imageSrc(one, restore),
  ...(lapsed(one, restore) ? { lost: EXPIRED_LABEL } : {}),
  width: one.width,
  height: one.height,
  name,
  ...(fromSite(one.src) ? { remote: true } : {}),
  ...(one.file ? { file: { item: restore.item, name: one.file, state: one.state } } : {}),
  ...(restore.backup?.original ? { original: restore.item } : {}),
});

/** 这个文件只在备份里：替换图上字下面那一行（「从备份恢复」，点了的样子 media-files 管）；不是是 null */
export function restoreAction(restore: NoteRestore, files: { image?: string | null; video?: string | null }) {
  const { backup } = restore;
  return backup && restorable(backup, files) ? <RestoreAction item={restore.item} backup={backup} /> : null;
}
