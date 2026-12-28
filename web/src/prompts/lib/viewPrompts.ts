// 整理完，提示条上点了「查看」：到「提示词」那一页，展开这几条收藏里整理出来的头一条。它们收成了一个合集的，只把合集摊开，不替用户挑一条打开。
import type { WindowShell } from '../../bridge';
import { navGo, promptsPage } from '../../nav';
import { bundled, inside, isBundle } from './bundles';
import { promptData } from './promptData';
import { promptView } from './view';

export async function viewPrompts(shell: WindowShell, items: readonly number[]): Promise<void> {
  const made = await promptData(shell).from(items), [cell] = bundled(made), view = promptView(shell);
  if (cell) {
    const { kind, id } = inside(cell)[0]!;
    if (isBundle(cell)) view.toBundle(kind, cell.key);
    else view.show(kind, id);
  }
  navGo(promptsPage());
}
