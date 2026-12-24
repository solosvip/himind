// 没拆成的那几件里，哪些用户已经看过（打开过进度窗口）：看过的侧栏不再红着。记在这台电脑的网页存储里。
import { useSyncExternalStore } from 'react';
import { createStore } from '../../parts';

const KEY = 'himind.extract.seen';
/** 只记最近这么多件：号只增不重，旧的早从进度里出去了 */
const KEPT = 200;

function stored(): ReadonlySet<string> {
  try {
    const raw: unknown = JSON.parse(localStorage.getItem(KEY) ?? '[]');
    return new Set(Array.isArray(raw) ? raw.filter((one): one is string => typeof one === 'string') : []);
  } catch {
    return new Set();
  }
}

const seen = createStore<ReadonlySet<string>>(stored());

function keep(ids: readonly string[]) {
  const next = ids.slice(-KEPT);
  seen.set(new Set(next));
  try {
    localStorage.setItem(KEY, JSON.stringify(next));
  } catch {
    // 存不了：重开以后再红一回
  }
}

export function markSeen(ids: readonly string[]) {
  const fresh = ids.filter((id) => !seen.get().has(id));
  if (fresh.length) keep([...seen.get(), ...fresh]);
}

/** 这几件又跑起来了（重试、又存了一回）：号还是原来的，当没看过 */
export function unsee(ids: readonly string[]) {
  if (ids.some((id) => seen.get().has(id))) keep([...seen.get()].filter((id) => !ids.includes(id)));
}

export const useSeen = () => useSyncExternalStore(seen.subscribe, seen.get);
