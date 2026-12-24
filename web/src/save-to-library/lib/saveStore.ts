// 哪个弹出窗口开着：存到知识库的小窗（要存哪几条）、进度窗口。整扇窗口各一个，哪里都能叫它开。
import type { Item } from '../../bridge';
import { createStore } from '../../parts';

export const saving = createStore<readonly Item[] | null>(null);

/** 最近删除里的不进；没有平台编号的认不出来（旧后台） */
export function openSaveToLibrary(items: readonly Item[]) {
  const usable = items.filter((item) => !item.trashed && item.sourceId);
  if (usable.length) saving.set(usable);
}

export const closeSave = () => saving.set(null);

export const progressOpen = createStore(false);
export const openProgress = () => progressOpen.set(true);
export const closeProgress = () => progressOpen.set(false);

/** 后台认一条收藏用的号 */
export const keyOf = (item: Pick<Item, 'source' | 'sourceId'>) => (item.sourceId ? `${item.source}/${item.sourceId}` : null);
