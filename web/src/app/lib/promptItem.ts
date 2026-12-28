// 从一条提示词打开它原来那条收藏：到它所在的来源页（在废纸篓里的到废纸篓），工具栏有「‹」回到提示词；彻底删掉了的用浏览器打开原网页。
import type { Prompt, WindowShell } from '../../bridge';
import { navGo, pageKey, TRASH } from '../../nav';
import { showToast } from '../../parts';

type Asks = Pick<WindowShell, 'lookup' | 'openLink'>;

export async function openPromptItem(shell: Asks, reach: (page: string, id: number) => void, prompt: Prompt): Promise<void> {
  const found = prompt.item === null ? null : await shell.lookup([prompt.item]);
  if (found && !found.ok) return void showToast(found.reason === 'offline' ? '无法连接后台，无法打开原收藏' : `无法打开原收藏：${found.message}`, { icon: 'alert' });
  const [item] = found?.value ?? [];
  if (item) {
    const page = { source: item.source, path: item.trashed ? [TRASH] : [] };
    reach(pageKey(page), item.id);
    navGo(page);
  } else if (/^https?:/.test(prompt.url)) shell.openLink(prompt.url);
  else showToast('原收藏已删除', { icon: 'info' });
}
