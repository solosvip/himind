// 整条、几条的单独下载和删除（下载与导出第 03 张）：问后台这几条现在怎样（菜单照它写），下载、删除；提示条怎么说在 fileJobs.ts。
// 一条的马上下、说下完没有；几条的排进慢慢下。删除的撤销记录叫「删除已下载的图片「这一条」」。
import type { Item, MediaFiles, Shell } from '../../bridge';
import { sourceById } from '../../sources';
import { nameOf } from '../../undo';
import { downloadTarget, removeTarget } from './fileJobs';
import { fileTally, kindsText } from './menus';

/** 打开菜单前最多等后台多久（毫秒）：后台在本机，平时几毫秒就回；等不到就照列表里看得到的写 */
const ASK_PATIENCE = 300;

const zero = () => ({ done: 0, waiting: 0, failed: 0, remote: 0, gone: 0, exportOnly: 0 });
const idsOf = (items: readonly Item[]) => ({ ids: items.map((item) => item.id) });

/** 后台没回时照列表里那几张猜：缩略图是本机的算存好了，原网站的算没下（列表最多给 4 张，只是猜个大概，点了照后台的做）；
 *  YouTube 的缩略图是封面，视频不下进资料库、导出时才现下（YouTube这条线第 09 张），和后台一样算一个只能导出的视频 */
export function guessFiles(items: readonly Item[]): MediaFiles {
  const files = { images: zero(), videos: zero() };
  for (const item of items) {
    // 电脑上拖进来的：原件就这一份，没有下载、删除可言（列表的小图是现做的，不能当「已下载」）
    if (sourceById(item.source)?.local) continue;
    if (item.source === 'youtube') {
      files.videos.exportOnly += 1;
      continue;
    }
    for (const one of item.media) {
      const counts = one.kind === 'video' ? files.videos : files.images;
      if (one.gone || one.thumb === null) counts.gone += 1;
      else if (one.thumb.startsWith('himind://')) counts.done += 1;
      else counts.remote += 1;
    }
  }
  return files;
}

/** 菜单要的：这几条现在怎样；后台 ASK_PATIENCE 毫秒内没回、没开，照列表猜 */
export async function filesOf(shell: Shell, items: readonly Item[]): Promise<MediaFiles> {
  const asked = shell.mediaFiles.state(idsOf(items));
  const late = new Promise<null>((done) => setTimeout(() => done(null), ASK_PATIENCE));
  const answer = await Promise.race([asked, late]);
  return answer?.ok ? answer.value : guessFiles(items);
}

export const downloadItems = (shell: Shell, items: readonly Item[]) => downloadTarget(shell, idsOf(items), { many: items.length > 1 });

export async function removeItemFiles(shell: Shell, items: readonly Item[], files: MediaFiles) {
  const { images, videos } = fileTally(files);
  await removeTarget(shell, idsOf(items), { label: `删除已下载的${kindsText(images.done, videos.done)}${nameOf(items)}` });
}
