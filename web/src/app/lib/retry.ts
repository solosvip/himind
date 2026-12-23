// 重新抓取（第 34 张工单，新原型 行为.js 的 retry）：侧栏底部任务的菜单、详情「处理」一行的「重试」都走这里；抓完说一声（几条一起的写几条）。
import type { Item, Shell } from '../../bridge';
import { showToast } from '../../parts';

export function retryItems(shell: Shell, items: readonly Item[]) {
  void shell.retry(items.map((one) => one.id)).then((result) => {
    if (!result.ok) return showToast(result.reason === 'offline' ? '无法连接后台，未能重新抓取' : result.message, { icon: 'alert' });
    showToast(result.value.length > 1 ? `${result.value.length} 条重新抓取完成` : '重新抓取完成', { icon: 'retry' });
  });
}
