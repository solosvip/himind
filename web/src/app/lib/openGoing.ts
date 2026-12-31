// 助手带他去哪（助手第 14 张）：窗口的一页（来源那一页先定好看未读还是星标，提示词那一页先换到那一类）、一样东西；
// 收藏还能在浏览器里打开原网页、在访达里显示。哪几页去得了，和后台的 DeedPages 对着 app/Tests/Samples/AssistantPages.json 查。
import type { AssistantGoing, Filter, WindowShell } from '../../bridge';
import { navGo, pageKey, PROMPTS, SETTINGS } from '../../nav';
import { showToast } from '../../parts';
import { promptView } from '../../prompts';
import { openOriginal, revealInFinder } from './openOriginal';
import { openRef } from './openRef';

export interface GoingTo {
  shell: WindowShell;
  reach(page: string, id: number): void;
  openTab(tab: string): void;
  /** 那一页只看哪一类 */
  narrow(filter: Filter, page: string): void;
}

export function openGoing({ shell, reach, openTab, narrow }: GoingTo, { how, page, filter, kind, ref }: AssistantGoing) {
  if (how !== 'here') return void (ref && openOutside(shell, how, ref.id!));
  if (ref) return openRef(shell, reach, ref);
  if (!page) return;
  if (page.source === SETTINGS && page.path[0]) return openTab(page.path[0]);
  if (page.source === PROMPTS && kind) {
    const view = promptView(shell);
    if (kind === 'bin') view.toBin(view.get().kind);
    else view.go(kind);
  }
  if (filter) narrow(filter, pageKey(page));
  navGo(page, { root: true });
}

/** 打开原网页要网址，先要这一条 */
async function openOutside(shell: WindowShell, how: 'browser' | 'finder', id: number) {
  if (how === 'finder') return revealInFinder(shell, { id });
  const got = await shell.detail(id);
  if (got.ok) openOriginal(shell, got.value);
  else showToast(got.reason === 'offline' ? '无法连接后台，未能打开网页' : `未能打开网页：${got.message}`, { icon: 'alert' });
}
