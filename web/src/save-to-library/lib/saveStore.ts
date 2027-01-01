// 哪个弹出窗口开着：重新拆解的小窗（哪一条、哪个方向）、进度窗口。整扇窗口各一个，哪里都能叫它开。
import type { Item } from '../../bridge';
import { createStore } from '../../parts';

export interface Resplit {
  /** 后台认这条收藏用的号 */
  key: string;
  source: string;
  title: string;
  /** 先勾着的那个方向 */
  direction: string;
}

export const resplitting = createStore<Resplit | null>(null);
export const openResplit = (one: Resplit) => resplitting.set(one);
export const closeResplit = () => resplitting.set(null);

export const progressOpen = createStore(false);
export const openProgress = () => progressOpen.set(true);
export const closeProgress = () => progressOpen.set(false);

/** 后台认一条收藏用的号；没有平台编号的认不出来（旧后台） */
export const keyOf = (item: Pick<Item, 'source' | 'sourceId'>) => (item.sourceId ? `${item.source}/${item.sourceId}` : null);
