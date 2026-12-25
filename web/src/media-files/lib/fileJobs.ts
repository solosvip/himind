// 下载、删除已下载的，叫后台做、提示条怎么说（下载与导出第 03 张）；整条、几条（itemFiles.ts）和一张图、一个视频（oneFile.ts）都走这里。
// - 下载不看设置「下载媒体」的开关。马上下的（一条、一个文件）：先说「正在下载」，隔一会儿问一次，排着的都下完了说「已下载到资料库」；
//   有没下成的写「12 张已下载，2 张失败：网络中断」（一张都没下成写「2 张下载失败：…」，一个文件写「图片下载失败：…」）带「重试」；
//   原网站已经没有了的说「原视频已不可访问」，不给重试。
//   里面有哔哩哔哩的视频、下载工具还没下过（哔哩哔哩这条线第 06 张）：后台不开始，问一句，答应了带上 tools 再来一回。
//   几条的排进慢慢下（后台的规矩），说排上了几样、会在后台陆续下，不一直等着。
// - 删除不弹确认：删本机的文件、改回从原网站看（Instagram 的原地址几天就失效，说的是过后看不到），提示条带「撤销」（⌘Z 也撤得了，5 分钟以内；撤是后台把文件挪回来，不重新下）。
import type { FileTarget, MediaFiles, RemovedFiles, Result, Shell } from '../../bridge';
import { showToast } from '../../parts';
import { sizeText } from '../../shared';
import { recordUndo, undoFromToast } from '../../undo';
import { askTools } from './askTools';

/** 马上下的隔多久问一次下完没有；长视频、头一回先下工具的要好几分钟，过了一分钟问得稀一点；最多问多久 */
const POLL = 1000;
const POLL_LATER = 5000;
const POLL_FOR = 60 * 60_000;

export interface DownloadHow {
  /** 几条一起：排进慢慢下，说一声就走 */
  many: boolean;
  /** 一个文件：「图片」「动图」「视频」，没下成时说「图片下载失败」 */
  one?: string;
}

const failedText = (result: Extract<Result<unknown>, { ok: false }>, what: string) =>
  result.reason === 'offline' ? `无法连接后台，${what}未开始` : `${what}失败：${result.message}`;

/** 「3 张图片、1 个视频」 */
const countText = (images: number, videos: number) => [images && `${images} 张图片`, videos && `${videos} 个视频`].filter(Boolean).join('、');

/** 下完了怎么说：都下好了、有没下成的（写原因、带重试）、原网站一个都没有了 */
function finished(shell: Shell, target: FileTarget, how: DownloadHow, files: MediaFiles) {
  const failed = files.images.failed + files.videos.failed;
  const done = files.images.done + files.videos.done;
  if (failed === 0 && done === 0 && files.images.gone + files.videos.gone > 0) {
    return void showToast(files.images.gone === 0 ? '原视频已不可访问' : files.videos.gone === 0 ? '原图已不可访问' : '原内容已不可访问', { icon: 'alert' });
  }
  if (failed === 0) return void showToast('已下载到资料库', { icon: 'check' });
  const unit = files.videos.failed + files.videos.done > 0 ? '个' : '张';
  const text = how.one ? `${how.one}下载失败` : done > 0 ? `${done} ${unit}已下载，${failed} ${unit}失败` : `${failed} ${unit}下载失败`;
  const why = files.reason ? `${text}：${files.reason}` : text;
  showToast(why, { icon: 'alert', actions: [{ label: '重试', onClick: () => void downloadTarget(shell, target, how) }] });
}

/** 马上下的：隔一会儿问一次，排着的都下完了说结果 */
async function follow(shell: Shell, target: FileTarget, how: DownloadHow, close: () => void) {
  const from = Date.now();
  while (Date.now() < from + POLL_FOR) {
    const pause = Date.now() < from + 60_000 ? POLL : POLL_LATER;
    await new Promise((done) => setTimeout(done, pause));
    const now = await shell.mediaFiles.state(target);
    if (!now.ok || now.value.images.waiting + now.value.videos.waiting > 0) continue;
    close();
    return finished(shell, target, how, now.value);
  }
}

/** refused：没开始下（不下工具、后台不收）时叫一声，先改成「正在下载」的地方改回来 */
export async function downloadTarget(shell: Shell, target: FileTarget, how: DownloadHow, refused?: () => void) {
  let result = await shell.mediaFiles.download(target);
  if (!result.ok && result.reason === 'tools') {
    if (!(await askTools(result.message, '下载'))) return refused?.();
    result = await shell.mediaFiles.download(target, true);
  }
  if (!result.ok) {
    refused?.();
    return void showToast(failedText(result, '下载'), { icon: 'alert' });
  }
  const { images, videos } = result.value;
  if (images.waiting + videos.waiting === 0) return finished(shell, target, how, result.value);
  if (how.many) {
    const what = countText(images.waiting, videos.waiting);
    return void showToast(`已将 ${what}加入下载队列，将陆续下载到资料库`, { icon: 'download' });
  }
  const waiting = showToast('正在下载', { icon: 'download' });
  await follow(shell, target, how, waiting.close);
}

export interface RemoveHow {
  /** 撤销记录里叫什么（⌘Z 时提示条写「已撤销…」） */
  label: string;
  /** 一个文件：「图片」「视频」，提示条写「已删除已下载的图片」；不写是整条、几条，写删了几个文件 */
  one?: string;
}

/** 删掉了怎么说：删了什么、多大、以后怎么看 */
export function removedText({ files, bytes, expires }: RemovedFiles, one?: string): string {
  const what = one ? `已下载的${one}` : ` ${files} 个文件`;
  return `已删除${what}（${sizeText(bytes)}），${expires ? '原地址失效后将无法查看' : '改为从原网站查看'}`;
}

/** 删除已下载的；删掉了回 true（菜单、按钮跟着改回「下载」） */
export async function removeTarget(shell: Shell, target: FileTarget, how: RemoveHow): Promise<boolean> {
  const result = await shell.mediaFiles.remove(target);
  if (!result.ok) {
    showToast(failedText(result, '删除'), { icon: 'alert' });
    return false;
  }
  const { value, undo } = result.value;
  if (value.files === 0) {
    showToast(`没有已下载的${how.one ?? '图片和视频'}`, { icon: 'check' });
    return false;
  }
  const entry = recordUndo({ label: how.label, items: [...target.ids], steps: [undo] });
  showToast(removedText(value, how.one), { icon: 'trash', actions: entry ? [{ label: '撤销', onClick: () => void undoFromToast(shell, entry) }] : [] });
  return true;
}
