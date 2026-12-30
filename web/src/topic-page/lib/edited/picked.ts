// 每个主题点着哪一处：走出去再回来，右边列的还是它的依据；跟助手说「这里写的不对」，说的也是它。只记他点过的、走来看的，一打开先替他选中的不算。
import { useSyncExternalStore } from 'react';
import { createStore } from '../../../parts';
import type { Chosen } from '../plan';

export interface Picked extends Chosen {
  /** 点着一整条结论：那一条写的是什么。没有哪一句说法单说得清它 */
  said?: string;
}

const picks = createStore<ReadonlyMap<string, Picked>>(new Map());

export const pickedIn = (topic: string): Picked | null => picks.get().get(topic) ?? null;
export const keepPick = (topic: string, picked: Picked) => picks.set(new Map(picks.get()).set(topic, picked));
export const usePicked = (topic: string | undefined) => useSyncExternalStore(picks.subscribe, () => (topic === undefined ? null : pickedIn(topic)));
