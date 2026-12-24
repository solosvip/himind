// 主题页上现在在改哪一处（同时只改一处）。顶栏那颗「更多」在页面外面，所以放在页面外面记着。
import { useSyncExternalStore } from 'react';
import { createStore } from '../../parts';

export interface Editing {
  kind: 'title' | 'paragraph' | 'add' | 'claim';
  /** 哪一段、哪一句；改名是主题，加一段是它上面那段 */
  id: string;
  /** 上次没存成时打的字，接着改用 */
  draft?: string;
  /** 点「编辑」那一刻这一段、这一句原来的字：〔1〕指哪条说法、有没有改过都照它算（后台这时可能把正文重写了） */
  base?: string;
}

const store = createStore<Editing | null>(null);

export const startEditing = (next: Editing) => store.set(next);
/** 给了 id 就只收那一处的（存的时候人可能已经去改别处了） */
export const stopEditing = (id?: string) => {
  if (id === undefined || store.get()?.id === id) store.set(null);
};
export const useEditing = () => useSyncExternalStore(store.subscribe, store.get);
