// 整理完，提示条上点了「查看」：到「提示词」那一页，展开这几条收藏里整理出来的头一条。
import type { WindowShell } from '../../bridge';
import { navGo, promptsPage } from '../../nav';
import { promptData } from './promptData';
import { promptView } from './view';

export async function viewPrompts(shell: WindowShell, items: readonly number[]): Promise<void> {
  const [first] = await promptData(shell).from(items);
  if (first) promptView(shell).show(first.kind, first.id);
  navGo(promptsPage());
}
