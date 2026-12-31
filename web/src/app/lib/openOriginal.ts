// 「O」那一下（行上的按钮、详情工具栏、菜单、⌘K、按 O 都走这里）：网上收的用浏览器打开原帖、原文；
// 自己拖进来的视频、图片、文件（本机的）用默认程序打开原件。
// 在访达中显示（revealInFinder）：外框选中这一条的 内容.md；详情下面「文件路径」那一行的按钮也用它（公众号这条线第 21 张）。
// 显示不了（挪走了、只存了链接、后台没开）提示条说为什么。
import type { Item, Shell } from '../../bridge';
import { openFile } from '../../media-detail';
import { showToast } from '../../parts';
import { sourceById } from '../../sources';

export function openOriginal(shell: Shell, item: Pick<Item, 'id' | 'source' | 'url'>): void {
  if (!sourceById(item.source)?.local) return shell.openLink(item.url);
  void openFile(shell, item.id);
}

export function revealInFinder(shell: Shell, item: Pick<Item, 'id'>): void {
  void shell.revealItem(item.id).then((result) => {
    if (!result.ok) showToast(`无法在访达中显示：${result.message}`, { icon: 'alert' });
  });
}
