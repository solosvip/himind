// 主题页、条目页上正开着哪几个改字的框。框开了就一直开着，直到存或取消：去改另一处、换一页再回来，打了一半的字都还在原处。
// 顶栏那颗「更多」在页面外面，所以放在页面外面记着；窗口关了就没了。
import { useCallback, useSyncExternalStore } from 'react';
import { createStore } from '../../parts';

export interface Editing {
  /** 改名、改一段、在它下面加一段、改一句；条目页的标题也是 title，摘要是 summary */
  kind: 'title' | 'paragraph' | 'add' | 'claim' | 'summary';
  /** 哪个主题、哪一段、哪一句、哪一条；加一段是它上面那段 */
  id: string;
  /** 打到一半的、上次没存成的字；没动过就没有 */
  draft?: string;
  /** 点「编辑」那一刻这一段、这一句原来的字：〔1〕指哪条说法、有没有改过都照它算（后台这时可能把正文重写了） */
  base?: string;
  /** 露过面了：换一页回来重新画出来的，不抢光标、不滚过去 */
  seen?: boolean;
}

type Kind = Editing['kind'];
const store = createStore<readonly Editing[]>([]);
/** 这一处现在开着的那一份 */
export const editingAt = (kind: Kind, id: string): Editing | undefined => store.get().find((one) => one.kind === kind && one.id === id);
const others = (kind: Kind, id: string) => store.get().filter((one) => one.kind !== kind || one.id !== id);

/** 开一个框；这一处本来就开着的留着打了一半的字，光标放回去 */
export function startEditing(next: Editing): void {
  const open = editingAt(next.kind, next.id);
  store.set([...others(next.kind, next.id), { ...next, draft: next.draft ?? open?.draft, base: open?.base ?? next.base }]);
}
export function stopEditing(kind: Kind, id: string): void {
  if (editingAt(kind, id)) store.set(others(kind, id));
}
/** 记下打到哪了：只记着，不叫页面重画。撤到一个字没动时不带字 */
export function keepTyped(one: Editing, text: string | undefined): void {
  one.draft = text;
}
/** 露过面了；回的是不是头一回 */
export function firstSeen(one: Editing): boolean {
  const first = !one.seen;
  one.seen = true;
  return first;
}

/** 这一处的框开着没有 */
export const useEditing = (kind: Kind, id: string): Editing | undefined =>
  useSyncExternalStore(store.subscribe, useCallback(() => editingAt(kind, id), [kind, id]));
/** 这几处里有没有哪一处的框开着 */
export const useAnyEditing = (ids: ReadonlySet<string>): boolean =>
  useSyncExternalStore(store.subscribe, useCallback(() => store.get().some((one) => ids.has(one.id)), [ids]));
