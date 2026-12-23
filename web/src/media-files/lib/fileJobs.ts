// 下载、删除已下载的，叫后台做、提示条怎么说（下载与导出第 03 张）；整条、几条（itemFiles.ts）和一张图、一个视频（oneFile.ts）都走这里。
// - 下载不看设置「下载媒体」的开关。马上下的（一条、一个文件）：先说「正在下载」，隔一会儿问一次，排着的都下完了说「已下载到资料库」；
//   有没下成的写「12 张已下载，2 张失败」（一张都没下成写「2 张下载失败」，一个文件写「图片下载失败」）带「重试」。
//   几条的排进慢慢下（后台的规矩），说排上了几样、会在后台陆续下，不一直等着。
// - 删除不弹确认：删本机的文件、改回从原网站看，提示条带「撤销」（⌘Z 也撤得了，5 分钟以内；撤是后台把文件挪回来，不重新下）。
import type { FileTarget, MediaFiles, Result, Shell } from '../../bridge';
import { showToast } from '../../parts';
import { sizeText } from '../../shared';
import { recordUndo, undoFromToast } from '../../undo';

/** 马上下的隔多久问一次下完没有、最多问多久 */
const POLL = 1000;
const POLL_FOR = 5 * 60_000;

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

/** 下完了怎么说：都下好了、有没下成的（带重试） */
function finished(shell: Shell, target: FileTarget, how: DownloadHow, files: MediaFiles) {
  const failed = files.images.failed + files.videos.failed;
  if (failed === 0) return void showToast('已下载到资料库', { icon: 'check' });
  const done = files.images.done + files.videos.done;
  const unit = files.videos.failed + files.videos.done > 0 ? '个' : '张';
  const text = how.one ? `${how.one}下载失败` : done > 0 ? `${done} ${unit}已下载，${failed} ${unit}失败` : `${failed} ${unit}下载失败`;
  showToast(text, { icon: 'alert', actions: [{ label: '重试', onClick: () => void downloadTarget(shell, target, how) }] });
}

/** 马上下的：隔一会儿问一次，排着的都下完了说结果 */
async function follow(shell: Shell, target: FileTarget, how: DownloadHow, close: () => void) {
  const until = Date.now() + POLL_FOR;
  while (Date.now() < until) {
    await new Promise((done) => setTimeout(done, POLL));
    const now = await shell.mediaFiles.state(target);
    if (!now.ok || now.value.images.waiting + now.value.videos.waiting > 0) continue;
    close();
    return finished(shell, target, how, now.value);
  }
}

export async function downloadTarget(shell: Shell, target: FileTarget, how: DownloadHow) {
  const result = await shell.mediaFiles.download(target);
  if (!result.ok) return void showToast(failedText(result, '下载'), { icon: 'alert' });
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
  const size = sizeText(value.bytes);
  const text = how.one ? `已删除已下载的${how.one}（${size}），改为从原网站查看` : `已删除 ${value.files} 个文件（${size}），改为从原网站查看`;
  showToast(text, { icon: 'trash', actions: entry ? [{ label: '撤销', onClick: () => void undoFromToast(shell, entry) }] : [] });
  return true;
}
