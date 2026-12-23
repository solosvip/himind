// 复制路径给 AI（第 1 段第 17 张工单，照新原型 行为.js 的 copy）：问后台这几条的 内容.md 在哪，拼好字（pathText）叫外框放进剪贴板，
// 右下角出提示条（DESIGN.md「反馈三档」：结果不在眼前的出提示条）。行上、详情工具栏、「给 AI」那一行、菜单、多选、⌘C 都走这里。
// 只存了链接、还没补全的没有文件，不复制，提示条说有几条没复制。
import type { Item, Shell } from '../../bridge';
import { showToast } from '../../parts';
import { pathText } from './pathText';

export async function copyPaths(shell: Shell, items: readonly Item[]): Promise<void> {
  if (!items.length) return;
  const result = await shell.contentPaths(items.map((item) => item.id));
  if (!result.ok) {
    showToast(result.reason === 'offline' ? '无法连接后台，未能复制路径' : `复制路径失败：${result.message}`, { icon: 'alert' });
    return;
  }
  const { text, copied, missing } = pathText(items, result.value);
  if (!copied) {
    showToast(items.length > 1 ? `这 ${items.length} 条收藏尚无文件（仅保存了链接），未复制路径` : '此收藏尚无文件（仅保存了链接），未复制路径', { icon: 'alert' });
    return;
  }
  shell.copyText(text);
  const done = copied > 1 ? `已复制 ${copied} 条的文件路径` : '已复制文件路径';
  showToast(missing ? `${done}，另有 ${missing} 条尚无文件，未复制` : `${done}，可粘贴给 AI 读取`, { icon: 'copy' });
}
