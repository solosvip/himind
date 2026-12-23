// 列表里点了视频正中的播放按钮（待定第 26 张）：向后台要这一条的详情，取出那一格的视频，交给那一格自己放。
// 列表的数据里不带视频的地址（几千行都带着太重，也不用先读），点了才要一次。
// 后台没开说一声；以前存的、没有各档地址的（详情里也只是封面），打开原帖。
import type { DetailVideo, Item, Shell } from '../../bridge';
import { showToast } from '../../parts';
import { openOriginal } from './openOriginal';

export async function listVideo(shell: Shell, item: Item, tile: number): Promise<DetailVideo | null> {
  const result = await shell.detail(item.id);
  if (!result.ok) {
    showToast(result.reason === 'offline' ? '无法连接后台，暂时无法播放' : `无法播放：${result.message}`, { icon: 'alert' });
    return null;
  }
  const video = result.value.root.media[tile]?.video ?? null;
  if (!video) openOriginal(shell, item);
  return video;
}
