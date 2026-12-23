// 设置页从后台要的东西（设置、空间、下载情况、插件情况）：一进来就要；后台从没开到开了再要一回；every 写了就隔这么久再要（窗口在后台、页面藏着时不要）。
// 再要的时候不把已经有的抹掉（数字不闪成「正在数」）；要不到时留着上次的，另外说为什么。
// 离开设置的一页再回来（待定第 76 张）：先照上次读到的画，回来了不一样再换，开关不先画成关着再滑开；头一次进来的等数据回来再露（firstLook.ts）。
import { useCallback, useEffect, useRef, useState } from 'react';
import type { Result } from '../../bridge';
import { useFirstLoad } from './firstLook';

export type Remote<T> =
  | { state: 'loading' }
  /** past：是上次进来时读到的，这回的还没回来 */
  | { state: 'ok'; value: T; past?: true }
  /** last：上次要到的（要不到之前有的话） */
  | { state: 'error'; message: string; offline: boolean; last?: T };

/** useRemote 给的那一套：几组共用同一份设置时，由外面要一回、传给它们 */
export interface RemoteHandle<T> {
  remote: Remote<T>;
  reload(): Promise<void>;
  set(value: T): void;
}

/** 隔一会儿再要时，上一回还没回来就先不要；过了这么久（毫秒）还没回，当它丢了，照样再要 */
const LOST_MS = 10_000;

/** 上次读到的，开着窗口时记着；几处要同一样的共用一份 */
const memory = new Map<string, unknown>();

/** name 说要的是哪一样：同一个名字记的是同一种东西 */
export function useRemote<T>(name: string, load: () => Promise<Result<T>>, { online, every }: { online: boolean | null; every?: number }): RemoteHandle<T> {
  const [remote, setRemote] = useState<Remote<T>>(() => (memory.has(name) ? { state: 'ok', value: memory.get(name) as T, past: true } : { state: 'loading' }));
  useFirstLoad(remote.state === 'loading' && online !== false);
  const latest = useRef(load);
  latest.current = load;
  const turn = useRef(0);
  /** 最近一回什么时候问的；回来了是 null */
  const asked = useRef<number | null>(null);

  const reload = useCallback(async () => {
    const mine = ++turn.current;
    asked.current = performance.now();
    const result = await latest.current();
    if (mine !== turn.current) return;
    asked.current = null;
    if (result.ok) memory.set(name, result.value);
    setRemote((before) => {
      if (result.ok) return { state: 'ok', value: result.value };
      const last = before.state === 'ok' ? before.value : before.state === 'error' ? before.last : undefined;
      return { state: 'error', message: result.message, offline: result.reason === 'offline', last };
    });
  }, [name]);

  /** 改了以后后台回的新样子，直接换上 */
  const set = useCallback((value: T) => {
    turn.current++;
    asked.current = null;
    memory.set(name, value);
    setRemote({ state: 'ok', value });
  }, [name]);

  useEffect(() => {
    if (online !== false) void reload();
  }, [online, reload]);

  useEffect(() => {
    if (!every || online === false) return;
    const timer = setInterval(() => {
      // 只认最近一回要的：后台回得比 every 还慢时，不等它就再要，每一回都作废，页面一直停在「正在读取」
      const waiting = asked.current !== null && performance.now() - asked.current < LOST_MS;
      if (document.visibilityState === 'visible' && !waiting) void reload();
    }, every);
    return () => clearInterval(timer);
  }, [every, online, reload]);

  return { remote, reload, set };
}

/** 要到了的，或者要不到之前上次有的 */
export const valueOf = <T,>(remote: Remote<T>): T | undefined => (remote.state === 'ok' ? remote.value : remote.state === 'error' ? remote.last : undefined);

/** 是上次进来时读到的：拿来画，不拿它和刚读到的比「刚做完」（不然一进来就弹「备份完成」） */
export const isPast = (remote: Remote<unknown>): boolean => remote.state === 'ok' && remote.past === true;
