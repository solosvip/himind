// 「更多 → 现在处理」（搜索第 06 张，列表多选、右键、详情工具栏的「更多」都是 itemMenu 这一份）：这几条马上算语义搜索要的，
// 不等本地处理队列夜里那一遍（算过的照新的再过一遍，字没变的不重算）。右下角提示条说排上了；没打开语义搜索时后台回不行，照它说。
// 内存不够两个本地模型一起跑、要等另一个做完的（本地模型统一管理第 03 张），提示条照实说谁在跑、它做完就接着做。
import type { Item, WindowShell } from '../../bridge';
import { showToast } from '../../parts';
import { memoryQueuedText } from '../../shared';

export async function processItems(shell: WindowShell, items: readonly Item[]): Promise<void> {
  if (!items.length) return;
  const result = await shell.settings.process(items.map((item) => item.id));
  if (!result.ok) return void showToast(result.reason === 'offline' ? '无法连接后台，未能加入队列' : `加入队列失败：${result.message}`, { icon: 'alert' });
  const { queued, waitingFor } = result.value;
  if (waitingFor) return void showToast(memoryQueuedText(waitingFor, items.length > 1 ? `${queued} 条建立索引` : '建立索引'), { icon: 'info' });
  showToast(items.length > 1 ? `已将 ${queued} 条加入队列，处理完成后即可搜索` : '已加入队列，处理完成后即可搜索');
}
