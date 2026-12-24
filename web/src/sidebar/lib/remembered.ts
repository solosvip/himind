// 记住哪几个开着、哪几个收着：关掉 himind 再开还是那样。存不下、读出来的不对就当没记过。
import { useState } from 'react';

export function remembered(raw: string | null): ReadonlySet<string> {
  try {
    const list: unknown = JSON.parse(raw ?? '[]');
    return new Set(Array.isArray(list) ? list.filter((one): one is string => typeof one === 'string') : []);
  } catch {
    return new Set();
  }
}

/** 一组名字，点一下放进去、再点一下拿出来 */
export function useRemembered(key: string) {
  const [set, setSet] = useState(() => remembered(localStorage.getItem(key)));
  const toggle = (name: string, on = !set.has(name)) => {
    const next = new Set(set);
    if (on) next.add(name);
    else next.delete(name);
    setSet(next);
    localStorage.setItem(key, JSON.stringify([...next]));
  };
  /** 几个一起放进去（已经都在就不动） */
  const open = (names: readonly string[]) => {
    if (names.every((name) => set.has(name))) return;
    const next = new Set([...set, ...names]);
    setSet(next);
    localStorage.setItem(key, JSON.stringify([...next]));
  };
  return { has: (name: string) => set.has(name), toggle, open };
}
