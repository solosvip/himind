// 哪个弹出窗口开着：存到知识库的小窗（要存哪几条）、进度窗口。整扇窗口各一个，哪里都能叫它开。
import type { Item } from '../../bridge';
import { createStore } from '../../parts';

/** 小窗认一条收藏只要这几样：列表、详情给的是整条，知识库条目页只有来处这几样 */
export type Savable = Pick<Item, 'source' | 'sourceId' | 'trashed' | 'lead'>;

export interface Asking {
  items: readonly Savable[];
  /** 只勾这一个方向：照现在的说明把它重新拆一回。不带就照默认的和快速决策 */
  only?: string;
}

export const saving = createStore<Asking | null>(null);

/** 最近删除里的不进；没有平台编号的认不出来（旧后台） */
export function openSaveToLibrary(items: readonly Savable[], only?: string) {
  const usable = items.filter((item) => !item.trashed && item.sourceId);
  if (usable.length) saving.set({ items: usable, only });
}

export const closeSave = () => saving.set(null);

export const progressOpen = createStore(false);
export const openProgress = () => progressOpen.set(true);
export const closeProgress = () => progressOpen.set(false);

/** 后台认一条收藏用的号 */
export const keyOf = (item: Pick<Item, 'source' | 'sourceId'>) => (item.sourceId ? `${item.source}/${item.sourceId}` : null);
