// 详情里「从备份恢复」那一处现在写什么（备份整理第 10 张，照用户点过头的小样）：只算，不碰界面和后台。
// 没定：一颗「从备份恢复」。定了（刚点的、整理备份里定的）：它在的备份位置有一个连着就是「正在恢复」，都没连上写「连接「T7」后自动恢复」。
// 定了、没成：写原因，那颗按钮改成「重试」。
import type { BackupDestination, DetailBackup } from '../../bridge';

export type RestoreLook =
  | { phase: 'ready' }
  | { phase: 'busy' }
  | { phase: 'waiting'; places: string[] }
  | { phase: 'failed'; problem: string };

export type RestorePlace = Pick<BackupDestination, 'id' | 'name' | 'reachable'>;

/** asked：刚点了、后台还没说定好；places：备份位置现在连没连着，还没问过是 null（先当在恢复） */
export function restoreLook(backup: DetailBackup, asked: boolean, places: readonly RestorePlace[] | null): RestoreLook {
  if (!asked && !backup.restoring) return { phase: 'ready' };
  if (!asked && backup.problem !== null) return { phase: 'failed', problem: backup.problem };
  if (places === null) return { phase: 'busy' };
  // 删了还没备份过一回的没记在哪：哪个位置都可能有
  const mine = backup.places.length ? places.filter((one) => backup.places.includes(one.id)) : places;
  if (mine.length === 0 || mine.some((one) => one.reachable)) return { phase: 'busy' };
  return { phase: 'waiting', places: mine.map((one) => one.name) };
}

/** 这个文件只在备份里：image 是 图片/ 里的名字（视频封面也是），video 是 视频/ 里的；电脑上拖进来的整条就一份原件，不看名字 */
export const restorable = (backup: DetailBackup | null | undefined, files: { image?: string | null; video?: string | null }) =>
  !!backup && (!!backup.original || (!!files.image && backup.images.includes(files.image)) || (!!files.video && backup.videos.includes(files.video)));

export const waitingText = (places: readonly string[]) => `连接${places.map((one) => `「${one}」`).join('')}后自动恢复`;
export const failedText = (problem: string) => `未能恢复：${problem}`;
