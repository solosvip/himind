// 外框在收拖进来的文件时（电脑上的文件第 01 张）：现在收到哪了记在这里一份，侧栏底部的任务条照它画（app 的 TaskFoot）；
// 收完右下角说一声、跳过去打开第一个。同一块盘上拷一下就好，过一会儿才露出那一行，不闪一下。
import { useSyncExternalStore } from 'react';
import type { Adding, AddSummary, WindowShell } from '../../bridge';
import { createStore, showToast } from '../../parts';
import { recordUndo } from '../../undo';
import { addedText, keptBackText } from './dropText';

/** 过多久任务条才露出那一行 */
export const SHOW_AFTER_MS = 400;
/** 拷了这么久以上，收完不把人拽过去，提示条上给「查看」 */
export const JUMP_WITHIN_MS = 3000;

const store = createStore<Adding | null>(null);
let latest: Adding | null = null;
let started: number | null = null;
let timer: ReturnType<typeof setTimeout> | undefined;

/** 现在收到哪了（没在收、刚开始还不用露出来是 null） */
export const useAdding = () => useSyncExternalStore(store.subscribe, store.get);

export function heardAdding(event: Adding) {
  latest = event;
  if (started === null) {
    started = Date.now();
    timer = setTimeout(() => store.set(latest), SHOW_AFTER_MS);
  } else if (store.get()) store.set(event);
}

/** 不给其他 AI 看：himind 自己也不读进知识树了 */
async function keepBack(shell: WindowShell, summary: AddSummary) {
  const ids = summary.added.map((one) => one.id);
  const result = await shell.mark(ids, { withheld: true });
  if (!result.ok) return void showToast(result.reason === 'offline' ? '无法连接后台，未能标记' : `标记失败：${result.message}`, { icon: 'alert' });
  recordUndo({ label: '不给其他 AI 看' + keptBackText(summary.added), items: ids, steps: [result.value.undo] });
  showToast('其他 AI 将无法查阅此内容，也不会读进知识树', { icon: 'lock' });
}

/** studies：开着「每存一条，自己读一遍」，十分钟后就读，这之前还来得及说不给看 */
export function heardAdded(summary: AddSummary, reach: (source: string, id: number) => void, shell: WindowShell, studies: boolean) {
  const took = started === null ? 0 : Date.now() - started;
  clearTimeout(timer);
  started = null;
  latest = null;
  store.set(null);
  const said = addedText(summary, studies);
  const first = summary.added[0] ?? summary.existed[0];
  const jump = first && took < JUMP_WITHIN_MS && !summary.cancelled;
  if (jump) reach(first.source, first.id);
  if (said.done) {
    const actions = [
      ...(first && !jump ? [{ label: '查看', onClick: () => reach(first.source, first.id) }] : []),
      ...(studies && summary.added.length ? [{ label: '不给其他 AI 看', onClick: () => void keepBack(shell, summary) }] : []),
    ];
    showToast(said.done, { icon: summary.added.length ? 'check' : 'info', actions });
  }
  if (said.failed) showToast(said.failed, { icon: 'alert' });
  if (said.refused) showToast(said.refused, { icon: 'info' });
  for (const hint of said.hints) showToast(hint, { icon: 'info' });
}
