// 设置「GitHub」的数据：标签表、待确认的建议（GitHub这条线第 15 张）。改一样、照后台回的换上、记一步撤销、说一句，都从这里走。
import { useCallback, useEffect } from 'react';
import type { ProjectTag, Result, TagChange, TagProposal, TagsChanged, Undoable, WindowShell } from '../../bridge';
import { showToast } from '../../parts';
import { countText } from '../../shared';
import { recordUndo, subscribeUndone, undoFromToast } from '../../undo';
import { useRemote, valueOf } from './useRemote';

/** AI 正在写介绍时会多出新的建议，开着这一页隔一会儿看一眼 */
const POLL = 10_000;

export type Failed = Extract<Result<unknown>, { ok: false }>;
export type Send = (change: TagChange, said: { label: string; toast?(done: TagsChanged): string }) => Promise<Failed | null>;

export function useProjectTags(shell: WindowShell, online: boolean | null) {
  const { remote, reload, set } = useRemote('GitHub 标签', () => shell.projectTags.list(), { online, every: POLL });
  useEffect(() => subscribeUndone(() => void reload()), [reload]);
  /** 成了回 null：label 是撤销时说的半句，toast 是当场说的；没成把原因交回去，由点的那一处说 */
  const send: Send = useCallback(async (change, { label, toast }) => {
    const result: Result<Undoable<TagsChanged>> = await shell.projectTags.change(change);
    if (!result.ok) return result;
    set(result.value.value.tags);
    const entry = recordUndo({ label, items: [], steps: [result.value.undo] });
    const undo = entry ? [{ label: '撤销', onClick: () => void undoFromToast(shell, entry) }] : [];
    if (toast) showToast(toast(result.value.value), { icon: 'check', actions: undo });
    return null;
  }, [shell, set]);
  return { tags: valueOf(remote), remote, send };
}

/** 没弹窗口的几样（删除、同意、忽略）没成时说一句 */
export const sayFailed = (what: string, failed: Failed | null) =>
  failed && showToast(failed.reason === 'offline' ? `无法连接后台，${what}` : failed.message, { icon: 'alert' });

/** 「标签 · tidepool、nightshift 等 5 个项目需要」 */
export function askedBy({ kind, projects }: TagProposal): string {
  const names = projects.slice(0, NAMED).map((one) => one.name).join('、');
  const many = projects.length > NAMED ? ` 等 ${countText(projects.length, ' ')} 个项目` : '';
  return `${kind === 'tag' ? '标签' : '分类'} · 来自 ${names}${many}`;
}
const NAMED = 3;

/** 跟着变了几个项目；一个都没有的不写 */
export const alsoChanged = (projects: number, what: string) => (projects ? `，${countText(projects, ' ')} 个项目${what}` : '');

/** 合并后默认叫什么：选中的里面用得最多的（一样多的取先选的） */
export const mergedName = (picked: readonly string[], all: readonly ProjectTag[]): string => {
  const count = (name: string) => all.find((one) => one.name === name)?.count ?? 0;
  return picked.reduce((best, name) => (count(name) > count(best) ? name : best), picked[0] ?? '');
};
