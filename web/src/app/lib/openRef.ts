// 助手指着的一样东西，点了去哪看：主题、条目、报告、改过的一批到它自己那一页；提示词到提示词那一页打开它；收藏到它那个来源的列表里打开，标出抄的那句原话；网上的一页在浏览器里打开。
import type { AssistantRef, EditRow, WindowShell } from '../../bridge';
import { checkFeed, walkTo } from '../../edits';
import { markSource } from '../../library';
import { checkPage, editPage, kbPage, navGo, pageKey, promptsPage, reportPage } from '../../nav';
import { showToast } from '../../parts';
import { promptData, promptView } from '../../prompts';
import { openTopic } from '../../topic-page';

/** 从改动那一页去看一处：知识库的去那一页那一句，提示词的打开它 */
export function openSpot(shell: WindowShell, reach: (page: string, id: number) => void, batch: number, { id, known, prompt }: EditRow) {
  if (known?.topic) return walkTo({ batch, row: id, topic: known.topic, claim: known.claim }, undefined);
  if (prompt?.id) openRef(shell, reach, { kind: 'prompt', key: `p${prompt.id}`, id: prompt.id, source: null });
}

export type Pointed = Pick<AssistantRef, 'kind' | 'key' | 'id' | 'source' | 'url'>;

export function openRef(shell: WindowShell, reach: (page: string, id: number) => void, { kind, key, id, source, url }: Pointed, quote?: string) {
  if (kind === 'web') return void (url && shell.openLink(url));
  if (kind === 'topic') return openTopic(key);
  if (kind === 'entry') return navGo(kbPage(['entry', key]));
  if (kind === 'report') return navGo(reportPage(id!));
  if (kind === 'edit') return navGo(checkFeed(shell).sheet.get()?.batch === id ? checkPage() : editPage(id!));
  if (kind === 'item') {
    const to = { source: source!, path: [] };
    markSource(id!, quote);
    reach(pageKey(to), id!);
    return navGo(to);
  }
  // 归在哪一类，名单里才有
  void promptData(shell).from([]).then(() => {
    const one = promptData(shell).get().prompts.find((had) => had.id === id);
    if (!one) return void showToast('这条提示词已删除', { icon: 'info' });
    promptView(shell).show(one.kind, one.id);
    navGo(promptsPage());
  });
}
